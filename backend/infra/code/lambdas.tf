locals {
  backup_name      = "pixellift-backup"
  kill_switch_name = "pixellift-kill-switch"
}

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

# ---------------------------------------------------------------------------
# Backup Lambda
# ---------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "backup" {
  name              = "/aws/lambda/${local.backup_name}"
  retention_in_days = 7
}

resource "aws_iam_role" "backup" {
  name               = "${local.backup_name}-lambda"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

data "aws_iam_policy_document" "backup" {
  # Upload (BatchWriteItem, head GetItem and conditional UpdateItem),
  # restore (Query), and account deletion (BatchWriteItem delete requests,
  # only on the caller's own partition, 2026-12-02). No Scan, no DeleteItem.
  statement {
    sid = "BackupTable"
    actions = [
      "dynamodb:BatchWriteItem",
      "dynamodb:GetItem",
      "dynamodb:UpdateItem",
      "dynamodb:Query",
    ]
    resources = [data.aws_dynamodb_table.backup.arn]
  }
  statement {
    sid       = "OwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.backup.arn}:*"]
  }
  # Account deletion reads the Sign in with Apple key to revoke Apple's grant.
  # The SecureString uses the AWS-managed aws/ssm key, whose key policy lets
  # SSM decrypt for any principal in the account allowed to read the
  # parameter.
  statement {
    sid       = "AppleKey"
    actions   = ["ssm:GetParameter"]
    resources = ["arn:aws:ssm:${var.region}:${data.aws_caller_identity.current.account_id}:parameter${var.apple_key_parameter}"]
  }
}

resource "aws_iam_role_policy" "backup" {
  name   = "backup"
  role   = aws_iam_role.backup.id
  policy = data.aws_iam_policy_document.backup.json
}

# Guardrail rules (D4, D5):
# * Never declare reserved_concurrent_executions here, and keep the
#   ignore_changes below. The AWS provider defaults the attribute to -1
#   (unreserved) even when it is left out, so without ignore_changes the next
#   apply after the kill switch set 0 would "fix the drift" and re-enable the
#   function (found at the first plan, 2026-11-24).
# * Renaming this function or moving this resource address creates a new
#   function with no throttle. Treat either as a guardrail change and re-run
#   the drill (docs/runbooks/drill.md).
resource "aws_lambda_function" "backup" {
  function_name    = local.backup_name
  role             = aws_iam_role.backup.arn
  runtime          = "provided.al2023"
  architectures    = ["arm64"]
  handler          = "bootstrap"
  filename         = var.backup_zip
  source_code_hash = filebase64sha256(var.backup_zip)
  memory_size      = 128
  timeout          = 10

  environment {
    variables = merge(
      { TABLE_NAME = data.aws_dynamodb_table.backup.name },
      var.identity_mode == "cognito" ? {
        COGNITO_ISSUER    = local.cognito.user_pool_issuer
        COGNITO_CLIENT_ID = local.cognito.app_client_id
        COGNITO_JWKS      = data.http.jwks[0].response_body
        INVITED_ROLE_NAME = local.cognito.invited_role_name
        } : {
        # Slice 0 only: partition = hash of the caller's IAM ARN, synthetic
        # data only (backup/src/caller.rs).
        ALLOW_IAM_CALLER = "1"
      },
      # Apple revocation on account deletion (backup/src/apple.rs), once the
      # key exists (docs/runbooks/account-deletion.md).
      var.apple_key_id == "" ? {} : {
        APPLE_TEAM_ID       = var.apple_team_id
        APPLE_KEY_ID        = var.apple_key_id
        APPLE_CLIENT_ID     = var.apple_bundle_id
        APPLE_KEY_PARAMETER = var.apple_key_parameter
      },
    )
  }

  logging_config {
    log_format            = "JSON"
    log_group             = aws_cloudwatch_log_group.backup.name
    application_log_level = "INFO"
    system_log_level      = "WARN"
  }

  depends_on = [aws_iam_role_policy.backup]

  lifecycle {
    ignore_changes = [reserved_concurrent_executions]
  }
}

# AWS_IAM: unsigned or unauthorized calls are refused before the function runs
# and are not billed as invocations. In slice 0 only principals in this account
# with lambda:InvokeFunctionUrl (the author's Identity Center admin) can call it.
resource "aws_lambda_function_url" "backup" {
  function_name      = aws_lambda_function.backup.function_name
  authorization_type = "AWS_IAM"
}

# ---------------------------------------------------------------------------
# Kill-switch Lambda (D16): independent of the backup Lambda, so it still runs
# when the backup Lambda is stopped or broken.
# ---------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "kill_switch" {
  name              = "/aws/lambda/${local.kill_switch_name}"
  retention_in_days = 7
}

resource "aws_iam_role" "kill_switch" {
  name               = "${local.kill_switch_name}-lambda"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

data "aws_iam_policy_document" "kill_switch" {
  statement {
    sid       = "StopBackupLambdaOnly"
    actions   = ["lambda:PutFunctionConcurrency"]
    resources = [aws_lambda_function.backup.arn]
  }
  statement {
    sid       = "OwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.kill_switch.arn}:*"]
  }
}

resource "aws_iam_role_policy" "kill_switch" {
  name   = "kill-switch"
  role   = aws_iam_role.kill_switch.id
  policy = data.aws_iam_policy_document.kill_switch.json
}

resource "aws_lambda_function" "kill_switch" {
  function_name    = local.kill_switch_name
  role             = aws_iam_role.kill_switch.arn
  runtime          = "provided.al2023"
  architectures    = ["arm64"]
  handler          = "bootstrap"
  filename         = var.kill_switch_zip
  source_code_hash = filebase64sha256(var.kill_switch_zip)
  memory_size      = 128
  timeout          = 10

  environment {
    variables = {
      BACKUP_FUNCTION_NAME = aws_lambda_function.backup.function_name
    }
  }

  logging_config {
    log_format            = "JSON"
    log_group             = aws_cloudwatch_log_group.kill_switch.name
    application_log_level = "INFO"
    system_log_level      = "WARN"
  }

  depends_on = [aws_iam_role_policy.kill_switch]
}

# Only the one alarm in this account may invoke the kill switch.
resource "aws_lambda_permission" "alarm_invokes_kill_switch" {
  statement_id   = "AllowBackupCallsAlarm"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.kill_switch.function_name
  principal      = "lambda.alarms.cloudwatch.amazonaws.com"
  source_arn     = aws_cloudwatch_metric_alarm.backup_calls.arn
  source_account = data.aws_caller_identity.current.account_id
}

# ---------------------------------------------------------------------------
# Invited family members may call the backup URL, and nothing else. Both
# permissions are needed for a Function URL (M6.1 spike, 403 checkpoint).
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "invited_calls_backup" {
  statement {
    sid       = "InvokeBackupUrl"
    actions   = ["lambda:InvokeFunctionUrl"]
    resources = [aws_lambda_function.backup.arn]
    condition {
      test     = "StringEquals"
      variable = "lambda:FunctionUrlAuthType"
      values   = ["AWS_IAM"]
    }
  }
  statement {
    sid       = "InvokeViaUrlOnly"
    actions   = ["lambda:InvokeFunction"]
    resources = [aws_lambda_function.backup.arn]
    condition {
      test     = "Bool"
      variable = "lambda:InvokedViaFunctionUrl"
      values   = ["true"]
    }
  }
}

resource "aws_iam_role_policy" "invited_calls_backup" {
  name   = "call-backup-url"
  role   = local.cognito.invited_role_name
  policy = data.aws_iam_policy_document.invited_calls_backup.json
}

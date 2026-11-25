# Sign in with Apple triggers for the family user pool (Epic 1b design,
# "Sign in with Apple"). Pre sign-up, define, create and verify auth
# challenge all go to this one Lambda, which checks Apple's identity token
# (backend/crates/auth-triggers). Cognito waits at most 5 seconds for it.

resource "aws_cloudwatch_log_group" "auth_triggers" {
  name              = "/aws/lambda/pixellift-auth-triggers"
  retention_in_days = 7
}

resource "aws_iam_role" "auth_triggers" {
  name               = "pixellift-auth-triggers-lambda"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

resource "aws_iam_role_policy" "auth_triggers" {
  name = "own-logs"
  role = aws_iam_role.auth_triggers.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "OwnLogs"
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = "${aws_cloudwatch_log_group.auth_triggers.arn}:*"
    }]
  })
}

resource "aws_lambda_function" "auth_triggers" {
  function_name    = "pixellift-auth-triggers"
  role             = aws_iam_role.auth_triggers.arn
  runtime          = "provided.al2023"
  architectures    = ["arm64"]
  handler          = "bootstrap"
  filename         = var.auth_triggers_zip
  source_code_hash = filebase64sha256(var.auth_triggers_zip)
  memory_size      = 128
  timeout          = 5

  environment {
    variables = {
      APPLE_AUDIENCE = var.apple_bundle_id
    }
  }

  logging_config {
    log_format            = "JSON"
    log_group             = aws_cloudwatch_log_group.auth_triggers.name
    application_log_level = "INFO"
    system_log_level      = "WARN"
  }

  depends_on = [aws_iam_role_policy.auth_triggers]
}

# Only the family user pool in this account may invoke it.
resource "aws_lambda_permission" "cognito_invokes_auth_triggers" {
  statement_id   = "AllowFamilyUserPool"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.auth_triggers.function_name
  principal      = "cognito-idp.amazonaws.com"
  source_arn     = local.cognito.user_pool_arn
  source_account = data.aws_caller_identity.current.account_id
}

# 7. Sign-in triggers failing (a refused sign-up also counts as an error).
resource "aws_cloudwatch_metric_alarm" "auth_triggers_errors" {
  alarm_name          = "pixellift-auth-triggers-errors"
  alarm_description   = "The Sign in with Apple trigger Lambda failed or refused 5 or more times in 5 minutes."
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  dimensions          = { FunctionName = aws_lambda_function.auth_triggers.function_name }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 5
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
}

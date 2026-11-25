# M6.1 identity spike, CLI version (Epic 1b design, "Identity and sign-in").
#
# Question: does a Cognito identity reach a Lambda behind an AWS_IAM Function
# URL, in requestContext.authorizer.iam.cognitoIdentity? The answer fixes the
# permanent partition key (D1-D3).
#
# Disposable: separate local state, no prevent_destroy. `terraform destroy`
# when the spike is recorded. The chosen design then moves into the data stack.
#
# Cost (D15, checked 2026-11-24): user pool on the Lite tier (10,000 MAU a
# month free, no expiry), identity pools free, a few Lambda calls.

terraform {
  required_version = "~> 1.17"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.7"
    }
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      project = "pixellift"
      stack   = "spike-m6-1"
    }
  }
}

variable "region" {
  type = string
}

# 403 checkpoint (RFC:352): Function URLs created after October 2025 also need
# lambda:InvokeFunction (with lambda:InvokedViaFunctionUrl). Set false to see
# the 403 without it.
variable "grant_invoke_function" {
  type    = bool
  default = true
}

data "aws_caller_identity" "current" {}

locals {
  name = "pixellift-spike"
}

# ---------------------------------------------------------------------------
# User pool (package A's pool; package B would federate Apple instead)
# ---------------------------------------------------------------------------

resource "aws_cognito_user_pool" "spike" {
  name           = local.name
  user_pool_tier = "LITE"

  # Sign-in by username only: test users carry no email or phone.
  admin_create_user_config {
    allow_admin_create_user_only = true
  }

  password_policy {
    minimum_length    = 16
    require_lowercase = true
    require_uppercase = true
    require_numbers   = true
    require_symbols   = false
  }
}

# Spike only: USER_PASSWORD_AUTH so the CLI can get an ID token. Package A
# signs in with Apple instead.
resource "aws_cognito_user_pool_client" "cli" {
  name                          = "${local.name}-cli"
  user_pool_id                  = aws_cognito_user_pool.spike.id
  generate_secret               = false
  explicit_auth_flows           = ["ALLOW_USER_PASSWORD_AUTH", "ALLOW_REFRESH_TOKEN_AUTH"]
  prevent_user_existence_errors = "ENABLED"
}

# The allowlist (design: an `invited` group with role mapping).
resource "aws_cognito_user_group" "invited" {
  name         = "invited"
  user_pool_id = aws_cognito_user_pool.spike.id
  role_arn     = aws_iam_role.invited.arn
}

# ---------------------------------------------------------------------------
# Identity pool: no guests, no classic flow
# ---------------------------------------------------------------------------

resource "aws_cognito_identity_pool" "spike" {
  identity_pool_name               = "pixellift_spike"
  allow_unauthenticated_identities = false
  allow_classic_flow               = false

  cognito_identity_providers {
    client_id               = aws_cognito_user_pool_client.cli.id
    provider_name           = aws_cognito_user_pool.spike.endpoint
    server_side_token_check = true
  }
}

data "aws_iam_policy_document" "identity_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity", "sts:TagSession"]
    principals {
      type        = "Federated"
      identifiers = ["cognito-identity.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "cognito-identity.amazonaws.com:aud"
      values   = [aws_cognito_identity_pool.spike.id]
    }
    condition {
      test     = "ForAnyValue:StringLike"
      variable = "cognito-identity.amazonaws.com:amr"
      values   = ["authenticated"]
    }
  }
}

# Members of `invited` get this role: invoke the echo URL, nothing else.
resource "aws_iam_role" "invited" {
  name               = "${local.name}-invited"
  assume_role_policy = data.aws_iam_policy_document.identity_trust.json
}

data "aws_iam_policy_document" "invited" {
  statement {
    sid       = "InvokeEchoUrl"
    actions   = ["lambda:InvokeFunctionUrl"]
    resources = [aws_lambda_function.echo.arn]
    condition {
      test     = "StringEquals"
      variable = "lambda:FunctionUrlAuthType"
      values   = ["AWS_IAM"]
    }
  }
  dynamic "statement" {
    for_each = var.grant_invoke_function ? [1] : []
    content {
      sid       = "InvokeViaUrlOnly"
      actions   = ["lambda:InvokeFunction"]
      resources = [aws_lambda_function.echo.arn]
      condition {
        test     = "Bool"
        variable = "lambda:InvokedViaFunctionUrl"
        values   = ["true"]
      }
    }
  }
}

resource "aws_iam_role_policy" "invited" {
  name   = "invoke-echo"
  role   = aws_iam_role.invited.id
  policy = data.aws_iam_policy_document.invited.json
}

# The identity pool requires a default authenticated role. It allows nothing,
# and with AmbiguousRoleResolution = Deny it should never be handed out.
resource "aws_iam_role" "no_access" {
  name               = "${local.name}-no-access"
  assume_role_policy = data.aws_iam_policy_document.identity_trust.json
}

resource "aws_cognito_identity_pool_roles_attachment" "spike" {
  identity_pool_id = aws_cognito_identity_pool.spike.id
  roles = {
    authenticated = aws_iam_role.no_access.arn
  }

  role_mapping {
    identity_provider         = "${aws_cognito_user_pool.spike.endpoint}:${aws_cognito_user_pool_client.cli.id}"
    type                      = "Token"
    ambiguous_role_resolution = "Deny"
  }
}

# ---------------------------------------------------------------------------
# Echo Lambda behind an AWS_IAM Function URL
# ---------------------------------------------------------------------------

data "archive_file" "echo" {
  type        = "zip"
  source_file = "${path.module}/echo/index.py"
  output_path = "${path.module}/.build/echo.zip"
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

resource "aws_cloudwatch_log_group" "echo" {
  name              = "/aws/lambda/${local.name}-echo"
  retention_in_days = 1
}

resource "aws_iam_role" "echo" {
  name               = "${local.name}-echo-lambda"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

resource "aws_iam_role_policy" "echo_logs" {
  name = "own-logs"
  role = aws_iam_role.echo.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = "${aws_cloudwatch_log_group.echo.arn}:*"
    }]
  })
}

resource "aws_lambda_function" "echo" {
  function_name    = "${local.name}-echo"
  role             = aws_iam_role.echo.arn
  runtime          = "python3.13"
  architectures    = ["arm64"]
  handler          = "index.handler"
  filename         = data.archive_file.echo.output_path
  source_code_hash = data.archive_file.echo.output_base64sha256
  memory_size      = 128
  timeout          = 5

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.echo.name
  }

  depends_on = [aws_iam_role_policy.echo_logs]
}

resource "aws_lambda_function_url" "echo" {
  function_name      = aws_lambda_function.echo.function_name
  authorization_type = "AWS_IAM"
}

output "user_pool_id" {
  value = aws_cognito_user_pool.spike.id
}

output "client_id" {
  value = aws_cognito_user_pool_client.cli.id
}

output "identity_pool_id" {
  value = aws_cognito_identity_pool.spike.id
}

output "provider_name" {
  value = aws_cognito_user_pool.spike.endpoint
}

output "echo_url" {
  value = aws_lambda_function_url.echo.function_url
}

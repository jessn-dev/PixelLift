# Family sign-in (Epic 1b design, "Spike result": package A).
#
# The user pool says who a family member is (its `sub` is the backup partition
# key). The identity pool turns a member's ID token into IAM credentials that
# can sign calls to the backup URL, but only for members of `invited`: role
# mapping by token, ambiguous = Deny, and a default role that allows nothing.
# Proved by the M6.1 spike (Epic 1b design, "Identity and sign-in"; the spike stack
# was destroyed and its files removed 2026-12-02, still in git history at 02a23a3).
#
# Cost (D15): Lite tier, 10,000 MAU a month free with no expiry; identity
# pools are free.
#
# Sign in with Apple: the native Face ID sheet (JBN-decision). The
# pool's triggers (code stack: pixellift-auth-triggers) verify Apple's token
# at sign-up and at every sign-in. With the triggers on, self sign-up is
# allowed, but the pre sign-up trigger refuses anything without a valid Apple
# token. Being in `invited` is still what grants backup.

variable "auth_triggers_enabled" {
  description = "Attach the Sign in with Apple triggers and allow Apple-only self sign-up. The first rollout applies with false, creates the trigger Lambda in the code stack, then applies with true."
  type        = bool
  default     = true
}

data "aws_caller_identity" "current" {}

locals {
  # By name: the function lives in the code stack, which depends on this one.
  auth_triggers_arn = "arn:aws:lambda:${var.region}:${data.aws_caller_identity.current.account_id}:function:pixellift-auth-triggers"
}

resource "aws_cognito_user_pool" "family" {
  name                = "pixellift-family"
  user_pool_tier      = "LITE"
  deletion_protection = "ACTIVE"

  # Self sign-up only with the Apple triggers on (they refuse any sign-up
  # without a valid Apple token).
  admin_create_user_config {
    allow_admin_create_user_only = !var.auth_triggers_enabled
  }

  dynamic "lambda_config" {
    for_each = var.auth_triggers_enabled ? [1] : []
    content {
      pre_sign_up                    = local.auth_triggers_arn
      define_auth_challenge          = local.auth_triggers_arn
      create_auth_challenge          = local.auth_triggers_arn
      verify_auth_challenge_response = local.auth_triggers_arn
    }
  }

  password_policy {
    minimum_length    = 16
    require_lowercase = true
    require_uppercase = true
    require_numbers   = true
    require_symbols   = false
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_cognito_user_pool_client" "app" {
  name                          = "pixellift-ios"
  user_pool_id                  = aws_cognito_user_pool.family.id
  generate_secret               = false
  explicit_auth_flows           = var.auth_triggers_enabled ? ["ALLOW_CUSTOM_AUTH", "ALLOW_REFRESH_TOKEN_AUTH"] : ["ALLOW_REFRESH_TOKEN_AUTH"]
  prevent_user_existence_errors = "ENABLED"
  enable_token_revocation       = true

  # Open question 3 (refresh-token lifetime), JBN-decision 2026-12-01: 90 days
  # (Cognito's default is 30). Refresh-token rotation is deferred: Lite doesn't
  # offer it, and it needs GetTokensFromRefreshToken in the app.
  id_token_validity      = 60
  access_token_validity  = 60
  refresh_token_validity = 90
  token_validity_units {
    id_token      = "minutes"
    access_token  = "minutes"
    refresh_token = "days"
  }
}

resource "aws_cognito_user_group" "invited" {
  name         = "invited"
  user_pool_id = aws_cognito_user_pool.family.id
  description  = "Family members allowed to back up (the allowlist)."
  role_arn     = aws_iam_role.invited.arn
}

resource "aws_cognito_identity_pool" "family" {
  identity_pool_name               = "pixellift_family"
  allow_unauthenticated_identities = false
  allow_classic_flow               = false

  cognito_identity_providers {
    client_id               = aws_cognito_user_pool_client.app.id
    provider_name           = aws_cognito_user_pool.family.endpoint
    server_side_token_check = true
  }

  lifecycle {
    prevent_destroy = true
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
      values   = [aws_cognito_identity_pool.family.id]
    }
    condition {
      test     = "ForAnyValue:StringLike"
      variable = "cognito-identity.amazonaws.com:amr"
      values   = ["authenticated"]
    }
  }
}

# Invited members. Its permission to call the backup URL is attached in the
# code stack, next to the function it names.
resource "aws_iam_role" "invited" {
  name               = "pixellift-invited"
  assume_role_policy = data.aws_iam_policy_document.identity_trust.json
}

# Required by the identity pool; allows nothing and, with Deny, is never used.
resource "aws_iam_role" "no_access" {
  name               = "pixellift-no-access"
  assume_role_policy = data.aws_iam_policy_document.identity_trust.json
}

resource "aws_cognito_identity_pool_roles_attachment" "family" {
  identity_pool_id = aws_cognito_identity_pool.family.id
  roles = {
    authenticated = aws_iam_role.no_access.arn
  }

  role_mapping {
    identity_provider         = "${aws_cognito_user_pool.family.endpoint}:${aws_cognito_user_pool_client.app.id}"
    type                      = "Token"
    ambiguous_role_resolution = "Deny"
  }
}

output "user_pool_id" {
  value = aws_cognito_user_pool.family.id
}

output "user_pool_arn" {
  value = aws_cognito_user_pool.family.arn
}

output "user_pool_issuer" {
  value = "https://${aws_cognito_user_pool.family.endpoint}"
}

output "app_client_id" {
  value = aws_cognito_user_pool_client.app.id
}

output "identity_pool_id" {
  value = aws_cognito_identity_pool.family.id
}

output "invited_role_name" {
  value = aws_iam_role.invited.name
}

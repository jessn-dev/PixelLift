# Family sign-in (Epic 1b design, "Spike result": package A).
#
# The user pool says who a family member is (its `sub` is the backup partition
# key). The identity pool turns a member's ID token into IAM credentials that
# can sign calls to the backup URL, but only for members of `invited`: role
# mapping by token, ambiguous = Deny, and a default role that allows nothing.
# Proved by the M6.1 spike (backend/infra/spike).
#
# Cost (D15): Lite tier, 10,000 MAU a month free with no expiry; identity
# pools are free.
#
# Sign in with Apple is not configured yet: it needs the Apple Services ID and
# key, and the choice between the native sheet and the hosted web sign-in.

resource "aws_cognito_user_pool" "family" {
  name                = "pixellift-family"
  user_pool_tier      = "LITE"
  deletion_protection = "ACTIVE"

  # No self sign-up with a password. Members arrive through Sign in with
  # Apple; being in `invited` is what grants backup.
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

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_cognito_user_pool_client" "app" {
  name                          = "pixellift-ios"
  user_pool_id                  = aws_cognito_user_pool.family.id
  generate_secret               = false
  explicit_auth_flows           = ["ALLOW_REFRESH_TOKEN_AUTH"]
  prevent_user_existence_errors = "ENABLED"
  enable_token_revocation       = true

  # Open question 3 (refresh-token lifetime): Cognito's default of 30 days.
  id_token_validity      = 60
  access_token_validity  = 60
  refresh_token_validity = 30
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

# Code stack (Epic 1b design, "Infrastructure as code"): both Lambdas, the
# Function URL, alarms and the optional SNS email. Safe to apply often.
#
# State is local (D13, D15). Deploy by hand from the laptop only
# (docs/runbooks/deploy.md); CI never applies.

terraform {
  required_version = "~> 1.17"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.5"
    }
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      project = "pixellift"
      stack   = "code"
    }
  }
}

data "aws_caller_identity" "current" {}

# The table belongs to the data stack; look it up by its fixed name.
data "aws_dynamodb_table" "backup" {
  name = var.table_name
}

# The Cognito pools belong to the data stack too. Both stacks keep local
# state on this laptop (D13), so read its outputs from the state file.
data "terraform_remote_state" "data" {
  backend = "local"
  config = {
    path = "${path.module}/../data/terraform.tfstate"
  }
}

locals {
  cognito = data.terraform_remote_state.data.outputs
}

# The user pool's signing keys, baked into the Lambda at deploy time (Cognito
# pool keys don't rotate on their own). Fetched only in cognito mode.
data "http" "jwks" {
  count = var.identity_mode == "cognito" ? 1 : 0
  url   = "${local.cognito.user_pool_issuer}/.well-known/jwks.json"

  lifecycle {
    postcondition {
      condition     = self.status_code == 200
      error_message = "Could not fetch the user pool JWKS."
    }
  }
}

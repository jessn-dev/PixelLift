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

# Data stack (Epic 1b design, "Infrastructure as code"). Holds what must never
# be lost: the backup table. Cognito pools join it in M6.1. Applied rarely.
#
# State is local (D13, D15: no S3 until it costs $0.00). terraform.tfstate is
# git-ignored and backed up with the laptop. If it is lost, re-import:
#   terraform import aws_dynamodb_table.backup pixellift-backup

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
      stack   = "data"
    }
  }
}

variable "region" {
  description = "The one AWS region for every PixelLift resource."
  type        = string
}

# Provisioned capacity, no auto scaling, no secondary index (D15). The Always
# Free allowance is 25 RCU and 25 WCU per region across all tables; 10/10 leaves
# room for a later table. On-demand mode is never used: it bills per request.
# Point-in-time recovery stays off: it is billed per GB.
resource "aws_dynamodb_table" "backup" {
  name                        = "pixellift-backup"
  billing_mode                = "PROVISIONED"
  read_capacity               = 10
  write_capacity              = 10
  hash_key                    = "pk"
  range_key                   = "sk"
  deletion_protection_enabled = true

  attribute {
    name = "pk"
    type = "S"
  }

  attribute {
    name = "sk"
    type = "S"
  }

  lifecycle {
    prevent_destroy = true
  }
}

output "table_name" {
  value = aws_dynamodb_table.backup.name
}

output "table_arn" {
  value = aws_dynamodb_table.backup.arn
}

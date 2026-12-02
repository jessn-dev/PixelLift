variable "region" {
  description = "The one AWS region for every PixelLift resource. Must match the data stack."
  type        = string
}

variable "table_name" {
  description = "The backup table created by the data stack."
  type        = string
  default     = "pixellift-backup"
}

variable "backup_zip" {
  description = "The backup Lambda zip built by `cargo lambda build --release --arm64 --output-format zip`."
  type        = string
  default     = "../../target/lambda/backup/bootstrap.zip"
}

variable "kill_switch_zip" {
  description = "The kill-switch Lambda zip, built the same way."
  type        = string
  default     = "../../target/lambda/kill-switch/bootstrap.zip"
}

variable "auth_triggers_zip" {
  description = "The Sign in with Apple trigger Lambda zip, built the same way."
  type        = string
  default     = "../../target/lambda/auth-triggers/bootstrap.zip"
}

variable "apple_bundle_id" {
  description = "The app's bundle ID: the audience of its Sign in with Apple tokens."
  type        = string
  default     = "io.github.jessn-dev.WorkoutApp"
}

variable "apple_team_id" {
  description = "The Apple Developer team id: the issuer of the Sign in with Apple client secret."
  type        = string
  default     = "YV77HKFXAP"
}

variable "apple_key_id" {
  description = "The Sign in with Apple key's id. Empty until the key is made: account deletion then works but can't revoke Apple's grant (docs/runbooks/account-deletion.md)."
  type        = string
  default     = ""
}

variable "apple_key_parameter" {
  description = "The SSM SecureString parameter holding the Sign in with Apple key's PEM."
  type        = string
  default     = "/pixellift/apple-signin-key"
}

variable "kill_switch_threshold" {
  description = "Backup Lambda invocations in 5 minutes that trip the kill switch (D16). The drill lowers it to 10 and puts it back."
  type        = number
  default     = 100
}

variable "identity_mode" {
  description = "How the backup Lambda identifies callers: \"test\" (slice 0: test# + IAM ARN hash, synthetic data only) or \"cognito\" (the invited role plus a verified user-pool ID token). Stays \"test\" until the app can sign in."
  type        = string
  default     = "test"
  validation {
    condition     = contains(["test", "cognito"], var.identity_mode)
    error_message = "identity_mode must be \"test\" or \"cognito\"."
  }
}

variable "alarm_email" {
  description = "Optional address for alarm emails (alarms 1-3). Empty: no SNS topic is created."
  type        = string
  default     = ""
}

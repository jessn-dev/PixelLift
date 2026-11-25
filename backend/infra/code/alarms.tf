# Alarm budget (design, "Cost guardrail"): 7 of the 10 free standard alarm
# metrics (the 7th, for the sign-in triggers, is in auth_triggers.tf). No composite or anomaly-detection alarms.
#
# Alarm actions run on state transitions only. After the kill switch fires,
# re-enabling the function does not reset alarm 1; the metric evaluation does
# (docs/runbooks/kill-switch.md).

locals {
  notify = var.alarm_email == "" ? [] : [aws_sns_topic.alarms[0].arn]
}

# 1. The kill switch (D16).
resource "aws_cloudwatch_metric_alarm" "backup_calls" {
  alarm_name          = "pixellift-backup-calls"
  alarm_description   = "Kill switch: backup Lambda calls >= ${var.kill_switch_threshold} in 5 minutes. Invokes ${local.kill_switch_name}, which sets the backup Lambda's concurrency to 0."
  namespace           = "AWS/Lambda"
  metric_name         = "Invocations"
  dimensions          = { FunctionName = aws_lambda_function.backup.function_name }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = var.kill_switch_threshold
  comparison_operator = "GreaterThanOrEqualToThreshold"
  # No data while the app is idle; that must not count as breaching.
  treat_missing_data = "notBreaching"
  alarm_actions      = concat([aws_lambda_function.kill_switch.arn], local.notify)
}

# 2. Backup is failing.
resource "aws_cloudwatch_metric_alarm" "backup_errors" {
  alarm_name          = "pixellift-backup-errors"
  alarm_description   = "The backup Lambda returned function errors."
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  dimensions          = { FunctionName = aws_lambda_function.backup.function_name }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.notify
}

# 3. The kill switch itself failed silently.
resource "aws_cloudwatch_metric_alarm" "kill_switch_errors" {
  alarm_name          = "pixellift-kill-switch-errors"
  alarm_description   = "The kill-switch Lambda failed. The backup Lambda may still be running."
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  dimensions          = { FunctionName = aws_lambda_function.kill_switch.function_name }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.notify
}

# 4. Calls arriving while killed; Invocations does not count throttled calls.
resource "aws_cloudwatch_metric_alarm" "backup_throttles" {
  alarm_name          = "pixellift-backup-throttles"
  alarm_description   = "Calls to the backup Lambda were throttled (usually: the kill switch is on)."
  namespace           = "AWS/Lambda"
  metric_name         = "Throttles"
  dimensions          = { FunctionName = aws_lambda_function.backup.function_name }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
}

# 5. Signing or allowlist trouble, or probing.
resource "aws_cloudwatch_metric_alarm" "url_4xx" {
  alarm_name          = "pixellift-backup-url-4xx"
  alarm_description   = "Many 4xx responses from the backup Function URL: signing, allowlist or probing."
  namespace           = "AWS/Lambda"
  metric_name         = "Url4xxCount"
  dimensions          = { FunctionName = aws_lambda_function.backup.function_name }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 20
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
}

# 6. Log ingestion: a cost path the kill switch does not cover. Account-wide.
# 10 MB an hour, sustained, would pass the 5 GB monthly free allowance.
resource "aws_cloudwatch_metric_alarm" "log_bytes" {
  alarm_name          = "pixellift-log-incoming-bytes"
  alarm_description   = "CloudWatch Logs ingestion over 10 MB in an hour, account-wide."
  namespace           = "AWS/Logs"
  metric_name         = "IncomingBytes"
  statistic           = "Sum"
  period              = 3600
  evaluation_periods  = 1
  threshold           = 10 * 1024 * 1024
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
}

# Optional email (alarms 1-3). Confirm the subscription from the inbox.
resource "aws_sns_topic" "alarms" {
  count = var.alarm_email == "" ? 0 : 1
  name  = "pixellift-alarms"
}

data "aws_iam_policy_document" "alarms_topic" {
  count = var.alarm_email == "" ? 0 : 1
  statement {
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.alarms[0].arn]
    principals {
      type        = "Service"
      identifiers = ["cloudwatch.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_sns_topic_policy" "alarms" {
  count  = var.alarm_email == "" ? 0 : 1
  arn    = aws_sns_topic.alarms[0].arn
  policy = data.aws_iam_policy_document.alarms_topic[0].json
}

resource "aws_sns_topic_subscription" "alarm_email" {
  count     = var.alarm_email == "" ? 0 : 1
  topic_arn = aws_sns_topic.alarms[0].arn
  protocol  = "email"
  endpoint  = var.alarm_email
}

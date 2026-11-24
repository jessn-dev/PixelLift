output "backup_function_name" {
  value = aws_lambda_function.backup.function_name
}

output "backup_url" {
  description = "The backup Function URL (auth AWS_IAM)."
  value       = aws_lambda_function_url.backup.function_url
}

output "kill_switch_function_name" {
  value = aws_lambda_function.kill_switch.function_name
}

output "kill_switch_alarm" {
  value = aws_cloudwatch_metric_alarm.backup_calls.alarm_name
}

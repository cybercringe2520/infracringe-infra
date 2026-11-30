output "budget_name" {
  value = aws_budgets_budget.monthly.name
}

output "kill_switch_topic_arn" {
  value = aws_sns_topic.kill_switch.arn
}

output "kill_switch_function_name" {
  value = aws_lambda_function.kill_switch.function_name
}

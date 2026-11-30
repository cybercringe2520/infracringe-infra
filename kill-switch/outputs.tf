output "budget_name" {
  value = aws_budgets_budget.monthly.name
}

output "kill_switch_topic_arn" {
  value = aws_sns_topic.kill_switch.arn
}

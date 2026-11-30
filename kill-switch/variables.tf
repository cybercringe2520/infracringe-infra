variable "region" {
  type    = string
  default = "eu-north-1"
}

variable "project" {
  type    = string
  default = "infracringe"
}

variable "monthly_budget_usd" {
  description = "Monthly cost limit for the workload account, in USD"
  type        = number
  default     = 30
}

variable "kill_threshold_percent" {
  description = "Percentage of the budget at which the kill switch fires"
  type        = number
  default     = 100
}

variable "alert_email" {
  description = "Email address for budget warnings"
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.alert_email))
    error_message = "alert_email must be a valid email address."
  }
}

variable "dry_run" {
  description = "When true, the kill switch only logs what it would do. Set to true only for testing."
  type        = bool
  default     = false
}

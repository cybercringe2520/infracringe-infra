variable "project" {
  description = "Project name used in resource names"
  type        = string
  default     = "infracringe"
}

variable "domain_name" {
  description = "Apex domain served by CloudFront"
  type        = string
  default     = "infracringe.dev"

  validation {
    condition     = can(regex("^[a-z0-9-]+\\.[a-z]+$", var.domain_name))
    error_message = "domain_name must be an apex domain like infracringe.dev."
  }
}

variable "github_ci_role_name" {
  description = "IAM role (created in bootstrap) that GitHub Actions assumes on main in the app repo"
  type        = string
  default     = "infracringe-github-ecr-push"
}

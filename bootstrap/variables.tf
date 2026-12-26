variable "region" {
  description = "AWS Region for all resources (the only Region the SCP allows)"
  type        = string
  default     = "eu-north-1"
}

variable "project" {
  description = "Project name used in resource names and tags"
  type        = string
  default     = "infracringe"
}

variable "github_owner" {
  description = "GitHub user or organization that owns the app repository"
  type        = string
  default     = "cybercringe2520"
}

variable "github_app_repo" {
  description = "Repository whose CI may push images to ECR"
  type        = string
  default     = "infracringe-app"
}

variable "github_owner_id" {
  description = "Numeric GitHub ID of the owner account (part of the immutable OIDC subject)"
  type        = string
  default     = "231691845"
}

variable "github_app_repo_id" {
  description = "Numeric GitHub ID of the app repository (part of the immutable OIDC subject)"
  type        = string
  default     = "1454279371"
}

variable "domain_name" {
  description = "Apex domain of the site, registered at Porkbun and delegated to Route 53"
  type        = string
  default     = "infracringe.dev"

  validation {
    condition     = can(regex("^[a-z0-9-]+\\.[a-z]+$", var.domain_name))
    error_message = "domain_name must be an apex domain such as infracringe.dev."
  }
}

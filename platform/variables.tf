variable "region" {
  type    = string
  default = "eu-north-1"
}

variable "project" {
  type    = string
  default = "infracringe"
}

variable "vpc_cidr" {
  description = "Address range of the VPC"
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrnetmask(var.vpc_cidr))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block, for example 10.20.0.0/16."
  }
}

variable "az_count" {
  description = "Number of availability zones to use (EKS and RDS need at least 2)"
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 3
    error_message = "az_count must be 2 or 3 (eu-north-1 has 3 zones)."
  }
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version (from aws eks describe-cluster-versions)"
  type        = string
  default     = "1.37"

  validation {
    condition     = can(regex("^1\\.[0-9]+$", var.kubernetes_version))
    error_message = "kubernetes_version must look like 1.37."
  }
}

variable "admin_cidr" {
  description = "Your public IP as a /32, the only address allowed to reach the EKS API"
  type        = string

  validation {
    condition     = can(cidrnetmask(var.admin_cidr))
    error_message = "admin_cidr must be a CIDR block, for example 203.0.113.7/32."
  }
}

variable "node_instance_types" {
  description = "Graviton (arm64) instance types for the spot node group; several types make spot capacity easier to find"
  type        = list(string)
  default     = ["t4g.medium", "t4g.large"]
}

variable "node_desired_size" {
  type    = number
  default = 2
}

variable "node_min_size" {
  type    = number
  default = 1
}

variable "node_max_size" {
  type    = number
  default = 3
}

variable "postgres_version" {
  description = "PostgreSQL major version; RDS picks and upgrades the minor version"
  type        = string
  default     = "17"

  validation {
    condition     = can(regex("^[0-9]+$", var.postgres_version))
    error_message = "postgres_version must be a major version only, for example 17."
  }
}

variable "db_instance_class" {
  type    = string
  default = "db.t4g.micro"
}


variable "domain_name" {
  description = "Apex domain with the Route 53 zone created by bootstrap"
  type        = string
  default     = "infracringe.dev"
}

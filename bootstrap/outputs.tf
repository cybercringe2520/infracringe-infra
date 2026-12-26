output "state_bucket" {
  description = "Name of the S3 bucket that stores Terraform state"
  value       = aws_s3_bucket.state.bucket
}

output "ecr_repository_urls" {
  description = "ECR repository URLs, by image name"
  value       = { for name, repo in aws_ecr_repository.app : name => repo.repository_url }
}

output "github_ecr_push_role_arn" {
  description = "Role ARN for aws-actions/configure-aws-credentials in infracringe-app CI"
  value       = aws_iam_role.github_ecr_push.arn
}

output "route53_zone_id" {
  description = "Hosted zone ID of infracringe.dev, used by ACM validation and ExternalDNS"
  value       = aws_route53_zone.main.zone_id
}

output "route53_name_servers" {
  description = "Set these four as the authoritative name servers for infracringe.dev at Porkbun"
  value       = aws_route53_zone.main.name_servers
}

output "acm_certificate_arn" {
  description = "ARN of the validated certificate for infracringe.dev and *.infracringe.dev, used by the ALB"
  value       = aws_acm_certificate_validation.main.certificate_arn
}

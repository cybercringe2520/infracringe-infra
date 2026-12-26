output "site_bucket" {
  description = "S3 bucket the CI uploads web/out to"
  value       = aws_s3_bucket.site.bucket
}

output "cloudfront_distribution_id" {
  description = "Distribution ID for cache invalidation"
  value       = aws_cloudfront_distribution.site.id
}

output "cloudfront_domain_name" {
  description = "Default CloudFront hostname"
  value       = aws_cloudfront_distribution.site.domain_name
}

output "site_certificate_arn" {
  description = "us-east-1 ACM certificate used by CloudFront"
  value       = aws_acm_certificate.site.arn
}

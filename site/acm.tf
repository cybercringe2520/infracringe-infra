# Certificate for CloudFront. No validation records here: ACM validation tokens
# are per domain and account, not per region, so the CNAMEs created by
# bootstrap/acm.tf for infracringe.dev and *.infracringe.dev validate this one too.
resource "aws_acm_certificate" "site" {
  provider = aws.us_east_1

  domain_name               = var.domain_name
  subject_alternative_names = ["*.${var.domain_name}"]
  validation_method         = "DNS"
  key_algorithm             = "RSA_2048"

  lifecycle {
    create_before_destroy = true
  }
}

# Waits until ACM sees the existing CNAMEs and issues the certificate
resource "aws_acm_certificate_validation" "site" {
  provider = aws.us_east_1

  certificate_arn = aws_acm_certificate.site.arn

  timeouts {
    create = "15m"
  }
}

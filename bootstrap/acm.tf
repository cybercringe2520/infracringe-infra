# Public TLS certificate for the apex and one level of subdomains.
# Used by the ALB in eu-north-1. Free, and ACM renews it automatically
# as long as the DNS validation record below stays in the zone.
resource "aws_acm_certificate" "main" {
  domain_name               = var.domain_name          # infracringe.dev
  subject_alternative_names = ["*.${var.domain_name}"] # *.infracringe.dev
  validation_method         = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

# DNS validation: ACM gives a CNAME per name; we publish it in our own zone.
# The apex and the wildcard get the SAME CNAME, so the two map entries
# point at one record and allow_overwrite lets the second one succeed.
resource "aws_route53_record" "acm_validation" {
  for_each = {
    for dvo in aws_acm_certificate.main.domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      type   = dvo.resource_record_type
      record = dvo.resource_record_value
    }
  }

  zone_id         = aws_route53_zone.main.zone_id
  name            = each.value.name
  type            = each.value.type
  ttl             = 300
  records         = [each.value.record]
  allow_overwrite = true
}

# Waits until ACM sees the records and the certificate is ISSUED.
resource "aws_acm_certificate_validation" "main" {
  certificate_arn         = aws_acm_certificate.main.arn
  validation_record_fqdns = [for r in aws_route53_record.acm_validation : r.fqdn]
}

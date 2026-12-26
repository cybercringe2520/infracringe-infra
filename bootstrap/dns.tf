# Public hosted zone for infracringe.dev. Lives in bootstrap so its name
# servers never change: Porkbun points at these four servers once.
resource "aws_route53_zone" "main" {
  name    = var.domain_name # infracringe.dev
  comment = "Public zone for ${var.domain_name}, delegated from Porkbun"

  lifecycle {
    prevent_destroy = true
  }
}

# CAA: only Amazon (ACM) may issue certificates for infracringe.dev,
# including wildcards like *.infracringe.dev. Any other CA must refuse.
resource "aws_route53_record" "caa" {
  zone_id = aws_route53_zone.main.zone_id
  name    = var.domain_name # infracringe.dev
  type    = "CAA"
  ttl     = 3600
  records = [
    "0 issue \"amazon.com\"",
    "0 issuewild \"amazon.com\"",
  ]
}

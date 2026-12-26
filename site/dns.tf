# Zone created and kept by bootstrap/dns.tf
data "aws_route53_zone" "main" {
  name = var.domain_name
}

locals {
  site_records = {
    for pair in setproduct([var.domain_name, "www.${var.domain_name}"], ["A", "AAAA"]) :
    "${pair[0]}-${pair[1]}" => { name = pair[0], type = pair[1] }
  }
}

# Alias records: free, no TTL, follow CloudFront's IPs automatically
resource "aws_route53_record" "site" {
  for_each = local.site_records

  zone_id = data.aws_route53_zone.main.zone_id
  name    = each.value.name
  type    = each.value.type

  alias {
    name                   = aws_cloudfront_distribution.site.domain_name
    zone_id                = aws_cloudfront_distribution.site.hosted_zone_id
    evaluate_target_health = false
  }
}

# IAM for the two controllers that publish the API at api.<domain>:
# - AWS Load Balancer Controller creates an ALB from a Kubernetes Gateway
# - ExternalDNS points api.<domain> at that ALB in Route 53
# Both get AWS credentials through EKS Pod Identity, like External Secrets.

# Zone created and kept by bootstrap/dns.tf
data "aws_route53_zone" "main" {
  name = var.domain_name
}

# --- AWS Load Balancer Controller (kube-system/aws-load-balancer-controller) ---

resource "aws_iam_role" "lb_controller" {
  name               = "${var.project}-aws-load-balancer-controller"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_assume.json
}

# Official policy for LBC v3.6.3 (docs/install/iam_policy.json in the LBC repo), unchanged.
# Update this file together with the chart version.
resource "aws_iam_role_policy" "lb_controller" {
  name   = "aws-load-balancer-controller"
  role   = aws_iam_role.lb_controller.id
  policy = file("${path.module}/policies/aws-load-balancer-controller-v3.6.3.json")
}

resource "aws_eks_pod_identity_association" "lb_controller" {
  cluster_name    = aws_eks_cluster.main.name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller"
  role_arn        = aws_iam_role.lb_controller.arn
}

# --- ExternalDNS (external-dns/external-dns) ---

resource "aws_iam_role" "external_dns" {
  name               = "${var.project}-external-dns"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_assume.json
}

data "aws_iam_policy_document" "external_dns" {
  # Write only in our own zone
  statement {
    sid       = "ChangeRecordsInProjectZone"
    actions   = ["route53:ChangeResourceRecordSets"]
    resources = [data.aws_route53_zone.main.arn]
  }

  # Read-only discovery; Route 53 has no resource-level scoping for these
  statement {
    sid = "ListZonesAndRecords"
    actions = [
      "route53:ListHostedZones",
      "route53:ListResourceRecordSets",
      "route53:ListTagsForResources",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "external_dns" {
  name   = "route53-project-zone"
  role   = aws_iam_role.external_dns.id
  policy = data.aws_iam_policy_document.external_dns.json
}

resource "aws_eks_pod_identity_association" "external_dns" {
  cluster_name    = aws_eks_cluster.main.name
  namespace       = "external-dns"
  service_account = "external-dns"
  role_arn        = aws_iam_role.external_dns.arn
}

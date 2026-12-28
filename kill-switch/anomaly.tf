# Cost Anomaly Detection: AWS learns the normal daily spend per service
# and emails when a service costs noticeably more than usual.
# Slow by design (billing data lags up to a day); the budget and kill switch
# are the hard limit, this is the early warning.

# One monitor that tracks every AWS service separately
resource "aws_ce_anomaly_monitor" "services" {
  name              = "${var.project}-services"
  monitor_type      = "DIMENSIONAL"
  monitor_dimension = "SERVICE"
}

# Daily email for anomalies with a total impact of at least 1 USD.
# Email supports DAILY or WEEKLY only; IMMEDIATE needs SNS, and the existing
# SNS topic triggers the kill switch, so it must not be reused here.
resource "aws_ce_anomaly_subscription" "email" {
  name             = "${var.project}-anomalies"
  frequency        = "DAILY"
  monitor_arn_list = [aws_ce_anomaly_monitor.services.arn]

  subscriber {
    type    = "EMAIL"
    address = var.alert_email
  }

  threshold_expression {
    dimension {
      key           = "ANOMALY_TOTAL_IMPACT_ABSOLUTE"
      match_options = ["GREATER_THAN_OR_EQUAL"]
      values        = ["1"]
    }
  }
}

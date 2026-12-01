data "archive_file" "kill_switch" {
  type        = "zip"
  source_file = "${path.module}/lambda/kill_switch.py"
  output_path = "${path.module}/build/kill_switch.zip"
}

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_iam_role" "kill_switch" {
  name               = "${var.project}-kill-switch-lambda"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

locals {
  account_id = data.aws_caller_identity.current.account_id
}

data "aws_iam_policy_document" "kill_switch" {
  statement {
    sid       = "WriteOwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.kill_switch.arn}:*"]
  }

  # CHANGED: added ec2:DescribeAddresses
  statement {
    sid = "ListEverywhere"
    actions = [
      "eks:ListClusters",
      "ec2:DescribeNatGateways",
      "ec2:DescribeAddresses",
      "rds:DescribeDBInstances",
    ]
    resources = ["*"]
  }

  statement {
    sid = "ScaleNodeGroups"
    actions = [
      "eks:ListNodegroups",
      "eks:DescribeNodegroup",
      "eks:UpdateNodegroupConfig",
    ]
    resources = [
      "arn:aws:eks:${var.region}:${local.account_id}:cluster/*",
      "arn:aws:eks:${var.region}:${local.account_id}:nodegroup/*",
    ]
  }

  statement {
    sid       = "DeleteTaggedNatGateways"
    actions   = ["ec2:DeleteNatGateway"]
    resources = ["arn:aws:ec2:${var.region}:${local.account_id}:natgateway/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"
      values   = [var.project]
    }
  }

  # NEW: release Elastic IPs, only when tagged for this project
  statement {
    sid       = "ReleaseTaggedElasticIps"
    actions   = ["ec2:ReleaseAddress"]
    resources = ["arn:aws:ec2:${var.region}:${local.account_id}:elastic-ip/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"
      values   = [var.project]
    }
  }

  statement {
    sid       = "StopDatabases"
    actions   = ["rds:StopDBInstance"]
    resources = ["arn:aws:rds:${var.region}:${local.account_id}:db:*"]
  }
}

resource "aws_iam_role_policy" "kill_switch" {
  name   = "kill-switch"
  role   = aws_iam_role.kill_switch.id
  policy = data.aws_iam_policy_document.kill_switch.json
}

resource "aws_cloudwatch_log_group" "kill_switch" {
  name              = "/aws/lambda/${var.project}-kill-switch"
  retention_in_days = 30
}

resource "aws_lambda_function" "kill_switch" {
  function_name    = "${var.project}-kill-switch"
  role             = aws_iam_role.kill_switch.arn
  runtime          = "python3.13"
  handler          = "kill_switch.handler"
  architectures    = ["arm64"]
  filename         = data.archive_file.kill_switch.output_path
  source_code_hash = data.archive_file.kill_switch.output_base64sha256
  timeout          = 300 # CHANGED: was 120; the EIP step waits for NAT deletion
  memory_size      = 128

  environment {
    variables = {
      PROJECT_TAG = var.project
      DRY_RUN     = tostring(var.dry_run)
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.kill_switch,
    aws_iam_role_policy.kill_switch,
  ]
}

resource "aws_lambda_permission" "allow_sns" {
  statement_id  = "AllowInvokeFromKillSwitchTopic"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.kill_switch.function_name
  principal     = "sns.amazonaws.com"
  source_arn    = aws_sns_topic.kill_switch.arn
}

resource "aws_sns_topic_subscription" "kill_switch_lambda" {
  topic_arn = aws_sns_topic.kill_switch.arn
  protocol  = "lambda"
  endpoint  = aws_lambda_function.kill_switch.arn

  depends_on = [aws_lambda_permission.allow_sns]
}

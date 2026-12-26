provider "aws" {
  region = "eu-north-1"

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform"
      Root      = "site"
    }
  }
}

# CloudFront only accepts ACM certificates from us-east-1
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform"
      Root      = "site"
    }
  }
}

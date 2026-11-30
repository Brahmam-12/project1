terraform {
  required_version = ">= 1.10" # use_lockfile needs 1.10+

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0" # any 6.x, never a breaking 7.0
    }
  }

  # NO variables allowed here. bucket + region are given at init:
  #   terraform init -backend-config="bucket=<state_bucket output of bootstrap>" -backend-config="region=ap-south-1"
  backend "s3" {
    key          = "task-api/terraform.tfstate"
    encrypt      = true
    use_lockfile = true # lock file in S3, no DynamoDB needed
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform"
    }
  }
}

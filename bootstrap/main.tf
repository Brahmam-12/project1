# =============================================================================
# BOOTSTRAP - run ONCE from your laptop with your own AWS login.
# Creates what must exist BEFORE any pipeline can log in to AWS:
#   1. S3 bucket for the Terraform state of infra/
#   2. GitHub OIDC provider ("AWS trusts GitHub's tokens")
#   3. Terraform role - used by the infra pipeline to create/delete VPC, EKS, ECR...
#
# State of THIS folder stays local (bootstrap/terraform.tfstate, gitignored).
# Do not lose it - or re-import the resources if you do.
# =============================================================================

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform-bootstrap"
    }
  }
}

# Your AWS account ID - used to make the bucket name globally unique
data "aws_caller_identity" "current" {}

# -----------------------------------------------------------------------------
# 1. State bucket
# -----------------------------------------------------------------------------
resource "aws_s3_bucket" "tfstate" {
  bucket = "tfstate-${var.project}-${data.aws_caller_identity.current.account_id}"
}

# Keeps old versions of the state file -> you can recover from a broken state
resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# The state contains secrets in plain text -> never public
resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket                  = aws_s3_bucket.tfstate.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# -----------------------------------------------------------------------------
# 2. GitHub OIDC provider - one per AWS account.
# If it already exists (e.g. from another project), apply fails with
# "EntityAlreadyExists" -> import it:
#   terraform import aws_iam_openid_connect_provider.github arn:aws:iam::<acct>:oidc-provider/token.actions.githubusercontent.com
# -----------------------------------------------------------------------------
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"] # the "aud" claim in GitHub's token
}

# -----------------------------------------------------------------------------
# 3. Terraform role (ADMIN) - only the main branch of your repo may use it
# -----------------------------------------------------------------------------
resource "aws_iam_role" "terraform" {
  name                 = "gha-${var.project}-terraform"
  max_session_duration = 3600 # temporary credentials live 1 hour max

  # WHO may use this role
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          # Exact match, a list = "any of these". A PR or another branch gets nothing.
          #   ref:refs/heads/main -> infra.yaml "plan" job (no environment)
          #   environment:infra   -> infra.yaml "apply" job (environment: infra, needs your approval)
          "token.actions.githubusercontent.com:sub" = [
            "repo:${var.github_repo}:ref:refs/heads/main",
            "repo:${var.github_repo}:environment:infra",
          ]
        }
      }
    }]
  })
}

# WHAT it may do: everything - it creates VPC, EKS, IAM roles...
resource "aws_iam_role_policy_attachment" "terraform_admin" {
  role       = aws_iam_role.terraform.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

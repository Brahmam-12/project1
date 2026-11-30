# Copy these after `terraform apply`

# -> terraform init -backend-config="bucket=<this>" in infra/
output "state_bucket" {
  value = aws_s3_bucket.tfstate.bucket
}

# -> GitHub repo variable AWS_TERRAFORM_ROLE_ARN (used by the infra pipeline)
output "terraform_role_arn" {
  value = aws_iam_role.terraform.arn
}

output "oidc_provider_arn" {
  value = aws_iam_openid_connect_provider.github.arn
}

# Copy these into GitHub -> Settings -> Secrets and variables -> Actions -> Variables

output "ecr_repository_url" { # -> ECR_REPOSITORY
  value = aws_ecr_repository.this.repository_url
}

output "deploy_role_arn" { # -> AWS_DEPLOY_ROLE_ARN (used by cd.yml)
  value = aws_iam_role.deploy.arn
}

output "cluster_name" { # -> EKS_CLUSTER
  value = module.eks.cluster_name
}

output "configure_kubectl" {
  value = "aws eks update-kubeconfig --name ${module.eks.cluster_name} --region ${var.region}"
}

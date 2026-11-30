# =============================================================================
# DEPLOY ROLE - used by cd.yml: push the image to ECR + helm upgrade on EKS.
# Lives HERE (not in bootstrap) because it points to ECR and EKS, which are
# created in this folder.
# =============================================================================

# The OIDC provider was created by bootstrap/ -> only READ it here (data, not resource)
data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

# 1. The role + WHO may use it
resource "aws_iam_role" "deploy" {
  name                 = "gha-${var.project}-deploy"
  max_session_duration = 3600 # temporary credentials live 1 hour max

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = data.aws_iam_openid_connect_provider.github.arn }
      Condition = {
        # Token must be meant for AWS STS
        StringEquals = { "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com" }
        # Token must come from MY repo (any branch / environment).
        # Without this, ANY GitHub repo in the world could use the role!
        StringLike = { "token.actions.githubusercontent.com:sub" = "repo:${var.github_repo}:*" }
      }
    }]
  })
}

# 2. WHAT the role may do (least privilege) - attached TO the role
resource "aws_iam_role_policy" "deploy" {
  name = "ecr-push-eks-describe"
  role = aws_iam_role.deploy.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # docker login to ECR - this action cannot be limited to one repository
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        # push + pull, ONLY to the task-api repository
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
          "ecr:BatchGetImage",
          "ecr:DescribeImages",
        ]
        Resource = aws_ecr_repository.this.arn
      },
      {
        # aws eks update-kubeconfig needs this.
        # What it may do INSIDE Kubernetes = the access entry in eks.tf
        Effect   = "Allow"
        Action   = "eks:DescribeCluster"
        Resource = module.eks.cluster_arn
      },
    ]
  })
}

















# # WHO may assume the role (trust policy)
# data "aws_iam_policy_document" "github_trust" {
#   statement {
#     actions = ["sts:AssumeRoleWithWebIdentity"]

#     principals {
#       type        = "Federated"
#       identifiers = [aws_iam_openid_connect_provider.github.arn]
#     }

#     # Token must be meant for AWS STS
#     condition {
#       test     = "StringEquals"
#       variable = "token.actions.githubusercontent.com:aud"
#       values   = ["sts.amazonaws.com"]
#     }

#     # Token must come from MY repo. Without this, ANY GitHub repo in the world could assume the role!
#     # ":*" = any branch / PR / environment (e.g. repo:Brahmam-12/project1:environment:prod)
#     condition {
#       test     = "StringLike"
#       variable = "token.actions.githubusercontent.com:sub"
#       values   = ["repo:${var.github_repo}:*"]
#     }
#   }
# }

# resource "aws_iam_role" "github_actions" {
#   name               = "gha-${var.project}"
#   assume_role_policy = data.aws_iam_policy_document.github_trust.json
#   max_session_duration = 3600 # credentials live 1 hour max
# }

# # WHAT the role may do (least privilege)
# data "aws_iam_policy_document" "github_permissions" {
#   # docker login to ECR - this action does not support a specific resource
#   statement {
#     actions   = ["ecr:GetAuthorizationToken"]
#     resources = ["*"]
#   }

#   # push + pull, but ONLY to the task-api repository
#   statement {
#     actions = [
#       "ecr:BatchCheckLayerAvailability",
#       "ecr:InitiateLayerUpload",
#       "ecr:UploadLayerPart",
#       "ecr:CompleteLayerUpload",
#       "ecr:PutImage",
#       "ecr:BatchGetImage",
#       "ecr:DescribeImages",
#     ]
#     resources = [aws_ecr_repository.this.arn]
#   }

#   # aws eks update-kubeconfig needs this. What it may do INSIDE k8s = access entry in eks.tf
#   statement {
#     actions   = ["eks:DescribeCluster"]
#     resources = [module.eks.cluster_arn]
#   }
# }

# resource "aws_iam_role_policy" "github_actions" {
#   name   = "ecr-push-eks-describe"
#   role   = aws_iam_role.github_actions.id
#   policy = data.aws_iam_policy_document.github_permissions.json
# }
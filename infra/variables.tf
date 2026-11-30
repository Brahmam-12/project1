variable "region" {
  type    = string
  default = "ap-south-1"
}

variable "project" {
  description = "Name for ECR repo, EKS cluster, VPC, IAM role"
  type        = string
  default     = "task-api"
}

variable "github_repo" {
  description = "owner/name of the repo allowed to assume the deploy role"
  type        = string
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "One per AZ - for the NAT gateway and internet-facing load balancers"
  type        = list(string)
  default     = ["10.0.0.0/24", "10.0.1.0/24"]
}

variable "private_subnet_cidrs" {
  description = "One per AZ - for the EKS nodes"
  type        = list(string)
  default     = ["10.0.10.0/24", "10.0.11.0/24"]
}

variable "kubernetes_version" {
  description = "Check supported: aws eks describe-cluster-versions --region ap-south-1"
  type        = string
  default     = "1.35"
}

variable "node_instance_type" {
  type    = string
  default = "t3.medium"
}

variable "cluster_admin_arns" {
  description = <<-EOT
    IAM users/roles that get kubectl admin on the cluster (e.g. YOUR IAM user).
    Needed when the PIPELINE runs terraform: then the "creator" is the terraform role, not you.
    Leave empty when you run terraform from your laptop (you are the creator = admin already;
    adding yourself here too would fail with "access entry already exists").
  EOT
  type        = list(string)
  default     = []
}

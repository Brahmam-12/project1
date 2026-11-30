# =============================================================================
# NETWORK - official module terraform-aws-modules/vpc/aws
# It creates the same ~15 resources you wrote by hand
# (see docs/terraform-handwritten/vpc.tf):
#   VPC, 2 public + 2 private subnets, internet gateway, Elastic IP,
#   NAT gateway, route tables + associations.
# Inputs: https://registry.terraform.io/modules/terraform-aws-modules/vpc/aws
# =============================================================================

# DATA = READ from AWS: which availability zones exist in ap-south-1?
data "aws_availability_zones" "available" {
  state = "available"
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = var.project
  cidr = var.vpc_cidr # 10.0.0.0/16

  # First 2 AZs: ap-south-1a, ap-south-1b
  azs             = slice(data.aws_availability_zones.available.names, 0, 2)
  public_subnets  = var.public_subnet_cidrs  # 10.0.0.0/24,  10.0.1.0/24
  private_subnets = var.private_subnet_cidrs # 10.0.10.0/24, 10.0.11.0/24

  # NAT gateway: sits in a public subnet, used ONLY by the private subnets
  enable_nat_gateway = true
  single_nat_gateway = true # ONE NAT for both AZs = cheaper (prod: one per AZ)

  enable_dns_hostnames = true # EKS nodes need DNS names

  # Tell Kubernetes which subnets to use for load balancers
  public_subnet_tags  = { "kubernetes.io/role/elb" = "1" }
  private_subnet_tags = { "kubernetes.io/role/internal-elb" = "1" }
}

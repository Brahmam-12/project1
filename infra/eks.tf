# =============================================================================
# EKS - official module terraform-aws-modules/eks/aws (v21)
# It creates the same pieces you wrote by hand (see docs/terraform-handwritten/eks.tf):
#   cluster IAM role + policy, cluster, node IAM role + 3 policies,
#   node group, access entries - plus security groups and a KMS key for secrets.
# Inputs: https://registry.terraform.io/modules/terraform-aws-modules/eks/aws
# =============================================================================

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = var.project
  kubernetes_version = var.kubernetes_version

  endpoint_public_access = true # kubectl from your laptop + GitHub runners

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets # nodes in PRIVATE subnets (internet via NAT)

  # The module does not install add-ons unless you list them
  addons = {
    vpc-cni    = { before_compute = true } # pod networking - must exist before the nodes
    kube-proxy = {}
    coredns    = {}
  }

  # Node group (the module creates the node IAM role + its 3 policies)
  eks_managed_node_groups = {
    default = {
      instance_types = [var.node_instance_type] # t3.medium
      ami_type       = "AL2023_x86_64_STANDARD"
      min_size       = 2
      max_size       = 3
      desired_size   = 2
    }
  }

  # ---------------------------------------------------------------------------
  # Access entries = who may do what INSIDE Kubernetes
  # ---------------------------------------------------------------------------
  enable_cluster_creator_admin_permissions = true # whoever runs terraform = admin

  access_entries = merge(
    # Deploy role (cd.yml): may deploy ONLY in dev, staging, prod
    {
      github_deploy = {
        principal_arn = aws_iam_role.deploy.arn
        policy_associations = {
          deploy = {
            policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"
            access_scope = {
              type       = "namespace"
              namespaces = ["dev", "staging", "prod"]
            }
          }
        }
      }
    },
    # Extra admins (e.g. your IAM user when the PIPELINE runs terraform)
    {
      for i, arn in var.cluster_admin_arns : "admin_${i}" => {
        principal_arn = arn
        policy_associations = {
          admin = {
            policy_arn   = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
            access_scope = { type = "cluster" }
          }
        }
      }
    }
  )
}

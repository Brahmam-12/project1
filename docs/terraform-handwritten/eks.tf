# # =============================================================================
# # EKS - written by hand (no module) so every piece is visible.
# #
# #   1. Cluster role  -> lets the EKS SERVICE manage AWS things for the cluster
# #   2. Cluster       -> the Kubernetes control plane (AWS runs it for you)
# #   3. Node role     -> lets the EC2 WORKER NODES join the cluster + pull images
# #   4. Node group    -> 2 EC2 machines where your pods actually run
# #   5. Access        -> who may use kubectl, and where
# #
# # Default add-ons (vpc-cni, kube-proxy, coredns) are installed by EKS automatically.
# # =============================================================================

# # ---------------------------------------------------------------------------
# # 1. Cluster IAM role - WHO: the EKS service itself
# # ---------------------------------------------------------------------------
# resource "aws_iam_role" "cluster" {
#   name = "${var.project}-eks-cluster"

#   assume_role_policy = jsonencode({
#     Version = "2012-10-17"
#     Statement = [{
#       Effect    = "Allow"
#       Action    = ["sts:AssumeRole", "sts:TagSession"]
#       Principal = { Service = "eks.amazonaws.com" } # only the EKS service may use this role
#     }]
#   })
# }

# # AWS ready-made policy -> attachment (see the managed vs inline explanation in iam.tf)
# resource "aws_iam_role_policy_attachment" "cluster" {
#   role       = aws_iam_role.cluster.name
#   policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
# }

# # ---------------------------------------------------------------------------
# # 2. The cluster (control plane)
# # ---------------------------------------------------------------------------
# resource "aws_eks_cluster" "this" {
#   name     = var.project
#   version  = var.kubernetes_version
#   role_arn = aws_iam_role.cluster.arn

#   vpc_config {
#     subnet_ids             = aws_subnet.private[*].id # [*] = IDs of ALL private subnets
#     endpoint_public_access = true                     # kubectl from your laptop + GitHub runners
#   }

#   access_config {
#     authentication_mode                         = "API" # use access entries (step 5), not the old aws-auth ConfigMap
#     bootstrap_cluster_creator_admin_permissions = true  # whoever runs terraform = cluster admin
#   }

#   # The role needs its policy BEFORE the cluster is created (and deleted AFTER it)
#   depends_on = [aws_iam_role_policy_attachment.cluster]
# }

# # ---------------------------------------------------------------------------
# # 3. Node IAM role - WHO: the EC2 worker machines
# # ---------------------------------------------------------------------------
# resource "aws_iam_role" "node" {
#   name = "${var.project}-eks-node"

#   assume_role_policy = jsonencode({
#     Version = "2012-10-17"
#     Statement = [{
#       Effect    = "Allow"
#       Action    = "sts:AssumeRole"
#       Principal = { Service = "ec2.amazonaws.com" } # only EC2 machines may use this role
#     }]
#   })
# }

# # 3 AWS ready-made policies every EKS node needs
# resource "aws_iam_role_policy_attachment" "node_worker" { # join the cluster
#   role       = aws_iam_role.node.name
#   policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
# }

# resource "aws_iam_role_policy_attachment" "node_cni" { # give pods IP addresses
#   role       = aws_iam_role.node.name
#   policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
# }

# resource "aws_iam_role_policy_attachment" "node_ecr" { # pull images from ECR
#   role       = aws_iam_role.node.name
#   policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
# }

# # ---------------------------------------------------------------------------
# # 4. Node group - the EC2 machines where pods run
# # ---------------------------------------------------------------------------
# resource "aws_eks_node_group" "this" {
#   cluster_name    = aws_eks_cluster.this.name
#   node_group_name = "default"
#   node_role_arn   = aws_iam_role.node.arn
#   subnet_ids      = aws_subnet.private[*].id # nodes in PRIVATE subnets (internet via NAT)

#   instance_types = [var.node_instance_type] # t3.medium
#   ami_type       = "AL2023_x86_64_STANDARD"  # Amazon Linux 2023

#   scaling_config {
#     desired_size = 2
#     min_size     = 2
#     max_size     = 3
#   }

#   # Nodes need their policies BEFORE they start (else they can't join the cluster)
#   depends_on = [
#     aws_iam_role_policy_attachment.node_worker,
#     aws_iam_role_policy_attachment.node_cni,
#     aws_iam_role_policy_attachment.node_ecr,
#   ]
# }

# # ---------------------------------------------------------------------------
# # 5. Access entries - who may do what INSIDE Kubernetes
# #    Entry       = "this IAM role/user may talk to the cluster"
# #    Association = "...and gets THESE Kubernetes rights, in THIS scope"
# # ---------------------------------------------------------------------------

# # The deploy role (cd.yml): may deploy ONLY in dev, staging, prod
# resource "aws_eks_access_entry" "deploy" {
#   cluster_name  = aws_eks_cluster.this.name
#   principal_arn = aws_iam_role.deploy.arn
# }

# resource "aws_eks_access_policy_association" "deploy" {
#   cluster_name  = aws_eks_cluster.this.name
#   principal_arn = aws_iam_role.deploy.arn
#   policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"

#   access_scope {
#     type       = "namespace"
#     namespaces = ["dev", "staging", "prod"]
#   }

#   depends_on = [aws_eks_access_entry.deploy]
# }

# # Extra admins (e.g. your IAM user when the PIPELINE runs terraform).
# # for_each = one copy per ARN in the list (empty list = nothing created)
# resource "aws_eks_access_entry" "admin" {
#   for_each = toset(var.cluster_admin_arns)

#   cluster_name  = aws_eks_cluster.this.name
#   principal_arn = each.value
# }

# resource "aws_eks_access_policy_association" "admin" {
#   for_each = toset(var.cluster_admin_arns)

#   cluster_name  = aws_eks_cluster.this.name
#   principal_arn = each.value
#   policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

#   access_scope {
#     type = "cluster" # everywhere
#   }

#   depends_on = [aws_eks_access_entry.admin]
# }

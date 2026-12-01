# Only values that differ from the defaults in variables.tf
# Format of the OIDC sub claim: <owner>@<owner-id>/<repo>@<repo-id>
github_repo = "Brahmam-12@98756307/project1@1470062922"

# Fill in when the pipeline runs terraform (aws sts get-caller-identity -> Arn):
cluster_admin_arns = ["arn:aws:iam::913190921516:user/adminUser"]

# Account is on the AWS Free plan -> only free-tier-eligible types can launch
# (t3.medium fails: "instance type is not eligible for Free Tier").
# c7i-flex.large = 2 vCPU / 4 GB, x86 - same size as t3.medium.
node_instance_type = "c7i-flex.large"

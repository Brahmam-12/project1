# Only values that differ from the defaults in variables.tf
# Format of the OIDC sub claim: <owner>@<owner-id>/<repo>@<repo-id>
github_repo = "Brahmam-12@98756307/project1@1470062922"

# Fill in when the pipeline runs terraform (aws sts get-caller-identity -> Arn):
# cluster_admin_arns = ["arn:aws:iam::<account-id>:user/<your-user>"]

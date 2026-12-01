variable "region" {
  type    = string
  default = "ap-south-1"
}

variable "project" {
  description = "Used in the bucket name and the role name"
  type        = string
  default     = "task-api"
}

variable "github_repo" {
  description = "owner/name of the repo allowed to assume the Terraform role"
  type        = string
  # GitHub puts the immutable IDs in the token's sub claim: <owner>@<owner-id>/<repo>@<repo-id>
  # (seen in CloudTrail: repo:Brahmam-12@98756307/project1@1470062922:ref:refs/heads/main)
  default = "Brahmam-12@98756307/project1@1470062922"
}

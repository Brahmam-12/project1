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
  default     = "Brahmam-12/project1"
}

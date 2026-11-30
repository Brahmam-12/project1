resource "aws_ecr_repository" "this" {
  name                 = var.project
  image_tag_mutability = "IMMUTABLE" # tag abc1234 can never be overwritten
  force_delete         = true        # lets terraform destroy delete it WITH images (lab only)

  image_scanning_configuration {
    scan_on_push = true
  }
}

# The policy must be JSON, not text -> jsonencode() turns HCL into JSON
resource "aws_ecr_lifecycle_policy" "this" {
  repository = aws_ecr_repository.this.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "keep only the last 30 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 30
      }
      action = { type = "expire" }
    }]
  })
}

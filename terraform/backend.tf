# Remote Backend Configuration (S3 + DynamoDB)
#
# Uncomment the block below after creating the S3 bucket and DynamoDB table.
# See README.md for bootstrap instructions.
#
# terraform {
#   backend "s3" {
#     bucket         = "simpletimeservice-tfstate"
#     key            = "simpletimeservice/terraform.tfstate"
#     region         = "us-east-1"
#     dynamodb_table = "terraform-locks"
#     encrypt        = true
#   }
# }

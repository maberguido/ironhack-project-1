terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket         = "gm-voting-app-tfstate-686699774218"
    key            = "infra/terraform.tfstate"
    region         = "eu-central-1"
    dynamodb_table = "gm-voting-app-tf-lock"
    encrypt        = true
  }
}

provider "aws" {
  region = "eu-central-1"

  default_tags {
    tags = {
      Project = "gm-voting-app"
      Owner   = "guidomartini"
    }
  }
}
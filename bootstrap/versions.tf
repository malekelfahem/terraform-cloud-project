# Configuration bootstrap : crée le backend distant (bucket d'état) et, si possible,
# l'identité fédérée GitHub Actions (OIDC). Son propre état reste LOCAL (œuf et poule) :
# il ne contient aucun secret et peut être recréé par import si nécessaire.
terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.common_tags
  }
}

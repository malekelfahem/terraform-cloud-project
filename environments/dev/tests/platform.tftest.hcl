# Test d'intégration hors ligne de l'environnement (fournisseur AWS simulé) : composition des six
# modules, sorties et validations des variables. Les tests unitaires de chaque module sont dans
# modules/<module>/tests/.

mock_provider "aws" {
  mock_resource "aws_s3_bucket" {
    defaults = { arn = "arn:aws:s3:::cloud5-dev-assets-123456789012", id = "cloud5-dev-assets-123456789012", bucket = "cloud5-dev-assets-123456789012" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 1 }
  }

  mock_resource "aws_lb" {
    defaults = {
      arn        = "arn:aws:elasticloadbalancing:us-east-1:123456789012:loadbalancer/app/cloud5-dev-alb/0123456789abcdef"
      arn_suffix = "app/cloud5-dev-alb/0123456789abcdef"
      dns_name   = "cloud5-dev-alb-123456789.us-east-1.elb.amazonaws.com"
    }
  }

  mock_resource "aws_lb_target_group" {
    defaults = {
      arn        = "arn:aws:elasticloadbalancing:us-east-1:123456789012:targetgroup/cloud5-dev-tg/0123456789abcdef"
      arn_suffix = "targetgroup/cloud5-dev-tg/0123456789abcdef"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/cloud5-dev-instance-role" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::123456789012:instance-profile/cloud5-dev-instance-profile" }
  }

  override_data {
    target = data.aws_availability_zones.available
    values = { names = ["us-east-1c", "us-east-1a", "us-east-1b"] }
  }

  override_data {
    target = data.aws_caller_identity.current
    values = { account_id = "123456789012" }
  }

  override_data {
    target = module.storage.data.aws_caller_identity.current
    values = { account_id = "123456789012" }
  }

  override_data {
    target = module.storage.data.aws_partition.current
    values = { partition = "aws" }
  }

  override_data {
    target = module.storage.data.aws_region.current
    values = { name = "us-east-1" }
  }

  override_data {
    target = module.storage.data.aws_elb_service_account.current
    values = { arn = "arn:aws:iam::127311923021:root" }
  }

  override_data {
    target = module.compute.data.aws_ssm_parameter.ami
    values = { insecure_value = "ami-0123456789abcdef0", value = "ami-0123456789abcdef0" }
  }

  override_data {
    target = module.storage.data.aws_iam_policy_document.bucket
    values = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }

  override_data {
    target = module.security.data.aws_iam_policy_document.ec2_assume
    values = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }

  override_data {
    target = module.security.data.aws_iam_policy_document.s3_project
    values = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

run "composition_dev" {
  command = apply

  assert {
    condition     = output.availability_zones == tolist(["us-east-1a", "us-east-1b"])
    error_message = "Deux AZ attendues."
  }

  assert {
    condition     = local.public_subnet_cidrs == ["10.20.1.0/24", "10.20.2.0/24"] && local.app_subnet_cidrs == ["10.20.11.0/24", "10.20.12.0/24"] && local.db_subnet_cidrs == ["10.20.21.0/24", "10.20.22.0/24"]
    error_message = "Plan d'adressage du sujet attendu."
  }

  assert {
    condition     = output.alb_url == "http://cloud5-dev-alb-123456789.us-east-1.elb.amazonaws.com"
    error_message = "URL de l'ALB attendue."
  }

  assert {
    condition     = local.common_tags == { Project = "cloud5", Environment = "dev", Owner = "malekelfahem", ManagedBy = "Terraform" }
    error_message = "Tags obligatoires attendus."
  }

  assert {
    condition     = length(output.nat_public_ips) == 1 && length(output.app_subnet_ids) == 2 && length(output.db_subnet_ids) == 2
    error_message = "dev : 1 NAT, 2 sous-réseaux app, 2 sous-réseaux DB."
  }
}

run "variante_prod" {
  command = apply

  variables {
    environment        = "prod"
    vpc_cidr           = "10.40.0.0/16"
    single_nat_gateway = false
    db_multi_az        = true
  }

  assert {
    condition     = length(output.nat_public_ips) == 2 && local.name_prefix == "cloud5-prod"
    error_message = "prod : une NAT par AZ."
  }
}

run "refus_min_size_1" {
  command = plan

  variables {
    min_size = 1
  }

  expect_failures = [var.min_size]
}

run "refus_max_inferieur_min" {
  command = plan

  variables {
    min_size = 3
    max_size = 2
  }

  expect_failures = [var.max_size]
}

run "refus_environnement_inconnu" {
  command = plan

  variables {
    environment = "staging"
  }

  expect_failures = [var.environment]
}

run "refus_cidr_invalide" {
  command = plan

  variables {
    vpc_cidr = "10.20.0.0/33"
  }

  expect_failures = [var.vpc_cidr]
}

# Composition de la plateforme : les modules sont communs à tous les environnements,
# seules les variables (variables.tf) changent.

data "aws_caller_identity" "current" {}

data "aws_availability_zones" "available" {
  state = "available"

  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

locals {
  name_prefix = "${var.project_name}-${var.environment}"

  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    Owner       = var.owner
    ManagedBy   = "Terraform"
  }

  azs = slice(sort(data.aws_availability_zones.available.names), 0, var.az_count)

  # Plan d'adressage du sujet (pour 10.20.0.0/16) : public .1/.2, app .11/.12, db .21/.22
  public_subnet_cidrs = [for i in range(var.az_count) : cidrsubnet(var.vpc_cidr, 8, 1 + i)]
  app_subnet_cidrs    = [for i in range(var.az_count) : cidrsubnet(var.vpc_cidr, 8, 11 + i)]
  db_subnet_cidrs     = [for i in range(var.az_count) : cidrsubnet(var.vpc_cidr, 8, 21 + i)]
}

module "storage" {
  source = "../../modules/storage"

  name_prefix   = local.name_prefix
  bucket_suffix = data.aws_caller_identity.current.account_id
  force_destroy = var.force_destroy_buckets

  bucket_creation_method = var.s3_bucket_creation_method
  tags                   = local.common_tags
}

module "network" {
  source = "../../modules/network"

  name_prefix         = local.name_prefix
  vpc_cidr            = var.vpc_cidr
  azs                 = local.azs
  public_subnet_cidrs = local.public_subnet_cidrs
  app_subnet_cidrs    = local.app_subnet_cidrs
  db_subnet_cidrs     = local.db_subnet_cidrs
  single_nat_gateway  = var.single_nat_gateway
}

module "security" {
  source = "../../modules/security"

  name_prefix                    = local.name_prefix
  vpc_id                         = module.network.vpc_id
  enable_https                   = var.certificate_arn != null
  s3_bucket_arn                  = module.storage.bucket_arn
  existing_instance_profile_name = var.existing_instance_profile_name
}

module "load_balancer" {
  source = "../../modules/load-balancer"

  name_prefix         = local.name_prefix
  vpc_id              = module.network.vpc_id
  public_subnet_ids   = module.network.public_subnet_ids
  security_group_ids  = [module.security.alb_security_group_id]
  certificate_arn     = var.certificate_arn
  access_logs_bucket  = module.storage.alb_logs_bucket
  access_logs_prefix  = module.storage.alb_log_prefix
  deletion_protection = var.alb_deletion_protection
}

module "compute" {
  source = "../../modules/compute"

  name_prefix           = local.name_prefix
  project_name          = var.project_name
  environment           = var.environment
  instance_type         = var.instance_type
  subnet_ids            = module.network.app_subnet_ids
  security_group_ids    = [module.security.app_security_group_id]
  instance_profile_name = module.security.instance_profile_name
  target_group_arns     = [module.load_balancer.target_group_arn]
  min_size              = var.min_size
  max_size              = var.max_size
  desired_capacity      = var.desired_capacity
  instance_tags         = local.common_tags
}

module "database" {
  source = "../../modules/database"

  name_prefix             = local.name_prefix
  subnet_ids              = module.network.db_subnet_ids
  security_group_ids      = [module.security.db_security_group_id]
  instance_class          = var.db_instance_class
  multi_az                = var.db_multi_az
  backup_retention_period = var.db_backup_retention_days
  skip_final_snapshot     = var.db_skip_final_snapshot
  deletion_protection     = var.db_deletion_protection
}

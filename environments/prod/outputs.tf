output "environment" {
  description = "Environnement déployé."
  value       = var.environment
}

output "alb_url" {
  description = "URL publique de l'application (Application Load Balancer)."
  value       = module.load_balancer.alb_url
}

output "alb_dns_name" {
  description = "Nom DNS de l'ALB."
  value       = module.load_balancer.alb_dns_name
}

output "vpc_id" {
  description = "ID du VPC."
  value       = module.network.vpc_id
}

output "availability_zones" {
  description = "Zones de disponibilité utilisées."
  value       = local.azs
}

output "app_subnet_ids" {
  description = "Sous-réseaux privés applicatifs."
  value       = module.network.app_subnet_ids
}

output "db_subnet_ids" {
  description = "Sous-réseaux privés base de données."
  value       = module.network.db_subnet_ids
}

output "nat_public_ips" {
  description = "IP publiques de sortie des instances privées."
  value       = module.network.nat_gateway_public_ips
}

output "autoscaling_group_name" {
  description = "Nom de l'Auto Scaling Group."
  value       = module.compute.autoscaling_group_name
}

output "target_group_arn" {
  description = "ARN du Target Group."
  value       = module.load_balancer.target_group_arn
}

output "security_group_ids" {
  description = "Security Groups ALB / App / DB."
  value = {
    alb = module.security.alb_security_group_id
    app = module.security.app_security_group_id
    db  = module.security.db_security_group_id
  }
}

output "db_instance_identifier" {
  description = "Identifiant de l'instance RDS."
  value       = module.database.db_instance_identifier
}

output "db_endpoint" {
  description = "Point de terminaison privé de la base (joignable uniquement depuis le SG applicatif)."
  value       = module.database.db_endpoint
}

output "db_master_secret_arn" {
  description = "ARN du secret Secrets Manager du mot de passe administrateur (valeur jamais exposée)."
  value       = module.database.master_user_secret_arn
}

output "assets_bucket" {
  description = "Bucket S3 du projet (ressources et journaux)."
  value       = module.storage.bucket_id
}

output "db_instance_identifier" {
  description = "Identifiant de l'instance RDS."
  value       = aws_db_instance.this.identifier
}

output "db_endpoint" {
  description = "Point de terminaison privé (hôte:port) de la base."
  value       = aws_db_instance.this.endpoint
}

output "db_name" {
  description = "Nom de la base applicative."
  value       = aws_db_instance.this.db_name
}

output "master_user_secret_arn" {
  description = "ARN du secret Secrets Manager contenant le mot de passe administrateur (géré par AWS)."
  value       = try(aws_db_instance.this.master_user_secret[0].secret_arn, null)
}

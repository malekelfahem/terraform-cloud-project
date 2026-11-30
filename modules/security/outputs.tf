output "alb_security_group_id" {
  description = "ID du Security Group de l'ALB."
  value       = aws_security_group.alb.id
}

output "app_security_group_id" {
  description = "ID du Security Group des instances applicatives."
  value       = aws_security_group.app.id
}

output "db_security_group_id" {
  description = "ID du Security Group de la base de données."
  value       = aws_security_group.db.id
}

output "instance_profile_name" {
  description = "Nom du profil d'instance à attacher au Launch Template."
  value       = local.create_instance_role ? aws_iam_instance_profile.instance[0].name : var.existing_instance_profile_name
}

output "instance_role_name" {
  description = "Nom du rôle IAM créé (null si un profil existant est utilisé)."
  value       = local.create_instance_role ? aws_iam_role.instance[0].name : null
}

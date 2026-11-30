output "state_bucket_name" {
  description = "Bucket S3 de l'état Terraform (à passer à -backend-config=bucket=...)."
  value       = aws_s3_bucket.state.id
}

output "aws_region" {
  description = "Région du backend."
  value       = data.aws_region.current.name
}

output "github_plan_role_arn" {
  description = "Rôle assumé par GitHub Actions pour le plan (variable de dépôt AWS_PLAN_ROLE_ARN)."
  value       = var.enable_github_oidc ? aws_iam_role.plan[0].arn : null
}

output "github_apply_role_arn" {
  description = "Rôle assumé par GitHub Actions pour l'apply (variable de dépôt AWS_APPLY_ROLE_ARN)."
  value       = var.enable_github_oidc ? aws_iam_role.apply[0].arn : null
}

output "backend_init_command" {
  description = "Commande d'initialisation d'un environnement."
  value       = "terraform init -backend-config=\"bucket=${aws_s3_bucket.state.id}\" -backend-config=\"region=${data.aws_region.current.name}\""
}

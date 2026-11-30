output "bucket_id" {
  description = "Nom du bucket S3."
  value       = aws_s3_bucket.this.id
}

output "bucket_arn" {
  description = "ARN du bucket S3 (utilisé pour la policy IAM des instances)."
  value       = aws_s3_bucket.this.arn
}

output "alb_log_prefix" {
  description = "Préfixe des access logs de l'ALB dans le bucket."
  value       = local.alb_log_prefix
}

output "alb_logs_bucket" {
  description = "Nom du bucket à passer à l'ALB pour ses access logs (dépend de la policy : l'ALB n'est créé qu'une fois l'écriture autorisée)."
  value       = aws_s3_bucket_policy.this.bucket
}

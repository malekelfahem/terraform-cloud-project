output "autoscaling_group_name" {
  description = "Nom de l'Auto Scaling Group."
  value       = aws_autoscaling_group.app.name
}

output "launch_template_id" {
  description = "ID du Launch Template."
  value       = aws_launch_template.app.id
}

output "ami_id" {
  description = "AMI Amazon Linux 2023 utilisée."
  value       = data.aws_ssm_parameter.ami.insecure_value
}

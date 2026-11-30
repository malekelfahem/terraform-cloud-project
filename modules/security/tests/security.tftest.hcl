mock_provider "aws" {
  override_data {
    target = data.aws_iam_policy_document.ec2_assume
    values = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }

  override_data {
    target = data.aws_iam_policy_document.s3_project
    values = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

variables {
  name_prefix   = "cloud5-dev"
  vpc_id        = "vpc-0123456789abcdef0"
  s3_bucket_arn = "arn:aws:s3:::cloud5-dev-assets-123456789012"
}

run "chaine_alb_app_db" {
  command = apply

  assert {
    condition     = aws_vpc_security_group_ingress_rule.app_from_alb.referenced_security_group_id == aws_security_group.alb.id
    error_message = "App : web uniquement depuis le SG ALB."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.db_from_app.referenced_security_group_id == aws_security_group.app.id && aws_vpc_security_group_ingress_rule.db_from_app.from_port == 5432
    error_message = "DB : 5432 uniquement depuis le SG App."
  }

  assert {
    condition     = keys(aws_vpc_security_group_ingress_rule.alb_web) == ["http-0.0.0.0/0"]
    error_message = "Sans HTTPS, seul le port 80 doit être ouvert sur l'ALB."
  }

  assert {
    condition     = alltrue([for r in aws_vpc_security_group_ingress_rule.alb_web : r.from_port != 22])
    error_message = "Aucun SSH."
  }

  assert {
    condition     = length(aws_iam_role.instance) == 1 && aws_iam_role_policy_attachment.ssm[0].policy_arn == "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
    error_message = "Rôle d'instance SSM attendu."
  }
}

run "https_active" {
  command = apply

  variables {
    enable_https = true
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.alb_web) == 2
    error_message = "80 et 443 attendus avec HTTPS."
  }
}

run "profil_existant_aws_academy" {
  command = apply

  variables {
    existing_instance_profile_name = "LabInstanceProfile"
  }

  assert {
    condition     = length(aws_iam_role.instance) == 0 && output.instance_profile_name == "LabInstanceProfile"
    error_message = "Aucun rôle créé, profil existant réutilisé."
  }
}

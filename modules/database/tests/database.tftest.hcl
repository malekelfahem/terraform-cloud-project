mock_provider "aws" {}

variables {
  name_prefix        = "cloud5-dev"
  subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  security_group_ids = ["sg-0123456789abcdef0"]
}

run "rds_prive_chiffre" {
  command = apply

  assert {
    condition     = !aws_db_instance.this.publicly_accessible && aws_db_instance.this.storage_encrypted
    error_message = "RDS privé et chiffré."
  }

  assert {
    condition     = aws_db_instance.this.manage_master_user_password && aws_db_instance.this.password == null
    error_message = "Mot de passe géré par Secrets Manager, jamais fourni en clair."
  }

  assert {
    condition     = aws_db_instance.this.engine == "postgres" && aws_db_instance.this.instance_class == "db.t3.micro" && !aws_db_instance.this.multi_az
    error_message = "PostgreSQL db.t3.micro Single-AZ en dev."
  }

  assert {
    condition     = aws_db_parameter_group.this.family == "postgres16" && contains([for p in aws_db_parameter_group.this.parameter : "${p.name}=${p.value}"], "rds.force_ssl=1")
    error_message = "TLS imposé par le parameter group."
  }

  assert {
    condition     = aws_db_instance.this.skip_final_snapshot && aws_db_instance.this.final_snapshot_identifier == null
    error_message = "dev : pas de snapshot final."
  }
}

run "prod" {
  command = apply

  variables {
    multi_az                = true
    skip_final_snapshot     = false
    deletion_protection     = true
    backup_retention_period = 7
  }

  assert {
    condition     = aws_db_instance.this.multi_az && aws_db_instance.this.deletion_protection && aws_db_instance.this.final_snapshot_identifier == "cloud5-dev-db-final"
    error_message = "prod : Multi-AZ, protection, snapshot final."
  }
}

run "refus_utilisateur_reserve" {
  command = plan

  variables {
    master_username = "postgres"
  }

  expect_failures = [var.master_username]
}

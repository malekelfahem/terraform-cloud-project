# RDS PostgreSQL privé : subnet group sur les sous-réseaux DB, chiffrement au repos,
# TLS imposé, mot de passe généré et conservé par AWS (Secrets Manager), jamais dans Git
# ni dans l'état Terraform.

locals {
  engine_major = split(".", var.engine_version)[0]
}

resource "aws_db_subnet_group" "this" {
  name        = "${var.name_prefix}-db-subnets"
  description = "Sous-reseaux prives DB ${var.name_prefix}"
  subnet_ids  = var.subnet_ids

  tags = {
    Name = "${var.name_prefix}-db-subnets"
  }
}

resource "aws_db_parameter_group" "this" {
  name        = "${var.name_prefix}-pg${local.engine_major}"
  family      = "postgres${local.engine_major}"
  description = "Parametres PostgreSQL ${var.name_prefix}"

  # Paramètre enregistré par RDS en « pending-reboot » : déclaré tel quel pour éviter une dérive
  # permanente dans le plan (la valeur est active dès la création de l'instance).
  parameter {
    name         = "rds.force_ssl"
    value        = "1"
    apply_method = "pending-reboot"
  }

  parameter {
    name  = "log_connections"
    value = "1"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_db_instance" "this" {
  identifier     = "${var.name_prefix}-db"
  engine         = "postgres"
  engine_version = var.engine_version
  instance_class = var.instance_class

  allocated_storage     = var.allocated_storage
  max_allocated_storage = var.max_allocated_storage > 0 ? var.max_allocated_storage : null
  storage_type          = "gp3"
  storage_encrypted     = true

  db_name                     = var.db_name
  username                    = var.master_username
  manage_master_user_password = true
  port                        = var.port

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = var.security_group_ids
  parameter_group_name   = aws_db_parameter_group.this.name
  publicly_accessible    = false
  multi_az               = var.multi_az

  backup_retention_period    = var.backup_retention_period
  copy_tags_to_snapshot      = true
  skip_final_snapshot        = var.skip_final_snapshot
  final_snapshot_identifier  = var.skip_final_snapshot ? null : "${var.name_prefix}-db-final"
  deletion_protection        = var.deletion_protection
  auto_minor_version_upgrade = true
  apply_immediately          = var.apply_immediately

  performance_insights_enabled = false

  tags = {
    Name = "${var.name_prefix}-db"
  }
}

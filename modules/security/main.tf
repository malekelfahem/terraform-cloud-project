# Security Groups en chaîne ALB -> App -> DB, et rôle IAM d'instance (SSM + S3 du projet).
# NB : les descriptions de SG et de règles sont en ASCII (contrainte de l API EC2 : ni accents ni apostrophes).
# Les règles sont des ressources séparées (aws_vpc_security_group_*_rule) : pas de cycle
# entre groupes qui se référencent mutuellement, et chaque règle est lisible dans le plan.

# ----------------------------------------------------------------- Security Groups

resource "aws_security_group" "alb" {
  name        = "${var.name_prefix}-alb-sg"
  description = "ALB: HTTP/HTTPS from Internet, egress to app instances only"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-alb-sg"
  }
}

resource "aws_security_group" "app" {
  name        = "${var.name_prefix}-app-sg"
  description = "App instances: web traffic from ALB SG only, no SSH"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-app-sg"
  }
}

resource "aws_security_group" "db" {
  name        = "${var.name_prefix}-db-sg"
  description = "RDS: database port from app SG only"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-db-sg"
  }
}

locals {
  alb_ports = var.enable_https ? { http = 80, https = 443 } : { http = 80 }

  alb_ingress = merge([
    for proto, port in local.alb_ports : {
      for cidr in var.alb_ingress_cidrs : "${proto}-${cidr}" => { port = port, cidr = cidr }
    }
  ]...)
}

# --- ALB
resource "aws_vpc_security_group_ingress_rule" "alb_web" {
  for_each = local.alb_ingress

  security_group_id = aws_security_group.alb.id
  description       = "Web from ${each.value.cidr} port ${each.value.port}"
  cidr_ipv4         = each.value.cidr
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
}

resource "aws_vpc_security_group_egress_rule" "alb_to_app" {
  security_group_id            = aws_security_group.alb.id
  description                  = "To app instances"
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
}

# --- App
resource "aws_vpc_security_group_ingress_rule" "app_from_alb" {
  security_group_id            = aws_security_group.app.id
  description                  = "Web from ALB SG only"
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = var.app_port
  to_port                      = var.app_port
}

# Sortie HTTPS/HTTP : dépôts de paquets (dnf), SSM Session Manager, S3 — via la NAT.
resource "aws_vpc_security_group_egress_rule" "app_outbound" {
  for_each = { https = 443, http = 80 }

  security_group_id = aws_security_group.app.id
  description       = "Outbound ${upper(each.key)} (packages, SSM, S3) via NAT"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
}

resource "aws_vpc_security_group_egress_rule" "app_to_db" {
  security_group_id            = aws_security_group.app.id
  description                  = "To database"
  referenced_security_group_id = aws_security_group.db.id
  ip_protocol                  = "tcp"
  from_port                    = var.db_port
  to_port                      = var.db_port
}

# --- DB (aucune règle de sortie : la base n'initie aucune connexion)
resource "aws_vpc_security_group_ingress_rule" "db_from_app" {
  security_group_id            = aws_security_group.db.id
  description                  = "Database from app SG only"
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = var.db_port
  to_port                      = var.db_port
}

# ----------------------------------------------------------------- IAM (instances)

locals {
  create_instance_role = var.existing_instance_profile_name == null
}

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "instance" {
  count = local.create_instance_role ? 1 : 0

  name               = "${var.name_prefix}-instance-role"
  description        = "App instances: SSM Session Manager + scoped access to the project bucket"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

# Accès administrateur sans SSH : Session Manager (politique gérée AWS minimale pour SSM).
resource "aws_iam_role_policy_attachment" "ssm" {
  count = local.create_instance_role ? 1 : 0

  role       = aws_iam_role.instance[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "s3_project" {
  statement {
    sid       = "ListProjectBucket"
    actions   = ["s3:ListBucket"]
    resources = [var.s3_bucket_arn]
  }

  statement {
    sid       = "ReadWriteProjectObjects"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${var.s3_bucket_arn}/app/*"]
  }
}

resource "aws_iam_role_policy" "s3_project" {
  count = local.create_instance_role ? 1 : 0

  name   = "${var.name_prefix}-s3-project-access"
  role   = aws_iam_role.instance[0].id
  policy = data.aws_iam_policy_document.s3_project.json
}

resource "aws_iam_instance_profile" "instance" {
  count = local.create_instance_role ? 1 : 0

  name = "${var.name_prefix}-instance-profile"
  role = aws_iam_role.instance[0].name
}

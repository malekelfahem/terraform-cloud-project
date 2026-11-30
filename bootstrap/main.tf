data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}


locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition

  common_tags = {
    Project     = var.project_name
    Environment = "shared"
    Owner       = var.owner
    ManagedBy   = "Terraform"
  }

  state_bucket_name = "${var.project_name}-tfstate-${local.account_id}-${var.aws_region}"
  state_bucket_id   = var.bucket_creation_method == "cli" ? terraform_data.state_bucket[0].output.name : aws_s3_bucket.state[0].id
  state_bucket_arn  = "arn:${local.partition}:s3:::${local.state_bucket_id}"

  # ARN « IAM » de l'appelant, déduit sans appel IAM (iam:GetRole est interdit dans AWS Academy) :
  # arn:aws:sts::<compte>:assumed-role/<rôle>/<session> -> arn:aws:iam::<compte>:role/<rôle>
  # (deux motifs pour couvrir un éventuel chemin de rôle).
  caller_arn       = data.aws_caller_identity.current.arn
  caller_is_role   = can(regex("^arn:[^:]+:sts::[0-9]{12}:assumed-role/", local.caller_arn))
  caller_role_name = local.caller_is_role ? split("/", local.caller_arn)[1] : null
  caller_principal_arns = local.caller_is_role ? [
    "arn:${local.partition}:iam::${local.account_id}:role/${local.caller_role_name}",
    "arn:${local.partition}:iam::${local.account_id}:role/*/${local.caller_role_name}",
  ] : [local.caller_arn]

  ci_role_arns = var.enable_github_oidc ? [aws_iam_role.plan[0].arn, aws_iam_role.apply[0].arn] : []

  allowed_state_principals = distinct(concat(
    ["arn:${local.partition}:iam::${local.account_id}:root"],
    local.caller_principal_arns,
    var.admin_principal_arns,
    local.ci_role_arns,
  ))
}

# ----------------------------------------------------------------- Bucket d'état

# Mode « terraform » (compte standard) : ressource native.
resource "aws_s3_bucket" "state" {
  count = var.bucket_creation_method == "terraform" ? 1 : 0

  bucket = local.state_bucket_name

  tags = {
    Name = local.state_bucket_name
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Mode « cli » (AWS Academy) : la SCP du lab refuse s3:GetBucketObjectLockConfiguration, lu
# systématiquement par aws_s3_bucket. Création par l'AWS CLI ; toute la configuration de sécurité
# reste en ressources Terraform. Pas de suppression automatique (prevent_destroy + delete sans force).
resource "terraform_data" "state_bucket" {
  count = var.bucket_creation_method == "cli" ? 1 : 0

  input = {
    name   = local.state_bucket_name
    region = var.aws_region
    script = "${path.module}/../modules/storage/scripts/s3-bucket.sh"
  }

  provisioner "local-exec" {
    command = "bash '${self.input.script}' create '${self.input.name}' '${self.input.region}'"

    environment = {
      TAGS = jsonencode({ TagSet = [for k, v in merge(local.common_tags, { Name = local.state_bucket_name }) : { Key = k, Value = v }] })
    }
  }

  provisioner "local-exec" {
    when    = destroy
    command = "bash '${self.input.script}' delete '${self.input.name}' '${self.input.region}' false"
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_ownership_controls" "state" {
  bucket = local.state_bucket_id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket = local.state_bucket_id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = local.state_bucket_id

  versioning_configuration {
    status = "Enabled"
  }
}

# SSE-KMS avec la clé gérée AWS « aws/s3 » + S3 Bucket Key (coût KMS réduit).
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = local.state_bucket_id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = local.state_bucket_id

  rule {
    id     = "expire-old-state-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days           = 90
      newer_noncurrent_versions = 10
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.state]
}

data "aws_iam_policy_document" "state_bucket" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      local.state_bucket_arn,
      "${local.state_bucket_arn}/*",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  # Accès réservé au pipeline et aux administrateurs autorisés. La gestion de la policy elle-même
  # reste soumise aux seules permissions IAM : évite un verrouillage définitif du bucket si un ARN
  # autorisé était erroné (AWS Academy : pas d'utilisateur racine pour corriger).
  statement {
    sid         = "DenyUnauthorizedPrincipals"
    effect      = "Deny"
    not_actions = ["s3:GetBucketPolicy", "s3:PutBucketPolicy", "s3:DeleteBucketPolicy"]
    resources = [
      local.state_bucket_arn,
      "${local.state_bucket_arn}/*",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "StringNotLike"
      variable = "aws:PrincipalArn"
      values   = local.allowed_state_principals
    }
  }
}

resource "aws_s3_bucket_policy" "state" {
  bucket = local.state_bucket_id
  policy = data.aws_iam_policy_document.state_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.state]
}

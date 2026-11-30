# Bucket S3 du projet : ressources applicatives et journaux (access logs ALB).
# Versioning + chiffrement SSE + Block Public Access total + cycle de vie + TLS obligatoire.

data "aws_caller_identity" "current" {}
data "aws_elb_service_account" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  bucket_name    = "${var.name_prefix}-assets-${var.bucket_suffix}"
  alb_log_prefix = "logs/alb"
  use_cli        = var.bucket_creation_method == "cli"

  # Les sous-ressources référencent le bucket par ces locals (dépendance explicite à sa création).
  bucket_id  = local.use_cli ? terraform_data.bucket[0].output.name : aws_s3_bucket.this[0].id
  bucket_arn = "arn:${data.aws_partition.current.partition}:s3:::${local.bucket_id}"
}

# Mode « terraform » (compte standard) : ressource native.
resource "aws_s3_bucket" "this" {
  count = local.use_cli ? 0 : 1

  bucket        = local.bucket_name
  force_destroy = var.force_destroy

  tags = {
    Name = local.bucket_name
  }
}

# Mode « cli » (AWS Academy) : création/suppression par l'AWS CLI, car la SCP du lab refuse
# s3:GetBucketObjectLockConfiguration que la ressource aws_s3_bucket lit systématiquement.
# Toute la configuration (versioning, chiffrement, accès public, cycle de vie, policy) reste gérée
# par les ressources Terraform ci-dessous.
resource "terraform_data" "bucket" {
  count = local.use_cli ? 1 : 0

  input = {
    name   = local.bucket_name
    region = data.aws_region.current.name
    force  = var.force_destroy
    script = "${path.module}/scripts/s3-bucket.sh"
  }

  provisioner "local-exec" {
    command = "bash '${self.input.script}' create '${self.input.name}' '${self.input.region}'"

    environment = {
      TAGS = jsonencode({ TagSet = [for k, v in merge(var.tags, { Name = local.bucket_name }) : { Key = k, Value = v }] })
    }
  }

  provisioner "local-exec" {
    when    = destroy
    command = "bash '${self.input.script}' delete '${self.input.name}' '${self.input.region}' '${self.input.force}'"
  }
}

resource "aws_s3_bucket_ownership_controls" "this" {
  bucket = local.bucket_id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "this" {
  bucket = local.bucket_id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "this" {
  bucket = local.bucket_id

  versioning_configuration {
    status = "Enabled"
  }
}

# SSE-S3 (AES256) : seul chiffrement accepté par la livraison des access logs ALB.
resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  bucket = local.bucket_id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "this" {
  bucket = local.bucket_id

  rule {
    id     = "logs-retention"
    status = "Enabled"

    filter {
      prefix = "logs/"
    }

    transition {
      days          = var.log_transition_days
      storage_class = "STANDARD_IA"
    }

    expiration {
      days = var.log_expiration_days
    }
  }

  rule {
    id     = "noncurrent-versions-and-multipart"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = var.noncurrent_version_expiration_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.this]
}

data "aws_iam_policy_document" "bucket" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      local.bucket_arn,
      "${local.bucket_arn}/*",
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

  dynamic "statement" {
    for_each = var.enable_alb_log_delivery ? [1] : []

    content {
      sid       = "AllowAlbAccessLogs"
      effect    = "Allow"
      actions   = ["s3:PutObject"]
      resources = ["${local.bucket_arn}/${local.alb_log_prefix}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"]

      principals {
        type        = "AWS"
        identifiers = [data.aws_elb_service_account.current.arn]
      }
    }
  }
}

resource "aws_s3_bucket_policy" "this" {
  bucket = local.bucket_id
  policy = data.aws_iam_policy_document.bucket.json

  # La policy doit être posée après le Block Public Access pour éviter une erreur de concurrence.
  depends_on = [aws_s3_bucket_public_access_block.this]
}

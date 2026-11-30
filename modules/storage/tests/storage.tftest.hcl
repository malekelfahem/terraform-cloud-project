mock_provider "aws" {
  mock_resource "aws_s3_bucket" {
    defaults = { id = "cloud5-dev-assets-123456789012", arn = "arn:aws:s3:::cloud5-dev-assets-123456789012" }
  }

  override_data {
    target = data.aws_caller_identity.current
    values = { account_id = "123456789012" }
  }

  override_data {
    target = data.aws_region.current
    values = { name = "us-east-1" }
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws" }
  }

  override_data {
    target = data.aws_elb_service_account.current
    values = { arn = "arn:aws:iam::127311923021:root" }
  }

  override_data {
    target = data.aws_iam_policy_document.bucket
    values = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

variables {
  name_prefix   = "cloud5-dev"
  bucket_suffix = "123456789012"
}

run "bucket_securise" {
  command = apply

  assert {
    condition     = local.bucket_id == "cloud5-dev-assets-123456789012"
    error_message = "Nom <projet>-<env>-assets-<compte> attendu."
  }

  assert {
    condition = (
      aws_s3_bucket_public_access_block.this.block_public_acls && aws_s3_bucket_public_access_block.this.block_public_policy &&
      aws_s3_bucket_public_access_block.this.ignore_public_acls && aws_s3_bucket_public_access_block.this.restrict_public_buckets
    )
    error_message = "Block Public Access total."
  }

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Enabled"
    error_message = "Versioning activé."
  }

  assert {
    condition     = one([for r in aws_s3_bucket_server_side_encryption_configuration.this.rule : r.apply_server_side_encryption_by_default[0].sse_algorithm]) == "AES256"
    error_message = "Chiffrement SSE-S3."
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this.rule) == 2
    error_message = "Deux règles de cycle de vie attendues."
  }
}

run "refus_transition_trop_courte" {
  command = plan

  variables {
    log_transition_days = 7
  }

  expect_failures = [var.log_transition_days]
}

run "mode_cli_aws_academy" {
  command = plan

  variables {
    bucket_creation_method = "cli"
    tags                   = { Project = "cloud5" }
  }

  assert {
    condition     = length(aws_s3_bucket.this) == 0 && length(terraform_data.bucket) == 1
    error_message = "Mode cli : pas de ressource aws_s3_bucket, création par terraform_data."
  }

  assert {
    condition     = terraform_data.bucket[0].input.name == "cloud5-dev-assets-123456789012"
    error_message = "Nom de bucket attendu en mode cli."
  }
}

run "refus_methode_inconnue" {
  command = plan

  variables {
    bucket_creation_method = "console"
  }

  expect_failures = [var.bucket_creation_method]
}

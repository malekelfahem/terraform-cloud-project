# Identité fédérée GitHub Actions -> AWS : aucun secret long terme dans GitHub.
# Deux rôles : « plan » (lecture seule + état) assumable par toute exécution du dépôt,
# « apply » (déploiement) assumable uniquement depuis un GitHub Environment protégé.

locals {
  oidc_provider_arn = var.enable_github_oidc ? coalesce(var.existing_oidc_provider_arn, try(aws_iam_openid_connect_provider.github[0].arn, null)) : null
  repo_sub_prefix   = "repo:${var.github_repository}"
}

resource "aws_iam_openid_connect_provider" "github" {
  count = var.enable_github_oidc && var.existing_oidc_provider_arn == null ? 1 : 0

  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
  # Empreintes publiées par GitHub (AWS valide désormais le certificat via sa propre CA).
  thumbprint_list = [
    "6938fd4d98bab03faadb97b34396831e3780aea1",
    "1c58a3a8518e8759bf075b76b750d4f2df264fcd",
  ]
}

# ----------------------------------------------------------------- Rôle « plan »

data "aws_iam_policy_document" "plan_trust" {
  count = var.enable_github_oidc ? 1 : 0

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["${local.repo_sub_prefix}:*"]
    }
  }
}

resource "aws_iam_role" "plan" {
  count = var.enable_github_oidc ? 1 : 0

  name                 = "${var.project_name}-github-plan"
  description          = "GitHub Actions : terraform plan (lecture seule + accès à l'état)"
  assume_role_policy   = data.aws_iam_policy_document.plan_trust[0].json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "plan_readonly" {
  count = var.enable_github_oidc ? 1 : 0

  role       = aws_iam_role.plan[0].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/ReadOnlyAccess"
}

data "aws_iam_policy_document" "state_access" {
  statement {
    sid       = "ListStateBucket"
    actions   = ["s3:ListBucket", "s3:GetBucketVersioning", "s3:GetBucketLocation"]
    resources = [aws_s3_bucket.state.arn]
  }

  # Lecture/écriture de l'état et du fichier de verrou (use_lockfile = *.tflock).
  statement {
    sid       = "ReadWriteStateAndLock"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.state.arn}/*/terraform.tfstate", "${aws_s3_bucket.state.arn}/*/terraform.tfstate.tflock"]
  }
}

resource "aws_iam_role_policy" "plan_state" {
  count = var.enable_github_oidc ? 1 : 0

  name   = "terraform-state-access"
  role   = aws_iam_role.plan[0].id
  policy = data.aws_iam_policy_document.state_access.json
}

# ----------------------------------------------------------------- Rôle « apply »

data "aws_iam_policy_document" "apply_trust" {
  count = var.enable_github_oidc ? 1 : 0

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Uniquement depuis un job rattaché à un GitHub Environment (approbation manuelle test/prod).
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [for e in var.deployment_environments : "${local.repo_sub_prefix}:environment:${e}"]
    }
  }
}

resource "aws_iam_role" "apply" {
  count = var.enable_github_oidc ? 1 : 0

  name                 = "${var.project_name}-github-apply"
  description          = "GitHub Actions : terraform apply depuis un environnement protégé"
  assume_role_policy   = data.aws_iam_policy_document.apply_trust[0].json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "deploy" {
  statement {
    sid = "RegionalInfrastructure"
    actions = [
      "ec2:*",
      "elasticloadbalancing:*",
      "autoscaling:*",
      "rds:*",
      "cloudwatch:PutMetricAlarm",
      "cloudwatch:DeleteAlarms",
      "cloudwatch:DescribeAlarms",
      "cloudwatch:ListTagsForResource",
      "ssm:GetParameter",
      "ssm:GetParameters",
      "kms:DescribeKey",
      "secretsmanager:CreateSecret",
      "secretsmanager:DeleteSecret",
      "secretsmanager:DescribeSecret",
      "secretsmanager:RotateSecret",
      "secretsmanager:TagResource",
      "secretsmanager:PutSecretValue",
    ]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  statement {
    sid       = "ProjectBuckets"
    actions   = ["s3:*"]
    resources = ["arn:${local.partition}:s3:::${var.project_name}-*-assets-*", "arn:${local.partition}:s3:::${var.project_name}-*-assets-*/*"]
  }

  statement {
    sid = "ProjectInstanceRoles"
    actions = [
      "iam:CreateRole", "iam:DeleteRole", "iam:GetRole", "iam:UpdateRole", "iam:TagRole", "iam:UntagRole",
      "iam:ListRolePolicies", "iam:ListAttachedRolePolicies", "iam:ListInstanceProfilesForRole",
      "iam:PutRolePolicy", "iam:GetRolePolicy", "iam:DeleteRolePolicy",
      "iam:AttachRolePolicy", "iam:DetachRolePolicy",
      "iam:CreateInstanceProfile", "iam:DeleteInstanceProfile", "iam:GetInstanceProfile",
      "iam:AddRoleToInstanceProfile", "iam:RemoveRoleFromInstanceProfile", "iam:TagInstanceProfile",
    ]
    resources = [
      "arn:${local.partition}:iam::${local.account_id}:role/${var.project_name}-*-instance-role",
      "arn:${local.partition}:iam::${local.account_id}:instance-profile/${var.project_name}-*-instance-profile",
    ]
  }

  statement {
    sid       = "PassInstanceRoleToEc2Only"
    actions   = ["iam:PassRole"]
    resources = ["arn:${local.partition}:iam::${local.account_id}:role/${var.project_name}-*-instance-role"]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ec2.amazonaws.com"]
    }
  }

  statement {
    sid       = "ServiceLinkedRoles"
    actions   = ["iam:CreateServiceLinkedRole"]
    resources = ["*"]

    condition {
      test     = "StringLike"
      variable = "iam:AWSServiceName"
      values = [
        "elasticloadbalancing.amazonaws.com",
        "autoscaling.amazonaws.com",
        "rds.amazonaws.com",
      ]
    }
  }
}

resource "aws_iam_role_policy" "apply_deploy" {
  count = var.enable_github_oidc ? 1 : 0

  name   = "terraform-deploy"
  role   = aws_iam_role.apply[0].id
  policy = data.aws_iam_policy_document.deploy.json
}

resource "aws_iam_role_policy" "apply_state" {
  count = var.enable_github_oidc ? 1 : 0

  name   = "terraform-state-access"
  role   = aws_iam_role.apply[0].id
  policy = data.aws_iam_policy_document.state_access.json
}

# Lecture (refresh) des ressources avant apply.
resource "aws_iam_role_policy_attachment" "apply_readonly" {
  count = var.enable_github_oidc ? 1 : 0

  role       = aws_iam_role.apply[0].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/ReadOnlyAccess"
}

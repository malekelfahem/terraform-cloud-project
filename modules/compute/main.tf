# Launch Template (AL2023, IMDSv2 obligatoire, volume chiffré) + Auto Scaling Group
# multi-AZ enregistré dans le Target Group + politique de scaling sur le CPU.

data "aws_ssm_parameter" "ami" {
  name = var.ami_ssm_parameter
}

locals {
  desired_capacity = coalesce(var.desired_capacity, var.min_size)
  instance_name    = "${var.name_prefix}-app"
}

resource "aws_launch_template" "app" {
  name_prefix            = "${var.name_prefix}-lt-"
  description            = "Serveurs web ${var.name_prefix} (nginx)"
  image_id               = data.aws_ssm_parameter.ami.insecure_value
  instance_type          = var.instance_type
  vpc_security_group_ids = var.security_group_ids
  update_default_version = true

  user_data = base64encode(templatefile("${path.module}/templates/user_data.sh.tftpl", {
    project     = var.project_name
    environment = var.environment
  }))

  iam_instance_profile {
    name = var.instance_profile_name
  }

  # IMDSv2 obligatoire ; hop limit 1 = métadonnées inaccessibles depuis un conteneur/proxy.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    instance_metadata_tags      = "disabled"
  }

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = var.root_volume_size
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  monitoring {
    enabled = false
  }

  tag_specifications {
    resource_type = "instance"
    tags          = merge(var.instance_tags, { Name = local.instance_name })
  }

  tag_specifications {
    resource_type = "volume"
    tags          = merge(var.instance_tags, { Name = "${local.instance_name}-root" })
  }

  tags = {
    Name = "${var.name_prefix}-lt"
  }

  lifecycle {
    precondition {
      condition     = var.min_size <= var.max_size
      error_message = "min_size doit être inférieur ou égal à max_size."
    }
  }
}

resource "aws_autoscaling_group" "app" {
  name                      = "${var.name_prefix}-asg"
  min_size                  = var.min_size
  max_size                  = var.max_size
  desired_capacity          = local.desired_capacity
  vpc_zone_identifier       = var.subnet_ids
  target_group_arns         = var.target_group_arns
  health_check_type         = "ELB"
  health_check_grace_period = var.health_check_grace_period
  default_instance_warmup   = 120

  launch_template {
    id      = aws_launch_template.app.id
    version = aws_launch_template.app.latest_version
  }

  # Remplacement progressif des instances quand le Launch Template change.
  instance_refresh {
    strategy = "Rolling"

    preferences {
      min_healthy_percentage = 50
    }
  }

  enabled_metrics = [
    "GroupDesiredCapacity",
    "GroupInServiceInstances",
    "GroupMinSize",
    "GroupMaxSize",
    "GroupTotalInstances",
  ]

  # Les default_tags du provider ne s'appliquent pas aux ASG : tags explicites (non propagés,
  # les instances étant étiquetées par le Launch Template).
  dynamic "tag" {
    for_each = merge(var.instance_tags, { Name = "${var.name_prefix}-asg" })

    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = false
    }
  }

  lifecycle {
    # Le test « auto scaling » modifie la capacité à la main : Terraform ne la réécrit pas.
    ignore_changes = [desired_capacity]
  }
}

resource "aws_autoscaling_policy" "cpu_target" {
  name                   = "${var.name_prefix}-cpu-target"
  autoscaling_group_name = aws_autoscaling_group.app.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }

    target_value = var.cpu_target_value
  }
}

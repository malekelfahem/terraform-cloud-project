mock_provider "aws" {
  override_data {
    target = data.aws_ssm_parameter.ami
    values = { insecure_value = "ami-0123456789abcdef0", value = "ami-0123456789abcdef0" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 1 }
  }
}

variables {
  name_prefix           = "cloud5-dev"
  project_name          = "cloud5"
  environment           = "dev"
  subnet_ids            = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  security_group_ids    = ["sg-0123456789abcdef0"]
  instance_profile_name = "cloud5-dev-instance-profile"
  target_group_arns     = ["arn:aws:elasticloadbalancing:us-east-1:123456789012:targetgroup/cloud5-dev-tg/0123456789abcdef"]
  instance_tags         = { Project = "cloud5", Environment = "dev", Owner = "malekelfahem", ManagedBy = "Terraform" }
}

run "launch_template_securise" {
  command = apply

  assert {
    condition     = aws_launch_template.app.metadata_options[0].http_tokens == "required" && aws_launch_template.app.metadata_options[0].http_put_response_hop_limit == 1
    error_message = "IMDSv2 obligatoire, hop limit 1."
  }

  assert {
    condition     = aws_launch_template.app.block_device_mappings[0].ebs[0].encrypted == "true"
    error_message = "Volume chiffré attendu."
  }

  assert {
    condition     = aws_launch_template.app.image_id == "ami-0123456789abcdef0" && aws_launch_template.app.instance_type == "t3.micro"
    error_message = "AMI SSM et t3.micro attendus."
  }

  assert {
    condition     = strcontains(base64decode(aws_launch_template.app.user_data), "Terraform Cloud Project") && strcontains(base64decode(aws_launch_template.app.user_data), "X-aws-ec2-metadata-token")
    error_message = "user_data : page de démonstration lue via IMDSv2."
  }
}

run "asg_multi_az" {
  command = apply

  assert {
    condition     = aws_autoscaling_group.app.min_size == 2 && aws_autoscaling_group.app.max_size == 4 && aws_autoscaling_group.app.desired_capacity == 2
    error_message = "ASG 2/4, capacité initiale 2."
  }

  assert {
    condition     = aws_autoscaling_group.app.health_check_type == "ELB" && length(aws_autoscaling_group.app.vpc_zone_identifier) == 2
    error_message = "Health check ELB sur 2 sous-réseaux."
  }

  assert {
    condition     = aws_autoscaling_policy.cpu_target.policy_type == "TargetTrackingScaling"
    error_message = "Politique target tracking attendue."
  }

  assert {
    condition     = contains([for t in aws_autoscaling_group.app.tag : t.key], "Project")
    error_message = "L'ASG doit porter les tags obligatoires."
  }
}

run "refus_min_superieur_max" {
  command = plan

  variables {
    min_size = 5
    max_size = 4
  }

  expect_failures = [aws_launch_template.app]
}

run "refus_type_instance_couteux" {
  command = plan

  variables {
    instance_type = "m5.4xlarge"
  }

  expect_failures = [var.instance_type]
}

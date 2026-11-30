mock_provider "aws" {
  mock_resource "aws_lb" {
    defaults = { arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:loadbalancer/app/cloud5-dev-alb/0123456789abcdef", dns_name = "cloud5-dev-alb-1.us-east-1.elb.amazonaws.com" }
  }

  mock_resource "aws_lb_target_group" {
    defaults = { arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:targetgroup/cloud5-dev-tg/0123456789abcdef" }
  }
}

variables {
  name_prefix        = "cloud5-dev"
  vpc_id             = "vpc-0123456789abcdef0"
  public_subnet_ids  = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  security_group_ids = ["sg-0123456789abcdef0"]
}

run "http_seul" {
  command = apply

  assert {
    condition     = aws_lb.this.name == "cloud5-dev-alb" && !aws_lb.this.internal && aws_lb.this.drop_invalid_header_fields
    error_message = "ALB public, en-têtes invalides rejetés."
  }

  assert {
    condition     = aws_lb_target_group.app.health_check[0].path == "/" && aws_lb_target_group.app.health_check[0].matcher == "200"
    error_message = "Health check GET / -> 200 attendu."
  }

  assert {
    condition     = aws_lb_listener.http.default_action[0].type == "forward" && length(aws_lb_listener.https) == 0
    error_message = "Sans certificat : listener HTTP en forward, pas de HTTPS."
  }

  assert {
    condition     = output.alb_url == "http://cloud5-dev-alb-1.us-east-1.elb.amazonaws.com"
    error_message = "URL HTTP attendue."
  }
}

run "https_avec_certificat" {
  command = apply

  variables {
    certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000000"
  }

  assert {
    condition     = aws_lb_listener.http.default_action[0].type == "redirect" && length(aws_lb_listener.https) == 1
    error_message = "Avec certificat : redirection 80 -> 443 et listener HTTPS."
  }
}

run "refus_un_seul_sous_reseau" {
  command = plan

  variables {
    public_subnet_ids = ["subnet-0123456789abcdef0"]
  }

  expect_failures = [var.public_subnet_ids]
}

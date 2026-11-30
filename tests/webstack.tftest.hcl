# Tests du module avec un provider simulé : aucun appel à AWS, aucun coût.
# Lancement : terraform init && terraform test

mock_provider "aws" {
  # Valeurs réalistes : le provider vérifie le format des ARN et des ID
  mock_resource "aws_lb" {
    defaults = {
      arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:loadbalancer/app/test/0123456789abcdef"
    }
  }

  mock_resource "aws_lb_target_group" {
    defaults = {
      arn = "arn:aws:elasticloadbalancing:us-east-1:123456789012:targetgroup/test/0123456789abcdef"
    }
  }

  mock_resource "aws_launch_template" {
    defaults = {
      id = "lt-0123456789abcdef0"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }
}

variables {
  project               = "novasphere"
  environment           = "dev"
  vpc_id                = "vpc-12345678"
  subnet_ids            = ["subnet-aaaa1111", "subnet-bbbb2222"]
  ami_id                = "ami-12345678"
  instance_profile_name = "LabInstanceProfile"
}

# --- Ce que le cahier des charges exige du socle ---

run "imdsv2_obligatoire" {
  assert {
    condition     = aws_launch_template.web.metadata_options[0].http_tokens == "required"
    error_message = "Le Launch Template doit exiger IMDSv2 (http_tokens = required)."
  }
}

run "asg_minimum_2_et_controle_elb" {
  assert {
    condition     = aws_autoscaling_group.web.min_size >= 2
    error_message = "L'ASG doit garder au moins 2 instances."
  }

  assert {
    condition     = aws_autoscaling_group.web.health_check_type == "ELB"
    error_message = "L'ASG doit utiliser le contrôle de santé de l'ALB (ELB)."
  }
}

run "aucun_port_ssh" {
  assert {
    condition     = alltrue([for r in aws_security_group.web.ingress : r.from_port > 22 || r.to_port < 22])
    error_message = "Le SG des instances ne doit pas ouvrir le port 22."
  }

  assert {
    condition     = alltrue([for r in aws_security_group.alb.ingress : r.from_port > 22 || r.to_port < 22])
    error_message = "Le SG de l'ALB ne doit pas ouvrir le port 22."
  }
}

run "instances_joignables_seulement_par_alb" {
  assert {
    condition     = length(aws_security_group.web.ingress) == 1
    error_message = "Le SG des instances ne doit avoir qu'une règle entrante."
  }

  assert {
    condition     = alltrue([for r in aws_security_group.web.ingress : contains(r.security_groups, aws_security_group.alb.id)])
    error_message = "Le SG des instances ne doit accepter que le SG de l'ALB."
  }
}

run "nommage_par_environnement" {
  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_lb.web.name == "novasphere-prod-alb"
    error_message = "L'ALB doit porter le nom de son environnement."
  }
}

# --- Les validations des variables refusent les mauvaises valeurs ---

run "refuse_environnement_inconnu" {
  command = plan

  variables {
    environment = "test"
  }

  expect_failures = [var.environment]
}

run "refuse_un_seul_subnet" {
  command = plan

  variables {
    subnet_ids = ["subnet-aaaa1111"]
  }

  expect_failures = [var.subnet_ids]
}

run "refuse_asg_sous_2" {
  command = plan

  variables {
    min_size = 1
  }

  expect_failures = [var.min_size]
}

run "refuse_message_avec_html" {
  command = plan

  variables {
    status_message = "<script>alert(1)</script>"
  }

  expect_failures = [var.status_message]
}

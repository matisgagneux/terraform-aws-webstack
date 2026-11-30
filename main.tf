locals {
  name = "${var.project}-${var.environment}"
}

# --- Security Groups ---

# ALB Security Group
resource "aws_security_group" "alb" {
  name        = "${local.name}-alb"
  description = "ALB - HTTP depuis internet"
  vpc_id      = var.vpc_id

  ingress {
    description = "HTTP public"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Vers les instances"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${local.name}-alb" }
}

# Instances : port 80 seulement depuis l'ALB, pas de SSH
resource "aws_security_group" "web" {
  name        = "${local.name}-web"
  description = "Instances web - HTTP depuis le load balancer uniquement"
  vpc_id      = var.vpc_id

  ingress {
    description     = "HTTP depuis le load balancer"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  egress {
    description = "Sortie (paquets, SSM, Parameter Store)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${local.name}-web" }
}

# --- Launch Template ---

resource "aws_launch_template" "web" {
  name_prefix            = "${local.name}-web-"
  image_id               = var.ami_id
  instance_type          = var.instance_type
  vpc_security_group_ids = [aws_security_group.web.id]
  update_default_version = true

  iam_instance_profile {
    name = var.instance_profile_name
  }

  # IMDSv2 obligatoire
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # Le script reçoit le nom de l'environnement
  user_data = base64encode(templatefile("${path.module}/bootstrap.sh", {
    project        = var.project
    environment    = var.environment
    status_message = var.status_message
    region         = data.aws_region.current.region
  }))

  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "${local.name}-web" }
  }
}

data "aws_region" "current" {}

# --- Load Balancer ---

resource "aws_lb" "web" {
  name               = "${local.name}-alb"
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = var.subnet_ids

  drop_invalid_header_fields = true
}

resource "aws_lb_target_group" "web" {
  name     = "${local.name}-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = var.vpc_id

  # Good si répond 200
  health_check {
    path                = "/"
    matcher             = "200"
    interval            = 15
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  # Laisse 30 s aux requêtes en cours quand une instance est retirée
  deregistration_delay = 30
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.web.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.web.arn
  }
}

# --- Auto Scaling Group ---

resource "aws_autoscaling_group" "web" {
  # Nouvelle version du Launch Template = nouvel ASG, créé avant de détruire l ancien
  # (instance refresh interdit dans le Learner Lab)
  name                = "${local.name}-asg-v${aws_launch_template.web.latest_version}"
  vpc_zone_identifier = var.subnet_ids
  min_size            = var.min_size
  max_size            = var.max_size
  desired_capacity    = var.desired_capacity
  target_group_arns   = [aws_lb_target_group.web.arn]

  # Une instance que l'ALB juge malade est remplacée
  health_check_type         = "ELB"
  health_check_grace_period = 120

  # Terraform attend que les nouvelles instances soient saines derrière l ALB
  min_elb_capacity = var.min_size

  launch_template {
    id      = aws_launch_template.web.id
    version = aws_launch_template.web.latest_version
  }

  tag {
    key                 = "Name"
    value               = "${local.name}-web"
    propagate_at_launch = true
  }

  lifecycle {
    create_before_destroy = true
  }
}

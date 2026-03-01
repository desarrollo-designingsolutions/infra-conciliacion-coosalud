############################################
# VPC y Networking (usando VPC existente de RDS)
############################################
data "aws_vpc" "existing" {
  id = "vpc-0f994445c9d1f70b3"
}

# Obtener subnets públicas existentes
data "aws_subnets" "public" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.existing.id]
  }

  tags = {
    Type = "public"
  }
}

# Si no hay subnets con tag Type=public, obtener todas las subnets
data "aws_subnets" "all" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.existing.id]
  }
}

# Usar las primeras 2 subnets disponibles
locals {
  container_image = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com/${var.ecr_repository_name}:latest"
  fqdn            = "${var.subdomain}.${var.domain_name}"
  subnet_ids      = length(data.aws_subnets.public.ids) >= 2 ? slice(data.aws_subnets.public.ids, 0, 2) : slice(data.aws_subnets.all.ids, 0, 2)
}

# Obtener el Internet Gateway existente
data "aws_internet_gateway" "existing" {
  filter {
    name   = "attachment.vpc-id"
    values = [data.aws_vpc.existing.id]
  }
}

############################################
# Security Groups
############################################
resource "aws_security_group" "alb_sg" {
  name        = "conciliacion-alb-sg"
  description = "Security group for ALB"
  vpc_id      = data.aws_vpc.existing.id

  ingress {
    description = "HTTP from internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS from internet"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "conciliacion-alb-sg" }
}

resource "aws_security_group" "svc_sg" {
  name        = "conciliacion-svc-sg"
  description = "Security group for ECS service"
  vpc_id      = data.aws_vpc.existing.id

  ingress {
    description     = "Allow traffic from ALB"
    from_port       = 8501
    to_port         = 8501
    protocol        = "tcp"
    security_groups = [aws_security_group.alb_sg.id]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "conciliacion-svc-sg" }
}

# Regla para permitir que ECS se conecte a RDS
resource "aws_security_group_rule" "ecs_to_rds" {
  type                     = "ingress"
  from_port                = 3306
  to_port                  = 3306
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.svc_sg.id
  security_group_id        = "sg-050a573ad9c615d0e" # Security Group de RDS
  description              = "Allow ECS to connect to RDS"
}

############################################
# ACM Certificate con validación DNS
############################################
resource "aws_acm_certificate" "cert" {
  domain_name       = local.fqdn
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }

  tags = { Name = local.fqdn }
}

resource "aws_route53_record" "cert_validation" {
  for_each = {
    for dvo in aws_acm_certificate.cert.domain_validation_options :
    dvo.domain_name => {
      name  = dvo.resource_record_name
      type  = dvo.resource_record_type
      value = dvo.resource_record_value
    }
  }

  zone_id = var.hosted_zone_id
  name    = each.value.name
  type    = each.value.type
  ttl     = 60
  records = [each.value.value]
}

resource "aws_acm_certificate_validation" "cert" {
  certificate_arn         = aws_acm_certificate.cert.arn
  validation_record_fqdns = [for r in aws_route53_record.cert_validation : r.fqdn]
}

############################################
# Application Load Balancer
############################################
resource "aws_lb" "app_alb" {
  name               = "conciliacion-alb"
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb_sg.id]
  subnets            = local.subnet_ids
  idle_timeout       = 600 # 10 minutos para archivos grandes

  tags = { Name = "conciliacion-alb" }
}

resource "aws_lb_target_group" "tg" {
  name        = "conciliacion-tg"
  port        = 8501
  protocol    = "HTTP"
  vpc_id      = data.aws_vpc.existing.id
  target_type = "ip"

  health_check {
    path                = "/"
    protocol            = "HTTP"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    interval            = 30
    timeout             = 10
    matcher             = "200-399"
  }

  # Configuración para manejar conexiones largas
  deregistration_delay = 30

  stickiness {
    type            = "lb_cookie"
    cookie_duration = 86400 # 24 horas
    enabled         = true
  }

  lifecycle {
    create_before_destroy = true
  }

  tags = { Name = "conciliacion-tg" }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app_alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"
    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.app_alb.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-2016-08"
  certificate_arn   = aws_acm_certificate_validation.cert.certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.tg.arn
  }

  depends_on = [aws_acm_certificate_validation.cert]
}

############################################
# ECS Fargate
############################################
resource "aws_ecs_cluster" "this" {
  name = "conciliacion-cluster"
  tags = { Name = "conciliacion-cluster" }
}

# Rol de ejecución para ECS Tasks
data "aws_iam_policy_document" "ecs_task_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "task_execution_role" {
  name               = "conciliacion-ecsTaskExecutionRole"
  assume_role_policy = data.aws_iam_policy_document.ecs_task_assume.json
  tags               = { Name = "conciliacion-ecsTaskExecutionRole" }
}

resource "aws_iam_role_policy_attachment" "task_exec_attach" {
  role       = aws_iam_role.task_execution_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# Política adicional para crear log groups
data "aws_iam_policy_document" "logs_policy" {
  statement {
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]
    resources = ["arn:aws:logs:${var.aws_region}:*:log-group:/ecs/*"]
  }
}

resource "aws_iam_role_policy" "logs_policy" {
  name   = "ECSLogsPolicy"
  role   = aws_iam_role.task_execution_role.id
  policy = data.aws_iam_policy_document.logs_policy.json
}

resource "aws_iam_role" "task_role" {
  name               = "conciliacion-ecsTaskRole"
  assume_role_policy = data.aws_iam_policy_document.ecs_task_assume.json
  tags               = { Name = "conciliacion-ecsTaskRole" }
}

data "aws_iam_policy_document" "task_s3_policy" {
  statement {
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject"
    ]
    resources = ["arn:aws:s3:::conciliacion-coosalud-files/*"]
  }
  statement {
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::conciliacion-coosalud-files"]
  }
}

resource "aws_iam_role_policy" "task_s3_policy" {
  name   = "ECSTaskS3Policy"
  role   = aws_iam_role.task_role.id
  policy = data.aws_iam_policy_document.task_s3_policy.json
}

resource "aws_ecs_task_definition" "app" {
  family                   = "conciliacion-streamlit"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = 2048 # 2 vCPU para procesar archivos grandes
  memory                   = 4096 # 4 GB RAM para archivos de 200+ MB
  execution_role_arn       = aws_iam_role.task_execution_role.arn
  task_role_arn            = aws_iam_role.task_role.arn

  container_definitions = jsonencode([
    {
      name      = "app"
      image     = local.container_image
      essential = true
      portMappings = [
        {
          containerPort = 8501
          protocol      = "tcp"
        }
      ]
      environment = [
        { name = "S3_BUCKET", value = "conciliacion-coosalud-files" },
        { name = "S3_REGION", value = "us-east-1" },
        { name = "S3_PREFIX", value = "conciliacion/" }
      ]
      secrets = [
        {
          name      = "MYSQL_HOST"
          valueFrom = "${aws_secretsmanager_secret.app_secrets.arn}:MYSQL_HOST::"
        },
        {
          name      = "MYSQL_PORT"
          valueFrom = "${aws_secretsmanager_secret.app_secrets.arn}:MYSQL_PORT::"
        },
        {
          name      = "MYSQL_DB"
          valueFrom = "${aws_secretsmanager_secret.app_secrets.arn}:MYSQL_DB::"
        },
        {
          name      = "MYSQL_USER"
          valueFrom = "${aws_secretsmanager_secret.app_secrets.arn}:MYSQL_USER::"
        },
        {
          name      = "MYSQL_PASSWORD"
          valueFrom = "${aws_secretsmanager_secret.app_secrets.arn}:MYSQL_PASSWORD::"
        },
        {
          name      = "APP_USERS"
          valueFrom = "${aws_secretsmanager_secret.app_secrets.arn}:APP_USERS::"
        }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = "/ecs/conciliacion-streamlit"
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "ecs"
          "awslogs-create-group"  = "true"
        }
      }
    }
  ])

  tags = { Name = "conciliacion-streamlit" }
}

resource "aws_ecs_service" "app" {
  name            = "conciliacion-svc"
  cluster         = aws_ecs_cluster.this.id
  task_definition = aws_ecs_task_definition.app.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = local.subnet_ids
    security_groups  = [aws_security_group.svc_sg.id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.tg.arn
    container_name   = "app"
    container_port   = 8501
  }

  depends_on = [aws_lb_listener.https]

  tags = { Name = "conciliacion-svc" }
}

############################################
# Route53 DNS Record
############################################
resource "aws_route53_record" "app_alias" {
  zone_id = var.hosted_zone_id
  name    = local.fqdn
  type    = "A"

  alias {
    name                   = aws_lb.app_alb.dns_name
    zone_id                = aws_lb.app_alb.zone_id
    evaluate_target_health = false
  }
}

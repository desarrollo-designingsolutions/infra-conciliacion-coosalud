output "github_oidc_role_arn" {
  description = "ARN del rol IAM para GitHub Actions"
  value       = aws_iam_role.github_ecr_role.arn
}

output "ecr_repository_url" {
  description = "URI del repositorio ECR"
  value       = aws_ecr_repository.app.repository_url
}

output "app_url" {
  description = "URL de la aplicación"
  value       = "https://${local.fqdn}"
}

output "alb_dns_name" {
  description = "DNS name del Application Load Balancer"
  value       = aws_lb.app_alb.dns_name
}

output "ecs_cluster_name" {
  description = "Nombre del cluster ECS"
  value       = aws_ecs_cluster.this.name
}

output "ecs_service_name" {
  description = "Nombre del servicio ECS"
  value       = aws_ecs_service.app.name
}
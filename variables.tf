# Región AWS
variable "aws_region" {
  type    = string
  default = "us-east-1"
}

# Dominio raíz
variable "domain_name" {
  description = "Dominio raíz"
  type        = string
  default     = "utamsys.com.co"
}

# Subdominio (ej: conciliacion.utamsys.com.co)
variable "subdomain" {
  description = "Subdominio de la app"
  type        = string
  default     = "conciliacion"
}

# Hosted Zone ID (de Route 53)
variable "hosted_zone_id" {
  description = "ID de la zona hospedada en Route 53"
  type        = string
  default     = "Z056449437XL8336VKB9M"
}

# Conteo de tareas deseadas (para ECS)
variable "desired_count" {
  type    = number
  default = 1
}

# GitHub (para OIDC)
variable "github_owner" {
  description = "desarrollo-designingsolutions"
  type        = string
  default     = "desarrollo-designingsolutions"
}

variable "github_repo" {
  description = "conciliacion-coosalud"
  type        = string
  default     = "conciliacion-coosalud"
}

variable "github_allowed_refs" {
  description = "Refs autorizadas (branches/tags/PR)"
  type        = list(string)
  default     = ["ref:refs/heads/main", "pull_request"]
}

variable "ecr_repository_name" {
  description = "Conciliación Coosalud"
  type        = string
  default     = "conciliacion-coosalud"
}

/*
variable "container_image" {
  description = "Imagen Docker de tu app"
  type        = string
}
*/
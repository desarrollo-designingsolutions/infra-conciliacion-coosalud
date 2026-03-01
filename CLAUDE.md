# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Terraform infrastructure for deploying a containerized Streamlit application ("Conciliación Coosalud") on AWS ECS Fargate with full networking, CI/CD via GitHub Actions OIDC, and SSL termination.

## Common Commands

```bash
terraform init          # Initialize providers and backend
terraform fmt           # Format all .tf files
terraform validate      # Validate configuration syntax
terraform plan          # Preview changes
terraform apply         # Apply changes (requires confirmation)
terraform apply -auto-approve  # Apply without confirmation
```

## Architecture

**Compute**: ECS Fargate cluster running a Streamlit container (2 vCPU, 4GB RAM) from ECR image.

**Networking**: Uses a pre-existing VPC (`vpc-0f994445c9d1f70b3`) with 2 public subnets. ALB handles SSL termination (ACM cert) and routes HTTPS traffic to ECS tasks on port 8501. HTTP redirects to HTTPS.

**Domain**: `conciliacion.utamsys.com.co` via Route53 alias to ALB.

**Secrets**: MySQL and app credentials stored in AWS Secrets Manager, injected as environment variables into ECS tasks.

**CI/CD**: GitHub Actions workflow (`.github/workflows/deploy-ecr.yml`) uses OIDC to assume an IAM role, builds/pushes Docker images to ECR, and forces ECS redeployment on pushes to main.

**Database**: Connects to a pre-existing MySQL RDS instance. Security group rule allows ECS→RDS on port 3306.

## File Layout

| File | Purpose |
|------|---------|
| `main.tf` | ECS cluster/service/task, ALB, security groups, ACM cert, Route53, IAM roles |
| `ecr.tf` | ECR repository |
| `secrets.tf` | Secrets Manager secret and version |
| `github_oidc_role.tf` | GitHub Actions OIDC provider and IAM role |
| `variables.tf` | Input variable declarations |
| `terraform.tfvars` | Variable values |
| `outputs.tf` | Exported values (ALB DNS, ECR URL, app URL, OIDC role ARN) |
| `provider.tf` | AWS provider config (us-east-1) |
| `versions.tf` | Terraform and provider version constraints |

## Key Details

- **Terraform >= 1.7.0**, AWS provider ~> 5.0, TLS provider ~> 4.0
- **No remote backend** — state is local (`terraform.tfstate`)
- **No modules** — flat structure, all resources at root level
- **State files are tracked in git** — be cautious with sensitive data in state
- References pre-existing VPC/subnet/IGW infrastructure (not managed here)

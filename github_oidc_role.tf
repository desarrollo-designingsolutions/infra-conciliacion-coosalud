# OIDC provider de GitHub (thumbprint dinámico)
data "tls_certificate" "github_oidc" {
  url = "https://token.actions.githubusercontent.com"
}

resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.github_oidc.certificates[0].sha1_fingerprint]
}

# Refs permitidas: se arma a partir de variables (ver variables.tf)
locals {
  github_subs = [
    for r in var.github_allowed_refs :
    "repo:${var.github_owner}/${var.github_repo}:${r}"
  ]
}

data "aws_iam_policy_document" "github_assume_role" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = local.github_subs
    }
  }
}

resource "aws_iam_role" "github_ecr_role" {
  name               = "github-oidc-ecr-role"
  assume_role_policy = data.aws_iam_policy_document.github_assume_role.json
  description        = "Rol para que GitHub Actions pueda empujar imágenes a ECR (OIDC)"
}

# Permisos mínimos para push/pull a ECR
data "aws_iam_policy_document" "ecr_push_policy" {
  statement {
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
  statement {
    effect = "Allow"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:CompleteLayerUpload",
      "ecr:DescribeImages",
      "ecr:DescribeRepositories",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
      "ecr:ListImages"
    ]
    resources = [aws_ecr_repository.app.arn]
  }
}

resource "aws_iam_role_policy" "ecr_push_attach" {
  name   = "ECRPushPolicy"
  role   = aws_iam_role.github_ecr_role.id
  policy = data.aws_iam_policy_document.ecr_push_policy.json
}

# Permisos para actualizar el servicio de ECS
data "aws_iam_policy_document" "ecs_deploy_policy" {
  statement {
    effect = "Allow"
    actions = [
      "ecs:UpdateService",
      "ecs:DescribeServices"
    ]
    resources = [
      "arn:aws:ecs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:service/conciliacion-cluster/conciliacion-svc"
    ]
  }
}

resource "aws_iam_role_policy" "ecs_deploy_attach" {
  name   = "ECSDeployPolicy"
  role   = aws_iam_role.github_ecr_role.id
  policy = data.aws_iam_policy_document.ecs_deploy_policy.json
}
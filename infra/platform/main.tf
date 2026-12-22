terraform {
  required_version = ">= 1.5.0, < 2.0.0"
  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.17"
    }
  }
}

data "terraform_remote_state" "aws" {
  backend = "local"
  config = {
    path = var.aws_state_path
  }
}

locals {
  aws = data.terraform_remote_state.aws.outputs
}

provider "helm" {
  kubernetes {
    host                   = local.aws.cluster_endpoint
    cluster_ca_certificate = base64decode(local.aws.cluster_ca)
    exec {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", local.aws.cluster_name, "--region", local.aws.region]
    }
  }
}

resource "helm_release" "metrics_server" {
  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  version    = "3.12.2"
  namespace  = "kube-system"
}

resource "helm_release" "nginx" {
  name             = "nginx-ingress"
  repository       = "https://helm.nginx.com/stable"
  chart            = "nginx-ingress"
  version          = "2.9.2"
  namespace        = "nginx-ingress"
  create_namespace = true
  skip_crds        = true
  timeout          = 900
  values = [
    file("${path.module}/nginx-values.yaml"),
    yamlencode({ controller = { service = { loadBalancerSourceRanges = var.ingress_cidrs } } })
  ]
}

resource "helm_release" "keda" {
  name             = "keda"
  repository       = "https://kedacore.github.io/charts"
  chart            = "keda"
  version          = "2.16.1"
  namespace        = "keda"
  create_namespace = true
  values = [yamlencode({
    podIdentity = {
      aws = { irsa = { enabled = true, roleArn = local.aws.irsa_roles.keda } }
    }
  })]
}

resource "helm_release" "application" {
  name             = "togglemaster"
  chart            = "${path.module}/chart"
  namespace        = "togglemaster"
  create_namespace = true
  timeout          = 900
  values = [yamlencode({
    region    = local.aws.region
    queueUrl  = local.aws.sqs_url
    tableName = local.aws.dynamodb_table
    redisUrl  = "redis://${local.aws.redis_endpoint}:6379"
    imageTag  = var.image_tag
    images    = local.aws.ecr_repositories
    roles     = local.aws.irsa_roles
    secrets = {
      databaseUrls = local.aws.database_urls
      masterKey    = var.master_key
      serviceKey   = var.service_api_key
    }
    schemas = {
      auth      = file("${path.module}/../../auth-service/db/init.sql")
      flag      = file("${path.module}/../../flag-service/db/init.sql")
      targeting = file("${path.module}/../../targeting-service/db/init.sql")
    }
  })]
  depends_on = [helm_release.keda, helm_release.metrics_server, helm_release.nginx]
}

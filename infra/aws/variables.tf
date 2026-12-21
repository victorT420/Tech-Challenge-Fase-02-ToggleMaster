variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "name" {
  type    = string
  default = "togglemaster"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,20}$", var.name))
    error_message = "Use até 21 caracteres minúsculos, números ou hífens, começando com uma letra."
  }
}

variable "cluster_api_cidrs" {
  description = "CIDRs autorizados a acessar a API pública do EKS."
  type        = list(string)
  validation {
    condition     = length(var.cluster_api_cidrs) > 0 && alltrue([for cidr in var.cluster_api_cidrs : can(cidrnetmask(cidr))])
    error_message = "Informe ao menos um CIDR IPv4 válido."
  }
}

variable "db_password" {
  description = "Senha compartilhada pelos três bancos de demonstração."
  type        = string
  sensitive   = true
  validation {
    condition     = length(var.db_password) >= 16 && length(var.db_password) <= 128 && can(regex("^[A-Za-z0-9!#$%&()*+,.<=>?^_`{|}~-]+$", var.db_password))
    error_message = "Use 16 a 128 caracteres ASCII permitidos pelo RDS, sem espaços, aspas, barra, arroba ou dois-pontos."
  }
}

variable "node_instance_type" {
  type    = string
  default = "t3.medium"
}

variable "db_instance_class" {
  type    = string
  default = "db.t3.micro"
}

variable "redis_node_type" {
  type    = string
  default = "cache.t3.micro"
}

variable "aws_state_path" {
  type    = string
  default = "../aws/terraform.tfstate"
}

variable "ingress_cidrs" {
  description = "CIDRs IPv4 que podem acessar o NLB público."
  type        = list(string)
  validation {
    condition     = length(var.ingress_cidrs) > 0 && alltrue([for cidr in var.ingress_cidrs : can(cidrnetmask(cidr))])
    error_message = "Informe ao menos um CIDR IPv4 válido."
  }
}

variable "image_tag" {
  description = "Tag comum às cinco imagens publicadas por local/publish-ecr.ps1."
  type        = string
  default     = "20261221-171116"
  validation {
    condition     = can(regex("^[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,127}$", var.image_tag))
    error_message = "Informe uma tag Docker válida de até 128 caracteres."
  }
}

variable "master_key" {
  type      = string
  sensitive = true
  validation {
    condition     = length(var.master_key) >= 24
    error_message = "A chave mestra deve ter pelo menos 24 caracteres."
  }
}

variable "service_api_key" {
  type      = string
  sensitive = true
  validation {
    condition     = length(var.service_api_key) >= 24
    error_message = "A chave interna deve ter pelo menos 24 caracteres."
  }
}

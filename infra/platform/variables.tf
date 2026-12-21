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
  type    = string
  default = "latest"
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

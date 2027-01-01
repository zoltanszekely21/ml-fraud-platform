variable "env" {
  type        = string
  description = "Environment name (dev|uat|prod)"
}

variable "region_short" {
  type        = string
  description = "Short region code (e.g. weu)"
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "vnet_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "subnet_cidrs" {
  type = object({
    aks_system     = string
    aks_ml_serving = string
    aks_ml_batch   = string
    aks_llm        = string
    data_services  = string
    ai_services    = string
  })
  default = {
    aks_system     = "10.0.1.0/24"
    aks_ml_serving = "10.0.2.0/24"
    aks_ml_batch   = "10.0.3.0/24"
    aks_llm        = "10.0.4.0/24"
    data_services  = "10.0.10.0/24"
    ai_services    = "10.0.20.0/24"
  }
}

variable "tags" {
  type    = map(string)
  default = {}
}

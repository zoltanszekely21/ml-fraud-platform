variable "env"                       { type = string }
variable "region_short"              { type = string }
variable "resource_group_name"       { type = string }
variable "location"                  { type = string }
variable "kubernetes_version"        { type = string  default = "1.30" }
variable "subnet_ids"                { type = map(string) }
variable "aad_admin_group_object_ids" { type = list(string) }
variable "log_analytics_workspace_id" { type = string }

variable "system_node_pool" {
  type = object({
    vm_size    = string
    node_count = number
  })
  default = {
    vm_size    = "Standard_D4s_v5"
    node_count = 2
  }
}

variable "ml_serving_node_pool" {
  type = object({
    vm_size   = string
    min_count = number
    max_count = number
  })
  default = {
    vm_size   = "Standard_D8s_v5"
    min_count = 2
    max_count = 10
  }
}

variable "ml_batch_node_pool" {
  type = object({
    vm_size   = string
    min_count = number
    max_count = number
  })
  default = {
    vm_size   = "Standard_D8s_v5"
    min_count = 0
    max_count = 5
  }
}

variable "llm_node_pool" {
  type = object({
    vm_size   = string
    min_count = number
    max_count = number
  })
  default = {
    vm_size   = "Standard_D4s_v5"
    min_count = 1
    max_count = 5
  }
}

variable "tags" { type = map(string)  default = {} }

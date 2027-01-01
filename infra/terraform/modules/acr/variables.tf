variable "env" { type = string }
variable "region_short" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "sku" { type = string  default = "Premium" }
variable "georeplication_locations" { type = list(string)  default = [] }
variable "retention_days" { type = number  default = 30 }
variable "aks_kubelet_identity_object_id" { type = string }
variable "tags" { type = map(string)  default = {} }

variable "env" { type = string }
variable "region_short" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "capacity" { type = number  default = 1 }
variable "family" { type = string  default = "P" }
variable "sku_name" { type = string  default = "Premium" }
variable "subnet_id" { type = string  default = null }
variable "rdb_storage_connection_string" { type = string  default = null  sensitive = true }
variable "tags" { type = map(string)  default = {} }

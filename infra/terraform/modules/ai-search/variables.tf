variable "env" { type = string }
variable "region_short" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "sku" { type = string  default = "standard" }
variable "replica_count" { type = number  default = 1 }
variable "partition_count" { type = number  default = 1 }
variable "tags" { type = map(string)  default = {} }

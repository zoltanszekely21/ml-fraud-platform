variable "env" { type = string }
variable "region_short" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "retention_in_days" { type = number  default = 90 }
variable "tags" { type = map(string)  default = {} }

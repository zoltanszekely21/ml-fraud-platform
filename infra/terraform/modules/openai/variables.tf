variable "env" { type = string }
variable "region_short" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "gpt_model_name" { type = string  default = "gpt-4o" }
variable "gpt_model_version" { type = string  default = "2024-08-06" }
variable "gpt_capacity_tpm_thousands" { type = number  default = 200 }
variable "embedding_model_version" { type = string  default = "1" }
variable "embedding_capacity_tpm_thousands" { type = number  default = 100 }
variable "tags" { type = map(string)  default = {} }

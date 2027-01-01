variable "env" { type = string }
variable "region_short" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "postgres_version" { type = string  default = "16" }
variable "admin_username" { type = string }
variable "admin_password" { type = string  sensitive = true }
variable "sku_name" { type = string  default = "GP_Standard_D2s_v3" }
variable "storage_mb" { type = number  default = 65536 }
variable "backup_retention_days" { type = number  default = 14 }
variable "geo_redundant_backup_enabled" { type = bool  default = true }
variable "zone_redundant_ha" { type = bool  default = false }
variable "delegated_subnet_id" { type = string }
variable "private_dns_zone_id" { type = string }
variable "databases" {
  type    = list(string)
  default = ["mlflow", "feature_store", "audit", "investigations"]
}
variable "tags" { type = map(string)  default = {} }

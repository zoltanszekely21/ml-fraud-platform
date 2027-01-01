variable "subscription_id"             { type = string }
variable "tenant_id"                   { type = string }
variable "cost_center"                 { type = string  default = "fraud-platform-dev" }
variable "aks_admin_group_object_ids"  { type = list(string) }
variable "postgres_admin_username"     { type = string  sensitive = true }
variable "postgres_admin_password"     { type = string  sensitive = true }
variable "postgres_private_dns_zone_id" { type = string }

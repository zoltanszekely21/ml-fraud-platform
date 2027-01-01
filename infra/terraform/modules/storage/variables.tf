variable "env" { type = string }
variable "region_short" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "replication_type" { type = string  default = "RAGZRS" }
variable "containers" {
  type    = list(string)
  default = ["audit", "mlflow-artifacts", "training-data", "drift-reports", "reference-datasets"]
}
variable "tags" { type = map(string)  default = {} }

variable "env" { type = string }
variable "region_short" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "eh_sku" { type = string  default = "Standard" }
variable "eh_capacity" { type = number  default = 1 }
variable "partition_count" { type = number  default = 4 }
variable "message_retention_days" { type = number  default = 7 }
variable "eventhubs" {
  type    = list(string)
  default = ["transactions.raw", "transactions.scored", "transactions.flagged"]
}
variable "sb_sku" { type = string  default = "Standard" }
variable "servicebus_topics" {
  type    = list(string)
  default = ["drift-detected", "retraining-triggered", "model-promoted", "incident-declared"]
}
variable "tags" { type = map(string)  default = {} }

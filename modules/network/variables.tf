variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "name_prefix" { type = string }
variable "tags" { type = map(string) }

variable "address_space" {
  type    = string
  default = "10.14.0.0/16"
}

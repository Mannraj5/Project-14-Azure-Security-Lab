variable "subscription_id" {
  description = "My own lab subscription. Set explicitly: my login can see another one by default."
  type        = string
}

variable "expected_subscription_name" {
  description = "Safety catch: the plan stops if subscription_id belongs to anything else."
  type        = string
  default     = "Azure for Students"
}

variable "secret_admin_object_id" {
  description = "Object ID of my user. Not read from the login, because CI plans as a different identity."
  type        = string
}

variable "location" {
  type    = string
  default = "australiaeast"
}

variable "owner" {
  type    = string
  default = "manraj"
}

variable "alert_email" {
  type    = string
  default = ""
}

variable "hardened" {
  description = "Set to false only for the Defender for Cloud 'before' measurement."
  type        = bool
  default     = true
}

variable "admin_ip_rules" {
  type    = list(string)
  default = []
}

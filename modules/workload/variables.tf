variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "name_prefix" { type = string }
variable "tags" { type = map(string) }
variable "subnet_id" { type = string }

variable "unique_suffix" {
  description = "Short random text: storage and vault names are unique across all of Azure."
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9]{4,8}$", var.unique_suffix))
    error_message = "unique_suffix must be 4 to 8 lower-case letters or digits."
  }
}

variable "tenant_id" { type = string }

variable "secret_admin_object_id" {
  description = "Object ID of the person who writes secrets into the vault."
  type        = string
}

variable "ssh_public_key" {
  description = "Azure insists on a key for Linux VMs. The private half was deleted, so nobody can sign in with it."
  type        = string
}

variable "vm_size" {
  description = "B1s and B1ms are not offered to this student subscription in Australia East."
  type        = string
  default     = "Standard_B2ats_v2"
}

variable "log_analytics_workspace_id" { type = string }

variable "hardened" {
  description = "true = the finished design. false = the Defender for Cloud 'before' picture: same workload, hardening left out."
  type        = bool
  default     = true
}

variable "admin_ip_rules" {
  description = "Public IPs allowed through the vault firewall. Empty = only the workload subnet."
  type        = list(string)
  default     = []
}

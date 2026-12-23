variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "name_prefix" { type = string }
variable "tags" { type = map(string) }
variable "subscription_id" { type = string }

variable "rules_path" {
  description = "Folder with rules.yaml and one .kql file per rule."
  type        = string
}

variable "alert_email" {
  description = "Where alerts go. Empty = alerts show in the portal only."
  type        = string
  default     = ""
}

variable "daily_quota_gb" {
  description = "Hard daily cap on paid log ingestion."
  type        = number
  default     = 0.5
  validation {
    condition     = var.daily_quota_gb > 0 && var.daily_quota_gb <= 1
    error_message = "Keep the cap above 0 and at most 1 GB: this is paid from student credit."
  }
}

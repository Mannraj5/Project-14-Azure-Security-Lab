variable "subscription_id" {
  description = "Subscription the guardrails are assigned to."
  type        = string
  validation {
    condition     = can(regex("^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$", var.subscription_id))
    error_message = "subscription_id must be a lower-case GUID, without the /subscriptions/ prefix."
  }
}

variable "allowed_locations" {
  description = "Regions where resources and resource groups may be created."
  type        = list(string)
  default     = ["australiaeast"]
  validation {
    condition     = length(var.allowed_locations) > 0
    error_message = "At least one region is needed, or nothing can be deployed."
  }
}

variable "required_tags" {
  description = "Tags every resource and resource group must have."
  type        = list(string)
  default     = ["Owner", "Project"]
}

variable "excluded_resource_groups" {
  description = "Resource groups Azure creates by itself, without tags."
  type        = list(string)
  default     = ["NetworkWatcherRG"]
}

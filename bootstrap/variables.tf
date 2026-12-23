variable "subscription_id" {
  type = string
}

variable "expected_subscription_name" {
  type    = string
  default = "Azure for Students"
}

variable "admin_object_id" {
  description = "Object ID of my user: may read and write the Terraform state."
  type        = string
}

variable "budget_alert_email" {
  type = string
}

variable "location" {
  type    = string
  default = "australiaeast"
}

variable "owner" {
  type    = string
  default = "manraj"
}

# GitHub's immutable OIDC subjects contain the numeric IDs, so a deleted and re-created
# repo with the same name can't inherit this access.
variable "github_owner" {
  type    = string
  default = "Mannraj5"
}

variable "github_owner_id" {
  type    = string
  default = "224984902"
}

variable "github_repo" {
  type    = string
  default = "Project-14-Azure-Security-Lab"
}

variable "github_repo_id" {
  description = "gh api repos/<owner>/<repo> --jq .id"
  type        = string
  validation {
    condition     = can(regex("^[0-9]+$", var.github_repo_id))
    error_message = "github_repo_id is the numeric repository ID."
  }
}

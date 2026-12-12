variable "repository_names" {
  description = "Managed repository names considered for collection default-branch settings."
  type        = list(string)
  default     = []
}

variable "repository_name_prefix" {
  description = "Prefix identifying collection repositories covered by these rules."
  type        = string
  default     = "ansible-collection-"

  validation {
    condition     = length(trimspace(var.repository_name_prefix)) > 0
    error_message = "repository_name_prefix must not be empty."
  }
}

variable "required_check_context" {
  description = "The single required status-check context on main."
  type        = string
  default     = "collection-ci"

  validation {
    condition     = length(trimspace(var.required_check_context)) > 0
    error_message = "required_check_context must not be empty."
  }
}

variable "semver_tag_pattern" {
  description = "Anchored regular expression for semantic-version tags without a v prefix."
  type        = string
  default     = "^(0|[1-9][0-9]*)[.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*)(-((0|[1-9][0-9]*|[0-9A-Za-z-]*[A-Za-z-][0-9A-Za-z-]*)([.](0|[1-9][0-9]*|[0-9A-Za-z-]*[A-Za-z-][0-9A-Za-z-]*))*))?([+][0-9A-Za-z-]+([.][0-9A-Za-z-]+)*)?$"

  validation {
    condition     = length(trimspace(var.semver_tag_pattern)) > 0
    error_message = "semver_tag_pattern must not be empty."
  }
}

variable "major_tag_pattern" {
  description = "Anchored regular expression for floating v<major> tags."
  type        = string
  default     = "^v(0|[1-9][0-9]*)$"

  validation {
    condition     = length(trimspace(var.major_tag_pattern)) > 0
    error_message = "major_tag_pattern must not be empty."
  }
}

variable "excluded_repos" {
  description = "Collection repositories excluded from the rulesets and main default-branch setting."
  type        = list(string)
  default     = []
}

variable "github_owner" {
  description = "Organization that owns the rulesets."
  type        = string
}

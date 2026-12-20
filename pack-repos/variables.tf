variable "pack_repo_names" {
  description = "Names of Cribl stream pack repositories to create from the shared template."
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for name in var.pack_repo_names : can(regex("^cc-stream-[a-z0-9]+(-[a-z0-9]+)*-io$", name))
    ])
    error_message = "Every pack repo name must match cc-stream-<lowercase-alphanumeric-segments>-io."
  }
}

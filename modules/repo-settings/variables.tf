variable "name" {
  description = "Repo name without owner. The owner is supplied by the calling module's GitHub provider, so it never appears here."
  type        = string
}

variable "description" {
  description = "Repo description (1-line, shown on GitHub)."
  type        = string
}

variable "topics" {
  description = "GitHub topic tags."
  type        = list(string)
  default     = []
}

variable "homepage_url" {
  description = "Repository homepage URL shown on GitHub. Null leaves it unset."
  type        = string
  default     = null
}

variable "auto_init" {
  description = "Whether a created repository starts with a first commit. False creates it empty, for a first push that brings its own history. Existing repositories ignore it."
  type        = bool
  default     = true
}

variable "is_template" {
  description = "Whether this repository can be used as a GitHub template repository."
  type        = bool
  default     = false
}

variable "template" {
  description = <<-EOT
    Optional GitHub template source used when creating this repository. The
    owner and repository identify the source; include_all_branches defaults to
    false. GitHub does not retain the template origin after creation, so this
    input is ignored for existing repositories.
  EOT
  type = object({
    owner                = string
    repository           = string
    include_all_branches = optional(bool, false)
  })
  default = null

  validation {
    condition = var.template == null ? true : alltrue([
      for part in [var.template.owner, var.template.repository] : part != "" && part == trimspace(part)
    ])
    error_message = "template.owner and template.repository must be non-empty and have no leading or trailing whitespace."
  }
}

variable "visibility" {
  description = <<-EOT
    Repo visibility: "public" or "private". Drives the secret-scanning cost
    gate. Secret scanning and push protection require GitHub Advanced Security
    on private repos (paid: Secret Protection) but are free on public repos, so
    the module only sets the security_and_analysis block when this is "public".
    A private repo therefore never has a paid feature enabled by an apply.
  EOT
  type        = string

  validation {
    condition     = contains(["public", "private"], var.visibility)
    error_message = "visibility must be one of: public, private."
  }
}

variable "live_visibility" {
  description = <<-EOT
    The repo's current visibility on GitHub, or null for a repo that does not
    exist yet. GitHub evaluates secret scanning against the visibility a repo
    has before the request, so a repo still private on GitHub gets no
    security_and_analysis block in the apply that makes it public; the next
    apply adds it.
  EOT
  type        = string
  default     = null
}

variable "archived" {
  description = <<-EOT
    Archive the repository. Defaults to false. The GitHub API does not
    support unarchiving, so this is one-way: only set true for a repo that is
    permanently frozen (superseded, consolidated elsewhere, etc.) — record
    the reason in an ADR or the repo's own README, and reference it in
    the selected org config. Archiving itself is applied here so a later plan
    doesn't show drift once the repo is archived out-of-band, but most other
    settings on an already-archived repo are read-only via the GitHub API;
    don't add new managed attributes to an archived entry expecting them to
    apply.
  EOT
  type        = bool
  default     = false
}

variable "allow_rebase_merge" {
  description = "Allow rebase merging. An App's rebase merge writes unsigned commits, which required_signatures refuses."
  type        = bool
  default     = false
}

variable "allow_update_branch" {
  description = "Show the \"Update branch\" button on pull requests whose head is behind the base. Defaults to false."
  type        = bool
  default     = false
}

variable "fork_of" {
  description = "Optional upstream repository in <owner>/<repo> form; unset leaves this repository's fork arguments unset."
  type        = string
  default     = null

  validation {
    condition = var.fork_of == null ? true : (
      length(split("/", var.fork_of)) == 2 &&
      alltrue([
        for part in split("/", var.fork_of) : part != "" && part == trimspace(part)
      ])
    )
    error_message = "fork_of must be in the form <owner>/<repo> with non-empty owner and repo."
  }
}

variable "actions_access_level" {
  description = "Optional access level for GitHub Actions workflows outside this repository: none, user, organization or enterprise. Unset leaves the live setting unmanaged."
  type        = string
  default     = null
  validation {
    condition     = var.actions_access_level == null ? true : contains(["none", "user", "organization", "enterprise"], var.actions_access_level)
    error_message = "actions_access_level must be none, user, organization or enterprise."
  }
}

variable "pages_build_type" {
  description = "Optional GitHub Pages build type. \"workflow\" publishes from GitHub Actions. Unset leaves Pages unmanaged."
  type        = string
  default     = null

  validation {
    condition     = var.pages_build_type == null ? true : var.pages_build_type == "workflow"
    error_message = "pages_build_type must be workflow when set."
  }
}

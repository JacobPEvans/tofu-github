# Enforcement inputs accept disabled, evaluate, or active.
variable "markdown_lint_enforcement" {
  description = "Org markdown-lint enforcement. Evaluate reports in Insights without blocking; activate when the fleet is green."
  type        = string
  default     = "evaluate"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.markdown_lint_enforcement)
    error_message = "markdown_lint_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "conventions_enforcement" {
  description = "Org repo-conventions presence checks: LICENSE, AGENTS.md, Nix dev shell, release-please config. Evaluate reports without blocking; the CONVENTIONS_STRICT repo variable opts a repo into failure."
  type        = string
  default     = "evaluate"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.conventions_enforcement)
    error_message = "conventions_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "ai_review_enforcement" {
  description = "Org-wide AI review injects .github/ai-review.yml into every repo's PRs and runs PR-Agent on the model router. Evaluate reports without gating; active waits through a router outage, then fails and blocks merges."
  type        = string
  default     = "evaluate"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.ai_review_enforcement)
    error_message = "ai_review_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "docs_publisher_enforcement" {
  description = "Documentation publisher requires its configured approval count; release and triage apps bypass PRs."
  type        = string
  default     = "active"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.docs_publisher_enforcement)
    error_message = "docs_publisher_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "org_branch_protection_enforcement" {
  description = "Default-branch rules require signatures, branch-name pattern, Conventional Commit messages, and PR thread resolution; no bypass, including for admins."
  type        = string
  default     = "active"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.org_branch_protection_enforcement)
    error_message = "org_branch_protection_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "required_signatures_enforcement" {
  description = "Controls signature enforcement on non-protected branches; protected refs remain active."
  type        = string
  default     = "active"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.required_signatures_enforcement)
    error_message = "required_signatures_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "org_review_gate_enforcement" {
  description = "Default-branch gate requires one approval and CODEOWNER review; OrganizationAdmin and release automation bypass in pull_request mode, all others need review."
  type        = string
  default     = "disabled"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.org_review_gate_enforcement)
    error_message = "org_review_gate_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "org_gitflow_base_enforcement" {
  description = "Git-flow base applies only to local.gitflow_repos: signatures on main and develop."
  type        = string
  default     = "active"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.org_gitflow_base_enforcement)
    error_message = "Enforcement must be one of: disabled, evaluate, active."
  }
}

variable "org_gitflow_main_enforcement" {
  description = "Git-flow main applies only to local.gitflow_repos: PRs (no direct pushes), merge commits only, thread resolution, and Conventional-Commits-or-merge messages; signatures are enforced by org-gitflow-base and the protected-branch signature ruleset."
  type        = string
  default     = "active"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.org_gitflow_main_enforcement)
    error_message = "org_gitflow_main_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "org_gitflow_develop_enforcement" {
  description = "Git-flow develop applies only to local.gitflow_repos: PRs (no direct pushes), merge methods from config/rulesets-defaults.yml, and the Conventional-Commits-or-merge message pattern; signatures are enforced by org-gitflow-base and org-wide rulesets."
  type        = string
  default     = "active"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.org_gitflow_develop_enforcement)
    error_message = "org_gitflow_develop_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "org_copilot_review_enforcement" {
  description = "Pilot targets explicit branches and repos in selected copilot-review.yml, not property matches; expand it there. Paid: AI credits per review, no seats or pooled allowance; review_on_push=false caps about one review per PR."
  type        = string
  default     = "active"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.org_copilot_review_enforcement)
    error_message = "org_copilot_review_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "org_push_protection_enforcement" {
  description = "Native max_file_size and file_extension_restriction rules cover every repo/ref at the git layer, without workflow runs."
  type        = string
  default     = "active"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.org_push_protection_enforcement)
    error_message = "org_push_protection_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "org_code_scanning_enforcement" {
  description = "Require CodeQL default-setup results on public repositories' default branch and main before updates. Evaluate reports without blocking until every target repository has a configured CodeQL analysis."
  type        = string
  default     = "evaluate"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.org_code_scanning_enforcement)
    error_message = "org_code_scanning_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "unmanaged_repositories" {
  description = "Repositories whose labels are not read at plan time; their labels get no import."
  type        = set(string)
  default     = []
}

variable "codeql_import_enabled" {
  description = "Whether import blocks adopt live repos, org Actions settings, CodeQL setup and the Default runner group."
  type        = bool
  default     = true
}

variable "code_security_configuration_id" {
  description = "Enterprise code security configuration attached to every repository and set as the default for new ones; 0 manages none."
  type        = number
  default     = 284714
}

variable "org_merge_gate_enforcement" {
  description = "org-merge-gate-* required checks block merges to main; each selected repo needs a live gate context on main before activation or its PRs freeze."
  type        = string
  default     = "active"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.org_merge_gate_enforcement)
    error_message = "org_merge_gate_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "merge_gate_strict_enforcement" {
  description = "org-merge-gate-strict-* required checks require pull requests to be up to date with their base branch before merging, except for the automation apps in merge-gate-strict.tf. Evaluate reports in Insights without blocking."
  type        = string
  default     = "evaluate"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.merge_gate_strict_enforcement)
    error_message = "merge_gate_strict_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "org_upstream_fork_protection_enforcement" {
  description = "For upstream_fork=true, default branch requires PRs and merge commits; deletion and force-push are forbidden."
  type        = string
  default     = "active"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.org_upstream_fork_protection_enforcement)
    error_message = "org_upstream_fork_protection_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "org_branch_write_restriction_enforcement" {
  description = "Org-wide active branch-write restriction blocks actors outside var.automation_bypass_app_ids from creating/updating branches except main."
  type        = string
  default     = "active"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.org_branch_write_restriction_enforcement)
    error_message = "org_branch_write_restriction_enforcement must be one of: disabled, evaluate, active."
  }
}

variable "automation_bypass_app_ids" {
  description = "Required workspace list with no default: GitHub App IDs allowed to create/update branches covered by the restriction. Non-empty avoids locking out all automation; include every branch-writer (Actions, dependency-update, release, and org apps)."
  type        = list(number)

  validation {
    condition     = length(var.automation_bypass_app_ids) > 0
    error_message = "automation_bypass_app_ids must list at least one GitHub App ID."
  }
}

variable "merge_bypass_app_ids" {
  description = "GitHub App IDs allowed to update repositories listed in merge-restriction.yml through pull requests."
  type        = list(number)
  default     = []
}

# Workspace selectors.
variable "github_owner" {
  description = "GitHub org login to manage: 1-39 letters, digits, or hyphens."
  type        = string
  default     = "dryvist"

  validation {
    condition     = can(regex("^[A-Za-z0-9-]{1,39}$", var.github_owner))
    error_message = "github_owner must contain 1-39 letters, numbers, or hyphens."
  }
}

variable "dryvist_org_extras" {
  description = "Enable organization-specific opt-in policies."
  type        = bool
  default     = true
}

variable "org_automerge_manual_enforcement" {
  description = "Enforces automerge=manual review: one approval on main/develop; OrganizationAdmin, configured agent, triage, and release apps bypass."
  type        = string
  default     = "active"

  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.org_automerge_manual_enforcement)
    error_message = "org_automerge_manual_enforcement must be one of: disabled, evaluate, active."
  }
}

# Hermes PR-review webhook sends pull_request events; created only when both
# variables are set.
variable "hermes_webhook_url" {
  description = "Hermes PR-review intake URL; empty skips the webhook."
  type        = string
  sensitive   = true
  default     = ""
}

variable "hermes_webhook_secret" {
  description = "GitHub HMAC signing secret (X-Hub-Signature-256); empty skips the webhook."
  type        = string
  sensitive   = true
  default     = ""
}

# Event queue intake for check_run and pull_request events. Off until the intake
# records exist in Vault, so the plan never reads absent paths.
variable "event_queue_webhook_enabled" {
  description = "Create the event queue org webhook from the intake records in Vault."
  type        = bool
  default     = false
}

variable "event_forwarder_enabled" {
  description = "Enable the org-wide event-forwarder required workflow."
  type        = bool
  default     = false
}

variable "event_forwarder_enforcement" {
  description = "Event-forwarder required-workflow enforcement mode."
  type        = string
  default     = "evaluate"
  validation {
    condition     = contains(["disabled", "evaluate", "active"], var.event_forwarder_enforcement)
    error_message = "Use disabled, evaluate or active."
  }
}

variable "release_settle_wait_minutes" {
  description = "Minutes a release-please pull request's Merge Gate waits after the PR's last update (the release-settle environment's wait timer). Each rebuild restarts it, so a burst of merges ships as one release."
  type        = number
  default     = 5

  validation {
    condition     = var.release_settle_wait_minutes >= 1 && var.release_settle_wait_minutes <= 43200 && floor(var.release_settle_wait_minutes) == var.release_settle_wait_minutes
    error_message = "release_settle_wait_minutes must be a whole number from 1 to 43200 (GitHub's wait timer range)."
  }
}

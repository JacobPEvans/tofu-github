# Org-wide branch-protection — quality rules on default branches not covered
# by the git-flow or upstream-fork rulesets.
#
# Reverse-engineered from the pre-Terraform "main" org ruleset plus new
# directives: Conventional Commits enforcement and PR
# thread resolution. Existing owners use the shared App bypass for PRs;
# trunk-based owners allow only the human org-admin role. The companion
# required_signatures_protected_branches rule enforces signatures on protected
# refs on legacy owners; trunk-based owners require signatures on every default branch.
# Review-count enforcement lives in org_review_gate so its actors do not
# change the rules in this ruleset.
#
# Import-on-first-apply: the import block below adopts the live ruleset
# into Terraform state so apply reconciles instead of creating a duplicate.
# Only the existing flat-config workspace adopts this organization-specific ID.
import {
  for_each = try(local.ruleset_imports.org_branch_protection, null) == null ? {} : { existing = local.ruleset_imports.org_branch_protection }
  to       = restapi_object.org_branch_protection
  id       = "/orgs/${var.github_owner}/rulesets/${each.value}"
}

removed {
  from = github_organization_ruleset.org_branch_protection

  lifecycle {
    destroy = false
  }
}

resource "restapi_object" "org_branch_protection" {
  path         = "/orgs/${var.github_owner}/rulesets"
  id_attribute = "id"
  # Fields GitHub adds to a ruleset response; they never appear in the request body.
  ignore_changes_to = ["_links", "created_at", "id", "node_id", "source", "source_type", "updated_at"]

  data = jsonencode({
    name          = "org-branch-protection"
    target        = "branch"
    enforcement   = var.org_branch_protection_enforcement
    bypass_actors = local.trunk_based_config.enabled ? local.trunk_based_bypass_actors : local.protected_signature_bypass_actors
    conditions = {
      ref_name = {
        include = ["~DEFAULT_BRANCH"]
        exclude = []
      }
      # Legacy owners exclude git-flow and upstream-fork repos. A trunk-based
      # owner has no exclusions, so this ruleset covers every repository.
      repository_property = {
        include = []
        exclude = local.trunk_based_config.enabled ? [] : [
          {
            name            = "gitflow"
            property_values = ["true"]
            source          = "custom"
          },
          {
            name            = github_organization_custom_properties.upstream_fork.property_name
            property_values = ["true"]
            source          = "custom"
          },
        ]
      }
    }
    rules = concat(
      [
        { type = "required_signatures" },
        {
          type = "branch_name_pattern"
          parameters = {
            operator = local.branch_protection_defaults.branch_name_operator
            pattern  = local.branch_protection_defaults.branch_name_pattern
            negate   = false
            name     = ""
          }
        },
        {
          type = "pull_request"
          parameters = merge(local.pull_request_rule_base, {
            required_approving_review_count   = 0
            dismiss_stale_reviews_on_push     = false
            require_code_owner_review         = false
            require_last_push_approval        = false
            required_review_thread_resolution = local.trunk_based_config.enabled
            allowed_merge_methods             = local.trunk_based_config.enabled ? ["squash"] : local.branch_protection_defaults.allowed_merge_methods
          })
        },
        {
          type = "commit_message_pattern"
          parameters = {
            name     = "conventional-commits"
            operator = "regex"
            pattern  = local.commit_message_pattern
            negate   = false
          }
        },
        { type = "deletion" },
        { type = "non_fast_forward" },
      ],
      # slice keeps the tuple type in both cases; a conditional against [] cannot unify these object shapes.
      slice([
        { type = "required_linear_history" },
        {
          type = "required_status_checks"
          parameters = {
            do_not_enforce_on_create             = true
            strict_required_status_checks_policy = false
            required_status_checks = [{
              # try(): slice evaluates both items even for orgs without a merge gate; the precondition guards trunk orgs.
              context = try(local.merge_gate_contexts["gate"].context, null)
              integration_id = try(one(
                github_organization_ruleset.org_merge_gate["gate"].rules[0].required_status_checks[0].required_check
              ).integration_id, null)
            }]
          }
        },
      ], 0, local.trunk_based_config.enabled ? 2 : 0),
    )
  })

  lifecycle {
    precondition {
      condition     = !local.trunk_based_config.enabled || try(local.merge_gate_contexts["gate"].context, null) == "gate / Merge Gate"
      error_message = "trunk-based protection requires the configured gate context to be gate / Merge Gate."
    }
  }

  depends_on = [github_organization_custom_properties.gitflow]
}

# Org-wide signature enforcement on non-protected branches.
#
# This ruleset already exists live and is adopted. Its address and import stay
# stable; only its ref conditions change. Protected refs receive signatures
# from required_signatures_protected_branches, without the fixer App bypass.
# Only the existing flat-config workspace adopts this organization-specific ID.
import {
  for_each = try(local.ruleset_imports.required_signatures, null) == null ? {} : { existing = local.ruleset_imports.required_signatures }
  to       = github_organization_ruleset.required_signatures
  id       = each.value
}

resource "github_organization_ruleset" "required_signatures" {
  name        = "required_signatures"
  target      = "branch"
  enforcement = var.required_signatures_enforcement

  conditions {
    ref_name {
      include = ["~ALL"]
      exclude = ["~DEFAULT_BRANCH", "refs/heads/main", "refs/heads/develop"]
    }
    repository_property {
      exclude = [{
        name            = github_organization_custom_properties.upstream_fork.property_name
        property_values = ["true"]
        source          = "custom"
      }]
    }
  }

  rules {
    required_signatures = true
  }

  dynamic "bypass_actors" {
    for_each = concat(
      [for actor_id in local.required_signatures_bypass_app_ids : {
        actor_id    = actor_id
        actor_type  = "Integration"
        bypass_mode = "always"
      }],
      local.protected_signature_bypass_actors,
    )
    content {
      actor_id    = bypass_actors.value.actor_id
      actor_type  = bypass_actors.value.actor_type
      bypass_mode = bypass_actors.value.bypass_mode
    }
  }
}

# Required signatures on protected default branches, excluding upstream forks,
# plus the shared main/develop protected refs. This rule is always active and
# excludes the PR fixer App from its bypass actors even if an org's universal
# actor list includes that App.
resource "github_organization_ruleset" "required_signatures_protected_branches" {
  name        = "org-required-signatures-protected-branches"
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH", "refs/heads/main", "refs/heads/develop"]
      exclude = []
    }
    repository_property {
      exclude = [{
        name            = github_organization_custom_properties.upstream_fork.property_name
        property_values = ["true"]
        source          = "custom"
      }]
    }
  }

  rules {
    required_signatures = true
  }

  dynamic "bypass_actors" {
    for_each = local.protected_signature_bypass_actors
    content {
      actor_id    = bypass_actors.value.actor_id
      actor_type  = bypass_actors.value.actor_type
      bypass_mode = bypass_actors.value.bypass_mode
    }
  }
}

# Commit subjects on every non-default branch, so a bad subject is refused at
# push rather than at merge. Merge messages pass (branch syncs, git-flow main);
# default branches keep their own stricter rules above.
resource "github_organization_ruleset" "commit_subject_branches" {
  name        = "org-commit-subject-branches"
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~ALL"]
      exclude = ["~DEFAULT_BRANCH"]
    }
    repository_property {
      exclude = [{
        name            = github_organization_custom_properties.upstream_fork.property_name
        property_values = ["true"]
        source          = "custom"
      }]
    }
  }

  rules {
    commit_message_pattern {
      name     = "conventional-commits-or-merge"
      operator = "regex"
      pattern  = local.gitflow_commit_message_pattern
      negate   = false
    }
  }

  dynamic "bypass_actors" {
    for_each = local.universal_bypass_actors
    content {
      actor_id    = bypass_actors.value.actor_id
      actor_type  = bypass_actors.value.actor_type
      bypass_mode = bypass_actors.value.bypass_mode
    }
  }
}

# Org-wide review gate — resolved review threads on PRs, no required approval.
#
# Separate ruleset (rather than rolled into org_branch_protection) so the
# bypass actors below apply ONLY to review enforcement, not
# to signed commits or commit format. It requires no approving or CODEOWNER
# review; enabling it adds only the thread-resolution rule.
#
# bypass_mode = "pull_request": admins bypass on merge only, not on push.
# Pushes still satisfy every other rule (signed, conventional).
# Granting an additional account the OrganizationAdmin role extends this
# bypass to them — review the role assignments before adding admins.
removed {
  from = github_organization_ruleset.org_review_gate

  lifecycle {
    destroy = false
  }
}

import {
  for_each = try(local.ruleset_imports.org_review_gate, null) == null ? {} : { existing = local.ruleset_imports.org_review_gate }
  to       = restapi_object.org_review_gate
  id       = "/orgs/${var.github_owner}/rulesets/${each.value}"
}

resource "restapi_object" "org_review_gate" {
  path         = "/orgs/${var.github_owner}/rulesets"
  id_attribute = "id"
  # Fields GitHub adds to a ruleset response; they never appear in the request body.
  ignore_changes_to = ["_links", "created_at", "id", "node_id", "source", "source_type", "updated_at"]

  data = jsonencode({
    name        = "org-review-gate"
    target      = "branch"
    enforcement = var.org_review_gate_enforcement
    conditions = {
      ref_name = {
        include = ["~DEFAULT_BRANCH"]
        exclude = []
      }
      # Git-flow repos are excluded so the review gate never binds develop (their
      # default branch), where direct pushes and back-merges must flow freely.
      # A gated main on a git-flow repo would be re-added by an org-gitflow-main
      # variant if/when this ruleset is enabled — today it is disabled by default.
      repository_property = {
        include = []
        exclude = [{
          name            = "gitflow"
          property_values = ["true"]
          source          = "custom"
        }]
      }
    }
    rules = [{
      type = "pull_request"
      parameters = merge(local.pull_request_rule_base, {
        required_approving_review_count   = 0
        dismiss_stale_reviews_on_push     = false
        require_code_owner_review         = false
        require_last_push_approval        = false
        required_review_thread_resolution = false
        allowed_merge_methods             = local.branch_protection_defaults.allowed_merge_methods
      })
    }]
    bypass_actors = concat(
      [for actor_id in toset(local.release_app_ids) : { actor_id = actor_id, actor_type = "Integration", bypass_mode = "pull_request" }],
      [for actor in local.universal_bypass_actors : actor if !contains(toset(local.release_app_ids), coalesce(actor.actor_id, 0))],
    )
  })

  depends_on = [github_organization_custom_properties.gitflow]
}

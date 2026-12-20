# Merge Gate as a required status check on main and develop for each registered repo.
#
# One org ruleset per live gate check-context (see config/merge-gate.yml for
# the context taxonomy and the freeze warning). Targets literal
# refs/heads/main and refs/heads/develop: on trunk repos only main exists; on
# git-flow repos main is the release branch and develop the integration
# branch. develop is included because org-gitflow-develop already requires a
# pull request there (direct pushes and back-merges arrive as PRs), so the
# only thing a required check changes on develop is that a PR can no longer
# merge while its gate is still queued or red.
#
# Required checks do not require branches to be up to date. This ruleset
# applies to every owner with a merge-gate.yml.
removed {
  from = github_organization_ruleset.org_merge_gate_strict

  lifecycle {
    destroy = true
  }
}

resource "github_organization_ruleset" "org_merge_gate" {
  for_each = local.merge_gate_contexts

  name        = "org-merge-gate-${each.key}"
  target      = "branch"
  enforcement = var.org_merge_gate_enforcement

  lifecycle {
    # Private repos reach the gate only through the private overrides; without them a plan would drop those repos.
    precondition {
      condition     = !local.merge_gate_requires_private_repos || length(local.private_merge_gate_entries) > 0
      error_message = "This org's merge gates require private repo overrides, and none were supplied."
    }
    precondition {
      condition     = each.value.integration_ids_valid
      error_message = "All entries for a merge gate context key must agree on a positive integer integration_id."
    }
  }

  conditions {
    ref_name {
      include = ["refs/heads/main", "refs/heads/develop"]
      exclude = []
    }
    repository_name {
      include = each.value.repos
      exclude = []
    }
  }

  rules {
    required_status_checks {
      strict_required_status_checks_policy = false
      do_not_enforce_on_create             = true

      required_check {
        context        = each.value.context
        integration_id = each.value.integration_id
      }
    }
  }

  # Configured Apps, plus the universal actors (org admins included), may merge
  # a pull request past the check.
  dynamic "bypass_actors" {
    for_each = toset(local.rulesets_defaults.merge_gate.bypass_app_ids)
    content {
      actor_id    = bypass_actors.value
      actor_type  = "Integration"
      bypass_mode = "pull_request"
    }
  }
  dynamic "bypass_actors" {
    for_each = [
      for actor in local.universal_bypass_actors : actor
      if !contains(local.rulesets_defaults.merge_gate.bypass_app_ids, coalesce(actor.actor_id, 0))
    ]
    content {
      actor_id    = bypass_actors.value.actor_id
      actor_type  = bypass_actors.value.actor_type
      bypass_mode = bypass_actors.value.bypass_mode
    }
  }
}

# Only the release App and organization admins create, move or delete major tags.
resource "github_organization_ruleset" "org_major_tags" {
  name        = "org-major-tags"
  target      = "tag"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["refs/tags/v[0-9]", "refs/tags/v[0-9][0-9]"]
      exclude = []
    }
    repository_name {
      include = ["~ALL"]
      exclude = []
    }
  }

  rules {
    creation = true
    update   = true
    deletion = true
  }

  bypass_actors {
    actor_id    = local.rulesets_defaults.organization_admin_actor_id
    actor_type  = "OrganizationAdmin"
    bypass_mode = "always"
  }
  dynamic "bypass_actors" {
    for_each = toset(local.release_app_ids)
    content {
      actor_id    = bypass_actors.value
      actor_type  = "Integration"
      bypass_mode = "always"
    }
  }
}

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
# strict policy is off here. The sibling ruleset org_merge_gate_strict
# (merge-gate-strict.tf) enforces it on the same refs, repos and contexts,
# with the automation apps in its bypass list exempt. This ruleset applies to
# every owner with a merge-gate.yml; the strict one only where
# dryvist_org_extras is on.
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
        context = each.value.context
        # 15368 = the GitHub Actions app. Pinning the integration means no
        # other app can satisfy the context by posting a check with the same
        # name.
        integration_id = 15368
      }
    }
  }

  # Org admins and configured Apps may merge a pull request past the check.
  bypass_actors {
    actor_type  = "OrganizationAdmin"
    bypass_mode = "pull_request"
  }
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
      if !contains(local.rulesets_defaults.merge_gate.bypass_app_ids, actor.actor_id)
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

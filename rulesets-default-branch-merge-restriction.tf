# Restrict updates of selected default branches to the listed pull-request bypass actors.
# merge-restriction.yml may set `enforcement` (disabled, evaluate or active); the default is active.
# With `exempt_release_app: true` the release App is never evaluated against this ruleset, so its auto-merge completes.
# Apps in `exempt_app_ids` are exempt in the same way.
resource "github_organization_ruleset" "org_default_branch_merge_restriction" {
  count       = length(local.merge_restriction_config.repos) == 0 ? 0 : 1
  name        = "org-default-branch-merge-restriction"
  target      = "branch"
  enforcement = try(local.merge_restriction_config.enforcement, "active")

  lifecycle {
    precondition {
      condition     = length(local.merge_restriction_config.repos) == 0 || length(var.merge_bypass_app_ids) > 0
      error_message = "merge_bypass_app_ids must list at least one GitHub App ID when merge-restriction.yml lists repositories."
    }
  }

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH", "refs/heads/main", "refs/heads/develop"]
      exclude = []
    }
    repository_name {
      include = local.merge_restriction_config.repos
      exclude = []
    }
  }

  rules {
    update = true
  }

  dynamic "bypass_actors" {
    for_each = setunion(var.merge_bypass_app_ids, local.merge_restriction_exempt_app_ids)
    content {
      actor_id    = bypass_actors.value
      actor_type  = "Integration"
      bypass_mode = contains(local.merge_restriction_exempt_app_ids, bypass_actors.value) ? "exempt" : "pull_request"
    }
  }

  dynamic "bypass_actors" {
    for_each = [
      for actor in local.universal_bypass_actors : actor
      if !contains(var.merge_bypass_app_ids, coalesce(actor.actor_id, 0))
    ]
    content {
      actor_id    = bypass_actors.value.actor_id
      actor_type  = bypass_actors.value.actor_type
      bypass_mode = bypass_actors.value.bypass_mode
    }
  }
}

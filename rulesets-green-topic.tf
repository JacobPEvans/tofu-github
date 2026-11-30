# Org-wide protection for shared topic branches and the green branch.
#
# org-topic-branches covers refs/heads/topic/** on every repository and blocks
# non-fast-forward (force) pushes.
#
# org-green-branch covers refs/heads/green on every repository and blocks
# non-fast-forward (force) pushes and deletion, so green only moves forward.
#
# The universal App bypasses each ruleset through pull requests; direct branch
# writes stay governed by org-branch-write-restriction.
resource "github_organization_ruleset" "org_topic_branches" {
  name        = "org-topic-branches"
  target      = "branch"
  enforcement = local.rulesets_defaults.shared_branches.topic_enforcement

  conditions {
    ref_name {
      include = ["refs/heads/topic/**"]
      exclude = []
    }
    repository_name {
      include = ["~ALL"]
      exclude = []
    }
  }

  rules {
    non_fast_forward = true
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

resource "github_organization_ruleset" "org_green_branch" {
  name        = "org-green-branch"
  target      = "branch"
  enforcement = local.rulesets_defaults.shared_branches.green_enforcement

  conditions {
    ref_name {
      include = ["refs/heads/green"]
      exclude = []
    }
    repository_name {
      include = ["~ALL"]
      exclude = []
    }
  }

  rules {
    non_fast_forward = true
    deletion         = true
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

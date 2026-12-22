# The organization's own copy of each enterprise runner group configured for this workspace.
# A new copy starts at "selected repositories, no public ones"; the enterprise setting does not change it.
import {
  for_each = var.adopt_existing_runner_groups ? local.org_runner_groups : {}
  to       = github_actions_runner_group.private[each.key]
  id       = tostring(each.value.id)
}

resource "github_actions_runner_group" "private" {
  for_each = local.org_runner_groups

  name                       = each.value.name
  visibility                 = "all"
  allows_public_repositories = each.value.name == "runners-public"

  # Public repositories reach these runners only once fork workflows always wait for approval.
  depends_on = [restapi_object.fork_pr_contributor_approval]

  lifecycle {
    precondition {
      condition     = contains(["runners-private", "runners-public"], each.value.name)
      error_message = "This resource may manage only the runners-private and runners-public groups."
    }
  }
}

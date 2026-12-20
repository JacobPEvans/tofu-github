# Adopt the organization-scoped private runner group configured for this workspace.
import {
  for_each = var.adopt_existing_runner_groups ? local.org_runner_groups : {}
  to       = github_actions_runner_group.private[each.key]
  id       = tostring(each.value.id)
}

resource "github_actions_runner_group" "private" {
  for_each = local.org_runner_groups

  name                       = each.value.name
  visibility                 = "all"
  allows_public_repositories = false

  lifecycle {
    precondition {
      condition     = each.value.name == "runners-private"
      error_message = "This resource may manage only the runners-private group."
    }
  }
}

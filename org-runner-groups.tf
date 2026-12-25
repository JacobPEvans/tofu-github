# An entry without an id is looked up by its name; the provider has no data source for runner groups.
data "restapi_object" "runner_group" {
  for_each = { for name, group in local.org_runner_groups : name => group if !can(group.id) }

  path                    = "/orgs/${local.org}/actions/runner-groups"
  query_string            = "per_page=100"
  results_key             = "runner_groups"
  search_key              = "name"
  search_value            = each.key
  results_contains_object = true
}

# The organization's own copy of each enterprise runner group configured for this workspace.
# A new copy starts at "selected repositories, no public ones"; the enterprise setting does not change it.
import {
  for_each = var.adopt_existing_runner_groups ? local.org_runner_groups : {}
  to       = github_actions_runner_group.private[each.key]
  id       = try(tostring(each.value.id), data.restapi_object.runner_group[each.key].id)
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

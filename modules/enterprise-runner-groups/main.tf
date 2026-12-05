# Enterprise runner groups from groups.yml. They are enterprise-level so one self-hosted
# pool serves every organization, and because an organization-level group cannot restrict
# itself to another organization's workflow.
locals {
  runner_groups = yamldecode(file("${path.module}/groups.yml")).runner_groups
}

resource "github_enterprise_actions_runner_group" "this" {
  for_each = { for group in local.runner_groups : group.name => group }

  enterprise_slug            = var.enterprise_slug
  name                       = each.key
  visibility                 = "all"
  allows_public_repositories = each.value.allows_public_repositories
  restricted_to_workflows    = try(each.value.restricted_to_workflows, true)
  selected_workflows         = try(each.value.restricted_to_workflows, true) ? each.value.selected_workflows : []
}

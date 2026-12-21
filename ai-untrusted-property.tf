resource "github_organization_custom_properties" "ai_untrusted_ok" {
  property_name      = "ai-untrusted-ok"
  value_type         = "single_select"
  required           = true
  description        = "Allows lower-trust AI agents to access this repository"
  default_value      = "false"
  allowed_values     = ["true", "false"]
  values_editable_by = "org_actors"
}

# all_public defaults to true and selects every managed repository the live
# org enumeration returns. repos adds named repositories when all_public is
# false; exclude removes names from either selection. Only live data selects:
# a repository must be present in data.github_repository.enumerated (the
# archived:false org search) with LIVE visibility public and LIVE archived
# false. repos.yml is never a fallback for visibility or archived state, so
# archived repositories — absent from that enumeration — and declared
# repositories that do not exist yet are never selected.
locals {
  ai_untrusted_ok_repos = toset([
    for name, live in data.github_repository.enumerated : name
    if(
      try(local.ai_untrusted_config.all_public, true) ||
      contains(try(local.ai_untrusted_config.repos, []), name)
    ) &&
    contains(keys(local.managed_repos), name) &&
    live.visibility == "public" &&
    !live.archived &&
    !contains(try(local.ai_untrusted_config.exclude, []), name)
  ])
}

# Set the property on every unarchived managed repo that already exists: "true"
# on the selected ones, "false" on the rest, so a repo that is excluded or made
# private is reset in place. A repo this apply creates gets its value on the
# next apply. A repo that leaves the set keeps its live value.
resource "github_repository_custom_property" "ai_untrusted_ok" {
  for_each = toset([
    for name, cfg in local.adopted_repos : name if !try(cfg.archived, false)
  ])

  repository     = each.value
  property_name  = github_organization_custom_properties.ai_untrusted_ok.property_name
  property_type  = "single_select"
  property_value = [tostring(contains(local.ai_untrusted_ok_repos, each.value))]

  lifecycle {
    destroy = false
  }
}

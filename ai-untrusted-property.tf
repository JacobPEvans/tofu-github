resource "github_organization_custom_properties" "ai_untrusted_ok" {
  property_name      = "ai-untrusted-ok"
  value_type         = "single_select"
  required           = true
  description        = "Allows lower-trust AI agents to access this repository"
  default_value      = "false"
  allowed_values     = ["true", "false"]
  values_editable_by = "org_actors"
}

# all_public defaults to true and selects every managed public, unarchived repo.
# repos adds named repositories when all_public is false; exclude removes names
# from either selection. Live metadata governs discovered repositories, and
# repos.yml supplies metadata for archived and not-yet-created repositories.
locals {
  ai_untrusted_ok_repos = toset([
    for name, cfg in local.managed_repos : name
    if(
      try(local.ai_untrusted_config.all_public, true) ||
      contains(try(local.ai_untrusted_config.repos, []), name)
    ) &&
    try(data.github_repository.enumerated[name].visibility, cfg.visibility) == "public" &&
    !try(data.github_repository.enumerated[name].archived, try(cfg.archived, false)) &&
    !contains(try(local.ai_untrusted_config.exclude, []), name)
  ])
}

resource "github_repository_custom_property" "ai_untrusted_ok" {
  for_each = toset(local.ai_untrusted_ok_repos)

  repository     = each.value
  property_name  = github_organization_custom_properties.ai_untrusted_ok.property_name
  property_type  = "single_select"
  property_value = ["true"]
}

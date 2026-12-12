# Organization config opts into the reusable collection rules module. The module
# applies one set of org rulesets to a repository-name pattern and derives
# default-branch settings from the same prefix and exclusions.
module "collection_rules" {
  source = "./modules/collection-rules"
  for_each = local.collection_rules_config == null ? {} : {
    (local.org) = local.collection_rules_config
  }

  repository_names       = keys(local.managed_repos)
  github_owner           = local.org
  repository_name_prefix = try(each.value.repository_name_prefix, "ansible-collection-")
  required_check_context = try(each.value.required_check_context, "collection-ci")
  semver_tag_pattern     = try(each.value.semver_tag_pattern, null)
  major_tag_pattern      = try(each.value.major_tag_pattern, null)
  excluded_repos         = try(each.value.excluded_repos, [])
}

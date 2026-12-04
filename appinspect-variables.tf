# Per-repository AppInspect tags to skip, set as the APPINSPECT_EXCLUDED_TAGS repository variable that the
# shared Splunk AppInspect workflow passes to `splunk-appinspect inspect` as --excluded-tags (space-separated).
# The app is still inspected; only checks carrying an excluded tag are skipped. Values come from the
# `appinspect_excluded_tags` key of a private repo override, so no private name is committed.
locals {
  appinspect_excluded_tags = {
    for repo, cfg in local.private_repo_overrides : repo => trimspace(cfg.appinspect_excluded_tags)
    if trimspace(try(cfg.appinspect_excluded_tags, "")) != ""
  }
}

resource "github_actions_variable" "appinspect_excluded_tags" {
  for_each = local.appinspect_excluded_tags

  repository    = each.key
  variable_name = "APPINSPECT_EXCLUDED_TAGS"
  value         = each.value
}

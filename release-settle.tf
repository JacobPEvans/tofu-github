# The release hold.
#
# Every unarchived managed repository gets a "release-settle" deployment
# environment. The shared CI Gate's Release Settle job targets it on
# release-please pull requests only, so a release PR's Merge Gate passes no
# sooner than the wait after its last update; each rebuild starts the wait
# again. The wait holds no runner. Admins keep the default bypass, so "Start
# all waiting jobs" on the PR's CI Gate run releases at once.
#
# The set is every managed repo, not just ci_gate_repos: gate callers whose job
# id is not "gate" still run the shared gate, and a repo whose environment has
# no timer would release without the hold and without a warning. A repo this
# apply creates gets its environment on the next apply.
resource "github_repository_environment" "release_settle" {
  for_each = toset([
    for name, cfg in local.adopted_repos : name if !try(cfg.archived, false)
  ])

  repository        = each.value
  environment       = "release-settle"
  wait_timer        = var.release_settle_wait_minutes
  can_admins_bypass = true

  # A repo that leaves the set keeps its environment.
  lifecycle {
    destroy = false
  }
}

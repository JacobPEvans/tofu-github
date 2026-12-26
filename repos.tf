# Per-repo settings for every unarchived org repo. The repository-settings
# half ported from the retired `.github-tofu` scaffold (its per-repo rulesets
# are dropped — the org rulesets already cover signed commits and
# Conventional Commits on every repo).
#
# Every unarchived org repo is enumerated at plan time and governed by
# module.repo_settings. The selected per-org repos.yml holds per-repo overrides
# only: an entry replaces the enumerated defaults wholesale, and also covers
# cases enumeration cannot (archived repos, repos to be created). The owner is
# supplied by the single provider in providers.tf, never repeated per repo.

locals {
  # Per-repo overrides, keyed by repo name: the committed file plus the
  # private-repo overrides read from OpenBao.
  repos = merge(try(local.repos_config.repos, {}), local.private_repo_overrides)

  # Previous names of renamed repos (`renamed_from` in the selected per-org
  # repos.yml), kept out of the enumeration so the old live name never gets its
  # own instance.
  renamed_from = toset([
    for cfg in values(local.repos) : cfg.renamed_from
    if try(cfg.renamed_from, null) != null
  ])

  # The set this config governs: the live org enumeration with the overrides
  # merged over it. Enumerated repos inherit their live description, topics,
  # homepage and visibility (so nothing is blanked) and derive git-flow from their
  # default branch (so no develop branch is cut on a trunk repo).
  # The org profile repos are always governed, so missing ones are created.
  managed_repos = merge({
    ".github" = {
      visibility  = "public"
      description = "Organization defaults"
      topics      = ["community-health-files", "organization-defaults"]
      gitflow     = false
    }
    ".github-private" = {
      visibility  = "private"
      description = "Members-only org profile and index"
      topics      = []
      gitflow     = false
    }
    }, {
    for name, repo in data.github_repository.enumerated : name => {
      visibility  = repo.visibility
      description = repo.description
      topics      = repo.topics
      gitflow     = repo.default_branch == "develop"
    } if !contains(local.renamed_from, name)
  }, local.repos)

  # Managed repos that already exist on GitHub, and are therefore ADOPTED by
  # the import blocks below rather than created. The complement — a
  # selected per-org repos.yml entry naming a repo that does not exist yet — is
  # simply created, because an import aimed at it would fail the plan with
  # "Cannot import non-existent remote object".
  #
  # Derived from the live org (data.github_repositories.existing), never from
  # a per-repo flag. A flag would encode how a repo came to be, which is true
  # exactly once and then becomes a lie the config keeps telling; this asks
  # GitHub, so the same entry stays correct before creation and forever after.
  # An import block whose resource is already in state is a no-op, so a repo
  # created by one apply is harmlessly re-listed here on the next.
  adopted_repos = {
    for name, cfg in local.managed_repos : name => cfg
    if contains(data.github_repositories.existing.names, name)
  }

  # The live name each existing managed repo is imported by. A renamed repo keeps
  # its previous name until the apply that renames it.
  import_ids = merge(
    { for name in keys(local.adopted_repos) : name => name },
    {
      for name, cfg in local.managed_repos : name => cfg.renamed_from
      if !contains(keys(local.adopted_repos), name) &&
      contains(data.github_repositories.existing.names, try(cfg.renamed_from, ""))
    },
  )
}

# Adds the topics of each repository's group. A public repository names its group in groups.yml, a private one in the
# `group` key of its private override.
module "repo_groups" {
  source = "./modules/repo-groups"
  repositories = {
    for name, repo in local.managed_repos : name => {
      topics = repo.topics
      group  = try(local.repo_groups[name], repo.group, null)
      # An organization with a groups.yml names a group for every public repository.
      needed = (
        local.repo_groups_config != null && repo.visibility == "public" && !try(repo.archived, false) &&
        !contains(var.unmanaged_repositories, name)
      )
    }
  }
}

module "repo_settings" {
  source   = "./modules/repo-settings"
  for_each = local.managed_repos

  name        = each.key
  description = each.value.description
  topics      = module.repo_groups.topics[each.key]
  # A repos.yml entry may set homepage_url; otherwise the live value is kept, so enrolment never blanks it.
  homepage_url    = try(each.value.homepage_url, data.github_repository.enumerated[each.key].homepage_url, null)
  visibility      = each.value.visibility
  live_visibility = try(data.github_repository.enumerated[each.key].visibility, null)
  # Optional — most repos.yml entries omit this, which yamldecode simply drops
  # from the map, so try() falls back to the module default (`false`).
  archived = try(each.value.archived, false)
  # Optional, like archived.
  allow_update_branch = try(each.value.allow_update_branch, false)
  # Org-wide, from the top-level `allow_rebase_merge` key of the org's repos.yml; off when absent.
  allow_rebase_merge = try(local.repos_config.allow_rebase_merge, false)
  # Optional — absent fork_of passes null so existing repos retain today's
  # github_repository arguments.
  fork_of = try(each.value.fork_of, null)
  # Optional, like fork_of.
  actions_access_level = try(each.value.actions_access_level, null)
  # Optional — absent auto_init uses the module default (`true`).
  auto_init = try(each.value.auto_init, true)
  # Optional — absent is_template uses the module default (`false`).
  is_template = try(each.value.is_template, false)
  # Optional — absent template leaves the creation source unset.
  template = try(each.value.template, null)
  # Optional — absent pages_build_type leaves GitHub Pages unmanaged.
  pages_build_type = try(each.value.pages_build_type, null)
}

moved {
  from = module.repo_settings["docs-previous"]
  to   = module.repo_settings["docs-private"]
}

# Import-on-first-apply: adopt every existing managed repo (and its two
# Dependabot sub-resources) into Terraform state so the first apply RECONCILES the
# existing repos' settings instead of trying to create them — which
# prevent_destroy would block and a name collision would fail anyway. Mirrors
# what `.github-tofu/scripts/import.sh` imported, but as native Terraform 1.5+
# import blocks rather than a shell script. The import id for a
# github_repository is the bare repo name (owner comes from the provider); for
# the Dependabot sub-resources it is likewise the repo name.
#
# These blocks are idempotent: an import whose target is already in state is a
# no-op, so they stay and adopt each repo the org gains between applies.
import {
  for_each = var.codeql_import_enabled ? local.import_ids : {}
  to       = module.repo_settings[each.key].github_repository.this
  id       = each.value
}

# The two Dependabot sub-resources are count-gated to 0 on archived repos (they
# can't be managed there), so their import targets are the [0] instance and the
# archived repos are filtered out — importing to a count=0 instance would be an
# invalid target. A repo this apply renames gets them created instead: both are
# upserts, and the provider replaces them when the repo name changes.
import {
  for_each = { for name, cfg in local.adopted_repos : name => cfg if var.codeql_import_enabled && !try(cfg.archived, false) }
  to       = module.repo_settings[each.key].github_repository_vulnerability_alerts.this[0]
  id       = each.key
}

import {
  for_each = { for name, cfg in local.adopted_repos : name => cfg if var.codeql_import_enabled && !try(cfg.archived, false) }
  to       = module.repo_settings[each.key].github_repository_dependabot_security_updates.this[0]
  id       = each.key
}

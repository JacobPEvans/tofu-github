# Git-flow pilot wiring.
#
# A repo is git-flow when its selected per-org repos.yml entry sets
# `gitflow: true`, or when its live default branch is develop. An owner-level
# trunk-based setting overrides both signals. Collection rules override the
# legacy flag for branch policy and default-branch selection.
locals {
  # Collection rules take precedence over legacy per-repo gitflow flags.
  configured_gitflow_repos = [
    for name, cfg in local.managed_repos : name
    if try(cfg.gitflow, false) && !contains(local.collection_rule_repos, name)
  ]
  # A trunk-based owner clears the gitflow policy signal, but the branch
  # resource keeps its pre-migration key set so managed develop refs are not
  # removed from state when the owner changes its default-branch policy.
  gitflow_repos = local.trunk_based_config.enabled ? [] : local.configured_gitflow_repos
  collection_existing_develop_repos = toset([
    for name, branches in data.github_repository_branches.collection_rules : name
    if contains(branches.branches[*].name, "develop")
  ])
  gitflow_branch_repos  = toset(concat(local.configured_gitflow_repos, tolist(local.collection_existing_develop_repos)))
  gitflow_default_repos = toset(concat(local.gitflow_repos, tolist(local.collection_rule_repos)))
  trunk_based_default_repos = setsubtract(toset(concat(
    [
      for name, repo in data.github_repository.enumerated : name
      if repo.default_branch != "main"
    ],
    [
      for name in local.configured_gitflow_repos : name
      if contains(keys(data.github_repository.enumerated), name)
    ],
    [
      for name in local.collection_rule_repos : name
      if !try(local.managed_repos[name].archived, false)
    ],
  )), try(local.trunk_based_config.develop_default_repos, []))
  main_from_renovate_repos = [
    for name, cfg in local.managed_repos : name
    if try(cfg.main_from_renovate_preset, false) && try(cfg.visibility, "") == "public"
  ]
}

# Define the custom property at the org level to tag git-flow enabled repositories
resource "github_organization_custom_properties" "gitflow" {
  property_name = "gitflow"
  value_type    = "true_false"
}

# Set the custom property on every unarchived managed repo: "true" on git-flow
# repos, "false" on the rest. Setting "false" explicitly clears a value left
# over from repo creation, which would otherwise keep a trunk repo under the
# property-targeted git-flow rulesets. Archived repos are read-only and skipped.
# Only repos that already exist get a value; a repo this apply creates gets its
# value on the next apply. A repo that leaves the set keeps its live value.
resource "github_repository_custom_property" "gitflow" {
  for_each = toset([
    for name, cfg in local.adopted_repos : name if !try(cfg.archived, false)
  ])

  repository     = each.value
  property_name  = github_organization_custom_properties.gitflow.property_name
  property_type  = "true_false"
  property_value = [tostring(contains(local.gitflow_repos, each.value))]

  lifecycle {
    destroy = false
  }
}

moved {
  from = github_repository_custom_property.gitflow["docs-previous"]
  to   = github_repository_custom_property.gitflow["docs-private"]
}

# develop branch, cut from main for each git-flow repo. github_branch only
# CREATES the branch — it does not reconcile later divergence — so once develop
# exists and moves ahead of main through normal git-flow work, Terraform leaves
# its ref alone. source_branch = main requires main to already exist (it does on
# every pilot repo). A repo that leaves the configuration keeps its branches:
# destroy = false only drops them from state.
resource "github_branch" "develop" {
  for_each = local.gitflow_branch_repos

  repository    = each.value
  branch        = "develop"
  source_branch = "main"

  lifecycle {
    destroy = false
  }
}

# Existing collection develop branches remain untouched. They are adopted only
# when they exist already, so the collection branch-creation ruleset cannot be
# bypassed by Terraform creating a missing develop ref.
import {
  for_each = local.collection_existing_develop_repos
  to       = github_branch.develop[each.key]
  id       = "${each.key}:develop"
}

# Adopt a develop branch that already exists.
#
# github_branch only CREATES, and a create against an existing ref 422s, so a
# git-flow repo whose live default branch is already develop is imported
# instead. Derived from the live org, never a per-repo block: an import whose
# target is already in state is a no-op, so the set can stay as wide as this.
#
# The sibling github_repository_custom_property.gitflow needs NO import: its
# create calls the GitHub CreateOrUpdateCustomProperties endpoint, so it adopts
# an already-set property value instead of failing.
import {
  for_each = toset([
    for name in local.gitflow_repos : name
    if try(data.github_repository.enumerated[name].default_branch, "") == "develop"
  ])
  to = github_branch.develop[each.key]
  id = "${each.key}:develop"
}

# Keep the resource address while selecting each repository's required default:
# develop for git-flow, main for collection and trunk-based repositories.
resource "github_branch_default" "develop" {
  for_each = local.trunk_based_config.enabled ? local.trunk_based_default_repos : local.gitflow_default_repos

  repository = each.value
  branch = local.trunk_based_config.enabled ? "main" : (
    contains(local.collection_rule_repos, each.key) ? "main" : github_branch.develop[each.key].branch
  )

  lifecycle {
    destroy = false
  }
}

# Adopt a default branch that is already develop, from the same live-org set
# as the branch import above. An import whose target is already in state is a
# no-op.
import {
  for_each = toset([
    for name in local.gitflow_repos : name
    if try(data.github_repository.enumerated[name].default_branch, "") == "develop"
  ])
  to = github_branch_default.develop[each.key]
  id = each.key
}

# Preserve the default-branch resource address while moving collection repos
# from the old develop default to main.
import {
  for_each = local.trunk_based_config.enabled ? toset([]) : toset([
    for name in local.collection_rule_repos : name
    if try(data.github_repository.enumerated[name].default_branch, "") == "develop"
  ])
  to = github_branch_default.develop[each.key]
  id = each.key
}

# Repositories selected in repos.yml get main from the existing Renovate branch.
# github_branch only creates a ref; after creation, later commits on main are left alone.
resource "github_branch" "main_from_renovate_preset" {
  for_each = toset(local.main_from_renovate_repos)

  repository    = each.value
  branch        = "main"
  source_branch = "chore/renovate-inherit-preset"

  lifecycle {
    destroy = false
  }
}

# Make the seeded main branch the default after it has been created.
resource "github_branch_default" "main_from_renovate_preset" {
  for_each = toset(local.main_from_renovate_repos)

  repository = each.value
  branch     = github_branch.main_from_renovate_preset[each.key].branch

  lifecycle {
    destroy = false
  }
}

# Git-flow pilot wiring.
#
# A repo is git-flow when its live default branch is develop, or when its
# selected per-org repos.yml entry sets `gitflow: true` (which wins wholesale;
# see repos.tf). Collection rules override that legacy flag for branch policy
# and default-branch selection, while already-existing develop refs remain
# managed without creating new ones.
locals {
  # Collection rules take precedence over legacy per-repo gitflow flags. Keep
  # already-existing develop refs managed below, but do not create new ones or
  # make them the default branch.
  gitflow_repos = [
    for name, cfg in local.managed_repos : name
    if try(cfg.gitflow, false) && !contains(local.collection_rule_repos, name)
  ]
  collection_existing_develop_repos = toset([
    for name, branches in data.github_repository_branches.collection_rules : name
    if contains(branches.branches[*].name, "develop")
  ])
  gitflow_branch_repos  = toset(concat(local.gitflow_repos, tolist(local.collection_existing_develop_repos)))
  gitflow_default_repos = toset(concat(local.gitflow_repos, tolist(local.collection_rule_repos)))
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
# value on the next apply. prevent_destroy makes a search miss fail the plan.
resource "github_repository_custom_property" "gitflow" {
  for_each = toset([
    for name, cfg in local.adopted_repos : name if !try(cfg.archived, false)
  ])

  repository     = each.value
  property_name  = github_organization_custom_properties.gitflow.property_name
  property_type  = "true_false"
  property_value = [tostring(contains(local.gitflow_repos, each.value))]

  lifecycle {
    prevent_destroy = true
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
# every pilot repo).
resource "github_branch" "develop" {
  for_each = local.gitflow_branch_repos

  repository    = each.value
  branch        = "develop"
  source_branch = "main"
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

# Make develop the default branch on git-flow repos: new clones and new PRs
# target the integration branch, while main is reserved for releases. The
# reference to github_branch.develop makes this depend on the branch existing
# first. Switching the default is what makes the org ~DEFAULT_BRANCH rulesets
# follow develop — which is exactly why rulesets.tf excludes git-flow repos from
# the standard default-branch rulesets and binds develop-specific rules by
# literal ref instead.
resource "github_branch_default" "develop" {
  for_each = local.gitflow_default_repos

  repository = each.value
  branch     = contains(local.collection_rule_repos, each.key) ? "main" : github_branch.develop[each.key].branch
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
  for_each = toset([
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
}

# Make the seeded main branch the default after it has been created.
resource "github_branch_default" "main_from_renovate_preset" {
  for_each = toset(local.main_from_renovate_repos)

  repository = each.value
  branch     = github_branch.main_from_renovate_preset[each.key].branch
}

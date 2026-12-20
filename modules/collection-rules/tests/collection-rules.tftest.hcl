mock_provider "github" {}
mock_provider "restapi" {}

run "collection_prefix_and_default_rules" {
  command = plan

  variables {
    github_owner     = "example-org"
    repository_names = ["ansible-collection-x", "ansible-other"]
  }

  assert {
    condition     = tolist(output.target_repositories) == tolist(["ansible-collection-x"])
    error_message = "Only repositories with the collection prefix should be selected."
  }

  assert {
    condition = (
      tolist(github_organization_ruleset.branch_creation.conditions[0].repository_name[0].include) == tolist(["ansible-collection-*"]) &&
      tolist(github_organization_ruleset.main.conditions[0].repository_name[0].include) == tolist(["ansible-collection-*"]) &&
      tolist(github_organization_ruleset.tags.conditions[0].repository_name[0].include) == tolist(["ansible-collection-*"])
    )
    error_message = "All collection rulesets should target the collection-name pattern."
  }

  assert {
    condition = (
      github_organization_ruleset.branch_creation.rules[0].creation &&
      tolist(github_organization_ruleset.branch_creation.conditions[0].ref_name[0].include) == tolist([
        "refs/heads/develop",
        "refs/heads/release/*",
        "refs/heads/hotfix/*",
      ]) &&
      length(github_organization_ruleset.branch_creation.bypass_actors) == 0
    )
    error_message = "Only develop, release/* and hotfix/* creation should be restricted, with no bypass."
  }

  assert {
    condition = (
      github_organization_ruleset.main.rules[0].required_linear_history &&
      github_organization_ruleset.main.rules[0].required_signatures &&
      github_organization_ruleset.main.rules[0].deletion &&
      github_organization_ruleset.main.rules[0].non_fast_forward &&
      !github_organization_ruleset.main.rules[0].required_status_checks[0].strict_required_status_checks_policy &&
      length(github_organization_ruleset.main.rules[0].required_status_checks[0].required_check) == 1 &&
      one(github_organization_ruleset.main.rules[0].required_status_checks[0].required_check).context == "collection-ci" &&
      length(github_organization_ruleset.main.bypass_actors) == 0
    )
    error_message = "Main must require signed linear commits and collection-ci without requiring an up-to-date branch, block deletion/force-push, and have no bypass."
  }

  assert {
    condition = (
      output.main_pull_request.name == "collection-main-pull-request" &&
      output.main_pull_request.target == "branch" &&
      tolist(output.main_pull_request.conditions.ref_name.include) == tolist(["refs/heads/main"]) &&
      tolist(output.main_pull_request.conditions.repository_name.include) == tolist(["ansible-collection-*"]) &&
      output.main_pull_request.rules[0].type == "pull_request" &&
      tolist(output.main_pull_request.rules[0].parameters.allowed_merge_methods) == tolist(["squash"]) &&
      output.main_pull_request.rules[0].parameters.required_approving_review_count == 0 &&
      length(output.main_pull_request.bypass_actors) == 0
    )
    error_message = "Main must require pull requests and allow squash only with no bypass."
  }

  assert {
    condition = (
      github_organization_ruleset.tags.rules[0].tag_name_pattern[0].operator == "regex" &&
      !github_organization_ruleset.tags.rules[0].tag_name_pattern[0].negate &&
      strcontains(github_organization_ruleset.tags.rules[0].tag_name_pattern[0].pattern, var.semver_tag_pattern) &&
      strcontains(github_organization_ruleset.tags.rules[0].tag_name_pattern[0].pattern, var.major_tag_pattern)
    )
    error_message = "The tag rule must allow the two configured version patterns."
  }
}

run "excluded_repository_is_removed" {
  command = plan

  variables {
    github_owner     = "example-org"
    repository_names = ["ansible-collection-x", "ansible-collection-not-ready"]
    excluded_repos   = ["ansible-collection-not-ready"]
  }

  assert {
    condition     = tolist(output.target_repositories) == tolist(["ansible-collection-x"])
    error_message = "excluded_repos must remove the repository from collection default-branch targeting."
  }

  assert {
    condition = (
      contains(github_organization_ruleset.main.conditions[0].repository_name[0].exclude, "ansible-collection-not-ready") &&
      contains(github_organization_ruleset.branch_creation.conditions[0].repository_name[0].exclude, "ansible-collection-not-ready") &&
      contains(github_organization_ruleset.tags.conditions[0].repository_name[0].exclude, "ansible-collection-not-ready") &&
      contains(output.main_pull_request.conditions.repository_name.exclude, "ansible-collection-not-ready")
    )
    error_message = "excluded_repos must be excluded by every collection ruleset."
  }
}

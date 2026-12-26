mock_provider "github" {
  mock_resource "github_actions_runner_group" {
    defaults = {
      id = "5"
    }
  }

  mock_resource "github_repository" {
    defaults = {
      repo_id = 1
    }
  }

  mock_data "github_repository" {
    defaults = {
      default_branch = "main"
      full_name      = "JacobPEvans/.github"
      repo_id        = 1
      topics         = []
      visibility     = "public"
      archived       = false
    }
  }

  mock_data "github_repositories" {
    defaults = {
      names = ["ansible-media"]
    }
  }

  mock_data "github_actions_organization_variables" {
    defaults = {
      variables = []
    }
  }

  mock_data "github_repository_file" {
    defaults = {
      content = "[]"
    }
  }

  mock_data "github_repository_branches" {
    defaults = {
      branches = [{ name = "main", protected = false }]
    }
  }

  mock_data "github_branch" {
    defaults = {
      sha = "test-commit"
    }
  }

  mock_data "github_tree" {
    defaults = {
      entries = []
    }
  }

  mock_data "github_app" {
    defaults = {
      id = "1"
    }
  }
}

mock_provider "vault" {
  mock_data "vault_kv_secret_v2" {
    defaults = {
      data_json = <<-JSON
        {
          "private_repo_overrides": {
            "example-a": {
              "description": "",
              "topics": [],
              "visibility": "private",
              "main_from_renovate_preset": true,
              "appinspect_excluded_tags": " cloud ",
              "merge_gate": { "gate": { "context": "gate / Merge Gate" } }
            },
            "example-b": {
              "description": "",
              "topics": [],
              "visibility": "private",
              "main_from_renovate_preset": true,
              "merge_gate": { "gate": { "context": "gate / Merge Gate" } }
            }
          }
        }
        JSON
    }
  }
}

mock_provider "restapi" {}

mock_provider "restapi" {
  alias = "no_body"
}

# Owners with a merge-restriction.yml need a merge bypass app; runs that test other values set their own.
variables {
  merge_bypass_app_ids         = [2]
  adopt_existing_runner_groups = false
}

run "empty_non_dryvist_config_plans_from_live_repo_data" {
  command = plan

  variables {
    github_owner              = "JacobPEvans"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = [".github-private", ".agents"]
    }
  }

  override_resource {
    target = github_organization_custom_properties.family
    values = {
      default_value = null
    }
  }

  assert {
    condition = (
      module.repo_settings["repo-graph"].pages_build_type == "workflow" &&
      alltrue([for name, repo in module.repo_settings : repo.pages_build_type == null if name != "repo-graph"])
    )
    error_message = "Only a repo that sets pages_build_type may have its GitHub Pages managed."
  }

  assert {
    condition     = local.org == "JacobPEvans"
    error_message = "The selected org must come from the workspace owner."
  }

  assert {
    condition = (
      strcontains(file("${path.module}/merge-gate.tf"), "from = github_organization_ruleset.org_merge_gate_strict") &&
      alltrue([
        for tf_file in fileset(path.module, "*.tf") :
        length(regexall("resource\\s+\"github_organization_ruleset\"\\s+\"org_merge_gate_strict\"", file("${path.module}/${tf_file}"))) == 0
      ])
    )
    error_message = "The retired strict merge-gate ruleset must stay in the removed block and out of the planned resources."
  }

  assert {
    condition = alltrue([
      for tf_file in fileset(path.module, "*.tf") :
      length(regexall("variable\\s+\"merge_gate_strict_enforcement\"", file("${path.module}/${tf_file}"))) == 0
    ])
    error_message = "The obsolete merge_gate_strict_enforcement variable must not be declared."
  }

  assert {
    condition     = length(github_organization_ruleset.merge_hold) == 0
    error_message = "An owner without merge-hold.yml must not get the merge-hold ruleset."
  }

  assert {
    condition = (
      length(github_organization_ruleset.disclosure_gate) == 0 &&
      length(github_organization_ruleset.main_source_gate) == 0 &&
      length(github_organization_ruleset.openhands_review) == 1
    )
    error_message = "JacobPEvans opts into only the OpenHands review in required-workflows.yml, so it gets that gate and no other."
  }

  assert {
    condition = (
      length(github_actions_variable.pr_reconcile_owners) == 1 &&
      github_actions_variable.pr_reconcile_owners[0].repository == ".github-ai" &&
      github_actions_variable.pr_reconcile_owners[0].variable_name == "PR_RECONCILE_OWNERS" &&
      github_actions_variable.pr_reconcile_owners[0].value == "JacobPEvans,dryvist,JacobPEvans-ai,jpe-nix,jpe-private,jpe-ansible,jpe-splunk,jpe-openbao-plugin-secrets"
    )
    error_message = "The PR Reconcile owners variable must come from the owner's pr-reconcile.yml."
  }

  assert {
    condition = (
      local.pr_reconcile_config.sweep_repository == ".github-ai" &&
      length(github_actions_variable.pr_reconcile_owners) == 1 &&
      github_actions_variable.pr_reconcile_owners[0].repository == local.pr_reconcile_config.sweep_repository
    )
    error_message = "The PR Reconcile owners variable must target the owner's sweep repository."
  }

  assert {
    condition = (
      tolist(github_organization_ruleset.required_signatures.conditions[0].ref_name[0].include) == tolist(["~ALL"]) &&
      tolist(github_organization_ruleset.required_signatures.conditions[0].ref_name[0].exclude) == tolist(["~DEFAULT_BRANCH", "refs/heads/main", "refs/heads/develop"]) &&
      alltrue([
        for id in local.required_signatures_bypass_app_ids : length([
          for actor in github_organization_ruleset.required_signatures.bypass_actors : actor
          if actor.actor_id == id && actor.actor_type == "Integration" && actor.bypass_mode == "always"
        ]) == 1
      ]) &&
      length([
        for actor in github_organization_ruleset.required_signatures.bypass_actors : actor
        if contains(local.required_signatures_bypass_app_ids, actor.actor_type == "Integration" ? actor.actor_id : 0)
      ]) == length(local.required_signatures_bypass_app_ids)
    )
    error_message = "The PR fixer App must keep exactly one always-mode Integration bypass on the non-protected-branch signature ruleset, which excludes default, main and develop refs."
  }

  assert {
    condition = (
      github_organization_ruleset.required_signatures_protected_branches.enforcement == "active" &&
      tolist(github_organization_ruleset.required_signatures_protected_branches.conditions[0].ref_name[0].include) == tolist(["~DEFAULT_BRANCH", "refs/heads/main", "refs/heads/develop"]) &&
      github_organization_ruleset.required_signatures_protected_branches.rules[0].required_signatures &&
      toset([
        for actor in github_organization_ruleset.required_signatures_protected_branches.bypass_actors : "${actor.actor_type == "Integration" ? actor.actor_id : 0}:${actor.actor_type}:${actor.bypass_mode}"
        ]) == toset([
        for actor in local.protected_signature_bypass_actors : "${actor.actor_type == "Integration" ? actor.actor_id : 0}:${actor.actor_type}:${actor.bypass_mode}"
      ]) &&
      toset([
        for actor in github_organization_ruleset.org_gitflow_base.bypass_actors : "${actor.actor_type == "Integration" ? actor.actor_id : 0}:${actor.actor_type}:${actor.bypass_mode}"
        ]) == toset([
        for actor in local.protected_signature_bypass_actors : "${actor.actor_type == "Integration" ? actor.actor_id : 0}:${actor.actor_type}:${actor.bypass_mode}"
      ]) &&
      toset([
        for actor in jsondecode(restapi_object.org_branch_protection.data).bypass_actors : "${actor.actor_type == "Integration" ? actor.actor_id : 0}:${actor.actor_type}:${actor.bypass_mode}"
        ]) == toset([
        for actor in local.protected_signature_bypass_actors : "${actor.actor_type == "Integration" ? actor.actor_id : 0}:${actor.actor_type}:${actor.bypass_mode}"
      ]) &&
      length([
        for actor in github_organization_ruleset.required_signatures_protected_branches.bypass_actors : actor
        if contains(local.required_signatures_bypass_app_ids, actor.actor_type == "Integration" ? actor.actor_id : 0)
      ]) == 0 &&
      length([
        for actor in github_organization_ruleset.org_gitflow_base.bypass_actors : actor
        if contains(local.required_signatures_bypass_app_ids, actor.actor_type == "Integration" ? actor.actor_id : 0)
      ]) == 0 &&
      length([
        for actor in jsondecode(restapi_object.org_branch_protection.data).bypass_actors : actor
        if contains(local.required_signatures_bypass_app_ids, actor.actor_type == "Integration" ? actor.actor_id : 0)
      ]) == 0
    )
    error_message = "Protected default, main and develop branches must require signatures with only the filtered universal bypass actors, excluding the PR fixer App."
  }

  assert {
    condition = (
      length(github_actions_variable.pr_reconcile_ci_fix_workflow) == 1 &&
      github_actions_variable.pr_reconcile_ci_fix_workflow[0].repository == local.pr_reconcile_config.sweep_repository &&
      github_actions_variable.pr_reconcile_ci_fix_workflow[0].variable_name == "PR_RECONCILE_CI_FIX_WORKFLOW" &&
      github_actions_variable.pr_reconcile_ci_fix_workflow[0].value == local.pr_reconcile_config.ci_fix_workflow &&
      can(regex("\\.ya?ml$", github_actions_variable.pr_reconcile_ci_fix_workflow[0].value))
    )
    error_message = "The CI fix workflow variable must come from the owner's pr-reconcile.yml."
  }

  assert {
    condition = (
      github_actions_variable.ci_fix["tofu-github/CI_FIX_CI_STRUCTURE"].repository == "tofu-github" &&
      github_actions_variable.ci_fix["tofu-github/CI_FIX_CI_STRUCTURE"].value == local.ci_fix_config.repositories["tofu-github"].ci_structure &&
      contains(keys(github_actions_variable.ci_fix), "tofu-github/CI_FIX_REPO_CONTEXT") &&
      !contains(keys(github_actions_variable.ci_fix), "tofu-github/CI_FIX_EXTRA_TOOLS")
    )
    error_message = "CI fix variables must come from the owner's ci-fix.yml, one per non-empty key."
  }

  assert {
    condition = (
      length(github_actions_variable.pr_reconcile_merge) == 1 &&
      github_actions_variable.pr_reconcile_merge[0].repository == local.pr_reconcile_config.sweep_repository &&
      github_actions_variable.pr_reconcile_merge[0].variable_name == "PR_RECONCILE_MERGE" &&
      github_actions_variable.pr_reconcile_merge[0].value == "true"
    )
    error_message = "The sweep merge variable must come from the owner's pr-reconcile.yml."
  }

  assert {
    condition = (
      keys(local.repos) == keys(local.repos_config.repos) &&
      length(local.ruleset_imports) == 0
    )
    error_message = "Repo data must come only from the selected owner's repos.yml, and org-specific imports must be skipped."
  }

  assert {
    condition     = local.private_repo_overrides == {}
    error_message = "An org without private merge-gate config must not read private repo overrides."
  }

  assert {
    condition     = length(local.iac_drift.repos) == 0 && length(local.docs_publisher) == 0
    error_message = "Absent optional org files must disable their opt-in policies."
  }

  assert {
    condition     = github_organization_ruleset.org_major_tags.target == "tag"
    error_message = "Every organization gets the major tag ruleset."
  }

  assert {
    condition = (
      contains(keys(local.merge_gate_contexts), "gate") &&
      keys(github_organization_ruleset.org_merge_gate) == keys(local.merge_gate_contexts) &&
      jsonencode({ for key, gate in local.merge_gate_contexts : key => { context = gate.context, repos = sort(gate.repos) } }) ==
      jsonencode({ for key, gate in yamldecode(file("${path.module}/config/orgs/JacobPEvans/merge-gate.yml")).merge_gate.contexts : key => { context = gate.context, repos = sort(gate.repos) } }) &&
      alltrue([
        for ruleset in values(github_organization_ruleset.org_merge_gate) :
        one(ruleset.rules[0].required_status_checks[0].required_check).integration_id == 15368
      ])
    )
    error_message = "JacobPEvans must require exactly the contexts and repositories of its merge-gate.yml."
  }

  assert {
    condition = (
      alltrue([
        for name in setunion(
          toset([".github", ".github-private"]),
          toset(keys(data.github_repository.enumerated)),
          toset(keys(local.repos_config.repos)),
        ) : contains(keys(local.managed_repos), name)
      ]) &&
      local.managed_repos[".github"].visibility == "public" &&
      local.managed_repos[".github-private"].visibility == "private" &&
      local.managed_repos[".github-private"].description == "Members-only org profile and index" &&
      !try(local.managed_repos[".github-private"].archived, false) &&
      local.managed_repos[".agents"].visibility == "public" &&
      local.managed_repos[".agents"].description == local.repos_config.repos[".agents"].description &&
      !try(local.managed_repos[".agents"].archived, false) &&
      local.managed_repos["ansible-media"].visibility == "public"
    )
    error_message = "Both org profile repos must always be managed alongside repos enumerated from GitHub."
  }

  assert {
    condition     = toset(keys(module.repo_settings)) == toset(keys(local.managed_repos))
    error_message = "Every managed repository must receive the shared repository settings module."
  }

  assert {
    condition = (
      github_organization_custom_properties.family.required == false &&
      github_organization_custom_properties.family.default_value == null &&
      toset(github_organization_custom_properties.family.allowed_values) == toset(local.family_values) &&
      toset(keys(github_repository_custom_property.family)) == toset(keys(local.family_repo_values)) &&
      alltrue([
        for name, family in local.family_repo_values :
        github_repository_custom_property.family[name].property_value == toset([family])
      ]) &&
      github_repository_custom_property.gitflow[".github-private"].property_value == toset(["false"]) &&
      github_repository_custom_property.gitflow[".agents"].property_value == toset(["false"]) &&
      github_repository_custom_property.ci_gate[".github-private"].property_value == toset(["false"])
    )
    error_message = "Family remains optional, and configured repository families match the selected owner config."
  }

  assert {
    condition     = tolist(local.gitflow_defaults.main_allowed_merge_methods) == tolist(["merge"]) && tolist(local.gitflow_defaults.develop_allowed_merge_methods) == tolist(["squash"])
    error_message = "Git-flow main must remain merge-only and develop must remain squash-only."
  }

  assert {
    condition     = local.actions_defaults.enabled_repositories == "all" && local.actions_defaults.allowed_actions == "all" && !local.actions_defaults.sha_pinning_required && local.actions_defaults.default_workflow_permissions == "read" && !local.actions_defaults.can_approve_pull_request_reviews
    error_message = "Shared Actions defaults must allow all actions, require no pinning, and use read-only workflow tokens without approval rights."
  }

  assert {
    condition = alltrue([
      for ruleset in concat([
        jsondecode(restapi_object.org_branch_protection.data),
        jsondecode(restapi_object.org_review_gate.data),
        jsondecode(restapi_object.org_gitflow_main.data),
        jsondecode(restapi_object.org_gitflow_develop.data),
        jsondecode(restapi_object.org_automerge_manual.data),
        jsondecode(restapi_object.org_upstream_fork_protection[0].data),
      ], [for docs in restapi_object.docs_publisher : jsondecode(docs.data)]) : length([for rule in ruleset.rules : rule if rule.type == "pull_request"]) == 1 &&
      alltrue([
        for rule in ruleset.rules : rule.type != "pull_request" || try(rule.parameters.require_extra_approval_for_unattributed_changes, null) == false
      ])
    ])
    error_message = "Every REST-managed ruleset must set the extra approval parameter to false on its pull_request rule."
  }
}

run "main_from_renovate_preset_is_configured_as_default" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = []
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  assert {
    condition = (
      contains(local.main_from_renovate_repos, "ansible-media") &&
      !contains(local.gitflow_repos, "ansible-media") &&
      !contains(local.main_from_renovate_repos, "example-a")
    )
    error_message = "The selected repo must be bootstrapped as trunk-based from its Renovate branch."
  }

  assert {
    condition = (
      github_branch.main_from_renovate_preset["ansible-media"].branch == "main" &&
      github_branch.main_from_renovate_preset["ansible-media"].source_branch == "chore/renovate-inherit-preset"
    )
    error_message = "The selected repo's main branch must be created from the Renovate branch."
  }

  assert {
    condition = (
      github_branch_default.main_from_renovate_preset["ansible-media"].repository == "ansible-media" &&
      github_branch_default.main_from_renovate_preset["ansible-media"].branch == "main"
    )
    error_message = "The created main branch must become the selected repo's default branch."
  }
}

run "required_workflow_gates_follow_the_owner_config" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture"
    dryvist_org_extras        = false
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = []
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  assert {
    condition = (
      length(github_organization_ruleset.disclosure_gate) == 1 &&
      github_organization_ruleset.disclosure_gate[0].name == "org-disclosure-gate" &&
      github_organization_ruleset.disclosure_gate[0].target == "branch" &&
      github_organization_ruleset.disclosure_gate[0].enforcement == "active" &&
      tolist(github_organization_ruleset.disclosure_gate[0].conditions[0].ref_name[0].include) == tolist(["~DEFAULT_BRANCH", "refs/heads/main", "refs/heads/develop"]) &&
      one(github_organization_ruleset.disclosure_gate[0].conditions[0].repository_property[0].include).name == "visibility" &&
      tolist(one(github_organization_ruleset.disclosure_gate[0].conditions[0].repository_property[0].include).property_values) == tolist(["public"]) &&
      one(github_organization_ruleset.disclosure_gate[0].conditions[0].repository_property[0].include).source == "system" &&
      github_organization_ruleset.disclosure_gate[0].rules[0].required_workflows[0].do_not_enforce_on_create == true &&
      one(github_organization_ruleset.disclosure_gate[0].rules[0].required_workflows[0].required_workflow).repository_id == 1 &&
      one(github_organization_ruleset.disclosure_gate[0].rules[0].required_workflows[0].required_workflow).path == ".github/workflows/disclosure-gate.yml" &&
      one(github_organization_ruleset.disclosure_gate[0].rules[0].required_workflows[0].required_workflow).ref == "refs/heads/main" &&
      length(github_organization_ruleset.disclosure_gate[0].bypass_actors) == length(local.universal_bypass_actors)
    )
    error_message = "disclosure_gate must require the org workflow on public default, main, and develop PRs with the shared pull-request bypass."
  }

  assert {
    condition = (
      length(github_organization_ruleset.openhands_review) == 1 &&
      github_organization_ruleset.openhands_review[0].name == "org-openhands-review" &&
      github_organization_ruleset.openhands_review[0].enforcement == "evaluate" &&
      tolist(github_organization_ruleset.openhands_review[0].conditions[0].ref_name[0].include) == tolist(["~DEFAULT_BRANCH", "refs/heads/main", "refs/heads/develop"]) &&
      tolist(one(github_organization_ruleset.openhands_review[0].conditions[0].repository_property[0].include).property_values) == tolist(["public"]) &&
      one(github_organization_ruleset.openhands_review[0].rules[0].required_workflows[0].required_workflow).path == ".github/workflows/openhands-review.yml" &&
      length(github_organization_ruleset.openhands_review[0].bypass_actors) == length(local.universal_bypass_actors) &&
      length([for actor in github_organization_ruleset.openhands_review[0].bypass_actors : actor if actor.actor_type == "OrganizationAdmin" && actor.bypass_mode == "pull_request"]) == 1 &&
      length([for actor in github_organization_ruleset.openhands_review[0].bypass_actors : actor if actor.actor_type == "Integration" && contains(local.rulesets_defaults.universal_bypass_app_ids, actor.actor_id) && actor.bypass_mode == "pull_request"]) == length(local.rulesets_defaults.universal_bypass_app_ids)
    )
    error_message = "openhands_review must require the org workflow on public default, main, and develop PRs at the configured enforcement, with the admin bypass."
  }

  assert {
    condition = (
      length(github_organization_ruleset.main_source_gate) == 1 &&
      github_organization_ruleset.main_source_gate[0].name == "org-main-source-gate" &&
      github_organization_ruleset.main_source_gate[0].target == "branch" &&
      github_organization_ruleset.main_source_gate[0].enforcement == "active" &&
      tolist(github_organization_ruleset.main_source_gate[0].conditions[0].ref_name[0].include) == tolist(["refs/heads/main"]) &&
      one(github_organization_ruleset.main_source_gate[0].conditions[0].repository_property[0].include).name == "gitflow" &&
      tolist(one(github_organization_ruleset.main_source_gate[0].conditions[0].repository_property[0].include).property_values) == tolist(["true"]) &&
      one(github_organization_ruleset.main_source_gate[0].conditions[0].repository_property[0].include).source == "custom" &&
      github_organization_ruleset.main_source_gate[0].rules[0].required_workflows[0].do_not_enforce_on_create == true &&
      one(github_organization_ruleset.main_source_gate[0].rules[0].required_workflows[0].required_workflow).repository_id == 1 &&
      one(github_organization_ruleset.main_source_gate[0].rules[0].required_workflows[0].required_workflow).path == ".github/workflows/main-source-gate.yml" &&
      one(github_organization_ruleset.main_source_gate[0].rules[0].required_workflows[0].required_workflow).ref == "refs/heads/main" &&
      length(github_organization_ruleset.main_source_gate[0].bypass_actors) == length(local.universal_bypass_actors)
    )
    error_message = "main_source_gate must require the org workflow on gitflow main PRs with the shared pull-request bypass."
  }
}

run "jpe_ansible_uses_trunk_defaults_and_admin_only_main_bypass" {
  command = plan

  variables {
    github_owner              = "jpe-ansible"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
    dryvist_org_extras        = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = ["ansible-ai-agents", "tf-media", "ansible-secrets-management", "legacy"]
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = ["ansible-ai-agents", "tf-media", "ansible-secrets-management", "legacy"]
    }
  }

  override_data {
    target = data.github_repository.enumerated
    values = {
      default_branch = "develop"
      visibility     = "public"
    }
  }

  assert {
    condition = (
      local.trunk_based_config.enabled &&
      length(local.gitflow_repos) == 0 &&
      toset(keys(github_repository_custom_property.gitflow)) == toset(["ansible-ai-agents", "tf-media", "ansible-secrets-management", "legacy"]) &&
      alltrue([
        for property in values(github_repository_custom_property.gitflow) : property.property_value == toset(["false"])
      ]) &&
      alltrue([
        for name in ["ansible-ai-agents", "tf-media", "legacy"] : github_branch_default.develop[name].branch == "main"
      ]) &&
      !contains(keys(github_branch_default.develop), "ansible-secrets-management") &&
      alltrue([
        for name in ["ansible-ai-agents", "tf-media", "legacy"] : github_branch.develop[name].branch == "develop"
      ])
    )
    error_message = "The owner trunk setting must clear gitflow on every adopted repository, make main the default, and preserve existing develop refs."
  }

  assert {
    condition = (
      length(github_organization_ruleset.main_source_gate) == 0 &&
      length(github_organization_ruleset.disclosure_gate) == 1 &&
      github_organization_ruleset.disclosure_gate[0].enforcement == "active" &&
      one(github_organization_ruleset.disclosure_gate[0].rules[0].required_workflows[0].required_workflow).path == ".github/workflows/disclosure-gate.yml" &&
      one(github_organization_ruleset.disclosure_gate[0].rules[0].required_workflows[0].required_workflow).ref == "refs/heads/main"
    )
    error_message = "jpe-ansible must disable its source gate while retaining the active disclosure gate on main."
  }

  assert {
    condition = (
      jsondecode(restapi_object.org_branch_protection.data).enforcement == "active" &&
      tolist(jsondecode(restapi_object.org_branch_protection.data).conditions.ref_name.include) == tolist(["~DEFAULT_BRANCH"]) &&
      length(jsondecode(restapi_object.org_branch_protection.data).conditions.repository_property.exclude) == 0 &&
      length([for rule in jsondecode(restapi_object.org_branch_protection.data).rules : rule if rule.type == "required_signatures"]) == 1 &&
      length([for rule in jsondecode(restapi_object.org_branch_protection.data).rules : rule if rule.type == "required_linear_history"]) == 1 &&
      length([for rule in jsondecode(restapi_object.org_branch_protection.data).rules : rule if rule.type == "deletion"]) == 1 &&
      length([for rule in jsondecode(restapi_object.org_branch_protection.data).rules : rule if rule.type == "non_fast_forward"]) == 1
    )
    error_message = "The jpe-ansible default-branch ruleset must actively require signatures and linear history and block deletion and force pushes."
  }

  assert {
    condition = (
      one([for rule in jsondecode(restapi_object.org_branch_protection.data).rules : rule if rule.type == "pull_request"]).parameters.required_review_thread_resolution &&
      tolist(one([for rule in jsondecode(restapi_object.org_branch_protection.data).rules : rule if rule.type == "pull_request"]).parameters.allowed_merge_methods) == tolist(["squash"]) &&
      !one([for rule in jsondecode(restapi_object.org_branch_protection.data).rules : rule if rule.type == "required_status_checks"]).parameters.strict_required_status_checks_policy &&
      one(one([for rule in jsondecode(restapi_object.org_branch_protection.data).rules : rule if rule.type == "required_status_checks"]).parameters.required_status_checks).context == "gate / Merge Gate" &&
      one(one([for rule in jsondecode(restapi_object.org_branch_protection.data).rules : rule if rule.type == "required_status_checks"]).parameters.required_status_checks).integration_id == one(github_organization_ruleset.org_merge_gate["gate"].rules[0].required_status_checks[0].required_check).integration_id
    )
    error_message = "The jpe-ansible default-branch ruleset must require PRs with thread resolution, squash only, and a non-strict gate / Merge Gate check."
  }

  assert {
    condition = alltrue(concat(
      [for ruleset in values(github_organization_ruleset.org_merge_gate) : !ruleset.rules[0].required_status_checks[0].strict_required_status_checks_policy],
      [for ruleset in github_organization_ruleset.merge_hold : !ruleset.rules[0].required_status_checks[0].strict_required_status_checks_policy],
      [!one([for rule in jsondecode(restapi_object.org_branch_protection.data).rules : rule if rule.type == "required_status_checks"]).parameters.strict_required_status_checks_policy],
    ))
    error_message = "No managed required status checks may require branches to be up to date."
  }

  assert {
    condition = (
      length(jsondecode(restapi_object.org_branch_protection.data).bypass_actors) == 1 &&
      jsondecode(restapi_object.org_branch_protection.data).bypass_actors[0].actor_type == "OrganizationAdmin" &&
      jsondecode(restapi_object.org_branch_protection.data).bypass_actors[0].actor_id == null &&
      jsondecode(restapi_object.org_branch_protection.data).bypass_actors[0].bypass_mode == "pull_request" &&
      length([
        for actor in jsondecode(restapi_object.org_branch_protection.data).bypass_actors : actor
        if actor.actor_type == "Integration"
      ]) == 0
    )
    error_message = "The jpe-ansible default-branch ruleset may include only the human OrganizationAdmin pull-request bypass."
  }

  assert {
    condition = (
      github_actions_runner_group.private["runners-private"].name == "runners-private" &&
      github_actions_runner_group.private["runners-private"].visibility == "all" &&
      !github_actions_runner_group.private["runners-private"].allows_public_repositories &&
      github_actions_runner_group.private["runners-public"].visibility == "all" &&
      github_actions_runner_group.private["runners-public"].allows_public_repositories
    )
    error_message = "Both groups must be visible to all repositories, and only runners-public may allow public ones."
  }
}

run "derives_ci_gate_property_from_default_branch_workflow_call" {
  command = plan

  variables {
    github_owner              = "example-org"
    dryvist_org_extras        = false
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = ["with-gate"]
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = ["with-gate"]
    }
  }

  override_data {
    target = data.github_tree.ci_gate
    values = {
      entries = [{
        mode = "100644"
        path = ".github/workflows/ci.yml"
        sha  = "with-gate-workflow"
        size = 1
        type = "blob"
      }]
    }
  }

  override_data {
    target = data.github_repository_file.ci_gate
    values = {
      content = "name: CI\non: pull_request\njobs:\n  gate:\n    uses: JacobPEvans/.github/.github/workflows/_ci-gate.yml@v1\n"
    }
  }

  assert {
    condition     = github_repository_custom_property.ci_gate["with-gate"].property_value == toset(["true"])
    error_message = "The shared gate caller must set ci_gate=true on its repo."
  }
}

run "skips_ci_gate_branch_read_on_empty_repo" {
  command = plan

  variables {
    github_owner              = "example-org"
    dryvist_org_extras        = false
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = ["empty"]
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = ["empty"]
    }
  }

  override_data {
    target = data.github_repository_branches.ci_gate
    values = {
      branches = []
    }
  }

  assert {
    condition     = length(data.github_branch.ci_gate) == 0
    error_message = "An empty repo must not have its default branch read."
  }

  assert {
    condition     = github_repository_custom_property.ci_gate["empty"].property_value == toset(["false"])
    error_message = "An empty repo must get ci_gate=false."
  }
}

run "derives_ci_gate_from_sha_pinned_org_home_caller" {
  command = plan

  variables {
    github_owner              = "example-org"
    dryvist_org_extras        = false
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = ["with-gate"]
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = ["with-gate"]
    }
  }

  override_data {
    target = data.github_tree.ci_gate
    values = {
      entries = [{
        mode = "100644"
        path = ".github/workflows/ci.yml"
        sha  = "with-gate-workflow"
        size = 1
        type = "blob"
      }]
    }
  }

  override_data {
    target = data.github_repository_file.ci_gate
    values = {
      content = "name: CI\non: pull_request\njobs:\n  gate:\n    uses: dryvist/.github/.github/workflows/_ci-gate.yml@1f09b25303a04bf276087348059671728ffea50a # v1.13.2\n"
    }
  }

  assert {
    condition     = github_repository_custom_property.ci_gate["with-gate"].property_value == toset(["true"])
    error_message = "The shared gate caller must set ci_gate=true on its repo."
  }
}

run "ignores_ci_gate_caller_under_other_job_id" {
  command = plan

  variables {
    github_owner              = "example-org"
    dryvist_org_extras        = false
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = ["with-gate"]
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = ["with-gate"]
    }
  }

  override_data {
    target = data.github_tree.ci_gate
    values = {
      entries = [{
        mode = "100644"
        path = ".github/workflows/ci.yml"
        sha  = "with-gate-workflow"
        size = 1
        type = "blob"
      }]
    }
  }

  override_data {
    target = data.github_repository_file.ci_gate
    values = {
      content = "name: CI\non: pull_request\njobs:\n  ci:\n    uses: JacobPEvans/.github/.github/workflows/_ci-gate.yml@v1\n"
    }
  }

  assert {
    condition     = github_repository_custom_property.ci_gate["with-gate"].property_value == toset(["false"])
    error_message = "Only a `gate` job yields the required \"gate / Merge Gate\" context."
  }
}

run "private_merge_gate_repos_share_one_gate" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture"
    dryvist_org_extras        = false
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  assert {
    condition = (
      length(setintersection(toset(keys(local.repos)), toset(["example-a", "example-b"]))) == 2 &&
      length(setintersection(toset(local.merge_gate_contexts["gate"].repos), toset(["example-a", "example-b"]))) == 2 &&
      local.merge_gate_contexts["gate"].context == "gate / Merge Gate"
    )
    error_message = "OpenBao repo metadata and merge-gate contexts must be merged into org config."
  }

  assert {
    condition = (
      length(github_organization_ruleset.org_merge_gate) > 0 &&
      alltrue([
        for ruleset in values(github_organization_ruleset.org_merge_gate) :
        ruleset.rules[0].required_status_checks[0].strict_required_status_checks_policy == false &&
        one(ruleset.rules[0].required_status_checks[0].required_check).integration_id == 15368
      ])
    )
    error_message = "Default private-repository merge-gate rulesets must pin GitHub Actions and allow merging without an up-to-date branch."
  }
}

run "public_and_private_contexts_pin_the_configured_integration" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture-merge-gate"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
    dryvist_org_extras        = false
  }

  override_data {
    target = data.vault_kv_secret_v2.private_repo_overrides
    values = {
      data_json = <<-JSON
        {"private_repo_overrides": {"fixture-private": {
          "description": "", "topics": [], "visibility": "private",
          "merge_gate": {
            "gate": {"context": "gate / Merge Gate"},
            "saved-plan": {"context": "fixture / Saved Plan", "integration_id": 24680},
            "private-plan": {"context": "fixture / Private Plan", "integration_id": 24681}
          }
        }}}
      JSON
    }
  }

  assert {
    condition = (
      length(github_organization_ruleset.org_merge_gate) == 3 &&
      toset(local.merge_gate_contexts["gate"].repos) == toset(["fixture-public", "fixture-private"]) &&
      toset(local.merge_gate_contexts["saved-plan"].repos) == toset(["fixture-public", "fixture-private"]) &&
      toset(local.merge_gate_contexts["private-plan"].repos) == toset(["fixture-private"]) &&
      one(github_organization_ruleset.org_merge_gate["gate"].rules[0].required_status_checks[0].required_check).integration_id == 15368 &&
      one(github_organization_ruleset.org_merge_gate["saved-plan"].rules[0].required_status_checks[0].required_check).integration_id == 24680 &&
      one(github_organization_ruleset.org_merge_gate["private-plan"].rules[0].required_status_checks[0].required_check).integration_id == 24681
    )
    error_message = "Shared and private-only contexts must pin their agreed App IDs and preserve repository membership."
  }
}

run "merge_gate_rejects_conflicting_integration_ids" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture-merge-gate"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
    dryvist_org_extras        = false
  }

  override_data {
    target = data.vault_kv_secret_v2.private_repo_overrides
    values = {
      data_json = <<-JSON
        {"private_repo_overrides": {
          "fixture-private": {
            "description": "", "topics": [], "visibility": "private",
            "merge_gate": {
              "saved-plan": {"context": "fixture / Saved Plan", "integration_id": 24681},
              "private-plan": {"context": "fixture / Private Plan", "integration_id": 24680}
            }
          },
          "fixture-private-two": {
            "description": "", "topics": [], "visibility": "private",
            "merge_gate": {"private-plan": {"context": "fixture / Private Plan"}}
          }
        }}
      JSON
    }
  }

  expect_failures = [
    github_organization_ruleset.org_merge_gate["saved-plan"],
    github_organization_ruleset.org_merge_gate["private-plan"],
  ]
}

run "merge_gate_rejects_invalid_integration_ids" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture-merge-gate"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
    dryvist_org_extras        = false
  }

  override_data {
    target = data.vault_kv_secret_v2.private_repo_overrides
    values = {
      data_json = <<-JSON
        {"private_repo_overrides": {"fixture-private": {
          "description": "", "topics": [], "visibility": "private",
          "merge_gate": {
            "negative": {"context": "fixture / Negative", "integration_id": -1},
            "zero": {"context": "fixture / Zero", "integration_id": 0},
            "fraction": {"context": "fixture / Fraction", "integration_id": 2.5},
            "string": {"context": "fixture / String", "integration_id": "24680"},
            "saved-plan": {"context": "fixture / Saved Plan", "integration_id": "24680"},
            "null": {"context": "fixture / Null", "integration_id": null}
          }
        }}}
      JSON
    }
  }

  expect_failures = [
    github_organization_ruleset.org_merge_gate["negative"],
    github_organization_ruleset.org_merge_gate["zero"],
    github_organization_ruleset.org_merge_gate["fraction"],
    github_organization_ruleset.org_merge_gate["string"],
    github_organization_ruleset.org_merge_gate["saved-plan"],
    github_organization_ruleset.org_merge_gate["null"],
  ]
}

run "merge_gate_rejects_invalid_public_integration_ids" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture-merge-gate-invalid"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
    dryvist_org_extras        = false
  }

  expect_failures = [
    github_organization_ruleset.org_merge_gate["string"],
    github_organization_ruleset.org_merge_gate["null"],
  ]
}

run "owner_without_merge_gate_file_has_no_ruleset" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture-private"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
    dryvist_org_extras        = false
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  override_data {
    target = data.vault_kv_secret_v2.private_repo_overrides
    values = {
      data_json = <<-JSON
        {"private_repo_overrides": {}}
      JSON
    }
  }

  assert {
    condition = (
      !fileexists("${path.module}/config/orgs/${var.github_owner}/merge-gate.yml") &&
      length(local.merge_gate_contexts) == 0 &&
      length(github_organization_ruleset.org_merge_gate) == 0
    )
    error_message = "An owner without merge-gate.yml must not get a merge-gate ruleset."
  }
}

run "org_opt_in_reads_its_own_private_repo_overrides" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture-private"
    dryvist_org_extras        = false
    automation_bypass_app_ids = [1]
    merge_bypass_app_ids      = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  assert {
    condition     = data.vault_kv_secret_v2.private_repo_overrides[0].name == "infrastructure/tofu-github/private-overrides-tofu-test-fixture-private"
    error_message = "An opted-in org must read its own private overrides document."
  }

  assert {
    condition     = length(setintersection(toset(keys(local.repos)), toset(["example-a", "example-b"]))) == 2
    error_message = "Private overrides read through the org opt-in must be merged into the org's repos."
  }

  assert {
    condition = (
      keys(github_actions_variable.appinspect_excluded_tags) == ["example-a"] &&
      github_actions_variable.appinspect_excluded_tags["example-a"].variable_name == "APPINSPECT_EXCLUDED_TAGS" &&
      github_actions_variable.appinspect_excluded_tags["example-a"].value == "cloud"
    )
    error_message = "AppInspect excluded tags must come from a private override, trimmed, one variable per repo that sets them."
  }
}

run "placeholder_org_disables_org_specific_extras" {
  command = plan

  variables {
    github_owner              = "example-org"
    dryvist_org_extras        = false
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
    hermes_webhook_url        = "https://example.invalid/hook"
    hermes_webhook_secret     = "test-secret"
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  assert {
    condition     = local.org == "example-org"
    error_message = "The selected org must come from the workspace owner."
  }

  assert {
    condition = (
      local.pr_reconcile_config == null &&
      length(local.required_signatures_bypass_app_ids) > 0 &&
      alltrue([
        for id in local.required_signatures_bypass_app_ids : length([
          for actor in github_organization_ruleset.required_signatures.bypass_actors : actor
          if actor.actor_id == id && actor.actor_type == "Integration" && actor.bypass_mode == "always"
        ]) == 1
      ]) &&
      length([
        for actor in github_organization_ruleset.required_signatures.bypass_actors : actor
        if contains(local.required_signatures_bypass_app_ids, actor.actor_type == "Integration" ? actor.actor_id : 0)
      ]) == length(local.required_signatures_bypass_app_ids) &&
      length([
        for actor in github_organization_ruleset.required_signatures_protected_branches.bypass_actors : actor
        if contains(local.required_signatures_bypass_app_ids, actor.actor_type == "Integration" ? actor.actor_id : 0)
      ]) == 0
    )
    error_message = "Without pr-reconcile.yml, every configured signature-bypass App must keep exactly one always-mode Integration bypass on non-protected branches and none on protected branches."
  }

  assert {
    condition = (
      local.managed_repos[".github"].visibility == "public" &&
      !contains(keys(local.adopted_repos), ".github") &&
      local.managed_repos[".github-private"].visibility == "private" &&
      !contains(keys(local.adopted_repos), ".github-private")
    )
    error_message = "Missing profile repositories must be planned for creation with their declared visibility."
  }

  assert {
    condition = alltrue([
      length(restapi_object.docs_publisher) == 0,
      length(github_organization_custom_properties.docs) == 0,
      length(github_organization_webhook.hermes_pr_review) == 0,
      length(github_organization_webhook.event_queue) == 0,
      length(github_actions_variable.iac_drift_enabled) == 0,
      length(github_organization_ruleset.org_merge_gate) == 0,
      length(github_repository_custom_property.upstream_fork) == 0,
      length(restapi_object.org_upstream_fork_protection) == 0,
      length(github_actions_runner_group.homelab) == 0,
      length(github_organization_ruleset.markdown_lint) == 0,
      length(github_organization_ruleset.conventions) == 0,
      length(github_organization_ruleset.ai_review) == 0,
      length(github_organization_ruleset.event_forwarder) == 0,
      length(github_organization_ruleset.merge_hold) == 0,
      length(github_actions_variable.pr_reconcile_owners) == 0,
      length(github_actions_variable.pr_reconcile_ci_fix_workflow) == 0,
    ])
    error_message = "Organization-specific resources must have no instances when the opt-in is false."
  }

  assert {
    condition     = length(module.repo_settings) == 3
    error_message = "Shared repository settings must remain enabled."
  }
}

run "required_workflow_rulesets_use_default_enforcement" {
  command = plan

  variables {
    github_owner              = "example-org"
    dryvist_org_extras        = true
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = []
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  assert {
    condition = (
      length(github_organization_ruleset.markdown_lint) == 1 &&
      github_organization_ruleset.markdown_lint[0].enforcement == "evaluate" &&
      length(github_organization_ruleset.conventions) == 1 &&
      github_organization_ruleset.conventions[0].enforcement == "evaluate" &&
      length(github_organization_ruleset.ai_review) == 1 &&
      github_organization_ruleset.ai_review[0].enforcement == "evaluate" &&
      length(github_organization_ruleset.event_forwarder) == 0
    )
    error_message = "Legacy required-workflow rulesets must retain their defaults while the separately gated event forwarder remains disabled."
  }

  assert {
    condition = (
      length(github_organization_ruleset.code_scanning) == 1 &&
      github_organization_ruleset.code_scanning[0].enforcement == "evaluate" &&
      tolist(github_organization_ruleset.code_scanning[0].conditions[0].ref_name[0].include) == tolist(["~DEFAULT_BRANCH", "refs/heads/main"]) &&
      tolist(github_organization_ruleset.code_scanning[0].conditions[0].repository_name[0].include) == tolist(sort(data.github_repositories.public_for_codeql.names)) &&
      one(github_organization_ruleset.code_scanning[0].rules[0].required_code_scanning[0].required_code_scanning_tool).tool == "CodeQL" &&
      one(github_organization_ruleset.code_scanning[0].rules[0].required_code_scanning[0].required_code_scanning_tool).alerts_threshold == "errors" &&
      one(github_organization_ruleset.code_scanning[0].rules[0].required_code_scanning[0].required_code_scanning_tool).security_alerts_threshold == "high_or_higher"
    )
    error_message = "CodeQL merge protection must use the live default-setup repo set and the configured thresholds."
  }
}

run "event_forwarder_is_independently_opted_in" {
  command = plan

  variables {
    github_owner              = "example-org"
    dryvist_org_extras        = false
    event_forwarder_enabled   = true
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = []
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  assert {
    condition = (
      length(github_organization_ruleset.event_forwarder) == 1 &&
      github_organization_ruleset.event_forwarder[0].enforcement == "evaluate" &&
      tolist(github_organization_ruleset.event_forwarder[0].conditions[0].ref_name[0].include) == tolist(["~ALL"]) &&
      tolist(github_organization_ruleset.event_forwarder[0].conditions[0].repository_name[0].include) == tolist(["~ALL"]) &&
      one(github_organization_ruleset.event_forwarder[0].rules[0].required_workflows[0].required_workflow).repository_id == 1 &&
      one(github_organization_ruleset.event_forwarder[0].rules[0].required_workflows[0].required_workflow).path == ".github/workflows/github-event-forwarder.yml" &&
      one(github_organization_ruleset.event_forwarder[0].rules[0].required_workflows[0].required_workflow).ref == "refs/heads/main" &&
      length(github_organization_ruleset.event_forwarder[0].bypass_actors) == length(local.universal_bypass_actors) &&
      length([for actor in github_organization_ruleset.event_forwarder[0].bypass_actors : actor if actor.actor_type == "OrganizationAdmin" && actor.bypass_mode == "pull_request"]) == 1 &&
      length([for actor in github_organization_ruleset.event_forwarder[0].bypass_actors : actor if actor.actor_type == "Integration" && contains(local.rulesets_defaults.universal_bypass_app_ids, actor.actor_id) && actor.bypass_mode == "pull_request"]) == length(local.rulesets_defaults.universal_bypass_app_ids)
    )
    error_message = "The event-forwarder rule must independently target every repository and branch, require the selected owner's caller at main, default to evaluate, and retain the org-admin bypass."
  }
}

run "event_queue_webhook_created_when_enabled_with_intake_records" {
  command = plan

  variables {
    github_owner                = "tofu-test-fixture"
    dryvist_org_extras          = true
    automation_bypass_app_ids   = [1]
    event_queue_webhook_enabled = true
    codeql_import_enabled       = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = []
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  override_data {
    target = data.github_repositories.public_for_codeql
    values = {
      names = []
    }
  }

  override_data {
    target = data.vault_kv_secret_v2.event_queue_intake_config
    values = {
      data_json = <<-JSON
        {"function_url": "https://example.invalid/queue"}
        JSON
    }
  }

  override_data {
    target = data.vault_kv_secret_v2.event_queue_intake_secret
    values = {
      data_json = <<-JSON
        {"hmac_secret": "test-secret"}
        JSON
    }
  }

  assert {
    condition = (
      length(github_organization_webhook.event_queue) == 1 &&
      toset(github_organization_webhook.event_queue[0].events) == toset(["check_run", "pull_request"]) &&
      github_organization_webhook.event_queue[0].configuration[0].url == "https://example.invalid/queue" &&
      github_organization_webhook.event_queue[0].configuration[0].secret == "test-secret" &&
      github_organization_webhook.event_queue[0].active == true
    )
    error_message = "The event queue webhook must send check_run and pull_request events to the intake URL, signed with the intake HMAC secret, when enabled."
  }
}

run "merge_hold_ruleset_follows_the_owner_config" {
  command = plan

  variables {
    github_owner              = "JacobPEvans-ai"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  override_resource {
    target = github_organization_custom_properties.family
    values = {
      default_value = null
    }
  }

  assert {
    condition = (
      length(github_organization_ruleset.merge_hold) == 1 &&
      github_organization_ruleset.merge_hold[0].name == "org-merge-hold" &&
      github_organization_ruleset.merge_hold[0].target == "branch" &&
      github_organization_ruleset.merge_hold[0].enforcement == "evaluate" &&
      tolist(github_organization_ruleset.merge_hold[0].conditions[0].ref_name[0].include) == tolist(["~DEFAULT_BRANCH"]) &&
      tolist(github_organization_ruleset.merge_hold[0].conditions[0].repository_name[0].include) == tolist(["pr-automation-fixture"]) &&
      github_organization_ruleset.merge_hold[0].rules[0].required_status_checks[0].strict_required_status_checks_policy == false &&
      github_organization_ruleset.merge_hold[0].rules[0].required_status_checks[0].do_not_enforce_on_create == true &&
      [for check in github_organization_ruleset.merge_hold[0].rules[0].required_status_checks[0].required_check : check.context] == ["merge-hold"] &&
      toset([for actor in github_organization_ruleset.merge_hold[0].bypass_actors : "${actor.actor_type}/${actor.bypass_mode}"]) == toset(concat(["OrganizationAdmin/pull_request"], [for actor in local.universal_bypass_actors : "${actor.actor_type}/${actor.bypass_mode}"]))
    )
    error_message = "merge-hold.yml must set the ruleset's enforcement, repositories, the merge-hold context and the admin bypass."
  }
}

run "default_branch_merge_restriction_is_absent_without_org_config" {
  command = plan

  variables {
    github_owner              = "example-org"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  assert {
    condition     = length(github_organization_ruleset.org_default_branch_merge_restriction) == 0
    error_message = "An organization without merge-restriction.yml must not receive the default-branch merge ruleset."
  }
}

run "empty_default_branch_merge_restriction_repos_plan_no_ruleset" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  assert {
    condition = (
      local.merge_restriction_config.repos == [] &&
      length(github_organization_ruleset.org_default_branch_merge_restriction) == 0
    )
    error_message = "An empty repos list must not plan the default-branch merge ruleset."
  }
}

run "default_branch_merge_restriction_uses_owner_repos_and_bypass_apps" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture-private"
    dryvist_org_extras        = false
    automation_bypass_app_ids = [1]
    merge_bypass_app_ids      = [1, 2]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_actions_organization_variables.org
    values = {
      variables = [{
        name       = "GH_ACTION_RELEASE_PLEASE_APP_ID"
        value      = "2"
        visibility = "all"
        created_at = "2026-01-01T00:00:00Z"
        updated_at = "2026-01-01T00:00:00Z"
      }]
    }
  }

  assert {
    condition = (
      length(github_organization_ruleset.org_default_branch_merge_restriction) == 1 &&
      github_organization_ruleset.org_default_branch_merge_restriction[0].name == "org-default-branch-merge-restriction" &&
      github_organization_ruleset.org_default_branch_merge_restriction[0].target == "branch" &&
      github_organization_ruleset.org_default_branch_merge_restriction[0].enforcement == "active" &&
      tolist(github_organization_ruleset.org_default_branch_merge_restriction[0].conditions[0].ref_name[0].include) == tolist(["~DEFAULT_BRANCH", "refs/heads/main", "refs/heads/develop"]) &&
      length(github_organization_ruleset.org_default_branch_merge_restriction[0].conditions[0].ref_name[0].exclude) == 0 &&
      tolist(github_organization_ruleset.org_default_branch_merge_restriction[0].conditions[0].repository_name[0].include) == tolist(["x"]) &&
      length(github_organization_ruleset.org_default_branch_merge_restriction[0].rules) == 1 &&
      github_organization_ruleset.org_default_branch_merge_restriction[0].rules[0].update == true &&
      github_organization_ruleset.org_default_branch_merge_restriction[0].rules[0].deletion != true &&
      github_organization_ruleset.org_default_branch_merge_restriction[0].rules[0].non_fast_forward != true
    )
    error_message = "The canary ruleset must target the configured repositories and default branches with only the update rule enabled."
  }

  assert {
    condition = (
      length(github_organization_ruleset.org_default_branch_merge_restriction[0].bypass_actors) == 3 + length(local.universal_bypass_actors) &&
      length([for actor in github_organization_ruleset.org_default_branch_merge_restriction[0].bypass_actors : actor if actor.actor_type == "Integration" && actor.bypass_mode == "pull_request"]) == 1 + length(local.rulesets_defaults.universal_bypass_app_ids) &&
      toset([for actor in github_organization_ruleset.org_default_branch_merge_restriction[0].bypass_actors : actor.actor_id if actor.bypass_mode == "exempt"]) == toset([2, 3]) &&
      toset([for actor in github_organization_ruleset.org_default_branch_merge_restriction[0].bypass_actors : actor.actor_id if actor.actor_type == "Integration"]) == toset(concat([1, 2, 3], local.rulesets_defaults.universal_bypass_app_ids)) &&
      length([for actor in github_organization_ruleset.org_default_branch_merge_restriction[0].bypass_actors : actor if actor.actor_type == "OrganizationAdmin" && actor.actor_id == null && actor.bypass_mode == "pull_request"]) == 1
    )
    error_message = "The canary ruleset must exempt only the release app and the listed apps and let the other app and OrganizationAdmin bypass through pull requests only."
  }
}

run "default_branch_merge_restriction_requires_an_app_bypass" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture-private"
    dryvist_org_extras        = false
    automation_bypass_app_ids = [1]
    merge_bypass_app_ids      = []
    codeql_import_enabled     = false
  }

  expect_failures = [
    github_organization_ruleset.org_default_branch_merge_restriction[0],
  ]
}

run "fork_approval_defaults_to_all_external_contributors" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = []
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  assert {
    condition     = jsondecode(restapi_object.fork_pr_contributor_approval.data).approval_policy == "all_external_contributors"
    error_message = "Fork pull-request workflows must require approval from all external contributors by default."
  }

  assert {
    condition = (
      github_actions_runner_group.default.name == "Default" &&
      github_actions_runner_group.default.visibility == "all" &&
      github_actions_runner_group.default.allows_public_repositories
    )
    error_message = "The built-in Default runner group must stay visible to all repositories and serve public ones."
  }
}

run "merge_tier_property_declared_and_set_per_repository" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = []
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = ["ansible-media", ".github", ".github-private"]
    }
  }

  assert {
    condition = (
      github_organization_custom_properties.merge_tier.value_type == "single_select" &&
      github_organization_custom_properties.merge_tier.required &&
      toset(github_organization_custom_properties.merge_tier.allowed_values) == toset(["legacy", "standard", "hot"]) &&
      github_organization_custom_properties.merge_tier.default_value == "legacy" &&
      github_organization_custom_properties.merge_tier.values_editable_by == "org_actors"
    )
    error_message = "The merge tier must be a required single select with the legacy default, editable only by org actors."
  }

  assert {
    condition     = github_repository_custom_property.merge_tier["ansible-media"].property_value == toset(["hot"])
    error_message = "A repos.yml entry selecting merge_tier must set that exact value on its repository."
  }

  assert {
    condition = (
      github_repository_custom_property.merge_tier[".github"].property_value == toset(["legacy"]) &&
      github_repository_custom_property.merge_tier[".github-private"].property_value == toset(["legacy"])
    )
    error_message = "Repositories without a merge_tier entry must carry the legacy default."
  }

  assert {
    condition = (
      !local.rulesets_defaults.merge_queue.force_standard &&
      local.merge_tier_effective == local.merge_tier_declared
    )
    error_message = "With the rollback switch off, every repository must get its declared tier."
  }

  assert {
    condition = (
      local.merge_tier_if_forced["ansible-media"] == "standard" &&
      local.merge_tier_if_forced[".github"] == "legacy" &&
      !contains(values(local.merge_tier_if_forced), "hot")
    )
    error_message = "The rollback switch must turn hot into standard and leave every other tier as declared."
  }

  assert {
    condition = (
      local.commit_message_pattern == "^(Merge .+|(Revert \")*(build|chore|ci|docs|feat|fix|perf|refactor|revert|style|test)(\\([a-z0-9_\\-]+\\))?(!)?: .+)" &&
      alltrue([
        for pattern in concat(
          [for rule in jsondecode(restapi_object.org_branch_protection.data).rules : rule.parameters.pattern if rule.type == "commit_message_pattern"],
          [github_organization_ruleset.commit_subject_branches.rules[0].commit_message_pattern[0].pattern],
          [for rule in jsondecode(restapi_object.org_gitflow_main.data).rules : rule.parameters.pattern if rule.type == "commit_message_pattern"],
          [for rule in jsondecode(restapi_object.org_gitflow_develop.data).rules : rule.parameters.pattern if rule.type == "commit_message_pattern"]
        ) : pattern == local.commit_message_pattern
      ]) &&
      can(regex(local.commit_message_pattern, "Merge branch 'main' into x")) &&
      can(regex(local.commit_message_pattern, "Revert \"feat: add a thing (#12)\"")) &&
      can(regex(local.commit_message_pattern, "Revert \"Revert \"fix: pin the action\"\"")) &&
      can(regex(local.commit_message_pattern, "fix(ci): pin the action")) &&
      !can(regex(local.commit_message_pattern, "Reverted something")) &&
      !can(regex(local.commit_message_pattern, "Revert \"update stuff\"")) &&
      !can(regex(local.commit_message_pattern, "Revert feat: add a thing")) &&
      !can(regex(local.commit_message_pattern, "update stuff"))
    )
    error_message = "Every managed commit-message rule must use the shared enterprise pattern, which must accept merge, conventional and native revert subjects."
  }
}

# A repo that the apply creates cannot take a property write in the same apply
# (404), so it gets no property address until GitHub lists it.
run "new_repository_gets_no_property_until_it_exists" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = []
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = [".github", ".github-private"]
    }
  }

  assert {
    condition = (
      contains(keys(module.repo_settings), "ansible-media") &&
      !contains(keys(github_repository_custom_property.ci_gate), "ansible-media") &&
      !contains(keys(github_repository_custom_property.gitflow), "ansible-media") &&
      !contains(keys(github_repository_custom_property.merge_tier), "ansible-media")
    )
    error_message = "A managed repo that does not exist yet must be planned without property addresses."
  }

  assert {
    condition = (
      contains(keys(github_repository_custom_property.ci_gate), ".github") &&
      contains(keys(github_repository_custom_property.gitflow), ".github") &&
      contains(keys(github_repository_custom_property.merge_tier), ".github")
    )
    error_message = "A managed repo that exists must keep its property addresses."
  }
}

run "unmanaged_repository_labels_are_not_read" {
  command = plan

  variables {
    github_owner              = "JacobPEvans"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
    unmanaged_repositories    = ["client"]
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = ["client", "ansible-media"]
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  override_data {
    target = data.github_repository_file.labels
    values = {
      content = "[{\"name\":\"bug\",\"color\":\"d73a4a\",\"description\":\"Defect\"}]"
    }
  }

  override_resource {
    target = github_organization_custom_properties.family
    values = {
      default_value = null
    }
  }

  assert {
    condition     = keys(data.github_issue_labels.existing) == ["ansible-media"]
    error_message = "A plan must read existing labels only for repositories outside unmanaged_repositories."
  }

  assert {
    condition     = keys(github_issue_labels.org) == ["ansible-media"]
    error_message = "A label set must exist for every enumerated repository whose labels are read, and none for unmanaged ones."
  }
}

run "merge_gate_follows_the_owner_file_without_org_extras" {
  command = plan

  variables {
    github_owner              = "jpe-cribl"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
    dryvist_org_extras        = false
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  override_data {
    target = data.github_actions_organization_variables.org
    values = {
      variables = [{
        name       = "GH_ACTION_RELEASE_PLEASE_APP_ID"
        value      = "1"
        visibility = "all"
        created_at = "2026-01-01T00:00:00Z"
        updated_at = "2026-01-01T00:00:00Z"
      }]
    }
  }

  override_resource {
    target = github_organization_custom_properties.family
    values = {
      default_value = null
    }
  }

  assert {
    condition = (
      length(github_organization_ruleset.org_merge_gate) > 0 &&
      alltrue([for ruleset in github_organization_ruleset.org_merge_gate : toset([for a in ruleset.bypass_actors : "${a.actor_type}:${coalesce(a.actor_id, 0)}:${a.bypass_mode}"]) == toset(concat(["OrganizationAdmin:0:pull_request"], [for id in distinct(concat(local.rulesets_defaults.merge_gate.bypass_app_ids, local.rulesets_defaults.universal_bypass_app_ids)) : "Integration:${id}:pull_request"]))])
    )
    error_message = "An owner with merge-gate.yml must get the merge gate with only the admin and configured app bypass even without org extras."
  }

  assert {
    condition = (
      github_organization_ruleset.org_major_tags.name == "org-major-tags" &&
      github_organization_ruleset.org_major_tags.target == "tag" &&
      github_organization_ruleset.org_major_tags.enforcement == "active" &&
      github_organization_ruleset.org_major_tags.conditions[0].ref_name[0].include == tolist(["refs/tags/v[0-9]", "refs/tags/v[0-9][0-9]"]) &&
      length(github_organization_ruleset.org_major_tags.conditions[0].ref_name[0].exclude) == 0 &&
      github_organization_ruleset.org_major_tags.conditions[0].repository_name[0].include == tolist(["~ALL"]) &&
      length(github_organization_ruleset.org_major_tags.conditions[0].repository_name[0].exclude) == 0 &&
      github_organization_ruleset.org_major_tags.rules[0].creation &&
      github_organization_ruleset.org_major_tags.rules[0].update &&
      github_organization_ruleset.org_major_tags.rules[0].deletion &&
      length(github_organization_ruleset.org_major_tags.bypass_actors) == 1 + length(local.release_app_ids) &&
      length([for actor in github_organization_ruleset.org_major_tags.bypass_actors : actor if actor.actor_type == "OrganizationAdmin" && coalesce(actor.actor_id, 0) == 0 && actor.bypass_mode == "always"]) == 1 &&
      toset([for actor in github_organization_ruleset.org_major_tags.bypass_actors : actor.actor_id if actor.actor_type == "Integration" && actor.bypass_mode == "always"]) == toset(local.release_app_ids)
    )
    error_message = "The org tag ruleset must protect only one- and two-digit major tags across all repositories, with only the release App and OrganizationAdmin allowed to bypass."
  }
}

run "repos_yml_homepage_url_reaches_repository_settings" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = []
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  assert {
    condition     = module.repo_settings["ansible-media"].homepage_url == "https://example.com/fixture"
    error_message = "A repos.yml homepage_url must reach the repository's homepage_url."
  }
}

run "a_renamed_repository_is_adopted_by_its_previous_name" {
  command = plan

  variables {
    github_owner              = "tofu-test-rename"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = ["old-name", "other"]
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = ["old-name", "other"]
    }
  }

  assert {
    condition = (
      local.import_ids == { new-name = "old-name", other = "other" } &&
      contains(keys(module.repo_settings), "new-name") &&
      !contains(keys(module.repo_settings), "old-name")
    )
    error_message = "A renamed repository is managed under its new name and imported by the name that is live."
  }

  assert {
    condition     = module.repo_groups.topics["new-name"] == tolist(["group-media", "media", "media-server"]) && module.repo_groups.topics["other"] == tolist([])
    error_message = "A repository named in groups.yml gets its group's topics; one listed under none keeps its own."
  }

  assert {
    condition = (
      toset(keys(github_repository_custom_property.gitflow)) == toset(["other"]) &&
      length(github_repository_custom_property.family) == 0
    )
    error_message = "Properties are set by live name, so a renamed repository gets them on the apply after the rename."
  }
}

run "ai_untrusted_defaults_missing_config_to_public_unarchived" {
  command = plan

  variables {
    github_owner              = "tofu-unconfigured-test"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = ["public-sample"]
    }
  }

  assert {
    condition     = contains(local.ai_untrusted_ok_repos, "public-sample")
    error_message = "A missing AI-untrusted config defaults to all managed public repositories."
  }
}

run "ai_untrusted_false_selects_only_the_synthetic_listed_repository" {
  command = plan

  variables {
    github_owner              = "tofu-test-untrusted-optout"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = ["public-sample", "other-public"]
    }
  }

  assert {
    condition = (
      local.ai_untrusted_ok_repos == toset(["public-sample"])
    )
    error_message = "all_public false opts only listed public repositories into lower-trust AI sandbox access."
  }
}

run "ai_untrusted_never_selects_a_named_private_repository" {
  command = plan

  variables {
    github_owner              = "tofu-test-untrusted-safety"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = ["private-sample"]
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = ["private-sample"]
    }
  }

  override_data {
    target = data.github_repository.enumerated
    values = {
      visibility = "private"
      archived   = false
    }
  }

  assert {
    condition = (
      !contains(local.ai_untrusted_ok_repos, "private-sample") &&
      github_repository_custom_property.ai_untrusted_ok["private-sample"].property_value == toset(["false"])
    )
    error_message = "A named repository is set to true only while its live visibility is public, and to false otherwise."
  }
}

run "ai_untrusted_never_selects_a_named_archived_repository" {
  command = plan

  variables {
    github_owner              = "tofu-test-untrusted-safety"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = ["archived-sample"]
    }
  }

  override_data {
    target = data.github_repository.enumerated
    values = {
      visibility = "public"
      archived   = true
    }
  }

  assert {
    condition     = !contains(local.ai_untrusted_ok_repos, "archived-sample")
    error_message = "A named repository receives the property only while it is unarchived."
  }
}

run "ai_untrusted_exclude_removes_a_public_repository" {
  command = plan

  variables {
    github_owner              = "tofu-test-fixture"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = ["ansible-media", "other-public"]
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = ["ansible-media", "other-public"]
    }
  }

  assert {
    condition = (
      github_repository_custom_property.ai_untrusted_ok["ansible-media"].property_value == toset(["false"]) &&
      github_repository_custom_property.ai_untrusted_ok["other-public"].property_value == toset(["true"])
    )
    error_message = "An excluded public repository is set to false, and every other public repository to true."
  }
}

run "ai_untrusted_never_selects_a_declared_repository_missing_from_the_live_enumeration" {
  command = plan

  variables {
    github_owner              = "tofu-test-untrusted-live"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = []
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  assert {
    condition     = !contains(local.ai_untrusted_ok_repos, "missing-sample")
    error_message = "A repository declared public in repos.yml but absent from the live enumeration is never selected."
  }
}

run "ai_untrusted_never_selects_a_live_archived_repository_when_repos_yml_omits_archived" {
  command = plan

  variables {
    github_owner              = "tofu-test-untrusted-live"
    automation_bypass_app_ids = [1]
    codeql_import_enabled     = false
  }

  override_data {
    target = data.github_repositories.org
    values = {
      names = ["live-archived-sample"]
    }
  }

  override_data {
    target = data.github_repository.enumerated
    values = {
      visibility = "public"
      archived   = true
    }
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  assert {
    condition     = !contains(local.ai_untrusted_ok_repos, "live-archived-sample")
    error_message = "A live repository that is archived is never selected, even when its repos.yml entry omits the archived key."
  }
}

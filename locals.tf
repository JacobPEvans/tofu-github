# Shared defaults and optional organization config are decoded into named
# locals so resources read Terraform values rather than scattering file reads.
locals {
  org_config_dir = "${path.module}/config/orgs/${var.github_owner}"

  org = var.github_owner

  org_runner_groups = {
    for group in coalesce(try(yamldecode(file("${local.org_config_dir}/runner-groups.yml")).runner_groups, null), []) : group.name => group
  }

  release_app_ids = [
    for variable in data.github_actions_organization_variables.org.variables : tonumber(trimspace(variable.value))
    if variable.name == "GH_ACTION_RELEASE_PLEASE_APP_ID" && trimspace(variable.value) != ""
  ]

  rulesets_defaults = yamldecode(file("${path.module}/config/rulesets-defaults.yml"))
  # Every managed branch ruleset lets org admins and the universal Apps merge
  # a pull request past it. OrganizationAdmin has no actor_id; the API reads it
  # back as null.
  universal_bypass_actors = concat(
    [{ actor_id = null, actor_type = "OrganizationAdmin", bypass_mode = "pull_request" }],
    [for actor_id in local.rulesets_defaults.universal_bypass_app_ids : {
      actor_id    = actor_id
      actor_type  = "Integration"
      bypass_mode = "pull_request"
    }],
  )
  trunk_based_bypass_actors = [
    for actor in local.universal_bypass_actors : actor
    if actor.actor_type == "OrganizationAdmin"
  ]
  # GitHub returns the administrators first, then the Apps by number. The same
  # order here keeps the next plan empty.
  app_bypass_actors = {
    for name, app_ids in {
      automerge      = local.automerge_bypass_app_ids
      docs_publisher = local.docs_publisher_bypass_app_ids
      review_gate    = toset(local.release_app_ids)
      } : name => concat(local.trunk_based_bypass_actors, [
        for actor_id in setunion(app_ids, local.rulesets_defaults.universal_bypass_app_ids) :
        { actor_id = actor_id, actor_type = "Integration", bypass_mode = "pull_request" }
    ])
  }
  central          = yamldecode(file("${path.module}/config/central.yml"))
  ruleset_imports  = try(yamldecode(file("${local.org_config_dir}/ruleset-imports.yml")).imports, {})
  actions_defaults = local.rulesets_defaults.actions
  repos_config     = try(yamldecode(file("${local.org_config_dir}/repos.yml")), {})
  # Group by repository name, from the selected org's optional groups.yml.
  repo_groups_config = try(yamldecode(file("${local.org_config_dir}/groups.yml")), null)
  repo_groups = merge([
    for group, names in coalesce(local.repo_groups_config, {}) : { for name in names : name => group }
  ]...)
  automerge_config = try(yamldecode(file("${local.org_config_dir}/automerge.yml")), {
    manual = { prefixes = [], repos = [] }
  })
  automerge_bypass_app_ids = toset(concat(
    try(local.automerge_config.agent_bypass_app_ids, []),
    try(local.automerge_config.triage_merge_app_ids, []),
    local.release_app_ids,
  ))
  docs_publisher_bypass_app_ids = toset(concat(
    try(local.automerge_config.triage_merge_app_ids, []),
    local.release_app_ids,
  ))
  ai_untrusted_config = try(yamldecode(file("${local.org_config_dir}/ai-untrusted.yml")), {
    repos = []
  })
  collection_rules_config         = try(yamldecode(file("${local.org_config_dir}/collection-rules.yml")).collection_rules, null)
  collection_rules_prefix         = try(local.collection_rules_config.repository_name_prefix, "ansible-collection-")
  collection_rules_excluded_repos = toset(try(local.collection_rules_config.excluded_repos, []))
  collection_rule_repos = toset([
    for name in keys(local.managed_repos) : name
    if local.collection_rules_config != null &&
    startswith(name, local.collection_rules_prefix) &&
    !contains(local.collection_rules_excluded_repos, name)
  ])
  merge_restriction_config = try(yamldecode(file("${local.org_config_dir}/merge-restriction.yml")), {
    repos = []
  })
  merge_restriction_exempt_app_ids = toset(concat(
    try(local.merge_restriction_config.exempt_release_app, false) ? local.release_app_ids : [],
    try(local.merge_restriction_config.exempt_app_ids, []),
  ))
  docs_publisher                     = try(yamldecode(file("${local.org_config_dir}/docs-publisher.yml")), {})
  required_workflows_config          = try(yamldecode(file("${local.org_config_dir}/required-workflows.yml")), {})
  trunk_based_config                 = try(yamldecode(file("${local.org_config_dir}/trunk-based.yml")), { enabled = false })
  merge_hold_config                  = try(yamldecode(file("${local.org_config_dir}/merge-hold.yml")), null)
  merge_hold_enforcement             = local.merge_hold_config == null ? null : local.merge_hold_config.enforcement
  merge_hold_repos                   = local.merge_hold_config == null ? [] : local.merge_hold_config.repos
  pr_reconcile_config                = try(yamldecode(file("${local.org_config_dir}/pr-reconcile.yml")), null)
  required_signatures_bypass_app_ids = try(local.rulesets_defaults.signature_bypass_app_ids, [])
  # OrganizationAdmin has a null actor_id, which contains() rejects; 0 is never an App ID.
  protected_signature_bypass_actors = [
    for actor in local.universal_bypass_actors : actor
    if !contains(local.required_signatures_bypass_app_ids, coalesce(actor.actor_id, 0))
  ]

  org_merge_gate_contexts = try(yamldecode(file("${local.org_config_dir}/merge-gate.yml")).merge_gate.contexts, {})
  # An org whose gates include private repos fails its plan when the private overrides are missing.
  merge_gate_requires_private_repos = try(yamldecode(file("${local.org_config_dir}/merge-gate.yml")).merge_gate.requires_private_repos, false)
  # An org outside the merge-gate path opts in to its own private overrides document.
  private_overrides_opt_in = try(yamldecode(file("${local.org_config_dir}/private-overrides.yml")).enabled, false)
  # Repo metadata is not a credential; its names must be usable as managed-resource keys.
  # The data source has no instance for other orgs, so the index fails and try() yields {}.
  private_repo_overrides = try(
    nonsensitive(jsondecode(data.vault_kv_secret_v2.private_repo_overrides[0].data_json).private_repo_overrides),
    {},
  )
  # One entry per (private repo, gate); concatenated into the org gate of the same key below.
  private_merge_gate_entries = flatten([
    for repo, cfg in local.private_repo_overrides : [
      for key, gate in try(cfg.merge_gate, {}) : {
        key            = key
        context        = gate.context
        repo           = repo
        integration_id = try(gate.integration_id, local.rulesets_defaults.merge_gate.default_integration_id)
      }
    ]
  ])
  # Each entry resolves its own source pin. A shared ruleset must have one agreed App ID.
  merge_gate_integration_ids = {
    for key in distinct(concat(keys(local.org_merge_gate_contexts), local.private_merge_gate_entries[*].key)) : key => concat(
      contains(keys(local.org_merge_gate_contexts), key) ? [try(local.org_merge_gate_contexts[key].integration_id, local.rulesets_defaults.merge_gate.default_integration_id)] : [],
      [for e in local.private_merge_gate_entries : e.integration_id if e.key == key],
    )
  }
  merge_gate_contexts = {
    for key, integration_ids in local.merge_gate_integration_ids : key => {
      context = try(local.org_merge_gate_contexts[key].context, [for e in local.private_merge_gate_entries : e.context if e.key == key][0])
      repos = sort(distinct(concat(
        try(local.org_merge_gate_contexts[key].repos, []),
        [for e in local.private_merge_gate_entries : e.repo if e.key == key],
      )))
      integration_id = integration_ids[0]
      integration_ids_valid = alltrue([
        for id in integration_ids : try(id > 0 && id == floor(id) && id == integration_ids[0], false)
      ])
    }
  }
  iac_drift = try(yamldecode(file("${local.org_config_dir}/iac-drift.yml")), { repos = {} })

  push_protection_defaults   = local.rulesets_defaults.push_protection
  branch_protection_defaults = local.rulesets_defaults.branch_protection
  gitflow_defaults           = local.rulesets_defaults.gitflow
  upstream_fork_defaults     = local.rulesets_defaults.upstream_fork
  # required_reviewers matches the server's default so plans stay empty.
  pull_request_rule_base = {
    require_extra_approval_for_unattributed_changes = false
    required_reviewers                              = []
  }

  # Enterprise commit-subject regex. The file is the single copy; local
  # commit-msg hooks and all managed commit-message rules read it.
  commit_message_pattern = trimspace(file("${path.module}/config/commit-message-pattern.txt"))
}

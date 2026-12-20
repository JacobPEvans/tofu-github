locals {
  repository_pattern = "${var.repository_name_prefix}*"
  target_repositories = sort(distinct([
    for name in var.repository_names : name
    if startswith(name, var.repository_name_prefix) && !contains(var.excluded_repos, name)
  ]))
  allowed_tag_pattern = "(${var.semver_tag_pattern})|(${var.major_tag_pattern})"
}

# Block creation of git-flow and release branches on collection repositories.
# This deliberately has no bypass actors and does not restrict updates or
# deletions of branches that already exist.
resource "github_organization_ruleset" "branch_creation" {
  name        = "collection-branch-creation"
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = [
        "refs/heads/develop",
        "refs/heads/release/*",
        "refs/heads/hotfix/*",
      ]
      exclude = []
    }
    repository_name {
      include = [local.repository_pattern]
      exclude = var.excluded_repos
    }
  }

  rules {
    creation = true
  }
}

# Trunk rules on main: PRs with squash only, required checks, signatures and
# linear history. Empty bypass_actors leaves this non-bypassable.
resource "github_organization_ruleset" "main" {
  name        = "collection-main"
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["refs/heads/main"]
      exclude = []
    }
    repository_name {
      include = [local.repository_pattern]
      exclude = var.excluded_repos
    }
  }

  rules {
    deletion                = true
    non_fast_forward        = true
    required_linear_history = true
    required_signatures     = true

    required_status_checks {
      strict_required_status_checks_policy = false

      required_check {
        context = var.required_check_context
      }
    }
  }
}

# Pull requests are required on main and squash is the only permitted merge
# method. Keep this rule in restapi_object, matching the repository's other
# organization pull-request rulesets.
resource "restapi_object" "main_pull_request" {
  path              = "/orgs/${var.github_owner}/rulesets"
  id_attribute      = "id"
  ignore_changes_to = ["_links", "created_at", "id", "node_id", "source", "source_type", "updated_at"]

  data = jsonencode({
    name          = "collection-main-pull-request"
    target        = "branch"
    enforcement   = "active"
    bypass_actors = []
    conditions = {
      ref_name = {
        include = ["refs/heads/main"]
        exclude = []
      }
      repository_name = {
        include = [local.repository_pattern]
        exclude = var.excluded_repos
      }
    }
    rules = [{
      type = "pull_request"
      parameters = {
        require_extra_approval_for_unattributed_changes = false
        required_reviewers                              = []
        required_approving_review_count                 = 0
        dismiss_stale_reviews_on_push                   = false
        require_code_owner_review                       = false
        require_last_push_approval                      = false
        required_review_thread_resolution               = false
        allowed_merge_methods                           = ["squash"]
      }
    }]
  })
}

# Enterprise rulesets can enforce the tag-name expression directly. The
# alternation permits either a semantic version without a prefix or v<major>.
resource "github_organization_ruleset" "tags" {
  name        = "collection-tag-names"
  target      = "tag"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["refs/tags/*"]
      exclude = []
    }
    repository_name {
      include = [local.repository_pattern]
      exclude = var.excluded_repos
    }
  }

  rules {
    tag_name_pattern {
      name     = "semantic-version-or-floating-major"
      operator = "regex"
      pattern  = local.allowed_tag_pattern
      negate   = false
    }
  }
}

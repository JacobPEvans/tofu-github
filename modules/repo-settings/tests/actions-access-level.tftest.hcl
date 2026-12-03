mock_provider "github" {
  mock_resource "github_repository" {
    defaults = {
      repo_id = 1
    }
  }
}

run "actions_access_level_unset_manages_nothing" {
  command = plan

  variables {
    name        = "ordinary-repo"
    description = "Ordinary repository"
    visibility  = "private"
  }

  assert {
    condition     = length(github_actions_repository_access_level.this) == 0
    error_message = "An unset actions_access_level must leave the live setting unmanaged."
  }
}

run "actions_access_level_sets_the_repository_level" {
  command = plan

  variables {
    name                 = "workflow-repo"
    description          = "Repository with reusable workflows"
    visibility           = "private"
    actions_access_level = "organization"
  }

  assert {
    condition = (
      github_actions_repository_access_level.this[0].repository == "workflow-repo" &&
      github_actions_repository_access_level.this[0].access_level == "organization"
    )
    error_message = "actions_access_level must set the access level of this repository."
  }
}

run "actions_access_level_rejects_unknown_values" {
  command = plan

  variables {
    name                 = "workflow-repo"
    description          = "Repository with reusable workflows"
    visibility           = "private"
    actions_access_level = "invalid-value"
  }

  expect_failures = [var.actions_access_level]
}

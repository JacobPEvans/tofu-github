# Mock provider plan verifies the enterprise runner groups.
mock_provider "github" {}

variables {
  enterprise_slug = "example"
}

run "plans_runner_groups" {
  command = plan

  assert {
    condition = (
      github_enterprise_actions_runner_group.this["pr-agent"].visibility == "all" &&
      github_enterprise_actions_runner_group.this["pr-agent"].allows_public_repositories &&
      github_enterprise_actions_runner_group.this["pr-agent"].restricted_to_workflows &&
      github_enterprise_actions_runner_group.this["pr-agent"].selected_workflows == tolist(["JacobPEvans/.github-ai/.github/workflows/pr-agent.yml@refs/tags/v1"])
    )
    error_message = "The pr-agent group must reach every organization, allow public repositories and run only the shared PR-Agent workflow."
  }

  assert {
    condition = (
      github_enterprise_actions_runner_group.this["runners-public"].allows_public_repositories &&
      !github_enterprise_actions_runner_group.this["runners-private"].allows_public_repositories &&
      !github_enterprise_actions_runner_group.this["runners-public"].restricted_to_workflows &&
      !github_enterprise_actions_runner_group.this["runners-private"].restricted_to_workflows
    )
    error_message = "The general groups must run any workflow, and only runners-public may serve public repositories."
  }
}

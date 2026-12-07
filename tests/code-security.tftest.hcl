mock_provider "github" {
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
    }
  }

  mock_data "github_repositories" {
    defaults = {
      names = ["sample"]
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
              "actions_access_level": "organization",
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

run "configuration_is_attached_to_every_repository_and_new_ones" {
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
      restapi_object.code_security_attach[0].create_path == "/orgs/tofu-test-fixture/code-security/configurations/284714/attach" &&
      jsondecode(restapi_object.code_security_attach[0].data) == { scope = "all" }
    )
    error_message = "The configuration must be attached to every repository of the owner."
  }

  assert {
    condition = (
      restapi_object.code_security_default[0].create_path == "/orgs/tofu-test-fixture/code-security/configurations/284714/defaults" &&
      jsondecode(restapi_object.code_security_default[0].data) == { default_for_new_repos = "all" }
    )
    error_message = "The configuration must be the default for every new repository of the owner."
  }

  assert {
    condition = (
      restapi_object.code_security_attach[0].destroy_method == "GET" &&
      restapi_object.code_security_default[0].destroy_method == "GET"
    )
    error_message = "Removing the resources must never detach the configuration."
  }
}

run "zero_configuration_id_manages_nothing" {
  command = plan

  variables {
    github_owner                   = "tofu-test-fixture"
    dryvist_org_extras             = false
    automation_bypass_app_ids      = [1]
    codeql_import_enabled          = false
    code_security_configuration_id = 0
  }

  override_data {
    target = data.github_repositories.existing
    values = {
      names = []
    }
  }

  assert {
    condition     = length(restapi_object.code_security_attach) == 0 && length(restapi_object.code_security_default) == 0
    error_message = "A zero configuration id must leave code security configurations unmanaged."
  }
}


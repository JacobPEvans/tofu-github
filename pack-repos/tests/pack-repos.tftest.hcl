mock_provider "restapi" {}
mock_provider "vault" {}

run "valid_name_plans_one_create" {
  command = plan

  variables {
    pack_repo_names = ["cc-stream-example-io"]
  }

  assert {
    condition     = length(restapi_object.pack_repo) == 1
    error_message = "A single valid name must plan exactly one repository create."
  }

  assert {
    condition     = jsondecode(restapi_object.pack_repo["cc-stream-example-io"].data).owner == "jpe-cribl"
    error_message = "Pack repositories must always be created under jpe-cribl."
  }
}

run "invalid_name_fails_validation" {
  command = plan

  variables {
    pack_repo_names = ["cc-stream-Invalid-io"]
  }

  expect_failures = [var.pack_repo_names]
}

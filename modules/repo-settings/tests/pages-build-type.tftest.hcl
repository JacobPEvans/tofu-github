mock_provider "github" {
  mock_resource "github_repository" {
    defaults = {
      repo_id = 1
    }
  }
}

variables {
  name        = "site-repo"
  description = "Repository with a Pages site"
  visibility  = "public"
}

run "pages_build_type_unset_manages_nothing" {
  command = plan

  assert {
    condition     = length(github_repository_pages.this) == 0
    error_message = "An unset pages_build_type must leave GitHub Pages unmanaged."
  }
}

run "pages_build_type_enables_pages_for_the_repository" {
  command = plan

  variables {
    pages_build_type = "workflow"
  }

  assert {
    condition = (
      github_repository_pages.this[0].repository == "site-repo" &&
      github_repository_pages.this[0].build_type == "workflow"
    )
    error_message = "pages_build_type must enable GitHub Pages for this repository."
  }
}

run "pages_build_type_is_skipped_on_an_archived_repository" {
  command = plan

  variables {
    archived         = true
    pages_build_type = "workflow"
  }

  assert {
    condition     = length(github_repository_pages.this) == 0
    error_message = "An archived repository must not get a managed Pages resource."
  }
}

mock_provider "github" {
  mock_resource "github_repository" {
    defaults = {
      repo_id = 1
    }
  }
}

run "template_defaults_leave_both_options_disabled" {
  command = plan

  variables {
    name        = "ordinary-repo"
    description = "Ordinary repository"
    visibility  = "public"
  }

  assert {
    condition = (
      github_repository.this.is_template == false &&
      length(github_repository.this.template) == 0
    )
    error_message = "Repositories must default to not being templates and omit a template source."
  }
}

run "template_options_configure_the_repository" {
  command = plan

  variables {
    name        = "templated-repo"
    description = "Repository created from a template"
    visibility  = "public"
    is_template = true
    template = {
      owner      = "template-owner"
      repository = "template-repo"
    }
  }

  assert {
    condition = (
      github_repository.this.is_template == true &&
      github_repository.this.template[0].owner == "template-owner" &&
      github_repository.this.template[0].repository == "template-repo" &&
      github_repository.this.template[0].include_all_branches == false
    )
    error_message = "Template creation must map its source and default include_all_branches to false."
  }
}

run "auto_init_false_creates_an_empty_repository" {
  command = plan

  variables {
    name        = "empty-repo"
    description = "Repository whose first push brings its history"
    visibility  = "public"
    auto_init   = false
  }

  assert {
    condition     = github_repository.this.auto_init == false
    error_message = "auto_init = false must create the repository without a first commit."
  }
}

run "template_can_include_all_branches" {
  command = plan

  variables {
    name        = "templated-repo-all-branches"
    description = "Repository created from every template branch"
    visibility  = "public"
    template = {
      owner                = "template-owner"
      repository           = "template-repo"
      include_all_branches = true
    }
  }

  assert {
    condition     = github_repository.this.template[0].include_all_branches == true
    error_message = "include_all_branches must be passed to the GitHub template block."
  }
}

run "template_source_requires_trimmed_nonempty_names" {
  command = plan

  variables {
    name        = "invalid-template-source"
    description = "Invalid template source"
    visibility  = "public"
    template = {
      owner      = "template-owner "
      repository = "template-repo"
    }
  }

  expect_failures = [var.template]
}

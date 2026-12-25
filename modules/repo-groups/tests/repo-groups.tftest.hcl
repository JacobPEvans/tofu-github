run "a_repository_gets_the_topics_of_its_group_beside_its_own" {
  command = plan

  variables {
    repositories = {
      example-films     = { topics = ["ansible", "media", "group-business"], group = "media", needed = true }
      ".github"         = { needed = true }
      example-mixed     = { group = "none", needed = true }
      ansible-smarthome = { topics = ["smart-home"] }
      ansible-films     = { topics = ["ansible"] }
    }
  }

  assert {
    condition = output.topics == {
      example-films     = tolist(["ansible", "media", "group-media", "media-server"])
      ".github"         = tolist(["group-cicd", "cicd", "ci-cd", "devops"])
      example-mixed     = tolist([])
      ansible-smarthome = tolist(["smart-home", "group-smarthome", "smarthome", "home-automation"])
      ansible-films     = tolist(["ansible"])
    }
    error_message = "A named group and a group in the repository name add their topics once and leave one group topic; without a group nothing changes."
  }
}

run "an_unknown_group_is_refused" {
  command = plan

  variables {
    repositories = { example-films = { group = "movies" } }
  }

  expect_failures = [output.topics]
}

run "a_missing_group_is_refused_where_one_is_needed" {
  command = plan

  variables {
    repositories = { example-films = { needed = true } }
  }

  expect_failures = [output.topics]
}

run "a_repository_gets_the_topics_of_its_group_beside_its_own" {
  command = plan

  variables {
    repositories = {
      example-films     = { topics = ["ansible", "media"], group = "media" }
      ansible-smarthome = { topics = ["smart-home"] }
      ansible-films     = { topics = ["ansible"] }
    }
  }

  assert {
    condition = output.topics == {
      example-films     = tolist(["ansible", "media", "media-server"])
      ansible-smarthome = tolist(["smart-home", "smarthome", "home-automation"])
      ansible-films     = tolist(["ansible"])
    }
    error_message = "A named group and a group in the repository name add their topics once; without a group nothing changes."
  }
}

run "an_unknown_group_is_refused" {
  command = plan

  variables {
    repositories = { example-films = { group = "movies" } }
  }

  expect_failures = [output.topics]
}

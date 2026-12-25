output "topics" {
  description = "Topics of each repository, its group's topics included, keyed by repository name."
  value = {
    for name, repo in var.repositories : name => distinct(concat(
      [for topic in repo.topics : topic if !startswith(topic, "group-")],
      local.groups[name] == null ? [] : concat(["group-${local.groups[name]}"], lookup(local.group_topics, local.groups[name], [])),
    ))
  }

  precondition {
    condition     = toset(keys(local.group_topics)) == toset(module.names.names)
    error_message = "topics.yml must name exactly the groups of homelab-contracts."
  }

  precondition {
    condition = alltrue([
      for group in values(local.groups) : group == null || try(contains(module.names.names, group), false)
    ])
    error_message = "Unknown group for: ${join(", ", [for name, group in local.groups : name if group != null && !try(contains(module.names.names, group), false)])}."
  }

  precondition {
    condition     = alltrue([for name, repo in var.repositories : !repo.needed || local.named_groups[name] != null])
    error_message = "No group for: ${join(", ", [for name, repo in var.repositories : name if repo.needed && local.named_groups[name] == null])}. Name it in groups.yml."
  }
}

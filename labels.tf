# The org-wide label set, applied to every unarchived repo.
#
# The single definition is the central label file named in config/central.yml
# (data.github_repository_file.labels), shared by every org. Repos are enumerated at plan time
# (data.github_repositories.org), so no repo name is written here and a
# new repo is covered on the next apply.
#
# One github_issue_labels per repo, so a plan reads each repo's labels in one
# list call instead of one call per label. The resource is authoritative, so a
# repo's set is the canonical labels plus every label the repo already carries
# that is not canonical, kept with its current color and description.
locals {
  labels          = yamldecode(data.github_repository_file.labels.content)
  canonical_names = toset([for l in local.labels : lower(l.name)])
}

# The labels each repo already carries, read at plan time. A repository named
# in var.unmanaged_repositories is not read and gets no label resource.
data "github_issue_labels" "existing" {
  for_each = setsubtract(data.github_repositories.org.names, var.unmanaged_repositories)

  repository = each.key
}

resource "github_issue_labels" "org" {
  for_each = data.github_issue_labels.existing

  repository = each.key

  dynamic "label" {
    for_each = concat(
      local.labels,
      [for l in each.value.labels : l if !contains(local.canonical_names, lower(l.name))],
    )
    content {
      name        = label.value.name
      color       = label.value.color
      description = label.value.description
    }
  }

  # A repo that leaves the set keeps its labels.
  lifecycle {
    destroy = false
  }
}

# Per-label state from github_issue_label.org leaves state without deleting
# any live label; github_issue_labels.org adopts the same labels by import.
removed {
  from = github_issue_label.org

  lifecycle {
    destroy = false
  }
}

# Import id is the repository name. Only a repo that already carries labels has
# anything to adopt; an import whose target is already in state is a no-op.
import {
  for_each = { for repo, d in data.github_issue_labels.existing : repo => d if length(d.labels) > 0 }

  to = github_issue_labels.org[each.key]
  id = each.key
}

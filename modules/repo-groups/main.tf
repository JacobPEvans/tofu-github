terraform {
  required_version = ">= 1.12"
}

# The one list of group names.
module "names" {
  # Pinned to the v5.112.4 commit.
  source = "git::https://github.com/jpe-ansible/homelab-contracts.git//tofu/modules/groups?ref=15b9ed79ba40ccbcee1243793b72dfbc3cb3925d"
  guests = {}
}

locals {
  group_topics = yamldecode(file("${path.module}/topics.yml"))

  # Every organization has these, and each belongs to the same group everywhere.
  group_by_name = {
    ".agents"         = "agents"
    ".github"         = "cicd"
    ".github-private" = "cicd"
    "agent-skills"    = "agents"
  }

  # A repository named ansible-<group> or tf-<group> belongs to that group by its name.
  named_groups = {
    for name, repo in var.repositories : name => repo.group != null ? repo.group : try(
      local.group_by_name[name],
      regex("^(?:ansible|tf)-(${join("|", module.names.names)})$", name)[0],
      null,
    )
  }

  # `none` states that a repository has no group on purpose.
  groups = { for name, group in local.named_groups : name => group == "none" ? null : group }
}

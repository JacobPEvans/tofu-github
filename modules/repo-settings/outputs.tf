output "full_name" {
  description = "owner/name of the managed repo, from the provider-resolved live value."
  value       = github_repository.this.full_name
}

output "repo_id" {
  description = "Provider-assigned numeric id of the managed repo."
  value       = github_repository.this.repo_id
}

output "node_id" {
  description = "Provider-assigned GraphQL node id of the managed repo."
  value       = github_repository.this.node_id
}

output "homepage_url" {
  description = "Homepage URL of the managed repo, as the provider reads it back."
  value       = github_repository.this.homepage_url
}

output "pages_build_type" {
  description = "The managed GitHub Pages build type, or null when Pages is unmanaged."
  value       = one(github_repository_pages.this[*].build_type)
}

output "actions_access_level" {
  description = "The managed GitHub Actions access level, or null when the live setting is unmanaged."
  value       = one(github_actions_repository_access_level.this[*].access_level)
}

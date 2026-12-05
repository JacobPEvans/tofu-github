output "names" {
  description = "Names of the enterprise runner groups."
  value       = keys(github_enterprise_actions_runner_group.this)
}

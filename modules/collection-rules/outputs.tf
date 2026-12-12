output "target_repositories" {
  description = "Managed repository names selected by the collection prefix after exclusions."
  value       = local.target_repositories
}

output "main_pull_request" {
  description = "The REST API pull-request ruleset payload for main."
  value       = jsondecode(restapi_object.main_pull_request.data)
}

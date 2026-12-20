provider "vault" {
  skip_child_token = true
}

# Mint a short-lived installation token with only the permissions needed to
# create Cribl pack repositories. The token remains ephemeral and out of state.
ephemeral "vault_generic_endpoint" "github_token" {
  path         = "github-admin/token/jpe-cribl-pack-repo-create"
  data_json    = jsonencode({})
  write_fields = ["token"]
}

provider "restapi" {
  uri                  = "https://api.github.com"
  write_returns_object = true

  headers = {
    Authorization          = "Bearer ${ephemeral.vault_generic_endpoint.github_token.write_data["token"]}"
    Accept                 = "application/vnd.github+json"
    "X-GitHub-Api-Version" = "2022-11-28"
  }
}

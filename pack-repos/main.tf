resource "restapi_object" "pack_repo" {
  for_each = toset(var.pack_repo_names)

  path          = "/repos/jpe-cribl/${each.value}"
  read_path     = "/repos/jpe-cribl/${each.value}"
  create_path   = "/repos/jpe-cribl/cc-stream-pack-template/generate"
  create_method = "POST"
  id_attribute  = "id"

  data = jsonencode({
    owner                = "jpe-cribl"
    name                 = each.value
    private              = false
    include_all_branches = false
  })

  lifecycle {
    prevent_destroy = true
    ignore_changes  = all
  }
}

# Dependency graph on every repository in the org, through the enterprise code
# security configuration that turns on only free features (dependency graph,
# Dependabot alerts and security updates) and leaves every other setting
# unmanaged.
#
# The github provider has no resource for code security configurations, so the
# attach and default calls go through restapi, the way code_scanning.tf manages
# default setup. Both endpoints answer without a usable object body, so they use
# the no_body provider and read back the configuration itself.
#
# Attaching with scope "all" covers every repository, including ones that moved
# in from another org; the default covers repositories created later. Leaving
# the set never detaches anything: destroy is a read.

locals {
  code_security_configuration_path = "/orgs/${local.org}/code-security/configurations/${var.code_security_configuration_id}"
}

resource "restapi_object" "code_security_attach" {
  count    = var.code_security_configuration_id > 0 ? 1 : 0
  provider = restapi.no_body

  path          = local.code_security_configuration_path
  object_id     = tostring(var.code_security_configuration_id)
  create_path   = "${local.code_security_configuration_path}/attach"
  create_method = "POST"
  update_path   = "${local.code_security_configuration_path}/attach"
  update_method = "POST"
  read_path     = local.code_security_configuration_path

  destroy_method = "GET"
  destroy_path   = local.code_security_configuration_path

  # The read returns the configuration, not the attach request.
  ignore_all_server_changes = true

  data = jsonencode({
    scope = "all"
  })
}

resource "restapi_object" "code_security_default" {
  count    = var.code_security_configuration_id > 0 ? 1 : 0
  provider = restapi.no_body

  path          = local.code_security_configuration_path
  object_id     = tostring(var.code_security_configuration_id)
  create_path   = "${local.code_security_configuration_path}/defaults"
  create_method = "PUT"
  update_path   = "${local.code_security_configuration_path}/defaults"
  update_method = "PUT"
  read_path     = local.code_security_configuration_path

  destroy_method = "GET"
  destroy_path   = local.code_security_configuration_path

  # The read returns the configuration, not the defaults request.
  ignore_all_server_changes = true

  data = jsonencode({
    default_for_new_repos = "all"
  })
}

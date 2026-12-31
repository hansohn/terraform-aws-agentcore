module "wrapper" {
  source = "../../modules/identity"

  for_each = var.items

  api_key_credential_providers = try(each.value.api_key_credential_providers, var.defaults.api_key_credential_providers, {})
  create                       = try(each.value.create, var.defaults.create, true)
  oauth2_credential_providers  = try(each.value.oauth2_credential_providers, var.defaults.oauth2_credential_providers, {})
  region                       = try(each.value.region, var.defaults.region, null)
  tags                         = try(each.value.tags, var.defaults.tags, {})
  workload_identities          = try(each.value.workload_identities, var.defaults.workload_identities, {})
}

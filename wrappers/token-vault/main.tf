module "wrapper" {
  source = "../../modules/token-vault"

  for_each = var.items

  create      = try(each.value.create, var.defaults.create, true)
  kms_key_arn = try(each.value.kms_key_arn, var.defaults.kms_key_arn, null)
  region      = try(each.value.region, var.defaults.region, null)
}

module "wrapper" {
  source = "../../modules/policy"

  for_each = var.items

  create               = try(each.value.create, var.defaults.create, true)
  create_policy_engine = try(each.value.create_policy_engine, var.defaults.create_policy_engine, true)
  description          = try(each.value.description, var.defaults.description, null)
  encryption_key_arn   = try(each.value.encryption_key_arn, var.defaults.encryption_key_arn, null)
  name                 = try(each.value.name, var.defaults.name, "")
  policies             = try(each.value.policies, var.defaults.policies, {})
  policy_engine_id     = try(each.value.policy_engine_id, var.defaults.policy_engine_id, null)
  region               = try(each.value.region, var.defaults.region, null)
  tags                 = try(each.value.tags, var.defaults.tags, {})
  timeouts             = try(each.value.timeouts, var.defaults.timeouts, null)
}

module "wrapper" {
  source = "../../modules/memory"

  for_each = var.items

  create                           = try(each.value.create, var.defaults.create, true)
  create_iam_role                  = try(each.value.create_iam_role, var.defaults.create_iam_role, true)
  create_resource_policy           = try(each.value.create_resource_policy, var.defaults.create_resource_policy, false)
  description                      = try(each.value.description, var.defaults.description, null)
  encryption_key_arn               = try(each.value.encryption_key_arn, var.defaults.encryption_key_arn, null)
  event_expiry_duration            = try(each.value.event_expiry_duration, var.defaults.event_expiry_duration, 90)
  iam_role_arn                     = try(each.value.iam_role_arn, var.defaults.iam_role_arn, null)
  iam_role_description             = try(each.value.iam_role_description, var.defaults.iam_role_description, "Allows an Amazon Bedrock AgentCore memory to use its models and destinations")
  iam_role_kms_key_arns            = try(each.value.iam_role_kms_key_arns, var.defaults.iam_role_kms_key_arns, [])
  iam_role_model_arns              = try(each.value.iam_role_model_arns, var.defaults.iam_role_model_arns, [])
  iam_role_name                    = try(each.value.iam_role_name, var.defaults.iam_role_name, "agentcore-memory")
  iam_role_path                    = try(each.value.iam_role_path, var.defaults.iam_role_path, null)
  iam_role_permissions_boundary    = try(each.value.iam_role_permissions_boundary, var.defaults.iam_role_permissions_boundary, null)
  iam_role_tags                    = try(each.value.iam_role_tags, var.defaults.iam_role_tags, {})
  iam_role_use_name_prefix         = try(each.value.iam_role_use_name_prefix, var.defaults.iam_role_use_name_prefix, true)
  indexed_keys                     = try(each.value.indexed_keys, var.defaults.indexed_keys, {})
  name                             = try(each.value.name, var.defaults.name, "")
  region                           = try(each.value.region, var.defaults.region, null)
  resource_policy_statements       = try(each.value.resource_policy_statements, var.defaults.resource_policy_statements, {})
  source_iam_role_policy_documents = try(each.value.source_iam_role_policy_documents, var.defaults.source_iam_role_policy_documents, [])
  strategies                       = try(each.value.strategies, var.defaults.strategies, {})
  stream_delivery_resources        = try(each.value.stream_delivery_resources, var.defaults.stream_delivery_resources, null)
  tags                             = try(each.value.tags, var.defaults.tags, {})
  timeouts                         = try(each.value.timeouts, var.defaults.timeouts, null)
}

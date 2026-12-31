module "wrapper" {
  source = "../../modules/gateway"

  for_each = var.items

  authorizer_configuration         = try(each.value.authorizer_configuration, var.defaults.authorizer_configuration, null)
  authorizer_type                  = try(each.value.authorizer_type, var.defaults.authorizer_type, "AWS_IAM")
  create                           = try(each.value.create, var.defaults.create, true)
  create_iam_role                  = try(each.value.create_iam_role, var.defaults.create_iam_role, true)
  create_resource_policy           = try(each.value.create_resource_policy, var.defaults.create_resource_policy, false)
  description                      = try(each.value.description, var.defaults.description, null)
  exception_level                  = try(each.value.exception_level, var.defaults.exception_level, null)
  iam_role_arn                     = try(each.value.iam_role_arn, var.defaults.iam_role_arn, null)
  iam_role_description             = try(each.value.iam_role_description, var.defaults.iam_role_description, "Allows an Amazon Bedrock AgentCore gateway to call its targets")
  iam_role_name                    = try(each.value.iam_role_name, var.defaults.iam_role_name, "agentcore-gateway")
  iam_role_path                    = try(each.value.iam_role_path, var.defaults.iam_role_path, null)
  iam_role_permissions_boundary    = try(each.value.iam_role_permissions_boundary, var.defaults.iam_role_permissions_boundary, null)
  iam_role_tags                    = try(each.value.iam_role_tags, var.defaults.iam_role_tags, {})
  iam_role_use_name_prefix         = try(each.value.iam_role_use_name_prefix, var.defaults.iam_role_use_name_prefix, true)
  interceptor_configuration        = try(each.value.interceptor_configuration, var.defaults.interceptor_configuration, [])
  kms_key_arn                      = try(each.value.kms_key_arn, var.defaults.kms_key_arn, null)
  name                             = try(each.value.name, var.defaults.name, "")
  policy_engine_configuration      = try(each.value.policy_engine_configuration, var.defaults.policy_engine_configuration, null)
  protocol_configuration           = try(each.value.protocol_configuration, var.defaults.protocol_configuration, null)
  protocol_type                    = try(each.value.protocol_type, var.defaults.protocol_type, "MCP")
  region                           = try(each.value.region, var.defaults.region, null)
  resource_policy_statements       = try(each.value.resource_policy_statements, var.defaults.resource_policy_statements, {})
  rules                            = try(each.value.rules, var.defaults.rules, {})
  source_iam_role_policy_documents = try(each.value.source_iam_role_policy_documents, var.defaults.source_iam_role_policy_documents, [])
  tags                             = try(each.value.tags, var.defaults.tags, {})
  targets                          = try(each.value.targets, var.defaults.targets, {})
  timeouts                         = try(each.value.timeouts, var.defaults.timeouts, null)
}

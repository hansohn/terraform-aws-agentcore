module "wrapper" {
  source = "../../modules/runtime"

  for_each = var.items

  authorizer_configuration      = try(each.value.authorizer_configuration, var.defaults.authorizer_configuration, null)
  code_configuration            = try(each.value.code_configuration, var.defaults.code_configuration, null)
  container_configuration       = try(each.value.container_configuration, var.defaults.container_configuration, null)
  create                        = try(each.value.create, var.defaults.create, true)
  create_iam_role               = try(each.value.create_iam_role, var.defaults.create_iam_role, true)
  create_resource_policy        = try(each.value.create_resource_policy, var.defaults.create_resource_policy, false)
  description                   = try(each.value.description, var.defaults.description, null)
  endpoints                     = try(each.value.endpoints, var.defaults.endpoints, {})
  environment_variables         = try(each.value.environment_variables, var.defaults.environment_variables, null)
  filesystem_configuration      = try(each.value.filesystem_configuration, var.defaults.filesystem_configuration, [])
  iam_role_arn                  = try(each.value.iam_role_arn, var.defaults.iam_role_arn, null)
  iam_role_description          = try(each.value.iam_role_description, var.defaults.iam_role_description, "Allows an Amazon Bedrock AgentCore runtime to run an agent")
  iam_role_model_arns           = try(each.value.iam_role_model_arns, var.defaults.iam_role_model_arns, [])
  iam_role_name                 = try(each.value.iam_role_name, var.defaults.iam_role_name, "agentcore-runtime")
  iam_role_path                 = try(each.value.iam_role_path, var.defaults.iam_role_path, null)
  iam_role_permissions_boundary = try(each.value.iam_role_permissions_boundary, var.defaults.iam_role_permissions_boundary, null)
  iam_role_tags                 = try(each.value.iam_role_tags, var.defaults.iam_role_tags, {})
  iam_role_use_name_prefix      = try(each.value.iam_role_use_name_prefix, var.defaults.iam_role_use_name_prefix, true)
  iam_role_workload_access_token_actions = try(each.value.iam_role_workload_access_token_actions, var.defaults.iam_role_workload_access_token_actions, [
    "bedrock-agentcore:GetWorkloadAccessToken",
    "bedrock-agentcore:GetWorkloadAccessTokenForJWT",
  ])
  lifecycle_configuration          = try(each.value.lifecycle_configuration, var.defaults.lifecycle_configuration, null)
  name                             = try(each.value.name, var.defaults.name, "")
  network_configuration            = try(each.value.network_configuration, var.defaults.network_configuration, {})
  platform_version                 = try(each.value.platform_version, var.defaults.platform_version, null)
  protocol_configuration           = try(each.value.protocol_configuration, var.defaults.protocol_configuration, null)
  region                           = try(each.value.region, var.defaults.region, null)
  request_header_allowlist         = try(each.value.request_header_allowlist, var.defaults.request_header_allowlist, [])
  resource_policy_statements       = try(each.value.resource_policy_statements, var.defaults.resource_policy_statements, {})
  source_iam_role_policy_documents = try(each.value.source_iam_role_policy_documents, var.defaults.source_iam_role_policy_documents, [])
  tags                             = try(each.value.tags, var.defaults.tags, {})
  timeouts                         = try(each.value.timeouts, var.defaults.timeouts, null)
}

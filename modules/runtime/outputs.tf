################################################################################
# Agent Runtime
################################################################################

output "agent_runtime_id" {
  description = "ID of the agent runtime"
  value       = try(aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_id, null)
}

output "agent_runtime_arn" {
  description = "ARN of the agent runtime"
  value       = try(aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_arn, null)
}

output "agent_runtime_version" {
  description = "Latest version of the agent runtime"
  value       = try(aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_version, null)
}

output "workload_identity_arn" {
  description = "ARN of the workload identity that AWS creates for the agent runtime"
  value       = try(aws_bedrockagentcore_agent_runtime.this[0].workload_identity_details[0].workload_identity_arn, null)
}

output "invocation_url" {
  description = "HTTPS URL that invokes the `DEFAULT` endpoint. Add `?qualifier=<name>` to invoke a different endpoint"
  value       = try("https://bedrock-agentcore.${local.region}.${local.dns_suffix}/runtimes/${urlencode(aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_arn)}/invocations", null)
}

output "log_group_name" {
  description = "Name of the CloudWatch log group that AWS creates for the `DEFAULT` endpoint. The module does not manage it"
  value       = try("${local.log_group_prefix}/${aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_id}-DEFAULT", null)
}

################################################################################
# Agent Runtime Endpoint
################################################################################

output "endpoints" {
  description = "Map of endpoint keys to the `name`, `arn`, `agent_runtime_version` and `log_group_name` of each endpoint"
  value = {
    for k, v in aws_bedrockagentcore_agent_runtime_endpoint.this : k => {
      name                  = v.name
      arn                   = v.agent_runtime_endpoint_arn
      agent_runtime_version = v.agent_runtime_version
      log_group_name        = "${local.log_group_prefix}/${v.agent_runtime_id}-${v.name}"
    }
  }
}

################################################################################
# IAM Role
################################################################################

output "iam_role_name" {
  description = "Name of the IAM role that the agent runs with"
  value       = try(aws_iam_role.this[0].name, null)
}

output "iam_role_arn" {
  description = "ARN of the IAM role that the agent runs with"
  value       = local.create_iam_role ? try(aws_iam_role.this[0].arn, null) : (var.create ? var.iam_role_arn : null)
}

output "iam_role_unique_id" {
  description = "Stable and unique string identifying the IAM role"
  value       = try(aws_iam_role.this[0].unique_id, null)
}

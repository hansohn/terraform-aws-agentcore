################################################################################
# Harness
################################################################################

output "harness_id" {
  description = "ID of the harness"
  value       = try(aws_bedrockagentcore_harness.this[0].harness_id, null)
}

output "harness_arn" {
  description = "ARN of the harness. Use it to invoke the agent"
  value       = try(aws_bedrockagentcore_harness.this[0].arn, null)
}

output "agent_runtime_id" {
  description = "ID of the agent runtime that AWS creates for the harness"
  value       = try(aws_bedrockagentcore_harness.this[0].environment_actual[0].agentcore_runtime_environment[0].agent_runtime_id, null)
}

output "agent_runtime_arn" {
  description = "ARN of the agent runtime that AWS creates for the harness"
  value       = try(aws_bedrockagentcore_harness.this[0].environment_actual[0].agentcore_runtime_environment[0].agent_runtime_arn, null)
}

output "memory_arn" {
  description = "ARN of the memory that the harness uses: the managed memory or your own"
  value = try(
    aws_bedrockagentcore_harness.this[0].memory_actual[0].managed_memory_configuration[0].arn,
    aws_bedrockagentcore_harness.this[0].memory_actual[0].agentcore_memory_configuration[0].arn,
    null
  )
}

output "log_group_name" {
  description = "Name of the CloudWatch log group that AWS creates for the harness. The module does not manage it"
  value       = try("${local.log_group_prefix}/${aws_bedrockagentcore_harness.this[0].environment_actual[0].agentcore_runtime_environment[0].agent_runtime_id}-DEFAULT", null)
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

################################################################################
# Memory
################################################################################

output "memory_id" {
  description = "ID of the memory"
  value       = try(aws_bedrockagentcore_memory.this[0].id, null)
}

output "memory_arn" {
  description = "ARN of the memory"
  value       = try(aws_bedrockagentcore_memory.this[0].arn, null)
}

################################################################################
# Memory Strategy
################################################################################

output "strategies" {
  description = "A map of the strategies, with the ID, name and namespace templates of each"
  value = {
    for k, v in aws_bedrockagentcore_memory_strategy.this : k => {
      id                  = v.memory_strategy_id
      name                = v.name
      namespace_templates = v.namespace_templates
    }
  }
}

################################################################################
# IAM Role
################################################################################

output "iam_role_name" {
  description = "Name of the IAM role that the memory uses"
  value       = try(aws_iam_role.this[0].name, null)
}

output "iam_role_arn" {
  description = "ARN of the IAM role that the memory uses"
  value       = local.create_iam_role ? try(aws_iam_role.this[0].arn, null) : (var.create ? var.iam_role_arn : null)
}

output "iam_role_unique_id" {
  description = "Stable and unique string identifying the IAM role"
  value       = try(aws_iam_role.this[0].unique_id, null)
}

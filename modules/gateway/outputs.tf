################################################################################
# Gateway
################################################################################

output "gateway_id" {
  description = "ID of the gateway"
  value       = try(aws_bedrockagentcore_gateway.this[0].gateway_id, null)
}

output "gateway_arn" {
  description = "ARN of the gateway. A caller needs `bedrock-agentcore:InvokeGateway` on it when `authorizer_type` is `AWS_IAM`"
  value       = try(aws_bedrockagentcore_gateway.this[0].gateway_arn, null)
}

output "gateway_url" {
  description = "URL of the gateway. For an MCP gateway, give it to the MCP client"
  value       = try(aws_bedrockagentcore_gateway.this[0].gateway_url, null)
}

output "workload_identity_arn" {
  description = "ARN of the workload identity that AWS creates for the gateway"
  value       = try(aws_bedrockagentcore_gateway.this[0].workload_identity_details[0].workload_identity_arn, null)
}

################################################################################
# Gateway Target
################################################################################

output "targets" {
  description = "A map of the targets, with the name and ID of each"
  value = {
    for k, v in aws_bedrockagentcore_gateway_target.this : k => {
      name      = v.name
      target_id = v.target_id
    }
  }
}

################################################################################
# Gateway Rule
################################################################################

output "rules" {
  description = "A map of the rules, with the ID of each"
  value       = { for k, v in aws_bedrockagentcore_gateway_rule.this : k => { rule_id = v.rule_id } }
}

################################################################################
# IAM Role
################################################################################

output "iam_role_name" {
  description = "Name of the IAM role that the gateway uses"
  value       = try(aws_iam_role.this[0].name, null)
}

output "iam_role_arn" {
  description = "ARN of the IAM role that the gateway uses"
  value       = local.create_iam_role ? try(aws_iam_role.this[0].arn, null) : (var.create ? var.iam_role_arn : null)
}

output "iam_role_unique_id" {
  description = "Stable and unique string identifying the IAM role"
  value       = try(aws_iam_role.this[0].unique_id, null)
}

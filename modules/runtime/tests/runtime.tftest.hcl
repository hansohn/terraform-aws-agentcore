mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  # The mocked provider cannot render policy JSON; give documents a valid body so
  # resources that consume them can be applied. Tests check the `statement` blocks.
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::123456789012:role/agentcore-runtime-1"
    }
  }

  mock_resource "aws_bedrockagentcore_agent_runtime" {
    defaults = {
      agent_runtime_arn     = "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/support-abcde12345"
      agent_runtime_id      = "support-abcde12345"
      agent_runtime_version = "1"
    }
  }

  mock_resource "aws_bedrockagentcore_agent_runtime_endpoint" {
    defaults = {
      agent_runtime_endpoint_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/support-abcde12345/runtime-endpoint/prod"
    }
  }
}

variables {
  name                    = "support"
  container_configuration = { container_uri = "210987654321.dkr.ecr.us-west-2.amazonaws.com/agents/support:v1" }
  tags = {
    Environment = "test"
  }
}

run "disabled" {
  command = plan

  variables {
    create                  = false
    name                    = ""
    container_configuration = null
    endpoints               = { prod = {} }
    create_resource_policy  = true
  }

  assert {
    condition     = length(aws_bedrockagentcore_agent_runtime.this) + length(aws_bedrockagentcore_agent_runtime_endpoint.this) + length(aws_bedrockagentcore_resource_policy.this) + length(aws_iam_role.this) + length(aws_iam_role_policy.this) == 0
    error_message = "No resources should be planned when create is false."
  }

  assert {
    condition     = output.agent_runtime_arn == null && output.invocation_url == null && output.log_group_name == null && output.iam_role_arn == null && length(output.endpoints) == 0
    error_message = "Outputs should be empty when create is false."
  }
}

run "container_defaults" {
  command = apply

  assert {
    condition     = aws_bedrockagentcore_agent_runtime.this[0].network_configuration[0].network_mode == "PUBLIC" && length(aws_bedrockagentcore_agent_runtime.this[0].authorizer_configuration) == 0
    error_message = "The default should be a public network with IAM authorization."
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime.this[0].role_arn == aws_iam_role.this[0].arn
    error_message = "The runtime should use the created role."
  }

  assert {
    condition     = output.invocation_url == "https://bedrock-agentcore.us-east-1.amazonaws.com/runtimes/arn%3Aaws%3Abedrock-agentcore%3Aus-east-1%3A123456789012%3Aruntime%2Fsupport-abcde12345/invocations"
    error_message = "The invocation URL should contain the encoded runtime ARN."
  }

  assert {
    condition     = output.log_group_name == "/aws/bedrock-agentcore/runtimes/support-abcde12345-DEFAULT"
    error_message = "The log group name should be the one that AWS creates."
  }
}

run "role_permissions" {
  command = apply

  assert {
    condition     = one([for s in data.aws_iam_policy_document.this[0].statement : one(s.resources) if s.sid == "AgentCorePullImage"]) == "arn:aws:ecr:us-west-2:210987654321:repository/agents/support"
    error_message = "The role should pull only the repository in container_uri, from its own account and Region."
  }

  assert {
    condition     = one([for s in data.aws_iam_policy_document.this[0].statement : one(s.resources) if s.sid == "AgentCoreLogStreams"]) == "arn:aws:logs:us-east-1:123456789012:log-group:/aws/bedrock-agentcore/runtimes/support-*:log-stream:*"
    error_message = "The role should write only to the log groups of this runtime."
  }

  assert {
    condition     = !contains(flatten([for s in data.aws_iam_policy_document.this[0].statement : s.actions]), "bedrock-agentcore:GetWorkloadAccessTokenForUserId")
    error_message = "The role should not get tokens for an unverified user ID by default."
  }

  assert {
    condition     = length([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCoreInvokeModels"]) == 0
    error_message = "The role should not invoke models that are not listed."
  }

  assert {
    condition = (
      toset(flatten([for c in data.aws_iam_policy_document.assume_role[0].statement[0].condition : c.values])) ==
      toset(["123456789012", "arn:aws:bedrock-agentcore:us-east-1:123456789012:*"])
    )
    error_message = "The trust policy should be limited to this account and Region."
  }
}

run "role_models" {
  command = apply

  variables {
    iam_role_model_arns                    = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-micro-v1:0"]
    iam_role_workload_access_token_actions = []
  }

  assert {
    condition     = one([for s in data.aws_iam_policy_document.this[0].statement : one(s.resources) if s.sid == "AgentCoreInvokeModels"]) == "arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-micro-v1:0"
    error_message = "The role should invoke only the listed models."
  }

  assert {
    condition     = length([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCoreWorkloadAccessToken"]) == 0
    error_message = "An empty action list should remove the workload token statement."
  }
}

run "code" {
  command = apply

  variables {
    container_configuration = null
    code_configuration = {
      entry_point = ["main.py"]
      runtime     = "PYTHON_3_13"
      s3          = { bucket = "code", prefix = "agent.zip", version_id = "abc" }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_artifact[0].code_configuration[0].code[0].s3[0].version_id == "abc"
    error_message = "The runtime should use the version of the ZIP file."
  }

  assert {
    condition     = length([for s in data.aws_iam_policy_document.this[0].statement : s if contains(["AgentCorePullImage", "AgentCoreRegistryToken"], s.sid)]) == 0
    error_message = "An agent that runs from a ZIP file should not get ECR permissions."
  }
}

run "lifecycle_short_max_lifetime" {
  command = apply

  variables {
    lifecycle_configuration = { max_lifetime = 600 }
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime.this[0].lifecycle_configuration[0].idle_runtime_session_timeout == 600 && aws_bedrockagentcore_agent_runtime.this[0].lifecycle_configuration[0].max_lifetime == 600
    error_message = "The idle timeout should be set, and not exceed the maximum lifetime."
  }
}

run "lifecycle_idle_only" {
  command = apply

  variables {
    lifecycle_configuration = { idle_runtime_session_timeout = 300 }
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime.this[0].lifecycle_configuration[0].idle_runtime_session_timeout == 300 && aws_bedrockagentcore_agent_runtime.this[0].lifecycle_configuration[0].max_lifetime == 28800
    error_message = "The maximum lifetime should always be set."
  }
}

run "vpc_mounts" {
  command = apply

  variables {
    network_configuration = {
      network_mode        = "VPC"
      network_mode_config = { security_groups = ["sg-1"], subnets = ["subnet-1", "subnet-2"] }
    }
    filesystem_configuration = [
      { session_storage = { mount_path = "/mnt/session" } },
      { s3_files_access_point = { access_point_arn = "arn:aws:s3files:us-east-1:123456789012:file-system/fs-1/access-point/fsap-1", mount_path = "/mnt/s3", read_only = true } },
      { efs_access_point = { access_point_arn = "arn:aws:elasticfilesystem:us-east-1:123456789012:access-point/fsap-2", file_system_arn = "arn:aws:elasticfilesystem:us-east-1:123456789012:file-system/fs-2", mount_path = "/mnt/efs" } },
    ]
  }

  assert {
    condition     = length(aws_bedrockagentcore_agent_runtime.this[0].filesystem_configuration) == 3 && length(aws_bedrockagentcore_agent_runtime.this[0].network_configuration[0].network_mode_config[0].subnets) == 2
    error_message = "The runtime should have three mounts and two subnets."
  }

  assert {
    condition = anytrue([
      for s in data.aws_iam_policy_document.this[0].statement :
      toset(s.actions) == toset(["s3files:ClientMount"]) && toset(s.resources) == toset(["arn:aws:s3files:us-east-1:123456789012:file-system/fs-1"])
    ])
    error_message = "A read-only S3 Files mount should not get write access."
  }

  assert {
    condition     = contains(flatten([for s in data.aws_iam_policy_document.this[0].statement : s.actions]), "elasticfilesystem:ClientWrite")
    error_message = "An EFS mount should be writable by default."
  }

  assert {
    condition     = length([for a in flatten([for s in data.aws_iam_policy_document.this[0].statement : s.actions]) : a if endswith(a, ":CreateMountSession")]) == 0
    error_message = "A runtime in a VPC should not get the regional endpoint permissions."
  }
}

run "public_mount" {
  command = apply

  variables {
    platform_version = "V2"
    filesystem_configuration = [
      { s3_files_access_point = { access_point_arn = "arn:aws:s3files:us-east-1:123456789012:file-system/fs-1/access-point/fsap-1", mount_path = "/mnt/s3", read_only = true } },
    ]
  }

  assert {
    condition = anytrue([
      for s in data.aws_iam_policy_document.this[0].statement :
      toset(s.actions) == toset(["s3files:CreateMountSession", "s3files-endpoint:ClientMount"])
    ])
    error_message = "A read-only mount from a public network should get only the read permissions of the endpoint."
  }
}

run "jwt" {
  command = apply

  variables {
    request_header_allowlist = ["Authorization"]
    authorizer_configuration = {
      custom_jwt_authorizer = {
        discovery_url                  = "https://idp.example.com/.well-known/openid-configuration"
        allowed_clients                = ["client-1"]
        allowed_workload_configuration = { hosting_environments = ["arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-1"] }
        custom_claims = [
          { inbound_token_claim_name = "groups", inbound_token_claim_value_type = "STRING_ARRAY", claim_match_operator = "CONTAINS_ANY", match_value_string_list = ["admins"] },
        ]
        private_endpoint = { self_managed_lattice_resource = { resource_configuration_identifier = "rcfg-1" } }
        private_endpoint_overrides = {
          "keys.example.com" = { managed_vpc_resource = { subnet_ids = ["subnet-1"], vpc_identifier = "vpc-1" } }
        }
      }
    }
  }

  assert {
    condition     = one(aws_bedrockagentcore_agent_runtime.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].custom_claim).authorizing_claim_match_value[0].claim_match_operator == "CONTAINS_ANY"
    error_message = "The custom claim should be sent."
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].private_endpoint_overrides[0].private_endpoint[0].managed_vpc_resource[0].endpoint_ip_address_type == "IPV4"
    error_message = "The private endpoint override should be sent."
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].allowed_workload_configuration[0].hosting_environment[0].arn == "arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-1"
    error_message = "The allowed gateway should be sent."
  }
}

run "endpoints_and_resource_policy" {
  command = apply

  variables {
    endpoints = {
      prod = { agent_runtime_version = "3", tags = { Stage = "prod" } }
      beta = { name = "preview" }
    }
    create_resource_policy = true
    resource_policy_statements = {
      Partner = { principals = [{ type = "AWS", identifiers = ["arn:aws:iam::210987654321:root"] }] }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_agent_runtime_endpoint.this["prod"].agent_runtime_version == "3" && aws_bedrockagentcore_agent_runtime_endpoint.this["prod"].tags["Environment"] == "test" && aws_bedrockagentcore_agent_runtime_endpoint.this["prod"].tags["Stage"] == "prod"
    error_message = "The endpoint should have its own version and tags."
  }

  assert {
    condition     = output.endpoints["beta"].name == "preview" && output.endpoints["beta"].log_group_name == "/aws/bedrock-agentcore/runtimes/support-abcde12345-preview"
    error_message = "The name should override the key."
  }

  assert {
    condition     = toset(keys(aws_bedrockagentcore_resource_policy.this)) == toset(["runtime", "endpoint/prod", "endpoint/beta"])
    error_message = "The runtime and each endpoint need a policy for cross-account calls."
  }

  assert {
    condition     = one(data.aws_iam_policy_document.resource_policy["runtime"].statement[0].resources) == "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/support-abcde12345" && data.aws_iam_policy_document.resource_policy["runtime"].statement[0].sid == "Partner"
    error_message = "Each policy should apply to its own resource."
  }
}

run "resource_policy_deny" {
  command = apply

  variables {
    create_resource_policy = true
    resource_policy_statements = {
      DenyOthers = {
        effect     = "Deny"
        principals = [{ type = "*", identifiers = ["*"] }]
        condition  = [{ test = "ArnNotEquals", variable = "aws:PrincipalArn", values = ["arn:aws:iam::123456789012:role/gateway"] }]
      }
    }
  }

  assert {
    condition = (
      data.aws_iam_policy_document.resource_policy["runtime"].statement[0].effect == "Deny" &&
      one(data.aws_iam_policy_document.resource_policy["runtime"].statement[0].principals).type == "*" &&
      one(data.aws_iam_policy_document.resource_policy["runtime"].statement[0].condition).variable == "aws:PrincipalArn"
    )
    error_message = "The statement should keep its effect, principals and condition."
  }
}

run "writable_public_efs_mount" {
  command = apply

  variables {
    filesystem_configuration = [
      { efs_access_point = { access_point_arn = "arn:aws:elasticfilesystem:us-east-1:123456789012:access-point/fsap-2", file_system_arn = "arn:aws:elasticfilesystem:us-east-1:123456789012:file-system/fs-2", mount_path = "/mnt/efs" } },
    ]
  }

  assert {
    condition = anytrue([
      for s in data.aws_iam_policy_document.this[0].statement :
      toset(s.actions) == toset(["elasticfilesystem:CreateMountSession", "elasticfilesystem-endpoint:ClientMount", "elasticfilesystem-endpoint:ClientWrite"])
    ])
    error_message = "A writable mount from a public network should get the write permission of the endpoint."
  }
}

run "jwt_audience_only" {
  command = plan
  variables {
    authorizer_configuration = { custom_jwt_authorizer = { discovery_url = "https://idp.example.com/.well-known/openid-configuration", allowed_audience = ["agent"] } }
  }
}

run "jwt_scopes_only" {
  command = plan
  variables {
    authorizer_configuration = { custom_jwt_authorizer = { discovery_url = "https://idp.example.com/.well-known/openid-configuration", allowed_scopes = ["invoke"] } }
  }
}

run "null_lists" {
  command = apply

  variables {
    iam_role_model_arns                    = null
    iam_role_workload_access_token_actions = null
  }

  assert {
    condition     = length([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCoreInvokeModels"]) == 0
    error_message = "A null list should use the default."
  }
}

run "existing_role" {
  command = apply

  variables {
    create_iam_role = false
    iam_role_arn    = "arn:aws:iam::123456789012:role/existing"
  }

  assert {
    condition     = length(aws_iam_role.this) == 0 && aws_bedrockagentcore_agent_runtime.this[0].role_arn == "arn:aws:iam::123456789012:role/existing" && output.iam_role_arn == "arn:aws:iam::123456789012:role/existing"
    error_message = "The runtime should use the role that is passed in."
  }
}

# Values from resources in the same apply are unknown at plan time.
run "unknown_values" {
  command = plan

  module {
    source = "./tests/fixtures/unknown-values"
  }
}

################################################################################
# Validation
################################################################################

run "rejects_name_with_hyphen" {
  command = plan
  variables {
    name = "my-agent"
  }
  expect_failures = [var.name]
}

run "rejects_two_artifacts" {
  command = plan
  variables {
    code_configuration = { entry_point = ["main.py"], runtime = "PYTHON_3_13", s3 = { bucket = "code", prefix = "agent.zip" } }
  }
  expect_failures = [var.container_configuration]
}

run "rejects_no_artifact" {
  command = plan
  variables {
    container_configuration = null
  }
  expect_failures = [var.container_configuration]
}

run "rejects_public_image" {
  command = plan
  variables {
    container_configuration = { container_uri = "public.ecr.aws/example/agent:v1" }
  }
  expect_failures = [var.container_configuration]
}

run "rejects_vpc_without_subnets" {
  command = plan
  variables {
    network_configuration = { network_mode = "VPC" }
  }
  expect_failures = [var.network_configuration]
}

run "rejects_idle_above_max" {
  command = plan
  variables {
    lifecycle_configuration = { idle_runtime_session_timeout = 900, max_lifetime = 600 }
  }
  expect_failures = [var.lifecycle_configuration]
}

run "rejects_jwt_without_rules" {
  command = plan
  variables {
    authorizer_configuration = { custom_jwt_authorizer = { discovery_url = "https://idp.example.com/.well-known/openid-configuration" } }
  }
  expect_failures = [var.authorizer_configuration]
}

run "rejects_authorization_header_without_jwt" {
  command = plan
  variables {
    request_header_allowlist = ["authorization"]
  }
  expect_failures = [var.request_header_allowlist]
}

run "rejects_empty_mount" {
  command = plan
  variables {
    filesystem_configuration = [{}]
  }
  expect_failures = [var.filesystem_configuration]
}

run "rejects_public_mount_on_v1" {
  command = plan
  variables {
    platform_version = "V1"
    filesystem_configuration = [
      { s3_files_access_point = { access_point_arn = "arn:aws:s3files:us-east-1:123456789012:file-system/fs-1/access-point/fsap-1", mount_path = "/mnt/s3" } },
    ]
  }
  expect_failures = [var.filesystem_configuration]
}

run "rejects_default_endpoint" {
  command = plan
  variables {
    endpoints = { DEFAULT = {} }
  }
  expect_failures = [var.endpoints]
}

run "rejects_empty_resource_policy" {
  command = plan
  variables {
    create_resource_policy = true
  }
  expect_failures = [var.resource_policy_statements]
}

run "rejects_missing_role" {
  command = plan
  variables {
    create_iam_role = false
  }
  expect_failures = [var.iam_role_arn]
}

run "rejects_duplicate_endpoint_names" {
  command = plan
  variables {
    endpoints = { a = { name = "prod" }, b = { name = "prod" } }
  }
  expect_failures = [var.endpoints]
}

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
      arn = "arn:aws:iam::123456789012:role/agentcore-harness-1"
    }
  }

  mock_resource "aws_bedrockagentcore_harness" {
    defaults = {
      arn        = "arn:aws:bedrock-agentcore:us-east-1:123456789012:harness/support-abcde12345"
      harness_id = "support-abcde12345"
      environment_actual = [{
        agentcore_runtime_environment = [{
          agent_runtime_arn        = "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/harness_support-fghij67890"
          agent_runtime_id         = "harness_support-fghij67890"
          agent_runtime_name       = "harness_support"
          filesystem_configuration = []
          lifecycle_configuration  = []
          network_configuration    = []
        }]
      }]
      memory_actual = [{
        agentcore_memory_configuration = []
        disabled                       = []
        managed_memory_configuration = [{
          arn                   = "arn:aws:bedrock-agentcore:us-east-1:123456789012:memory/support-klmno12345"
          encryption_key_arn    = ""
          event_expiry_duration = 30
          strategies            = ["SEMANTIC", "SUMMARIZATION"]
        }]
      }]
    }
  }
}

variables {
  name          = "support"
  model         = { bedrock_model_config = { model_id = "us.amazon.nova-micro-v1:0" } }
  system_prompt = "You help customers."
  tags = {
    Environment = "test"
  }
}

run "disabled" {
  command = plan

  variables {
    create        = false
    name          = ""
    model         = null
    system_prompt = null
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this) + length(aws_iam_role.this) + length(aws_iam_role_policy.this) == 0
    error_message = "No resources should be planned when create is false."
  }

  assert {
    condition     = output.harness_arn == null && output.agent_runtime_arn == null && output.memory_arn == null && output.log_group_name == null && output.iam_role_arn == null
    error_message = "Outputs should be empty when create is false."
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].execution_role_arn == aws_iam_role.this[0].arn
    error_message = "The harness should use the created role."
  }

  assert {
    condition = (
      aws_bedrockagentcore_harness.this[0].environment[0].agentcore_runtime_environment[0].network_configuration[0].network_mode == "PUBLIC" &&
      aws_bedrockagentcore_harness.this[0].environment[0].agentcore_runtime_environment[0].lifecycle_configuration[0].idle_runtime_session_timeout == 900 &&
      aws_bedrockagentcore_harness.this[0].environment[0].agentcore_runtime_environment[0].lifecycle_configuration[0].max_lifetime == 28800
    )
    error_message = "The environment should always be sent, with the defaults of AWS."
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this[0].memory) + length(aws_bedrockagentcore_harness.this[0].tool) + length(aws_bedrockagentcore_harness.this[0].authorizer_configuration) + length(aws_bedrockagentcore_harness.this[0].environment_artifact) == 0
    error_message = "Optional blocks should be left out by default."
  }

  assert {
    condition     = output.memory_arn == "arn:aws:bedrock-agentcore:us-east-1:123456789012:memory/support-klmno12345" && output.log_group_name == "/aws/bedrock-agentcore/runtimes/harness_support-fghij67890-DEFAULT"
    error_message = "The outputs should show the memory and the log group that AWS creates."
  }
}

run "default_permissions" {
  command = apply

  assert {
    condition = (
      toset(one([for s in data.aws_iam_policy_document.this[0].statement : s.resources if s.sid == "AgentCoreInvokeModels"])) ==
      toset(["arn:aws:bedrock:us-east-1:123456789012:inference-profile/us.amazon.nova-micro-v1:0", "arn:aws:bedrock:*::foundation-model/amazon.nova-micro-v1:0"])
    )
    error_message = "The role should invoke only the configured profile and its model."
  }

  assert {
    condition     = one([for s in data.aws_iam_policy_document.this[0].statement : one(s.resources) if s.sid == "AgentCoreMemory"]) == "arn:aws:bedrock-agentcore:us-east-1:123456789012:memory/support-*"
    error_message = "The role should use only the managed memory of this harness."
  }

  assert {
    condition     = one([for s in data.aws_iam_policy_document.this[0].statement : one(s.resources) if s.sid == "AgentCoreLogStreams"]) == "arn:aws:logs:us-east-1:123456789012:log-group:/aws/bedrock-agentcore/runtimes/harness_support-*:log-stream:*"
    error_message = "The role should write only to the log groups of this harness."
  }

  assert {
    condition = length(setintersection([for s in data.aws_iam_policy_document.this[0].statement : coalesce(s.sid, "none")], [
      "AgentCoreApiKeys", "AgentCoreBrowser", "AgentCoreCodeInterpreter", "AgentCoreCredentialSecrets", "AgentCoreInvokeGateways",
      "AgentCoreMantleInference", "AgentCoreMantleToken", "AgentCoreOauth2Tokens", "AgentCorePullImage", "AgentCoreReadSkills",
    ])) == 0
    error_message = "The role should not have permissions for features that are not used."
  }

  assert {
    condition     = length([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCorePublicRegistryToken"]) == 1
    error_message = "The image that AWS manages comes from ECR Public."
  }

  assert {
    condition = (
      toset(flatten([for c in data.aws_iam_policy_document.assume_role[0].statement[0].condition : c.values])) ==
      toset(["123456789012", "arn:aws:bedrock-agentcore:us-east-1:123456789012:*"])
    )
    error_message = "The trust policy should be limited to this account and Region."
  }
}

run "foundation_model" {
  command = apply

  variables {
    # Two dots, but no geography at the start.
    model = { bedrock_model_config = { model_id = "minimax.minimax-m2.1" } }
  }

  assert {
    condition     = one([for s in data.aws_iam_policy_document.this[0].statement : one(s.resources) if s.sid == "AgentCoreInvokeModels"]) == "arn:aws:bedrock:us-east-1::foundation-model/minimax.minimax-m2.1"
    error_message = "A model ID should give access to that model in this Region."
  }
}

run "mantle_model" {
  command = apply

  variables {
    model = { bedrock_model_config = { model_id = "openai.gpt-oss-120b", api_format = "responses" } }
  }

  assert {
    condition = (
      length([for s in data.aws_iam_policy_document.this[0].statement : s if contains(["AgentCoreMantleInference", "AgentCoreMantleToken"], coalesce(s.sid, "none"))]) == 2 &&
      length([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCoreInvokeModels"]) == 0
    )
    error_message = "The responses API format should use the Bedrock Mantle permissions."
  }
}

run "listed_models" {
  command = apply

  variables {
    model               = { bedrock_model_config = { model_id = "arn:aws:bedrock:us-east-1:123456789012:application-inference-profile/abc" } }
    iam_role_model_arns = ["arn:aws:bedrock:us-east-1:123456789012:application-inference-profile/abc", "arn:aws:bedrock:*::foundation-model/amazon.nova-micro-v1:0"]
  }

  assert {
    condition     = toset(one([for s in data.aws_iam_policy_document.this[0].statement : s.resources if s.sid == "AgentCoreInvokeModels"])) == toset(var.iam_role_model_arns)
    error_message = "The list should replace the default permissions."
  }
}

run "tools" {
  command = apply

  variables {
    tools = {
      browser = { agentcore_browser = {} }
      code    = { agentcore_code_interpreter = { code_interpreter_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:code-interpreter-custom/ci-1" } }
      orders  = { agentcore_gateway = { gateway_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/orders-1" } }
      partner = {
        agentcore_gateway = {
          gateway_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/partner-1"
          outbound_auth = {
            oauth = { provider_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/oauth2credentialprovider/partner", scopes = ["read"] }
          }
        }
      }
      search = {
        name = "web_search"
        remote_mcp = {
          url     = "https://mcp.example.com/mcp"
          headers = { x-api-key = "$${arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/apikeycredentialprovider/search}" }
        }
      }
      weather = { inline_function = { description = "Gets the weather", input_schema = "{}" } }
    }
    allowed_tools        = ["@browser", "@orders/get_order", "shell"]
    iam_role_secret_arns = ["arn:aws:secretsmanager:us-east-1:123456789012:secret:mine-abc"]
  }

  assert {
    condition     = { for t in aws_bedrockagentcore_harness.this[0].tool : t.name => t.type } == { browser = "agentcore_browser", code = "agentcore_code_interpreter", orders = "agentcore_gateway", partner = "agentcore_gateway", web_search = "remote_mcp", weather = "inline_function" }
    error_message = "Each tool should have its type, and the key as its default name."
  }

  assert {
    condition     = one([for t in aws_bedrockagentcore_harness.this[0].tool : length(t.config) if t.name == "browser"]) == 0 && one([for t in aws_bedrockagentcore_harness.this[0].tool : t.config[0].agentcore_gateway[0].outbound_auth[0].aws_iam if t.name == "orders"])
    error_message = "The browser of AWS needs no config, and a gateway should use IAM by default."
  }

  assert {
    condition = (
      one([for s in data.aws_iam_policy_document.this[0].statement : one(s.resources) if s.sid == "AgentCoreBrowser"]) == "arn:aws:bedrock-agentcore:us-east-1:aws:browser/*" &&
      one([for s in data.aws_iam_policy_document.this[0].statement : one(s.resources) if s.sid == "AgentCoreCodeInterpreter"]) == "arn:aws:bedrock-agentcore:us-east-1:123456789012:code-interpreter-custom/ci-1" &&
      one([for s in data.aws_iam_policy_document.this[0].statement : one(s.resources) if s.sid == "AgentCoreInvokeGateways"]) == "arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/orders-1"
    )
    error_message = "The role should use only the configured tools, and IAM only for gateways that use it."
  }

  assert {
    condition = toset(one([for s in data.aws_iam_policy_document.this[0].statement : s.resources if s.sid == "AgentCoreCredentialSecrets"])) == toset([
      "arn:aws:secretsmanager:us-east-1:123456789012:secret:bedrock-agentcore-identity!default/apikey/search-*",
      "arn:aws:secretsmanager:us-east-1:123456789012:secret:bedrock-agentcore-identity!default/oauth2/partner-*",
      "arn:aws:secretsmanager:us-east-1:123456789012:secret:mine-abc",
    ])
    error_message = "The role should read only the secrets of the configured providers."
  }

  assert {
    condition     = contains(one([for s in data.aws_iam_policy_document.this[0].statement : s.resources if s.sid == "AgentCoreApiKeys"]), "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/apikeycredentialprovider/search")
    error_message = "The role should get the API key that a header refers to."
  }
}

run "skills" {
  command = apply

  variables {
    skills = [
      { aws_skills = {} },
      { path = "/opt/skills/local" },
      { s3 = { uri = "s3://team-skills/support/" } },
      { git = { url = "https://github.com/example/skills", auth = { credential_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/apikeycredentialprovider/git" } } },
    ]
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this[0].skill) == 4 && aws_bedrockagentcore_harness.this[0].skill[3].git[0].auth[0].username == "oauth2"
    error_message = "All the skills should be set."
  }

  assert {
    condition = (
      one([for s in data.aws_iam_policy_document.this[0].statement : one(s.resources) if s.sid == "AgentCoreReadSkills"]) == "arn:aws:s3:::team-skills/support/*" &&
      one([for s in data.aws_iam_policy_document.this[0].statement : one(s.resources) if s.sid == "AgentCoreListSkills"]) == "arn:aws:s3:::team-skills" &&
      contains(one([for s in data.aws_iam_policy_document.this[0].statement : s.resources if s.sid == "AgentCoreApiKeys"]), "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/apikeycredentialprovider/git")
    )
    error_message = "The role should read only the configured skills."
  }
}

run "own_memory" {
  command = apply

  variables {
    memory = {
      agentcore_memory_configuration = {
        arn              = "arn:aws:bedrock-agentcore:us-east-1:123456789012:memory/shared-1"
        retrieval_config = { namespace_path = "/facts/{actorId}/" }
      }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config[0].map_block_key == "/facts/{actorId}/" && aws_bedrockagentcore_harness.this[0].memory[0].agentcore_memory_configuration[0].retrieval_config[0].top_k == 10
    error_message = "The retrieval settings should be sent with the defaults of AWS."
  }

  assert {
    condition     = one([for s in data.aws_iam_policy_document.this[0].statement : one(s.resources) if s.sid == "AgentCoreMemory"]) == "arn:aws:bedrock-agentcore:us-east-1:123456789012:memory/shared-1"
    error_message = "The role should use only your memory."
  }
}

run "no_memory" {
  command = apply

  variables {
    memory = { disabled = true }
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this[0].memory[0].disabled) == 1 && length([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCoreMemory"]) == 0
    error_message = "Memory should be off, without permissions for it."
  }
}

run "managed_memory" {
  command = apply

  variables {
    memory = { managed_memory_configuration = { event_expiry_duration = 7, strategies = ["SEMANTIC"] } }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].memory[0].managed_memory_configuration[0].event_expiry_duration == 7 && length(aws_bedrockagentcore_harness.this[0].memory[0].disabled) == 0
    error_message = "The managed memory should have the configured settings."
  }
}

run "truncation" {
  command = apply

  variables {
    truncation = { strategy = "sliding_window", sliding_window = { messages_count = 20 } }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].truncation[0].config[0].sliding_window[0].messages_count == 20
    error_message = "The truncation should have the configured settings."
  }
}

run "container" {
  command = apply

  variables {
    container_configuration = { container_uri = "210987654321.dkr.ecr.us-west-2.amazonaws.com/agents/tools:v1" }
  }

  assert {
    condition = (
      aws_bedrockagentcore_harness.this[0].environment_artifact[0].container_configuration[0].container_uri == "210987654321.dkr.ecr.us-west-2.amazonaws.com/agents/tools:v1" &&
      one([for s in data.aws_iam_policy_document.this[0].statement : one(s.resources) if s.sid == "AgentCorePullImage"]) == "arn:aws:ecr:us-west-2:210987654321:repository/agents/tools" &&
      length([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCorePublicRegistryToken"]) == 1
    )
    error_message = "The role should pull your image and the image that AWS manages."
  }
}

run "vpc" {
  command = apply

  variables {
    network_configuration = {
      network_mode        = "VPC"
      network_mode_config = { security_groups = ["sg-1"], subnets = ["subnet-1", "subnet-2"] }
    }
    lifecycle_configuration = { max_lifetime = 600 }
    filesystem_configuration = [
      { session_storage = { mount_path = "/mnt/session" } },
      { efs_access_point = { access_point_arn = "arn:aws:elasticfilesystem:us-east-1:123456789012:access-point/fsap-1", file_system_arn = "arn:aws:elasticfilesystem:us-east-1:123456789012:file-system/fs-1", mount_path = "/mnt/efs", read_only = true } },
    ]
  }

  assert {
    condition     = one([for s in data.aws_iam_policy_document.this[0].statement : one(s.resources) if s.sid == "AgentCorePullImage"]) == "arn:aws:ecr:us-east-1:*:repository/harness-*"
    error_message = "In VPC mode, the image that AWS manages comes from a private repository."
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].environment[0].agentcore_runtime_environment[0].lifecycle_configuration[0].idle_runtime_session_timeout == 600
    error_message = "The idle timeout should not be more than the maximum lifetime."
  }

  assert {
    condition     = length(aws_bedrockagentcore_harness.this[0].environment[0].agentcore_runtime_environment[0].filesystem_configuration) == 2 && contains(flatten([for s in data.aws_iam_policy_document.this[0].statement : s.actions]), "elasticfilesystem:ClientMount") && !contains(flatten([for s in data.aws_iam_policy_document.this[0].statement : s.actions]), "elasticfilesystem:ClientWrite")
    error_message = "A read-only mount should not get write permissions."
  }
}

run "container_in_vpc" {
  command = apply

  variables {
    container_configuration = { container_uri = "210987654321.dkr.ecr.us-west-2.amazonaws.com/agents/tools:v1" }
    network_configuration = {
      network_mode        = "VPC"
      network_mode_config = { security_groups = ["sg-1"], subnets = ["subnet-1"] }
    }
  }

  assert {
    condition = (
      toset(one([for s in data.aws_iam_policy_document.this[0].statement : s.resources if s.sid == "AgentCorePullImage"])) ==
      toset(["arn:aws:ecr:us-west-2:210987654321:repository/agents/tools", "arn:aws:ecr:us-east-1:*:repository/harness-*"]) &&
      length([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCorePublicRegistryToken"]) == 0
    )
    error_message = "In VPC mode, the role should pull both images from private repositories."
  }
}

run "public_container" {
  command = apply

  variables {
    container_configuration = { container_uri = "public.ecr.aws/docker/library/node:slim" }
  }

  assert {
    condition     = length([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCorePullImage"]) == 0 && length([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCorePublicRegistryToken"]) == 1
    error_message = "A public image needs no access to a private repository."
  }
}

run "public_container_in_vpc" {
  command = apply

  variables {
    container_configuration = { container_uri = "public.ecr.aws/docker/library/node:slim" }
    network_configuration = {
      network_mode        = "VPC"
      network_mode_config = { security_groups = ["sg-1"], subnets = ["subnet-1"] }
    }
  }

  assert {
    condition     = length([for s in data.aws_iam_policy_document.this[0].statement : s if contains(["AgentCorePullImage", "AgentCorePublicRegistryToken"], coalesce(s.sid, "none"))]) == 2
    error_message = "The role should pull the public image, and the private image that AWS manages."
  }
}

run "skill_without_slash" {
  command = apply

  variables {
    skills = [{ s3 = { uri = "s3://team-skills/support" } }]
  }

  assert {
    condition     = one([for s in data.aws_iam_policy_document.this[0].statement : one(s.resources) if s.sid == "AgentCoreReadSkills"]) == "arn:aws:s3:::team-skills/support/*"
    error_message = "The role should not read other prefixes with the same start."
  }
}

run "default_summarization" {
  command = apply

  variables {
    truncation = { strategy = "summarization", summarization = {} }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].truncation[0].config[0].summarization[0].preserve_recent_messages == 10
    error_message = "The defaults of AWS should be sent."
  }
}

run "jwt" {
  command = plan

  variables {
    authorizer_configuration = {
      custom_jwt_authorizer = {
        discovery_url   = "https://idp.example.com/.well-known/openid-configuration"
        allowed_clients = ["app"]
      }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_harness.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].allowed_clients == toset(["app"])
    error_message = "The JWT settings should be sent."
  }
}

run "existing_role" {
  command = plan

  variables {
    create_iam_role = false
    iam_role_arn    = "arn:aws:iam::123456789012:role/mine"
    model           = { bedrock_model_config = { model_id = "arn:aws:bedrock:us-east-1:123456789012:application-inference-profile/abc" } }
  }

  assert {
    condition     = length(aws_iam_role.this) == 0 && aws_bedrockagentcore_harness.this[0].execution_role_arn == "arn:aws:iam::123456789012:role/mine"
    error_message = "The harness should use the existing role."
  }
}

run "unknown_values" {
  command = plan

  module {
    source = "./tests/fixtures/unknown-values"
  }
}

run "rejects_bad_name" {
  command = plan

  variables {
    name = "my-agent"
  }

  expect_failures = [var.name]
}

run "rejects_no_model" {
  command = plan

  variables {
    model = null
  }

  expect_failures = [var.model]
}

run "rejects_two_models" {
  command = plan

  variables {
    model = { bedrock_model_config = { model_id = "a.b" }, litellm_model_config = { model_id = "a" } }
  }

  expect_failures = [var.model]
}

run "rejects_secret_as_api_key" {
  command = plan

  variables {
    model = { openai_model_config = { model_id = "gpt", api_key_arn = "arn:aws:secretsmanager:us-east-1:123456789012:secret:key" } }
  }

  expect_failures = [var.model]
}

run "rejects_no_system_prompt" {
  command = plan

  variables {
    system_prompt = null
  }

  expect_failures = [var.system_prompt]
}

run "rejects_empty_tool" {
  command = plan

  variables {
    tools = { search = {} }
  }

  expect_failures = [var.tools]
}

run "rejects_two_gateway_auths" {
  command = plan

  variables {
    tools = { orders = { agentcore_gateway = { gateway_arn = "arn", outbound_auth = { aws_iam = true, none = true } } } }
  }

  expect_failures = [var.tools]
}

run "rejects_authorization_code" {
  command = plan

  variables {
    tools = { orders = { agentcore_gateway = { gateway_arn = "arn", outbound_auth = { oauth = { provider_arn = "arn", scopes = [], grant_type = "AUTHORIZATION_CODE" } } } } }
  }

  expect_failures = [var.tools]
}

run "rejects_duplicate_tool_names" {
  command = plan

  variables {
    tools = { a = { name = "x", agentcore_browser = {} }, b = { name = "x", agentcore_browser = {} } }
  }

  expect_failures = [var.tools]
}

run "rejects_bad_allowed_tool" {
  command = plan

  variables {
    allowed_tools = ["a/b/c"]
  }

  expect_failures = [var.allowed_tools]
}

run "rejects_empty_skill" {
  command = plan

  variables {
    skills = [{}]
  }

  expect_failures = [var.skills]
}

run "rejects_skill_of_whole_bucket" {
  command = plan

  variables {
    skills = [{ s3 = { uri = "s3://team-skills" } }]
  }

  expect_failures = [var.skills]
}

run "rejects_empty_memory" {
  command = plan

  variables {
    memory = {}
  }

  expect_failures = [var.memory]
}

run "rejects_two_memories" {
  command = plan

  variables {
    memory = { disabled = true, managed_memory_configuration = {} }
  }

  expect_failures = [var.memory]
}

run "rejects_bad_strategy" {
  command = plan

  variables {
    memory = { managed_memory_configuration = { strategies = ["FACTS"] } }
  }

  expect_failures = [var.memory]
}

run "rejects_wrong_truncation" {
  command = plan

  variables {
    truncation = { strategy = "none", sliding_window = { messages_count = 5 } }
  }

  expect_failures = [var.truncation]
}

run "rejects_profile_arn_without_models" {
  command = plan

  variables {
    model = { bedrock_model_config = { model_id = "arn:aws:bedrock:us-east-1:123456789012:application-inference-profile/abc" } }
  }

  expect_failures = [var.iam_role_model_arns]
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

run "rejects_empty_mount" {
  command = plan

  variables {
    filesystem_configuration = [{}]
  }

  expect_failures = [var.filesystem_configuration]
}

run "rejects_jwt_without_rules" {
  command = plan

  variables {
    authorizer_configuration = { custom_jwt_authorizer = { discovery_url = "https://idp.example.com/.well-known/openid-configuration" } }
  }

  expect_failures = [var.authorizer_configuration]
}

run "rejects_missing_role" {
  command = plan

  variables {
    create_iam_role = false
  }

  expect_failures = [var.iam_role_arn]
}

run "rejects_other_registry" {
  command = plan

  variables {
    container_configuration = { container_uri = "docker.io/library/node:slim" }
  }

  expect_failures = [var.container_configuration]
}

run "rejects_truncation_without_settings" {
  command = plan

  variables {
    truncation = { strategy = "sliding_window" }
  }

  expect_failures = [var.truncation]
}

run "rejects_litellm_bedrock_without_models" {
  command = plan

  variables {
    model = { litellm_model_config = { model_id = "bedrock/us.amazon.nova-micro-v1:0" } }
  }

  expect_failures = [var.iam_role_model_arns]
}

run "rejects_access_point_in_public_mode" {
  command = plan

  variables {
    filesystem_configuration = [{ efs_access_point = { access_point_arn = "arn", file_system_arn = "arn", mount_path = "/mnt/efs" } }]
  }

  expect_failures = [var.filesystem_configuration]
}

run "rejects_no_strategies" {
  command = plan

  variables {
    memory = { managed_memory_configuration = { strategies = [] } }
  }

  expect_failures = [var.memory]
}

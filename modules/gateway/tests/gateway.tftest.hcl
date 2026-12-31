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
      arn = "arn:aws:iam::123456789012:role/agentcore-gateway-1"
    }
  }

  mock_resource "aws_bedrockagentcore_gateway" {
    defaults = {
      gateway_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-abcde12345"
      gateway_id  = "tools-abcde12345"
      gateway_url = "https://tools-abcde12345.gateway.bedrock-agentcore.us-east-1.amazonaws.com/mcp"
    }
  }
}

variables {
  name = "Tools"
  tags = {
    Environment = "test"
  }
}

run "disabled" {
  command = plan

  variables {
    create  = false
    targets = { orders = { target_configuration = { mcp = { lambda = { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", tool_schema = { inline_payload = [{ name = "get", description = "Gets", input_schema = jsonencode({ type = "object", properties = { id = { type = "string" } } }) }] } } } } } }
    rules   = { all = { priority = 1, route_to_target = { static_route = { target_name = "orders" } } } }
  }

  assert {
    condition     = length(aws_bedrockagentcore_gateway.this) == 0 && length(aws_bedrockagentcore_gateway_target.this) == 0 && length(aws_bedrockagentcore_gateway_rule.this) == 0 && length(aws_iam_role.this) == 0
    error_message = "Nothing should be created when `create` is false."
  }

  assert {
    condition     = output.gateway_arn == null && output.iam_role_arn == null
    error_message = "Outputs should be null when `create` is false."
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_bedrockagentcore_gateway.this[0].authorizer_type == "AWS_IAM" && aws_bedrockagentcore_gateway.this[0].protocol_type == "MCP"
    error_message = "The gateway should be an MCP server for IAM callers."
  }

  assert {
    condition     = [for s in data.aws_iam_policy_document.this[0].statement : s.sid] == ["AgentCoreWorkloadAccessToken"]
    error_message = "A gateway without targets should have no access to other services."
  }

  assert {
    condition     = one([for c in data.aws_iam_policy_document.assume_role[0].statement[0].condition : one(c.values) if c.variable == "aws:SourceArn"]) == "arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-*"
    error_message = "Only gateways with this name should be able to use the role."
  }
}

run "lambda_target" {
  command = apply

  variables {
    targets = {
      orders = {
        target_configuration = { mcp = { lambda = {
          lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders"
          tool_schema = { inline_payload = [{
            name        = "get_order"
            description = "Gets an order"
            input_schema = jsonencode({
              type     = "object"
              required = ["id"]
              properties = {
                id = { type = "string", description = "Order ID" }
                filter = {
                  type     = "object"
                  required = ["tags"]
                  properties = {
                    tags = { type = "array", items = { type = "string" } }
                    meta = { type = "object", properties = { a = { type = "string" } }, required = ["a"] }
                  }
                }
                lines = { type = "array", items = { type = "object", properties = { sku = { type = "string" } }, required = ["sku"] } }
              }
            })
            output_schema = jsonencode({ type = "object", properties = { status = { type = "string" } } })
          }] }
        } } }
      }
    }
  }

  assert {
    condition     = length(aws_bedrockagentcore_gateway_target.this["orders"].credential_provider_configuration[0].gateway_iam_role) == 1
    error_message = "A Lambda target should use the role of the gateway by default."
  }

  assert {
    condition     = one([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCoreInvokeFunctions"]).resources == toset(["arn:aws:lambda:us-east-1:123456789012:function:orders"])
    error_message = "The role should be able to call only this function."
  }

  assert {
    condition     = one([for p in aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].property : p if p.name == "id"]).required && one([for p in aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].property : p if p.name == "id"]).description == "Order ID" && !one([for p in aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].property : p if p.name == "filter"]).required
    error_message = "The properties should keep their description and `required`."
  }

  assert {
    condition     = one([for p in one([for p in aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].property : p if p.name == "filter"]).property : jsondecode(p.items_json).type if p.name == "tags" && p.required]) == "string"
    error_message = "A nested array should be sent as JSON."
  }

  assert {
    condition     = one([for p in one([for p in aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].property : p if p.name == "filter"]).property : jsondecode(p.properties_json) if p.name == "meta" && !p.required]) == { properties = { a = { type = "string" } }, required = ["a"] }
    error_message = "A nested object should be sent as JSON."
  }

  assert {
    condition     = one(one([for p in aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].property : p if p.name == "lines"]).items[0].property).name == "sku" && one(one([for p in aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].property : p if p.name == "lines"]).items[0].property).required
    error_message = "The items of an array should have their properties."
  }

  assert {
    condition     = one(aws_bedrockagentcore_gateway_target.this["orders"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].output_schema[0].property).name == "status"
    error_message = "The output schema should be sent."
  }
}

run "mcp_targets" {
  command = apply

  variables {
    protocol_configuration = { mcp = { search_type = "SEMANTIC", supported_versions = ["2025-11-25"], session_configuration = { session_timeout_in_seconds = 3600 }, streaming_configuration = { enable_response_streaming = true } } }
    targets = {
      api = {
        target_configuration              = { mcp = { api_gateway = { rest_api_id = "abc123", stage = "prod", tool_filters = [{ filter_path = "/pets/*", methods = ["GET"] }], tool_overrides = [{ name = "get_pet", method = "GET", path = "/pets/{id}" }] } } }
        credential_provider_configuration = { gateway_iam_role = {} }
      }
      kb = {
        target_configuration              = { mcp = { connector = { connector_id = "bedrock-knowledge-bases", enabled = ["retrieve"], configurations = [{ name = "retrieve", parameter_values = jsonencode({ knowledgeBaseId = "KB1" }), parameter_overrides = [{ path = "/filter", visible = false }] }] } } }
        credential_provider_configuration = { gateway_iam_role = {} }
      }
      server = { target_configuration = { mcp = { mcp_server = { endpoint = "https://mcp.example.com/mcp" } } } }
      openapi = {
        target_configuration              = { mcp = { open_api_schema = { s3 = { uri = "s3://schemas/api.json" } } } }
        credential_provider_configuration = { api_key = { provider_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/apikeycredentialprovider/search", secret_arn = "arn:aws:secretsmanager:us-east-1:123456789012:secret:search-1", credential_location = "HEADER" } }
      }
      oauth = {
        target_configuration              = { mcp = { mcp_server = { endpoint = "https://mcp.example.com/mcp", listing_mode = "DEFAULT", mcp_tool_schema = { inline_payload = "{}" } } } }
        credential_provider_configuration = { oauth = { provider_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/oauth2credentialprovider/github", secret_arn = "arn:aws:secretsmanager:us-east-1:123456789012:secret:github-1", scopes = ["repo"], grant_type = "AUTHORIZATION_CODE", default_return_url = "https://app.example.com" } }
      }
      smithy = {
        target_configuration              = { mcp = { smithy_model = { inline_payload = "{}" } } }
        credential_provider_configuration = { gateway_iam_role = {} }
        private_endpoint                  = { managed_vpc_resource = { subnet_ids = ["subnet-1"], vpc_identifier = "vpc-1" } }
        metadata_configuration            = { allowed_request_headers = ["x-tenant"] }
      }
    }
  }

  assert {
    condition     = length(aws_bedrockagentcore_gateway_target.this["server"].credential_provider_configuration) == 0
    error_message = "A target without credentials should have no credential block."
  }

  assert {
    condition     = one([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCoreInvokeApis"]).resources == toset(["arn:aws:execute-api:us-east-1:123456789012:abc123/prod/*/*"])
    error_message = "The role should be able to call only this API stage."
  }

  assert {
    condition     = one([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCoreReadSchemas"]).resources == toset(["arn:aws:s3:::schemas/api.json"])
    error_message = "The role should be able to read only this schema."
  }

  assert {
    condition     = contains(one([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCoreApiKeys"]).resources, "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/apikeycredentialprovider/search") && contains(one([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCoreOauth2Tokens"]).resources, "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/oauth2credentialprovider/github")
    error_message = "The role should be able to use the credential providers."
  }

  assert {
    condition     = contains(one([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCoreApiKeys"]).resources, "arn:aws:bedrock-agentcore:us-east-1:123456789012:workload-identity-directory/default/workload-identity/tools-*")
    error_message = "AWS uses the gateway name in lowercase for the workload identity."
  }

  assert {
    condition     = length(one([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCoreCredentialSecrets"]).resources) == 2
    error_message = "The role should be able to read both secrets."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway.this[0].protocol_configuration[0].mcp[0].session_configuration[0].session_timeout_in_seconds == 3600
    error_message = "The MCP settings should be sent."
  }
}

run "http_targets_and_rules" {
  command = apply

  variables {
    protocol_type = null
    targets = {
      blue  = { target_configuration = { http = { agentcore_runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/support-abc" } } }, credential_provider_configuration = { gateway_iam_role = {} } }
      green = { target_configuration = { http = { agentcore_runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/green-abc", qualifier = "prod", schema = { s3 = { uri = "s3://schemas/api.json" } } } } }, credential_provider_configuration = { caller_iam_credentials = { service = "bedrock-agentcore" } } }
      site  = { target_configuration = { http = { passthrough = { endpoint = "https://api.example.com", protocol_type = "CUSTOM", stickiness_configuration = { identifier = "$context.header.x-session-id" } } } } }
      model = { target_configuration = { inference = { connector = { connector_id = "bedrock-mantle" } } }, credential_provider_configuration = { gateway_iam_role = {} } }
      llm   = { target_configuration = { inference = { provider = { endpoint = "https://api.openai.com", model_mapping = { provider_prefix = { strip = true } }, operations = [{ path = "/v1/responses", models = ["gpt-*"] }] } } }, credential_provider_configuration = { api_key = { provider_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/apikeycredentialprovider/openai" } } }
    }
    rules = {
      canary = {
        priority         = 100
        match_paths      = ["/blue/*"]
        match_principals = [{ arn = "arn:aws:iam::123456789012:role/qa" }]
        route_to_target  = { weighted_route = { blue = { target_name = "blue", weight = 90 }, green = { target_name = "green", weight = 10 } } }
      }
      default = { priority = 200, route_to_target = { static_route = { target_name = "blue" } } }
      bundle  = { priority = 300, configuration_bundle = { static_override = { bundle_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:configuration-bundle/b-abcde12345", bundle_version = "11111111-1111-1111-1111-111111111111" } } }
    }
  }

  assert {
    condition     = one([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCoreInvokeRuntimes"]).resources == toset(["arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/support-abc", "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/support-abc/runtime-endpoint/DEFAULT"])
    error_message = "The role should be able to call only the runtimes that it signs in to."
  }

  assert {
    condition     = length(aws_bedrockagentcore_gateway_rule.this["canary"].condition) == 2 && length(aws_bedrockagentcore_gateway_rule.this["canary"].action[0].route_to_target[0].weighted_route[0].traffic_split) == 2
    error_message = "The rule should have both conditions and both variants."
  }

  assert {
    condition     = length(aws_bedrockagentcore_gateway_rule.this["default"].condition) == 0 && aws_bedrockagentcore_gateway_rule.this["default"].action[0].route_to_target[0].static_route[0].target_name == "blue"
    error_message = "A rule without conditions should match all requests."
  }
}

run "protocol_before" {
  command = apply
}

run "protocol_change_replaces_gateway" {
  command = apply

  variables {
    protocol_type = null
  }

  assert {
    condition     = output.gateway_arn != null && terraform_data.protocol_type[0].output == null && aws_bedrockagentcore_gateway.this[0].protocol_type != "MCP"
    error_message = "A change to `protocol_type` should replace the gateway."
  }
}

run "schema_edge_cases" {
  command = apply

  variables {
    targets = {
      a = { target_configuration = { mcp = { lambda = { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", tool_schema = { inline_payload = [{ name = "get", description = "Gets", input_schema = jsonencode({ type = "object", required = [], properties = { n = { type = "object", properties = { m = { type = "object", properties = { x = { type = "string" } }, required = [] }, e = { type = "object", properties = {} } } } } }) }] } } } } }
      b = { target_configuration = { mcp = { lambda = { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", tool_schema = { inline_payload = [{ name = "get", description = "Gets", input_schema = jsonencode({ type = "object" }) }] } } } } }
    }
  }

  assert {
    condition = {
      for p in one(aws_bedrockagentcore_gateway_target.this["a"].target_configuration[0].mcp[0].lambda[0].tool_schema[0].inline_payload[0].input_schema[0].property).property : p.name => try(jsondecode(p.properties_json), null)
    } == { m = { properties = { x = { type = "string" } } }, e = null }
    error_message = "Empty values should not be sent, because the provider reads them back as missing."
  }
}

run "jwt_and_options" {
  command = apply

  variables {
    authorizer_type             = "CUSTOM_JWT"
    authorizer_configuration    = { custom_jwt_authorizer = { discovery_url = "https://idp.example.com/.well-known/openid-configuration", allowed_clients = ["id"] } }
    kms_key_arn                 = "arn:aws:kms:us-east-1:123456789012:key/1"
    policy_engine_configuration = { arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:policy-engine/p-abcde12345", mode = "ENFORCE" }
    interceptor_configuration   = [{ lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", interception_points = ["REQUEST"], pass_request_headers = true }]
    create_resource_policy      = true
    resource_policy_statements  = { Callers = { principals = [{ type = "*", identifiers = ["*"] }] } }
  }

  assert {
    condition     = aws_bedrockagentcore_gateway.this[0].authorizer_configuration[0].custom_jwt_authorizer[0].allowed_clients == toset(["id"])
    error_message = "The JWT rules should be sent."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway.this[0].interceptor_configuration[0].input_configuration[0].pass_request_headers && one([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCoreInvokeFunctions"]).resources == toset(["arn:aws:lambda:us-east-1:123456789012:function:orders"])
    error_message = "The role should be able to call the interceptor."
  }

  assert {
    condition     = one([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCorePolicyDecisions"]).resources == toset(["arn:aws:bedrock-agentcore:us-east-1:123456789012:policy-engine/p-abcde12345", "arn:aws:bedrock-agentcore:us-east-1:123456789012:gateway/tools-*"])
    error_message = "The role should be able to use the policy engine."
  }

  assert {
    condition     = one(one(one([for s in data.aws_iam_policy_document.this[0].statement : s if s.sid == "AgentCoreEncryption"]).condition).values) == "bedrock-agentcore.us-east-1.amazonaws.com"
    error_message = "The role should use the key only through AgentCore."
  }

  assert {
    condition     = one(data.aws_iam_policy_document.resource_policy[0].statement[0].resources) == aws_bedrockagentcore_gateway.this[0].gateway_arn
    error_message = "The resource policy should apply to the gateway."
  }
}

run "existing_role" {
  command = plan

  variables {
    create_iam_role = false
    iam_role_arn    = "arn:aws:iam::123456789012:role/own"
  }

  assert {
    condition     = length(aws_iam_role.this) == 0 && aws_bedrockagentcore_gateway.this[0].role_arn == "arn:aws:iam::123456789012:role/own"
    error_message = "The existing role should be used."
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

run "rejects_bad_name" {
  command = plan

  variables {
    name = "a--b"
  }

  expect_failures = [var.name]
}

run "rejects_jwt_type_without_configuration" {
  command = plan

  variables {
    authorizer_type = "CUSTOM_JWT"
  }

  expect_failures = [var.authorizer_type]
}

run "rejects_jwt_configuration_with_iam" {
  command = plan

  variables {
    authorizer_configuration = { custom_jwt_authorizer = { discovery_url = "https://idp.example.com/.well-known/openid-configuration", allowed_clients = ["id"] } }
    authorizer_type          = "AWS_IAM"
  }

  expect_failures = [var.authorizer_type]
}

run "rejects_mcp_settings_without_protocol" {
  command = plan

  variables {
    protocol_type          = null
    protocol_configuration = { mcp = {} }
  }

  expect_failures = [var.protocol_configuration]
}

run "rejects_three_interceptors" {
  command = plan

  variables {
    interceptor_configuration = [for i in range(3) : { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", interception_points = ["REQUEST"] }]
  }

  expect_failures = [var.interceptor_configuration]
}

run "rejects_duplicate_target_names" {
  command = plan

  variables {
    targets = { a = { name = "x", target_configuration = { mcp = { mcp_server = { endpoint = "https://mcp.example.com/mcp" } } } }, b = { name = "x", target_configuration = { mcp = { mcp_server = { endpoint = "https://mcp.example.com/mcp" } } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_underscore_in_target_name" {
  command = plan

  variables {
    targets = { a_b = { target_configuration = { mcp = { mcp_server = { endpoint = "https://mcp.example.com/mcp" } } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_two_target_types" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { mcp_server = { endpoint = "https://a" }, smithy_model = { inline_payload = "{}" } } }, credential_provider_configuration = { gateway_iam_role = {} } } }
  }

  expect_failures = [var.targets]
}

run "rejects_http_target_on_mcp_gateway" {
  command = plan

  variables {
    targets = { a = { target_configuration = { http = { agentcore_runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/support-abc" } } }, credential_provider_configuration = { gateway_iam_role = {} } } }
  }

  expect_failures = [var.targets]
}

run "rejects_two_credentials" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { mcp_server = { endpoint = "https://mcp.example.com/mcp" } } }, credential_provider_configuration = { gateway_iam_role = { service = "lambda" }, api_key = { provider_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/apikeycredentialprovider/a" } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_runtime_without_credentials" {
  command = plan

  variables {
    protocol_type = null
    targets       = { a = { target_configuration = { http = { agentcore_runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/support-abc" } } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_lambda_with_api_key" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { lambda = { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", tool_schema = { inline_payload = [{ name = "get", description = "Gets", input_schema = jsonencode({ type = "object", properties = { id = { type = "string" } } }) }] } } } }, credential_provider_configuration = { api_key = { provider_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/apikeycredentialprovider/a" } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_caller_credentials_on_mcp_target" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { mcp_server = { endpoint = "https://mcp.example.com/mcp" } } }, credential_provider_configuration = { caller_iam_credentials = { service = "lambda" } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_jwt_passthrough_with_iam" {
  command = plan

  variables {
    protocol_type = null
    targets       = { a = { target_configuration = { http = { agentcore_runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/support-abc" } } }, credential_provider_configuration = { jwt_passthrough = {} } } }
  }

  expect_failures = [var.targets]
}

run "rejects_mcp_server_role_without_service" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { mcp_server = { endpoint = "https://mcp.example.com/mcp" } } }, credential_provider_configuration = { gateway_iam_role = {} } } }
  }

  expect_failures = [var.targets]
}

run "rejects_authorization_code_without_url" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { mcp_server = { endpoint = "https://mcp.example.com/mcp" } } }, credential_provider_configuration = { oauth = { provider_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/oauth2credentialprovider/a", scopes = [], grant_type = "AUTHORIZATION_CODE" } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_dynamic_with_search" {
  command = plan

  variables {
    protocol_configuration = { mcp = { search_type = "SEMANTIC" } }
    targets                = { a = { target_configuration = { mcp = { mcp_server = { endpoint = "https://mcp.example.com/mcp", listing_mode = "DYNAMIC" } } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_empty_schema" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { open_api_schema = {} } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_lambda_without_tools" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { lambda = { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", tool_schema = {} } } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_schema_that_is_not_json" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { lambda = { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", tool_schema = { inline_payload = [{ name = "get", description = "Gets", input_schema = "text" }] } } } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_schema_that_is_not_object" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { lambda = { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", tool_schema = { inline_payload = [{ name = "get", description = "Gets", input_schema = jsonencode({ type = "string" }) }] } } } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_private_endpoint_without_authorizer" {
  command = plan

  variables {
    authorizer_type = "NONE"
    targets         = { a = { target_configuration = { mcp = { mcp_server = { endpoint = "https://mcp.example.com/mcp" } } }, private_endpoint = { self_managed_lattice_resource = { resource_configuration_identifier = "rcfg-1" } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_empty_private_endpoint" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { mcp_server = { endpoint = "https://mcp.example.com/mcp" } } }, private_endpoint = {} } }
  }

  expect_failures = [var.targets]
}

run "rejects_duplicate_priorities" {
  command = plan

  variables {
    rules = { for k in ["a", "b"] : k => { priority = 1, route_to_target = { static_route = { target_name = "x" } } } }
  }

  expect_failures = [var.rules]
}

run "rejects_rule_without_action" {
  command = plan

  variables {
    rules = { a = { priority = 1 } }
  }

  expect_failures = [var.rules]
}

run "rejects_two_routes" {
  command = plan

  variables {
    rules = { a = { priority = 1, route_to_target = {} } }
  }

  expect_failures = [var.rules]
}

run "rejects_weights_below_100" {
  command = plan

  variables {
    rules = { a = { priority = 1, route_to_target = { weighted_route = { a = { target_name = "a", weight = 50 }, b = { target_name = "b", weight = 40 } } } } }
  }

  expect_failures = [var.rules]
}

run "rejects_empty_resource_policy" {
  command = plan

  variables {
    create_resource_policy     = true
    resource_policy_statements = {}
  }

  expect_failures = [var.resource_policy_statements]
}

run "rejects_missing_role" {
  command = plan

  variables {
    create_iam_role = false
    iam_role_arn    = null
  }

  expect_failures = [var.iam_role_arn]
}

run "rejects_schema_with_enum" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { lambda = { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", tool_schema = { inline_payload = [{ name = "get", description = "Gets", input_schema = jsonencode({ type = "object", properties = { id = { type = "string", enum = ["a"] } } }) }] } } } } } }
  }

  expect_failures = [aws_bedrockagentcore_gateway_target.this]
}

run "rejects_schema_with_nested_enum" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { lambda = { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", tool_schema = { inline_payload = [{ name = "get", description = "Gets", input_schema = jsonencode({ type = "object", properties = { tags = { type = "array", items = { type = "string", enum = ["a"] } } } }) }] } } } } } }
  }

  expect_failures = [aws_bedrockagentcore_gateway_target.this]
}

run "rejects_schema_with_deep_enum" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { lambda = { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", tool_schema = { inline_payload = [{ name = "get", description = "Gets", input_schema = jsonencode({ type = "object", properties = { f = { type = "object", properties = { g = { type = "object", properties = { h = { type = "string", enum = ["a"] } } } } } } }) }] } } } } } }
  }

  expect_failures = [aws_bedrockagentcore_gateway_target.this]
}

run "rejects_schema_without_type" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { lambda = { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", tool_schema = { inline_payload = [{ name = "get", description = "Gets", input_schema = jsonencode({ type = "object", properties = { id = { description = "x" } } }) }] } } } } } }
  }

  expect_failures = [aws_bedrockagentcore_gateway_target.this]
}

run "rejects_schema_with_unknown_required" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { lambda = { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", tool_schema = { inline_payload = [{ name = "get", description = "Gets", input_schema = jsonencode({ type = "object", properties = { order_id = { type = "string" } }, required = ["order_ID"] }) }] } } } } } }
  }

  expect_failures = [aws_bedrockagentcore_gateway_target.this]
}

run "rejects_schema_with_deep_empty_required" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { lambda = { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", tool_schema = { inline_payload = [{ name = "get", description = "Gets", input_schema = jsonencode({ type = "object", properties = { f = { type = "object", properties = { g = { type = "object", properties = { h = { type = "object", required = [] } } } } } } }) }] } } } } } }
  }

  expect_failures = [aws_bedrockagentcore_gateway_target.this]
}

run "rejects_schema_that_is_too_deep" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { lambda = { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", tool_schema = { inline_payload = [{ name = "get", description = "Gets", input_schema = jsonencode({ type = "object", properties = { a = { type = "array", items = { type = "array", items = { type = "array", items = { type = "array", items = { type = "array", items = { type = "array", items = { type = "string" } } } } } } } } }) }] } } } } } }
  }

  expect_failures = [aws_bedrockagentcore_gateway_target.this]
}

run "rejects_api_key_on_runtime" {
  command = plan

  variables {
    protocol_type = null
    targets       = { a = { target_configuration = { http = { agentcore_runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/support-abc" } } }, credential_provider_configuration = { api_key = { provider_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/apikeycredentialprovider/a" } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_oauth_on_inference" {
  command = plan

  variables {
    protocol_type = null
    targets       = { a = { target_configuration = { inference = { connector = { connector_id = "openai" } } }, credential_provider_configuration = { oauth = { provider_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/oauth2credentialprovider/a", scopes = [] } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_oauth_on_api_gateway" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { api_gateway = { rest_api_id = "a", stage = "b", tool_filters = [{ filter_path = "/*", methods = ["GET"] }] } } }, credential_provider_configuration = { oauth = { provider_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/oauth2credentialprovider/a", scopes = [] } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_api_key_on_smithy" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { smithy_model = { inline_payload = "{}" } } }, credential_provider_configuration = { api_key = { provider_arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:token-vault/default/apikeycredentialprovider/a" } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_caller_credentials_with_no_authorizer" {
  command = plan

  variables {
    protocol_type   = null
    authorizer_type = "NONE"
    targets         = { a = { target_configuration = { http = { agentcore_runtime = { arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:runtime/support-abc" } } }, credential_provider_configuration = { caller_iam_credentials = { service = "bedrock-agentcore" } } } }
  }

  expect_failures = [var.targets]
}

run "rejects_service_on_lambda" {
  command = plan

  variables {
    targets = { a = { target_configuration = { mcp = { lambda = { lambda_arn = "arn:aws:lambda:us-east-1:123456789012:function:orders", tool_schema = { inline_payload = [{ name = "get", description = "Gets", input_schema = jsonencode({ type = "object" }) }] } } } }, credential_provider_configuration = { gateway_iam_role = { service = "lambda" } } } }
  }

  expect_failures = [var.targets]
}

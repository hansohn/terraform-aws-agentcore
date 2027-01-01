data "aws_partition" "current" {
  count = var.create ? 1 : 0
}

data "aws_caller_identity" "current" {
  count = var.create ? 1 : 0
}

data "aws_region" "current" {
  count = var.create ? 1 : 0

  region = var.region
}

locals {
  partition  = try(data.aws_partition.current[0].partition, "")
  account_id = try(data.aws_caller_identity.current[0].account_id, "")
  region     = try(data.aws_region.current[0].region, "")

  agentcore_arn = "arn:${local.partition}:bedrock-agentcore:${local.region}:${local.account_id}"

  # AWS runs the harness on an agent runtime that it creates and names `harness_<name>`.
  runtime_name = "harness_${var.name}"

  # AWS names each log group after the runtime ID, which starts with the runtime name.
  log_group_prefix = "/aws/bedrock-agentcore/runtimes"
  log_group_arn    = "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.log_group_prefix}/${local.runtime_name}-*"

  create_iam_role = var.create && var.create_iam_role
}

################################################################################
# Harness
################################################################################

resource "aws_bedrockagentcore_harness" "this" {
  count = var.create ? 1 : 0

  region = var.region

  harness_name          = var.name
  execution_role_arn    = local.create_iam_role ? aws_iam_role.this[0].arn : var.iam_role_arn
  allowed_tools         = var.allowed_tools
  environment_variables = var.environment_variables
  max_iterations        = var.max_iterations
  max_tokens            = var.max_tokens
  timeout_seconds       = var.timeout_seconds

  truncation = var.truncation != null ? [{
    strategy = var.truncation.strategy
    config = var.truncation.sliding_window == null && var.truncation.summarization == null ? null : [{
      sliding_window = var.truncation.sliding_window != null ? [var.truncation.sliding_window] : null
      summarization  = var.truncation.summarization != null ? [var.truncation.summarization] : null
    }]
  }] : null

  dynamic "model" {
    for_each = var.model != null ? [var.model] : []

    content {
      dynamic "bedrock_model_config" {
        for_each = model.value.bedrock_model_config != null ? [model.value.bedrock_model_config] : []

        content {
          model_id          = bedrock_model_config.value.model_id
          api_format        = bedrock_model_config.value.api_format
          additional_params = bedrock_model_config.value.additional_params
          max_tokens        = bedrock_model_config.value.max_tokens
          temperature       = bedrock_model_config.value.temperature
          top_p             = bedrock_model_config.value.top_p
        }
      }

      dynamic "gemini_model_config" {
        for_each = model.value.gemini_model_config != null ? [model.value.gemini_model_config] : []

        content {
          model_id          = gemini_model_config.value.model_id
          api_key_arn       = gemini_model_config.value.api_key_arn
          additional_params = gemini_model_config.value.additional_params
          max_tokens        = gemini_model_config.value.max_tokens
          temperature       = gemini_model_config.value.temperature
          top_k             = gemini_model_config.value.top_k
          top_p             = gemini_model_config.value.top_p
        }
      }

      dynamic "litellm_model_config" {
        for_each = model.value.litellm_model_config != null ? [model.value.litellm_model_config] : []

        content {
          model_id          = litellm_model_config.value.model_id
          api_base          = litellm_model_config.value.api_base
          api_key_arn       = litellm_model_config.value.api_key_arn
          additional_params = litellm_model_config.value.additional_params
          max_tokens        = litellm_model_config.value.max_tokens
          temperature       = litellm_model_config.value.temperature
          top_p             = litellm_model_config.value.top_p
        }
      }

      dynamic "openai_model_config" {
        for_each = model.value.openai_model_config != null ? [model.value.openai_model_config] : []

        content {
          model_id          = openai_model_config.value.model_id
          api_key_arn       = openai_model_config.value.api_key_arn
          api_format        = openai_model_config.value.api_format
          additional_params = openai_model_config.value.additional_params
          max_tokens        = openai_model_config.value.max_tokens
          temperature       = openai_model_config.value.temperature
          top_p             = openai_model_config.value.top_p
        }
      }
    }
  }

  system_prompt {
    text = var.system_prompt
  }

  dynamic "tool" {
    for_each = local.tools

    content {
      name = tool.value.name != null ? tool.value.name : tool.key
      type = tool.value.type

      # Without `config`, AWS uses its own browser or code interpreter.
      dynamic "config" {
        for_each = (
          tool.value.type == "agentcore_browser" ? tool.value.agentcore_browser.browser_arn != null :
          tool.value.type == "agentcore_code_interpreter" ? tool.value.agentcore_code_interpreter.code_interpreter_arn != null :
          true
        ) ? [tool.value] : []

        content {
          dynamic "agentcore_browser" {
            for_each = config.value.agentcore_browser != null ? [config.value.agentcore_browser] : []

            content {
              browser_arn = agentcore_browser.value.browser_arn
            }
          }

          dynamic "agentcore_code_interpreter" {
            for_each = config.value.agentcore_code_interpreter != null ? [config.value.agentcore_code_interpreter] : []

            content {
              code_interpreter_arn = agentcore_code_interpreter.value.code_interpreter_arn
            }
          }

          dynamic "agentcore_gateway" {
            for_each = config.value.agentcore_gateway != null ? [config.value.agentcore_gateway] : []

            content {
              gateway_arn = agentcore_gateway.value.gateway_arn

              outbound_auth {
                aws_iam = agentcore_gateway.value.outbound_auth.aws_iam
                none    = agentcore_gateway.value.outbound_auth.none

                dynamic "oauth" {
                  for_each = agentcore_gateway.value.outbound_auth.oauth != null ? [agentcore_gateway.value.outbound_auth.oauth] : []

                  content {
                    provider_arn       = oauth.value.provider_arn
                    scopes             = oauth.value.scopes
                    grant_type         = oauth.value.grant_type
                    custom_parameters  = oauth.value.custom_parameters
                    default_return_url = oauth.value.default_return_url
                  }
                }
              }
            }
          }

          dynamic "inline_function" {
            for_each = config.value.inline_function != null ? [config.value.inline_function] : []

            content {
              description  = inline_function.value.description
              input_schema = inline_function.value.input_schema
            }
          }

          dynamic "remote_mcp" {
            for_each = config.value.remote_mcp != null ? [config.value.remote_mcp] : []

            content {
              url     = remote_mcp.value.url
              headers = length(remote_mcp.value.headers) > 0 ? remote_mcp.value.headers : null
            }
          }
        }
      }
    }
  }

  dynamic "skill" {
    for_each = var.skills

    content {
      path = skill.value.path

      dynamic "aws_skills" {
        for_each = skill.value.aws_skills != null ? [skill.value.aws_skills] : []

        content {
          paths = aws_skills.value.paths
        }
      }

      dynamic "git" {
        for_each = skill.value.git != null ? [skill.value.git] : []

        content {
          url  = git.value.url
          path = git.value.path

          dynamic "auth" {
            for_each = git.value.auth != null ? [git.value.auth] : []

            content {
              credential_arn = auth.value.credential_arn
              username       = auth.value.username
            }
          }
        }
      }

      dynamic "s3" {
        for_each = skill.value.s3 != null ? [skill.value.s3] : []

        content {
          uri = s3.value.uri
        }
      }
    }
  }

  dynamic "memory" {
    for_each = var.memory != null ? [var.memory] : []

    content {
      dynamic "agentcore_memory_configuration" {
        for_each = memory.value.agentcore_memory_configuration != null ? [memory.value.agentcore_memory_configuration] : []

        content {
          arn            = agentcore_memory_configuration.value.arn
          actor_id       = agentcore_memory_configuration.value.actor_id
          messages_count = agentcore_memory_configuration.value.messages_count

          dynamic "retrieval_config" {
            for_each = agentcore_memory_configuration.value.retrieval_config != null ? [agentcore_memory_configuration.value.retrieval_config] : []

            content {
              map_block_key   = retrieval_config.value.namespace_path
              relevance_score = retrieval_config.value.relevance_score
              strategy_id     = retrieval_config.value.strategy_id
              top_k           = retrieval_config.value.top_k
            }
          }
        }
      }

      dynamic "disabled" {
        for_each = memory.value.disabled ? [1] : []

        content {}
      }

      dynamic "managed_memory_configuration" {
        for_each = memory.value.managed_memory_configuration != null ? [memory.value.managed_memory_configuration] : []

        content {
          encryption_key_arn    = managed_memory_configuration.value.encryption_key_arn
          event_expiry_duration = managed_memory_configuration.value.event_expiry_duration
          strategies            = managed_memory_configuration.value.strategies
        }
      }
    }
  }

  # AWS keeps the last environment when this block is removed, so the module always sends it.
  environment {
    agentcore_runtime_environment {
      lifecycle_configuration = [{
        idle_runtime_session_timeout = (
          var.lifecycle_configuration.idle_runtime_session_timeout != null
          ? var.lifecycle_configuration.idle_runtime_session_timeout
          : min(900, var.lifecycle_configuration.max_lifetime)
        )
        max_lifetime = var.lifecycle_configuration.max_lifetime
      }]

      network_configuration {
        network_mode = var.network_configuration.network_mode

        dynamic "network_mode_config" {
          for_each = var.network_configuration.network_mode_config != null ? [var.network_configuration.network_mode_config] : []

          content {
            security_groups = network_mode_config.value.security_groups
            subnets         = network_mode_config.value.subnets
          }
        }
      }

      dynamic "filesystem_configuration" {
        for_each = var.filesystem_configuration

        content {
          dynamic "session_storage" {
            for_each = filesystem_configuration.value.session_storage != null ? [filesystem_configuration.value.session_storage] : []

            content {
              mount_path = session_storage.value.mount_path
            }
          }

          dynamic "s3_files_access_point" {
            for_each = filesystem_configuration.value.s3_files_access_point != null ? [filesystem_configuration.value.s3_files_access_point] : []

            content {
              access_point_arn = s3_files_access_point.value.access_point_arn
              mount_path       = s3_files_access_point.value.mount_path
            }
          }

          dynamic "efs_access_point" {
            for_each = filesystem_configuration.value.efs_access_point != null ? [filesystem_configuration.value.efs_access_point] : []

            content {
              access_point_arn = efs_access_point.value.access_point_arn
              mount_path       = efs_access_point.value.mount_path
            }
          }
        }
      }
    }
  }

  dynamic "environment_artifact" {
    for_each = var.container_configuration != null ? [var.container_configuration] : []

    content {
      container_configuration {
        container_uri = environment_artifact.value.container_uri
      }
    }
  }

  dynamic "authorizer_configuration" {
    for_each = var.authorizer_configuration != null ? [var.authorizer_configuration.custom_jwt_authorizer] : []
    iterator = jwt

    content {
      custom_jwt_authorizer {
        discovery_url    = jwt.value.discovery_url
        allowed_audience = jwt.value.allowed_audience
        allowed_clients  = jwt.value.allowed_clients
        allowed_scopes   = jwt.value.allowed_scopes

        dynamic "allowed_workload_configuration" {
          for_each = jwt.value.allowed_workload_configuration != null ? [jwt.value.allowed_workload_configuration] : []

          content {
            workload_identities = allowed_workload_configuration.value.workload_identities

            dynamic "hosting_environment" {
              for_each = allowed_workload_configuration.value.hosting_environments

              content {
                arn = hosting_environment.value
              }
            }
          }
        }

        dynamic "custom_claim" {
          for_each = jwt.value.custom_claims

          content {
            inbound_token_claim_name       = custom_claim.value.inbound_token_claim_name
            inbound_token_claim_value_type = custom_claim.value.inbound_token_claim_value_type

            authorizing_claim_match_value {
              claim_match_operator = custom_claim.value.claim_match_operator

              claim_match_value {
                match_value_string      = custom_claim.value.match_value_string
                match_value_string_list = custom_claim.value.match_value_string_list
              }
            }
          }
        }

        dynamic "private_endpoint" {
          for_each = jwt.value.private_endpoint != null ? [jwt.value.private_endpoint] : []

          content {
            dynamic "managed_vpc_resource" {
              for_each = private_endpoint.value.managed_vpc_resource != null ? [private_endpoint.value.managed_vpc_resource] : []

              content {
                endpoint_ip_address_type = managed_vpc_resource.value.endpoint_ip_address_type
                routing_domain           = managed_vpc_resource.value.routing_domain
                security_group_ids       = managed_vpc_resource.value.security_group_ids
                subnet_ids               = managed_vpc_resource.value.subnet_ids
                tags                     = managed_vpc_resource.value.tags
                vpc_identifier           = managed_vpc_resource.value.vpc_identifier
              }
            }

            dynamic "self_managed_lattice_resource" {
              for_each = private_endpoint.value.self_managed_lattice_resource != null ? [private_endpoint.value.self_managed_lattice_resource] : []

              content {
                resource_configuration_identifier = self_managed_lattice_resource.value.resource_configuration_identifier
              }
            }
          }
        }

        dynamic "private_endpoint_overrides" {
          for_each = jwt.value.private_endpoint_overrides

          content {
            domain = private_endpoint_overrides.key

            private_endpoint {
              dynamic "managed_vpc_resource" {
                for_each = private_endpoint_overrides.value.managed_vpc_resource != null ? [private_endpoint_overrides.value.managed_vpc_resource] : []

                content {
                  endpoint_ip_address_type = managed_vpc_resource.value.endpoint_ip_address_type
                  routing_domain           = managed_vpc_resource.value.routing_domain
                  security_group_ids       = managed_vpc_resource.value.security_group_ids
                  subnet_ids               = managed_vpc_resource.value.subnet_ids
                  tags                     = managed_vpc_resource.value.tags
                  vpc_identifier           = managed_vpc_resource.value.vpc_identifier
                }
              }

              dynamic "self_managed_lattice_resource" {
                for_each = private_endpoint_overrides.value.self_managed_lattice_resource != null ? [private_endpoint_overrides.value.self_managed_lattice_resource] : []

                content {
                  resource_configuration_identifier = self_managed_lattice_resource.value.resource_configuration_identifier
                }
              }
            }
          }
        }
      }
    }
  }

  dynamic "timeouts" {
    for_each = var.timeouts != null ? [var.timeouts] : []

    content {
      create = timeouts.value.create
      update = timeouts.value.update
      delete = timeouts.value.delete
    }
  }

  tags = var.tags

  # AWS pulls the image with this role at creation, so the policy must exist first.
  depends_on = [aws_iam_role_policy.this]
}

################################################################################
# IAM Role
################################################################################

locals {
  tools = {
    for k, v in var.tools : k => merge(v, {
      type = one([for t in ["agentcore_browser", "agentcore_code_interpreter", "agentcore_gateway", "inline_function", "remote_mcp"] : t if v[t] != null])
    })
  }

  bedrock_model    = try(var.model.bedrock_model_config, null)
  bedrock_model_id = local.bedrock_model != null ? local.bedrock_model.model_id : ""

  # These API formats use the Bedrock Mantle endpoint, which has its own IAM actions.
  use_mantle = local.bedrock_model != null ? contains(["responses", "chat_completions"], coalesce(local.bedrock_model.api_format, "converse_stream")) : false

  # An inference profile ID is a geography and a model ID, such as `us.amazon.nova-micro-v1:0`.
  profile_model_id = try(regex("^(?:global|apac|us-gov|[a-z]{2})\\.(.+)$", local.bedrock_model_id)[0], null)

  # A profile can use the model in other Regions, so the Region of the model is a wildcard.
  derived_model_arns = (
    local.bedrock_model == null || local.use_mantle ? [] :
    startswith(local.bedrock_model_id, "arn:") ? [local.bedrock_model_id] :
    local.profile_model_id != null ? [
      "arn:${local.partition}:bedrock:${local.region}:${local.account_id}:inference-profile/${local.bedrock_model_id}",
      "arn:${local.partition}:bedrock:*::foundation-model/${local.profile_model_id}",
    ] :
    ["arn:${local.partition}:bedrock:${local.region}::foundation-model/${local.bedrock_model_id}"]
  )

  model_arns = var.iam_role_model_arns != null ? var.iam_role_model_arns : local.derived_model_arns

  # Parts of "<account>.dkr.ecr.<region>.<suffix>/<repository>[:tag|@digest]".
  image = var.container_configuration != null ? try(
    regex("^(?P<account>[0-9]{12})\\.dkr\\.ecr\\.(?P<region>[a-z0-9-]+)\\.[a-z0-9.]+/(?P<repository>[^:@]+)", var.container_configuration.container_uri),
    null
  ) : null

  # AWS keeps its own image in ECR Public, and in a private repository for VPC mode.
  image_repository_arns = (
    var.container_configuration != null ? ["arn:${local.partition}:ecr:${local.image.region}:${local.image.account}:repository/${local.image.repository}"] :
    var.network_configuration.network_mode == "VPC" ? ["arn:${local.partition}:ecr:${local.region}:*:repository/harness-*"] :
    []
  )

  # Without `memory`, AWS creates a managed memory. Its name starts with the harness name.
  memory_arns = (
    try(var.memory.disabled, false) ? [] :
    try(var.memory.agentcore_memory_configuration, null) != null ? [var.memory.agentcore_memory_configuration.arn] :
    ["${local.agentcore_arn}:memory/${var.name}-*"]
  )

  browser_arns = distinct([
    for v in local.tools : v.agentcore_browser.browser_arn != null ? v.agentcore_browser.browser_arn : "arn:${local.partition}:bedrock-agentcore:${local.region}:aws:browser/*"
    if v.type == "agentcore_browser"
  ])
  code_interpreter_arns = distinct([
    for v in local.tools : v.agentcore_code_interpreter.code_interpreter_arn != null ? v.agentcore_code_interpreter.code_interpreter_arn : "arn:${local.partition}:bedrock-agentcore:${local.region}:aws:code-interpreter/*"
    if v.type == "agentcore_code_interpreter"
  ])

  gateways     = [for v in local.tools : v.agentcore_gateway if v.type == "agentcore_gateway"]
  gateway_arns = distinct([for v in local.gateways : v.gateway_arn if v.outbound_auth.aws_iam == true])

  api_key_provider_arns = distinct([
    for v in concat(
      [
        try(var.model.gemini_model_config.api_key_arn, null),
        try(var.model.litellm_model_config.api_key_arn, null),
        try(var.model.openai_model_config.api_key_arn, null),
      ],
      [for s in var.skills : try(s.git.auth.credential_arn, null)],
      # AWS replaces "${<provider ARN>}" in a header with the API key.
      flatten([for t in local.tools : [for h in values(t.remote_mcp.headers) : regexall("\\$\\{(arn:[^}]+)\\}", h)] if t.type == "remote_mcp"]),
    ) : v if v != null
  ])
  oauth2_provider_arns = distinct([for v in local.gateways : v.outbound_auth.oauth.provider_arn if v.outbound_auth.oauth != null])

  # AgentCore keeps each credential in a secret that is named after the provider.
  secret_arns = distinct(concat(
    [for v in local.api_key_provider_arns : "arn:${local.partition}:secretsmanager:${local.region}:${local.account_id}:secret:bedrock-agentcore-identity!default/apikey/${reverse(split("/", v))[0]}-*"],
    [for v in local.oauth2_provider_arns : "arn:${local.partition}:secretsmanager:${local.region}:${local.account_id}:secret:bedrock-agentcore-identity!default/oauth2/${reverse(split("/", v))[0]}-*"],
    var.iam_role_secret_arns,
  ))

  workload_identity_arns = [
    "${local.agentcore_arn}:workload-identity-directory/default",
    "${local.agentcore_arn}:workload-identity-directory/default/workload-identity/${local.runtime_name}-*",
  ]

  skill_uris = distinct([for v in var.skills : trimprefix(v.s3.uri, "s3://") if v.s3 != null])

  mounts = concat(
    [for v in var.filesystem_configuration : {
      service          = "s3files"
      access_point_arn = v.s3_files_access_point.access_point_arn
      file_system_arn  = split("/access-point/", v.s3_files_access_point.access_point_arn)[0]
      read_only        = v.s3_files_access_point.read_only
    } if v.s3_files_access_point != null],
    [for v in var.filesystem_configuration : {
      service          = "elasticfilesystem"
      access_point_arn = v.efs_access_point.access_point_arn
      file_system_arn  = v.efs_access_point.file_system_arn
      read_only        = v.efs_access_point.read_only
    } if v.efs_access_point != null],
  )
}

data "aws_iam_policy_document" "assume_role" {
  count = local.create_iam_role ? 1 : 0

  statement {
    sid     = "AgentCoreAssumeRole"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["bedrock-agentcore.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["${local.agentcore_arn}:*"]
    }
  }
}

resource "aws_iam_role" "this" {
  count = local.create_iam_role ? 1 : 0

  name        = var.iam_role_use_name_prefix ? null : var.iam_role_name
  name_prefix = var.iam_role_use_name_prefix ? "${var.iam_role_name}-" : null
  path        = var.iam_role_path
  description = var.iam_role_description

  assume_role_policy    = data.aws_iam_policy_document.assume_role[0].json
  permissions_boundary  = var.iam_role_permissions_boundary
  force_detach_policies = true

  tags = merge(var.tags, var.iam_role_tags)
}

data "aws_iam_policy_document" "this" {
  count = local.create_iam_role ? 1 : 0

  # A statement below replaces a source statement that has the same `sid`, so each `sid`
  # starts with `AgentCore`.
  source_policy_documents = var.source_iam_role_policy_documents

  # `PutResourcePolicy` lets AgentCore send the spans of the agent to its own log group.
  statement {
    sid       = "AgentCoreLogGroups"
    actions   = ["logs:CreateLogGroup", "logs:DescribeLogStreams", "logs:PutResourcePolicy"]
    resources = [local.log_group_arn]
  }

  statement {
    sid       = "AgentCoreLogStreams"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${local.log_group_arn}:log-stream:*"]
  }

  statement {
    sid       = "AgentCoreDescribeLogGroups"
    actions   = ["logs:DescribeLogGroups"]
    resources = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:*"]
  }

  # These actions do not support resource-level permissions.
  statement {
    sid = "AgentCoreTraces"
    actions = [
      "xray:GetSamplingRules",
      "xray:GetSamplingTargets",
      "xray:PutTelemetryRecords",
      "xray:PutTraceSegments",
    ]
    resources = ["*"]
  }

  statement {
    sid       = "AgentCoreMetrics"
    actions   = ["cloudwatch:PutMetricData"]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "cloudwatch:namespace"
      values   = ["bedrock-agentcore"]
    }
  }

  dynamic "statement" {
    for_each = length(local.image_repository_arns) > 0 ? [1] : []

    content {
      sid       = "AgentCorePullImage"
      actions   = ["ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
      resources = local.image_repository_arns
    }
  }

  dynamic "statement" {
    for_each = length(local.image_repository_arns) > 0 ? [1] : []

    content {
      sid       = "AgentCoreRegistryToken"
      actions   = ["ecr:GetAuthorizationToken"]
      resources = ["*"]
    }
  }

  # These actions do not support resource-level permissions.
  dynamic "statement" {
    for_each = length(local.image_repository_arns) == 0 ? [1] : []

    content {
      sid       = "AgentCorePublicRegistryToken"
      actions   = ["ecr-public:GetAuthorizationToken", "sts:GetServiceBearerToken"]
      resources = ["*"]
    }
  }

  dynamic "statement" {
    for_each = length(local.model_arns) > 0 ? [1] : []

    content {
      sid       = "AgentCoreInvokeModels"
      actions   = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
      resources = local.model_arns
    }
  }

  dynamic "statement" {
    for_each = local.use_mantle ? [1] : []

    content {
      sid       = "AgentCoreMantleInference"
      actions   = ["bedrock-mantle:CreateInference"]
      resources = ["arn:${local.partition}:bedrock-mantle:${local.region}:${local.account_id}:project/default"]
    }
  }

  # This action does not support resource-level permissions.
  dynamic "statement" {
    for_each = local.use_mantle ? [1] : []

    content {
      sid       = "AgentCoreMantleToken"
      actions   = ["bedrock-mantle:CallWithBearerToken"]
      resources = ["*"]
    }
  }

  dynamic "statement" {
    for_each = length(local.memory_arns) > 0 ? [1] : []

    content {
      sid = "AgentCoreMemory"
      actions = [
        "bedrock-agentcore:CreateEvent",
        "bedrock-agentcore:DeleteEvent",
        "bedrock-agentcore:GetEvent",
        "bedrock-agentcore:ListEvents",
        "bedrock-agentcore:RetrieveMemoryRecords",
      ]
      resources = local.memory_arns
    }
  }

  dynamic "statement" {
    for_each = length(local.browser_arns) > 0 ? [1] : []

    content {
      sid = "AgentCoreBrowser"
      actions = [
        "bedrock-agentcore:ConnectBrowserAutomationStream",
        "bedrock-agentcore:ConnectBrowserLiveViewStream",
        "bedrock-agentcore:GetBrowserSession",
        "bedrock-agentcore:ListBrowserSessions",
        "bedrock-agentcore:StartBrowserSession",
        "bedrock-agentcore:StopBrowserSession",
        "bedrock-agentcore:UpdateBrowserStream",
      ]
      resources = local.browser_arns
    }
  }

  dynamic "statement" {
    for_each = length(local.code_interpreter_arns) > 0 ? [1] : []

    content {
      sid = "AgentCoreCodeInterpreter"
      actions = [
        "bedrock-agentcore:GetCodeInterpreterSession",
        "bedrock-agentcore:InvokeCodeInterpreter",
        "bedrock-agentcore:ListCodeInterpreterSessions",
        "bedrock-agentcore:StartCodeInterpreterSession",
        "bedrock-agentcore:StopCodeInterpreterSession",
      ]
      resources = local.code_interpreter_arns
    }
  }

  dynamic "statement" {
    for_each = length(local.gateway_arns) > 0 ? [1] : []

    content {
      sid       = "AgentCoreInvokeGateways"
      actions   = ["bedrock-agentcore:InvokeGateway"]
      resources = local.gateway_arns
    }
  }

  statement {
    sid       = "AgentCoreWorkloadAccessToken"
    actions   = ["bedrock-agentcore:GetWorkloadAccessToken", "bedrock-agentcore:GetWorkloadAccessTokenForJWT"]
    resources = local.workload_identity_arns
  }

  dynamic "statement" {
    for_each = length(local.api_key_provider_arns) > 0 ? [1] : []

    content {
      sid       = "AgentCoreApiKeys"
      actions   = ["bedrock-agentcore:GetResourceApiKey"]
      resources = concat(local.workload_identity_arns, ["${local.agentcore_arn}:token-vault/default"], local.api_key_provider_arns)
    }
  }

  dynamic "statement" {
    for_each = length(local.oauth2_provider_arns) > 0 ? [1] : []

    content {
      sid       = "AgentCoreOauth2Tokens"
      actions   = ["bedrock-agentcore:GetResourceOauth2Token"]
      resources = concat(local.workload_identity_arns, ["${local.agentcore_arn}:token-vault/default"], local.oauth2_provider_arns)
    }
  }

  dynamic "statement" {
    for_each = length(local.secret_arns) > 0 ? [1] : []

    content {
      sid       = "AgentCoreCredentialSecrets"
      actions   = ["secretsmanager:GetSecretValue"]
      resources = local.secret_arns
    }
  }

  dynamic "statement" {
    for_each = length(local.skill_uris) > 0 ? [1] : []

    content {
      sid       = "AgentCoreReadSkills"
      actions   = ["s3:GetObject"]
      resources = [for v in local.skill_uris : "arn:${local.partition}:s3:::${v}*"]
    }
  }

  dynamic "statement" {
    for_each = length(local.skill_uris) > 0 ? [1] : []

    content {
      sid       = "AgentCoreListSkills"
      actions   = ["s3:ListBucket"]
      resources = distinct([for v in local.skill_uris : "arn:${local.partition}:s3:::${split("/", v)[0]}"])
    }
  }

  # The mount statements have no `sid`, because each must be unique.
  dynamic "statement" {
    for_each = local.mounts

    content {
      actions   = concat(["${statement.value.service}:ClientMount"], statement.value.read_only ? [] : ["${statement.value.service}:ClientWrite"])
      resources = [statement.value.file_system_arn]

      condition {
        test     = "ArnEquals"
        variable = "${statement.value.service}:AccessPointArn"
        values   = [statement.value.access_point_arn]
      }
    }
  }

  # AgentCore checks the access point when it creates the runtime.
  dynamic "statement" {
    for_each = local.mounts

    content {
      actions   = [statement.value.service == "s3files" ? "s3files:GetAccessPoint" : "elasticfilesystem:DescribeAccessPoints"]
      resources = [statement.value.file_system_arn, statement.value.access_point_arn]
    }
  }

  # A runtime outside your VPC mounts the file system through a regional endpoint.
  dynamic "statement" {
    for_each = var.network_configuration.network_mode == "PUBLIC" ? local.mounts : []

    content {
      actions = concat(
        ["${statement.value.service}:CreateMountSession", "${statement.value.service}-endpoint:ClientMount"],
        statement.value.read_only ? [] : ["${statement.value.service}-endpoint:ClientWrite"],
      )
      resources = [statement.value.file_system_arn, statement.value.access_point_arn]
    }
  }
}

resource "aws_iam_role_policy" "this" {
  count = local.create_iam_role ? 1 : 0

  name   = "harness"
  role   = aws_iam_role.this[0].id
  policy = data.aws_iam_policy_document.this[0].json
}

variable "create" {
  description = "Determines whether resources will be created (affects all resources)"
  type        = bool
  default     = true
}

variable "region" {
  description = "Region where the resource(s) will be managed. Defaults to the Region set in the provider configuration"
  type        = string
  default     = null
}

variable "tags" {
  description = "A map of tags to add to all resources"
  type        = map(string)
  default     = {}
}

################################################################################
# Harness
################################################################################

variable "name" {
  description = "Name of the harness. Use letters, numbers and underscores only. Changing this forces a new harness"
  type        = string
  default     = ""

  validation {
    condition     = !var.create || can(regex("^[a-zA-Z][a-zA-Z0-9_]{0,39}$", var.name))
    error_message = "`name` is required when `create` is `true`. It must start with a letter, contain only letters, numbers and underscores, and have at most 40 characters."
  }
}

variable "model" {
  description = "Model that the agent uses. Set exactly one of the configurations. Each `api_key_arn` is the ARN of an API key credential provider of AgentCore Identity. `additional_params` is a JSON string. With `api_format` `responses` or `chat_completions`, Bedrock models use the Bedrock Mantle endpoint"
  type = object({
    bedrock_model_config = optional(object({
      model_id          = string
      api_format        = optional(string)
      additional_params = optional(string)
      max_tokens        = optional(number)
      temperature       = optional(number)
      top_p             = optional(number)
    }))
    gemini_model_config = optional(object({
      model_id          = string
      api_key_arn       = string
      additional_params = optional(string)
      max_tokens        = optional(number)
      temperature       = optional(number)
      top_k             = optional(number)
      top_p             = optional(number)
    }))
    litellm_model_config = optional(object({
      model_id          = string
      api_base          = optional(string)
      api_key_arn       = optional(string)
      additional_params = optional(string)
      max_tokens        = optional(number)
      temperature       = optional(number)
      top_p             = optional(number)
    }))
    openai_model_config = optional(object({
      model_id          = string
      api_key_arn       = string
      api_format        = optional(string)
      additional_params = optional(string)
      max_tokens        = optional(number)
      temperature       = optional(number)
      top_p             = optional(number)
    }))
  })
  default = null

  validation {
    condition     = !var.create || var.model != null
    error_message = "`model` is required when `create` is `true`."
  }

  validation {
    condition     = var.model == null || length([for v in values(coalesce(var.model, {})) : v if v != null]) == 1
    error_message = "`model` must set exactly one of `bedrock_model_config`, `gemini_model_config`, `litellm_model_config` and `openai_model_config`."
  }

  validation {
    condition = alltrue([
      for v in [
        try(var.model.gemini_model_config.api_key_arn, null),
        try(var.model.litellm_model_config.api_key_arn, null),
        try(var.model.openai_model_config.api_key_arn, null),
      ] : v == null ? true : can(regex(":apikeycredentialprovider/", v))
    ])
    error_message = "`api_key_arn` must be the ARN of an API key credential provider of AgentCore Identity, not of a secret."
  }
}

variable "system_prompt" {
  description = "Instructions for the agent"
  type        = string
  default     = null

  validation {
    condition     = !var.create || try(length(var.system_prompt) > 0, false)
    error_message = "`system_prompt` is required when `create` is `true`."
  }
}

variable "tools" {
  description = "A map of tools for the agent. The key is the default `name`. Each entry sets exactly one tool type. `agentcore_browser = {}` and `agentcore_code_interpreter = {}` use the ones that AWS manages. A gateway uses IAM by default. In `headers`, `$${<ARN of an API key credential provider>}` is replaced with the API key. `input_schema` is a JSON string. Your code runs an `inline_function`, not AWS"
  type = map(object({
    name = optional(string)
    agentcore_browser = optional(object({
      browser_arn = optional(string)
    }))
    agentcore_code_interpreter = optional(object({
      code_interpreter_arn = optional(string)
    }))
    agentcore_gateway = optional(object({
      gateway_arn = string
      outbound_auth = optional(object({
        aws_iam = optional(bool)
        none    = optional(bool)
        oauth = optional(object({
          provider_arn       = string
          scopes             = list(string)
          grant_type         = optional(string)
          custom_parameters  = optional(map(string))
          default_return_url = optional(string)
        }))
      }), { aws_iam = true })
    }))
    inline_function = optional(object({
      description  = string
      input_schema = string
    }))
    remote_mcp = optional(object({
      url     = string
      headers = optional(map(string), {})
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k, v in var.tools : can(regex("^[a-zA-Z0-9_-]{1,64}$", v.name != null ? v.name : k))])
    error_message = "Each tool name must have 1 to 64 letters, numbers, underscores and hyphens."
  }

  validation {
    condition     = length(distinct([for k, v in var.tools : v.name != null ? v.name : k])) == length(var.tools)
    error_message = "Each tool must have a different name."
  }

  validation {
    condition = alltrue([
      for v in var.tools : length([
        for t in [v.agentcore_browser != null, v.agentcore_code_interpreter != null, v.agentcore_gateway != null, v.inline_function != null, v.remote_mcp != null] : t if t
      ]) == 1
    ])
    error_message = "Each tool must set exactly one of `agentcore_browser`, `agentcore_code_interpreter`, `agentcore_gateway`, `inline_function` and `remote_mcp`."
  }

  validation {
    condition = alltrue([
      for v in var.tools : v.agentcore_gateway == null ? true : length([
        for a in [v.agentcore_gateway.outbound_auth.aws_iam == true, v.agentcore_gateway.outbound_auth.none == true, v.agentcore_gateway.outbound_auth.oauth != null] : a if a
      ]) == 1 && v.agentcore_gateway.outbound_auth.aws_iam != false && v.agentcore_gateway.outbound_auth.none != false
    ])
    error_message = "`outbound_auth` must set exactly one of `aws_iam = true`, `none = true` and `oauth`."
  }

  validation {
    condition     = alltrue([for v in var.tools : try(v.agentcore_gateway.outbound_auth.oauth.grant_type, null) != "AUTHORIZATION_CODE"])
    error_message = "A harness does not support the `AUTHORIZATION_CODE` grant type for a gateway."
  }
}

variable "allowed_tools" {
  description = "Tools that the model can select. Use `shell` for a built-in tool, `@<name>` for a tool in `tools` and `@<name>/<tool>` for one tool of a gateway or MCP server. By default, AWS allows all tools in `tools` and most built-in tools, which include a shell and file access"
  type        = list(string)
  default     = null

  validation {
    condition     = var.allowed_tools == null || alltrue([for v in coalesce(var.allowed_tools, []) : can(regex("^(\\*|@?[^/]+(/[^/]+)?)$", v)) && length(v) <= 64])
    error_message = "Each entry of `allowed_tools` must be `*`, `<name>`, `@<name>` or `@<name>/<tool>`, and have at most 64 characters."
  }
}

variable "skills" {
  description = "Skills for the agent. Each entry sets exactly one source. `path` is a directory in the container image. `aws_skills = {}` adds all the skills that AWS manages, and its `paths` are patterns such as `core-skills/*`. `credential_arn` is the ARN of an API key credential provider that has an access token"
  type = list(object({
    path = optional(string)
    aws_skills = optional(object({
      paths = optional(list(string))
    }))
    git = optional(object({
      url  = string
      path = optional(string)
      auth = optional(object({
        credential_arn = string
        username       = optional(string, "oauth2")
      }))
    }))
    s3 = optional(object({
      uri = string
    }))
  }))
  default  = []
  nullable = false

  validation {
    condition = alltrue([
      for v in var.skills : length([for s in [v.path != null, v.aws_skills != null, v.git != null, v.s3 != null] : s if s]) == 1
    ])
    error_message = "Each skill must set exactly one of `path`, `aws_skills`, `git` and `s3`."
  }

  validation {
    condition     = alltrue([for v in var.skills : v.s3 == null ? true : can(regex("^s3://[^/]+/.+", v.s3.uri))])
    error_message = "Each `uri` must have a bucket and a prefix, such as `s3://my-bucket/skills/`."
  }
}

variable "memory" {
  description = "Memory of the agent. Set exactly one of the options. By default, AWS creates a managed memory with the strategies `SEMANTIC` and `SUMMARIZATION`, which has a cost. For `agentcore_memory_configuration`, set `retrieval_config` if the memory has strategies. Changing `encryption_key_arn` is not supported by AWS"
  type = object({
    disabled = optional(bool, false)
    agentcore_memory_configuration = optional(object({
      arn            = string
      actor_id       = optional(string)
      messages_count = optional(number)
      retrieval_config = optional(object({
        namespace_path  = string
        relevance_score = optional(number, 0.2)
        strategy_id     = optional(string)
        top_k           = optional(number, 10)
      }))
    }))
    managed_memory_configuration = optional(object({
      encryption_key_arn    = optional(string)
      event_expiry_duration = optional(number)
      strategies            = optional(set(string))
    }))
  })
  default = null

  validation {
    condition = var.memory == null || length([
      for v in [try(var.memory.disabled, false), try(var.memory.agentcore_memory_configuration, null) != null, try(var.memory.managed_memory_configuration, null) != null] : v if v
    ]) == 1
    error_message = "`memory` must set exactly one of `disabled = true`, `agentcore_memory_configuration` and `managed_memory_configuration`."
  }

  validation {
    condition     = alltrue([for v in try(coalesce(var.memory.managed_memory_configuration.strategies, []), []) : contains(["EPISODIC", "SEMANTIC", "SUMMARIZATION", "USER_PREFERENCE"], v)])
    error_message = "Each strategy must be `EPISODIC`, `SEMANTIC`, `SUMMARIZATION` or `USER_PREFERENCE`."
  }

  validation {
    condition     = try(length(var.memory.managed_memory_configuration.strategies) > 0, true)
    error_message = "`strategies` must have at least one strategy. To use the defaults, leave it out."
  }
}

variable "truncation" {
  description = "How the harness shortens a long conversation. `strategy` is `sliding_window`, `summarization` or `none`. `sliding_window` and `summarization` need the configuration with the same name, for which `summarization = {}` uses the defaults of AWS"
  type = object({
    strategy = string
    sliding_window = optional(object({
      messages_count = number
    }))
    summarization = optional(object({
      preserve_recent_messages    = optional(number, 10)
      summarization_system_prompt = optional(string)
      summary_ratio               = optional(number, 0.3)
    }))
  })
  default = null

  validation {
    condition     = var.truncation == null || contains(["none", "sliding_window", "summarization"], try(var.truncation.strategy, ""))
    error_message = "`strategy` must be `sliding_window`, `summarization` or `none`."
  }

  validation {
    condition = (
      (try(var.truncation.sliding_window, null) != null) == (try(var.truncation.strategy, "") == "sliding_window") &&
      (try(var.truncation.summarization, null) != null) == (try(var.truncation.strategy, "") == "summarization")
    )
    error_message = "Set the configuration of the `strategy` that you use, and no other. For `summarization`, `{}` uses the defaults."
  }
}

variable "max_iterations" {
  description = "Maximum number of steps for each invocation. AWS uses 75 by default"
  type        = number
  default     = null
}

variable "max_tokens" {
  description = "Maximum number of output tokens for each invocation, across all model calls. AWS sets no limit by default"
  type        = number
  default     = null
}

variable "timeout_seconds" {
  description = "Maximum time for each invocation, in seconds. AWS uses 3600 by default"
  type        = number
  default     = null
}

variable "container_configuration" {
  description = "Container image that the agent works in, for your own tools and packages. `container_uri` is an image in Amazon ECR or ECR Public. AWS uses its own image by default"
  type = object({
    container_uri = string
  })
  default = null

  validation {
    condition     = var.container_configuration == null || can(regex("^([0-9]{12}\\.dkr\\.ecr\\.[a-z0-9-]+\\.[a-z0-9.]+|public\\.ecr\\.aws)/[^:@]+([:@].+)?$", var.container_configuration.container_uri))
    error_message = "`container_uri` must be an image in Amazon ECR or ECR Public, such as `123456789012.dkr.ecr.us-east-1.amazonaws.com/agent:v1`."
  }
}

variable "environment_variables" {
  description = "Environment variables for the agent. Do not put secrets here, because they are readable in the harness configuration and in the Terraform state. To remove all variables, use `{}`"
  type        = map(string)
  default     = null
}

variable "network_configuration" {
  description = "Network of the agent. `PUBLIC` gives the agent internet access. `VPC` connects it to your subnets and requires `network_mode_config`"
  type = object({
    network_mode = optional(string, "PUBLIC")
    network_mode_config = optional(object({
      security_groups = set(string)
      subnets         = set(string)
    }))
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["PUBLIC", "VPC"], var.network_configuration.network_mode)
    error_message = "`network_mode` must be `PUBLIC` or `VPC`."
  }

  validation {
    condition     = (var.network_configuration.network_mode == "VPC") == (var.network_configuration.network_mode_config != null)
    error_message = "`network_mode_config` is required when `network_mode` is `VPC`, and does not apply when it is `PUBLIC`."
  }
}

variable "lifecycle_configuration" {
  description = "Session limits in seconds. `idle_runtime_session_timeout` defaults to 900, or to `max_lifetime` if that is lower. `max_lifetime` defaults to 28800"
  type = object({
    idle_runtime_session_timeout = optional(number)
    max_lifetime                 = optional(number, 28800)
  })
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for v in [var.lifecycle_configuration.idle_runtime_session_timeout, var.lifecycle_configuration.max_lifetime] :
      v == null ? true : v >= 60 && v <= 28800
    ])
    error_message = "`idle_runtime_session_timeout` and `max_lifetime` must be from 60 to 28800 seconds."
  }

  validation {
    condition = (
      var.lifecycle_configuration.idle_runtime_session_timeout == null ? true :
      var.lifecycle_configuration.idle_runtime_session_timeout <= var.lifecycle_configuration.max_lifetime
    )
    error_message = "`idle_runtime_session_timeout` must not be more than `max_lifetime`."
  }
}

variable "filesystem_configuration" {
  description = "File systems to mount, at most 5. An access point needs `network_mode` `VPC`. Each entry sets exactly one of `session_storage`, `s3_files_access_point` and `efs_access_point`. Each `mount_path` is one directory below `/mnt`. `file_system_arn` and `read_only` only set the permissions of the IAM role"
  type = list(object({
    session_storage = optional(object({
      mount_path = string
    }))
    s3_files_access_point = optional(object({
      access_point_arn = string
      mount_path       = string
      read_only        = optional(bool, false)
    }))
    efs_access_point = optional(object({
      access_point_arn = string
      file_system_arn  = string
      mount_path       = string
      read_only        = optional(bool, false)
    }))
  }))
  default  = []
  nullable = false

  validation {
    condition     = length(var.filesystem_configuration) <= 5
    error_message = "`filesystem_configuration` can have at most 5 entries."
  }

  validation {
    condition = alltrue([
      for v in var.filesystem_configuration :
      length([for s in [v.session_storage != null, v.s3_files_access_point != null, v.efs_access_point != null] : s if s]) == 1
    ])
    error_message = "Each `filesystem_configuration` entry must set exactly one of `session_storage`, `s3_files_access_point` and `efs_access_point`."
  }

  validation {
    condition = (
      var.network_configuration.network_mode == "VPC" ||
      alltrue([for v in var.filesystem_configuration : v.s3_files_access_point == null && v.efs_access_point == null])
    )
    error_message = "An access point needs `network_mode` `VPC`."
  }
}

variable "authorizer_configuration" {
  description = "JWT authorization for callers. When this is not set, callers use IAM (SigV4). Tokens must match every rule that you set"
  type = object({
    custom_jwt_authorizer = object({
      discovery_url    = string
      allowed_audience = optional(set(string))
      allowed_clients  = optional(set(string))
      allowed_scopes   = optional(set(string))
      allowed_workload_configuration = optional(object({
        hosting_environments = optional(list(string), [])
        workload_identities  = optional(list(string))
      }))
      custom_claims = optional(list(object({
        inbound_token_claim_name       = string
        inbound_token_claim_value_type = string
        claim_match_operator           = string
        match_value_string             = optional(string)
        match_value_string_list        = optional(set(string))
      })), [])
      private_endpoint = optional(object({
        managed_vpc_resource = optional(object({
          endpoint_ip_address_type = optional(string, "IPV4")
          routing_domain           = optional(string)
          security_group_ids       = optional(set(string))
          subnet_ids               = set(string)
          tags                     = optional(map(string))
          vpc_identifier           = string
        }))
        self_managed_lattice_resource = optional(object({
          resource_configuration_identifier = string
        }))
      }))
      private_endpoint_overrides = optional(map(object({
        managed_vpc_resource = optional(object({
          endpoint_ip_address_type = optional(string, "IPV4")
          routing_domain           = optional(string)
          security_group_ids       = optional(set(string))
          subnet_ids               = set(string)
          tags                     = optional(map(string))
          vpc_identifier           = string
        }))
        self_managed_lattice_resource = optional(object({
          resource_configuration_identifier = string
        }))
      })), {})
    })
  })
  default = null

  validation {
    condition = var.authorizer_configuration == null || anytrue([
      length(try(coalesce(var.authorizer_configuration.custom_jwt_authorizer.allowed_audience, []), [])) > 0,
      length(try(coalesce(var.authorizer_configuration.custom_jwt_authorizer.allowed_clients, []), [])) > 0,
      length(try(coalesce(var.authorizer_configuration.custom_jwt_authorizer.allowed_scopes, []), [])) > 0,
      length(try(var.authorizer_configuration.custom_jwt_authorizer.custom_claims, [])) > 0,
    ])
    error_message = "`custom_jwt_authorizer` must set at least one of `allowed_audience`, `allowed_clients`, `allowed_scopes` and `custom_claims`. Otherwise any token from the identity provider could be accepted."
  }
}

variable "timeouts" {
  description = "Create, update and delete timeouts of the harness"
  type = object({
    create = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}

################################################################################
# IAM Role
################################################################################

variable "create_iam_role" {
  description = "Determines whether the IAM role that the agent runs with is created"
  type        = bool
  default     = true
}

variable "iam_role_arn" {
  description = "ARN of an existing IAM role for the agent. Required when `create_iam_role` is `false`"
  type        = string
  default     = null

  validation {
    condition     = !var.create || var.create_iam_role || var.iam_role_arn != null
    error_message = "`iam_role_arn` is required when `create_iam_role` is `false`."
  }
}

variable "iam_role_name" {
  description = "Name to use on the IAM role"
  type        = string
  default     = "agentcore-harness"
}

variable "iam_role_use_name_prefix" {
  description = "Determines whether the IAM role name (`iam_role_name`) is used as a prefix"
  type        = bool
  default     = true
}

variable "iam_role_path" {
  description = "Path of the IAM role"
  type        = string
  default     = null
}

variable "iam_role_description" {
  description = "Description of the IAM role"
  type        = string
  default     = "Allows an Amazon Bedrock AgentCore harness to run an agent"
}

variable "iam_role_permissions_boundary" {
  description = "ARN of the policy that is used to set the permissions boundary for the IAM role"
  type        = string
  default     = null
}

variable "iam_role_tags" {
  description = "A map of additional tags to add to the IAM role"
  type        = map(string)
  default     = {}
}

variable "iam_role_model_arns" {
  description = "ARNs of the Bedrock models and inference profiles that the agent can invoke. By default, the role can invoke the model in `bedrock_model_config`. Set this if `model_id` is the ARN of an inference profile, if a LiteLLM `model_id` starts with `bedrock/`, or if callers can select other models. Your list replaces the default"
  type        = list(string)
  default     = null

  validation {
    condition = (
      !var.create || !var.create_iam_role || var.iam_role_model_arns != null ||
      !can(regex("^arn:.*inference-profile/", var.model.bedrock_model_config.model_id))
    )
    error_message = "`iam_role_model_arns` is required when `model_id` is the ARN of an inference profile. Add the profile and the foundation model ARN of each Region that it routes to."
  }

  validation {
    condition = (
      !var.create || !var.create_iam_role || var.iam_role_model_arns != null ||
      !can(regex("^bedrock/", var.model.litellm_model_config.model_id))
    )
    error_message = "`iam_role_model_arns` is required when a LiteLLM `model_id` starts with `bedrock/`, because that model uses the IAM role."
  }
}

variable "iam_role_secret_arns" {
  description = "ARNs of your own AWS Secrets Manager secrets that hold the keys of credential providers. The role can already read the secrets that AgentCore Identity creates"
  type        = list(string)
  default     = []
  nullable    = false
}

variable "source_iam_role_policy_documents" {
  description = "List of IAM policy documents merged into the IAM role policy. Use it for everything else that the agent calls, such as a guardrail or an IAM-protected MCP server. Each `sid` must be unique and must not start with `AgentCore`"
  type        = list(string)
  default     = []
}

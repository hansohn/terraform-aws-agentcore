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
  description = "A map of tags to add to the policy engine. AWS does not support tags on policies"
  type        = map(string)
  default     = {}
}

################################################################################
# Policy Engine
################################################################################

variable "create_policy_engine" {
  description = "Determines whether a policy engine is created. Set to `false` to add policies to the engine in `policy_engine_id`"
  type        = bool
  default     = true
  nullable    = false
}

variable "policy_engine_id" {
  description = "ID of an existing policy engine. Required when `create_policy_engine` is `false`"
  type        = string
  default     = null

  validation {
    condition     = !var.create || var.create_policy_engine == (var.policy_engine_id == null)
    error_message = "Set `policy_engine_id` when `create_policy_engine` is `false`, and only then."
  }
}

variable "name" {
  description = "Name of the policy engine. Required when the module creates it. A change replaces the engine and its policies"
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = !var.create || !var.create_policy_engine || can(regex("^[A-Za-z][A-Za-z0-9_]{0,47}$", var.name))
    error_message = "The name must start with a letter and have at most 48 letters, numbers and underscores."
  }
}

variable "description" {
  description = "Description of the policy engine"
  type        = string
  default     = null
}

variable "encryption_key_arn" {
  description = "ARN of a symmetric KMS key that encrypts the policies. AWS uses its own key by default. A change replaces the engine and its policies"
  type        = string
  default     = null

  validation {
    condition     = var.encryption_key_arn == null || can(regex("^arn:[a-z-]+:kms:[a-z0-9-]+:[0-9]{12}:key/[A-Za-z0-9-]+$", var.encryption_key_arn))
    error_message = "`encryption_key_arn` must be the ARN of a KMS key, not an alias or a key ID."
  }
}

variable "timeouts" {
  description = "Create, update and delete timeouts of the policy engine"
  type = object({
    create = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}

################################################################################
# Policy
################################################################################

variable "policies" {
  description = "A map of Cedar policies. The key is the default `name`, which must be unique in the account. `validation_mode` is `FAIL_ON_ANY_FINDINGS`, the default of AWS, or `IGNORE_ALL_FINDINGS`"
  type = map(object({
    name        = optional(string)
    description = optional(string)
    definition = object({
      cedar = object({
        statement = string
      })
    })
    validation_mode = optional(string)
    timeouts = optional(object({
      create = optional(string)
      update = optional(string)
      delete = optional(string)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k, v in var.policies : can(regex("^[A-Za-z][A-Za-z0-9_]{0,47}$", v.name != null ? v.name : k))])
    error_message = "Each name must start with a letter and have at most 48 letters, numbers and underscores."
  }

  validation {
    condition     = length(distinct([for k, v in var.policies : v.name != null ? v.name : k])) == length(var.policies)
    error_message = "Each entry in `policies` must have a different name."
  }

  validation {
    condition     = alltrue([for v in var.policies : length(v.definition.cedar.statement) >= 35 && length(v.definition.cedar.statement) <= 10000])
    error_message = "Each `statement` must have 35 to 10,000 characters."
  }

  validation {
    condition     = alltrue([for v in var.policies : v.validation_mode == null || contains(["FAIL_ON_ANY_FINDINGS", "IGNORE_ALL_FINDINGS"], coalesce(v.validation_mode, "none"))])
    error_message = "`validation_mode` must be `FAIL_ON_ANY_FINDINGS` or `IGNORE_ALL_FINDINGS`."
  }
}

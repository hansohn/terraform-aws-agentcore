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

################################################################################
# Token Vault
################################################################################

variable "kms_key_arn" {
  description = "ARN of the KMS key that encrypts the token vault. It must be a symmetric, single-Region key in the same Region. If `null`, the token vault uses a key that AWS owns. Before you delete the key or remove this module, set it to `null` and apply. Tokens that are already stored can still need the key"
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:[^:]+:kms:[^:]+:[0-9]{12}:key/[^/]+$", var.kms_key_arn))
    error_message = "`kms_key_arn` must be the ARN of a key, not an alias or a key ID."
  }

  validation {
    condition     = var.kms_key_arn == null || !can(regex(":key/mrk-", var.kms_key_arn))
    error_message = "`kms_key_arn` must not be a multi-Region key (`mrk-`)."
  }
}

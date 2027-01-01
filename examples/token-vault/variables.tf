variable "region" {
  description = "Region to deploy into. Defaults to the Region set in the provider configuration"
  type        = string
  default     = null
}

variable "use_customer_managed_key" {
  description = "Determines whether the token vault uses the key of this example. Set it to `false` and apply before you destroy the example"
  type        = bool
  default     = true
}

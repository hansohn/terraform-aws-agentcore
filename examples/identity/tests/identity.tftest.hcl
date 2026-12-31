# Mocked end-to-end apply of the example. It does not replace a real-account plan.
mock_provider "aws" {}

run "default" {
  command = apply

  assert {
    condition     = output.workload_identities["example_agent"].name == "example_agent"
    error_message = "The workload identity should be created."
  }

  assert {
    condition     = output.api_key_credential_providers["example_search"].name == "example_search" && output.oauth2_credential_providers["example_github"].name == "example_github"
    error_message = "The credential providers should be created."
  }
}

# Mocked end-to-end apply of the example. It does not replace a real-account plan.
mock_provider "aws" {
  mock_resource "aws_bedrockagentcore_memory" {
    defaults = {
      id  = "example_support-abcde12345"
      arn = "arn:aws:bedrock-agentcore:us-east-1:123456789012:memory/example_support-abcde12345"
    }
  }
}

run "default" {
  command = apply

  assert {
    condition     = output.memory_id == "example_support-abcde12345"
    error_message = "The memory should be created."
  }

  assert {
    condition     = toset(keys(output.strategies)) == toset(["facts", "preferences", "summaries"])
    error_message = "The three strategies should be created."
  }
}

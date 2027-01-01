<div align="center">
  <h1>terraform-aws-agentcore</h1>
  <p>Terraform modules for Amazon Bedrock AgentCore, built on the <code>hashicorp/aws</code> provider alone.</p>
  <p>
    <!-- CI -->
    <a href="https://github.com/hansohn/terraform-aws-agentcore/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/hansohn/terraform-aws-agentcore/ci.yml?branch=main&label=CI&style=for-the-badge"></a>
    <!-- Tag -->
    <a href="https://github.com/hansohn/terraform-aws-agentcore/tags"><img alt="Tag" src="https://img.shields.io/github/v/tag/hansohn/terraform-aws-agentcore?sort=semver&style=for-the-badge"></a>
    <!-- License -->
    <a href="LICENSE"><img alt="License" src="https://img.shields.io/github/license/hansohn/terraform-aws-agentcore?style=for-the-badge"></a>
  </p>
  <p>
    <a href="#modules">Modules</a> •
    <a href="#usage">Usage</a> •
    <a href="#examples">Examples</a> •
    <a href="#development">Development</a> •
    <a href="#contributing">Contributing</a>
  </p>
</div>

## Overview

A set of independent submodules, one per AgentCore service. Use one on its own, or connect several
to build an agent platform. There is no root module: like
[`terraform-aws-modules/iam`](https://github.com/terraform-aws-modules/terraform-aws-iam),
each service lives in `modules/<name>` and is called directly.

The modules follow the [terraform-aws-modules](https://github.com/terraform-aws-modules)
interface conventions (`create`, `region`, `tags`, `create_*` toggles, provider argument
names). For guardrails, inference profiles and knowledge bases, use
[`terraform-aws-bedrock`](https://github.com/hansohn/terraform-aws-bedrock).

## Highlights

- **aws provider only** // No `awscc`, `time` or `null` providers, and no provider configured inside a module
- **Current AgentCore only** // No deprecated arguments or resources
- **Least privilege** // Roles trust AgentCore only for your account and Region (`aws:SourceAccount`, `aws:SourceArn`), and can use only the images and models that you list
- **Bring your own** // KMS keys, S3 buckets, images and IAM roles are passed in
- **Tested** // Native `terraform test` per submodule with a mocked AWS provider, plus validated examples

## Modules

| Module | Purpose | Status |
| ------ | ------- | ------ |
| [runtime](modules/runtime) | Hosts your agent from a container image or a ZIP file, with endpoints, JWT authorization and a least-privilege role | Available |
| [harness](modules/harness) | Agent that AWS runs from configuration: a model, instructions, tools, skills and memory | Available |
| [memory](modules/memory) | Short-term memory, and strategies for long-term memory | Available |
| [identity](modules/identity) | Workload identities, API keys and OAuth clients for agents | Available |
| [gateway](modules/gateway) | One address for tools, APIs, agents and models, with routing rules and a least-privilege role | Available |
| [policy](modules/policy) | Policy engine and Cedar policies that decide which tools a caller can use, and with which input | Available |
| [token-vault](modules/token-vault) | KMS key of the account's token vault, with the key policy that AgentCore needs | Available |
| browser, code-interpreter | Built-in tools | Planned for v0.3 |
| evaluation | Quality scoring | Planned for v0.3 |
| registry | Agent catalog | Planned for v0.3 |

AgentCore payments will follow when the AWS provider supports them.

## Usage

Use each module by its subdirectory path. Pin the version, because a release before 1.0 can
contain breaking changes. Each module README has more examples.

### Runtime

```hcl
module "runtime" {
  source  = "hansohn/agentcore/aws//modules/runtime"
  version = "~> 0.2.0"

  name                    = "support"
  container_configuration = { container_uri = "${aws_ecr_repository.agent.repository_url}:v1" }

  iam_role_model_arns = ["arn:aws:bedrock:us-east-1::foundation-model/amazon.nova-micro-v1:0"]

  tags = {
    Environment = "dev"
    Terraform   = "true"
  }
}
```

### Harness

```hcl
module "harness" {
  source  = "hansohn/agentcore/aws//modules/harness"
  version = "~> 0.2.0"

  name          = "support"
  model         = { bedrock_model_config = { model_id = "openai.gpt-oss-120b-1:0", temperature = 0 } }
  system_prompt = "You help customers of an online shop."
}
```

### Memory

```hcl
module "memory" {
  source  = "hansohn/agentcore/aws//modules/memory"
  version = "~> 0.2.0"

  name = "support"

  strategies = {
    facts     = { type = "SEMANTIC" }
    summaries = { type = "SUMMARIZATION" }
  }
}
```

### Identity

```hcl
module "identity" {
  source  = "hansohn/agentcore/aws//modules/identity"
  version = "~> 0.2.0"

  api_key_credential_providers = {
    search = {
      api_key_secret_config = {
        secret_id = aws_secretsmanager_secret.search.arn
        json_key  = "api_key"
      }
    }
  }
}
```

### Gateway

```hcl
module "gateway" {
  source  = "hansohn/agentcore/aws//modules/gateway"
  version = "~> 0.2.0"

  name = "support-tools"

  targets = {
    docs = {
      target_configuration = { mcp = { mcp_server = { endpoint = "https://mcp.example.com/mcp" } } }
    }
  }
}
```

### Policy

```hcl
module "policy" {
  source  = "hansohn/agentcore/aws//modules/policy"
  version = "~> 0.2.0"

  name = "support"

  policies = {
    small_refunds = {
      definition = {
        cedar = {
          statement = <<-EOT
            permit(
              principal is AgentCore::IamEntity,
              action == AgentCore::Action::"${module.gateway.targets["orders"].name}___refund_order",
              resource == AgentCore::Gateway::"${module.gateway.gateway_arn}"
            )
            when { context.input.amount <= 5000 };
          EOT
        }
      }
    }
  }
}
```

The gateway must use the engine, and have the tool that the policy names. See the
[module README](modules/policy).

### Token Vault

```hcl
module "token_vault" {
  source  = "hansohn/agentcore/aws//modules/token-vault"
  version = "~> 0.2.0"

  kms_key_arn = aws_kms_key.token_vault.arn
}
```

The key needs a policy for AgentCore, and a destroy does not change the token vault. Read the
[module README](modules/token-vault) first.

## Examples

- [Complete](examples/complete) - A support agent that uses the runtime, memory, gateway and identity modules together
- [Runtime](examples/runtime) - A Python agent that runs from a ZIP file, with an extra endpoint
- [Harness](examples/harness) - A data analyst without agent code, with a code interpreter and a managed memory
- [Memory](examples/memory) - Short-term memory with three built-in strategies
- [Identity](examples/identity) - A workload identity, an API key and an OAuth client
- [Gateway](examples/gateway) - An MCP server with a Lambda function as its tool
- [Policy](examples/policy) - A gateway that lets callers refund small amounts only
- [Token vault](examples/token-vault) - Your own KMS key for the token vault

## Development

```bash
Available targets:

  all                                 Run all linters, the docs check, tests and example validation
  clean                               Clean everything
  dev                                 Open a Docker shell with all tools preinstalled
  docs                                Generate the terraform-docs section of every submodule README
  docs/check                          Check that every submodule README terraform-docs section is current
  help                                Help screen
  help/all                            Display help for all targets
  help/short                          This help short screen
  lint                                Run all linters
  lint/actions                        Lint and audit GitHub Actions workflows
  lint/security                       Scan Terraform for misconfigurations
  lint/terraform                      Check Terraform formatting and run tflint
  lint/yaml                           Lint YAML files
  test                                Validate every submodule and run its terraform tests
  validate/examples                   Validate every example and run its mocked tests (downloads registry modules)
  wrappers                            Generate the wrapper of every submodule
  wrappers/check                      Check that every wrapper is current
```

The optional [pre-commit](https://pre-commit.com/) config runs the same hooks as
terraform-aws-modules, except the wrapper hook. After you change a submodule input, run
`make wrappers` to regenerate `wrappers/`. It needs `pre-commit` and `hcledit`, which
`make dev` provides.

> [!NOTE]
> Mocked tests cannot catch errors that only the AgentCore API reports. Before a release,
> run `terraform plan` for each example against a real account.

## Security

To report a vulnerability, see the [Security Policy](https://github.com/hansohn/.github/blob/HEAD/SECURITY.md).
Do not open a public issue.

## Contributing

Contributions are welcome. See the [Contributing Guide](.github/CONTRIBUTING.md)
for the full workflow. Use Conventional Commit PR titles, which CI checks.

- Report bugs via [Bug Reports](https://github.com/hansohn/terraform-aws-agentcore/issues/new?template=bug-report.yml)
- Request features via [Feature Requests](https://github.com/hansohn/terraform-aws-agentcore/issues/new?template=feature-request.yml)
- Ask for help via [Support Requests](https://github.com/hansohn/terraform-aws-agentcore/issues/new?template=support-request.yml)
- Follow the [Code of Conduct](https://github.com/hansohn/.github/blob/HEAD/CODE_OF_CONDUCT.md)

## License

Apache-2.0. See [LICENSE](LICENSE).

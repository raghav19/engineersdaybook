# The AWS MCP Server from the sandbox, through iron-proxy

Question: can the agent use the AWS MCP Server that `aws configure agent-toolkit` sets up, with the real credentials only in iron-proxy? What does the role need?
Source: read on 2026-12-11. The wheel `mcp-proxy-for-aws` 2.0.1 from PyPI (the dependency of `mcp-proxy-for-aws-cli` 2.0.1): `mcp_proxy_for_aws/utils.py`, `cli.py`, `sigv4_helper.py`, and `httpcore2/_ssl.py`. Repo: https://github.com/aws/mcp-proxy-for-aws . Agent Toolkit README: https://github.com/aws/agent-toolkit-for-aws/blob/main/README.md . User guide: https://docs.aws.amazon.com/agent-toolkit/latest/userguide/understanding-mcp-server-tools.html , https://docs.aws.amazon.com/agent-toolkit/latest/userguide/security_iam_service-with-iam.html . `aws configure agent-toolkit help` of AWS CLI 2.43.6.
Related: [aws-lab-cost-and-ecr-facts](aws-lab-cost-and-ecr-facts.md): two more AWS hosts outside `*.amazonaws.com`: `freetier.us-east-1.api.aws` and `bcm-dashboards.us-east-1.api.aws`.
Related: [iron-proxy-aws-auth](iron-proxy-aws-auth.md): the transform `aws_auth` that signs again. This note adds a second host to it.

## Answer

Yes, with no new secret.

- The stdio program `mcp-proxy-for-aws-cli` signs each MCP request with SigV4 and the default boto3 credential chain. In the sandbox, that chain finds the placeholder keys.
- For `https://aws-mcp.us-east-1.api.aws/mcp`, the signing scope is service `aws-mcp` and region `us-east-1`. The transform `aws_auth` reads both from the scope, so it can sign again with the role. It needs a rule for the host `aws-mcp.us-east-1.api.aws`. That host does not match `*.amazonaws.com`.
- The role needs no extra IAM action. The server forwards each call to the AWS service with the caller's credentials.
- mise installs the program as `pipx:mcp-proxy-for-aws-cli`, with uv. A test install of 2.0.1 on the host worked.

## Facts

| Fact | Source |
|---|---|
| `aws configure agent-toolkit` installs the default AWS skills, configures the AWS MCP Server and can turn on automatic skill updates. It installs the skills globally, not per project. | [primary] `aws configure agent-toolkit help` |
| The setup for Kiro runs `uvx mcp-proxy-for-aws-cli@latest https://aws-mcp.us-east-1.api.aws/mcp`. | [primary] Agent Toolkit README |
| The endpoint pattern `<service>.<region>.api.aws` gives the service and the region of the signature. | [primary] `utils.py`, `get_service_name_and_region_from_endpoint` |
| The region of the endpoint wins over `AWS_REGION`. | [primary] `utils.py`, `determine_signing_region` |
| Options: `--service`, `--profile`, `--region`, `--metadata`, `--header`, `--read-only`, `--disable-telemetry`, `--skip-auth`. `--read-only` turns off the tools that can need write permissions. | [primary] `cli.py` |
| The HTTP client (httpx2) uses the env proxy and reads `SSL_CERT_FILE`. | [primary] `httpx2/_client.py` (`trust_env`), `httpcore2/_ssl.py` |
| The server "does not define its own IAM actions". It authenticates with SigV4, adds the keys `aws:ViaAWSMCPService` and `aws:CalledViaAWSMCP`, and forwards the request to the AWS service. That service authorizes it. | [primary] user guide, `security_iam_service-with-iam` |
| `aws-mcp:InvokeMcp`, `aws-mcp:CallReadOnlyTool` and `aws-mcp:CallReadWriteTool` "are no longer required and have no effect". | [primary] user guide, `security_iam_service-with-iam` |
| Tools: `aws___retrieve_skill`, `aws___search_documentation`, `aws___read_documentation`, `aws___list_regions`, `aws___get_regional_availability`, `aws___run_script`, `aws___get_presigned_url`, `aws___get_tasks`. | [primary] user guide, `understanding-mcp-server-tools` |

## Not checked

- A live run in the sandbox: `/mcp` shows `aws-mcp` as connected, and `aws___run_script` returns the role.
- Whether the tool `aws___get_presigned_url` gives a URL that the agent can use through the proxy.
- The vendored skills still name the tool `aws___call_aws`. The tool list of the user guide does not have it.

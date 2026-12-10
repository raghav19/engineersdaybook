# The front door: NLB, Envoy AI Gateway and the Coraza WAF

## The idea

- One request from your laptop must reach one vLLM pod. Nothing else on the internet may reach it.
- AWS handles the network layers: Shield Standard and a security group stop traffic before it reaches the cluster.
- The NLB passes TCP only. It does not read the request.
- One proxy reads the request: Envoy, run by Envoy AI Gateway. Each L7 control is a filter in Envoy, and each filter is a policy object in Git.
- The WAF is one of these filters: Coraza with the OWASP Core Rule Set (CRS). It is not a second proxy.

## The picture

![Request flow: the NLB, then the Envoy filter chain](diagrams/request-flow.svg)

## The cast

At the edge of AWS:

- **Shield Standard**: stops L3 and L4 DDoS on the NLB. It needs no setup and costs nothing.
- **NLB**: an internet-facing L4 load balancer in the public subnets. It sends TCP 443 to the Envoy pod IP.
- **NLB security group**: Terraform makes it at `just up`. It allows only your IP ([ADR 0016](adr/0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)).

On the system node:

- **AWS Load Balancer Controller**: makes the NLB from the Service of Envoy.
- **Envoy Gateway**: makes the Envoy pod and its config from the Gateway API objects.
- **Envoy AI Gateway**: adds the LLM routing and the token counts to Envoy.
- **Envoy pod**: the only L7 proxy. Its filters run in a fixed order (the picture shows them).
- **Rate limit service and Redis**: keep the token counts for each user.
- **External Secrets Operator**: copies the API keys from AWS Secrets Manager into the Secret `api-keys`.
- **Endpoint picker**: selects the vLLM pod that has the prompt prefix in its cache.

On the GPU nodes:

- **vLLM pods**: the model servers in the InferencePool.

## The flow in phases

### Once: Flux sets up the front door (Day 3)

```mermaid
flowchart LR
  f["Flux"] --> eg["Envoy Gateway and Envoy AI Gateway"]
  f --> p["Policies: SecurityPolicy, EnvoyExtensionPolicy, BackendTrafficPolicy, ClientTrafficPolicy"]
  eg --> e["Envoy pod and its Service"]
  e --> lbc["AWS Load Balancer Controller"]
  lbc --> nlb["NLB and its security group"]
  p --> e
```

Flux applies the gateways and the policies. Envoy Gateway turns them into the Envoy config. The Load Balancer Controller sees the Service of Envoy and makes the NLB.

### Each request: the filter chain

```mermaid
sequenceDiagram
  participant C as Your laptop
  participant N as NLB
  participant E as Envoy filters
  participant R as Rate limit and Redis
  participant P as Endpoint picker
  participant V as vLLM pod
  C->>N: TCP 443 from your IP
  N->>E: TCP, client IP kept
  E->>E: TLS, API key, AI Gateway filter, Coraza WAF
  E->>R: is this user under the token limit?
  E->>P: which pod has this prefix?
  E->>V: the request
  V-->>C: the token stream
  E->>R: add the tokens of this response
```

A request stops at the first filter that says no:

- A wrong or missing API key gets `401`.
- An IP that is not yours gets `403`.
- A WAF block gets `403`.
- A user over the token limit gets `429`.

Only a request that passes every filter reaches vLLM.

### While the WAF learns: detection, then blocking

```mermaid
flowchart LR
  d["DetectionOnly: log, do not block"] --> t["Load client and OpenCode traffic"]
  t --> l["Read the matched rules in the Envoy log"]
  l --> x["Add an exclusion for each false positive"]
  x --> t
  x --> b["SecRuleEngine On: block"]
```

The WAF starts in detection mode. You run the load client and OpenCode through it and read which rules match. You add an exclusion for each false positive, then you switch to blocking.

## The settings

Each setting below comes from a schema or a source file. The facts and their sources are in [`envoy-ai-gateway-inference-and-waf.md`](../../../docs/research/envoy-ai-gateway-inference-and-waf.md).

### The NLB

The `EnvoyProxy` object sets the Service of Envoy. The Load Balancer Controller reads its annotations.

```yaml
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: EnvoyProxy
spec:
  provider:
    type: Kubernetes
    kubernetes:
      envoyService:
        type: LoadBalancer
        annotations:
          service.beta.kubernetes.io/aws-load-balancer-type: external
          service.beta.kubernetes.io/aws-load-balancer-scheme: internet-facing
          service.beta.kubernetes.io/aws-load-balancer-nlb-target-type: ip
          service.beta.kubernetes.io/aws-load-balancer-security-groups: <cluster_name>-nlb
          service.beta.kubernetes.io/aws-load-balancer-manage-backend-security-group-rules: "true"
          service.beta.kubernetes.io/aws-load-balancer-target-group-attributes: preserve_client_ip.enabled=true
          service.beta.kubernetes.io/aws-load-balancer-listener-attributes.TCP-443: tcp.idle_timeout.seconds=900
```

- `aws-load-balancer-security-groups` attaches the group that Terraform makes, by its `Name` tag. Only that group holds your IP. The manifests hold only the group name ([ADR 0016](adr/0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)).
- With that annotation, the controller adds the node group rule only when `manage-backend-security-group-rules` is `"true"`.
- `preserve_client_ip.enabled=true` keeps your IP as the source, so Envoy logs your IP, not an NLB IP.
- The scheme default is `internal`. An NLB that your laptop can reach needs `internet-facing`.
- The NLB has no TLS listener. Envoy ends TLS, because the WAF must read the request. The idle timeout of a TLS listener is also fixed at 350 s.
- The TCP idle timeout must be longer than the bring-up of a pod, for scale from zero. 900 s is the start value ([the network doc](network.md#a-request-while-the-pool-is-at-zero)).

### Envoy limits for long prompts

```yaml
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: ClientTrafficPolicy
spec:
  connection:
    bufferLimit: 50Mi
  http2:
    initialStreamWindowSize: 16Mi
    initialConnectionWindowSize: 24Mi
```

- The default buffer limit is 32 KiB. A long prompt is larger, and the AI Gateway filter must read the whole body. Without a larger limit, a long prompt gets `413`.
- Small HTTP/2 windows can also cause `413`.

### API key

```yaml
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: SecurityPolicy
spec:
  apiKeyAuth:
    credentialRefs: [{name: api-keys}]
    extractFrom: [{headers: ["x-api-key"]}]
    forwardClientIDHeader: x-client-id
    sanitize: true
```

- An API key is a random string: `just api-key <client>` makes 32 random bytes in hex. Envoy only compares it with the Secret.
- The Secret `api-keys` has one entry for each client. The entry name is the client ID (`opencode`, `k6`), and the value is the key.
- The keys live in the Secrets Manager secret `<cluster_name>/api-keys`. An `ExternalSecret` copies them into the Secret each day. They are never in Git ([ADR 0016](adr/0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)).
- `forwardClientIDHeader` puts the client name (the key name in the Secret) in `x-client-id`. The token limit uses this name. `sanitize` removes the key before the request goes on.
- Envoy does no IP check. The NLB security group stops every other IP.

### The WAF

```yaml
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: EnvoyExtensionPolicy
spec:
  wasm:
    - name: coraza
      failOpen: false
      code:
        type: Image
        image:
          url: <account>.dkr.ecr.us-east-1.amazonaws.com/coraza-proxy-wasm:0.6.0
          sha256: <digest>
      config:
        directives_map:
          default:
            - Include @recommended-conf
            - SecRuleEngine DetectionOnly
            - SecRequestBodyLimit 1048576
            - SecRequestBodyLimitAction ProcessPartial
            - SecResponseBodyAccess Off
            - Include @crs-setup-conf
            - Include @owasp_crs/*.conf
        default_directives: default
```

- `@recommended-conf` turns on the JSON body parser. It also rejects a body over 128 KiB, so the next two lines change that: Coraza reads the first 1 MiB and passes the rest.
- `SecResponseBodyAccess Off` keeps the token stream out of the WAF.
- `failOpen: false`: if the filter fails, Envoy returns `5xx`. Nothing passes without a WAF check.
- Coraza names each JSON field with a path, for example `json.messages.0.content` for the first prompt. An exclusion can take the prompt text out of the SQL and shell rules, and the other fields stay checked. Prompt content is a job for guardrails, not for the WAF.
- CI pushes the filter to ECR as an OCI image, because the release is a zip file.

### Token limits

The picture shows how Envoy, the rate limit service and Redis keep the token count of each client.

![Token limit: the request checks the counter, the response adds its tokens](diagrams/token-limit.svg)

```yaml
apiVersion: gateway.envoyproxy.io/v1alpha1
kind: BackendTrafficPolicy
spec:
  rateLimit:
    type: Global
    global:
      rules:
        - clientSelectors: [{headers: [{name: x-client-id, type: Distinct}]}]
          limit: {requests: 2000000, unit: Hour}
          cost:
            request: {from: Number, number: 0}
            response:
              from: Metadata
              metadata: {namespace: io.envoy.ai_gateway, key: llm_total_token}
```

- `requests` counts tokens here, because each response costs its token count. The number is an example.
- The limit is for each client name, so the API keys do not go into Redis.
- The request costs 0, so the check does not use budget. The response adds its tokens after it completes. The next request then gets `429` if the user is over the limit.
- The `AIGatewayRoute` sets the metadata key `llm_total_token` with `llmRequestCosts` (type `TotalToken`).

### Route timeouts

- An `AIGatewayRoute` rule without a request timeout stops after 60 s.
- A long prefill, a long answer or a scale from zero takes more. Set `timeouts.request` and `streamIdleTimeout` on each rule, the same as the NLB idle timeout.

## Lifetimes

- **NLB, its security group and its DNS name**: one session. The DNS name changes each day.
- **Envoy pod, rate limit service, Redis**: one session. The token counts start at 0 each day.
- **API keys**: the whole project, in Secrets Manager. The Secret in the cluster: one session.
- **TLS certificate**: open question 8 in [the plan](plan.md#open-questions).
- **The WAF filter image**: the whole project, in ECR.

## Traps to check on Day 3

- **Long JSON body.** Coraza reads only the first 1 MiB of a long prompt. A cut JSON body can fail to parse, and the recommended rule 200002 then returns `400`. Send a 2 MiB prompt and check the result.
- **Client IP in Envoy.** The IP check reads the client IP from `X-Forwarded-For`. Check in the Envoy access log that Envoy sees your IP, not an NLB IP.
- **Filter order.** Envoy AI Gateway puts its filter before the first Wasm filter. So it reads the body before the WAF does. A WAF block still stops the request before vLLM.
- **API key header.** Check that OpenCode can send the `x-api-key` header.

## Why the design looks like this

- **NLB, not ALB or CloudFront**: one L7 hop, and the same manifests work on another cloud ([ADR 0013](adr/0013-private-vpc-a-nat-in-each-az-and-an-nlb-in-front-of-the-gateway.md)).
- **No Global Accelerator**: the security group allows only your IP, and Shield Standard covers L3 and L4. A front-door WAF helps when more than one cluster or many users share the gateway ([`waf-and-dos-placement-in-kubernetes.md`](../../../docs/research/waf-and-dos-placement-in-kubernetes.md)).
- **The WAF in the gateway**: the CNCF guidance calls a WAF at the Ingress controller "fine-grained" protection for one cluster ([ADR 0010](adr/0010-envoy-ai-gateway-with-the-coraza-wasm-waf.md)).
- **TLS ends in Envoy**: the WAF and the AI Gateway filter must read the request.
- **Keys in Secrets Manager, your IP only in Terraform**: the repo is public, and both must exist on a new cluster each day ([ADR 0016](adr/0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)).
- **Detection mode first**: code in prompts matches the CRS rules, and a false block stops OpenCode.

## The names

- **Filter chain**: the ordered list of filters that each request goes through in Envoy.
- **Paranoia level**: how many CRS rules are on. Level 1, the default, has the fewest false positives.
- **Anomaly score**: the CRS adds points for each rule match, and blocks when the score reaches the limit.
- **False positive**: a normal request that a WAF rule matches.

## Where each part is in the repo

Planned paths. Phase 7 and Phase 8 create them.

- The gateways and the policies: `platform/addons/envoy-ai-gateway`.
- The Coraza rules: a file in the same folder that Flux puts in the `EnvoyExtensionPolicy`.
- The CI job that pushes the filter image: `.github/workflows/`.
- The diagram source: [`diagrams/gpu-inference.drawio`](diagrams/gpu-inference.drawio), page `request-flow`.

## What comes next

Read [the plan](plan.md#day-3-the-request-path) for the Day 3 steps and checks.

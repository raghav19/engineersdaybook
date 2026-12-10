# How Envoy Gateway v1.10.0 and the rate limit service keep a token limit in Redis

Question: How do Envoy, the rate limit service and Redis keep the token limit of each client in the GPU inference lab (`code/gpu-inference/docs/front-door.md`, "Token limits")? What is the Redis key, what are the Redis commands, and what happens when the service is down?

Related: [envoy-ai-gateway-inference-and-waf](envoy-ai-gateway-inference-and-waf.md): the `cost.request` and `cost.response` fields and the `token_ratelimit` example. This note adds the Redis key, the commands and the failure mode.

Research date: 2026-12-10.

Evidence tags: [src] the agent opened a source file at a tag or a commit on GitHub. [inference] a conclusion from the [src] facts, not tested on a cluster.

## Versions

- Envoy Gateway v1.10.0 deploys the image `docker.io/envoyproxy/ratelimit:5ae0682e` (`DefaultRateLimitImage` in [`shared_types.go`](https://github.com/envoyproxy/gateway/blob/v1.10.0/api/v1alpha1/shared_types.go)) [src]. The rate limit service has no release tag for this image. The commit is [`5ae0682ef1472776f3b7f979d39575572ff85eeb`](https://github.com/envoyproxy/ratelimit/commit/5ae0682ef1472776f3b7f979d39575572ff85eeb), from 2026-10-22 [src].
- Envoy Gateway v1.10.0 deploys Envoy `v1.40.2` (`DefaultEnvoyProxyImage`, same file) [src].

## 1. The Redis key of one counter

- The key is the prefix, the domain, then the key and the value of each descriptor entry, then the start of the window. Each part ends with `_` (`GenerateCacheKey` in [`cache_key.go`](https://github.com/envoyproxy/ratelimit/blob/5ae0682ef1472776f3b7f979d39575572ff85eeb/src/limiter/cache_key.go)) [src].
- The prefix is empty by default (`CACHE_KEY_PREFIX` in [`settings.go`](https://github.com/envoyproxy/ratelimit/blob/5ae0682ef1472776f3b7f979d39575572ff85eeb/src/settings/settings.go)). Envoy Gateway does not set it ([`resource.go`](https://github.com/envoyproxy/gateway/blob/v1.10.0/internal/infrastructure/kubernetes/ratelimit/resource.go)) [src].
- For a rule that is not shared, the domain is the name of the listener. The first descriptor entry has the route name as its key and its value. A `Distinct` header match adds the entry `rule-<n>-match-<m>` with the header value (`buildRouteRateLimits`, `buildHeaderMatchRateLimitActions` and `getRouteRuleDescriptor` in [`ratelimit.go`](https://github.com/envoyproxy/gateway/blob/v1.10.0/internal/xds/translator/ratelimit.go)) [src].
- So the key of the front-door rule has this form: `<listener>_<route>_<route>_rule-0-match-0_<x-client-id>_<window start>` [inference].
- The window start is `(now / 3600) * 3600` for the unit `Hour`, in Unix seconds [src, `cache_key.go`].

## 2. The Redis commands and the window

- For each descriptor, one pipeline sends `INCRBY <key> <hits_addend>` and `EXPIRE <key> <seconds>` (`pipelineAppend` in [`fixed_cache_impl.go`](https://github.com/envoyproxy/ratelimit/blob/5ae0682ef1472776f3b7f979d39575572ff85eeb/src/redis/fixed_cache_impl.go)) [src].
- The expiry is the length of the unit (3600 s for `Hour`), plus a random jitter of up to `EXPIRATION_JITTER_MAX_SECONDS`. The default is 300 s ([`utilities.go`](https://github.com/envoyproxy/ratelimit/blob/5ae0682ef1472776f3b7f979d39575572ff85eeb/src/utils/utilities.go), `settings.go`, `fixed_cache_impl.go`) [src]. Envoy Gateway does not set the jitter [src, `resource.go`].
- It is a fixed window. Each window starts at a full clock hour. A new hour gives a new key, so the count starts at 0 [src, `cache_key.go`].
- The status is `OVER_LIMIT` only when the counter after the increment is more than the limit (`GetResponseDescriptorStatus` in [`base_limiter.go`](https://github.com/envoyproxy/ratelimit/blob/5ae0682ef1472776f3b7f979d39575572ff85eeb/src/limiter/base_limiter.go)) [src].
- The local cache of over-limit keys is off by default (`LOCAL_CACHE_SIZE_IN_BYTES` 0). `STOP_CACHE_KEY_INCREMENT_WHEN_OVERLIMIT` is `false` by default [src, `settings.go`].

## 3. A hits_addend of 0

- If a descriptor sets `hits_addend`, the service uses it, also when it is 0. The source comment says that 0 means "check only" and no increment. Only a request with no `hits_addend` gets the old default of 1 (`GetHitsAddends` in `utilities.go`) [src].
- With 0, the pipeline still sends `INCRBY <key> 0` and `EXPIRE` [src, `fixed_cache_impl.go`]. The counter does not change. The answer is `OVER_LIMIT` if the counter is already above the limit [inference].
- Envoy Gateway sets `hits_addend.number` from `cost.request.number` (`rateLimitCostToHitsAddend` in `ratelimit.go`) [src]. So "the request costs 0" in `front-door.md` is true [inference].

## 4. The response cost

- For a rule with `cost.response`, Envoy Gateway adds a second rate limit entry with the same descriptor actions and `apply_on_stream_done: true` [src, `buildRouteRateLimits` in `ratelimit.go`].
- Its `hits_addend.format` is `%DYNAMIC_METADATA(<namespace>:<key>)%` (`translateRateLimitCost` in [`backendtrafficpolicy.go`](https://github.com/envoyproxy/gateway/blob/v1.10.0/internal/gatewayapi/backendtrafficpolicy.go)) [src]. For the front door this is `%DYNAMIC_METADATA(io.envoy.ai_gateway:llm_total_token)%` [inference].
- Envoy sends this call when the stream completes. The call is "fire-and-forget": it does not block the current request. It changes the budget of the next requests ([`route_components.proto`](https://github.com/envoyproxy/envoy/blob/v1.40.2/api/envoy/config/route/v3/route_components.proto), `apply_on_stream_done`) [src].
- So one long answer can take the counter above the limit. The limit stops the next request, not the current one [inference].

## 5. The rate limit service or Redis is down

- `failure_mode_deny` defaults to `false`: when Envoy cannot talk to the service, it allows the traffic ([`rate_limit.proto`](https://github.com/envoyproxy/envoy/blob/v1.40.2/api/envoy/extensions/filters/http/ratelimit/v3/rate_limit.proto)) [src].
- Envoy Gateway sets `failure_mode_deny` only when `rateLimit.failClosed` is `true`. `failClosed` defaults to `false`. With `true`, Envoy returns `500` (`createRateLimitFilter` in `ratelimit.go`, `RateLimit` in [`envoygateway_types.go`](https://github.com/envoyproxy/gateway/blob/v1.10.0/api/v1alpha1/envoygateway_types.go)) [src].
- The default timeout of the call is 20 ms. `rateLimit.timeout` changes it [src, `envoygateway_types.go`, `rate_limit.proto`].
- When Redis is down, the pipeline raises a Redis error (`checkError` in `fixed_cache_impl.go`). `ShouldRateLimit` catches it and returns a gRPC error, not a status (the `recover` block in [`ratelimit.go`](https://github.com/envoyproxy/ratelimit/blob/5ae0682ef1472776f3b7f979d39575572ff85eeb/src/service/ratelimit.go)) [src]. So with the default, Envoy allows the request [inference].

## Gaps

- Nobody tested these facts on a cluster.
- The name of the listener and the route in a real key was not checked with `redis-cli KEYS`.

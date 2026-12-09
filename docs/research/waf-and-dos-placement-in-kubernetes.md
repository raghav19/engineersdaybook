# Where to put a WAF and DoS protection in Kubernetes (CNCF blog, NGINX, 2022)

Question: Where does the CNCF guidance put a WAF and DoS protection in a Kubernetes design? Does the GPU inference lab (`code/gpu-inference/`) follow it with an NLB, then Envoy AI Gateway with the Coraza WAF filter?

Related: [aws-edge-protection-nlb](aws-edge-protection-nlb.md): Shield Standard and where AWS WAF attaches.
Related: [envoy-ai-gateway-inference-and-waf](envoy-ai-gateway-inference-and-waf.md): the gateway and the Coraza Wasm filter.

Research date: 2026-12-09.

Source: "How to think about securing Kubernetes with WAF and DoS protection". Jenn Gile of NGINX wrote it as a guest post on the CNCF blog, 2022-09-22 ([post](https://www.cncf.io/blog/2022/09/22/how-to-think-about-securing-kubernetes-with-waf-and-dos-protection/)) [doc].

Evidence tags: [doc] the page was opened. [inference] my own conclusion.

## WAF placements

- **Front door (the external load balancer).** "Good for 'coarse-grained' global protection because it allows you to apply global policies across multiple clusters." NetOps teams can prefer it [doc].
- **Edge (the Ingress controller).** "Ideal for providing 'fine-grained' protection that's standard across a single cluster." DevSecOps teams "prefer having their security configuration in the vicinity of their cluster configs" [doc].
- **Per service** and **per pod**: for a few services or for app-specific policy. These "come with higher costs" in development time, cloud budget and troubleshooting [doc].
- With defense in depth, the post says to "deploy a WAF at both the external load balancer and the Ingress controller". Without it, select one place by the team that owns it [doc].

## DoS placements

- DoS protection is "only needed at one location – either at the front door or at the Ingress controller" [doc].
- At the front door, "unwanted traffic can be thinned out before hitting the WAF" [doc].
- The post also names CDNs and "several layers of DoS protection in public cloud implementations" [doc].
- The post warns about one tool for both WAF and DoS. Such a tool "is actually likely to have issues around both CPU usage (due to a larger footprint) and flexibility" [doc].

## Layers

- The post does not use the words L4 or L7. It does not say whether the external load balancer is L4 or L7 [doc].
- The post names no WAF or DoS product [doc].

## For this lab

- Envoy AI Gateway with the Coraza filter is the WAF at the Ingress controller. It is fine-grained, for one cluster, with the policy in Git next to the cluster config [inference].
- The lab has one cluster, so a front-door WAF for global policy across clusters adds no value now [inference].
- DoS at the front door: Shield Standard on the NLB (L3 and L4), and the security group that drops all traffic except your IP. DoS at the Ingress controller: the token limits in Envoy [inference].
- A front-door WAF becomes useful when the lab has more than one cluster, or when the IP allowlist goes away [inference].

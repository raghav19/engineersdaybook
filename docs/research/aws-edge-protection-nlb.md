# AWS edge protection for an NLB: Shield Standard, WAF targets, CloudFront VPC origins

Question: How is an NLB protected from DDoS and L7 attacks on AWS? Can the GPU inference lab (`code/gpu-inference/`) add WAF without an ALB?

Related: [waf-and-dos-placement-in-kubernetes](waf-and-dos-placement-in-kubernetes.md): the CNCF guidance on where to put a WAF and DoS protection.
Related: [agentgateway-security-policies](agentgateway-security-policies.md): the L7 protection that agentgateway gives behind a plain NLB.
Related: [nlb-idle-timeout-and-eks-endpoint-access](nlb-idle-timeout-and-eks-endpoint-access.md): the NLB TCP idle timeout (350 s default, up to 6000 s, fixed for TLS listeners).
Related: [gateway-api-keys-and-client-ip-sources](gateway-api-keys-and-client-ip-sources.md): a Terraform security group on the NLB by its `Name` tag, so the client IP stays out of Git.

Research date: 2026-12-09.

Evidence tags: [doc] a page that was opened. [unverified] no primary source was opened.

## Shield Standard

- "All AWS customers benefit from the automatic protection of Shield Standard, at no additional charge." It defends against "the most common, frequently occurring network and transport layer DDoS attacks" ([Shield Standard overview](https://docs.aws.amazon.com/waf/latest/developerguide/ddos-standard-summary.html)) [doc].
- Route 53 hosted zones, CloudFront distributions and Global Accelerator standard accelerators get "particular benefit". When users first reach the application through CloudFront or Global Accelerator, the perimeter starts at the edge of the AWS network [doc].
- The price and the scope of Shield Advanced were not checked [unverified].

## Where WAF attaches

- Regional resources: API Gateway REST API, Application Load Balancer, Elastic Load Balancing for Envoy proxy, AppSync GraphQL API, Cognito user pool. Also App Runner service, Bedrock AgentCore Gateway, Verified Access instance, Amplify Hosting app, Amplify Gen 3 app. Global: CloudFront ([resources](https://docs.aws.amazon.com/waf/latest/developerguide/how-aws-waf-works-resources.html)) [doc].
- The list has no Network Load Balancer [doc].
- Body inspection: for an ALB, WAF inspects the first 8 KB by default, and a web ACL can raise this to 64 KB. Headers and cookies: the first 8 KB each ([oversize components](https://docs.aws.amazon.com/waf/latest/developerguide/waf-oversize-request-components.html)) [doc]. The CloudFront limit was not read [unverified].

## CloudFront VPC origins

From [VPC origins](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/private-content-vpc-origins.html) [doc]:

- The origin can be an Application Load Balancer, a Network Load Balancer or an EC2 instance in a private subnet. CloudFront is then "the single point of entry".
- An NLB must have a security group. An NLB with a TLS listener cannot be an origin. A Gateway Load Balancer cannot be an origin.
- CloudFront creates a service-managed security group `CloudFront-VPCOrigins-Service-SG`. Do not edit it.

## CloudFront origin timeouts

From [origin settings](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/DownloadDistValuesOrigin.html) [doc]:

- The response timeout is 30 seconds by default. It is the wait for the first response and the wait between two packets.
- For a POST, CloudFront drops the connection when the origin does not respond within the response timeout, and it does not try again.
- The response completion timeout is optional. In the example, it is 60 seconds and ends a response that takes longer.
- An account can ask for a higher response timeout quota.

## NLB security groups

- "You can associate security groups with a Network Load Balancer when you create it." ([NLB security groups](https://docs.aws.amazon.com/elasticloadbalancing/latest/network/load-balancer-security-groups.html)) [doc]

## WAF in front of an LLM API

- The AWS managed core rule set has the rule `SizeRestrictions_BODY`. It "inspects for request bodies that are over 8 KB (8,192 bytes)", and its action is Block ([baseline rule groups](https://docs.aws.amazon.com/waf/latest/developerguide/aws-managed-rule-groups-baseline.html)) [doc]. A long prompt is larger, so an LLM API must set this rule to Count.
- The AWS Load Balancer Controller attaches a web ACL to an ALB with the annotation `alb.ingress.kubernetes.io/wafv2-acl-arn`. The annotation `alb.ingress.kubernetes.io/load-balancer-attributes: idle_timeout.timeout_seconds=600` sets the idle timeout ([annotations](https://github.com/kubernetes-sigs/aws-load-balancer-controller/blob/main/docs/guide/ingress/annotations.md)) [doc].
- ACK has a WAFv2 controller, `aws-controllers-k8s/wafv2-controller`. Its latest release is v1.10.0, published on 2026-12-07 ([repo](https://github.com/aws-controllers-k8s/wafv2-controller)) [src].

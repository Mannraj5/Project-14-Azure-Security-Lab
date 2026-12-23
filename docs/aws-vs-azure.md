# The same control in AWS and Azure

The AWS column is what I built in my earlier identity, Terraform and posture labs.

| Control | AWS | Azure | The difference that matters |
|---|---|---|---|
| Stop unsafe resources for everyone | Service control policy | Azure Policy with `deny` | An SCP limits **permissions**: it decides which API calls are possible. Azure Policy checks the **content** of the request, so it can refuse a storage account because of one setting |
| Who can remove the guardrail | Only the management account | Anyone with Owner where it is assigned | An account admin in AWS can't touch the SCP. A subscription Owner can delete a policy assigned to that subscription, so assign it higher up |
| Keep to one region | SCP on `aws:RequestedRegion` | "Allowed locations" policy | The SCP needs exceptions for global services. The Azure policy leaves `global` resources out by itself |
| Report without blocking | AWS Config rule | The same policy with `audit` | Azure uses one engine for both. In AWS they are two services |
| Workload reads a secret | IAM role on the instance | Managed identity + RBAC role | Same idea. Azure's identity can be a separate resource shared by several workloads |
| CI without keys | IAM role trusting GitHub OIDC | Federated credential on a managed identity | Both match the token's `sub`. An AWS trust policy can use wildcards; a standard Azure credential must match exactly |
| Private path to storage | Gateway VPC endpoint (free) | Service endpoint (free) | An S3 gateway endpoint is a route. A service endpoint identifies the subnet, and the storage firewall then decides |
| Control plane log | CloudTrail | Activity log | The activity log is always on and kept for 90 days, but leaves out most reads. CloudTrail records read calls too |
| Posture score | Security Hub / Prowler | Defender for Cloud secure score | The basic Defender tier is free; Security Hub is charged per check |

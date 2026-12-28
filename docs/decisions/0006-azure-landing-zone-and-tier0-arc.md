# 0006: Azure landing zone and Tier 0 servers in Azure Arc

**Status:** Accepted (2026-12-28; proposed 2026-12-21)

## Context
- Before stage 5 the Azure side was one virtual network (`vnet-mslab`, 10.50.0.0/16) with one subnet and an
  NSG, a Key Vault with public access disabled and an optional test VM, all in `rg-mslab`, where the
  pipeline's `apply` identity is Contributor.
- Since 31 March 2026 new virtual networks get private subnets by default: a VM has no outbound
  internet access unless an explicit method is configured (NAT gateway, firewall, load balancer
  outbound rules or a public IP).
- Bastion Developer is free but connects to one VM at a time and does not support virtual network peering.
- Azure Firewall is billed per deployment hour plus per GB processed. Basic has threat intelligence
  in alert mode only, without DNS proxy, network FQDN rules or web categories; Standard adds all
  of these and can deny on threat intelligence; Premium adds IDPS and TLS inspection.
- Stage 5 onboards DC01 to Azure Arc for Defender for Servers. Extensions on an Arc-enabled server
  run with elevated privileges, so anyone who can write extensions on that resource can run code as
  SYSTEM on the domain controller.
- Contributor cannot assign roles (ADR 0002) or policies.

## Decision
**Resource groups by owner and lifecycle**

| Resource group | Content | `plan` | `apply` |
| --- | --- | --- | --- |
| `rg-mslab` | Log Analytics and Sentinel, Key Vault, data collection rules, SOAR playbooks | Reader | Contributor (as today) |
| `rg-mslab-net` | Hub, spoke, NAT gateway, Bastion, Azure Firewall | Reader | Contributor |
| `rg-mslab-app` | Application VM | Reader | Contributor |
| `rg-mslab-tier0` | Azure Arc resource of DC01 | None | None |

Resource groups and role assignments come from `scripts/bootstrap-azure.sh`, run by the
subscription owner, as today. On `rg-mslab-tier0` nobody holds a standing role: Owner is eligible
through PIM for Azure resources.

**Network**
- Hub `10.40.0.0/24` with `AzureFirewallSubnet`; spoke on the existing `10.50.0.0/16`, recreated in
  `rg-mslab-net`; hub–spoke peering.
- No public IP on any VM. Egress through a NAT gateway on the spoke subnet by default; with
  `enable_firewall = true`, a route table sends `0.0.0.0/0` to Azure Firewall Standard in the hub.
- Bastion Developer attached to the spoke, because it does not support peering. Production would use
  Bastion Standard or Premium in the hub, reaching spokes over peering.
- Network security groups deny all inbound traffic except SSH from the Bastion platform address to the
  VM and HTTPS from the workload subnet to private endpoints.
- Key Vault stays in `rg-mslab` (purge protection keeps its name reserved). The spoke has a private
  endpoint and a private DNS zone for it, which removes the `CKV2_AZURE_32` skip.
- The VM reads secrets with a user-assigned managed identity. The bootstrap creates it and assigns its
  only role, Key Vault Secrets User on the vault; Terraform attaches it to the VM.
- The VM has 4 GiB of memory (`Standard_B2als_v2`): Defender for Endpoint and Azure Monitor Agent run on it.

**Tier 0 in Azure Arc**
- An admin onboards DC01 interactively with Azure Connected Machine Onboarding on `rg-mslab-tier0`,
  activated in PIM. The pipeline never touches this resource group.
- The agent runs in monitor mode (`azcmagent config set config.mode monitor`): a Microsoft-managed
  allowlist of monitoring and security extensions, no remote connectivity, no machine configuration.
  The setting is enforced by the agent on the server and cannot be changed from Azure. Check with
  `azcmagent config list` that the allowlist contains the Defender for Endpoint and Azure Monitor
  Agent extensions.
- The subscription owner enables Defender for Servers Plan 2. The data collection rule lives in
  `rg-mslab` and is managed by Terraform; its association with DC01 is created by a Tier 0 admin.

## Alternatives considered
- **One virtual network with default outbound access:** simplest, but default outbound access does
  not apply to new networks and gives no control over egress.
- **Bastion Basic in the hub:** closer to production, billed for every hour of the trial.
- **Azure Firewall Basic:** cheaper, but threat intelligence only alerts and there is no DNS proxy
  or web categories. **Premium:** IDPS and TLS inspection at a higher hourly price and with an
  intermediate CA in Key Vault; possible as a one-off session.
- **`apply` with Role Based Access Control Administrator, constrained to one role:** keeps the assignment
  in code, but gives the pipeline a right to assign roles that a single bootstrap line replaces.
- **Arc resource in `rg-mslab`:** the pipeline's Contributor role would reach the domain controller.
- **Just-in-time VM access over a public IP:** replaced by Bastion and no public IPs at all.

## Consequences
- The bootstrap grows: three resource groups, role assignments for `plan` and `apply`, and the VM
  identity with its role. It has to run before the first plan that uses them.
- The previous virtual network and NSG are deleted and recreated in `rg-mslab-net`; nothing depended on them.
- Arc onboarding, Defender plans and the data collection rule association stay manual and
  documented. That is the price of keeping Tier 0 out of the pipeline.
- While deployed, the NAT gateway, the private endpoint and the VM cost money by the hour; the firewall only during sessions.
- Lab versus production: production keeps the firewall running, puts Bastion in the hub, adds DDoS
  Protection for public IPs, a private DNS resolver, VPN or ExpressRoute to on-premises and assigns
  policies at management group scope.

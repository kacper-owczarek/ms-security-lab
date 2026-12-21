# Microsoft Sentinel: data sources and cost controls

How the lab keeps Sentinel cheap, and what that costs in visibility.
Prices change; check the current [Microsoft Sentinel pricing](https://azure.microsoft.com/pricing/details/microsoft-sentinel/) before reusing any of this.

## Sources and billing

| Source | Table | Billed | Path into the workspace |
| --- | --- | --- | --- |
| Azure subscription activity | `AzureActivity` | No | Subscription diagnostic setting |
| Microsoft 365 audit | `OfficeActivity` | No | Microsoft 365 connector (needs unified audit log enabled) |
| Defender XDR incidents and alerts | `SecurityIncident`, `SecurityAlert` | No | Defender XDR connector (on by default in the Defender portal) |
| Entra ID sign-ins and audit | `SigninLogs`, `AADNonInteractiveUserSignInLogs`, `AADServicePrincipalSignInLogs`, `AuditLogs` | Yes | Entra ID diagnostic setting / Entra ID connector |
| Entra ID Protection | `AADRiskyUsers`, `AADUserRiskEvents` | Yes | Entra ID diagnostic setting |
| Defender XDR raw events | `Device*`, `Identity*`, `Email*`, `CloudAppEvents` | Yes | Defender XDR connector, per table (enabled only for stage 6) |
| DC01 security events (*planned*, stage 5) | `SecurityEvent` | Yes | Azure Monitor Agent on the Arc-enabled server, data collection rule with selected event IDs |
| Application VM (*planned*, stage 5) | `Syslog` | Yes | Azure Monitor Agent, data collection rule with selected facilities and levels |
| Azure Firewall (*planned*, stage 5, only while deployed) | `AZFW*` resource-specific tables | Yes | Diagnostic setting on the firewall |
| UEBA (*planned*, stage 6) | `BehaviorAnalytics`, `IdentityInfo` | Yes | Sentinel UEBA settings |

## Cost controls
- **Free trial:** the first 31 days after Sentinel is enabled on the workspace include up
  to 10 GB per day at no charge (Sentinel and Log Analytics ingestion).
- **Daily cap:** `daily_quota_gb = 1` on `law-mslab` (Terraform). When the cap is reached,
  ingestion of billable data stops until the next daily reset, and an operational event is
  logged. This is a hard cost fuse, not a security control: in production a cap means an
  attacker who floods logs can blind the SIEM, so caps are set well above normal volume and
  alerted on.
- **Retention:** 90 days, which is included with Sentinel.
- **Filter before ingestion:** data collection rules pick event IDs and Syslog facilities, so noise
  is never billed. Filtering is also a visibility decision: what the rule drops, no detection can see.
- **Defender for Servers Plan 2** includes a daily allowance of free ingestion for selected security
  tables per protected server; check the current terms before relying on it.
- **Budgets:** a subscription budget and a resource group budget with e-mail alerts.
- The Microsoft 365 E5 data grant for Sentinel applies to EA and CSP agreements; this lab's
  pay-as-you-go subscription does not rely on it.

## Checks
- Volume per table: `Usage | where TimeGenerated > ago(7d) | summarize GB = sum(Quantity) / 1024 by DataType | order by GB desc`
- Source health: [`kql/hunting/data-sources-health.kql`](../kql/hunting/data-sources-health.kql)

## Decisions outside Terraform
Connectors and diagnostic settings that need tenant or subscription-level rights are
configured by the owner, not by the pipeline (ADR 0003): the Entra ID and subscription
diagnostic settings, the Microsoft 365 connector and the Defender portal onboarding.

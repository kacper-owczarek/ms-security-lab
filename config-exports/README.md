# Configuration exports

Sanitized snapshots of the tenant configuration, so the repository documents the lab after
the Microsoft 365 trial ends. Produced by [`scripts/export-entra-config.ps1`](../scripts/export-entra-config.ps1)
and [`scripts/export-intune-config.ps1`](../scripts/export-intune-config.ps1), both read-only, run from the
managed admin device. Placeholders follow ADR 0001: `<tenant-id>`, `<domain>`,
`<user:alias>`, `<group:name>`, `<sp:name>`, `<ip-range>`.

| Folder | Content |
| --- | --- |
| `entra/conditional-access/` | Conditional Access policies, one file per policy |
| `entra/named-locations/` | Named locations, without their IP ranges (none configured, so no folder yet) |
| `entra/authentication-strengths/` | Custom authentication strengths (none configured, so no folder yet) |
| `entra/authentication-methods/` | Authentication methods policy (passkey profiles, TAP, Authenticator) |
| `entra/authorization-policy/` | User consent and default user permissions |
| `intune/configuration/` | Endpoint security, security baseline, Endpoint Privilege Management and settings catalog policies: definition ID and value |
| `intune/compliance/` | Compliance policies |

Re-run the scripts after a change and commit the diff: the export doubles as a change log.
Every export is reviewed by hand before commit; the scripts list GUIDs they could not map.

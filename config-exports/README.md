# Configuration exports

Sanitized snapshots of the tenant configuration, so the repository documents the lab after
the Microsoft 365 trial ends. Produced by [`scripts/export-entra-config.ps1`](../scripts/export-entra-config.ps1)
(read-only, Global Reader). Placeholders follow ADR 0001: `<tenant-id>`, `<domain>`,
`<user:alias>`, `<group:name>`, `<sp:name>`.

| Folder | Content |
| --- | --- |
| `entra/conditional-access/` | Conditional Access policies, one file per policy |
| `entra/named-locations/` | Named locations |
| `entra/authentication-strengths/` | Custom authentication strengths |
| `entra/authentication-methods/` | Authentication methods policy (passkey profiles, TAP, Authenticator) |
| `entra/authorization-policy/` | User consent and default user permissions |

Re-run the script after a change and commit the diff: the export doubles as a change log.
Every export is reviewed by hand before commit; the script lists GUIDs it could not map.

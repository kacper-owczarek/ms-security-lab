# 0004: On-prem lab simplifications

**Status:** Accepted

## Context
The on-prem part of the lab runs on one laptop with Hyper-V and 24 GB of RAM.
It must imitate a small hybrid company without the cost of a full Tier 0 estate.

## Decision
- One domain controller (DC01) also hosts DHCP and, in stage 2, the Cloud Sync agent
  and the Defender for Identity sensor. In production these would be separate Tier 0 servers.
- The domain admin account (`adm-kacper`) is on-prem only and is never synchronized to
  Entra ID; the built-in Administrator is kept as an emergency account.
- The forest is `ad.lab.<domain>` with `lab.<domain>`, a domain verified in the tenant, as an
  additional UPN suffix, so users are synchronized with matching sign-in names.
- The office network is an internal Hyper-V switch with NAT; DC01 provides DNS and DHCP. The
  Entra-joined machines (WS02, PAW01) use the Hyper-V Default Switch and do not depend on DC01.
- Windows Server and Windows 11 run on evaluation licenses.

## Consequences
A single DC is a single point of failure and there is no AD replication to observe.
With one Cloud Sync agent on DC01, password writeback depends on DC01: when it is off,
users can still sign in to the cloud (password hash sync), but password changes, SSPR
and user-risk remediation (CA005) fail. Production runs at least two agents.
Attribute changes stop too, and quietly: on 2026-12-27 the sync job was found in quarantine, most
likely because DC01 had been off for long periods, and nothing pointed to it except a missing
`department` value. Restarting the provisioning fixed it. Production sets a notification email for
the job; the lab plans a detection rule in stage 6.
Checkpoints taken before larger changes replace backups.
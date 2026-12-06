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
- The forest uses a subdomain of a verified public domain, with the public domain as
  the UPN suffix, so users can be synchronized with matching sign-in names.
- The lab network is an internal Hyper-V switch with NAT; DC01 provides DNS and DHCP.
- Windows Server and Windows 11 run on evaluation licenses.

## Consequences
A single DC is a single point of failure and there is no AD replication to observe.
Checkpoints taken before larger changes replace backups.
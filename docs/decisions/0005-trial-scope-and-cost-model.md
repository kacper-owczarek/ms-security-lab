# 0005: Trial scope and cost model

**Status:** Accepted (2026-12-21)

## Context
The Microsoft 365 E5 trial and the Azure free credit both end around 2027-01-07. The original plan
treated low cost as a design goal: no Azure Bastion or Azure Firewall, no paid Defender for Cloud
plans, and nothing beyond identity, endpoints and mail from the E5 suite. That left out Defender for
Cloud Apps, Purview, attack simulation training, Endpoint Privilege Management and Exposure
Management. These are the capabilities a security engineer is expected to know in organizations
built on Microsoft, and the hardest to reproduce once the trial ends.

## Decision
- Order the work by cost after the trial. Capabilities licensed only by E5, or covered by a free
  trial period, come first. Capabilities that stay cheap afterwards wait: Windows Hello for Business,
  App Control, update rings, token protection, Azure Policy, extra detection rules.
- Deploy costly Azure resources on demand: a Terraform toggle per resource (for example
  `enable_firewall`), sessions of a few hours, `destroy` afterwards. Defender for Cloud plans run
  only within their 30-day free period, with the end date tracked.
- Restructure the remaining stages: 3 endpoints, 4 mail, data and SaaS, 5 Azure and servers,
  6 simulations, detections and SOAR, 7 publication (after the trial).
- Mark every item in a stage as must, should or nice-to-have. If the schedule slips, drop in this
  order: Azure Firewall sessions, the end-to-end scenario, Exposure Management, attack simulation.
- Model the lab as one simulated organization ([organization.md](../organization.md)), so new
  controls extend one design instead of adding unrelated demos.

## Consequences
- Azure spend rises within the credit; budgets, the Log Analytics daily cap and on-demand
  deployments keep it bounded.
- More configuration lives outside Terraform (tenant settings, Defender plans, Purview, Defender
  for Cloud Apps). Sanitized exports and screenshots carry the evidence after the trial (ADR 0001).
- After the trial, Microsoft 365 Business Premium or a pay-as-you-go subscription keeps part of the
  lab running. Defender for Cloud Apps, Defender for Office 365 Plan 2, Defender for Identity, PIM,
  Exposure Management and most of Purview would not; that is why they come first.
- Write-ups in stage 7 are written from exports and reports, after the tenant is gone.

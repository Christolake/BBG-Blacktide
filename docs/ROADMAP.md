# Blacktide — development backlog

Snapshot 2026-12-08; proposals below are not commitments or completed features.
Confirm priorities with the developer. Recheck current source, PRs and tests
before each task; do not duplicate an implementation already present.

## RC stabilization (release/1.3.0)

- Resolve verified bugs and security regressions without expanding scope.
- Validate Company chat provisioning/recovery, officer onboarding and renewal,
  shared bank visibility, announcement permissions, roster and cross-guild
  synchronization using authorized in-game tests.
- Preserve gamepad navigation, theme/skin consistency, locale completeness and
  existing player data during updates.
- Do not activate production trust policy or publish a release without
  leadership/developer approval.

## Development experiments (separate branches)

- Grudgekeeper interoperability: existing `dev/grudgekeeper-compat` branch.
  Investigate import of compatible kill orders into Bounty Board and possible
  completion notifications; verify current upstream format and permissions,
  de-duplicate, and never bypass normal bounty confirmation checks.
- Spoils of War / Dad KP: build a configurable loot-points data model and
  Roster integration after leadership confirms rules, visibility, adjustments,
  audit, attendance and award process. Do not assume the points formula.
  Member read-only visibility versus officer-only editing is a design candidate.
- Warband / raid readiness: explore a neutral preparation module for PvP and PvE,
  supplies, roles and optional bank coordination. Do not assume what guild
  leadership's placeholder will become.
- Company availability: evaluate safe channel continuity without an officer
  online in both BST and pre-BST modes, live refresh without requiring reload,
  and explicit status/recovery UX; do not weaken trust or credential isolation.
- Universal identity: separate stable internal IDs and localization from
  editable guild-facing names, emblem and palette; preserve Blacktide preset.
  Inventory legacy filenames/identifiers and plan migrations rather than
  blanket find-and-replace.
- Explore future Clans/Houses and other integrations only after core MVP.

## Development infrastructure

Create a safe local Windows/VS Code deploy workflow using the existing
sandbox builder, preserving test state and separating RC from DEV. See
[DEVELOPMENT.md](DEVELOPMENT.md). This automation is not yet installed.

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

## Updated planning baseline — 2026-12-27
The following supersedes the earlier scheduling assumptions, not security or release constraints. Target: launch Bound Together as a separate addon before June 21, 2027, while migrating Blacktide internally to the shared architecture. Dates are planning targets; verify implementation against source and PRs. See [Backlog](BACKLOG.md), [Architecture](ARCHITECTURE.md), [Decisions](DECISIONS.md), [Handoff](HANDOFF.md).

| Month | Theme | Scope |
|---|---|---|
| January | Foundations | Bug fixes, PR review, onboarding for members/officers/GM, What's New, modular Core/Reader/Engine, Kraken icons, Placed Notes and Deeds export design. |
| February | Beyond Realms | Hardcore and memorials; cross-ruleset feasibility; BST compatibility; Deeds companion and signed publishing; separate Dad KP from loot engine. |
| March | Legacy | Achievements, community talents and cosmetic rewards; Living Deeds and historical discovery; traditional/custom DKP rules; pixel avatar engine. |
| April | A Living World | RP profiles (external preferred, native fallback), Houses/Kinship, Beckon feasibility, Musician Lite receiver, Kraken's Wrath real-time prototype, adventure notes. |
| May | Unification | Company identity, granular permissions, module manager, dual-package build and migration rehearsals, private beta; external incident ledger and intelligence only with moderation safeguards. |
| June | Bound Together 2.0 | Independent universal release; Blacktide exclusive release on shared architecture, preserving its existing update path and data; documentation. |

Critical path: modular architecture, security, compatibility, migration and onboarding. External integrations and additional games must not block release. Game Pit prototype needs two/four-client latency tests and no valuable competitive rewards until integrity is established. Ocarina Battle Bard is a related optional project, not a release gate. Preserve earlier experiments below/above as candidates; verify status before work.

### Product split (approved)
Both products remain independently installable and distributable. Shared core/module fixes feed both builds; exclusive Blacktide assets and rules remain edition-specific. Validate separate packaging, updater identity and namespaces. Native organization provider is proposed: January shared provider interface, February native events, March crews/attendance/wishlists, April loot integration, May non-GoW beta, June release subject to validation.

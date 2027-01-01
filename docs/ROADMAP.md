# Blacktide — development backlog

Reviewed 2026-12-28 against Blacktide.toc 1.3.15 and the local source.
The original 2026-12-08 handoff targeted release/1.3.0.
Test files below identify coverage to review. In-game results remain unverified.
Confirm priorities with the developer. Recheck current source, PRs and tests
before each task; do not duplicate an implementation already present.

## BT-10 and BT-11

Guild Vault belongs to War Council. Pinned Notes belongs to Deeds.
Keep each within its parent module, with existing shortcuts intact.
The Campfire profile pilot remains separate from the private journal.

The local officer guide opens from War Council, General settings and
`/bt setup officer`. Check the primary and sister guild master paths,
missing approvals, approaching expiration, chat recovery and rank loss
with real clients. Opening the guide must leave authority and reminders intact.

The first internal API in `Modules.lua` resolves versioned Reader, Engine
and Protocol operations for administration and Deeds. The existing handlers
still own their permissions. Keep one TOC and the existing SavedVariables.

1. Exercise the existing slash commands and the new `/bt deeds notes list`
   shortcut with both skins. Check missing providers and version mismatches.
2. Separate passive viewing from active behavior before adding module switches.
   Vault currently requests updates when opened. Reading notes can still
   record discoveries. Preserve the existing privacy and access checks.
3. Move remaining entry points and event handlers incrementally. Test upgrades,
   mixed versions, disabled engines and reconnects before exposing new modes.

## First-time setup

Implemented locally in `Welcome.lua`. New installations start with a count
on the minimap button. Keep Kraken tentacles, swirl and glow available in
Settings and preserve saved choices on upgrade. This revises the removal
proposed in PR #66. Reopen setup from General or with `/bt setup`.

Verify both skins, the configured audio levels and mute indicators, location
consent, gamepad navigation and the optional effects on square minimaps in
WoW Forever. BT-01 now has local square-edge placement and effect scaling.
Verify clipping and layering with the default UI, ElvUI and SexyMap before closing it.
New pinned notes are shared with the current guild. Existing private notes require
explicit publication by the author with /bt note publish <number> after /bt note list.
Check /bt note sync with two clients, including reconnect, withdrawals and delayed likes.
The author and reader must overlap online to exchange updates. Discovery grants one
Tidecoin and each unique character like grants the author three. Wallets are local
and unsuitable for trades or raid accounting.

## Stabilization

- Resolve verified bugs and security regressions without expanding scope.
- Validate Company chat provisioning/recovery, officer onboarding and renewal,
  shared bank visibility, announcement permissions, roster and cross-guild
  synchronization using authorized in-game tests.
- Preserve gamepad navigation, theme/skin consistency, locale completeness and
  existing player data during updates.
- Do not activate production trust policy or publish a release without
  leadership/developer approval.

## Existing features to verify

- Grudgekeeper integration exists in `GrudgeLink.lua`. Check duplicate orders,
  adoption of the player's own orders and kill notifications against the current
  upstream format. Preserve bounty confirmation rules. See `tests/grudge_adopt.lua`.
- Spoils of War / Dad KP has a ledger and session pilot. Review
  [the pilot limits](RAID-POINTS.md), `tests/raid_points.lua` and
  `tests/raid_points_session.lua` before changing policy or formulas.
  Keep real loot awards outside the pilot.
- Warband already supports opt-in availability and activity and role filters.
  Verify that sharing ends on logout or reload. See `tests/warband.lua`.
- Game Pit supports Company tables and invitations. Check that deferred
  invitations remain available for two minutes and expire afterward.
  See `tests/game_pit.lua`.

## Development proposals (separate branches)

- Explore supplies and optional bank coordination for Warband.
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
[DEVELOPMENT.md](DEVELOPMENT.md). Check local editor tasks and deploy scripts
before adding automation. Verify isolation before running both editions together.

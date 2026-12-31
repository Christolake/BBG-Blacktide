# Development backlog
Updated 2026-12-27. P0 = release-critical foundation; P1 = next sprint; P2 = follow-up. Reports are not confirmed root causes.

| ID | Priority | Status | Task / acceptance |
|---|---|---|---|
| BT-01 | P1 | REPORTED | Tentacular animation appears behind square minimap (suspected ElvUI). Reproduce; inspect shape, anchors, scale, clipping and strata. Test Blizzard, ElvUI, SexyMap and Swirl. |
| BT-02 | P1 | REPORTED | Bounty screenshot captured after resurrection rather than target death. Correlate kill evidence and screenshot timing; avoid false claims. |
| BT-03 | P1 | REPORTED | Repeated leave/rejoin alerts. Add deduplication, cooldown and dismiss behavior without hiding distinct events. |
| BT-04 | P1 | REPORTED | Boss banners visible during raid but Dad KP alerts not observed. Verify session, awards, recipient filters and settings independently; absence of alerts is not proof of missing awards. |
| BT-05 | P1 | APPROVED | Boss Defeated: show team and Iron Lord when reliably identified, independent of loot system. Omit unknown fields. |
| BT-06 | P1 | PROPOSED | Boss banner: improve contrast, hierarchy, wrapping, compact mode and configurable position; use guild members wording, show total only when known. |
| BT-07 | P1 | PROPOSED | Boss portrait: investigate native unit portrait/model display ID, including Forever custom bosses; fallback to Company crest. Validate remote rendering and resource bounds. |
| BT-08 | P1 | REVIEW | Review open PRs and current BST/relay regressions; do not assume earlier reports remain open. |
| BT-09 | P0 | APPROVED | First Launch Wizard: language, skin, notifications, minimap, controls, privacy; preserve existing preferences. |
| BT-10 | P0 | APPROVED | Officer onboarding and GM setup; verify actual authority, never grant permissions via UI. |
| BT-11 | P0 | APPROVED | Modular Core/Reader/Engine foundation and migration plan. |
| BT-12 | P1 | PROPOSED | What's New, Kraken rank icon refresh, module manager. |

| BT-13 | P1 | APPROVED | Per-raid Spoils of War opt-out before automatic StartRaid. Authorized raid runner chooses Start or Skip This Raid; persist scoped decision across reload, zone and roster changes; permit explicit later activation; no Dad KP awards/deductions, declaration prompts or managed loot while skipped; preserve normal rolls and independent boss records. Test concurrent crews, reconnect, new raid reset and authorization. Inspect LootRoll.lua StartRaid and RaidPointsSession.lua. |

| BT-14 | P1 | REPORTED | Boss Defeated banner missing in linked sister guild. Trace producer, transport/relay, receiver, trust and alert filters; reproduce both directions with ordinary members and officers. Deduplicate local/relayed events; preserve authorization and preferences. |
| BT-15 | P1 | APPROVED | Audit Company-wide scope across shared features; linked guilds should behave as one organization wherever game APIs, privacy and authorization permit. Preserve raid-specific loot authority, guild-specific operations and explicit visibility. Test mixed versions and offline recovery. |

## Evidence
Raid stream: Amethrax, The Barrow Deeps; banner 3:56 and 10 guild members, DBM 3:56.97. Banner wrapped and overlapped other UI. One observation, not a comprehensive test.

## Maintenance
Link issues/PRs and test evidence as available. Move to VERIFIED only after relevant tests; record remaining in-game checks. Do not publish private incident details or security material.

- BT-09 onboarding acceptance criterion (approved): splash screen includes addon audio output channel selector and displays current configured WoW channel volume percentages and mute states where supported; read actual CVars, refresh on changes, distinguish configured volume from live signal metering. Do not change game audio settings without user action.

- Deeds (APPROVED improvement): reusable page-curl transition with two preloaded page containers, rectangular text clipping, masked texture fold and shadows, reverse navigation and reduced-motion fallback. Verify Forever UI APIs.
- Pinned Notes / Living Deeds (PROPOSED research): discoverable location-bound lore markers (scrolls, memorials, runes), proximity interaction, map fallback, editorial permissions; investigate supported world projection only, no combat/instance overlays or client modifications.

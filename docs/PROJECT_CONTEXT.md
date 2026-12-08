# Blacktide — project handoff

Snapshot: 2026-12-08. Reference RC: `release/1.3.0` at `88b6067`
(TOC 1.3.0-rc1). Verify the actual branch and commit before edits.
Repository: Christolake/BBG-Blacktide. Target: WoW Forever, Lua 5.1.
Lead developer: Lakhae Sunblight (do not confuse with other contributors or
guild leadership). The addon is intended for CurseForge and WowUp distribution.

## Product intent

Blacktide and The Tide Rises (TTR) are linked in-game guilds in a single Company.
The MVP aims to make them feel like one organization while respecting real
guild rank, membership and security boundaries. Installation is optional.
Shared guild chat is enabled by default and clearly identifies its guild of
origin, including relayed messages from guildmates without the addon where
supported. Native officer chat is not shared between guilds by default.
Any future separate officer discussion feature requires an explicit policy
decision and independent receiver-side authorization.

Guild leadership's earlier MVP decisions included combined guild-bank audit
views for authorized officers; a public Top Donors view with donation amounts;
and cross-guild officer announcements, subject to authenticated permissions.
These policies do not grant permissions beyond the game's own APIs.
Current implementation and latest leadership instructions take precedence.

## Vocabulary and presentation

- Company: linked organization. Guild: individual WoW guild. Clans/Houses:
  reserved for future internal roleplay groups.
- Current UI uses Company, War Council, Roster, Settings, The Campfire,
  Bounty Board and the approved War Council card labels. Do not revive Armada,
  Fleet or Rigging as visible names. Some internal filenames and message or
  persistence identifiers still use legacy names; see code before changing.
- Long-term direction: neutral reusable module IDs, guild-configurable display
  labels and cosmetic identity (GM policy), with a Blacktide preset preserving
  current presentation. This is a proposal, not a shipped feature.
- Original rugged Horde war-camp style, not a pirate fleet; approved icon
  reference and materials are in [VISUAL-IDENTITY.md](VISUAL-IDENTITY.md).
  Preserve theme selection and local guild heraldry. Prefer separate base and
  recolorable overlays when practical; do not bake focus rings into art.
- Support keyboard/mouse and gamepad, including focus, scroll, confirm/cancel,
  and escape/close behaviors; check both normal and narrow layouts.
- English, Argentine Spanish, Canadian French (frCA), Brazilian Portuguese.
  Keep locale keys synchronized; do not convert Canadian French to European
  French. Use localized UI labels rather than hardcoded untranslated strings.
- Bounty Board: approved scroll-based list/detail layout, list default and
  grid option; target name class-colored, real numeric level (not skull),
  same-level white, with other colors following game difficulty conventions.

## Architecture and sources of truth

Start with Blacktide.toc (load order), Main.lua/UI.lua/Settings.lua (navigation),
Config.lua/Core.lua/Locale*.lua (configuration and localization),
Security.lua/Trust*.lua/Officers.lua/Comms.lua/Network.lua (authorization and
transport), Fleet.lua (legacy internal Company channel module).
Bounty.lua/BountyPay.lua/Rivals.lua/GrudgeLink.lua handle related bounty features;
Crew.lua/Players.lua/Registry.lua/Links.lua, Bank.lua/Ledger.lua and
Voyages.lua cover other guild functions. Inspect source before assuming module
behavior. Existing plans may describe an older development stage.

See [DEVELOPMENT.md](DEVELOPMENT.md), [SECURITY.md](SECURITY.md),
[ROADMAP.md](ROADMAP.md), CHANGELOG.md and development/README.md.
This public handoff summarizes durable development decisions, not the complete
private conversation history or confidential security reviews.

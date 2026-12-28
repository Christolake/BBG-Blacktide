# Bound Together architecture
Status: approved direction; implementation details proposed until reviewed.

## Core and modules
Use a shared source tree with two independently packaged addons. Repository topology is a build-design decision. Core owns transport, version negotiation, validation, security, permissions, persistence, localization and common UI. Modules expose versioned Protocol, Reader and Engine interfaces. Candidate modules: Company, War Council, Spoils of War, Campfire/Houses, Deeds, Game Pit, Ocarina integration, Bounty Board, Legacy and Warcrest Forge.

Active: reader plus full engine subject to permissions. Passive: receive permitted content and invitations, read or listen, no gameplay, editing or administrative operations. Not installed: Core recognizes supported envelopes and offers available basic previews; no promise of full rendering without reader assets. Ship lightweight readers with the base package. Game Pit invitations remain visible but joining requires active engine; Ocarina playback remains available if protocol permits; Living Deeds can be read without authoring tools. Provide per-module mute and capability negotiation. Disabling a module must not disconnect the community. Never confuse module activation with authorization. Do not broadcast sensitive data to unauthorized clients.

Use separate TOCs and load-on-demand where compatible; WoW cannot generally unload Lua at runtime, so disable handlers or require reload as appropriate. Bound message sizes, rates, caches and rendering costs. Test mixed versions and missing modules.

## Identity and migration
Blacktide remains a standalone exclusive addon; Bound Together launches as a separate universal addon. Share core and reusable modules through build-time composition, with edition-specific configuration and assets. Blacktide retains /bt, its existing distribution identity and SavedVariables migration path. Bound Together receives its own distribution identity, TOC, namespace, SavedVariables and non-conflicting command. Do not assume cross-edition communication or simultaneous loading is safe until tested. Inventory schemas and signed data; implement versioned, idempotent migration with backup/recovery. Never silently alter signed payloads or weaken trust. Test upgrades in CurseForge and WowUp, fresh installs, rollback and mixed clients before release. Use distinct install folders and package manifests. Shared fixes must be tested and packaged for both products; releases may be independently versioned. Do not leak exclusive content into universal builds.

## Deeds and integrations
Website structured JSON/API -> external companion -> validation and authorized editorial publication -> signed distribution -> Deeds reader and geographic notes. No direct HTTP from addon. Stable deed/revision IDs, map IDs and coordinates, provenance, expiry, deduplication and deletion semantics. Historical notes link to full entries; personal/RP/adventure notes remain distinct. Preserve existing editorial authority. External integrations (MSP, Kinship RP, Beckon, Musician, GoW) require protocol/API and licensing verification; do not assume interoperability. Ocarina receiver is lightweight; Battle Bard is a separate optional engine.

## Security and testing
Follow SECURITY.md and DEVELOPMENT.md. Validate incoming messages, enforce authorization at operation boundaries, and keep production/dev isolated. Test Lua 5.1, locales, gamepad, migration, malformed input, mixed module states, performance and in-game behavior. No private keys or player data in public docs.

## Organization providers (proposed)
Shared interfaces for events, crews, attendance and wishlists; GoW adapter and native provider. Blacktide retains GoW. Universal users can choose native or external provider; hybrid mode requires explicit authority per entity. Native synchronization is offline-tolerant, not a 24/7 server. Verify API and security constraints.

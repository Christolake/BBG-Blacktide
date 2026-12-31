# Agent handoff
Updated 2026-12-27. Documentation planning snapshot, not a code audit.

## Next sprint (December 28)
1. Inspect current branch, TOC, open PRs, tests and existing implementations.
2. Reproduce minimap notification compatibility and raid banner reports (BACKLOG.md).
3. Investigate Dad KP alert flow separately from boss detection.
4. Review onboarding and module API design; implement on development branch, not RC.
5. Coordinate Deeds structured export and Placed Notes with maintainers; inspect existing helper and PR #65 status before duplicating work.
6. Update roadmap/backlog with evidence and PR links.

## Current constraints
No runtime fixes, release or in-game tests are claimed by this documentation update. Exact version and PR status must be checked live. Preserve existing security, data, localization and gamepad support. See AGENTS.md and existing project docs.

## Handoff template
Date / branch / commit; completed changes; tests and exact results; remaining risks; next task IDs; decisions needing approval. Never include credentials, private player data or sensitive security context.

## Latest approved direction
Blacktide stays a standalone exclusive addon; Bound Together launches separately on the shared architecture. Do not plan a rename or replacement of Blacktide. Design dual packaging and preserve its existing updater/data identity. Native organization provider is proposed, not implemented.

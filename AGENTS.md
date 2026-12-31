# Blacktide — instructions for coding agents

Read [project context](docs/PROJECT_CONTEXT.md), [development workflow](docs/DEVELOPMENT.md),
[security boundaries](docs/SECURITY.md), and [roadmap](docs/ROADMAP.md) before making
substantive changes. The approved visual reference is [Visual Identity](docs/VISUAL-IDENTITY.md).
All user-facing text follows [Writing Style](docs/WRITING-STYLE.md).
Check current Git status, branch, TOC and relevant source/tests first: these documents are
a handoff, not a substitute for the current code or the developer's latest instructions.

- Work in the checkout chosen by the developer. Preserve unrelated local changes.
- RC is for focused bug fixes, security fixes, localization and regressions. New features
  belong on a development branch; transfer only independently reviewed fixes to the RC.
- Never merge an entire experimental branch into RC merely to transfer a fix.
- Keep production and development runtime data, commands and communications isolated.
  Follow development/README.md; do not run both editions together until isolation is validated.
- Run the relevant tests and package checks before deployment; report exact results and
  what remains untested in-game. Never invent test results.
- Do not commit, push, merge, tag, publish or change authority/configuration without the
  developer's explicit authorization for that operation. Do not create real keys in tests.
- For each authorized commit that includes work by Codex, include the following
  trailer exactly once after a blank line at the end of the commit message.
  Preserve the original author and any other co-author trailers.

  `Co-authored-by: Codex <noreply@openai.com>`

- Do not store private developer/security context, credentials, player data or local paths
  in tracked files. This is a public repository.
- Keep Lua 5.1 compatibility, gamepad and mouse/keyboard usability, and all supported locales.
  Spanish should be natural Argentine Spanish; French is Canadian French (frCA).
- Company is the linked-guild organization; guild means the actual WoW guild. Respect
  existing protocol, persistence and migration compatibility when renaming internal symbols.
- Prefer small, reviewable changes and original, consistent UI art. Do not revert approved
  design or guild policy on the strength of an older audit or chat summary alone.

## Planning and handoff
Read [Backlog](docs/BACKLOG.md), [Architecture](docs/ARCHITECTURE.md), [Decisions](docs/DECISIONS.md) and [Handoff](docs/HANDOFF.md) before choosing work. Update affected documents with each authorized change. Use PROPOSED, APPROVED, IN PROGRESS, IMPLEMENTED, VERIFIED, DEFERRED (or REPORTED/REVIEW for unverified bugs). Never infer completion from a plan. Record branch, commit, tests, unresolved risks and next steps. Preserve existing security and release approval requirements.

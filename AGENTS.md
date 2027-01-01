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

## Token-efficient workflow (especially UI fixes)

Apply these rules by default to reduce unnecessary Codex usage without weakening correctness.

- For UI-only requests, start with the named screen, widget, texture, or symptom. Locate its implementation with targeted filename/symbol searches; inspect only relevant code and direct dependencies. Expand scope only when evidence requires it.
- Read relevant portions of the project documents linked above. Avoid dumping entire documents, repository trees, logs, or files into context when a targeted excerpt is sufficient. Security boundaries remain mandatory for security-sensitive changes.
- Prefer the smallest complete UI fix. Reuse existing frames, styling, textures, helpers, and patterns; avoid unrelated refactoring, formatting, or asset regeneration.
- Do not conduct repository-wide audits, broad dependency analyses, or speculative cleanup for localized visual changes unless requested or evidence requires them.
- Keep tool output short: focused searches, bounded file ranges, concise diffs, and error summaries. Do not repeat searches or reread unchanged files without reason.
- For simple layout, anchor, layering, font, color, or spacing changes, validate modified paths and relevant checks. Clearly identify what still needs visual verification inside WoW; never claim an in-game test was performed.
- When UI work touches shared rendering, saved settings, combat restrictions, gamepad navigation, or localization, expand validation to those boundaries.
- For signatures, authentication, authorization, relay, Company membership, or cross-guild synchronization, prioritize security and regression coverage over token savings.
- Keep final reports concise: changes, files touched, tests, and remaining in-game checks or risks. Avoid lengthy progress narration and unsolicited documentation.
- For long sessions, provide a compact handoff with relevant paths, decisions, and outstanding work instead of carrying unrelated history forward.
- Efficiency does not override required checks, existing instructions, or Git authorization rules.

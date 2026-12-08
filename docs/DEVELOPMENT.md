# Blacktide — development and local testing

## Git and release workflow

As of 2026-12-08: `main` is the live baseline (v1.2.2);
`hotfix/1.2.3-security` is the separate 1.2.3 hotfix;
`release/1.3.0` is 1.3.0-rc1; `dev/grudgekeeper-compat` is experimental.
Check remote refs and current source before relying on this snapshot.
Older feature/company-security was incorporated into the RC.

Use separate worktrees or checkouts for RC and experimental development.
Never reset or overwrite unrelated user changes. Stage individual fixes and
their tests; transfer fixes shared by both branches with selective reviewed
commits, not a blanket merge. New features stay in DEV. Do not publish or
push without explicit authorization. Do not create release tags as part of
a local test build.

## Tests

See .github/workflows/check.yml for authoritative commands and dependencies.
From repo root (with Python, Lua 5.1 and lua-bitop installed):

```sh
python3 tests/check_package.py
lua5.1 tests/run.lua
lua5.1 tests/ui_rework.lua horde
```

Run Lua 5.1 syntax checks (`luac5.1 -p`) on changed Lua files, plus relevant
targeted suites from tests/ and development/. CI checks generated sandbox
assets, the test center and BST windows. Do not mistake passing simulation
for successful tests inside WoW.

## VS Code / Codex and WoW (Windows)

Open the existing local clone in VS Code, select Codex and authenticate.
Ask Codex to read AGENTS.md and this documentation, inspect the current branch
and local modifications, and locate the actual WoW Forever installation
before building a deployment script. Do not assume a retail/Classic path.
Local editor/agent configuration and real installation paths stay untracked.

Existing supported sandbox procedure (see development/README.md):
```sh
python development/build_sandbox.py <outside-directory>
```
Copy the generated BlacktideDev folder to the actual game's Interface/AddOns
directory. Disable normal Blacktide while testing the sandbox under its current
documented constraints. Use /btdev dev with the local test credential.
RC uses /bt. Both folders may be installed, but simultaneous operation is
not yet certified. Do not deploy generated credentials or practice exports.

Proposed local automation (not implemented yet):
- Configure explicit, verified AddOns path and separate RC/DEV source trees.
- Build into staging, validate manifest and tests, then replace only the
  intended addon's files. Stop on failure; never touch other addons or WTF.
- Preserve the last good build for rollback; do not copy an entire Git checkout.
- The existing sandbox builder creates a temporary test credential per build.
  Validate a safe stable local-only credential strategy or explicitly refresh
  test login; never reuse a production credential. Two-client sandbox tests
  must use the same generated build.
- Keep auto-deploy scoped to validated local edits, preferably via a VS Code
  task run after each completed change; a debounced watcher may be added later.
  No automatic git pulls across dirty worktrees, pushes or public releases.
- Reload in game with /reload for existing loaded file changes; restart the
  client where new files, TOC changes or addon discovery require it.

When developing from web ChatGPT, review and synchronize authorized Git
changes locally before deploying. Local Codex can work on the actual checkout;
this repository document is the handoff, not a shared live chat transcript.

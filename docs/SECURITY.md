# Blacktide — security boundaries for development

This is a public engineering policy, not a vulnerability report. Do not add
private audit reports, exploitable findings, production channel details,
private keys, signing material, or identifiable player records.

- BST (Blacktide Security Trust) and signed authority/roster documents provide
  a stronger trust layer; preserve role separation, membership checks,
  revocation, expiry, renewal and recovery. Local guild authority must respect
  the actual game roster; do not trust arbitrary client claims.
- Treat remote addon payloads, names, chat, links and synchronization data as
  untrusted. Validate formats, bounds, identity, authority, replay/revision
  handling, rate limits and destination. Check authorization again at send
  time for queued sensitive operations. Hiding UI is not access control.
- Do not infer independent accounts from character counts. Any member-based
  channel recovery design requires a documented threat model; arbitrary
  quorum numbers alone are not proof of trust. Prefer a secure failure or
  clearly limited functionality to leaking credentials or relaxing authority.
- Keep officer-only information restricted; do not automatically relay
  native officer chat. Do not use a normal member as an authority merely
  because their client is online.
- Preserve server permission restrictions. Simulated or preview roles cannot
  grant real game privileges.
- Keep BlacktideDev separate from production DB, network, commands and
  credentials. Only fictional data and disposable test credentials belong in
  automated fixtures and practice sessions.
- Never weaken validation for compatibility, UI convenience or debugging.
  Redact secrets from output and do not publish arbitrary test builds.
- Public packaging must exclude tests, tools, development and documentation.
  Run tests/check_package.py and existing CI checks before considering release.
- Evaluate security changes with focused regression tests and authorized
  in-game verification; report gaps privately to the developer.

Private audits and live security configuration are maintained separately.
Do not treat this document as a certification of the current code.

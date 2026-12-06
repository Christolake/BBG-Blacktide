# Local-only development edition

Run `python development/build_sandbox.py <outside-directory>` from a checkout.
Copy the resulting BlacktideDev directory into AddOns, disable live Blacktide,
and use `/btdev dev` in Artissanus Gherræ. The builder creates a private
temporary local credential; store it in your vault. It is not a production
or recovery key. The sandbox uses independent saved data and does not
transmit production addon messages or join shared channels. This is a local UI preview,
not an override of real game-server permissions; use the automated fixtures
for synthetic trust and cross-guild scenarios.

Do not package or distribute the sandbox. No developer authorization is
available in the normal addon.

## Officer onboarding preview

After local authentication, use `/btdev bst preview primary` or
`/btdev bst preview officer` to walk through the two onboarding paths.
All data and actions in this preview are fictional; no real keys or documents
are required. Use `/btdev bst renewpreview` or `/btdev bst renewpreview broken`
for the renewal and roster-change windows.

## Security Test Center

After authenticating locally, open `/btdev security`. The development-only
window includes a rank inspector, isolated synthetic scenarios and a redacted
copyable report. Run each group or all groups; use Export report and Ctrl+C.
Closing the local session removes access. Test results are not persisted.

The inspector models configured ranks, not a grant of actual game permissions.
Synthetic clients exercise the same trust/authorization modules with test
fixtures. A pass is not approval for a live release or a substitute for
authorized in-game testing. Existing production credentials are unchanged.

## Opt-in Company Test Network

Copy the **same generated BlacktideDev build** (not two independently generated
builds) to both clients. Disable normal Blacktide on both. The local credential
also unlocks a synthetic test network on a real TTR officer (ranks 0–2);
it does not grant any production privileges or enable TTR's real guild UI.

After `/btdev dev` on each client, use `/btdev net pair <other-character>`
on each, with their exact in-game names (not roleplay names). Then use
`/btdev net status`, `/btdev net chat`, `/btdev net horn`,
`/btdev net roster`, `/btdev net ledger`, `/btdev net muster`,
and `/btdev net recovery` to test fixed synthetic payloads in each direction.
`/btdev net retry` retries the handshake; `/btdev net stop` clears the connection.
A separate authenticated addon-whisper transport is used; no public channel,
actual guild chat, roster, bank, calendar events or production credentials are
transmitted. This validates live transport only, not production module
synchronization or the actual Company's chat bridge.

## Company Simulation (two clients)

After pairing, open `/btdev sim` on both characters. The Artissanus
client represents the **fictional Blacktide primary**; the TTR client
represents the fictional secondary. Both may add chat, War Horn, recruits,
10g deposits and muster titles. Only the fictional primary may change the BST
fixture. Use invented text only (maximum 60 bytes, no pipes/semicolons).

- Chat, roster, ledger and musters are an isolated in-memory model, not the
  production modules or native calendar/bank/roster. War Horn also calls the
  real test-banner renderer, subject to the local alert settings.
- Reset BST, Expire roster, Revoke TTR, Recover BST exercise the real Trust
  implementation against signed synthetic fixtures. Each button evaluates a
  complete independent fixture scenario; no production policy is installed.
  Revocation is a result in the fixture, not a disconnect or actual expulsion.
- Stop the network on both clients, create a fictional record offline, pair
  again and click Sync on either client. Each peer replays its own journal at
  a bounded rate. Repeated Sync does not duplicate records or re-fire banners.
  A journal is limited to 24 events per side. Log out of the sandbox or reload
  to erase local state; a reload cannot recover one's own erased records.
- Slash alternatives: `/btdev sim chat <fictional text>`, `horn`, `roster`,
  `ledger`, `muster`, `bst reset|expire|revoke|recover`, `sync`, `status`.
  The arguments follow `/btdev sim`. Do not use real credentials in the input.
- This is a two-client QA harness, not validation of the live Company channel,
  production synchronization, or GM/Officer credential distribution.

## Single-pass onboarding / renewal visual QA

Use one generated sandbox on both clients; authenticate locally with the
test credential. On Lakhae, try `/btdev bst preview primary` and walk through
all pages, including Prepare roster, fictional Verify document and Finish
later. Repeat with `/btdev bst preview officer`. Next open
`/btdev bst renewpreview` and `/btdev bst renewpreview broken`; check the
countdown, warning, simulated action, back/close and gamepad navigation.
No real private credential or signed document is needed for these previews.
Check that the normal addon remains disabled and sandbox data stays separate.
These visual checks do not prove real document import or live synchronization.

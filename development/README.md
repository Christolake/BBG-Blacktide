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

## War Council status preview outside WoW

Install Lupa with `python -m pip install lupa`, then run
`python development/chat_status_preview.py` from the checkout. Open
http://127.0.0.1:8765 in a browser or use **Simple Browser: Show** in VS Code.
The preview reruns the Lua 5.1 status strip after edits and uses fictional
connection states. The surrounding window and text rendering are approximated.
Open **Animación de avisos** to compare the tentacle prototype and the swirl
with the actual minimap icon at 30 px or 3× magnification.
Open **Settings** for the split-panel prototype, including the notification
selector and inline samples. Its option list is read from the addon Lua, and
changes and actions are simulated for the current browser session.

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

## Console integration practice (two clients)

Run `python development/build_sandbox.py <outside-directory> --practice` (requires
Python cryptography). In addition to BlacktideDev this produces a Practice-ONLY
folder with disposable inputs and a separate sandbox login. Nothing from that
folder is a real authority. Do not share a developer login outside the test team.
Use the same generated addon on both clients. Disable normal Blacktide.

1. Authenticate with /btdev dev on both, using Sandbox-login.txt.
2. On Lakhae open /btdev practice primary and on an eligible second character
   open /btdev practice officer. These are fictional roles, not real privileges.
3. Pair with /btdev net pair <exact other full game name> on both.
   If necessary use /btdev net retry.
4. Copy officer list on each. Start Console in Practice mode using
   Start-Practice.cmd (Windows) or the --practice argument, select
   QA-public-anchors.json. Ensure the title says PRACTICE ONLY.
5. Create two different update keys using Create update key. Save the two
   fictional private update exponents separately, and the two public files.
   Paste both exported lists into Set up / renew. Choose QA Warchief and QA Tide
   Officer, their matching public files, First setup, and use the text from
   QA-GM-private.txt (not a real key).
6. Paste the three resulting public documents, one at a time in order, into
   the primary practice window, then Add public file. On the other client use
   Check status. On primary click Sync with peer, wait at least 45 seconds and
   repeat until the other client has all three verified. Initial synchronization
   can require three rounds; click again if the offer was throttled.
7. Remove guard on the secondary. Sign update twice (first opens masked input,
   second signs it) with QA Tide Officer's update key. Sync from secondary,
   wait, and Check status on primary: other guild guard must be DENIED.
   Demote self on secondary: update key DENIED. Restore roster if needed.
8. Reload, authenticate again and reopen the same role. Signed practice data
   should persist; re-pair explicitly. Advance 89 days to see renewal and
   Expire list to see expired access. Restore clock before recovery. Do not
   sign at a simulated time unless both test clocks agree.
9. In Console Emergency create a replacement GM encrypted key and recovery
   document with QA-Backup-private.txt. Import that public recovery in the
   primary practice window, then check that the old approval is refused.
   In Set up / renew select first setup and the recovery file; use the new
   encrypted GM key, both original rosters and both update public keys.
   Import the three replacement public files and sync (up to four rounds).
10. Alter one character in a public signature and check that import refuses.
    Run /btdev practice reset on both when finished.

This window uses the actual Trust, Officers and TrustSync implementations with
fictional rosters and per-kit public anchors. The test transport is an explicit
paired whisper adapter, not the production Company channel. Only isolated
signed practice data persists in BlacktideDevDB. It cannot enroll or contact
real guilds. The existing onboarding and renewal previews remain presentation
tests; this mode tests signed documents, not the exact release onboarding UI.

## Warcrest Forge (local cosmetic preview)

Open `/btdev forge` (aliases `/btdev heraldry`, `/btdev heraldryforge`,
`/btdev warcrest`) in a generated development build. Authentication is not needed; this tool never sends guild messages,
changes permissions or replaces the existing official crests. It reads the
current character's tabard when available, or clearly labels a fictional
Kraken/Sun sample when not. Shapes, materials, automatic or custom hex colors,
rivets, simulated embossing, lettering and font are adjustable. Save locally
persists only the current guild's cosmetic preset in BlacktideDevDB.
Use D-pad up/down to select a row and left/right to change it; A edits,
X saves and Y resets. B closes. Exact hex and name editing may need keyboard.
The shared renderer (`BT.Heraldry.Normalize/Resolve/Create/Render`) is independent
of the editor and can later be supplied with a Clan's own descriptor.
The neutral TGA layers are generated by heraldry_assets.py during sandbox build;
none of the preview files are in the production manifest.

### Website Deeds preview

Open `/btdev deeds` in the generated sandbox or `/bt deeds` in the raid-points
development checkout. The sample button in the Deeds journal opens the same view.
The twelve website chronicles are represented by short editorial summaries in
`deeds_preview.json`, not imported official documents. The builder runs the
offline catalogue matcher in `tools/lore_suggest.py` to choose candidate maps
and explicitly named NPC models. Ties are marked ambiguous; an illustration
may use the first candidate for demonstration only. The second page uses
native game assets, whose availability must be checked in the target client.

This view is read-only and explicitly marked unverified. It does not use
signatures, keys, SavedVariables or network synchronization, and it disables
the import controls until the official journal view is restored. Regenerate
`DeedsSamples.lua` from `development/deeds_preview.py` when refreshing the fixture.

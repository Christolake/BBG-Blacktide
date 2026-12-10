# Raid points — Spoils of War (development pilot)

Internal identifiers: `RaidPoints.lua`, `RaidPointsUI.lua`, `BT.RaidPoints`.
Visible module name: Spoils of War. Open in Settings or `/bt spoils`.
This is a **signed-journal and local session-capture pilot**, not an automated loot manager, and
must not be used to award gear in a real raid yet.

## Rules implemented

Phase I attendance +5, cap 40, at most eight scheduled raids; the signed
phase transition retains balances. Phase II attendance or approved standby
+10 after a closed raid, cap 60, no decay, absent members earn zero.
A confirmed contested wishlist award with activated points deducts up to
20 before attendance credit. Provisional updated rule: activation stays locked
for the raid and the entire remaining balance applies to every contested
wishlist roll. Each confirmed win deducts min(20, remaining balance);
losing, inactive and uncontested rolls never cost points. A signed append-only
B|2 marker activates the updated rule for subsequent Phase II raids; historical
entries retain their original one-win validation. Older clients cannot parse
the new marker and must update before importing new journals. Leadership
confirmation of full-balance vs. capped bonus is still pending. The pure roll calculator
accepts an already validated candidate set, applies the full activated
balance (unless spent), resolves priority before score and returns ties for
a reroll. The pure calculator does not itself read real game rolls or authorize loot; the session controller records local evidence.

## Security design and constraints

A complete journal is an append-only operation history, not a mutable
balance snapshot. A new revision must extend the previously accepted history.
Only the active BST GM root signs the canonical domain- and epoch-bound
document; no existing officer-roster key is granted accounting access.
Invalid records do not mutate the ledger; a valid divergent signed revision
freezes it. Only public signature and document are saved, never private keys.
No game loot actions are registered; only verified public journal snapshots synchronize.

A locally verified signature does not prove a raid happened or that the
signer is honest, and a new installation has no independent latest-version
checkpoint. The panel always calls its view a signed snapshot, not live data.
The pilot deliberately refuses cross-epoch recovery, crew transfers and
identity substitutions until a separate signed migration flow is designed.
The journal is bounded (128 KiB / 4096 rows); before production it needs a
checkpoint, historical archive and freshness/sync protocol.

## Offline signer (experimental)

`tools/raid_points_sign.py` is a local-only CLI using the same Lua parser as
the addon. It requires an authenticated current GM policy and, for a new
revision, the immediately preceding signed journal, plus explicit confirmation
and offline private-key input. It produces a public signed file that can be
pasted into Spoils of War. The GUI Security Console integration remains future
work. Do not use production keys for development tests.

## Before production

- Leadership confirms eight-week transition, inactive winner deductions,
  contested eligibility, priority and tie handling, transfers and partial attendance.
- Approved member identities/alt links; distinct scoped Iron Lord and witness
  authorization and audit; record real session evidence and verify roll origin.
- Native WoW rolls, frozen wishlist/Main Spec/activation, standby workflow,
  Master Loot confirmation and failure/recovery; no client claimed balances.
- Independent reviews and signed offline closer in Security Console, full
  synchronization and freshness/fork resolution.
- Native Lua 5.1 CI and authorized two-client in-game testing.

Until these are finished, the module offers signed accounting and local
provisional session evidence, not production Dad KP. Production BST policy is unchanged.

## Session capture and Musters integration (development extension)

- Spoils of War's signed snapshot window has a Raid Session button (or A on
  gamepad). Musters' event action menu also opens the session selector.
- The selector reads the local GoW event feed, not RSVP, calendar title,
  relayed imports or truncated display IDs. The event key is SHA-256 of the
  complete GoW occurrence ID plus guild, realm, region and source namespace.
  Rescheduling the same occurrence retains its key; conflicting duplicate IDs
  are omitted. The operator must confirm that the selected event is the
  scheduled raid and the actual Forever schema uses per-occurrence IDs.
- Pilot is one crew, same-guild signed mains in a live raid, real officer
  operating as Master Looter; unknown characters, alts, guests, late roster
  changes and missing wishlists are intentionally not guessed. Role and
  activation declarations are manually recorded and locked before the event.
  Explicitly confirm GoW freshness and official approval; the public GoW API
  may report non-stale when export time is missing. No automatic Discord
  account verification. No GoW write or network dependency.
- A frozen copy of exact wanted item IDs is used for classification; item
  variants/tokens and fallback eligibility require human review. No automatic
  Main Spec determination, no item delivery, no automatic disenchant or bank
  action. The operator opens a round, explicitly marks every raider's tier or
  pass, opens a two-minute roll capture, then closes it. Only localized native
  CHAT_MSG_SYSTEM /roll 100 messages, exact character identity and the first
  roll per round count. Phase I ties can be rerolled; phase II ties are blocked
  until leadership settles bonus treatment. Two participating wishlist rolls
  are treated as contested for provisional review, not an authoritative rule.
  A contested win by an inactive member produces an explicit no-charge receipt
  under B|2. Activated winners use their reduced provisional balance in later
  rounds. No automatic eligibility from RSVP.
- An officer approves attendance and standby (leader-approved, reachable,
  joining within ten minutes); standby only in phase II. Partial attendance,
  late joins, actual availability and delivery remain human attestations.
  Explicit delivery confirmation creates a proposed receipt. Phase I and
  known no-charge deliveries produce W rows; L remains a charged receipt.
  All delivered items require corresponding approved attendance. Closing
  produces an immutable unsigned draft and a separate operator-review report
  with source event ID, declarations, roll scores and delivery attestations.
  Neither is authority. Sessions are memory-only: reload/disconnect loses
  unsigned work. The GM reviews against actual attendance/loot and previous
  signed journal before offline signing. Save the RP-DRAFT clipboard as a
  text file; the signer accepts it and can emit RP-SIGNED with --clipboard-out.
  These hex envelopes avoid WoW's pipe escaping; the actual signed bytes
  remain unchanged. No private key enters the addon.
- Signed small journals (up to 25,024 bytes including signature) synchronize
  via request-driven, bounded BST transport on GUILD/FLEET only. Separate
  RPA/RPR/RPD messages, active policy and queue guards, per-kind rate budgets,
  and policy/roster priority; never on discovery/recovery channels. Larger
  journals require manual import. Same-revision identical digest is skipped;
  authentic divergent revisions freeze the local journal. Neither freshness
  nor completeness is guaranteed on a new client or when isolated.
- No production deployment: session evidence is local, not independently
  witnessed or cryptographically bound to the server; signer's judgment is
  necessary. Crew transfers, alt priority, cross-crew guests, phase transition
  by eight weeks, recovery/checkpoint/archives, Iron Lord delegation and
  Security Console GUI remain outstanding. Native client tests required.

## Local demo

Open /bt spoils demo (no rank, real raid, GoW, or signed policy required).
Choose a fake group of 5, 10, 20 or 40 and either phase. Random rolls or a
clearly labelled scripted victory exercise the shared pure calculator and
simulated delivery. The scripted case demonstrates the remaining-balance
60 -> 40 -> 20 -> 0 path. Every demo item is a contested Wishlist drop.
A tie is discarded as a demo trial, not resolved using an unconfirmed rule.
Dice preview is local; there are no synthetic game events, real rolls, game
loot calls, Comms, signed drafts or SavedVariables. Closing discards the demo.

## Iron Lord planning pilot

`/bt spoils crew` opens a local planner for real
officers. Choose a signed Crew or a scoped GoW Team, if the installed GoW
build exposes GetGuildTeams and BuildRosterMemberSet. No private namespace or
foreign writes. Wishlist counts are only indicative; absent data stays unknown.
GoW members are not automatically enrolled or assigned Dad KP. The signed
snapshot is joined by exact normalized name/realm, without guessing alts.
Roles, RSVP intentions and groups are manually planned, not actual attendance.
Group capacity is five and raid size 10/20/40. Event selection is local and
CSV export is copyable. Draft stays in RAM until reload or rank/scope change;
no synchronization or ledger writes. A changed signed revision hides balances.
Real session preparation remains independent and requires original authority.

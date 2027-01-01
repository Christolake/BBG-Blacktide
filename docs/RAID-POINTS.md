# Raid points — Spoils of War (development pilot)

Internal identifiers: `RaidPoints.lua`, `RaidPointsUI.lua`, `BT.RaidPoints`.
Visible module name: Spoils of War. Open the main tab or use `/bt spoils`.
This is a **signed-journal and local session-capture pilot**, not an automated loot manager, and
must not be used to award gear in a real raid yet.

## 1.3.13 member views

- **Raids** opens the observed encounter list. Select a raid or its banner,
  then expand a boss and attempt for participants. The banner uses the
  game's own loading screen for each raid (`/bt spoils screens` lists them).
- **Dad KP** shows verified balances. Select a member for their ledger or
  History for all operations. New A, W and L operations include a signed
  suffix `|@<unix-seconds>` for attendance close or confirmed delivery.
  Dates use local time. Undated operations stay valid. Older parsers reject
  dated rows, so update readers and the signing workflow before distribution.
- **Wishlist** shows pending items for this character and realm in the local
  Guilds of WoW export. No changes are written back.
- **Teams** reads scoped team membership and uses a secure post-hook on
  GoW's Teams view for role and specialization details when available.
  Armor reports use the class armor category. When no local export exists,
  the dated Team Black summary contains aggregate counts only. Copy the team
  URL for the web-only features.

## 1.3.13 access and operator workflow

- Guild members can read balances, award history and local raid progress. With
  automatic distribution disabled, an officer can select **Copy Signed List**
  in War Council > Administration. A member can paste the public RP-SIGNED
  copy in **View Points List**. Verification requires an active GM policy.
  A temporary copy is discarded on reload and cannot authorize sessions,
  update saved balances or become a source for synchronization.
- Progress comes from encounters observed by the current character. Member
  observations last until reload or logout. Officers retain their existing
  character history. The board cannot attest to a Company-wide first.
- Officers open Raid Session from Dad KP. Select a future GoW event and crew,
  set roles and activation, then start as Master Looter. Approve attendance
  before the first eligible roll. During classification you can still approve
  a present raider. A player with a delivery keeps their attendance.
- Enter an item ID or link, classify every raider, then start the two-minute
  roll window. Silence never counts as Pass. When everyone explicitly passes,
  closing records the round for review without a delivery or debit.
- Copy both the draft and review before reloading. The GM still reviews and
  signs offline. No automatic item delivery or changes to chat are involved.
- War Council > Tab Names lets officers
  preview navigation labels in memory. The six generic IDs in ModuleLabels.lua
  are separate from tab keys, commands, saved fields and protocol identifiers.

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

## Who keeps Dad KP (`Config.raidPointsAuthority`)

- `"officers"` (current default, `RaidLedger.lua`): officers and Iron Lords keep
  Dad KP from the addon, with no key or signature. A closed raid session or new
  raiders become one appended revision that starts with an `N|name|@time` line
  (who made it) and goes to the guild by itself (`DKA`). Every client checks the
  sender's guild rank on the roster the server keeps, that the `N` line names
  the sender, and replays the whole journal with the same parser; anything else
  is ignored. A client that missed changes asks (`DKQ`) and an officer online
  sends a full copy (`DKF`), taken only when it extends the local history.
  Trade-off: any officer or Iron Lord, or whoever holds their account, can
  change Dad KP; the history shows who made each change. Pending the GM's decision.
- Manual adjustments (`J|member|+n|reason|@time`, outside a raid): an amount up to
  60 and a reason code (bonus, fix, penalty, standby, other); the balance stays
  between 0 and the phase's cap and the history keeps the real change and its author.
- `"gm"`: the GM-signed journal described below. Nothing in this mode changed.

## Security design and constraints

A complete journal is an append-only operation history, not a mutable
balance snapshot. A new revision must extend the previously accepted history.
Only the active BST GM root signs the canonical domain- and epoch-bound
document; no existing officer-roster key is granted accounting access.
Invalid records do not mutate the ledger; a valid divergent signed revision
freezes it. Only the public signature and document are saved, never private keys.
The game-designated master looter opens `/bt loot` to run a group roll.
A confirmed Give action attempts real loot distribution. Check the actual
delivery before recording it separately. Neither action signs a balance.
My rolls retains up to 200 local observations per character and guild.
The signed view uses optional Z rows with item, timestamp, priority, roll
and bonus. Upgrade every reader and the offline signer before using Z rows.
Only verified public journal snapshots synchronize when raidSync is enabled.
Group offers and choices use the party or raid addon channel.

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

## Beta 6 in-game checks

Use two clients with the same build and fictional practice data. Keep the
production addon disabled when testing BlacktideDev. Record the build, input
device, expected result and actual result for each check.

1. Start a practice party with two players. Declare roles in Phase II with
   the mouse and controller. Release X halfway through a hold, then complete
   the hold. Only the completed hold should change the declaration.
2. Run two drops in one session. Confirm both players keep their declarations.
   Try one uncontested item and one contested item. Cancel before confirming
   delivery and check that balances stay unchanged. Confirm once and check
   that the winner pays once and the other player keeps their points.
3. End practice. Check that the live journal and the other client's live
   log have no practice entries.
4. In a separate authorized test raid, check the Master Looter and the
   second team leader see the same roll, bonus, winner and confirmed debit.
   Change Master Looter and verify the former one stops sharing new entries.
5. Filter by spending, then export to CSV and Discord previews. Both should
   still contain the full raid. Once saved, the raid should appear only once.

## Before production

- Leadership confirms eight-week transition, inactive winner deductions,
  contested eligibility, priority, transfers and partial attendance.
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
  roll per round count. Only tied players reroll a fresh d100 without a points bonus in both phases.
  Further ties repeat within that subset. The original activation and contest
  determine the debit once the item is delivered. After the two-minute window,
  the operator can resume missing tiebreak rolls without replacing recorded rolls. Two participating wishlist rolls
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
- When experimental sync is enabled, signed small journals (up to 25,024 bytes including signature) synchronize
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
Ties follow the same unmodified d100 reroll rule as the session.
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

## Teams, roles and team change (1.3.13, in development)

- **Dad KP** shows the balance as a 60-bead donut. The header shows the
  character's name in class colour, their team's crest (the guild shield with
  the border in the team's colour; Black is a softened black with a bone
  outline), the team's Iron Lord (`Config.spoilsTeams`), and the main and off
  raid roles (the first two roles picked in the Roster; DPS is shown as melee
  or ranged by class). The list shows roles instead of the team, which is
  always the viewer's own unless another team is chosen.
- **Teams** lists every team (points list crews, configured teams, Guilds of
  WoW). Choosing one shows Dad KP and history for that team; the sidebar
  shows which team is on screen and returns to your own. The Guilds of WoW
  roster and reports are one button further.
- **Ask to change** (`RaidTeams.lua`) broadcasts `SWT` on the guild channel;
  online real officers get a banner and their client whispers `SWA` back.
  Unconfirmed requests are resent once per login for a week. Provisional
  rules: not inside a raid, only from a team, not to the same team, one
  request a week. Nothing changes Crew or points; officers decide and sign.
- `/bt spoils ejemplo` adds two fictional teams (Black and Red) in memory.
- New role icons: `ranged` (bow), `dps_tank`, `dps_heal`, `tank_heal`, built
  with `development/role_variant_assets.py`.

## Pasted wishlists

When no client has current wishlists from the GoW desktop app, an officer or an
Iron Lord can paste them in Spoils of War > Administration:

```sh
python tools/gow_wishlist.py wishlist.json --out wishlist-paste.txt
```

`wishlist.json` is the guild's wishlist JSON saved from the Guilds of WoW
website. The line (`BTWISH1;time;characters;items;Name:1.2.3;...`) holds only
character names and the item IDs still wanted. It is refused when incomplete,
dated in the future or more than eight days old, and only characters on the
guild's roster are taken; the rest are named in chat. It is kept on that client
alone and never sent on, so whoever runs a raid pastes it themselves. The
planner and rosters show it unless a member's own shared list is newer; it is
kept apart from those lists and leaves every view when it expires. The line is
dated with when the JSON file was saved, not when it was converted, so an old
export does not outrank what members shared since. A raid
session reads this client's own GoW first and falls back on the pasted import
only when GoW holds no current list for the guild; it then says so in chat. A
raider who is not in the import has no wishlist and the session does not start.
The GoW API key never goes into the game or this repository.

## Raid report for Discord

The session's Actions menu has **Copy Raid Report for Discord** whenever no
round is open, while the session runs and after it is closed. It fills the
session's text box with plain text the raid leader copies and pastes in the
guild's Discord log channel; the addon itself cannot reach Discord.

The report holds the raid's title, team and date, who ran it, attendance and
standby, raiders in the group not credited, each item with who received it,
their tier and winning roll, the Dad KP used by raider, and every roll. It is
the operator's own unsigned record, like the review: it is never sent over the
addon's channels and changes nothing in the session. Names and titles are
escaped so nothing in them reads as Discord markup, a mention or a link. One
Discord message holds 2,000 characters, so a longer report (a full raid's
usually is) comes as several numbered messages of whole lines, at most 1,900
bytes each: the action puts the first in the box, and choosing it again the
next. Nothing is left out.

## Raid wishes

Spoils of War groups wanted items by raider in the raid wishlist view.
Outside a group it uses the team roster. Quick sessions use any available
lists for their crew and can start when some raiders have no list.
Existing session and ledger permissions apply. Copy reports before saving
and clearing an officer session.

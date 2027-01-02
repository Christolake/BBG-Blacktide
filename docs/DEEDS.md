# Deeds — development pilot

Deeds is the read-only Company chronicle in The Campfire. It reuses the
approved Company Chronicles icon and does not change the website. It needs
a structured, approved export from the sole Lorekeeper; no website API or
access has been assumed. Dates are fictional in-world years and months;
zero month/day represents unknown precision, never an invented date.

## Data contract

A complete JSON export for the companion tool:

```json
{"deeds":[{"id":"fictional-demo","year":25,"month":12,"day":0,
"title":"Example entry","story":"Example text for development only."}]}
```

IDs are stable and unique, maximum 100 entries, 180-byte title and 6000-byte
story. Export plain text, not HTML, media or executable Lua. The pilot
normalizes whitespace and omits external images and participant links. The signed
wire envelope is capped at 25,024 bytes so it fits existing bounded Company
transport; oversized editions are rejected rather than silently truncated.

## Native illustrations (DEEDS2)

An optional numeric `mapID` (0 or absent means none) and up to four
`objectives` with `displayID` (creature display, not NPC ID) and plain
`label` can be included per deed, e.g.:

```json
{"deeds":[{"id":"fictional-demo","year":25,"title":"Example",
"story":"Example text","mapID":1440,
"objectives":[{"displayID":123,"label":"Example objective"}]}]}
```

Illustrated exports use DEEDS2; old DEEDS1 documents remain readable.
The whole map and objective description is covered by the editorial
signature. New editions are consecutive regardless of format; clients with
only DEEDS1 support cannot read illustrated editions and must update.
No asset paths, images, downloaded files, arbitrary model settings, URLs,
or executable instructions are accepted. Maps are bounded at 64 native
tiles and creatures at four slots. The book paginates the complete story
beside the index and illustrates passages with native tiles and frozen, darkened PlayerModel
frames (native portrait fallback, then label). Map and model APIs vary with
the client: test actual Forever rendering, crop, art availability,
lighting, emissive models and fallback before release. No NPC-to-display
database is bundled, and IDs are supplied by the Lorekeeper; automated
event recording remains a separate feature.

## Local website edition

Save the public homepage as UTF-8 in the ignored build directory and run
`python development/deeds_website.py .release/site.html`. In the local package
use the generated `.release/DeedsSamples.lua` instead of the fixture file.
This copies the full detailed account of each public Deed, preserving
paragraphs. Check the rendered text against the source after pagination.
The website snapshot stays out of source control and is never imported into
the signed feed. The source switch opens the signed edition. Personal entries
stay in the character notebook. Refresh the snapshot before packaging.

## Scope and trust

- GM root authorizes a dedicated RSA editorial public key in a signed
  LOREGRANT1 envelope, scoped to Company domain and recovery epoch with
  strictly increasing grant serial and an expiry (at most 90 days).
  A signed higher serial with "-" key revokes the grant. No private keys,
  actual grant, or production authority was added to this branch.
- The Lorekeeper signs a complete DEEDS1 or DEEDS2 revision under that grant. The
  verifier checks both signatures, exact scope, current BST membership,
  canonical data, serial, expiry and revision. GM/Recovery/legacy authority
  keys or keys already delegated for administrative operations are refused.
  No editorial signature authorizes a rank change, bank, DKP or BST action.
- Older valid versions are out of date, not necessarily modified clients.
  An authentic conflicting same-revision publication freezes that client;
  a higher GM grant can recover it. Higher grant serials supersede prior
  editions. Expired/revoked grants hide the content but remain relayable
  replay barriers while Company policy is active. A fresh or isolated client
  cannot independently determine whether it has the newest grant/edition.
- Only signed public envelopes travel via the existing bounded auxiliary
  document transport on GUILD/FLEET (kind J). Credential traffic remains
  higher priority. Never use the recovery/discovery channel for lore.
- Do not publish drafts, private submissions, galleries or officer records
  via this mechanism. No remote Lua execution or SavedVariables editing.

## Companion CLI

Use only disposable credentials for development. The GM creates a grant once
(then renews or revokes with a higher serial):

```sh
python tools/lore_companion.py grant --serial 1 --editor-public editor-public.txt --out grant.txt
```

Lorekeeper reviews a JSON export and signs it:

```sh
python tools/lore_companion.py publish --grant grant.txt --feed deeds.json --revision 1 --out deeds-1.txt --clipboard-out deeds-paste.txt
```

Later revisions need the previous verified edition with `--previous`.
Open Deeds and paste LORE1 hex text; any member can redistribute the signed
edition but cannot edit it. Hex avoids WoW pipe escaping. The helper asks
for the private exponent only in local, offline input; no key is stored.
The GM must independently manage grant serials and revocation. No production
key ceremony or Security Console GUI integration has been performed.

## Required before rollout

Confirm website export/endpoint and obtain approval from actual Lorekeeper;
connect the export to the desktop helper without downloading executable
code; add participant metadata/search and submit-a-tale draft workflow
only after an authenticated intake and editorial privacy policy exist.
Partition larger chronicle archives in independently authenticated pages
before size limits are reached. Test native Forever UI, gamepad and
two-client transport; no production publication or merge yet.

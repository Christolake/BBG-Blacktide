# Change summary — `cyberm00-security-feature-changes`

What this branch changes compared with `main`, and how to keep working on it with git. For merge steps and coding rules, see `AGENTS.md` (Part 1 is the merge procedure).

## Why

The cross-guild ("BBG Community") features used a hidden chat channel whose name and password were written in `Config.lua`. That file ships to every player, so the password was effectively public. The addon also believed the guild name each message claimed for itself. Outsiders could therefore pose as allied guilds, read relayed guild chat, read who was online, change bounties and show fake officer banners.

## What changed

### Community channel and trust
| Area | Before | After |
|---|---|---|
| Channel password | Hard-coded in `Config.lua` | Set by officers in game (`/bt channel new` / `set` / `show` / `clear`), shared over the guild-only addon channel, changeable at any time (`Network.lua`). |
| Join requests and invitations | On the same channel | On a separate public **lobby** channel (`Config.community.lobby`), treated as untrusted. |
| Allies | Any guild that sent a hello became an ally | Only guilds on the officer-managed list (`N.IsAlly`). |
| Sender's guild | Taken from the message | Authenticated (`N.Authenticate`): my guild = server roster; other guild = on my list and matching what the game showed about that sender. |
| Officer-only data (`CF` allies list, `CK` channel) | Trusted a claimed `by` field | Requires the **sender** to be an officer in the roster. |
| Cross-realm names | Realm stripped, so a player on another realm could pass as a guildmate | Realm kept for players from other realms (`BT.SenderKey`). Connected-realm guildmates matched through `BT.rosterFull`. |

### Data and privacy
| Area | Change |
|---|---|
| Guild chat bridge | Only sent when the player turns on **Share my guild chat** (off by default), with a warning about who can read it. |
| Allied online list | No zones sent or shown. Answered at most once per 30 s per guild. |
| Display | Remote text goes through `BT.SafeText` / `BT.SafeName`. Community chat goes through `N.CleanChat` (only validated item links survive). |
| Limits | Per-sender rate limits on all channels and whispers, plus per-kind limits. Size caps on every table filled from messages. |
| Guild matching | Exact names (`Config.guilds.*.names`) instead of substrings. |
| Officer testing bypass | Only for the tester's own client: needs `Name-Realm` in `Config.officerExceptions` and `/bt debug officer`. Reset on reload. |
| Version notice | Only from guildmates, and doesn't repeat the version text from the message. |
| CI | Actions pinned to commit SHAs. `check.yml` gets `permissions: contents: read`. |

### Bounties
| Area | Change |
|---|---|
| Ownership | Each bounty belongs to its origin guild. Other guilds can't create, edit or close it. |
| Edits / removal | My guild: the poster or an officer. Allied guild: members of that guild. `by` and origin never change. |
| Guild bank | My guild: only promised by an officer. Allied: only by the poster in person. |
| Sync | Officers answer first. A short burst limit applies outside an expected sync. Allies only receive our own guild's shared bounties. |
| **Witnessed kills (new)** | An automatic claim shows *(unverified)*. Another addon user who saw the target die within 60 s sends `BV`, and the claim becomes *(verified)* with the witness's name. Seeing the death means one of: the honor-kill line, the combat log, or seeing the player alive and then dead.<br>Nobody can verify their own kill: the claimer can't, and neither can a poster or officer who is the killer.<br>The poster or an officer can **Confirm kill** for someone else's unwitnessed kill.<br>In a group, the honor-kill claim waits 0.5–2.5 s. If two claims still cross, every client keeps the earliest one, then the lower name.<br>`Config.bounty.strictWitness` requires the witness to be an officer or from another guild. |

### Files touched
`Alerts.lua`, `Blacktide.toc`, `Bounty.lua`, `Comms.lua`, `Config.lua`, `Core.lua`, `Locale.lua`, `Main.lua`, `Nameplates.lua`, `Network.lua`, `Players.lua`, `Professions.lua`, `Recruit.lua`, `Roleplay.lua`, `Settings.lua`, `.github/workflows/*`, `.gitignore`, `.pkgmeta`, `README.md`, `CHANGELOG.md`. New files: `AGENTS.md`, `CLAUDE.md`, `docs/CHANGES.md`.

### New wire messages
| Kind | Route | Meaning |
|---|---|---|
| `CK rev name password` | guild / whisper from an officer | Community channel setting |
| `KQ rev` | guild | "Send me the channel" (officers answer by whisper) |
| `BV id time claimer` | guild + community | "I saw the target of bounty `id` die" (for that claimer's claim) |
| `B1 … from` | appended field | Origin guild of a bounty relayed inside the guild |
| `B3 … verifiedBy` | appended field | Verified state, for sync. Accepted from the bounty's guild or my guild, never from the claimer. Strict mode: only from who may edit the bounty. |

## Working with git from here

### Branches
| Branch | Purpose |
|---|---|
| `main` | Released code. Change it only through reviewed merges. |
| `cyberm00-security-feature-changes` | This work, as a single commit on top of `main`. |

### Continue on this branch (before it is merged)
```bash
git fetch origin
git switch cyberm00-security-feature-changes
git pull --ff-only
# edit, run the syntax check (AGENTS.md 1.4), then stage only the files you
# changed (never `git add -A`: it can pick up stray files)
git status
git add Bounty.lua Locale.lua        # example: list your files
git commit -m "Short description of the change"
git push origin cyberm00-security-feature-changes
```
Each fix becomes its own new commit. Don't amend or force-push a branch someone else is reviewing.

### Bring the branch up to date with `main`
```bash
git fetch origin
git switch cyberm00-security-feature-changes
git merge origin/main          # resolve conflicts with AGENTS.md 1.7
git push origin cyberm00-security-feature-changes
```
Prefer `merge` over `rebase` on a shared branch: rebase rewrites published commits.

### Start new work after the merge
```bash
git switch main
git pull --ff-only origin main
git switch -c <topic-branch>
```
Open a pull request from the topic branch into `main` when done.

### Undo
| Situation | Command |
|---|---|
| Throw away uncommitted edits to one file | `git restore <file>` |
| Undo the last local commit, keeping the edits | `git reset --soft HEAD~1` (only if not pushed) |
| Undo a pushed commit | `git revert <hash>`, then push |
| Stop a merge in progress | `git merge --abort` |

### Keep personal data out
- Commit with a GitHub `noreply` address (AGENTS.md 4.8).
- Use made-up character names in examples and comments.
- Before pushing: `git diff origin/main... | grep -i -n "password\|@gmail\|@outlook\|token"` should only show code identifiers, never real values.

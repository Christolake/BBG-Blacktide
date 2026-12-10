# AGENTS.md — working on the Blacktide addon

Instructions for AI coding agents (and humans) working on this repository. Read this file fully before editing anything. Steps are numbered on purpose: do them in order.

- **Part 1:** merging the `cyberm00-security-feature-changes` branch. Start here if that is your task.
- **Parts 2–7:** how the addon works and how to change it safely.

---

## Part 1 — Merging `cyberm00-security-feature-changes`

A collaborator pushed this branch for the repository owner to review and merge. It is **one commit** on top of `main`, containing:
- security hardening of the cross-guild ("BBG Community") features;
- witness-verified bounty kills;
- this file, `CLAUDE.md` and `docs/CHANGES.md`.

`docs/CHANGES.md` summarises every change file by file. Read it as part of the review.

### 1.1 Rules for the agent doing the merge

| Do | Don't |
|---|---|
| Ask the repository owner before merging, pushing to `main`, tagging or releasing. | Force-push `main`, rewrite history, or delete branches unless the owner explicitly says so. |
| Work in a clean working tree (`git status` shows nothing to commit). | Merge with uncommitted local changes. |
| Run the syntax check (1.4) before and after the merge. | Skip the in-game checks (1.6) before a release. |
| Keep the commit as it is, or squash it if the owner prefers. | Add a channel name or password to any file. Officers set them in game. |

### 1.2 Look at the branch

Always compare against `origin/main` (the server's copy), not your local `main`, which may be out of date.

```bash
git fetch origin
git log --oneline origin/main..origin/cyberm00-security-feature-changes   # expect 1 commit
git diff --stat origin/main...origin/cyberm00-security-feature-changes
git diff origin/main...origin/cyberm00-security-feature-changes -- Comms.lua Network.lua Bounty.lua
```

If the log shows more than one commit, someone added work to the branch after it was pushed. Review those commits too.

### 1.3 Check whether `main` has moved since the branch was made

```bash
git merge-base origin/main origin/cyberm00-security-feature-changes
git rev-parse origin/main
```

- **Same hash:** `main` has not moved, and the merge will be a fast-forward or conflict-free. Go to 1.5.
- **Different hash:** `main` has new commits. Do 1.5 option B, and expect conflicts in the files listed in 1.7.

### 1.4 Syntax check

CI runs `luac5.1 -p` on every `*.lua` file (`.github/workflows/check.yml`). Locally, use one of these:

```bash
# if Lua 5.1 is installed
for f in *.lua; do luac5.1 -p "$f" || echo "FAIL $f"; done

# or, with Node.js (no Lua needed). Install the parser OUTSIDE the repo so
# the working tree stays clean:
mkdir -p ../.luacheck && (cd ../.luacheck && npm install --no-save luaparse@0.3.1)
NODE_PATH=../.luacheck/node_modules node -e "const fs=require('fs'),lp=require('luaparse');for(const f of fs.readdirSync('.').filter(f=>f.endsWith('.lua'))){try{lp.parse(fs.readFileSync(f,'utf8'),{luaVersion:'5.1'})}catch(e){console.log('FAIL',f,e.message);process.exitCode=1}}"
```

No output means every file parses. This only checks syntax. It does **not** prove the addon works (see 1.6). `node_modules/` is in `.gitignore` in case someone installs inside the repo anyway.

### 1.5 Merge

**Option A — pull request (recommended, the owner reviews in GitHub):**

```bash
gh pr create --base main --head cyberm00-security-feature-changes \
  --title "Security hardening + witnessed bounty kills" \
  --body "See docs/CHANGES.md. In-game checks: AGENTS.md section 1.6."
```

The owner then merges in GitHub. "Squash and merge" or "Create a merge commit" are both fine.

**Option B — local merge (only if the owner asks for it):**

```bash
git switch main
git pull --ff-only origin main
git merge --no-ff origin/cyberm00-security-feature-changes -m "Merge security hardening + witnessed bounty kills"
# if there are conflicts: see 1.7, then
git add <resolved files>
git commit
# syntax check (1.4) again, then, with the owner's OK:
git push origin main
```

To abort a merge that went wrong: `git merge --abort` (nothing is lost).

### 1.6 In-game checks before releasing

A syntax check cannot exercise game APIs. Before tagging a release, test with **two accounts in two guilds** (A and B):

1. Officer of A runs `/bt channel new`. A guildmate online joins automatically, and `/bt debug` says "community channel: set (joined)".
2. Officer of A runs `/bt channel show` and gives the name and password to B's officer privately. B's officer runs `/bt channel set <name> <password>`.
3. Both officers add each other's guild in the BBG Community tab. Allied chat (with **Share my guild chat** on), banners and bounties then appear on the other side.
4. A guild that is **not** on the list sees nothing, and its messages don't show.
5. Post a bounty in A. A second player kills the target while a third addon user watches. Every board, the witness's included, shows **(verified)** with the witness's name. Without a witness it shows **(unverified)**, and the poster (if they aren't the killer) can click **Confirm kill**. In a group of addon users, check that every board names the same killer.
6. Officer runs `/bt channel new` again. Everyone online moves to the new channel, and a removed member no longer receives anything.
7. Check that `/bt debug` shows the lobby joined. A player without a guild can send a join request (`/bt join`), and officers see it in `/bt requests`.

If CHANNEL messages don't arrive at all, the client may report the channel differently. `Comms.lua` → `channelKind()` checks the channel number, the name and the `target` argument. Print those arguments in `CHAT_MSG_ADDON` to see which one this client fills.

### 1.7 Resolving conflicts

The branch touches almost every `.lua` file. If `main` moved, conflicts are most likely in:

| File | What the branch changed | How to resolve |
|---|---|---|
| `Config.lua` | Removed the channel password. `nameMatch` became `names` (exact names). Emptied `officerExceptions`. Added `community.lobby` and `bounty.strictWitness`. | Keep the branch's structure. Re-add any new guild blocks from `main` using `names = { "Exact Guild Name" }`. **Never** re-add `password`. |
| `Comms.lua` | Rewritten receive path (channel kinds, authentication, rate limits). | Take the branch version, then re-apply any new message kinds from `main` following Part 4.3. |
| `Network.lua` | Channel settings, sender authentication, lobby invitations. | Take the branch version, then port new features from `main` onto it. |
| `Bounty.lua` | Receive handlers rewritten (origin rules), witness system. | Take the branch version. Port new fields from `main` into `send1/send3` **and** the matching handlers. |
| `Locale.lua` | New strings in both `strings.en` and `strings.es`. | Keep both sides' strings. Every key must exist in `en`. |
| `CHANGELOG.md`, `Blacktide.toc`, `Config.version` | Version 0.6.0. | If `main` released 0.6.x already, bump to the next number in all three places. |

After resolving, search for leftover markers: `git grep -n "^<<<<<<<\|^>>>>>>>\|^=======$"`. Then run the syntax check (1.4).

### 1.8 After the merge

1. Bump the version if needed, in **three places together**: `Config.lua` (`version`), `Blacktide.toc` (`## Version:`), `CHANGELOG.md`.
2. Release (owner only): `git tag v0.6.0 && git push origin v0.6.0`. GitHub Actions builds the zip (`.github/workflows/release.yml`).
3. Tell guild officers: allied features stay off until an officer runs `/bt channel new` (or `set`). Players who want to share guild chat must turn on **Share my guild chat** in Settings.
4. Optionally delete the merged branch: `git push origin --delete cyberm00-security-feature-changes`. Owner's decision.

### 1.9 Rolling back

- **Merged with a merge commit:** `git revert -m 1 <merge-commit-hash>`, then push. Don't use `reset --hard` on a shared `main`.
- **Squash-merged:** `git revert <squash-commit-hash>`.

---

## Part 2 — What this project is

A World of Warcraft (Classic-era client, Lua 5.1) addon for a guild and its allied guilds. It covers:
- a crest in chat;
- alert banners;
- players and professions lists;
- a bounty board;
- officer announcements;
- cross-guild chat, banners and bounties over a hidden chat channel.

| File | Role |
|---|---|
| `Blacktide.toc` | Load order and metadata. A new `.lua` file must be listed here. |
| `Locale.lua` | All UI text: `strings.en`, `strings.es`. Use `BT.L.key`, or `BT.Lf("key", ...)` for format strings. |
| `Config.lua` | Guild definitions, community settings, bounty settings. **Public: never a secret.** |
| `Core.lua` | Events (`BT.On`), saved-variable defaults, the roster, officer checks, and the text-safety helpers (`BT.SafeText`, `BT.SafeName`, `BT.CapTable`, `BT.SameGuild`, `BT.SenderKey`, `BT.WhisperTarget`). |
| `Comms.lua` | **All** addon messages: sending, receiving, channel kinds, authentication hook, rate limits (`BT.Comms.Allow`). |
| `Network.lua` | BBG Community: allies list, channel name and password (`/bt channel`), sender authentication (`N.Authenticate`), guild-chat bridge, ally rosters, lobby invitations. |
| `Bounty.lua` | Bounty data, sync, origin rules, kill detection, witnesses. |
| `Roleplay.lua` | Bounty board UI. |
| `Recruit.lua` | Join requests (lobby). |
| `Alerts.lua` | Banners, officer announcements. |
| `Players.lua`, `Professions.lua`, `Guild.lua`, `Nameplates.lua`, `Emblem.lua`, `UI.lua`, `GamePad.lua`, `Settings.lua`, `Main.lua` | UI and features. `Main.lua` has the `/bt` slash commands. |

Saved data lives in `BlacktideDB`, which is per account and plain text on the player's PC. Defaults are in `Core.lua` (`BT.defaults`), merged on load.

---

## Part 3 — Trust model (read before touching any message handler)

| Source | Who can send | Trust |
|---|---|---|
| `GUILD` | Guild members only (the server enforces it). | Guild data. Officer actions: `BT.IsOfficerName(sender)` (server roster). |
| `WHISPER` | Anyone. | Only kinds listed in `WHISPER_KINDS` (`Comms.lua`). Check `BT.roster[sender]` when it must be a guildmate. |
| Community channel | Anyone who knows the officer-set password. | Every message's **claimed guild is authenticated** by `N.Authenticate` before handlers run. |
| Lobby channel | Anyone (public, no password). | Nothing. Only `JR`, `CM`, `CI`, `CJ`. Rate-limited, capped, needs an officer click. |

Inside a handler, `BT.Comms.fromChannel` is `"community"`, `"lobby"` or `nil`. `BT.Comms.fromGuild` is the sender's guild (authenticated on the community channel). `BT.Comms.fromOwn` is true only when the sender is in my guild roster.

`N.Authenticate(sender, guild)` accepts:
- **my guild:** only if the sender is in my roster;
- **another guild:** only if it is on my officer-managed allies list, the sender is not a guildmate, and it matches the sender's **binding**. A binding is the guild read from the game via `GetGuildInfo(unit)` when the sender is seen, or else the first guild they claimed (pinned for 7 days).

**Golden rules:**
1. Never trust a field inside a message to say *who* someone is (e.g. a `by` or `officer` field). Use `sender` and the roster.
2. Never display text from a message without `BT.SafeText` (escapes `|`) or `BT.SafeName` (strips `|`). Community chat uses `N.CleanChat`, which keeps only validated item links.
3. Every table keyed by something a sender controls needs a cap (`BT.CapTable`) and a rate limit (`BT.Comms.Allow`).
4. Nothing in this repository may be secret. Anything officers must keep private is set in game and stored in saved variables.
5. Senders from another realm keep their realm in the name (`BT.SenderKey`), so they never match a short roster name. Whisper guildmates with `BT.WhisperTarget(name)`.

---

## Part 4 — How to make common changes

### 4.1 Before any change
1. `git status` must be clean. Create a branch: `git switch -c <short-topic-name>`.
2. Read the whole file you will edit, not just the function.
3. Search for every caller first: `git grep -n "FunctionName"`.

### 4.2 Add UI text
Add the key to **both** `strings.en` and `strings.es` in `Locale.lua`, with a trailing comma. A missing key shows the key name in game.

### 4.3 Add a new addon message kind
1. Choose a short unused kind: `git grep -n 'Comms.On("XX"'`.
2. Send with `BT.Comms.Broadcast` (guild), `BT.Comms.Community` (allies) or `BT.Comms.Whisper`.
3. In `Comms.lua`, add it to `COMMUNITY_KINDS` if allies may send it, or to `WHISPER_KINDS` if it arrives by whisper. Otherwise it is guild-only automatically.
4. In the handler:
   - check `dist` / `BT.Comms.fromChannel` first;
   - check who may send it (roster, `IsOfficerName`, origin rules);
   - rate-limit it;
   - clean every field (`tonumber` with clamping, `BT.SafeName`, `BT.SafeText`, patterns like `^[%d:,]*$`).
5. Fields are separated by `^`, which `build()` strips from values. Add new fields at the **end**, so older versions ignore them.

### 4.4 Change bounty behaviour
Read the rule block at the top of the "Receiving" section in `Bounty.lua`:
- `msgOrigin`, `sameOrigin`, `canEdit(sender, b, origin)` and `bankAuthority` decide who may change what;
- a new synced field goes into `send1`/`send3`/... **and** the matching handler;
- witnesses: `B.CheckWitness`, `noteDeath`, `deadUnit`, the `BV` handler, and the verified/tie-break part of the `B3` handler. `WITNESS_WINDOW` (seconds) and `deathSeen` are declared at the top of the Receiving section, because the B3 handler needs them: a `local` is only visible **below** its declaration.

### 4.5 Add an allied guild permanently
In `Config.lua`, copy the `artissanus` block, change `key`, `displayName` and `names = { "Exact In-Game Name" }`. Guilds can also join in game, so editing Config is optional.

### 4.6 Lua 5.1 pitfalls (they have caused real bugs here)
- `s:gsub(...)` returns **two** values. `f(s:gsub(a, b))` passes the count as the second argument. Wrap it: `f((s:gsub(a, b)))`.
- No `goto`, no integer division `//`, no `table.unpack` (use `unpack`).
- `local function` must be defined before code that calls it at load time. Handlers run later, so they may call functions defined further down only through a table field (e.g. `B.CheckWitness`).
- Anything without `local` becomes a global and can clash with other addons.
- Use `BT.Now()` (server time) for times shared between players, and `GetTime()` for local timers.

### 4.7 Finish a change
1. Syntax check (1.4).
2. Update `CHANGELOG.md`, and `docs/CHANGES.md` if behaviour changed.
3. Commit (4.8) and open a pull request into `main`. Do not push to `main` directly.

### 4.8 Commits
- One topic per commit. The message says what changed and why.
- Never commit: real passwords or channel names, `WTF/` or `SavedVariables` files, personal emails or names (use a GitHub `noreply` address: `git config user.email "<id>+<login>@users.noreply.github.com"`).
- Before committing, check the staged diff for secrets: `git diff --cached | grep -i -n "password\|token\|@gmail\|@outlook"`.

---

## Part 5 — Release

1. Version in three places (1.8).
2. `git tag vX.Y.Z && git push origin vX.Y.Z` (owner).
3. The workflow builds `Blacktide-vX.Y.Z.zip`. `.pkgmeta` excludes docs and dev files from the zip.

CI actions are pinned to commit SHAs. To update one, look up the new SHA: `gh api repos/actions/checkout/commits/v4 --jq .sha`. Keep the `# vN` comment.

---

## Part 6 — Known limits (don't "fix" these without discussing)

- Kills are self-reported. A witness makes a claim *verified*, but two cooperating players (or a player and their alt) can still fake one. `strictWitness = true` makes that harder by requiring the witness to be an officer of your guild or from another guild. It doesn't stop a cooperating player in an allied guild. It is a `Config.lua` setting, so every guild should use the same value.
- In a group, everyone gets the honor-kill line, which doesn't say who landed the blow. The **earliest** claim wins on every board, so the credited killer in a group is whoever's client claimed first, not necessarily who landed the killing blow. Other group members become witnesses. A claim can only be switched this way within 2 minutes of the kill, and never after the poster or an officer marked or confirmed it by hand.
- The verified state reaches players who were offline through sync, from any member of the bounty's guild or my guild who isn't the claimer (in strict mode only from who may edit the bounty). Until then, an older copy can still show *(unverified)*.
- Anyone with the community password can read what is sent there, including blocked guilds. To shut someone out, use `/bt channel new`.
- Members of an allied guild may change that guild's own bounties on our board. We can't see their ranks.
- Edits relayed by non-officers inside a guild are dropped. They arrive when the poster or an officer is online.

---

## Part 7 — Quick reference

| Command | Who | Does |
|---|---|---|
| `/bt channel new` | officer | New random channel and password, sent to the guild. |
| `/bt channel set <name> <pw>` | officer | Use a channel from an allied officer. |
| `/bt channel show` / `clear` | officer | Show (to self) / remove. |
| `/bt debug` | anyone | Version, guild, officer status, channel status. |
| `/bt debug officer` | tester | Testing bypass for this client only (needs your `Name-Realm` in `Config.officerExceptions`). |
| `/bt join`, `/bt requests` | anyone / officer | Join requests. |
| `/bt bounty` | anyone | Bounty board. |

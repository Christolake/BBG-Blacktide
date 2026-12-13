# Blacktide writing style

How every word the addon shows should read: labels, tooltips, messages, help. Goal: it reads like Blizzard's own UI.

All user-facing text follows this guide. It works for people and for coding agents as-is.

---

## 1. Core rules

1. **Short.** Labels 1–4 words. Tooltip description 1 sentence, 2 at most. Chat messages 1 sentence.
2. **Say what happens, not how it works.** No protocols, signatures, file names, config keys, error codes or version numbers.
3. **Say who is affected** when it's more than you: "your guild", "all linked guilds", "the whole Company".
4. **Say what to do** when something fails or waits. If nothing is needed, say so.
5. **Same word for the same thing, everywhere** (see Glossary).
6. **Plain verbs.** Show, Send, Set, Remove, Open, Join, Leave. Not: leverage, distribute, authorize, propagate.
7. **No "it", "they", "this" without a clear noun.** Never "when you meet", "press again" (name the button).

## 2. Tooltips (Blizzard format)

```
Title                         ← white (HIGHLIGHT_FONT_COLOR); the control's name
Description line.             ← gold (NORMAL_FONT_COLOR); what it does, 1 sentence
Affects: all linked guilds.   ← gold; only if others are affected
Requires: Officer             ← red (RED_FONT_COLOR); only when not met
<Right-click for options>     ← green (GREEN_FONT_COLOR); mouse/gamepad hints, in < >
```

- Title = the button or option name, Title Case, no period.
- Description starts with a verb, present tense, ends with a period: "Sends an announcement to your guild and all linked guilds."
- Hints go last, in angle brackets: `<Click to open>`, `<Shift-click to link>`, `<[A] Select>`.
- Use the game's color constants (`NORMAL_FONT_COLOR`, etc.), not hex codes, so skins and colorblind settings apply.
- One idea per line. No paragraphs in tooltips; long help goes in the Handbook.

| Bad | Good |
|---|---|
| Large withdrawal (limits in Config.lua: bankLargeGold, bankLargeItems). | **Large Withdrawal** / Over the guild's limit for gold or items. |
| Apply next (%d) | **Apply Next (%d left)** / Moves the next queued member one rank. |
| Unlock | **Unlock Remove** / Allows Remove for 10 sec. |

## 3. Labels and buttons

- Verb + object: "Send Announcement", "Remove from Guild", "Set Guild Channel".
- Title Case on buttons and option names; sentence case everywhere else.
- `...` at the end = opens a menu, form or confirmation: "Delete Rule...", "Filters...".
- Counts in parentheses: "Queue Selected (3)".
- Feature names (War Horn, Warchief's Tent, Spoils of War) are fine as titles, but always pair with a plain description line.
- A toggle says what is ON: "Show allied banners", not "Hide allied banners: off".

## 4. Confirmations (StaticPopup)

- Every action that is **irreversible** or **affects other players** asks first.
- Format: `Are you sure you want to <action> <object>?` plus one line on the consequence if it isn't obvious.
  - "Are you sure you want to remove Jaina from the guild?"
  - "Send this announcement to your guild and all linked guilds?"
  - "Close this raid session? It can't be reopened."
- Buttons: **Accept / Cancel** (or **Yes / No**). The safe choice is always the second one.
- Same action, same confirmation, from every place it can be triggered.

## 5. Messages in chat and errors

- Format like `UI_ERROR_MESSAGE` lines: short, one sentence, ends with a period.
  - "You must be an officer to do that."
  - "Not enough gold."
  - "Bounty posted."
- Failure = what failed + what to do: "Couldn't send the draft. Copy it and give it to a Lorekeeper."
- Waiting = what's waiting + whether you need to act: "Company chat is out of date. You'll get the new channel when an officer of your guild comes online."
- Never show red "error" text for something the addon already handled.
- Don't prefix every line with the addon name; the crest icon is enough.

## 6. Numbers, time, keys

| Write | Not |
|---|---|
| 3, 10, 250 | three, ten |
| 10 sec, 5 min, 2 hr, 3 days | 10 seconds (in tight UI), 300s |
| 1,250g / 25s / 4c (or the coin icons) | 1250 gold |
| Shift-click, Right-click, Ctrl+C | shift+click, RMB |
| [A], [B], [LB] for gamepad | A button |
| /bt bank | "the bank slash command" |

## 7. Help pages (Handbook)

- Title is a question or task: "How do I sign the officer list?"
- First line answers it in one sentence.
- Then numbered steps, one action each, naming the exact button in **bold** as it appears on screen.
- Then at most 3 bullets of rules or limits. No history, no internals, no "why" unless the reader must act on it.
- Officer-only or admin-only pages say so in the first line.

## 8. Glossary (use exactly these)

| Term | Means | Never call it |
|---|---|---|
| guild | the WoW guild | ship, crew (in plain text) |
| Company | Blacktide and its linked sister guilds | fleet, network, legacy network |
| allied guilds | the older wider alliance (shown today as "legacy network") | BBG Community, Armada, legacy network |
| officer | a rank that counts as officer in Blacktide | admin, operator |
| Guild Master | rank 0 | GM (in UI text) |
| officer list | the signed list of each guild's officers | roster document, signed document |
| Company approval | what "BST" sets up | BST, trust, credentials, policy |
| Dad KP | raid points | DKP, journal, snapshot |
| points list | the signed raid points record | journal, envelope |
| relayed | chat passed between guilds | bridged |
| linked character / main | alt linking | claim |

Feature names stay as they are: War Horn, Warchief's Tent, War Council, Spoils of War, Rivals, Slayers, Musters, Deeds, The Coffers.

## 9. Translations

- Write English first, then es (Argentine voseo: "tenés", "podés"), frCA (Canadian French, "clavardage"), ptBR.
- Every key exists in every locale. Keep `%s` / `%d` in the same order and count.
- Translate the meaning, not the words; keep the same length or shorter.
- Hardcoded English in `BT.Print`, `:SetText`, `AddLine` is a bug: move it to `Locale.lua`.

## 10. Before you commit text

- [ ] Could a new player understand it with no other context?
- [ ] Does it say who is affected and what to do?
- [ ] No file names, config keys, error codes, protocol words?
- [ ] Tooltip in Blizzard format (white title, gold description, red requirement, green hint)?
- [ ] Irreversible or guild-wide? Has a confirmation.
- [ ] Present in en, es, frCA, ptBR with the same placeholders?

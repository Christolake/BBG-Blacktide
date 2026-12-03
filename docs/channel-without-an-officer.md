# The Armada channel without an officer online

## The problem

The shared chat of the Fleet runs on a private channel. A member gets its name
and password from an officer of their own guild: at login the addon asks
(`KQ`) and an officer online answers by whisper (`CK`). With no officer of the
member's guild online, a member who has no channel stays outside the shared
chat. The two guilds also each needed an officer to type the same channel in.

## What this branch does

### 1. Guildmates can supply the channel, to a member who has none

| Step | When | Message |
|---|---|---|
| Ask the officers | login + 20 s | `KQ rev` on the guild channel |
| An officer answers the asker | within 5 s | `CK rev name pw` by whisper |
| Still no channel: ask the guildmates | 25 s later | `KQM` on the guild channel |
| Members answer, each once | 2 to 14 s later | `CKM rev name pw` on the guild channel |
| The asker decides | 25 s after `KQM` | takes the details 5 players agree on |

Rules:

- **Who asks.** Only a member whose addon holds no channel at all, or only one
  that came from guildmates. Never an officer's addon. Never a member who
  holds a channel an officer set, or one an officer cleared.
- **Who answers.** Only a member (not an officer) holding details an officer
  of their guild gave them. Details from guildmates, or brought from the other
  guild, are not offered. A member stays silent when an officer told the whole
  guild meanwhile or when 7 players already said the same, answers one asker
  at most once in 5 minutes, and sends at most one voice every 30 seconds.
- **Who takes it.** Only the asker, only once, at the end of its own request.
  A `CKM` heard at any other time is noted and changes nothing.
- **What counts.** A voice is a character on the game's guild roster, heard on
  the guild channel from 30 seconds before the request until the decision.
  Each character holds one voice (the last one sent). Characters linked to one
  main count as one player. 5 players must send the same name, password and
  revision; when several sets reach 5, the newest revision is taken.
- **What it is worth.** The details are stored marked `crew`. They are never
  passed on, by a member or by an officer's addon. An officer's `CK` replaces
  them whatever its revision. At every login the member asks the officers
  again as if it had no channel.

### 2. Between the guilds of the Fleet

The saved data is shared by every character of an account. When it holds, for
another guild of the Fleet, a channel an officer of that guild gave, newer
than this guild's:

- **A member** uses it (stored marked `crew` and `carried`). Nothing is sent.
  The member does not offer it to guildmates. An officer's `CK` replaces it at
  the same or a newer revision.
- **An officer** is told at login and nothing changes. `/bt channel carry`
  stores it and publishes it to the guild, as `/bt channel set` would.

Details the other guild holds only from guildmates, or brought over itself,
are never a source.

### 3. Officers' channel messages

- A whispered `CK` is taken only within 60 seconds of this addon's own `KQ`.
- A revision must be a whole positive number, at most 300 seconds ahead of the
  clock. A saved revision outside that is brought back to the current time at
  login.
- `BT.IsOfficerName` matches the roster's own key exactly; a realm is never
  cut off a name first.

### 4. The shared guild chat

A line of the other guild is shown as its author's only when the sender is on
that guild's stored roster (Crew.lua) or the game itself showed the sender as
a member of that guild, and, for a line passed on for a member without the
addon, the named author is on that roster too. Any other line is still shown,
marked "unverified" with the name of whoever passed it on, and without a
full-name or main / alt tag.

## Limits, stated plainly

- A member who holds an officer-set channel and was offline when it changed
  still needs an officer online, or a character in the other guild that heard
  the new one.
- Five members acting together can give a member who has no channel a wrong
  one. It affects that member only, until any officer's message arrives; it
  does not spread.
- The 5 are counted over about a minute. A character must be online to send a
  voice, so one player on one account cannot supply five.
- An unlinked second account counts as another player.
- A member of the other guild running a changed addon can still pass on a
  line under the name of a real member of that guild; the mark only catches
  names and senders that are not on the roster.
- A stored roster can be out of date: a member who joined the other guild
  since the last sync shows as "unverified" until the next one.
- Older versions ignore `KQM` and `CKM`, and do not send them.

## Files

- `Network.lua`: `CK`, `KQ`, `KQM`, `CKM`, `N.AskChannel`, `N.AskCrew`,
  `N.CarryChannel`, `N.CarryConfirm`, `N.KnownSender`, the `GP` handler and
  `N.ShowChat`.
- `Core.lua`: `BT.IsOfficerName`.
- `Crew.lua`: `Cr.Knows`.
- `Main.lua`: `/bt channel carry`.
- `Locale*.lua`: the new lines, in the four languages.
- `tests/run.lua`: the channel and shared chat cases.

## To check in the game

- That an officer's whispered answer arrives within 60 seconds of login + 20 s
  on a slow connection.
- The sender name a whispered addon message carries, against the roster key.
- The "unverified" mark on a line from a member who joined after the last
  roster sync, and that it clears after a sync.

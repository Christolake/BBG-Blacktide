# Placed Notes

Guild members leave in-character notes pinned to a spot in the world. Stand near the spot and a notice board appears; walk away and it fades.

**Status: first step, local only.** A note is saved on the account (`BlacktideDB.placedNotes`) and shown to that account's characters in the same guild. Nothing is sent to other players. Not yet tried in the game.

## For players

- `/bt note` (or the board's **Pin a note here**) opens the form: title (60 characters), note (600), how far it can be read from (5 to 40 yards, 15 to begin with) and when it comes down (never, or in 1, 7 or 30 days).
- The board shows the notes in reach, oldest first, with `<` `>` to step through them. **Edit** and **Take down** show on notes you may change: your own, or any note if you are an officer. Take down asks once more.
- The × hides the board until you walk away and come back. The board can be dragged; it remembers where.
- `/bt note list`, `/bt note delete <number>` (the number from the list), `/bt note off` and `/bt note on`.
- Settings → Map → Show nearby notes controls the same preference as `/bt note on` and `/bt note off`. Hiding notes keeps them saved.
- Limits: 20 notes up per character, 500 per guild. Each guild keeps its own notes.

## Discovering a local note

The floating scroll appears within 60 yards if navigation is free. A round
parchment with a wax seal marks the spot on the minimap. The note opens
automatically within 5 yards. Close it to keep it shut until you step more
than 8 yards away and approach again. In Settings under Map, enable
**Mark notes before opening** for a reading prompt at the author's radius.
Turn off automatic opening for manual reading. Use /bt note read in range.

The minimap shows up to 12 nearby scrolls independently of the reader.
Each icon fades within two yards. The seal is a screen
control. It does not project onto terrain or account for walls or floors.

Use `/bt test relic pin` for a visual test within 60 yards, including a
temporarily hidden note. This does not change the reading radius or grant
discovery credit. Use `/bt test relic off` to end the preview.

## Reading and returning

Closing the board leaves the note available on a later visit. Marking it
as read hides it for this character and releases the active marker. The
original stays available to its author. Use /bt note list and /bt note
unread NUMBER to restore it. Editing the title or story resets hiding.

## Compass and local collection

The Deed compass and minimap icons default to on under Map. Empty zones are silent.
In a zone with active notes, the Kraken shows whether any are still unknown
to this character. The compass hides the distance on the reading prompt.
Only an explicit read in range or a turn to another nearby note records
a discovery. The author's character is excluded. Other characters on the
same account in the same guild can discover a note independently.

Use /bt note mine to see this character's active notes, distinct local
readers and time until the first reading. Receipts are kept with each note
and removed on deletion. These are local observations, not verified results
for competitions. No discovery, identity or publication is sent to chat.

## Sharing proposal for review

Keep private notes private. A separate publish action could share a copy
with the current guild. No publication announcements. Pull a compact
zone index on entry, without exposing authors or titles in the compass.
Request missing entries for the current zone from their online authors,
with bounded replies and cooldowns. Never broadcast reader positions.
Use the authenticated sender and current roster, validate coordinates,
text and expiry, and reject stale revisions. Retain deletion records across
reconnects. Do not accept relay authorship or promote notes to official
Deeds. Offline delivery needs a separate trust design.

## How it works

- `PlacedNotes.lua`: the rules and the "near a note" check. It reaches the game only through `PN.api` (time, instance, the player's map position, map position to world yards, a ticker), which `tests/placed_notes.lua` replaces.
- `PlacedNotesUI.lua`: the board, the form and `/bt note`.
- A ticker runs once a second only while the player's map has live notes, never in an instance or with boards switched off. A note lets go 3 yards past its distance, so the board does not flicker at the edge.
- The board is a plain panel, not a Blacktide window: it never takes the controller, the keyboard or Escape, and it steps aside for a fight.
- Text is cleaned of the game's codes (colours, textures, links, hidden text) when it is saved, and every pipe is doubled when it is shown.
- A taken-down note stays as a tombstone with no words for 30 days, and `edited` never goes backwards: both are there for sharing later.

## Not built

- Sharing notes with the guild (and whether Blacktide and The Tide Rises share one set). This needs a message kind in the add-on's protocol and the trust rules that go with it: the author taken from the sender, forwarded notes accepted from guild members only, limits enforced on receipt.
- A Handbook page, map pins, replies to a note.
- Controller buttons on the board itself. The form is a normal window and works with a controller.

## To check in the game

1. `/bt note` in the open world opens the form; the counters count down; Pin it is dim while the title or note is empty.
2. After pinning, the board fades in with your name, rank and guild under the note.
3. `/reload`: the note is still there and the board shows again.
4. Walk away and back: it fades out a few yards past the distance and in again, without flickering at the edge.
5. ×: it stays away while you stand there and returns after you leave and come back.
6. A second note nearby: "Note 2 of 2" and `<` `>`.
7. Edit shows the new words and "edited"; Take down asks once more.
8. Enter combat near a note: the board goes and returns after the fight, with no "action blocked" message.
9. A dungeon: no board, no error; `/bt note` says notes can't be pinned there.
10. A character in the other guild on the same account sees none of these notes.
11. With a controller: walking up to a note does not take the controller away from the game.
12. Paste a colour code or an item link into a note: it shows as plain words.

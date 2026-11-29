# Changelog

## 0.6.0 — security hardening + witnessed bounty kills (developer details: `AGENTS.md`)
- **Witnessed kills:** an automatic bounty claim shows **(unverified)** until another addon user who saw the target die confirms it. It then shows **(verified)** with the witness's name. The poster or an officer can confirm an unwitnessed kill with **Confirm kill**. In a group, the honor-kill claim waits a moment so groupmates witness each other instead of all claiming. `Config.bounty.strictWitness` requires the witness to be an officer or from another guild.
- **Community channel password is no longer in the source.** Officers set it in game: `/bt channel new` (random name and password) or `/bt channel set <name> <password>`. It goes to the guild over the guild addon channel. Share it with allied officers in private (`/bt channel show`).
- Join requests and invitations use a separate public **lobby** channel and are never trusted.
- Allies come only from your officers' list. Hellos and "we joined" messages no longer make a guild an ally.
- Every community message's guild is checked: your guild against the server roster, other guilds against your list and what the game shows about the sender.
- Bounties belong to the guild that posted them. Only the poster (or your officers, for your guild's bounties) can edit them, and other guilds can't overwrite or remove them.
- **Guild chat is shared only if you turn on "Share my guild chat"** (off by default).
- The allied-guild online list no longer shows zones.
- Text from other players is cleaned before display. Community chat keeps only item links.
- Rate limits and size caps on everything received.
- Guilds now match by exact name (`names` in `Config.lua`). Officer exceptions are only for your own testing client (`Name-Realm` plus `/bt debug officer`).
- The update notice no longer repeats the version text from the message.
- CI actions pinned to commit SHAs.

## 0.5.4
- Community-wide membership: when a guild accepts an invitation from ANY member guild, it becomes an ally of every member guild at once (chat, banners, bounties). Everyone gets a "BBG COMMUNITY: X has joined" banner.
- "Remove" is now "Block for my guild": the guild stays in the community for the others. Blocked guilds can be unblocked from the list.
- Officers can still pick a color / banners setting for any member guild.

## 0.5.3
- Guilds asking to join now show up by themselves in every member guild's BBG Community tab as "Wants to join" (officers also get a chat notice). Invite to the BBG Community sends the invitation right away: the new guild's online officer gets the accept popup. Guilds still waiting ask again every 2 minutes.
- Fixed: a guild could list itself among its allied guilds.

## 0.5.2
- **Guilds join the BBG Community from the game**: an officer of a member guild adds the new guild in the Community tab (the invitation). When a player of that guild logs in, the addon asks the community; an officer of the new guild gets "The BBG Community invites your guild. Accept?", everyone else is told an officer must accept. Accepting gives the whole guild the full addon and allies them back automatically. No need to edit `Config.lua` for new guilds.
- The allied guild list is now kept per guild (characters of one account in different guilds no longer share it).
- Testing: another character added to the officer exceptions.

## 0.5.1
- Bounty Board: wanted players keep their look when out of sight. When any member sees them, their race, gender and (when the game allows inspecting) visible gear are saved and shared with the guild and allies; newer sightings replace older ones. Off-screen, the scroll rebuilds the 3D model from it (if the client supports it), otherwise shows a race / gender portrait instead of the class icon.

## 0.5.0
- **Nameplates**: friendly players of your guild and allied guilds get a colored `<Guild>` tag under their name and a small tabard emblem beside it, on names-only and full plates (option in Settings). Guilds share their tabard over the community channel. Not inside dungeons / raids (the game locks friendly plates there).
- **Allied guilds online**: Community tab > an allied guild > Show online members (whisper, invite to group, RP profile). One member of that guild answers with their online roster.
- **Guild management** (`/bt guild` or the Announce tab): message of the day, promote / demote / remove, with rank filter and "select all of a rank". This client only runs guild commands typed in the chat box, so the addon puts each command there and the officer presses Enter (the next one follows by itself: bulk = Enter per player).
- **Roleplay profiles**: member menu > Roleplay profile (Kinship RP, MRP, XRP, Total RP 3 via MSP), plus title / "currently" on hover in the Players list.
- Fixed: bounties that existed before two guilds allied never reached the other guild. Allied guilds now sync the whole shared board at login and when an alliance is made.
- Fixed: guild invites from join requests (the /ginvite command is put in your chat box, press Enter; gamepad X). Only members of Blacktide and allied guilds can open the addon; everyone else gets the small join window.

## 0.4.0
- **BBG Community** tab: allied guilds (officers add them; both guilds must add each other). Guild chat is shared through a hidden channel: allied guilds' lines appear in your guild chat in a softer green, tagged with the guild name in the color your officers chose. Per-guild colors and banner on/off. Preview tools (nothing is sent) and `/bt ctest`.
- Officer announcements: choose "My guild only" or "Whole BBG Community" when sending.
- Bounties are shared with the whole community by default (option per bounty).
- Two-word character names (WoW Forever) shown everywhere: Players, Professions, bounties, chat. A Total RP 3 / MRP / XRP name is used when there is one.
- Window and banner colors follow the guild tabard when the game client provides it (option: guild default colors).
- The addon now works in any guild (needed for allied guilds); Artissanus Gherræ added to `Config.lua`.
- **Join requests**: players with the addon and no guild get a popup (or `/bt join`) to ask to join Blacktide or an allied guild. Every online member receives it, confirms it to the player and passes it on, so officers who log in later still see it (`/bt requests` or the Announce tab) with Invite / Whisper / Decline.

## 0.3.0
- **Bounty Board** (Roleplay tab, or `/bt bounty`): the tab turns into a board of WANTED scrolls.
  - Post a bounty: name, race, class, level, guild, guild rank (filled in automatically from your target, or from any player you have seen), reason, reward in gold/silver, who pays (you, the guild bank for officers, or someone else), how long it stands (1-30 days or until slain) and where they were last seen.
  - Each scroll shows the player's 3D model when they are near (target / mouseover / nameplate), their race portrait otherwise.
  - When a member lands the killing blow on a wanted player, the bounty is claimed and the whole guild gets the **BOUNTY CLAIMED** banner. Posters and officers can also mark a bounty as slain by hand.
  - "Last seen" updates by itself whenever any member sees a wanted player; optional chat warning when one is near you.
  - **Auto bounty**: when the same player kills you 3 times (configurable), a popup offers to post a bounty on them.
  - Top hunters list, filters (active / claimed / all), edit and remove for the poster and officers. Fully gamepad navigable.
- Fixed: on the Players tab, clicking a role ticked the role before it (Hybrid could not be ticked).
- Fixed: the gamepad could not reach the "My role" row. Press Up on the first member to get there.
- Fixed: your own name could appear twice in Professions (with and without the realm). Old saved data is merged.
- Officer options: added an exception list in `Config.lua` (`officerExceptions`) for testing.

## 0.2.0
- New red Blacktide skin: framed window with title plaque, big crest, block tabs on the right side.
- Login alert redesigned like Por la Ñ: wide banner with crest, big title **THE TIDE IS RISING**, "Welcome back, *Name*" and the guild message of the day below it. All other alerts use the same banner.
- Real Blacktide crest (replaces the placeholder). Logo in chat and speech bubbles is now much bigger (option: Normal / Large / Huge).
- Players tab: role and class icon filters, level range, Clear, counters, new **Hybrid** role (Shockadin, Enhancement tank...).
- Professions tab: collapsible professions, skill bars, per-player notes, favorites, Refresh, recipe window.
- New tabs: **BBG Community** (network of sister guilds) and **Roleplay**, both "Coming soon".
- Gamepad: every new control reachable with the D-pad, filters menu on Y.

## 0.1.0
- First version: logo in chat on "Blacktide" / "Tide ... Rise", alerts, officer announcements, players, professions, EN/ES, gamepad support.

# Changelog

## 0.8.4
- Fixed: only the first community announcement reached other guilds (the limit was 1 every 2 minutes per sender). Now up to 5 every 10 minutes.
- Another guild's announcement banner uses **that guild's color** (its tabard color when it was shared, else the color your officers chose for it), along with its emblem.
- **Officer tab overhaul**: sections (Announcements / My guild / BBG Community), a text box with a hint, and an **(i) How to link guilds** guide (mouse over the button or its row; click or gamepad A prints it in chat).
- The private community channel can be managed from the officer tab: create, show name and password, join the one typed in the text box, clear (same as `/bt channel`).
- Fixed: class icons in an allied guild's online list.
- **Quarterdeck** (was "Announce"; Spanish: Alcázar): the officers' tab now holds the announcements, the guild tools, the **guild bank** and the BBG Community link.
- **Guild bank: top donors and a longer bank log** (`/bt bank`, `/bt bank log`). Read from the game's own bank log each time the bank is opened and kept on that PC, so the history grows past the game's last entries. Leaderboard for the last 7 / 30 days or everything recorded (gold first, then items). Nothing is sent to or taken from other players: nobody can fake a donation. `/bt bank check` shows what the client offers.
- **New guild colors** for the community: Duskstone, Sanguine, Scarlet, Ember, Aurum, Fel, Tidesage, Azure, Cobalt, Amethyst, Crimson, Argentum. Guilds with no color chosen use Argentum.
- The main window's content sits lower, so the big crest no longer crowds the top rows.
- **Gamepad, native style** (WoW Forever's gamepad interface):
  - Blacktide windows join the game's window list: the focused one glows gold and the **View** button moves between them and the game's windows (bags, character...). The controller is the game's while another window has the focus and ours again when View comes back.
  - The button help is a strip under the window with the controller's own button icons (Xbox / PlayStation / Switch art, as the game shows them).
  - LB / RB icons above and below the side tabs; scrollable lists show the right-stick (R) icon.
  - `/bt gamepad status` shows what the controller support sees (for bug reports).

**Security (fixes from the 0.8.3 security review):**
- **New 2048-bit authority keys** (RSA): the 1024-bit keys are retired. Lists signed with them no longer count: until a leader approves the guilds again with a new key, the community is the founding guilds of `Config.lua`. Signing still never freezes the game (it is spread over frames).
- **The authority key is no longer saved.** It stays in memory until logout / reload (import it again each session with `/bt authority`). Copies saved by 0.8.0 - 0.8.3 are wiped from your saved variables at login.
- Community list: versions more than a day ahead of the server clock are refused, the saved list is re-checked against the current keys at login (a removed key stops counting), and each sender can make you check only a few signatures per minute.
- Allied guild chat: only well-formed item / spell / quest links are kept; any other color code or link becomes plain text.
- Bounties: "paid by the guild bank" needs a real officer as the sender; an allied guild's bounty can no longer be turned into one of ours, nor re-shared as ours (its sightings and kills still are); limits on saved bounties, new bounties and kill claims per player.
- Allied announcements are titled "ALLIED GUILD ANNOUNCEMENT" and limited per player and per guild.
- Smaller checks: version notices, profession notes, the allied-list sync, allied online lists (only when asked, size-capped) and hellos are validated / rate-limited; bug reports also hide guildmates', allied players' and community guilds' names.

## 0.8.3
- **New art**: the Blacktide shield is the minimap button and the icon in the AddOns list; the Blacktide emblem is the big crest in the window. Banners show the logo for Blacktide and each guild's own emblem for other guilds (Artissanus Gherræ, The Tide Rises), falling back to the Blacktide emblem. Game copies of the images are 256x256 / 128x128 (originals kept in `Art/`, not packaged).
- **Bug reports** (`/bt bug` or Settings): the addon builds a link to a new GitHub issue with the description and the technical details (version, game build, language, recent addon errors; no character or guild names). Copy it, paste it in a browser, Submit.
- Addon errors are kept (last 15) for bug reports.
- `.previews` and `Art` are left out of the packaged addon.

## 0.8.2
Security work from CyberM00's `cyberm00-security-feature-changes` branch, ported onto 0.8 (credit: CyberM00):
- **Private community channel**: its name and password are no longer in the addon. Officers set them in game (`/bt channel new | set | show | clear`) and they reach the guild over the guild channel; allied guilds agree on the same one privately. Public things (the signed community list, "may we join?", join requests) moved to a public **lobby** channel. The old public channel is left at login.
- **Who sent it**: a community-channel sender must match the guild the game showed for them, or the guild they first claimed (pinned); guildmates are checked against the roster. Players from other realms keep their realm name.
- **Witnessed kills**: a bounty kill becomes *verified* when another addon user saw the target die; the poster or an officer can confirm an unwitnessed kill (not their own). A witness from your guild also settles a kill reported from another guild. In a group, the honor-kill claim waits a moment so groupmates witness instead of all claiming.
- **Sharing guild chat with allies is a personal choice** (asked once; Settings).
- **Officer test bypass is local only** (`/bt debug officer`, only for `Config.officerExceptions`, until reload); `testMode` removed.
- Only real officers may send the guild's ally list and channel; CI actions pinned to verified commits, read-only permissions, any bad file fails the check.

## 0.8.1
- **Authority key ring**: a community list signed with ANY of Blacktide's keys is accepted (Guild Master, an offline backup, an officer key), so losing one key never locks the community. A key can be withdrawn by removing its line from `Config.lua`. Keys imported with 0.8.0 keep working.
- `/bt authority` shows which key this PC holds.

## 0.8.0
- **Blacktide rules the BBG Community**: the list of community guilds is now a single document signed by Blacktide (RSA + SHA-256, in plain Lua). Every addon user checks the signature with the public key in `Config.lua`; only Blacktide's leaders holding the private key (`/bt authority`, never shipped) can approve or remove guilds. Unsigned lists from older versions are discarded.
- **New `Security.lua`**: signatures, rate limits, size caps and text cleaning in one place.
- Bounties: records are only created from a full description; kills reported from outside the guild wait for the poster or an officer to confirm; posters and officers can reopen a claimed bounty; only officers can make the guild bank pay.
- Online lists shared with allied guilds no longer include zones; allied chat keeps only item / spell links; waiting-guild lists, chat buffers and announcement limits are capped.
- Test officers only work while `testMode = true` in `Config.lua` (turn it off for release).
- Removed the "Accept guilds approved by other guilds" setting (no longer needed).

## 0.7.0
- **New look**: windows use the game's classic dialog frame (thick carved border, header plaque, red close button), framed tabs with glow, framed panels, buttons and boxes; all tinted with the guild tabard colors.
- **New banner animation**: lines opening from the middle, title zoom-in with a flash, turning light rays behind the crest, an expanding ring, a burst of sparks, rising embers and a glint running along the edges. Every kind of alert has its own color / size / sound (guild banners use the tabard color).
- **Level milestones with the guild count**: "25 AT LEVEL 60! We are now 25 Blacktiders at level 60" - also for members WITHOUT the addon (detected from the guild roster). 40 and 50 show "level 50 or higher" counts.
- **New auto-announcements**: new member joined the guild (with the member count), profession mastered (skill 300). Preview them in Settings.
- **Security** (contributor report): channel messages claiming your own guild must come from your roster; guild names from the channel are cleaned; whispered addon messages only for the few kinds that need it; bounties can only be closed or rewritten by their poster or your officers; community announcements are chat lines unless your officers show that guild's banners (and at most 1 per sender every 2 minutes); guild names must match exactly; join requests capped and rate-limited; approvals in your guild's name only accepted from your own guildmates; new setting "Accept guilds approved by other guilds".

## 0.6.0
- **Community Registry** (decentralized): the list of community guilds is replicated on every addon user (members of any guild and players without a guild) over the community channel. Versioned with a digest; out-of-date clients update themselves automatically (newest entry wins). `/bt registry` shows the local list and version.
- **Approval by any member guild**: a guild asking to join shows as "Wants to join" in every member guild; an officer of ANY member guild approves it and every addon user gets the update at once. The approved guild unlocks immediately (no accept step, no reload needed).
- **Join window**: the guild dropdown lists every community guild (synced live), not just the two built-in ones.
- **Community tab**: opening it refreshes the online count of every guild and checks that everyone has the same guild list.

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
- Testing: Lakynn Timesong added to the officer exceptions.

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

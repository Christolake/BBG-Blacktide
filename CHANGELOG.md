# Changelog

## 1.2.0
- **Officers are guild ranks 0 - 3** by default for everything officers do in the addon (channel, linking guilds, announcements, guild bank...). Removing a guild from the whole BBG Armada is ranks 0 - 1 only.
- Windows are **90 % opaque** by default (who had the old 78 % default moves to 90 % once; Rigging still changes it).
- Fixed: alerts could not be switched off in Rigging, with mouse or controller (#11, reported by CrAzYxOG).
- Gamepad: button hints, glow and icons only show with WoW Forever's Gamepad UI on (#17, fixed by joshreeves in #18), and follow that option at once when it is switched.
- New `/bt armada`: what the BBG Armada link sees - channels joined, messages received from each, why any were dropped, which guilds were heard (to diagnose #19, reported by CrAzYxOG).
- Signed community list: a release now refuses lists older than its minimum version, so a fresh install can't be handed an old list (#15, reported by HackHellfury).
- Developer test mode never sends to allied guilds as an officer, and is left out of packaged builds (#14, reported by HackHellfury).
- A guild named like Blacktide on the other faction is no longer treated as Blacktide (#13, reported by HackHellfury).
- Mount banners also read the Riding skill, whatever spell ids the client uses; `/bt debug` shows both (#3).
- Automated tests (tests/run.lua: SHA-256, signatures, the signed community list) run with every GitHub check (#16, suggested by HackHellfury).
- BBG Armada: each guild shows how many of its members have the addon ("5 / 70 with the addon"), your own guild too; an allied guild's online list marks who has it.
- Banners: separate **width** and **height** sliders (Rigging), also under the banner while it is unlocked and with the game's Edit Mode.
- Window opacity is a slider from 50 to 100 %, applies to the main window only (pop-ups are always opaque), and 100 % is now fully opaque.
- Gamepad: the focus glow looks like the game's, but follows the rounded shape of our windows and menus.
- Nameplates: the guild crest uses the sharp tabard emblem again.
- Fixed: "Link to chat" in a profession's recipe did nothing with the mouse.
- Texts say "Armada" instead of "community" everywhere.
- Fixed: with the mouse, moving a Rigging slider no longer jumps the list back to the top; the slider no longer covers its "%" value.
- Gamepad: the controller's arrow is drawn above everything (menus and tooltips included).
- Gamepad: the focus glow is now the game's own (the dialog frame's "diamond metal" glow, the same shape as our windows), in the color and opacity chosen in the game's options. Our drawn glow stays as a fallback.
- Gamepad: the right stick now scrolls the list itself (its scroll bar, like the mouse wheel) instead of moving the selection, at a speed that follows the tilt; the D-pad moves the selection and picks up from what is on screen. The left stick is left to the game: your character walks with it. `/bt gamepad debug` prints what the right stick does; `/bt gamepad glow` switches between the game's glow and ours.
- Gamepad: the focus glow is drawn above the window border, where the game draws it (it was hidden behind our border).
- Gamepad: buttons show their controller button inside them (Filters = Y, Apply next = X, the rank picker = Left / Right, New voyage = X...).
- Voyages: officers find "New voyage" / "Import from GoW" in the A menu too (with no voyage listed, A opens it).
- Quarterdeck and Tavern hubs are grids of cards. Announcements and the Armada channel are one card: Armada Announcements.
- BBG Armada: online and "x / y with the addon" on their own lines; an older online count says how old it is. The allied guild's online list asks again once, and says so when nobody answers.
- Guild stats: class bars in the class's color.
- Quarterdeck cards renamed, each with a short description under its name: Fleet Dispatch, Officer's Muster, Rank Regulations, Crew Ledger, Captain's Cabin, Ship's Treasury.  Each has its own painted icon (Media/quarterdeck).
- Join requests: the Quarterdeck tab and the Captain's Cabin card glow with the number waiting (officers); a banner at login and when a new request arrives.
- Tabs in a new order: Quarterdeck, Crew Manifest, Tavern, Workshop, BBG Armada, Rigging.
- Officer's Muster with the controller: Y queues the selected members at the chosen rank, X applies the next change, R3 (right stick click) opens filters and the rest (queue rule changes first); the buttons are also reachable going Down past the last row.
- Gamepad: the focus glow is ours by default again (it follows our window); `/bt gamepad glow` switches to the game's.
- Voyages: wider buttons; button texts never break into two lines.
- Notifications: the glow is stronger and faster; the count is a white bold number on a black, gold-rimmed badge. The minimap button glows too when join requests are waiting (officers).
- Join requests window: Invite and "Invite next pending" are reachable with the controller (X, or Down to the buttons and A). WoW Forever only accepts a typed /ginvite (macros and addon-filled chat are blocked), so Invite gives the command to paste and prints the player's name as a link to right-click > Guild Invite. "Invite all pending" queues every pending request; the helper selects each command and moves on when the game confirms the invite. (The game's CopyToClipboard does nothing from an addon on Forever, so there is no Copy button: Ctrl+C on the selected command.)
- Join requests waiting: a golden swirl turns behind whatever shows the minimap button - the button itself, a button collector that put it away (OneForAll, MinimapButtonBag...), or the minimap.
- The known WoW Forever gamepad error (SetPreferredGamepadInteractTarget, WoWUIBugs #896) is explained once in chat when the game blames us, with the fix (/reload).
- `/bt bounty probe` (test): shows which of the game's functions could save more of a wanted player's looks, on your current target.
- **Quarterdeck is now a hub**, like the Tavern: Announcements, Crew & ranks, Rank rules, Guild stats, The guild (message of the day, color, officer ranks, join requests), Guild bank, BBG Armada. Game icons for now.
- **Crew & ranks**: the whole roster with search, filters (rank, level, class, online, "to change"), last online, days in the guild, notes; select many, pick a rank, queue; **Apply next** sends one rank step per press (mouse, X on the controller, or a key binding) and checks the roster afterwards. If this client refuses it, it switches to the chat command helper by itself.
- **Rank rules**: up to 8 rules (level, class, current rank, days in the guild, days offline, note text, has the addon) to a rank; protected ranks, demotions only if allowed, a login reminder. **Guild stats**: by class, level band and rank; a line opens those members. (Ideas from the Free Guild addon by DecardCain.)
- Guild identity is region + ruleset + faction + name (WoW Forever hides realms): the ruleset comes from the game's rules (C_GameRules). Blacktide is RP-PvP Horde; a same-named guild on another ruleset or faction is not Blacktide (#13, reported by HackHellfury). Armada hellos carry ruleset and faction; `/bt armada` shows them.
- **Voyages is open** (no longer "coming soon"). It reads the game's calendar, so Guilds of WoW events show for every member, with or without GoW. Going / Maybe / No on them answers in the calendar, which GoW takes to its website and Discord when an organizer syncs. Who answered what is read from the event. The GoW import for officers now reads GoW's real list (`GuildsOfWow.AttendanceManager`).

## 1.1.2-beta4 (beta)

- Bounty Board: the pin swing animation is switched off for now.
- Tavern: Voyages is greyed out with "Coming soon" until it is ready (nothing opens it, `/bt voyages` says so).

## 1.1.2-beta3 (beta)

- Tavern: new **Voyages** (Travesías): the guild's sailing dates. Officers post them, the whole guild gets them and answers Going / Maybe / Can't. Banner one hour before. A Discord reminder shows under the answers for now. Guilds of WoW import is a placeholder (data names to be confirmed).
- Rigging: categories, separate logo sizes for chat and bubbles (1-line shield), minimap toggle for guild pins, grouped new-member banner.
- Alerts: an identical alert within 30 s is dropped (chat line included); alerts held back by combat for more than 90 s are dropped instead of flashing later; the test / preview banners are capped at 2 waiting and never held for combat (tester report: repeated test clicks flooded banners after the next kill).
- Rigging: banner size in steps of 50 / 65 / 80 / 100 / 125 / 150 % (the old Small / Medium / Large start at 80 / 100 / 125 %).
- Rigging: window background opacity (30 - 100 %, 78 % is the original look).
- Developer test mode for officer tools (local only).

## 1.1.2-beta2 (beta)

- Quarterdeck: new "Officer ranks" setting. The Guild Master and rank 1 choose how far down the guild's own ranks "officer" reaches (shown with the guild's rank names); it syncs to the whole guild and only real rank 0 / 1 are believed. `officerMaxRank` in Config.lua is now just the default.

## 1.1.2-beta1 (beta)
- Spanish is now Argentine (voseo: "podés", "elegí", "vos"; "mouse" instead of "ratón"). Tab names: Tripulación, Aparejos, Armada BBG; the Bounty Board is "Se Busca".
- Prepared two new languages: Québécois French and Brazilian Portuguese (`/bt lang fr|pt`, Rigging option, automatic on French / Portuguese clients). Only tab names and basics are translated so far; the rest falls back to English. Localized .toc title and notes added.
- Bounty Board: wanted posters redrawn as torn, burnt parchment held by a steel pin, like the guild website. On the board, a poster gives a short swing around its pin (left / right) when the mouse is over it or the controller selection lands on it.
- Banners: a player named in a banner (new member, level, gear, mount, profession, Exalted, bounty) now shows in their class color followed by their level in parentheses. The level banner leaves the level out of the name, since the banner already states it.
- The language option in Rigging shows a small flag: USA (English), Argentina (Spanish), Canada (French), Brazil (Portuguese).
- Fixed: officer options now reach Blood Guards too (ranks 0 to 3 for Blacktide; other community guilds stay 0 to 1).
- Fixed: a kill is matched to a bounty by the victim's whole name taken from the honor line, so a bounty on "Al" is no longer claimed by a kill on "Alara".
- Fixed: addon messages over 250 bytes are no longer cut blindly: the longest text fields are shortened (no half characters, no lost last fields) and the cut is logged.
- Bounty Board: the two Skyborne races (High Order, Windshaper) can be chosen and are recognized by their race ids (95, 96).
- `/bt debug` also tells whether the riding-skill spell ids are known on your character (to confirm them for Forever).
- The version is written once, in `Blacktide.toc`. README and code comments brought up to date. The release workflow now starts itself on the new tag, so a push to `main` that changes the version also publishes the release.

## 1.1.1
- Fixed: the minimap icon sat inside the minimap instead of on its rim (its distance from the center was fixed). It now follows the real minimap size.

## 1.1.0
- The officer test bypass (`/bt debug officer`, `Config.officerExceptions`) is removed: officer options follow the real guild rank only.
- **Guild members on the world map and minimap** (hover: name, level, class, zone). Guild only, never shared with allied guilds; one switch in Rigging for sharing and seeing. Positions are also sent in OpenMap's format, so Blacktide, OneForAll and OpenMap users in the guild all see each other. Pins: the guild's own icon (the Kraken for Blacktide, Inti for Artissanus Gherræ) painted in the member's class color, or a plain dot (Rigging). You never see yourself (the game's arrow shows you).
- **Nameplates**: the guild's tabard now rises as a crest from behind the player's name (the top 60% of the game's large tabard, sitting on top of the name), instead of a small icon beside it.
- Nameplates: guild names for every friendly player, mine and allied, or only mine (Rigging). Other guilds show in the color the game gives that player's name, without a crest.

## 1.0.1
- Releases are now uploaded to CurseForge automatically.

## 1.0.0
First release.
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
  - The window that has the controller shows the game's own gold focus glow, and the game's yellow arrow points at the selected row / button (it follows the selection; touch and mouse no longer move it).
  - **View** hands the controller to the game's windows (bags, character...) and back. Opening one of the game's windows with the controller hands it over by itself; closing them gives it back.
  - The **right stick scrolls** lists (hold to keep scrolling); scrollable lists show the right-stick icon on their bar.
  - The button help is a strip under the window with the controller's own button icons (centred under small windows). LB / RB icons above and below the side tabs.
  - Fixed: `ADDON_ACTION_FORBIDDEN ... SetPreferredGamepadInteractTarget()` when closing windows (our windows are no longer put in the game's window list).
  - Join window: Left / Right move between Ask to join / Not now / Don't ask again.
  - `/bt gamepad status` shows what the controller support sees (for bug reports).
  - **LT / RT** switch between our window and the game's windows (the trigger towards the other window), as the game's own windows do; View still works. While the game's windows have the controller, our window shows the button that brings it back (LT / RT / View) on its bottom edge.
  - Bigger yellow arrow (the game's own size); the focus glow sits on the window's outer edge, behind the crest and the tabs; the selected side tab has the game's gold inner glow.
  - Players tab: everything can be reached with the controller (Up from the list: filter icons and Clear, then Search / Online only / Level, then My role). Level boxes: A, then Left / Right (1) or Up / Down (10).
  - Bounty Board: Up from the top row of scrolls reaches Back / Filter / Post a bounty; on a bounty, Down reaches its buttons (Back, Edit, Remove, Slain by).
  - While our window has the controller, the game's own focus (its cursor, the other window's glow and button legend) is hidden, so only ours shows.
  - The "come back here" button (LT / RT / View) on an unfocused window looks like the game's.
- The window background is a little more see-through.
- **The windows take our guild's color** (frame, background, title plate), and change at once when an officer picks another one in the Quarterdeck. Blacktide's default is now **Sanguine**. (The "Colors: tabard / guild default" setting is gone.)
- Gamepad: the **right stick scrolls** our lists (and no longer scrolls the game's windows behind ours); the left stick moves like the D-pad. Both are only taken while our window has the controller, and let go the moment combat starts.
- Gamepad: the cursor skips headings and notes (Materials, Settings sections); the recipe window's **Send link** is the first row.
- Artissanus Gherræ (test guild) is listed in the BBG Community tab to officers only (`Config.community.officerOnlyGuilds`); it stays connected.
- New class icons (no background, `Media/classes`) everywhere: Players list and filters, allied online lists, bounty scrolls. New role icons, one matching set (`Media/roles`): blue shield (tank), red sword (DPS), green cross (healer), gold winged shield (Hybrid).
- Fixed: most recipes showed the same blue swirl icon; they now show the icon of the item they make.
- **Quarterdeck is the first tab.** For non-officers it is greyed out and locked ("Locked: officers and the Guild Master only"); they start on Players.
- **Guild alerts, all automatic, each with its own switch and "Show example"** (Settings > Guild alerts): level 40 / 50 / 60, first epic / legendary item (with the item's link in its color), guild milestones, first mount / epic mount, profession at 300, **Exalted with a faction (new)**, new member, welcome.
- Fixed: the **profession 300** banner only appeared when that player opened their profession window, and never for gathering professions (Mining, Herbalism, Skinning). It now comes from the game's own skill-up message and is sent to the guild.
- Professions tab restyled: fold buttons and icons on the profession headers, round online dots, gold skill bars, offline members in grey.
- **Our guild color** (Quarterdeck, officers only): the color of the guild's announcements and banners, for the whole guild and the other community guilds (also its name tag). Defaults: Blacktide Scarlet, Artissanus Gherræ Argentum, The Tide Rises Tidesage.
- Bounty Board: a "how bounties work" box on top (the whole text fits: the scrolls are a little smaller); the scrolls' lines no longer overlap.
- **Auto bounty**: when the same player kills you 3 times (Settings) within 15 minutes, a WANTED poster is made for you (portrait, name, level, race, class, guild): Post it, Edit first, or Not now.
- **Screenshot of the kill**: when a wanted player dies in front of you (your kill or a guildmate's you witnessed), the addon takes a screenshot with the BOUNTY CLAIMED banner (Settings; saved in the game's Screenshots folder).
- Bounties need a reward, or **"Let an officer decide"** as who pays: an officer then edits it (the poster pays N gold, the guild bank pays, or someone else). The auto-bounty poster has the reward picker (I pay 1g / 5g / 10g / 25g / 50g / 100g, or let an officer decide).
- **New names and icons for the tabs** (our own icon set, `Media/tabs`; the Tavern's Bounty Board and "coming soon" entries too): Quarterdeck, Crew Manifest (was Players), Workshop (Professions), BBG Armada (BBG Community), Tavern (Roleplay), Rigging (Settings). The BBG Community is now the **BBG Armada** everywhere.
- Bounty banners have their own art: the wanted poster for a new bounty, the same with a skull when it is claimed.
- The window title shows **your guild's name** on the Crew Manifest (each guild sees its own) and the tab's name on the others.
- BBG Armada: the Test area (chat / banner previews) only appears when there is an allied guild to preview, and never offers guilds you can't see.
- Our guild color can also be **Guild tabard (border)**: it follows the tabard.
- Artissanus Gherræ is not offered in the Join window either.
- BBG Community tab: the status line no longer runs into the guild name.
- "How to link guilds" is shown to officers only.
- The logo in chat and speech bubbles has a small transparent margin (a gap between lines).

**Security (fixes from the 0.8.3 security review):**
- Release check: guild-channel messages are capped per guildmate (600 a minute, more than the addon ever sends); profession data from guildmates is size-capped and cleaned; recipe materials are only taken when this client asked for them.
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
- Testing: a third test officer added to the officer exceptions.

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

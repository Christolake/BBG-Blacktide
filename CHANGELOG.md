# Changelog

## 1.14.0-beta1

- Company roster refresh shows each step and every arriving part, with a timer. Members combine parts sent by several officers and ask again when a roster stalls; officers send their roster directly when they refresh.
- Link a character of another game account: both online, one asks (/bt alt add Name, the links window or First Time Setup) and the other confirms by hand.
- Members of The Tide Rises on older versions can still receive the Company channel when every guildmate online may have it.
- Leave an Echo with the new Echo Scroll; discover them with the Echo Compass of Discovery. Collected Echoes show a map, the readers and your own Echoes.
- The diary accepts hand-written lines in quotes. Recording and clearing moved to Settings, beside your RP profile.
- Deeds pages fill to the foot, titles balance over two lines, and chronicle dates can read "19th day of the Twelfth Moon". Years carry ADP/BDP.
- Text prompts use the addon's own window, so closing one no longer interrupts the controller.
- Company chat waits for the original before relaying messages from known addon users. Thanks to Karl (CyberM00) for the startup delay and name matching in [PR #71](https://github.com/Christolake/BBG-Blacktide/pull/71).
- Copy raid reports for Discord from session actions. Import Guilds of WoW wishlists in Spoils of War when live lists are unavailable. Adapted from the wishlist-import branch.

- Guild Vault reads tabs one at a time and retries empty or incomplete reads. Search saved bank tabs with /bt vault and check client support with /bt vault check. Credit to Hack Hellfury for the snapshot queue, item matching, search and diagnostics in [PR #74](https://github.com/Christolake/BBG-Blacktide/pull/74).

- Hold X until the gold ring lights up. A brief pulse and an optional sound signal when to release.
- Use /bt company reconnect to retry Company chat. War Council shows why sharing is paused.

- Officers and guild masters can review Company access, upcoming renewals and chat status in War Council or Settings with /bt setup officer.
- /bt deeds notes accepts the same commands as /bt note.

- Player tooltips show a short roleplay introduction when available. Profiles use game names, races and classes as defaults and show eye color when supplied by an RP profile.

- Create a basic roleplay profile in Campfire or with /bt rp. Profiles are private by default. Guild members can request a shared profile while its owner is online.

- Company chat now matches direct messages with their relayed copies, including delayed deliveries. Repeated messages sent by the same player remain visible.

- Spoils of War now shows Raids to all members. Open a boss and an attempt to see the team and participating Company players. Available officer records sync on request. The administrative log remains restricted.

- Deed scrolls appear on the minimap independently of the reading panel and compass. Both indicators have their own Map settings.
- Larger scrolls appear up to 60 yards away. Notes open automatically within 5 yards by default. A round parchment marker appears on the minimap.

- Floating notes scale with camera zoom and fade near the center. Leaving the area releases navigation before the next visit.
- Mark a note as read to hide it on this character. Use /bt note list to find its restore command.

- Floating notes recover when navigation loses a waypoint. Right-clicking still hides the scroll until you leave the area.

- Nearby notes can use a free navigation marker for a floating scroll. Turn this off in Map settings. Use /bt test relic pin near a note to retry or /bt test relic off to dismiss it.

- The optional Deed compass in Map settings shows whether a zone holds unread stories. Use /bt note mine to check local readers and the time to first discovery.

- Pages in Deeds and My Journal turn with a moving fold and shadow.
- In Settings under Map, choose Mark notes before opening to see a seal and minimap pin. Click Read note or use `/bt note read`. Notes remain private to your account.

- The minimap button follows square edges when the map reports a square shape. Notification effects adapt to button scale and frame changes.

- Show or hide nearby notes in Settings under Map. Hiding notes keeps them saved.
- Preview the minimap count with or without animation in Settings.

- Deeds zooms in on recognized landmarks and adjusts the view for nearby directions in the story.
- My Journal now keeps private daily memories of places, levels, quests, deaths and boss victories. Pause recording or clear automatic history without losing your profile and notes.

- Deeds fits the main window, with the index on the left and illustrated stories on the right. Builds with a website edition open the full accounts from bbgblacktide.com.

- All guild members can read Deeds from the Campfire. Editorial permissions stay the same.
- Boss banners show a clock and group count. The local fight timer can finish when a defeated target disappears.

- Open My Journal at the Campfire to introduce your character, choose a goal and keep private entries. Save before closing.
- Deeds now fits the story and its illustrations on the same page. Local suggestions are marked separately. Try the sample book with `/bt test deeds` when Deeds is available.

- Open `/bt test` to try banners, Dad KP, chat examples and notification effects locally. The panel also shows the shortcut for each example.
- Officers and guild leaders can reopen their setup guide with `/bt setup officer`.

- Type `/bt raidtest` to preview a victory with an outdoor creature, time a fight or try sample Dad KP banners. Only you see the test. It does not change points or send raid announcements.

- Before automatic Dad KP tracking begins, the authorized master looter can start or skip this raid. Skipping leaves normal rolls and the game's loot controls available. Use `/bt raidstart` to start later.
- Boss victories can show the group size, team and confirmed Iron Lord when known. Look for compact mode and a separate boss banner position in Settings. A matching local boss portrait replaces the crest when available.

- Linked guilds can now see raid victories through Company alerts. Your Company display settings still apply.
- A personal banner shows your Dad KP change and new balance when a live update is saved. You can turn it off in Settings under Guild Alerts. Downloading past records stays silent.

- New installations start with a count on the minimap button. Choose Kraken tentacles, swirl or glow in Settings. Existing preferences are preserved.
- First-time setup lets you choose language, skin, controls, notifications, sound and guild location sharing. Reopen it with `/bt setup` or from Settings.

- Placed Notes (first step, local only): pin an in-character note to the spot where you stand with `/bt note`. A notice board fades in when you walk within reach of a note (5 to 40 yards, 15 by default) and out when you leave; it stays away during a fight and inside instances, and never takes the controller. Notes can be edited or taken down by their author or an officer, and can come down by themselves after 1, 7 or 30 days. `/bt note list`, `/bt note delete <number>`, `/bt note off`. For now a note is kept on your own account and seen by your own characters in the same guild: sharing notes with the guild is the next step. Not yet tried in the game.

## 1.3.17

- Company chat matches direct messages with relayed copies, including delayed deliveries. Intentional repeats from the same sender still appear.
- Spoils of War restores Raids for every member. Open a boss and an attempt to see the team and participating Company players.
- Raid history survives reloads and requests available records from online officers running this update. Guest names, loot and points stay out of shared history.

## 1.3.16

- Company chat drops returning copies of guild messages, including those relayed while the roster is loading.
- Guild welcome alerts appear once per member per minute. A confirmed departure allows another welcome sooner.
- Bounty screenshots skip stale kills and wait for a readable player status.
- The nameplate preview has its own space below the settings. Guild tags, emblems and PvP badges update as you adjust them.
- Discord icons follow the chat font size.
- Previewing an update notice leaves active announcements in place.

## 1.3.15

- Game Pit now lists Company tables with the host, game, seats and status. Open tables announce themselves to recent visitors and refresh automatically. Invitations and table updates take priority over bulk syncs.
- Accept a Game Pit invitation, decline it or choose Later. Pending invitations stay available for two minutes through the minimap or the Invitations button (R3). You can switch from an open table without asking for another invitation. Both players should update for delivery confirmations.
- Recognize two-part Forever character names when checking guild membership. Game Pit can use recent verified observations while the shared roster is still loading.

- Hide delayed join, leave and moderation notices when the internal Fleet channel changes. Cancel pending joins to the old channel.

- In guild and Company chat, full names from either available roster become clickable when unambiguous. Player links and @mentions show the rank badge and class color. Personal notification preferences still apply.

- Keep new practice rolls out of My rolls. Update both the master looter and participating clients. Clear personal history removes all local rolls for the current character and guild after confirmation. Signed records and Dad KP stay intact.

- Save detected killing blows on characters outside the guild for active guild bounties cached on this account. On a guild character, use `/bt claims` to send the details privately to an online officer running this build. Share the screenshot separately on Discord. Only officer confirmation credits the guild character.
- Cancel pending bounty screenshots on death, resurrection or loading. Only announce a capture when the game reports success.

- Use `/bt vc` or Warband to set a voice preference. Party and raid leaders with five or more players can suggest a Discord voice channel for IC or OOC play. Join in Discord. Text-only players can skip invitations.

- Open Warband from the roster or type `/bt warband` to share your availability with the Company, filter by activity and role, and whisper or invite a player. Sharing starts off and ends when you leave the game or reload.

- Rank badges and labels use the new Blacktide colors. In Whisper Messenger, Guild Master, Warchief and Warlord messages have a soft moving highlight. Grunt messages keep their plain background.

- Calling for help after a PvP death is now `/bt sos`. A chat line suggests it once enemy players have killed you three times within five minutes, instead of a window on every death. The window still appears to offer a bounty, and with a controller it keeps an Ask for help button.

- Level, gear, riding, exalted and profession milestones from the Company's other guild appear as a chat line when this client cannot yet confirm the sender's guild. They were dropped before. Banners still need a confirmed sender.

- Guild Records (`/bt records`): running totals per member with guild and Company sums for fish caught, herbs, ore, leather, Black Lotus, Arcane Crystals and items crafted, plus recipes known, each member's biggest catch and the record holder for each weighted fish. A catch or gather counts when it is looted, so selling it later changes nothing. It raises no banners or chat lines. Counting starts with this version.

## 1.3.14-beta5

- The login greeting can appear every six hours per character. A new guild message can still appear sooner.
- The Workshop checks known primary profession slots during synchronization and skips linked profession windows when the client identifies them.
- Spoils of War adds a live raid log for eligible team leaders. Review rolls, winners and confirmed Dad KP spending, then export the raid to Discord or CSV from the log.

- Phase II declarations use hold and release on X. The raid leader sees a highlighted row and a count for pending approvals.
- Practice puts Linen Cloth on every wishlist. Newly approved Phase II practice raiders start with 20 pretend points. Personal dice show the contested wishlist total with the roll and bonus underneath.

- Spoils of War checks team permissions before a quick raid starts and keeps the raid open if saving fails. The declaration board shows the team and how many raiders answered.
- Master Loot opens beside the game's loot window when available. Select a raider to record a choice from chat before rolling. Unanswered choices stay pending. The standings show the priority and Dad KP bonus used for the roll.
- Practice simulates delivery by default. More > Deliver Real Item requires confirmation and keeps Dad KP in practice. Before delivery, review manual Need and Greed choices without rerolling. Rolling without Dad KP in a raid asks for confirmation.

- Spoils of War: no more Administration window. Its actions sit right under their section in the column: Add Raiders from Guilds of WoW under Dad KP, the raid planner under Teams, Export Raid under Raid History. (The window stays only for the GM-signed mode.)
- Musters counts the answers given on the Guilds of WoW website or in Discord too ("Going 5 (3 from Guilds of WoW / Discord)"): an officer's or Stone Guard's Guilds of WoW addon reads them and shares only yes / maybe / no with the guild.
- Spoils of War is no longer marked BETA (the Game Pit still is).
- Buttons: the pointed red call-to-action buttons (Spoils of War, Administration, Game Pit) are ordinary buttons again, to match the rest of the interface.
- Ranks have their own icons and new, more visible colours, the same in both guilds: in the roster beside the rank's name, and on nameplates beside our guilds' names (shown in the colour of the player's rank there).
- Spoils of War, Teams: a team from Guilds of WoW shows its leaders as its description names them ("led by Tyjin Gravespeaker and Hux Blackhorn"): the Iron Lord and an Iron Hand, only if they are members of that team and hold Iron Lord or a higher rank in the game. Display only.
- Spoils of War, Teams: officers can set a team's Iron Lord and Iron Hand (Set Leader..., under Teams), from the members of Iron Lord or a higher rank. It is shared with the guild, takes the place of Guilds of WoW's description, and gives that leader the Iron Lord's tools (Dad KP) for their own team only, while the game still shows them as Iron Lord or higher. The Iron Lord rank alone no longer gives those tools: a team's leader needs an officer's confirmation (officers keep every team). Clearing it goes back to the description.
- Spoils of War, Teams: a leader Guilds of WoW names is "waiting for an officer" until one approves or rejects them (Set Leader... lists the requests; officers are told). An officer named there needs no approval. While waiting, the leader can run their team's raids: the Dad KP stays pending on their own addon, the raid is told so, and it is saved when an officer approves the leader (dropped if rejected).
- Whisper Messenger: the author's rank icon right after their name.
- Chat: naming a rank (@Warsworn, or just Warsworn written as the game writes it) shows its icon and colour. Only @ still calls that rank.
- Company Intelligence for Stone Guards too (view only): their guild's activity by hour, as their own addon gathered it; only officers sync it from other clients.
- Credits: the date next to the version is now the day the release was published (set automatically when it is packaged).
- War Council for Stone Guards (view only): Blacktide's and The Tide Rises' Stone Guards see War Council, but the addon's officer actions are greyed and say "You don't have the rank needed to do this." What the game itself lets their rank do still works (rank changes, the message of the day...). Officer data shared only between officers (blacklist, bank log of the other guild, Company tools) stays with the officers, and nobody else's addon takes a Stone Guard's word as an officer's.

- Spoils of War follows the guide in the quick raid (Master Loot): each raider declares their Main Spec and, in Phase II, whether to activate their Dad KP, from the roll window (locked at their first roll); whoever runs the raid sets it for a raider without Blacktide (Master Loot > More > Raiders). One Dad KP raid per team a night (a second start within 12 hours doesn't count the attendance twice). Guests and members on an alt roll after the team, without Dad KP, and a member on a confirmed alt earns the attendance on their main. Standby (Phase II): the raider asks with /bt standby and whoever runs the raid approves it. Team change: after a move, stay 4 raid weeks (an officer can make an exception).

- Spoils of War practice: /bt spoils practice (or practice 2 for Phase II) runs the whole quick raid with the guildmates of your raid group on a made-up team, from Master Loot as usual; nothing is saved or sent to the guild's Dad KP (/bt spoils practice off ends it). Anyone can practice, in a raid or in a party (a dungeon: it starts on entering one, like a raid does for real).

- Roster: no more Filters menu. A Rank list joins the filters (each rank with its icon; Warchief includes the GM), and Player, Level and Rank sort the list (click the header; again to reverse). On a controller, Y sorts.

- Spoils of War: the team card shows the Iron Lord and their Iron Hand on their own lines, raid roles as icons (also in the list), how many members a team has before anyone has Dad KP (from Guilds of WoW), and, on your own team, since when you are a member; Ask to change is greyed for your first 4 raid weeks. No more Ask to join (teams are joined on Guilds of WoW). The list shows 13 rows.

- Bounty Board: a new bounty's chat line shows the wanted player in their class colour, and the banner and the chat line say where they were last seen.

- Settings > Alerts: Alert sound channel. The alert and mention sounds can play on Master (default), Effects, Music, Ambience or Dialog, so each follows that volume slider in the game's sound options (a sample plays when you change it).

- Chat channels: Blacktide's hidden channels no longer take /1 from General. They join after the game's own channels. The Company channel is put back in the main chat window when it isn't there (it hears nothing otherwise).

- Spoils of War, Dad KP: the line above the list is a status in parts (Status: Phase 1 of 2 · Raids 3 of 8 · Changes 12 · Kept by Officers), with a tooltip explaining each one; the history button says where it goes (Change history / Balances); the demo raid button is gone from Dad KP (/bt spoils demo still opens it). Another team's note no longer gets cut off.

- Spoils of War: Teams are cards (crest, name, Iron Lord, Iron Hand, members, your team). A teammate in My team opens a menu: their wishlist (from Guilds of WoW or what they shared), their Dad KP history, an adjustment.
- Musters: a Guilds of WoW event passed on to the guild shows once however many ways it arrived (imports by different people, an officer's copy, the game calendar): the same name within an hour is one event; the calendar's copy reads without GoW's key ("Yule Tidings", not "Yule Tidings-GoW717650").

- Workshop: Poisons (a rogue skill, not a profession) is no longer listed among the professions.

- Musters: when an event arrived several ways, the copy kept is the one with the most answers (the Guilds of WoW one carries the web's), and answers given only on the other copy still count, once per character (an answer on the shown copy comes first; nothing saved is changed). Long lines in an event's detail wrap inside the window.

- Musters counts players, not characters: an answer given with a confirmed alt counts as its main, once (the main's own answer first). Hovering the counts lists who answered; an alt shows with * and "alt of …".

- Musters, for whoever organizes events in Guilds of WoW: a chat line when some of your GoW events are not in the game calendar yet (answers given in Blacktide stay there: add them from GoW), and one when your GoW events have answers but the game calendar has not been opened this session; once a session each. A new button, Open the calendar (update GoW) (R3 on a controller), opens the game calendar with a real click, so GoW reads the new answers and sends them to the web and Discord.

- Musters: an event in your game calendar always shows as the calendar's (its answers, its organizer), never as a copy someone saved of it with the same id.

- Spoils of War: a teammate's Wishlist opens their raider card in the same window (Back or B returns to the list). Across the top: portrait (their face when in your group or targeted, else their race, else their class), name, level and class, team, spec, the rank's large icon, item level, Dad KP as a donut, main and off roles, attunements. The portrait is their race in 3D wearing their gear when the client can draw it (X or a click shows the whole body, turned with the stick or a drag). The Dad KP donut is thicker everywhere. Below: the gear they wear (as their Blacktide shared it) and their wishlist, with item tooltips. The shared gear now carries race and sex for the portrait.
- Musters: the Open the calendar button now opens it with the mouse too (a click ran it twice and closed it again).

- Dad KP raid: starts on entering a raid instance as its master looter (or with the first item, as before). The raiders are told to declare their Main Spec and Dad KP (/bt declare, or the roll window). The Company's other guild counts too: a confirmed alt earns attendance on its main; anyone else without a character in this guild is listed for the raid's runner (Master Loot > More > Raiders) to add to the team with their own Dad KP, announced in raid chat, or leave as a guest. Practice raids use the team Raid Team Argenthum, led by whoever started the practice.

- Dad KP raid declaration: when the raid's Dad KP starts, each raider of the team here gets a window: their role comes marked from the roster (confirm it or pick another) and, in Phase II, Dad KP is switched on by dragging the switch all the way to Yes (a controller: X fills it). Once confirmed it stands. A fight hides the window until it ends. /bt declare: for whoever runs the raid, a board like a ready check (each raider's role, a warning when it isn't the roster's, Dad KP yes / no / waiting; ask again; set or change one, noted in the raid's summary and said in raid chat); for a raider, their own window.

- Blacklist: only the Company's guilds. A quick exit from another guild an officer's other character belongs to is never kept (and old ones no longer show), nor one the guild log gave without a name. The top row's buttons have room for their labels.
- Company chat: an officer of either guild online keeps it going (before, only an officer of your own guild did).

- Members can reconnect to Company chat after a channel change with help from an authorized officer of the linked guild.

- Dad KP and Master Loot now recognize guildmates when WoW Forever returns a surname in the realm field. Use `/bt spoils why` to check team detection.

## 1.3.14-beta4

- Bounty Board: no more witnesses (credit: CyberM00 for the officer confirmation). Up to 50g, the hunter's own addon confirms the kill from the killing blow it detected. Over 50g only an officer confirms it (never the hunter or their linked characters): open the bounty and press 'Confirm Kill...' (a new button), and the hunter is told to send the officer the screenshot taken at the kill. Every hunter is told where that screenshot was saved, to share it (in Discord, for example). If in doubt, an officer or the poster can still reopen a claimed bounty and ask for the screenshot. Kills an earlier version verified stay verified; while a guildmate still runs an older version, their addon may show a kill differently until they update.
- Blacklist: someone back in the guild is announced once per return - not again at every login - in a single chat line; a quick exit coming back is a chat line only (no banner or sound), a blacklisted player still gets the banner. The line says where to keep watching, blacklist or clear them (/bt blacklist).

## 1.3.14-beta3

(1.3.14-beta1 and -beta2 were never published: everything since 1.3.13 is here.)

- Spoils of War raid roles are the classic four: Tank, Healer, DPS and Hybrid (no more melee / ranged or two-role icons; older picks show as DPS or Hybrid).
- Call for help: the map pin is the game's own Map Pin link (no error when the map closes), and the banner's title reads CALL FOR HELP again instead of "Commands:".
- Commands are English only: the Spanish aliases (ejemplo, pantallas, franja, dados, racha, listanegra) are gone; use example, screens, band, dice, streak, blacklist.
- Handbook: a Spoils of War section - for raid leaders (Iron Lords and officers): the first setup, running a raid with Dad KP, giving or taking points, sharing a raid; for everyone: how Dad KP work, how to roll, and how to try it with the example. Each answer has buttons that do it.
- Spoils of War: Export Raid (Administration, `/bt spoils export`, and right after End Raid & Save Dad KP) gives the raid as saved - attendance, the bosses killed (with their time and wipes), items with the Dad KP they cost, every roll - as text ready for Discord or as CSV for a spreadsheet. In the example mode it shows a made-up raid, to see what it looks like.
- Master Loot: each step is announced in raid chat by default, so raiders without Blacktide can follow and /roll; Settings > Dice has both options (the announcement, and the window opening with the loot).
- Master Loot runs the raid's Dad KP: the first item starts it for the team most of the raid is on (no Guilds of WoW event needed); the team's members in the raid count as present, including whoever joins later; guests roll without Dad KP; a raider who doesn't answer passes. The Total column follows the Dad KP rules, and More > End Raid & Save Dad KP saves attendance and items for the guild.
- First epic and legendary banners: the chat line adds the item itself, a link to click and see it (also for the Company's other guild); the banner keeps it in words.
- Call for help: the window is wider, so the place and the buttons read whole; the call marks where you died (not where you pressed the button, even after releasing); and the chat line brings a clickable Map pin that opens the world map there.
- Spoils of War, Administration > Dad KP: click a raider to give or take Dad KP (5, 10 or 20) with a reason (bonus, correction, penalty, standby or other). The raider's history shows the adjustment, why and who made it; points never go below 0 or above the phase's cap.
- Company chat in Whisper Messenger: a search box at the top shows only the messages with those words (or that author), and the saved chat keeps 400 messages instead of 200.
- Master Loot: the master looter's window opens by itself when the loot window has something to roll; in Spoils of War's example mode, Master Loot shows both windows (the master looter's and a raider's) on a made-up round, step by step.
- Spoils of War: the team roster shows who is attuned to the raids that need it (Onyxia's Lair, and the last three bosses of The Barrow Deeps): green attuned, red not, and for The Barrow Deeps your standing with The Watchers until the Brooch of the Wardens is made. Nothing shows until that player's addon has said.
- Spoils of War: the menu is grouped into My raid, Raid session and Administration, with the active raid's wishlist for your group.
- Spoils of War: the header no longer cuts the raid roles or the team request note, and the history arrow shows correctly.
- Spoils of War: no test team any more - the teams come from Guilds of WoW only.
- Company chat for guildmates without the addon, profession links: a recipe or spell linked in the other guild's chat is now written into guild chat as a link when the game provides one for it. Before, that copy always showed it as plain text, so the same recipe was a link for some readers and not for others. A link to a whole profession (it names a player) stays plain text.
- Company chat for guildmates without the addon, profession links: that copy carries a recipe or spell link only once every guildmate with the addon has a version that handles those links (1.3.14-beta3 or later) and your addon has heard from at least one of them, because an older version would show the copy beside the line it already showed; until then it names the recipe as before. If the game server does not deliver that copy within 5 seconds, it is written once more with the recipe as its name. A line another member already wrote for those guildmates is not written twice, whether that copy had the link or the name.
- Fixed the bug report link (`/bt bug`) that GitHub could refuse to open: a long report, or one with game color codes or a broken character in it, made a link that was too long or not valid. The link is now plain text and always short enough; when part of a long report is left out, the newest errors and the start of your description are kept and the window says so. Names are still replaced before anything is written.
- Fixed bounties on a name typed in the wrong case: "grimgor", "GRIMGOR" or "GrimGor" is now posted on Grimgor (and on the spelling of a player your addon has seen), with accented letters included. Before, that bounty never matched the player, so it gave no sighting, no warning and no claim.
- Bounty Board: after your own kill on a bounty, a chat line tells you who can still confirm it: a witness (a guildmate with the addon who saw the kill), the poster or an officer; for another guild's bounty, a witness only. The line and the bounty's status never name you for your own kill. It follows 'Bounty banners (new / claimed)' and is skipped when a witness confirms within 8 seconds.
- Spoils of War: the raid teams from Guilds of WoW load on Forever. Blacktide now reads them the way Guilds of WoW does (by ruleset, not by the in-game realm), with their members, and the guild leader or any Iron Lord shares them with the Company by themselves.
- The 'new version' notice waits for two guildmates reporting a newer stable version, so one tester's build no longer alerts the whole guild (thanks CyberM00).

## 1.3.13

- **Game Pit (beta):** five table games for the whole Company - Death Roll, High / Low, Tic-tac-toe, Bluff (a two-player card game of bluffing and raises, to 10, 15 or 30 points) and Dead Man's Hand (a Blackjack with the four roles as suits). One game or a series (first to 2, 3 or 4), stakes in silver or gold (only written down), Try it against a practice dummy, a log of the game, a turn clock, the series and points along the top, and a controller cursor throughout.
- Game Pit dice: Death Roll rolls one die a digit (the first one shrinks with the range, a coin for 0-1; 1000 is 0 0 0 and a golden 1), the dice that don't count burst, the rest close up; High / Low rolls Spoils of War's five d20s, poor to epic. Dice in the roller's class colour, sounds of their own, and a low toll that climbs as Death Roll nears 1.
- Bluff: the four rare cards (1 of Swords LEGEND, 1 of Shields EPIC, 7 of Swords SUPERIOR, 7 of Shields RARE), then by number; Swords beat Shields. The hand's cards stay on the table, darken once decided, and go back to the deck before the next deal.
- Spoils of War (beta): Dad KP shows your team's roster with Dad KP and wishlist counts; teams come from Guilds of WoW, no signed list needed; the wishlist reads your own Guilds of WoW list (Forever names and rulesets) with item, slot, boss, raid and GoW Tag; item level and equipped gear for each team member, with missing enchants; Administration moved here for officers and Iron Lords.
- Guilds of WoW: members share their own wishlist and officers their teams with the Company automatically; `/bt gow` shows what was received and under which name.
- Grunt's rank label takes the game's NPC speech colour.
- The Company channel is paced (one message every 1.2 s) and waits when the game asks to slow down, so the chat no longer fills with 'The number of messages that can be sent is limited'.
- Fixed a blocked action when Boss Kills or Kill Streaks registered the combat log on clients that forbid it.

- Bounty Board sections, as War Council and Spoils of War: a sidebar with Bounties, Rivals, News, Grudges, Slayers, You, Unpaid and (officers) Audit; Rivals and its pages open inside the board, no longer in a window of their own. A darker, Blacktide board behind the scrolls; Active, Closed and All side by side with a search box (name, guild or poster); the wanted poster shows the bounty, how often we killed them, how often they killed one of us and when they were last seen.

- Rivals, laid out like Grudgekeeper: the enemy guilds in a column on the left; the one you pick on the right, drawn as two banners - Blacktide's and theirs, each from its tabard - with the score between, their players and the bounty button. An enemy guild's tabard is read from any player of theirs the game shows a guildmate, and shared with the guild (cosmetic only); until then it flies its faction's banner.

- Rivals has Grudgekeeper's other pages: News (the Company's latest kills and deaths), Grudges (your own enemies: who killed you, whom you killed) and You (your rank, kills, deaths, bounties, best streak and nemesis).

- Rivals no longer needs witnesses: every kill and death a member's addon reports counts, and every kill scores on the Slayers board. Officers still have the Audit to void a member's reports. (Bounty payments keep their own kill check.)

- Campfire: a bar along the top moves between its sections (Campfire, Bounty Board, Voyages, Top Donors, Game Pit) without going back to the cards; on a controller, LT and RT do the same and stop at the ends.

- Bounty Board and Rivals with a controller: the D-pad moves between the sidebar, the guilds and their players; Y changes the period and X starts a bounty on their worst player.

- Bounties: 'Let an officer decide' is gone; every bounty names its reward. Only an officer whose rank can take gold out of the guild bank can make the bank pay.

- Call for help: when an enemy player kills you in the open world, a small window offers Ask for help. Your guild and the rest of the Company get a banner with where you fell and who killed you, and a skull marks the spot on the world map and minimap for 5 minutes. Nothing is sent until you press it, at most once a minute. Settings > Guild alerts can turn other members' calls off.

- Auto bounty now counts PvP deaths in the same zone (3 within 15 minutes by default), whoever the killers. The death window then offers Create bounty on the player who killed you most there, instead of opening the WANTED poster on its own.

- Faction and PvP rank badges on the nameplates of PvP-flagged players, using the game's own art: beside the health bar, or right after the name when the game shows names only. A badge alone sits in the middle. Settings > Nameplates chooses whose plates (everyone, the enemy faction only, or off) and which badges (faction and rank, faction only, rank only), with a preview. In battlegrounds the bar's border takes the faction colour.

- The welcome banner shows once a day per character: a reconnect or /reload before 6 am shows only a guild message that changed since.

- The guild logo in chat now starts at the one-line shield; speech bubbles keep the large logo. Saves still on the old default (huge) move to the shield once.

- Workshop: recipes show in the colour of the item they make (common, uncommon, rare, epic...), in the lists and the recipe window. Enchants keep the list's colour.

- Guild map: guildmates confirmed on your layer show in their class colour; the others at 80% of it. A guildmate counts as on your layer for 10 minutes after the game shows them to you (their nameplate, your target or mouseover) in the zone you are in; a zone change starts over. The game doesn't tell addons the layer, so nothing else can confirm it, and nothing about it is sent.

- The Credits picture comes alive: sparks rise from the campfire, magic leaves drift from the druid's staff, lightning flickers about the shaman's hammer, a wicked black and dark red aura with a soft holy flicker wraps the paladin's hands, light glints on his armour, the orc warrior's axe heats red, sheds embers and catches the light, the priest's staff shines, the warlocks' demons smoulder in fel smoke with motes circling them and burning eyes, and the lantern flickers. It only runs while Credits is open.

- Spoils of War buttons take the guild website's look: a pointed plate with a dark red rim and rivets, crimson when hovered or selected, the label in spaced capitals.

- Rival guilds show a crest over their players' names, friendly or enemy, the way ours shows the Kraken: their own tabard emblem from the game on a disc of their colour, or a picture of our own where we have one. Rivals are D Y N A S T Y and the guild our officers mark in Rivals. Other enemies' nameplates are unchanged.

- Fixed a blocked action when the welcome banner or a guild editor requested the message of the day. The greeting still appears if the game has no message to show.

- Tied players reroll with `/roll 100` without a Dad KP bonus. Only the final winner can be charged, once the officer confirms delivery.

- Members can check Dad KP and local Raid Progress in Spoils of War. Officers can copy a verified points list for members to read until reload, open raid sessions directly and close rounds where everyone passed.
- Officers can preview tab names directly in War Council. The preview stays on the current client until reload.

- A killing blow detected by the hunter’s addon lets guildmates pay a bounty before the kill is confirmed. The board distinguishes detected and confirmed kills. A detection alone never adds leaderboard points or locks a payer out of the board.

- Fixed profession alerts that could repeat an old milestone when a guildmate logged in or refreshed the Workshop.

- Open the Game Pit at the Campfire or type `/bt truco` to practise Argentine Truco against a Horde veteran. Play to 15 without flor, using the mouse or controller. The match stays on your client until reload or logout.
- Guild and Company chat now highlight your full name or unique first name without @. Chat settings let you turn off plain-name matching or the five-second mention notice independently.
- Mention a player by full name, unique first name or unique surname across available Company rosters. Known roleplay names work too. Whisper Messenger counts unread mentions of your name or rank. Try a private preview with `/bt mention` or `/bt mention rank`.
- Settings can hide chat logos, speech bubble logos, nameplate crests and minimap effects. Banner messages stay in chat and verified officer announcements remain on screen.
- The third radial menu page offers D-pad shortcuts for Blacktide and Whisper Messenger outside combat.
- Animated rolls now support combat and `/roll 160`. Spoils of War still requires a standard 1–100 roll before bonuses.
- Company chat, quest links: a quest linked in the other guild's chat is now a link you can click, in the chat window and in the Messenger. It shows the quest's own title when your game knows it and "Quest #1234" until then (the sender's wording is never shown). Before, a quest your game had not loaded became plain text.
- Company chat for guildmates without the addon: the copy written into guild chat keeps more of its links. Quest links are sent as links when the game provides one; an item the game is still loading is waited for (up to 3 seconds) instead of being written as "[#1234]"; and when a line is too long for all of its links, the ones that fit stay links instead of the whole line becoming plain text. Only links the game itself generates are ever sent.
- Settings has a search box above its sections: type a word or two and both lists narrow to the settings that match, in every section at once, with the number found beside each section. It looks at a setting's name, its section and its current value, ignores capitals and accents, and accepts Lua patterns (`name.*plate`). Escape or the x clears it.
- Company milestones as banners: when a member of the other guild of the Company reaches a level milestone, equips their first epic or legendary, learns to ride or reaches Exalted, you now get the banner, with their guild's name under the text, where 1.3.12 showed one chat line. Settings > Alert display > 'Milestones from the other guilds of the Company' chooses Banner, Chat line or Off; each kind's own switch still applies. Level milestones of members without the addon cross too, passed on by their guild's chat relay. Still only from a verified member of the other guild, once per member and milestone; at most four banners from the whole guild in ten minutes (the rest stay chat lines), never in place of one of your own guild's banners, and a passed-on level is a banner only for a name on that guild's roster.

## 1.3.12

- Clearer wording everywhere: about 250 texts rewritten in all four languages to read like the game's own UI (short, say what happens, who it affects and what to do), with a single glossary: Company approval, officer list, relayed chat, Dad KP. Confirmations before irreversible actions (deleting a rank rule, clearing the rank queue, removing unchecked musters, voiding Rivals reports); the "message shortened" notice is no longer shown to players as a red error. New writing guide in docs/WRITING-STYLE.md for anyone adding text (credit: Koffin Karl).

- Guild banners show for everyone at about the same time: banner messages are sent ahead of officers' bulk syncs, and a banner showing while others wait plays for half its time (never under about 3 seconds; officer announcements always in full) (credit: Koffin Karl, #44).

- Settings > Credits has its own page: the creators' picture fading into one box with everyone who made the addon, by heading (Creator and Lead; UI, Security and Systems Development; Direction and Testing), now including Tyjin Gravespeaker, Thraxus Bloodrayne and Hux Blackhorn; one thanks to the officers and to the BigBillyGames community; the addon's version, date and repository at the bottom right. Plain text: the controller no longer steps through it. The Settings sections list also had room for only 9 of its 10 sections, which hid Credits.

- Combat: Blacktide no longer gets in the way of a fight. Every open Blacktide window (and menu) is hidden when combat starts, so the screen and the controller are free, and the windows come back as they were when it ends. A window opened during a fight opens when it ends. One chat line says so.

- Workshop keeps its list: crafters were erased whenever you logged in on a character of the Company's other guild (the saved data is shared by the account). Each crafter is now kept with their guild and forgotten only when that guild's roster no longer has them; their recipes update when they come back online. The Workshop also lists the Company's other guild, tagged: asked on the Company channel when the Workshop opens (at most every 10 minutes) and on Refresh, answered by whisper, taken only from members on the roster its officers shared.

- Company milestones in chat: a member's level milestone, riding and Exalted now reach the other guild of the Company as one chat line tagged with their guild (no full-screen banner). Only from a verified member of the other guild on the Company channel; once per member and milestone; each kind follows its own Settings > Guild alerts switch.

- Company chat status: the status strip (War Council, and for everyone in Settings and the Whisper Messenger panel) names the guildmate relaying and bridging Company chat, and `/bt bridge` names the same players the add-on actually chose, or says when the relay policy has paused them (credit: Hack Hellfury, #45).

- Company relay defaults to 24 hours through authorized local officers after policy discovery; explicit policies take precedence. Add verified officer presence on the current channel and redacted `/bt chat status` / bug-report diagnostics.

- Ledger LS2: cooperative SHA-256 and reconciliation worker, exact per-period hash reuse, bounded jobs and authorization rechecks; avoid script timeout on large bank histories without changing wire fingerprints.

- Riding milestones: silently record passive spellbook and skill refreshes, including late discovery of existing Warlock/Paladin riding; announce only explicit Riding training or skill milestone events. Deduplicate basic and epic milestones.

- Retire in-addon guild recruitment: applications now go through the official Discord. Remove request popup, officer queue, notices and obsolete wire messages. Existing guild/party tools remain unchanged.

- Profession milestones: repair skill-up capture, unify local detection by profession ID, include gathering and secondary professions, localized category titles, and verified Company-wide announcements. Fix the same capture bug for Exalted reputation.

- Priority maintenance banner: dark backing, red ATTENTION heading, yellow localized update text, login priority and Settings preview. Stable peer versions are hints; ordinary guildmates trigger generic notices, and only roster-confirmed officers may supply the explicitly reported version. No remote link or arbitrary text.

## 1.3.11

- Company cross-chat reliability: compressed authenticated BST transfers, missing-fragment recovery, prioritized chat and recent-message repair. Update all Company clients for full benefit; compact-only chat remains opt-in.
- BST live diagnostics are off by default for new installations; existing personal preferences are preserved. Enable from Settings > Chat or `/bt bst live`.
- Spoils of War and Deeds remain experimental; automatic signed experimental synchronization stays disabled. The isolated Spoils demo does not use real raid data.

- Spoils of War: read-only GoW Teams/Wishlist adapter, local Crew Planner with signed-Crew fallback, manual roles and attendance intentions, 10/20/40 slots in groups of five, scoped Musters event selection and CSV export. No automatic membership, accounting or external writes.

- Spoils of War: isolated local demo via /bt spoils demo or the Spoils panel, fake groups of 5/10/20/40, both phases, random or scripted rolls, dice preview, confirmed simulated loot and attendance settlement. No signed journal, game rolls, loot or network actions.

- Spoils of War (experimental): provisional recurring full-balance Dad KP bonus, deduct up to 20 on each confirmed contested activated wishlist win, and keep historical journal rules via an explicit signed B|2 transition.

- Compact signed journals and lore use their own existing policy-bound routes. Chat manifests stop repeating after three advertisements.

- Company chat: prioritize live traffic, repair missing recent messages, add compact chat frames with mixed-version default and explicit updated-client mode, and provide `/bt network` diagnostics.
- Shared communications: retry explicit API failures, negotiate compact whispers and prefer compact BST offers.

- BST transport: versioned compact signed-document transfers, bounded private LibDeflate, selective fragment repair, legacy fallback, and send diagnostics. No changes to signature authority.
- Development: isolate Network factory locals from the Lua 5.1 local-variable limit.

- Add local BST live diagnostics, four optional Chat settings, /bt bst live toggle, and bounded guild-local installation acknowledgments.
- Separate actual relay-policy readiness from channel readiness using CR2 heartbeats; elect only policy-ready peers on the updated protocol.

- Default to a compact clickable [ bridged ] chat marker, with a personal Settings > Chat option to show [ bridged by NAME ]. Applies to the addon chat display and Whisper Messenger panel; native guild relay copies retain their existing deduplication format.

- Add /bt bst distribution for all members: recent diagnostic self-reports of policy, both signed rosters, channel and relay policy; distinguish unknown clients from missing credentials. No reports grant authority.
- Align clickable relay marker regression expectation with the visible sender name.

- Strip the trailing native chat markup `|0` before serialization and display (preserve literal `/0` typed by a player); display the relay name in the clickable provenance marker.
- Permit bounded retries of interrupted public BST transfers and synchronize the MVP QA scenario count.

- Allow every configured Company officer rank to manage local relay policy: Blacktide 0–3 and The Tide Rises 0–2; update all locales and authorization tests.
- Update isolated Security Test Center expected scenario totals for the additional bootstrap regression test.

- Request missing public BST documents directly on the guild channel, report transfer counters with /bt bst sync, and recheck Fleet connectivity after verified imports.
- Request missing relay policy from authorized local officers; automatically restore chat-window channel subscriptions and avoid resetting relay peer state on unchanged guild updates.

- Avoid repeated SHA-256 and parsing of identical verified BST roster documents while retaining live scope, expiry, revision and key checks.
- Index local guild roster names and signed officer membership; preserve immediate rank checks and deny ambiguous identities.
- Coalesce redundant Fleet and officer-capture timers on guild roster updates.

## 1.3.1

- Chat relay policy administration now permits Blacktide ranks 0-2 and The Tide Rises ranks 0-1. Both publishing and receiving enforce the same local guild roster permissions. Update all clients before using the expanded permissions.

## 1.3.0

- Company security trust enabled by default, with offline BST policy signing, separately scoped GM update keys, optional officer delegates, protected leadership identities, and in-game setup and renewal.
- Deeds and Spoils of War remain experimental officer features; automatic experimental synchronization remains disabled.
- Includes the release candidate and beta changes below.

## 1.3.0-rc2 (release candidate)

- Added a Company chat status strip and a guild-master-controlled relay policy. Forever requires explicit confirmation. Older clients can still use their previous relay behavior.
- Hardened legacy cross-guild chat display names and added regression checks for late arrivals and relay expiry.
- Added manual main/alt rank review in the Officer's Handbook with a shortcut to select the alt in Rank & Roster.
- Made Blacktide the default skin and moved Horde selection to slash commands. Added bundled display, heading, and body font fallbacks.
- Added optional local Company chat history in Whisper Messenger across character changes. Retention is capped at 200 verified messages for up to seven days.

## 1.3.0-rc1 (development)

- Company channel recovery (credit: HackHellfury): request credentials on guild membership changes, retry late officer handouts after the cooldown, discard queued recovery traffic after guild or officer changes, and hide extra identity tags on unverified chat. Retain officer-only credential authority; historical proposal archived without adopting member consensus or automatic credential carry.

- Security consolidation (credit: CyberM00): bounded tabard cache, roster-checked generic update notices, bounded guild-only bounty sync with officer-first fallback, and hardened recovery of stored community channel credentials and late login requests. Historical contribution documents are archived under docs/ for reference only.

- War Council is hidden from non-officers in all skins; the remaining tabs reflow, including controller navigation, when officer permissions change (adapted from HackHellfury's PR #30).

- Modular local skin registry: Blacktide (website contribution, commit 7b40615) and Horde (original immersive UI), with independent fonts, dynamic guild color policies, banners, heatmaps and card animation. Both retain the original artwork and gamepad navigation.

- The addon now looks like the guild website: near-black windows with fine edges, bone headings and text, blood red as the one accent (officers may set it to the guild colour in Warchief's Tent), the Cinzel and EB Garamond fonts (Settings: Fonts, to keep the game's), and chat messages in the same colours. Available as the default Blacktide skin; the original immersive UI is available as Horde. Settings → Skin, then /reload.

- War Council: eight original Blacktide illustrations, floating artwork, room for localized card titles and live summaries, clearer controller selection and separate notification badges.

- The Campfire: original dynamically tinted Bounty Board, Musters and Top Donors artwork; five additional Base/Fill icon pairs reserved for future features.

## 1.3.0-beta5 (development beta)

- Includes the reworked UI and its existing feature improvements.
- Gamepad compatibility: native focus visuals are left untouched, with no Blacktide bindings while controller navigation is inactive.
- Escape compatibility: removed reassignments of Blizzard’s shared popup global in the bounty and development login dialogs.
- UI testing refinements: textured Guild Ledger bars, clearer rank labels, filtered Workshop recipe previews, banner reset, and clearer recruitment and calendar status.
- Security and Company architecture restructuring in preparation for the MVP; existing production credentials are unchanged. The new trust framework is not yet activated.
- Prepared Company trust renewal, scoped officer administration and an offline desktop Security Console.
- Added a guided first-time officer setup for Company trust, available from the War Council.
- Expanded regression coverage and an isolated, local-only development test center (not included in the standard addon package).
- Development-only, opt-in two-client synthetic communication probe and Company Simulation window; no production traffic or credentials.

- The addon now speaks as the guild does: Roster, War Council, Settings, The Campfire, the Company, War Horn, Warchief's Tent, The Coffers, Guild Ledger, Grunt's Guide, Rank & Roster and Musters. Commands: `/bt chat [new]`, `/bt members`, `/bt musters [gow]`, `/bt logo`; the previous naval commands and external alliance interface are retired. Existing data and channel identifiers are preserved.

- Prepared for additional explicitly configured linked guilds: Blacktide retains officer ranks 0–3; all other linked guilds use 0–2. No new guild has been activated.

- **Company** is the shared Blacktide organization, matching the roleplay terminology of the official website. Guild remains the individual in-game guild; Clans is reserved for future internal RP groups.

## 1.3.0-beta4 (beta)
- **Our own bounty payments.** Anyone can add gold to a bounty (Bounty Board > a bounty > Gold... > Add gold; at most 20 backers, 10000 gold each; your share can come out while it is open). Once a kill is VERIFIED (a witness, the poster or an officer - never before), the poster owes the reward and each backer their share to the hunter; a guild-bank reward is the officers' to pay, never a member's debt. At a mailbox, Gold... > Fill in a mail writes the name and the gold; sending it marks your part paid, and the hunter's addon marks it received when the gold is taken from the mail (the hunter can also say it came or didn't).
- **Pay, or you can't post:** owing for more than 3 days, with no word of paying and nothing received, you can't post or back a bounty, and the guild's addons refuse a new one from you, until you pay or an officer settles it.
- **Unpaid** (Rivals > Unpaid, `/bt unpaid`): who owes bounty gold for more than 3 days, built from those debts only - nobody adds names by hand. Officers settle a debt there (paid outside the mail, forgiven).
- **Hunters** (Rivals > Hunters, `/bt hunters`): the Fleet's leaderboard. A witnessed kill is worth 3 points, a verified bounty collected 5; kills nobody witnessed are listed but score nothing, voided events don't count. Hover a hunter for their profile: kills and how many witnessed, deaths, bounties and gold, best streak, nemesis, last fight.
- **Officer's Handbook: Guilds of WoW events missing from the game calendar.** An event made on the Guilds of WoW website reaches members only once an event manager adds it to the in-game calendar from /gow, and Guilds of WoW's own reminder can be turned off for good ("Don't ask again"). On an officer with Guilds of WoW and its desktop app, Blacktide compares the events Guilds of WoW says they can add with the game calendar: the missing ones show under "To do now" and once in chat at login; `/bt voyages calendar` lists them and opens Guilds of WoW on its Events tab. Read only: Blacktide never creates or changes a calendar event.
- **Voyages: any member with Guilds of WoW can import its events**, not only officers. A member's import shows as "not checked by an officer yet" (who imported it is named) until an officer confirms it (it becomes an officer's voyage) or removes it for the whole guild. Such an event never replaces an officer's voyage, never brings back one an officer removed, gives no reminder banner, and is capped (25 per member, 30 in all, Guilds of WoW's events only).
- **Bounty notices on the minimap:** the Blacktide button counts the bounties you haven't read (new ones, claimed ones); click to read the newest, Shift-click to mark all read, its tooltip lists them; it glows red a while when a wanted player is near.
- **New bounties in guild chat** for guildmates without the addon (no banner for them): one member with the addon says '[Bounty] Name - 50g - posted by X: reason', and a kill once it was witnessed. Your guild's own bounties only, at most 6 lines in 10 minutes; addon users don't see them.
- **Whisper Messenger:** a 'Fleet' panel in its window with both ships' chat, each line under its real author (its own Guild conversation can't be changed). Display only; off in Rigging > Chat.
- **Works with Grudgekeeper** (another kill-order addon, by vebjorn): guildmates' Grudgekeeper kill orders show on our Bounty Board, marked 'Grudgekeeper' and read only (also `/bt grudges`); you don't need Grudgekeeper installed. When you kill an order's target and don't run Grudgekeeper, its users are told you got them, so the poster knows whom to pay (only a kill the game reported, open world, once per order). A Grudgekeeper user's kill on one of our bounties shows as a reported kill waiting for a witness, the poster or an officer - it never closes the bounty by itself. Guild channel only; nothing of ours is sent but that one message. **Off by default** (the guild's bounties are Blacktide's own); Rigging > Bounty board turns it on.
- **Rivals** (Bounty Board > Rivals, or `/bt rivals`): the enemy guilds that fought the Fleet - how often they killed one of us, how often we killed them, their worst player and the last fight; officers can mark one guild as our rival (first in the list for the whole guild). Click a guild for its players, the score and the latest fights, and post a bounty on any of them in one click. Open world only, never instances or battlegrounds. Each member with the addon tells only their own kills and deaths (guild and Fleet), and a login hears what it missed from guildmates online. Hard to inflate: every count shows how many were WITNESSED (a groupmate's own game showed them the kill, or a guildmate nearby saw one of us die; a linked alt is no witness), "witnessed only" counts only those, bounties use witnessed deaths only, one member's kills of the same enemy count 3 a day, live reports only of the last minutes, at most 12 a member per 10 minutes. Officers get an audit (bursts, farming, few or always the same witness - a reason to look, never proof) and can void a member's events for the whole Fleet, and restore them. Idea from Grudgekeeper (by vebjorn, MIT).
- **Kills and deaths read from the game itself on WoW: Forever:** your (or your pet's) killing blow on a wanted player claims the bounty, a groupmate's kill makes you its witness, and the automatic bounty offer after repeated deaths now names who really killed you (the game's death recap), where it used to guess from who had you targeted. (Credit: Grudgekeeper showed which events Forever opens to addons.)
- **Members without the addon read the whole Fleet.** One guildmate with the addon (the first by name, only while someone without it is online) writes the other ship's guild chat in your guild chat as "[TTR] Name: text" - only lines the addon verified, plus the other ship's signed officers' announcements; plain text, one line a second. Addon users don't see the copy twice (it shows only if they missed the line, e.g. with an out-of-date Fleet channel); a line typed by a person is never hidden; bridged lines never go back to the other ship. Config.lua: `fleetChatBridge`. The Fleet's chat no longer needs the Armada channel to be set.
- **The Fleet channel is replaced when someone leaves.** When a member who ever used the addon leaves Blacktide or The Tide Rises (only the addon ever gets the channel; a character that just moved to the other ship doesn't count), the addon of one officer online (the first by name) makes a new Fleet channel and passes it on: to the guild at once, and to the other ship's officers who are online; the rest get it at their next login or when officers meet. If no officer can do it at that moment, the next officer who logs in does. The officer is told in chat.
- **The two ships no longer end up on different Fleet channels:** a replacement waits until an officer of the other ship is online (the officer's addon says hello and waits for the answer), then both ships get the new channel at once; after a day with nobody of the other ship, it happens anyway. `/bt bridge` says when nothing was heard on the Fleet channel for 10 minutes (the other ship probably holds another channel) and when a replacement is waiting.
- **Members left behind by a replacement catch up.** A member asks for the Fleet channel at login, again whenever an officer of their guild comes online, and every 5 minutes or so while it is not confirmed - not only once. If no officer is online, guildmates who hold a newer channel say so (only that: the channel itself always comes from an officer), and the member is told the shared chat may be out of date - and told again when it is up to date. `/bt fleet` now works for members too: whether an officer confirmed their channel and when (never its name or password), and it asks again right away. Officers also see how many guildmates were heard on the channel. Crew Guide: a new topic ("The Fleet's chat seems quiet or out of date") and a "To do now" line while the channel waits for an officer; the Officer's Handbook explains when the channel is replaced.
- Stricter checks on who may change a bounty, on the guild's channel details, and on what officers send each other (only right after the officers' hello, with limits per officer). A channel revision stored far in the future by an older version is brought back to now.
- Lines from someone the addon cannot confirm yet are marked "(?)" on the Armada channel too (someone heard for the first time), and such a first contact never puts a bounty on the board. A member of the other ship that the game has shown you in the world counts as confirmed. The Crew Guide explains the mark.
- **Bank log: search by item.** The search box now finds entries by the item's name as well as the member's ("linen" lists every deposit and withdrawal of Linen Cloth; set Show to deposits to see only who gave it). "By member" then totals only those entries and keeps the search when opening a member. Items whose names are still loading appear automatically when the game supplies them.
- **Bank log:** an entry passed on by another officer is marked in the row itself ("passed on", or "passed on, unconfirmed" when no officer's addon says it read it from the game); "By member" and Top Donors (officers' view) mark a row when part of it was passed on, and the tooltip says how much.
- **Alt links:** a character's own word is never replaced by a claim passed on by an officer; a passed-on claim takes its guild from your own rosters, and is dropped for a character on neither; limits count claims, not messages; when the list is full, passed-on claims go first.
- **Fleet guilds: officer ranks are fixed** by the Fleet's leadership (Blacktide 0-3, The Tide Rises 0-2); Captain's Cabin shows them and says they can't be changed there.
- Profession banners name the profession in your own language, from the game's id (herbalism, skinning and fishing too); a name the addon doesn't know is not shown.
- Fixed: a newer beta was not recognised as newer than an older beta of the same version.
- The signed officer list can be signed by an officer of either ship of the Fleet who holds the authority key (it took a Blacktide officer); the Armada list still takes Blacktide.
- Fixed: an error when hovering an entry of the bank log (and the guild log).
- Fixed: an error when you died in a fight ("secret boolean", Bounty.lua). WoW: Forever hides some answers about nearby players in combat; the addon now reads them as "unknown" everywhere it looks at a player (target, mouseover, nameplates), and never keeps such a value.
- Fixed: a Blacktide window could not be closed (X or Escape) or moved during a fight (#25). Windows with a promote or invite button were locked by the game in combat; those buttons now leave the window while you fight and come back after.
- Fixed: "You're doing that too fast" over and over, and the Fleet channel not joined: the addon re-joined its channels and moved them between chat windows in bursts (at every guild update). Joining now waits longer after each try that didn't take, chat windows are only touched where needed (at most every 5 seconds), and `/bt bridge` says why the Fleet channel isn't joined (tries, what the game said, how many channels you are in).
- Lines of members without the addon no longer show "(via Name)" by default; Rigging > Chat can show it again (/bt bridge also says who passes them on).
- Fixed: the Fleet and Armada channels could hear nothing: the addon took them out of every chat window, and on WoW: Forever a channel in no chat window gets no addon messages (it worked only for players who ticked the channel in their chat settings). They now stay in the main chat window, their lines hidden as before. Found by our Guild Master.
- Fixed: when an officer of the other ship logged off in the middle of the officers' sync, the chat filled with "No player named ... is currently playing" (one per message still waiting). What waits for someone who went offline is now dropped, and those answers to the addon's own whispers are hidden.
- Fixed: in menus, a question that wraps to several lines ran under the first choice (credit: Josh Reeves, #22).
- Fixed: the Fleet channel passed between the two ships' officers was dropped on arrival, so it crossed only with an officer who has characters on both ships.
- Fixed: after a replacement that one ship missed, the two ships' officers could no longer find each other. The officers' hello now always goes out on the Armada channel as well as the Fleet channel, and when two officers of different ships meet, the one holding the older Fleet channel is sent the newer one (one whisper each way at most in 5 minutes).
- Fixed: two Fleet channels made in the same second never settled. At the same revision the channel whose name sorts first stands; an officer who hears a guildmate officer pass on the other one sends the guild the one that stands, and a member who was offline and holds the other one is answered when they ask. (Needs this version on both sides: an older beta4 keeps its own.)
- Tests: the officers' exchanges (alt links, bank ledger, crew list, Fleet channel) now run in the repository's tests, with and without realm names.

## 1.3.0-beta3 (beta)
*This beta goes beyond the MVP (1.3.0-beta1): the first updates the Fleet's leadership planned for after launch, and the Fleet hardened for more players.*

- **The Fleet's own channel.** Guild chat across the Fleet, alt links and announcements now travel on a channel of the Fleet's own, no longer on the BBG Armada channel that every allied guild shares. Nobody types a password: a Blacktide officer with the addon makes it, and officers pass it on (to the other ship only between officers on the signed list). `/bt fleet` shows it; `/bt fleet new` replaces it. The Officer's Handbook lists it under "To do now" until it exists.
- **Who speaks for the Fleet is checked against your own data:** a member of the other ship is recognised by that ship's roster as its signed officers passed it, never by what a message says. Lines that can't be verified yet show "(?)"; lines passed on by a member show "(via Name)"; the real character name is always shown, a roleplay name only beside it.
- Stricter checks on officer names, and on who may change the Armada channel.
- Members need 1.3.0-beta3 or newer for the Fleet chat.
- **Officers' syncs are paced and complete.** Everything two officers send each other when they meet (the Fleet channel, the other ship's roster, alt links, the bank ledger) goes through one queue at a steady pace, most important first, so none of it is dropped on arrival. Alt links only send what is new since the two officers last met. A roster that arrives incomplete asks for just the missing parts; if it still fails, the Officer's Handbook says so.
- **Bank ledger:** each entry remembers which officer read it from the game (shown in the log's tooltip; "not confirmed" when nobody did); when the history is full, entries passed on by others go first, never the ones you read yourself; tighter limits on what one officer can send. Old entries are compared by month, so officers' ledgers settle instead of re-sending the same weeks.
- Stricter checks on banner texts and on bounty witnesses.
- Guild map: the position sent is rough (1 % of the map).
- **Voyages:** a calendar invite from outside the guild no longer becomes a Voyage banner (guild events, or events made by one of your officers, only). The Guilds of WoW import checks that the real addon is loaded and shows the events for the officer to confirm before they go to the guild.
- Fixed: the Fleet crew list order (online first, then your ship, rank and name); the grey "Search..." hint stuck over text in several windows; other Armada guilds got Blacktide's Kraken map pin; the crew list's Refresh button did nothing for two minutes.
- Big guilds: the other ship's roster now arrives whole for guilds of 700+ members (it was cut off), and asking for missing parts waits until the roster has finished arriving.
- The signed officer list no longer goes on the public lobby channel (the guild, Armada and Fleet channels only).
- Rank Regulations: a rule on the public note warns that members can edit their own public note.
- Repeated requests for professions, gear or recipe materials are limited per player.
- Releases now wait for the owner's approval before they are published.

- **Bank audit by player**: "By member" now adds up a player's main and alts (confirmed links) in one row, "(+N)" beside the name; the tooltip lists the characters, and opening it shows the entries of all of them.
- **Departures** (officers of The Tide Rises): Officer's Muster can list every alt whose main is no longer in Blacktide (filter "Main left Blacktide"); the row gets a red "!" and its tooltip names the main and the day it was last seen there. It is read from Blacktide's roster as YOUR own Blacktide character last saw it in the game - never from a message - so it is as fresh as your last login there. A flag, never an action: nobody is removed, demoted or announced. The Officer's Handbook lists them under "To do now".
- **Alt ranks that follow the main's** (Rank Regulations): a rule with "Same rank as the main" gives an alt the rank of the same NAME as its main's rank in Blacktide (the guilds number their ranks differently). Only a confirmed main still in Blacktide counts; an alt with no confirmed main, or whose main left, is never moved; and the rule never gives an officer rank. Changes are listed under "To change" and applied by an officer, one press each.
- Officer's Handbook: two new topics (departures, ranks by main).

## 1.3.0-beta1 (beta)
- **Officer's Handbook** (Quarterdeck, or `/bt guide`) and **Crew Guide** (Rigging): how to do things, by task, with a search box and buttons that do them. On top, what needs doing now - the officer list to sign, renew or re-sign, characters with no main, a bank not read for a week, the Armada channel not set; the Quarterdeck card glows while something is pending.
- "Fleet" everywhere for Blacktide + The Tide Rises (it was "company"); the crew list shows "Show: Whole Fleet" or each ship by name, ready for more than two ships.
- **The Fleet: Blacktide and The Tide Rises sail as one.** (The Fleet is one crew in several guilds; the BBG Armada is the alliance of different guilds.) Guild chat of either guild is read in both, always (no setting to stop it); officer chat never leaves its guild. Lines of members without the addon cross too, passed on once by one member with the addon. Members are told once that guild chat is shared.
- **Officer announcements reach every ship of the Fleet** as one banner. A banner from another ship shows only when its sender is on the **signed list of Fleet officers** (ranks 0 to 3 in Blacktide, 0 to 2 in The Tide Rises, read from the game's own roster and signed with Blacktide's authority key, like the Armada list). Anyone else's announcement is a plain chat line, without banner or "officer". Leaders: `/bt officers` shows the list and what changed; `/bt officers publish` signs it (log in once with a character of each guild first). Limits apply on both ends.
- **Fleet crew: one list for every ship of the Fleet** (Crew Manifest > "Fleet crew", R3 on the controller, or `/bt crew`). Each player once, their alts folded under the main (A / click to show them). "Online" means online on any character and says which one ("online as Ali"); last seen is the latest of all their characters. Whisper (X) and invite reach whichever character is online. Filter by guild (Left/Right) and online / everyone (Y), search by any character's name. Each player shows as **online**, **offline** (last seen) or **unknown**: the other guild's roster is more than 30 minutes old, so who is online there can't be told; the bottom line says when each guild was last synced. A player online on several characters: choose which one to whisper or invite. The other guild's roster (name, class, level, rank, online, last seen - no zones) travels only between **signed officers** of the two guilds, who pass it on to their own guild's members; members accept it only from officers on their roster. Each sync is numbered and checked: duplicates are ignored, an incomplete or older sync never replaces the list, a complete one replaces it (who left is gone).
- **Main and alt links.** Every character of your game account in Blacktide or The Tide Rises is linked automatically: log in once on each with the addon. Pick your main in Rigging > General > "My characters" or `/bt main` (default: your highest rank in Blacktide). A link counts only when **both** characters say so, each in its own words (nobody can claim to be someone else's alt); there is no way to hide a character. The main is always a character in Blacktide. Lines of the shared guild chat show the main beside an alt's name. Officers pass on the links they heard (only officers: of your guild by the roster, of the other guild by the signed officer list), so players who are seldom online are known too; a link shows whether both characters were heard directly or it came through an officer. Up to 50 characters per account. A link nobody repeated for 400 days is dropped, and the character shows as unlinked again.
- Fixed: on a server that gives no realm name, no character name could be written down at all: no main / alt links, and the signed officer list captured no officers. Characters of your realm are now written by name alone (as the game names them), others as Name-Realm.
- Fixed: names with a space ("Lakynn Timesong") were stored without it, and a character could be written down under its first name only (the game gives only that at first), so main / alt links between such characters never matched. Each character is now one entry, known by its GUID, under its whole name. A guild note with a two-word name is taken whole.
- Fixed: an error in the guild log's tooltip.
- Lists: a real scroll bar - drag its thumb with the mouse, or click the bar to jump there (it was a thin line the mouse couldn't use). The right stick scrolls faster.
- Fleet crew: your own characters in the other guild are listed even before its roster is synced (from your account's own data).
- "My characters" says which character the others are waiting for, and opening it announces the current character right away.
- "My characters" says which character has to log in again: a character announces only the characters its account knew when it logged in, so the one you logged in on first confirms the link on its next login.
- Players without the addon: a guild note with the main's name ("Lakhae" or "Lakhae Sunblight", as the guilds write them) or "alt of Name" shows as an unconfirmed link (marked "?").
- `/bt authority`: the pasted key is never shown (a screenshot can't leak it) and no longer spills over the buttons; a line says how many characters were pasted.
- **Characters with no confirmed main** (officers, The Tide Rises): Quarterdeck > Captain's Cabin, or `/bt alts`. "Remind" prepares a whisper for that player; nothing else happens to the character. Members with the addon are reminded at login on a character with no confirmed main.
- **Verified officer seal:** officer announcements (your guild's officers, and signed officers of the other ships of the Fleet) carry a red wax seal reading "VERIFIED OFFICER" on the crest, pressed in like a stamp a moment after the banner shows. Unverified allied announcements never have it. The test button of the banners shows one.
- `/bt officers publish` now lists what it is about to sign - each guild's officers and when its roster was read on this PC - and asks for confirmation before signing.
- The signed officer list **expires 60 days after it is signed** (Config.lua: `officersValidDays`, 0 = never; the leadership decides). Until a leader signs again, the other guild's announcements are chat lines and the bank ledger pauses between the two guilds; nothing else changes. The Guild Master and rank 1 are told 15 days before (`officersRemindDays`). `/bt officers` shows the date.
- Announcements from other Armada guilds work as in 1.2.2: a chat line, or a banner when your officers ticked "Show their banners" for that guild - now titled as an allied announcement, in grey, and marked "not verified". For the other ships of the Fleet that option shows "always" and can't be switched.
- The receiving limit for announcements follows the sending one (Config.lua `announceLimit`, plus 2 per sender; 10 per guild).
- **One bank ledger for the officers, both banks.** Officers' bank records now merge: officers pass entries to each other, officer to officer only (never on a channel), so the history is complete whoever opened the bank. Officers of Blacktide and The Tide Rises see both banks. An entry is accepted only from an officer (of your guild by the game's roster; of the other guild by the signed officer list) and is checked field by field.
- **Bank log for auditing** (officers): choose the bank (or both), what to show (all, gold, items, deposits, withdrawals, repairs), the period (7 / 30 / 90 days, everything) and a member's name. "By member" shows gold in, gold out, net and items for each member, biggest takers first; large withdrawals are marked (limits in Config.lua: `bankLargeGold`, `bankLargeItems`). The log is for officers only.
- **Top Donors for everyone**, with the amount each has given (both banks): a new card in the Tavern, or `/bt bank`. Officers publish it (names and totals, nothing else); members accept it only from officers on the roster.
- The Tide Rises has its own entry: officers are ranks 0 to 2 (Guild Master, Warlord, Blood Guard); rank 3 is no longer an officer there.
- Officer announcements have a sender-side limit (3 per 10 minutes by default, set in Config.lua); the officer is told when the next one can go.
- Chat from other guilds is cleaned more strictly: one line stays one line, and item, spell and quest links are rebuilt from the game's own data (real name and color); a link the game doesn't know shows as plain text.

### Known issues
- Needs UI improvements.

## 1.2.3
- Security: accept community channel changes only from roster-confirmed officers on the guild channel; reject impossible revisions and discard poisoned stored revisions; scope delayed replies and queued credentials to the originating guild and current officer authority.

## 1.2.2
- Officer's Muster: **the queue** in its own window (R3 menu > "See the queue", or click the "Next:" line): who is waiting, their rank now and the new one, why. Remove one (A), clear them all (Y), or apply the next from there (X).
- Fixed: with the game's focus glow on (`/bt gamepad glow`), menus were covered by a light wash of the focus color: that glow belongs behind the menu.
- The main window now opens from the start (first tab, each tab at its beginning). Rigging > General: "Open the window where I left it" (off by default) keeps the old behaviour.
- A **Back** button (our style, (B) on the controller) at the bottom right of the window while you are inside a Quarterdeck or Tavern section; the legend under the window then leaves out its [B]. The Bounty Board's own Back buttons are gone (that one does it).
- Fixed: windows opened from the main window (a player's profile, a crafter's recipes, join requests...) stayed open after closing it or changing tabs. They now close with the main window and when you leave the tab they belong to; windows opened with a /bt command stay open (#20, reported by joshreeves).
- Fixed: the guild emblem above names showed only a piece of the emblem. It is now drawn the way the guild window draws it (the game's large emblem sheet, by the emblem's number), whole and sharp. Armada hellos now carry that number for the other guilds' emblems.
- **Guild log** (Quarterdeck > Captain's Cabin, or `/bt guildlog`, officers): who promoted, demoted, invited or removed whom, with the rank before and after - name and number, kept as they were, so a rank renamed later still shows which one it was - and the date. Read from the game's own guild log at login and every 10 minutes and kept on your PC, so the history grows beyond what the game keeps. Filter by kind, search by name.
- **French (Québec) and Brazilian Portuguese are complete**: every text of the addon is translated (`/bt lang fr` / `/bt lang pt`, or automatic on French / Portuguese clients).
- Rigging: the **Bounty Board** and **Voyages** can each be switched off. Off means no tracking, detection, calendar reading or banners; the Tavern shows them greyed.
- Fixed: the Spanish "you reached 300 in a profession" banner was broken.

## 1.2.1
- Workshop: gathering professions (Mining, Herbalism, Skinning, Fishing) are no longer scanned, shared or shown - only what someone can craft for you.
- Fixed: guild members' pins on the minimap sat at half their real distance and crawled along as you walked (the zoom table holds diameters, not radii); zone sizes now come from the map's world corners.

## 1.2.0

### Quarterdeck (officers)
- **The Quarterdeck is now a hub** of six cards, each with its own painted icon and a short description:
  - **Fleet Dispatch** (Cross-Guild Communication): banners for the guild or the whole Armada, and the Armada channel.
  - **Officer's Muster** (Member & Rank Management): the whole roster with search, filters (rank, level, class, online, "to change"), last online, days in the guild and notes. Select many, pick a rank, queue; **Apply next** changes one rank step per press through the game's own /gpromote and /gdemote (mouse, X on the controller, or a key binding), and checks the roster afterwards.
  - **Rank Regulations** (Rank rules & Requirements): up to 8 rules (level, class, current rank, days in the guild, days offline, note text, has the addon) to a rank. Protected ranks, demotions only if allowed, a reminder at login.
  - **Crew Ledger** (Guild Statistics): members by class (in class colors), level band and rank; a line opens those members.
  - **Captain's Cabin** (Guild administration): message of the day, guild color, officer ranks, join requests.
  - **Ship's Treasury** (Guild bank management).
  - (Ideas from the Free Guild addon by DecardCain.)
- **Officers are guild ranks 0 - 3** by default for everything officers do in the addon. Removing a guild from the whole BBG Armada is ranks 0 - 1 only.
- **Join requests**: the Quarterdeck tab, the Captain's Cabin card and the minimap button glow with a count badge; a golden swirl turns behind whatever shows the minimap button (the button itself, a button collector such as OneForAll's, or the minimap); a banner at login and when a request arrives.
- **Inviting**: WoW Forever only accepts a typed /ginvite (macros, addon buttons and addon-filled chat are blocked). "Invite" and "Invite all pending" queue the commands in the helper, already selected (Ctrl+C, chat, Ctrl+V, Enter), and move on when the game confirms; each name is also printed as a link to right-click > Guild Invite.

### Tavern
- **Voyages is open.** It reads the game's calendar, so Guilds of WoW events show for every member, with or without GoW; Going / Maybe / No answer in the calendar, which GoW passes on to its website and Discord when an organizer syncs. Officers: New voyage / Import from GoW (also in the A menu).
- The Tavern hub is a grid of cards.

### BBG Armada
- Each guild shows how many of its members have the addon ("5 / 70 with the addon"), your own guild too; an allied guild's online list marks who has it, asks again once, and says so when nobody answers. An older online count says how old it is.
- Guild identity is region + ruleset + faction + name (WoW Forever hides realms; the ruleset comes from the game's rules). A same-named guild on another faction or ruleset is not Blacktide (#13, reported by HackHellfury).
- Texts say "Armada" instead of "community".
- New `/bt armada`: channels joined, messages received, why any were dropped, which guilds were heard, and your identity (to diagnose #19, reported by CrAzYxOG).

### Gamepad
- The right stick scrolls the list itself (its scroll bar, like the mouse wheel) at a speed that follows the tilt; the D-pad moves the selection. The left stick is left to the game: your character walks with it.
- Focus glow in our windows' own shape (`/bt gamepad glow` switches to the game's); the controller's arrow is drawn above everything.
- Buttons show their controller button inside them; Officer's Muster: Y queues, X applies, R3 opens filters; the button rows are reachable with the D-pad.
- Hints, glow and icons only with WoW Forever's Gamepad UI on, following that option at once (#17, fixed by joshreeves in #18).
- The known WoW Forever gamepad error (SetPreferredGamepadInteractTarget, WoWUIBugs #896) is explained once in chat when the game blames us, with the fix (/reload).

### Rigging and windows
- Tabs in a new order: Quarterdeck, Crew Manifest, Tavern, Workshop, BBG Armada, Rigging.
- Window opacity is a slider (50 - 100 %, 90 % by default), for the main window only; pop-ups are always opaque and 100 % is fully opaque.
- Banners: separate width and height sliders, also under the banner while it is unlocked and with the game's Edit Mode.

### Fixes
- Alerts could not be switched off in Rigging (#11, reported by CrAzYxOG).
- "Link to chat" in a profession's recipe did nothing with the mouse.
- Nameplates: the guild crest uses the sharp tabard emblem again.
- Moving a Rigging slider with the mouse no longer jumps the list to the top.
- Mount banners also read the Riding skill (#3).
- Signed Armada list: a release refuses lists older than its minimum version (#15, reported by HackHellfury).
- Developer test mode never sends to allied guilds and is left out of packaged builds (#14, reported by HackHellfury).
- Automated tests (SHA-256, signatures, the signed list) run with every GitHub check (#16, suggested by HackHellfury).
- `/bt bounty probe` (test): what the game lets us save of a wanted player's looks.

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

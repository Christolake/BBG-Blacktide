# Changelog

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

local ADDON, BT = ...

-- ============================================================================
--  Blacktide configuration
--  Everything guild-specific lives in BT.Config.guilds. To add another guild
--  later (Alts guild, Latino guild, sister guilds...) copy the "blacktide"
--  block, change the key, the name match, the logo and the trigger phrases.
--  The rest of the addon already reads from this table (multi-guild ready).
-- ============================================================================

BT.Config = {
  version = "0.7.0",
  addonPrefix = "BLKT",
  logo = "Interface\\AddOns\\Blacktide\\Media\\logo",

  -- Characters that get the officer options whatever their guild rank
  -- (for testing). Character name only, without the realm.
  officerExceptions = {
    ["Lakhae Sunblight"] = true,
    ["Lakhae"] = true,       -- in case the client only gives the first name
    ["Lakynn Timesong"] = true,   -- testing: officer of the third guild
  },

  -- Bounty board
  bounty = {
    keepClosedDays = 30,     -- claimed / expired / removed bounties stay listed this long
    sightingEvery = 120,     -- seconds between "last seen" updates for the same target
    warnEvery = 300,         -- seconds between "wanted player nearby" chat warnings
    attackerWindow = 15,     -- the hostile player who hit you within this many seconds before you died gets the kill
  },

  -- BBG Community: every member of every allied guild joins this hidden chat
  -- channel; guild chat, bounties and community announcements travel on it.
  -- Change the name / password here to start a separate community.
  -- NOT A SECRET: they ship in every copy of the addon, so anybody can join
  -- the channel. The addon treats every channel message as written by a
  -- stranger (see Comms.lua): the password only keeps casual players out.
  community = {
    channel = "BBGCommunity",
    password = "tiderising",
    chatColor = { 0.55, 0.92, 0.62 },    -- shade of green for allied guilds' chat lines
    defaultAllyColor = "ffffff",
  },

  guilds = {
    blacktide = {
      key = "blacktide",
      displayName = "Blacktide",

      -- Full guild names (any letter case). The guild name must be exactly one
      -- of these: "Blacktide Reborn" is NOT Blacktide.
      nameMatch = { "blacktide" },

      logo = "Interface\\AddOns\\Blacktide\\Media\\logo",

      -- Window / banner colors when the tabard colors can't be read (or the
      -- "Colors: guild default" option is chosen). main = fill, edge = border.
      theme = { main = { 0.55, 0.10, 0.10 }, edge = { 0.85, 0.16, 0.14 } },
      welcomeTitle = "alert_t_welcome",   -- locale key of the login banner title
      memberNoun = "Blacktiders",         -- "We are now 25 Blacktiders at level 60!"

      -- Chat / bubble logo rules (case-insensitive, whole words).
      --  direct : the logo appears right after any of these words/phrases.
      --  pairs  : the logo appears at the end of a sentence that contains one
      --           word from list A AND one word from list B.
      emblem = {
        quick = { "tide" },   -- cheap pre-check: skip messages without these
        direct = { "blacktide", "black tide" },
        pairs = {
          { { "tide", "tides" }, { "rise", "rises", "rising", "risen" } },
        },
      },

      -- Ranks 0..officerMaxRank can send announcements (0 = Guild Master).
      officerMaxRank = 1,

      milestones = {
        levels = { 40, 50, 60 },
        members = { 25, 50, 75, 100, 150, 200, 250, 300, 400, 500, 750, 1000 },
      },

      -- Spell IDs used to detect "learned to ride". Verify them in game
      -- (/dump IsPlayerSpell(33388)) and edit here if Forever uses others.
      ridingSpells = {
        mount = { 33388 },      -- Apprentice Riding
        epicmount = { 33391 },  -- Journeyman Riding
      },
    },

    -- Allied guild of the BBG Community. No logo / chat phrases yet: add them
    -- here later (copy the fields of the Blacktide block).
    artissanus = {
      key = "artissanus",
      displayName = "Artissanus Gherræ",
      nameMatch = { "artissanus gherræ" },
      logo = "Interface\\AddOns\\Blacktide\\Media\\logo",
      theme = { main = { 0.70, 0.70, 0.72 }, edge = { 0.95, 0.95, 0.95 } },
      officerMaxRank = 1,
      milestones = {
        levels = { 40, 50, 60 },
        members = { 25, 50, 75, 100, 150, 200, 250, 300, 400, 500, 750, 1000 },
      },
      ridingSpells = { mount = { 33388 }, epicmount = { 33391 } },
    },

    -- FUTURE (not active yet): copy the block above and edit it.
    -- alts = { key = "alts", displayName = "Blacktide Alts", nameMatch = { "alts" }, ... },
    -- latinos = { key = "latinos", displayName = "...", nameMatch = { "..." }, ... },
    -- Sister guilds to link in the Network tab: Artissanus Gherræ, ...
  },
}

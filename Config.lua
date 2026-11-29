local ADDON, BT = ...

-- ============================================================================
--  Blacktide configuration
--  Everything guild-specific lives in BT.Config.guilds. To add another guild
--  later (Alts guild, Latino guild, sister guilds...) copy the "blacktide"
--  block, change the key, the name match, the logo and the trigger phrases.
--  The rest of the addon already reads from this table (multi-guild ready).
-- ============================================================================

BT.Config = {
  version = "0.6.0",
  addonPrefix = "BLKT",
  logo = "Interface\\AddOns\\Blacktide\\Media\\logo",

  -- Testing only: "Name-Realm" ids (as printed by /bt debug) that get the
  -- officer options on THEIR OWN client while "/bt debug officer" is on.
  -- Other players never honor these: officer actions they receive are always
  -- checked against the real guild roster.
  officerExceptions = {
    -- ["Firstname Lastname-Realm"] = true,
  },

  -- Bounty board
  bounty = {
    keepClosedDays = 30,     -- claimed / expired / removed bounties stay listed this long
    sightingEvery = 120,     -- seconds between "last seen" updates for the same target
    warnEvery = 300,         -- seconds between "wanted player nearby" chat warnings
    attackerWindow = 15,     -- the hostile player who hit you within this many seconds before you died gets the kill
    -- A claimed kill is "verified" once another player saw the target die.
    -- strictWitness = true: that witness must also be an officer of your
    -- guild or from another guild than the claim (stops two alts vouching).
    strictWitness = false,
  },

  -- BBG Community. Two hidden chat channels:
  --  * the community channel (allied chat, banners, bounties). Its name and
  --    password are NOT here: officers set them in game (/bt channel) and the
  --    addon shares them with the guild. Anything written in this file is
  --    public, so it must never hold a secret.
  --  * the lobby: public, no password. Only join requests and community
  --    invitations travel on it, and nothing on it is trusted.
  community = {
    lobby = "BBGLobby",
    legacyChannels = { "BBGCommunity" },  -- old public channel: left on login
    chatColor = { 0.55, 0.92, 0.62 },    -- shade of green for allied guilds' chat lines
    defaultAllyColor = "ffffff",
  },

  guilds = {
    blacktide = {
      key = "blacktide",
      displayName = "Blacktide",

      -- Exact in-game guild names (case-insensitive). Only a guild with one
      -- of these names counts as this guild.
      names = { "Blacktide" },

      logo = "Interface\\AddOns\\Blacktide\\Media\\logo",

      -- Window / banner colors when the tabard colors can't be read (or the
      -- "Colors: guild default" option is chosen). main = fill, edge = border.
      theme = { main = { 0.55, 0.10, 0.10 }, edge = { 0.85, 0.16, 0.14 } },
      welcomeTitle = "alert_t_welcome",   -- locale key of the login banner title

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
      names = { "Artissanus Gherræ" },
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
    -- alts = { key = "alts", displayName = "Blacktide Alts", names = { "Blacktide Alts" }, ... },
    -- latinos = { key = "latinos", displayName = "...", names = { "..." }, ... },
    -- Sister guilds to link in the Network tab: Artissanus Gherræ, ...
  },
}

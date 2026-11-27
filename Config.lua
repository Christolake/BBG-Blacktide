local ADDON, BT = ...

-- ============================================================================
--  Blacktide configuration
--  Everything guild-specific lives in BT.Config.guilds. To add another guild
--  later (Alts guild, Latino guild, sister guilds...) copy the "blacktide"
--  block, change the key, the name match, the logo and the trigger phrases.
--  The rest of the addon already reads from this table (multi-guild ready).
-- ============================================================================

BT.Config = {
  version = "0.2.0",
  addonPrefix = "BLKT",
  logo = "Interface\\AddOns\\Blacktide\\Media\\logo",

  guilds = {
    blacktide = {
      key = "blacktide",
      displayName = "Blacktide",

      -- Lowercase fragments; if the player's guild name contains one of them,
      -- the player is considered a member of this guild.
      nameMatch = { "blacktide" },

      logo = "Interface\\AddOns\\Blacktide\\Media\\logo",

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

    -- FUTURE (not active yet): copy the block above and edit it.
    -- alts = { key = "alts", displayName = "Blacktide Alts", nameMatch = { "alts" }, ... },
    -- latinos = { key = "latinos", displayName = "...", nameMatch = { "..." }, ... },
    -- Sister guilds to link in the Network tab: Artissanus Gherræ, ...
  },
}

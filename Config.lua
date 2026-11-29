local ADDON, BT = ...

-- ============================================================================
--  Blacktide configuration
--  Everything guild-specific lives in BT.Config.guilds. To add another guild
--  later (Alts guild, Latino guild, sister guilds...) copy the "blacktide"
--  block, change the key, the name match, the logo and the trigger phrases.
--  The rest of the addon already reads from this table (multi-guild ready).
-- ============================================================================

BT.Config = {
  version = "0.8.3",
  addonPrefix = "BLKT",
  -- Images (Media folder; game copies, 256x256 or 128x128 - originals in Art/):
  --   logo  : round Blacktide shield with the name (Blacktide banners, chat)
  --   crest : the Blacktide guild emblem (big crest in the window; fallback
  --           emblem for guilds that have none of their own)
  --   icon  : the shield (minimap button, AddOns list)
  logo = "Interface\\AddOns\\Blacktide\\Media\\logo",
  crest = "Interface\\AddOns\\Blacktide\\Media\\Blacktide",
  icon = "Interface\\AddOns\\Blacktide\\Media\\BlacktideIcon",

  -- Bug reports (/bt bug): the addon builds a link to a new issue here, with
  -- the details filled in; the player opens it in a browser. Change the url to
  -- send reports somewhere else.
  bugReport = { url = "https://github.com/Christolake/BBG-Blacktide/issues/new" },

  -- Emblems of community guilds that are not in Config.guilds (approved
  -- through the signed list). Key: guild name in lower case.
  crests = {
    ["the tide rises"] = "Interface\\AddOns\\Blacktide\\Media\\TheTideRises",
  },

  -- The ruler of the BBG Community. Only who holds one of Blacktide's PRIVATE keys
  -- (its leaders, imported with /bt authority, never shipped) can change the
  -- list of community guilds; every copy of the addon checks the signature
  -- with these PUBLIC keys (safe to publish). See Security.lua / Registry.lua.
  authority = {
    guild = "Blacktide",
    e = "010001",
    -- Key ring: a list signed with ANY of these keys is accepted, so losing
    -- one key never locks the community. Each private key is a separate file
    -- kept by the people below; if one leaks, delete its line here.
    keys = {
      { name = "Guild Master",
        n = "b4a2ec3ead64eabd4182e440b0de537f51e03083d02f1a660cad6ab52597deed39d4a87172c2e0509ff7c33c8bf52d20"
          .. "da47289106592763231b7ff7d7e48dd2cae7471b4e2393225a4cd8e758fd221840127e326af86ffde71872eba4499ec0"
          .. "53d8e013a7347896d3857c0e01757b5fe7a17aae0081201b3540f3fcf3e52d47" },
      { name = "Backup (offline)",
        n = "bd1cc4adfbd65bbc9c397eaa99ebf0966846f750845ac8ae062186567e8e6604a6b42b4b77607d871b57f0f0ddf81998"
          .. "8cb67718f4ec1e0a355312ca0b933e67c1f20d6f0ec2104c4f444e4ec7e2f3503871dcf7e2c35a900c14d4d39da711f0"
          .. "59d89cce51e5139a9279ac2fc79567f3fda23d0edbe974d66928bc91000a5f93" },
      { name = "Officer",
        n = "e13e6b1ec868606ede4349a578f13a3a9ecc9322582eab43593c4bd7d48365f05e1daf8ad1e0decbdb71dc945879425b"
          .. "e54ab5e3c7ae10158599b77fa51213bca1461bd6f861b2f523e09cba2201e980021da8234f5f3103578f7d67989090aa"
          .. "9454be26f8db7dab304da4af48b3a3f4f9c9d30ab3ffe4ab595e48395b8dd859" },
    },
  },

  -- Officer TEST bypass: these characters may type /bt debug officer to get
  -- the officer options on their OWN client (until a reload). Nobody else
  -- treats them as officers: everything other players check uses real ranks.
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

  -- BBG Community: two hidden chat channels (design credit: CyberM00)
  --  * the COMMUNITY channel (allied chat, bounties, announcements): its name
  --    and password are NOT here. Officers set them in game (/bt channel) and
  --    they reach the guild over the guild's own addon channel. Every guild of
  --    the community must use the same name and password (agree on them
  --    privately, officer to officer).
  --  * the LOBBY: public, no password. Only what may be public travels there:
  --    the signed list of community guilds, "may we join?" and join requests.
  community = {
    lobby = "BBGLobby",
    legacyChannels = { "BBGCommunity" },  -- old public channel (password was in the source): left at login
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

      logo = "Interface\\AddOns\\Blacktide\\Media\\logo",        -- banners, chat
      crest = "Interface\\AddOns\\Blacktide\\Media\\Blacktide",  -- guild emblem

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
      logo = "Interface\\AddOns\\Blacktide\\Media\\ArtissanusGherrae",    -- their emblem
      crest = "Interface\\AddOns\\Blacktide\\Media\\ArtissanusGherrae",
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

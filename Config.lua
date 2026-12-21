local ADDON, BT = ...

-- ============================================================================
--  Blacktide configuration
--  Company membership is an explicit build-time allowlist in BT.Config.guilds.
--  Blacktide is the primary guild; all additional company guilds use the
--  secondary officer policy (ranks 0-2). No in-game admission or name pattern.
--  Standalone test guilds must not have a company field.
-- ============================================================================

-- The version is written once, in Blacktide.toc (## Version).
local function tocVersion()
  local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  local v = get and get(ADDON, "Version")
  return (type(v) == "string" and v ~= "") and v or "?"
end

function BT.ExperimentalVisible(feature)
  -- /bt screenshot: Deeds shown on this screen, for pictures (until /reload)
  if feature == "deeds" and BT.ScreenshotMode then return true end
  local mode = BT.Config and BT.Config.experimental and BT.Config.experimental[feature]
  if mode == "members" then return BT.InGuild and BT.InGuild() or false end
  return mode == "public" or (mode == "officers" and BT.RealOfficerSelf and BT.RealOfficerSelf()) or false
end

BT.Config = {
  version = tocVersion(),
  -- Experimental signed content is local-only until its release review.
  experimental = { deeds = "officers", spoils = "members", sync = false },
  addonPrefix = "BLKT",
  -- Images (Media folder; game copies, 256x256 or 128x128 - originals in Art/):
  --   logo  : round Blacktide shield with the name (Blacktide banners, chat)
  --   crest : the Blacktide guild emblem (big crest in the window; fallback
  --           emblem for guilds that have none of their own)
  --   icon  : the shield (minimap button, AddOns list)
  logo = "Interface\\AddOns\\Blacktide\\Media\\logo",
  crest = "Interface\\AddOns\\Blacktide\\Media\\Blacktide",
  icon = "Interface\\AddOns\\Blacktide\\Media\\BlacktideIcon",

  -- Spoils of War teams (RaidTeams.lua): the teams themselves come from Guilds
  -- of WoW. An entry here only adds what GoW doesn't say - the Iron Lord who
  -- leads one, or its crest's colour when the name has no colour word - e.g.
  -- { name = "Raid Team Red", leader = "Name Surname", color = { .7, .2, .2 } }
  spoilsTeams = {},
  -- Who keeps Dad KP: "officers" (officers and Iron Lords from the addon; every
  -- client checks the guild rank - RaidLedger.lua) or "gm" (only a list the GM
  -- signs with the offline tool).
  raidPointsAuthority = "officers",
  -- Raids that ask for an attunement (Attunement.lua): attuned with any of the
  -- items (bags or bank), any completed quest, or the faction's standing at
  -- need (1 Hated .. 5 Friendly .. 8 Exalted). short: the roster's label.
  -- A faction without need shows the standing itself.
  attunements = {
    { key = "onyxia", short = "Ony", raid = "Onyxia's Lair", items = { 16309 }, quests = { 6602, 6502 } },  -- Drakefire Amulet
    -- The Barrow Deeps' last three bosses: the Brooch of the Wardens, made with
    -- the five bosses' fragments and enough standing with The Watchers
    { key = "barrow", short = "BD+", raid = "The Barrow Deeps", itemNames = { "Brooch of the Wardens" },
      faction = { names = { "The Watchers" } } },
  },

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
    -- RSA 2048-bit (since 0.8.4; lists signed with the old 1024-bit keys no
    -- longer count).
    -- Explicit legacy signing capabilities; backup is recovery-only.
    -- Private keys remain unchanged and offline when not in use.
    -- The oldest signed list this release accepts. Raise it to the new list's
    -- version (/bt registry) whenever a guild is REMOVED, so a fresh install can
    -- never be handed an older list that still had that guild (issue #15).
    minVersion = 1796087629,
    -- The same for the signed list of Fleet officers (/bt officers): raise it
    -- to the new list's version whenever an officer is REMOVED from it, so a
    -- fresh install can't be handed an older list that still had them.
    officersMinVersion = 0, -- set to the verified current list revision before legacy release
    keys = {
      { name = "Guild Master", role = "gm",
        n = "c9d62a5bfb4202aa224b41dbebd8eedf4451eae6a9f0db90047282a63fcae4f449787316ca71344959b3221b25186ca04a064203f7a5d7e543d28fd6dc4d89ed"
          .. "c0c41ccf64cb1358a1752e4ca813e46e37bea35b62161e175b3e401d9ee37bc7cd1cf978e7bb0f86189d261d2dc12350f6192775ad0ea0ecdac637d561ee6968"
          .. "cb90080d5f88fcc36ba4897241f9d06e19f6bed13bef71480ac56b7c15463b2f007be9762ff862779f9034b346bec6a58e11e939b73f3d957c014eacafa71278"
          .. "ed1f1f6e5b806ad4224bfe9acf110a7019eebebbd1517ba0eaab797c055949bbb79d606721481d7b028a664683220f0a20425c783128e065b6dcfc07d487205d" },
      { name = "Backup (offline)", role = "recovery",
        n = "a606f102b5458c5bb15ef07ea73d5005f60d4127c2eb54653e630e65cec1c6691680e2d673229d4430a2dec4e7fceee9901f21da270d93c02449dcd22ec5042c"
          .. "c67c3ef44d6f5c7ec840ec0dd20ea7ba5e3a469837a8a16590880b3ce6413d8e78953cb45a5c3da516e78b4d23fe18d1f02c06b5b373e328c99f7c22e1b5930e"
          .. "00fb2893e337be91d56015257283a30d43d6e8f3985f743048373483625b30b7ea6665970432946a260d23887e82482e6fccfcd2a13b086d461ebbafa8243544"
          .. "e1aa15b666e168f32e076b6534dfad032be764a65764a4df5b1a45c5c4452e4e4b829550ade2b0dec1057c55c9f16378bdf3124084edbc306f89ebe3ca2cf097" },
      { name = "Officer", role = "officer",
        n = "9806988a95dde16464ae0011ad93c9b2196e6c05370956081a59a25e3ca8eefb1cc58504ea6833847374abbdfa62b92ea67eeddae443f89d432c3f475c384188"
          .. "57a72246b3eade2fb8e0e553d9b5e2ef15d97ba866c8022f0a16b82bcc73f057b09aba3f9b0df05885e6b06c4080ef29928fb7630eea5b45bcf4bbc57c48c179"
          .. "4eeaf1eb26e912b476d59af23d95c8fd76882725f4dadcc78635b9681a1ae9125f77dbd6bd3fdc5ec333a476cda6681f3c69ee4d0de6ad90be77918db6e3012b"
          .. "b306754ea1298c861ed7cb21e5dbdfea5f67cd7a63181fec9ad122c24763b16d8055e097554de90b2f6813cd4f926411601336a09952b3f86ca583061f13d4fd" },
    },
  },

  -- BST anchors below reuse the existing public keys, with separate roles.
  -- Enabled for the 1.3.0 controlled live test. No policy means no BST authority.
  trust = {
    enabled = true,
    rootKeys = {},
    recoveryKey = nil,
    recoveryMinEpoch = { ["US:RPPVP:Horde:blacktide"] = 0 }, -- verified initial GM authority
    requireMembership = true,
    policyMinVersion = { ["US:RPPVP:Horde:blacktide"] = 1 }, -- verified GM-signed initial policy
  },

  -- Bounty board
  bounty = {
    keepClosedDays = 30,     -- claimed / expired / removed bounties stay listed this long
    sightingEvery = 120,     -- seconds between "last seen" updates for the same target
    warnEvery = 300,         -- seconds between "wanted player nearby" chat warnings
    attackerWindow = 15,     -- the hostile player who hit you within this many seconds before you died gets the kill
    autoWindow = 900,        -- auto bounty: the deaths must happen within this many seconds (15 minutes)
    helpAfter = 3,           -- call for help: suggested in chat from this many deaths in a row to the same enemy...
    helpWindow = 300,        -- ... all within this many seconds (5 minutes)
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
    defaultAllyColor = "d5f5ff",          -- Argentum (Network.lua PALETTE)
    -- Each guild's own color (banners, announcements, its name tag) until its
    -- officers pick another one in game (Quarterdeck). Key: guild name in
    -- lower case; value: a color of Network.lua PALETTE.
    -- Community guilds listed in the BBG Community tab to OFFICERS only (they
    -- stay fully connected: chat, banners, bounties). Key: name in lower case.
    officerOnlyGuilds = {
      ["artissanus gherræ"] = true,       -- test guild
    },
    guildColors = {
      ["blacktide"] = "a65c4e",           -- Sanguine
      ["artissanus gherræ"] = "d5f5ff",   -- Argentum
      ["the tide rises"] = "48c7ad",      -- Tidesage
    },
  },

  -- Officer announcements: at most this many per officer in this many seconds
  -- (receivers also drop floods). The officers decide the numbers.
  announceLimit = { count = 3, window = 600 },

  -- Members WITHOUT the addon read the other ship of the Fleet too: one member
  -- with the addon writes the other ship's guild chat (and its signed officers'
  -- announcements) in this guild's chat, as "[TTR] Name: text" (Network.lua).
  -- false: only addon users read the other ship.
  fleetChatBridge = true,

  -- The signed list of company officers (Officers.lua, /bt officers): who may
  -- raise an officer banner in the company's other guild and share the bank
  -- ledger across the two guilds.
  --   officersValidDays: the list stops authorizing this many days after it
  --     was signed (0 = never expires). Why: a demoted or departed officer
  --     stays on the list until a leader signs again; expiry caps how long
  --     that can last if nobody remembers. When it expires nothing breaks:
  --     the other guild's announcements arrive as chat lines and the ledger
  --     pauses between the two guilds, until a leader with the key runs
  --     /bt officers publish (re-signing the same list renews it).
  --   officersRemindDays: the Guild Master and rank 1 of Blacktide are told
  --     at login this many days before it expires (and every login after).
  -- The leadership decides both numbers (proposed: 60 and 15).
  officersValidDays = 60,
  officersRemindDays = 15,

  -- Bank audit: a withdrawal of at least this much gold, or this many items
  -- at once, is marked in the officers' bank log. The officers decide.
  bankLargeGold = 1000,
  bankLargeItems = 100,

  guilds = {
    blacktide = {
      key = "blacktide",
      displayName = "Blacktide",
      chatTag = "Blacktide",             -- (its lines in the other ship's guild chat: "[Blacktide] Name: ...")

      -- Full guild names (any letter case). The guild name must be exactly one
      -- of these: "Blacktide Reborn" is NOT Blacktide.
      nameMatch = { "blacktide" },
      -- Its faction: a guild with the same name on the other faction is NOT
      -- Blacktide (issue #13). Optional for other guilds; leave it out if unsure.
      faction = "Horde",
      -- Its ruleset (WoW Forever has no visible realms): "PVE", "PVP", "RP",
      -- "RPPVP" or "HC" (see BT.Ruleset in Core.lua; /bt armada shows yours).
      -- A Blacktide on another ruleset is NOT Blacktide. Optional too.
      ruleset = "RPPVP",
      -- The company: Blacktide and The Tide Rises (its alt guild) are one
      -- crew in two guilds. Guilds of the same company share guild chat
      -- (always, no opt-out) and show each other's banners.
      company = "blacktide",

      logo = "Interface\\AddOns\\Blacktide\\Media\\logo",        -- banners
      chatLogo = "Interface\\AddOns\\Blacktide\\Media\\logo_chat",  -- chat / bubbles: the logo with a transparent margin (a gap between lines)
      pin = "Interface\\AddOns\\Blacktide\\Media\\pins\\kraken",   -- guild map pin (the Kraken), painted in class colors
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

      -- The primary guild has ranks 0-3 (Guild Master, Warchief, Warlord,
      -- Blood Guard). The company policy below is authoritative, not this legacy field.
      officerMaxRank = 3,
      -- Ranks that see War Council but only do what the game lets their rank do
      -- (BT.ObserverSelf): never officers in the addon, never trusted by others.
      observerRanks = { "Stone Guard" },

      milestones = {
        levels = { 40, 50, 60 },
        members = { 25, 50, 75, 100, 150, 200, 250, 300, 400, 500, 750, 1000 },
      },

      -- Spell IDs used to detect "learned to ride". NOT confirmed for WoW: Forever yet:
      -- "/bt debug" shows whether each one is known on this character, or use
      -- /dump IsPlayerSpell(33388). Edit the ids here if Forever uses others.
      ridingSpells = {
        mount = { 33388 },      -- Apprentice Riding
        epicmount = { 33391 },  -- Journeyman Riding
      },
    },

    -- Blacktide's alt guild: the same company (see Blacktide's "company").
    -- Its own ranks: 0 Guild Master, 1 Warlord, 2 Blood Guard are officers
    -- (rank numbers differ from Blacktide's: never compare them across guilds).
    tiderises = {
      key = "tiderises",
      displayName = "The Tide Rises",
      chatTag = "TTR",                   -- (its lines in Blacktide's guild chat: "[TTR] Name: ...")
      nameMatch = { "the tide rises" },
      faction = "Horde",
      ruleset = "RPPVP",
      company = "blacktide",
      crest = "Interface\\AddOns\\Blacktide\\Media\\TheTideRises",
      pin = "Interface\\AddOns\\Blacktide\\Media\\pins\\kraken",
      officerMaxRank = 2,
      observerRanks = { "Stone Guard" },
      altGuild = true,                    -- the alt guild of the company: main/alt links (Links.lua) look for a main here
      milestones = {
        levels = { 40, 50, 60 },
        members = { 25, 50, 75, 100, 150, 200, 250, 300, 400, 500, 750, 1000 },
      },
      ridingSpells = { mount = { 33388 }, epicmount = { 33391 } },
    },

    -- Allied guild of the BBG Community. No logo / chat phrases yet: add them
    -- here later (copy the fields of the Blacktide block).
    artissanus = {
      key = "artissanus",
      displayName = "Artissanus Gherræ",
      nameMatch = { "artissanus gherræ" },
      logo = "Interface\\AddOns\\Blacktide\\Media\\ArtissanusGherrae",    -- their emblem
      crest = "Interface\\AddOns\\Blacktide\\Media\\ArtissanusGherrae",
      pin = "Interface\\AddOns\\Blacktide\\Media\\pins\\inti",      -- guild map pin (Inti, the sun)
      theme = { main = { 0.70, 0.70, 0.72 }, edge = { 0.95, 0.95, 0.95 } },
      officerMaxRank = 3,
      milestones = {
        levels = { 40, 50, 60 },
        members = { 25, 50, 75, 100, 150, 200, 250, 300, 400, 500, 750, 1000 },
      },
      ridingSpells = { mount = { 33388 }, epicmount = { 33391 } },
    },

    -- Future company guilds: add an explicit block copied from tiderises,
    -- with a unique key, exact confirmed name, chatTag, and matching identity.
    -- No prospective guild is active until its block is deliberately added.
    -- Only set altGuild = true for a guild intended to house alts.
  },
}

-- Single source of truth for company officer privileges. The primary's
-- exception is tied to its exact configured identity, not a name prefix,
-- an editable rank preference, or a prospective guild's officerMaxRank.
function BT.CompanyOfficerMaxRank(cfg)
  if not cfg or cfg.company ~= "blacktide" then return nil end
  return cfg.key == "blacktide" and cfg.displayName == "Blacktide" and 3 or 2
end

-- Existing public keys only: identical moduli, distinct BST capabilities.
-- The shared Officer key remains in the legacy ring but is not a BST issuer.
for _,key in ipairs(BT.Config.authority.keys) do
  if key.name=="Guild Master" then BT.Config.trust.rootKeys.gm=key.n
  elseif key.name=="Backup (offline)" then BT.Config.trust.recoveryKey=key.n end
end

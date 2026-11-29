local ADDON, BT = ...

BT.handlers = {}
BT.roster = {}
BT.rosterCount = 0

-- ============================================================================
--  Event dispatcher
-- ============================================================================
local frame = CreateFrame("Frame")
BT.eventFrame = frame

local seenErrors = {}
function BT.Err(where, err)
  local key = tostring(where) .. tostring(err)
  if seenErrors[key] then return end
  seenErrors[key] = true
  if DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cffff5555Blacktide error (" .. tostring(where) .. "):|r " .. tostring(err))
  end
end

function BT.On(event, fn)
  if not BT.handlers[event] then
    BT.handlers[event] = {}
    local ok = pcall(frame.RegisterEvent, frame, event)
    if not ok then BT.handlers[event].unknown = true end
  end
  table.insert(BT.handlers[event], fn)
end

frame:SetScript("OnEvent", function(_, event, ...)
  local list = BT.handlers[event]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], event, ...)
    if not ok then BT.Err(event, err) end
  end
end)

-- ============================================================================
--  Saved variables
-- ============================================================================
BT.defaults = {
  lang = "auto",
  gamepad = "auto",          -- auto / on / off
  emblemChat = true,
  emblemBubbles = true,
  emblemSize = 3,            -- 1 normal, 2 large, 3 huge (about 3 chat lines)
  alerts = true,
  alertChat = true,
  alertSound = true,
  alertSilent = false,
  alertHideCombat = true,
  alertSize = 2,
  alertPos = 1,
  alertDuration = 6,
  minimap = true,
  minimapAngle = 215,
  roles = {},
  prof = {},
  recipes = {},
  favorites = {},
  favoriteCrafters = {},
  notes = {},
  collapsed = {},
  announced = {},
  seeded = {},
  shownMilestones = {},
  versions = {},
  -- bounty board
  bounties = {},
  deathsBy = {},
  seen = {},
  autoBounty = 3,            -- kills by the same player before offering a bounty (0 = off)
  bountyWarn = true,         -- chat warning when a wanted player is nearby
  bountyAlerts = true,       -- banner for new bounties / claimed bounties
  joinReq = {},              -- join requests received for my guild (relayed to officers)
  joinAskNever = false,      -- "don't ask me again" on the join popup
  joinAskedAt = 0,

  -- BBG Community
  community = { rev = 0, by = "", allies = {} },   -- set by officers, synced to the guild
  communityChat = true,      -- personal: show allied guilds' chat
  shareGuildChat = false,    -- personal: also send my /g lines to allied guilds (opt-in)
  communitySeen = {},        -- guilds seen on the community channel
  senderGuild = {},          -- community sender -> { g = guild, v = verified in game, t }
  debugOfficer = false,      -- testing: Config.officerExceptions apply to me
  guildTabards = {},         -- guild -> tabard (emblem + colors) shared on the channel
  plateTags = true,          -- guild tag + emblem on friendly nameplates
  themeMode = "tabard",      -- "tabard" (guild tabard colors) or "guild" (guild default)
  theme = nil,               -- last colors used, applied at load
}

local function merge(dst, src)
  for k, v in pairs(src) do
    if dst[k] == nil then
      if type(v) == "table" then
        dst[k] = {}
        merge(dst[k], v)
      else
        dst[k] = v
      end
    end
  end
end

BT.On("ADDON_LOADED", function(_, name)
  if name ~= ADDON then return end
  BlacktideDB = BlacktideDB or {}
  merge(BlacktideDB, BT.defaults)
  BT.db = BlacktideDB
  BT.db.debugOfficer = false   -- the testing bypass never survives a reload
  BT.MigrateNames()
  if BT.UI and BT.UI.ApplyTheme and BT.db.theme then BT.UI.ApplyTheme(BT.db.theme.main, BT.db.theme.edge) end
  BT.SetLanguage(BT.db.lang)
  BT.Comms.Init()
end)

-- ============================================================================
--  Helpers
-- ============================================================================
function BT.Print(msg)
  if DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|T" .. BT.Config.logo .. ":16|t |cffe8c477[Blacktide]|r " .. tostring(msg))
  end
end

-- Character names never contain "-" or spaces, so everything after them is a
-- realm. The guild lives on one realm, so the realm is always dropped: this
-- keeps "Name" and "Name-Realm" from showing up as two different players.
-- WoW Forever characters have two names ("Aldric Thorne"): keep every
-- word, only drop a "-Realm" suffix.
function BT.Short(name)
  if type(name) ~= "string" or name == "" then return "?" end
  local n = BT.Trim((name:gsub("%-[^%s%-]*$", "")))
  if n == "" then return name end
  return n
end

-- Name of a unit, with both names when the client gives them (UnitName may
-- return only the first one; the GUID lookup returns the full name).
function BT.UnitFullName(unit)
  local n = UnitName(unit)
  if type(n) ~= "string" or (issecretvalue and issecretvalue(n)) then return nil end
  local guid = UnitGUID and UnitGUID(unit)
  if guid and GetPlayerInfoByGUID then
    local ok, _, _, _, _, _, gn = pcall(GetPlayerInfoByGUID, guid)
    if ok and type(gn) == "string" and #gn > #n then n = gn end
  end
  return BT.Short(n)
end

-- ---------------------------------------------------------------------------
--  Who am I: UnitName("player") may be only the first name. The full name is
--  found through the player GUID (or the guild roster) and saved data stored
--  under the short name is moved to the full one.
-- ---------------------------------------------------------------------------
BT.myNames = {}
local SELF_KEYED = { "prof", "notes", "roles", "favoriteCrafters", "announced", "seeded" }

function BT.IsMe(name)
  return name ~= nil and (name == BT.me or BT.myNames[name] == true)
end

function BT.SetMe(name)
  if not name or name == "" or name == "?" or name == BT.me then return end
  local old = BT.me
  BT.me = name
  BT.myNames[name] = true
  if not old or not BT.db then return end
  for _, key in ipairs(SELF_KEYED) do
    local t = BT.db[key]
    if type(t) == "table" and t[old] ~= nil and t[name] == nil then
      t[name], t[old] = t[old], nil
    end
  end
  for _, b in pairs(BT.db.bounties or {}) do
    if b.by == old then b.by = name end
    if b.payer == old then b.payer = name end
    if b.slainBy == old then b.slainBy = name end
  end
end

function BT.ResolveMe()
  local first = UnitName("player")
  if first then BT.myNames[first] = true end
  local full = BT.UnitFullName("player")
  if full and (not BT.me or #full > #BT.me) then BT.SetMe(full) end
end

-- Older versions stored some players as "Name-Realm". Merge them into "Name".
local NAME_KEYED = { "prof", "notes", "roles", "favoriteCrafters", "versions" }
function BT.MigrateNames()
  for _, key in ipairs(NAME_KEYED) do
    local t = BT.db[key]
    if type(t) == "table" then
      local moves = {}
      for k in pairs(t) do
        if type(k) == "string" and BT.Short(k) ~= k then moves[#moves + 1] = k end
      end
      for _, k in ipairs(moves) do
        local short, v = BT.Short(k), t[k]
        t[k] = nil
        if key == "prof" and type(t[short]) == "table" and type(v) == "table" then
          for pid, d in pairs(v) do
            local cur = t[short][pid]
            if not cur or (d.t or 0) > (cur.t or 0) then t[short][pid] = d end
          end
        elseif t[short] == nil then
          t[short] = v
        end
      end
    end
  end
end

-- Server time when available, so every member agrees on dates.
function BT.Now()
  if GetServerTime then
    local ok, t = pcall(GetServerTime)
    if ok and t then return t end
  end
  return time()
end

-- Cuts a string to at most n bytes without splitting a UTF-8 character.
function BT.Clip(s, n)
  s = tostring(s or "")
  if #s <= n then return s end
  local cut = n
  while cut > 0 do
    local b = s:byte(cut + 1)
    if not b or b < 0x80 or b >= 0xC0 then break end
    cut = cut - 1
  end
  return s:sub(1, cut)
end

function BT.Trim(s)
  return ((tostring(s or "")):gsub("^%s+", ""):gsub("%s+$", ""))
end

function BT.ClassHex(classFile)
  local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if not c then return "|cffffffff" end
  return string.format("|cff%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
end

function BT.After(sec, fn)
  C_Timer.After(sec, function()
    local ok, err = pcall(fn)
    if not ok then BT.Err("timer", err) end
  end)
end

-- ---------------------------------------------------------------------------
--  Guild membership
-- ---------------------------------------------------------------------------
function BT.GuildName()
  local g = GetGuildInfo and GetGuildInfo("player")
  return g
end

-- Exact name match (case-insensitive): "Not Blacktide" is not Blacktide.
function BT.GuildCfgByName(g)
  if type(g) ~= "string" then return nil end
  local lg = BT.Trim(g):lower()
  if lg == "" then return nil end
  for _, cfg in pairs(BT.Config.guilds) do
    for _, m in ipairs(cfg.names or {}) do
      if lg == m:lower() then return cfg end
    end
  end
  return nil
end

function BT.SameGuild(a, b)
  return type(a) == "string" and type(b) == "string" and BT.Trim(a):lower() == BT.Trim(b):lower()
end

-- Only the guilds listed in Config.guilds (Blacktide and its allied guilds)
-- get the addon. Anyone else (no guild, or another guild) only sees the
-- "ask to join" window. To bring a new allied guild in, add its block to
-- Config.guilds.
local generic = {}
function BT.MyGuildCfg()
  local g = BT.GuildName()
  local cfg = BT.GuildCfgByName(g)
  if cfg then return cfg end
  -- a guild that accepted the BBG Community invitation (see Network.lua)
  if g and BT.Network and BT.Network.IsApproved() then
    if not generic[g] then
      generic[g] = setmetatable({ key = (g:gsub("%^", " ")), displayName = g, generic = true, theme = false, welcomeTitle = false },
        { __index = BT.Config.guilds.blacktide })
    end
    return generic[g]
  end
  return nil
end

-- Guild info arrives a few seconds after login: true while it is still unknown.
function BT.GuildLoading()
  return IsInGuild and IsInGuild() and not BT.GuildName()
end

-- ---------------------------------------------------------------------------
--  Full names ("Aldric Thorne"): what the member set in the addon, else
--  their roleplay name (Total RP 3 / MRP / XRP), else the character name.
-- ---------------------------------------------------------------------------
local function stripCodes(s)
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", "")
  return BT.Trim(s)
end

-- Roleplay name from Total RP 3, or from any MSP addon (Kinship RP, MRP,
-- XRP...). Every call is protected: a roleplay addon that errors on a name
-- must never break our windows. Results are cached for a minute.
local rpCache = {}

local function realmSuffix()
  local r = GetNormalizedRealmName and GetNormalizedRealmName()
  if (not r or r == "") and GetRealmName then r = (GetRealmName() or ""):gsub("[%s%-]", "") end
  if r and r ~= "" then return r end
  return nil
end

local function lookupRP(name)
  local realm = realmSuffix()
  local id = realm and (name .. "-" .. realm) or nil
  -- Total RP 3
  local trp = AddOn_TotalRP3 and AddOn_TotalRP3.Player
  if id and trp and trp.CreateFromCharacterID then
    local ok, p = pcall(trp.CreateFromCharacterID, id)
    if ok and p and p.GetRoleplayingName then
      local ok2, n = pcall(p.GetRoleplayingName, p)
      if ok2 and type(n) == "string" then
        n = stripCodes(n)
        if n ~= "" and n ~= name then return n end
      end
    end
  end
  -- MSP (Kinship RP, MRP, XRP): own profile in msp.my, others in msp.char
  if msp then
    local na
    if BT.IsMe and BT.IsMe(name) and type(msp.my) == "table" then na = msp.my.NA end
    if not na and id and msp.char then
      local ok, c = pcall(function() return msp.char[id] end)
      if ok and type(c) == "table" and type(c.field) == "table" then na = c.field.NA end
    end
    if type(na) == "string" then
      na = stripCodes(na)
      if na ~= "" and na ~= name then return na end
    end
  end
  return nil
end

function BT.RPName(name)
  if type(name) ~= "string" or name == "" or name == "?" then return nil end
  local now = GetTime()
  local c = rpCache[name]
  if c and now - c.t < 60 then return c.v end
  local ok, v = pcall(lookupRP, name)
  v = (ok and v) and BT.Clip(v, 40) or nil
  rpCache[name] = { v = v, t = now }
  return v
end

-- Full roleplay profile (MSP fields: Kinship RP, MRP, XRP; Total RP 3 shares
-- them too with MSP users). Unknown fields are left out.
local RP_FIELDS = { "NA", "NT", "NI", "AG", "RA", "RC", "AH", "AW", "AE", "HH", "HB", "MO", "CU", "DE" }
function BT.RPFields(name)
  local out = {}
  if type(name) ~= "string" or name == "" then return out end
  pcall(function()
    local f
    if BT.IsMe(name) and msp and type(msp.my) == "table" then
      f = msp.my
    elseif msp and msp.char then
      local realm = realmSuffix()
      if realm then
        local c = msp.char[name .. "-" .. realm]
        f = type(c) == "table" and c.field or nil
      end
    end
    if type(f) == "table" then
      for _, k in ipairs(RP_FIELDS) do
        local v = f[k]
        if type(v) == "string" then
          v = stripCodes(v)
          if v ~= "" then out[k] = v end
        end
      end
    end
  end)
  if not out.NA then out.NA = BT.RPName(name) end
  return out
end

-- Ask the player's RP addon for their profile (answer arrives a bit later).
function BT.RequestRP(name)
  local realm = realmSuffix()
  if not realm or not msp or not msp.Request or BT.IsMe(name) then return end
  pcall(msp.Request, msp, name .. "-" .. realm, RP_FIELDS)
end

-- Name to show: the roleplay name (Total RP 3 / Kinship RP / MRP / XRP) when there is one,
-- otherwise the character's own two names.
function BT.MyFullName()
  return BT.RPName(BT.me) or BT.me or "?"
end

function BT.FullName(name)
  if not name then return "?" end
  return BT.RPName(name) or name
end

function BT.InGuild()
  return BT.MyGuildCfg() ~= nil
end

-- "Name-Realm" of this character, as used by Config.officerExceptions.
function BT.SelfId()
  local n = UnitName and UnitName("player") or "?"
  local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or ""
  if (not realm or realm == "") and GetRealmName then realm = (GetRealmName() or ""):gsub("[%s%-]", "") end
  return tostring(n) .. "-" .. tostring(realm or "")
end

-- Testing bypass: only for THIS client, only while "/bt debug officer" is on,
-- only for a full "Name-Realm" listed in Config. Never used for other players.
local function selfException()
  local list = BT.Config.officerExceptions
  if not list or not BT.db or not BT.db.debugOfficer then return false end
  return list[BT.SelfId()] == true
end

-- Officer rank limit of my guild (also for guilds not approved yet, so their
-- officers can accept the community invitation).
local function maxRank()
  local cfg = BT.GuildCfgByName(BT.GuildName())
  return (cfg and cfg.officerMaxRank) or 1
end

function BT.IsOfficerSelf()
  if selfException() then return true end
  if not BT.GuildName() then return false end
  local _, _, rankIndex = GetGuildInfo("player")
  return rankIndex ~= nil and rankIndex <= maxRank()
end

-- Officer status of another player is taken from the server-provided roster,
-- so it cannot be faked through addon messages (no exceptions here).
function BT.IsOfficerName(name)
  if not BT.GuildName() or type(name) ~= "string" then return false end
  local r = BT.roster[BT.Short(name)]
  return r ~= nil and r.rankIndex ~= nil and r.rankIndex <= maxRank()
end

-- ---------------------------------------------------------------------------
--  Text from other players
--  SafeText: every "|" is escaped, so links, colors and textures show as
--  plain text. SafeName: "|" removed (names never need it), trimmed, clipped.
-- ---------------------------------------------------------------------------
function BT.SafeText(s, max)
  s = tostring(s or ""):gsub("%c", " ")
  if max then s = BT.Clip(s, max) end
  return (s:gsub("|", "||"))
end

function BT.SafeName(s, max)
  s = BT.Trim((tostring(s or ""):gsub("[|%c]", "")))
  return BT.Clip(s, max or 40)
end

-- Key for a player from another realm: "Name-Realm" (realm without spaces
-- or dashes, as chat senders give it). Used by Comms and Network so a
-- cross-realm "Bob-Other" never shares a key with a same-realm "Bob".
function BT.SenderKey(name, realm)
  if realm and realm ~= "" then
    name = tostring(name) .. "-" .. tostring(realm):gsub("[%s%-]", "")
  end
  return BT.SafeName(name, 60)
end

-- Where to whisper a guildmate: their full roster name, so a guildmate on a
-- connected realm is not confused with a same-named player on mine.
function BT.WhisperTarget(name)
  local r = name and BT.roster[name]
  return (r and r.full) or name
end

-- Keeps a table to at most `max` entries, dropping the ones with the lowest
-- `ageKey` (oldest first). `keep(k, v)` may protect entries.
function BT.CapTable(t, max, ageKey, keep)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  if n <= max then return end
  local all = {}
  for k, v in pairs(t) do
    if not (keep and keep(k, v)) then all[#all + 1] = { k = k, t = (type(v) == "table" and tonumber(v[ageKey or "t"])) or 0 } end
  end
  table.sort(all, function(a, b) return a.t < b.t end)
  for i = 1, math.min(#all, n - max) do t[all[i].k] = nil end
end

-- ---------------------------------------------------------------------------
--  Roster cache
-- ---------------------------------------------------------------------------
local lastRosterRequest = 0
function BT.RequestRoster(force)
  local now = GetTime()
  if not force and now - lastRosterRequest < 15 then return end
  lastRosterRequest = now
  if C_GuildInfo and C_GuildInfo.GuildRoster then
    C_GuildInfo.GuildRoster()
  elseif GuildRoster then
    GuildRoster()
  end
end

function BT.RebuildRoster()
  local n = GetNumGuildMembers and GetNumGuildMembers() or 0
  local r, full = {}, {}
  local myGuid = UnitGUID and UnitGUID("player")
  for i = 1, n do
    local name, rank, rankIndex, level, classLoc, zone, _, _, online, status, classFile, _, _, _, _, _, guid = GetGuildRosterInfo(i)
    if name and guid and guid == myGuid then BT.SetMe(BT.Short(name)) end
    if name then
      local short = BT.Short(name)
      r[short] = {
        name = short, rank = rank, rankIndex = rankIndex, level = level or 0,
        classLoc = classLoc, class = classFile, zone = zone,
        online = online and true or false, status = status,
        full = name,   -- as the server gives it ("Name" or "Name-Realm"): whisper target
      }
      -- "Name-Realm" as the server gives it: lets Comms recognise guildmates
      -- from a connected realm (their realm is kept in the sender name)
      if name:find("-", 1, true) then full[name:lower()] = short end
    end
  end
  BT.roster = r
  BT.rosterFull = full
  BT.rosterCount = n
end

BT.On("GUILD_ROSTER_UPDATE", function()
  BT.RebuildRoster()
end)

-- ============================================================================
--  Login
-- ============================================================================
BT.On("PLAYER_LOGIN", function()
  BT.me = UnitName("player")
  BT.ResolveMe()
  BT.After(3, function() BT.RequestRoster(true) end)
  BT.After(2, function() BT.Print(BT.Lf("loaded", BT.Config.version)) end)
  BT.After(10, function()
    if not BT.InGuild() and not (IsInGuild and IsInGuild()) then BT.Print(BT.L.not_in_guild) end
  end)
end)

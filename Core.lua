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

function BT.Short(name)
  if not name then return "?" end
  if Ambiguate then return Ambiguate(name, "none") end
  return (name:gsub("%-.*$", ""))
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

function BT.GuildCfgByName(g)
  if not g then return nil end
  local lg = g:lower()
  for _, cfg in pairs(BT.Config.guilds) do
    for _, m in ipairs(cfg.nameMatch) do
      if lg:find(m, 1, true) then return cfg end
    end
  end
  return nil
end

function BT.MyGuildCfg()
  return BT.GuildCfgByName(BT.GuildName())
end

function BT.InGuild()
  return BT.MyGuildCfg() ~= nil
end

function BT.IsOfficerSelf()
  local cfg = BT.MyGuildCfg()
  if not cfg then return false end
  local _, _, rankIndex = GetGuildInfo("player")
  return rankIndex ~= nil and rankIndex <= cfg.officerMaxRank
end

-- Officer status of another player is taken from the server-provided roster,
-- so it cannot be faked through addon messages.
function BT.IsOfficerName(name)
  local cfg = BT.MyGuildCfg()
  if not cfg then return false end
  local r = BT.roster[BT.Short(name)]
  return r ~= nil and r.rankIndex ~= nil and r.rankIndex <= cfg.officerMaxRank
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
  local r = {}
  for i = 1, n do
    local name, rank, rankIndex, level, classLoc, zone, _, _, online, status, classFile = GetGuildRosterInfo(i)
    if name then
      local short = BT.Short(name)
      r[short] = {
        name = short, rank = rank, rankIndex = rankIndex, level = level or 0,
        classLoc = classLoc, class = classFile, zone = zone,
        online = online and true or false, status = status,
      }
    end
  end
  BT.roster = r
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
  BT.After(3, function() BT.RequestRoster(true) end)
  BT.After(2, function() BT.Print(BT.Lf("loaded", BT.Config.version)) end)
  BT.After(10, function()
    if not BT.InGuild() then BT.Print(BT.L.not_in_guild) end
  end)
end)

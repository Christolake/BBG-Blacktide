local ADDON, BT = ...
-- ============================================================================
--  Raid boss kills: a banner for the whole guild when the guild's raid kills
--  a boss.
--
--  How a kill is seen:
--   1. The game's own events (ENCOUNTER_END with success, BOSS_KILL).
--   2. When this client sends none of those in an instance (some don't), the
--      combat log: a unit the game showed as a world boss (boss frames,
--      target, mouseover) dies ("UNIT_DIED"). Once a raid instance has sent
--      encounter events, only those count there (no double kills).
--  A raid of the guild: most of its members are in my guild or the Company.
--
--  One banner per kill: everyone in the raid sees it at the same time, so each
--  client waits a moment at random and announces only if nobody did yet.
--  Wire (guild channel, Comms.lua):
--    RBK raid boss seconds members      (seconds 0 = not known)
-- ============================================================================
local K = {}
BT.BossKills = K
local L = BT.L

local SAME_KILL = 15 * 60       -- the same boss again within this = the same kill
local WAIT_MIN, WAIT_MAX = 0.3, 2.5

local seen = {}                 -- lower(boss) -> time of the last banner
local pending = {}              -- lower(boss) -> true while waiting to announce
local bosses = {}               -- GUID -> name: world bosses seen this fight
local started                   -- GetTime() when the encounter began (seconds)

local function now() return BT.Now() end
local function key(boss) return type(boss) == "string" and boss:lower() or nil end
local function recent(boss)
  local t = seen[key(boss)]
  return t ~= nil and now() - t < SAME_KILL
end
local function clean(v, n)
  if v == nil or (issecretvalue and issecretvalue(v)) then return "" end
  return BT.Clip((tostring(v):gsub("[%c|%^]", " ")), n or 60)
end

-- the raid I'm in belongs to my guild / Company: the members it has (or nil)
function K.GuildRaid()
  if not IsInRaid or not IsInRaid() then return nil end
  local total, mine = GetNumGroupMembers and GetNumGroupMembers() or 0, 0
  local guild = BT.GuildName()
  if not guild or total < 2 then return nil end
  for i = 1, total do
    local g = GetGuildInfo and GetGuildInfo("raid" .. i)
    if g and (BT.SameGuild(g, guild) or (BT.IsSisterGuild and BT.IsSisterGuild(g))) then mine = mine + 1 end
  end
  return mine > total / 2 and mine or nil
end

local function instance()
  local name, kind, _, _, _, _, _, map = GetInstanceInfo()
  if kind ~= "raid" then return nil end
  return name, map
end

-- show the banner (my own kill or one a guildmate announced)
function K.Show(raid, boss, seconds, members, from)
  if recent(boss) then return false end
  seen[key(boss)] = now()
  pending[key(boss)] = nil
  local text = BT.Lf("boss_kill_text", boss, raid ~= "" and raid or "?")
  if (tonumber(seconds) or 0) > 0 then
    text = text .. "  ·  " .. BT.Lf("boss_kill_time", math.floor(seconds / 60), seconds % 60)
  end
  if (tonumber(members) or 0) > 0 then text = text .. "  ·  " .. BT.Lf("boss_kill_members", members) end
  BT.Alerts.Push({ title = L.boss_kill_title, text = text, sound = "boss", theme = "EPIC", kind = "boss" })
  return true
end

-- I saw the kill: announce it after a moment unless somebody did first
function K.Killed(boss, seconds)
  local raid = instance()
  if not raid or type(boss) ~= "string" or boss == "" then return false end
  local members = K.GuildRaid()
  if not members or recent(boss) or pending[key(boss)] then return false end
  pending[key(boss)] = true
  seconds = math.max(0, math.floor(tonumber(seconds) or 0))
  BT.After(WAIT_MIN + math.random() * (WAIT_MAX - WAIT_MIN), function()
    if not pending[key(boss)] then return end           -- somebody announced it meanwhile
    if K.Show(raid, boss, seconds, members) then
      BT.Comms.Broadcast("RBK", clean(raid), clean(boss), tostring(seconds), tostring(members))
    end
  end)
  return true
end

BT.Comms.On("RBK", function(sender, dist, gk, raid, boss, seconds, members)
  if dist ~= "GUILD" or BT.IsMe(sender) or not BT.roster[BT.Short(sender)] then return end
  if not BT.Security.Budget("bk:" .. sender, 6, 600) then return end
  boss = clean(boss)
  if boss == "" then return end
  local s = tonumber(seconds) or 0
  local m = tonumber(members) or 0
  K.Show(clean(raid), boss, (s >= 0 and s < 36000) and math.floor(s) or 0, (m >= 0 and m <= 40) and math.floor(m) or 0, sender)
end)

-- ---------------------------------------------------------------------------
--  Seeing it
-- ---------------------------------------------------------------------------
local function encountersSent(map)
  return map and BT.db and BT.db.encounterMaps and BT.db.encounterMaps[map] == true
end
local function remember(unit)
  local ok, guid = pcall(UnitGUID, unit)
  if not ok or not guid or (issecretvalue and issecretvalue(guid)) then return end
  local okC, class = pcall(UnitClassification, unit)
  if okC and class == "worldboss" and not (UnitIsPlayer and UnitIsPlayer(unit)) then
    local okN, name = pcall(UnitName, unit)
    if okN and type(name) == "string" and not (issecretvalue and issecretvalue(name)) then
      bosses[guid] = name
      started = started or GetTime()
    end
  end
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL", "INSTANCE_ENCOUNTER_ENGAGE_UNIT",
  "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do
  pcall(f.RegisterEvent, f, e)
end
-- Some clients (like this one) forbid addons the combat log: even trying
-- raises ADDON_ACTION_FORBIDDEN (as in Bounty.lua). Only where allowed.
if CombatLogGetCurrentEventInfo and issecretvalue == nil then pcall(f.RegisterEvent, f, "COMBAT_LOG_EVENT_UNFILTERED") end
f:SetScript("OnEvent", function(_, event, ...)
  if not BT.db then return end
  if event == "ENCOUNTER_START" then
    local _, map = instance()
    if map then BT.db.encounterMaps = BT.db.encounterMaps or {}; BT.db.encounterMaps[map] = true end
    started = GetTime()
  elseif event == "ENCOUNTER_END" then
    local _, name, _, _, success = ...
    if success == 1 then K.Killed(name, started and GetTime() - started) end
    started = nil
  elseif event == "BOSS_KILL" then
    local _, name = ...
    K.Killed(name, started and GetTime() - started)
  elseif event == "PLAYER_ENTERING_WORLD" then
    wipe(bosses); started = nil
  elseif event == "PLAYER_REGEN_ENABLED" then
    -- out of combat: a wipe or the end of the fight; the next pull starts over
    if not next(bosses) then started = nil end
  else
    local _, map = instance()
    if not map or encountersSent(map) then return end       -- the game's events are enough here
    if event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" then
      for i = 1, 5 do remember("boss" .. i) end
    elseif event == "PLAYER_TARGET_CHANGED" then remember("target")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then remember("mouseover")
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" and CombatLogGetCurrentEventInfo then
      local _, sub, _, _, _, _, _, destGUID = CombatLogGetCurrentEventInfo()
      if sub == "UNIT_DIED" and destGUID and bosses[destGUID] then
        local name = bosses[destGUID]
        bosses[destGUID] = nil
        K.Killed(name, started and GetTime() - started)
        if not next(bosses) then started = nil end
      end
    end
  end
end)

-- Settings > Guild alerts: the example
function K.Preview()
  BT.Alerts.Push({ title = L.boss_kill_title, text = BT.Lf("boss_kill_text", "Onyxia", "Onyxia's Lair") .. "  ·  "
    .. BT.Lf("boss_kill_time", 3, 42) .. "  ·  " .. BT.Lf("boss_kill_members", 38), sound = "boss", theme = "EPIC", kind = "boss", test = true })
end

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
--  Wire (guild and Company channels, Comms.lua):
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
  if mine > total / 2 then return mine,total end
end

local function instance()
  local name, kind, _, _, _, _, _, map = GetInstanceInfo()
  if kind ~= "raid" then return nil end
  return name, map
end

local function symbol(name)
  return "|TInterface\\AddOns\\"..ADDON.."\\Media\\boss"..name..":16:16:0:1|t "
end
local function banner(raid, boss, seconds, members, total, localKill)
  local headline = BT.Lf("boss_kill_text", boss, raid ~= "" and raid or "?")
  local details = {}
  local icons = {}
  if (tonumber(seconds) or 0) > 0 then
    details[#details+1] = BT.Lf("boss_kill_time", math.floor(seconds / 60), seconds % 60)
    icons[#icons+1]=symbol("Clock")..details[#details]
  end
  if members and members>0 then
    details[#details+1] = total and BT.Lf("boss_kill_count",members,total) or BT.Lf("boss_kill_members",members)
    icons[#icons+1]=symbol("Group")..members..(total and "/"..total or "")
  end
  if localKill and BT.RaidProgress and BT.RaidProgress.VictoryTeam then
    local ok,team,leader=pcall(BT.RaidProgress.VictoryTeam,raid)
    if ok and team then
      details[#details+1]=clean(team)
      icons[#icons+1]=clean(team)
      if leader then
        details[#details+1]=BT.Lf("boss_leader",clean(leader))
        icons[#icons+1]=details[#details]
      end
    end
  end
  local extra=table.concat(details,"  ·  ")
  local text=boss..(raid~="" and "  ·  "..raid or "")
  if #icons>0 then text=text..(BT.db.bossCompact and "  ·  " or "\n")..table.concat(icons,"    ") end
  return {title=L.boss_kill_title,text=text,chat=headline..(extra~="" and "  ·  "..extra or ""),sound="boss",theme="EPIC",
    kind="boss",portraitName=localKill and boss or nil}
end

-- A remote report can deduplicate the display, never cancel local delivery.
local remote = {}
local function displayKey(raid, boss)
  return (BT.GuildName() or "").."|"..clean(raid):lower().."|"..clean(boss):lower()
end
function K.Show(raid, boss, seconds, members, total)
  if recent(boss) then return false end
  local localKill=pending[key(boss)]~=nil
  seen[key(boss)] = now()
  pending[key(boss)] = nil
  local copy = remote[displayKey(raid,boss)]
  if not copy or now()-copy.at >= 30 then
    BT.Alerts.Push(banner(raid,boss,seconds,members,total,localKill))
  elseif copy.chatOnly then
    -- The chat copy arrived first. Keep the local banner without a second line.
    local alert = banner(raid,boss,seconds,members,total,localKill)
    alert.bannerOnly = true
    BT.Alerts.Push(alert)
  end
  return true
end

-- I saw the kill: announce it after a moment unless somebody did first
function K.Killed(boss, seconds)
  local raid = instance()
  if not raid or type(boss) ~= "string" or boss == "" then return false end
  local members,total = K.GuildRaid()
  if not members or recent(boss) or pending[key(boss)] then return false end
  local guild = BT.GuildName()
  pending[key(boss)] = true
  seconds = math.max(0, math.floor(tonumber(seconds) or 0))
  BT.After(WAIT_MIN + math.random() * (WAIT_MAX - WAIT_MIN), function()
    if not pending[key(boss)] then return end           -- somebody announced it meanwhile
    if BT.GuildName() ~= guild then pending[key(boss)] = nil; return end
    if K.Show(raid, boss, seconds, members,total) then
      BT.Comms.Broadcast("RBK", clean(raid), clean(boss), tostring(seconds), tostring(members),tostring(total))
      if BT.HasSisterGuild() then
        BT.Comms.Fleet("RBK", clean(raid), clean(boss), tostring(seconds), tostring(members),tostring(total))
      end
    end
  end)
  return true
end

BT.Comms.On("RBK", function(sender, dist, gk, raid, boss, seconds, members, total)
  total=tonumber(total)
  if not total or total%1~=0 or total>40 or total<2 or not tonumber(members)
    or total<tonumber(members) or total>=2*tonumber(members) then total=nil end
  if dist == "CHANNEL" then
    local guild = BT.Alerts.BossSource(dist)
    if not guild or BT.IsMe(sender) then return end
    local s, m = tonumber(seconds), tonumber(members)
    if type(raid)~="string" or type(boss)~="string" or raid=="" or boss==""
      or clean(raid)~=raid or clean(boss)~=boss or not s or s%1~=0 or s<0 or s>=36000
      or not m or m%1~=0 or m<1 or m>40 then return end
    if recent(boss) or pending[key(boss)] or not BT.Security.Budget("bk_company:"..sender,6,600) then return end
    local id = displayKey(raid,boss)
    local t = now()
    for k,copy in pairs(remote) do if t-copy.at>=30 then remote[k]=nil end end
    if remote[id] or not BT.Security.Budget("bk_company_all",20,600) then return end
    local alert = banner(raid,boss,s,m,total)
    BT.Alerts.CompanyBoss(guild,alert)
    remote[id]={at=t,chatOnly=alert.chatOnly}
    return
  end
  if dist ~= "GUILD" or BT.IsMe(sender) or not BT.roster[BT.Short(sender)] then return end
  if not BT.Security.Budget("bk:" .. sender, 6, 600) then return end
  boss = clean(boss)
  if boss == "" then return end
  local s = tonumber(seconds) or 0
  local m = tonumber(members) or 0
  K.Show(clean(raid), boss, (s >= 0 and s < 36000) and math.floor(s) or 0, (m >= 0 and m <= 40) and math.floor(m) or 0, total)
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
  local alert=banner("Onyxia's Lair","Onyxia",222,38,40)
  alert.test=true
  BT.Alerts.Push(alert)
end

-- One local exercise only. Never call K.Killed, K.Show or the loot controller.
local trial
local function showTrial(t,seconds)
  local alert=banner(t.zone,t.name,seconds,8,10)
  alert.sampleId=t.guid
  BT.Alerts.RaidSample(alert)
end
local function stopTrial()
  trial=nil
  BT.Alerts.StopRaidSample()
end
function K.Trial(cmd)
  cmd=(cmd or ""):lower()
  if cmd=="stop" then stopTrial(); BT.Print(L.raid_test_stop); return end
  if cmd=="gain" or cmd=="spend" then
    trial=nil
    local delta=cmd=="gain" and 5 or -20
    BT.Alerts.RaidSample(BT.Alerts.BalanceBanner(delta,25+delta))
    return
  end
  if cmd~="boss" and cmd~="fight" then
    local rows={}
    for _,key in ipairs({"boss","fight","gain","spend","stop"}) do
      local action=key
      rows[#rows+1]={text=L["raid_test_"..key],onClick=function() K.Trial(action) end}
    end
    BT.UI.Menu(L.raid_test_menu,rows)
    return
  end
  if InCombatLockdown() then BT.Print(L.raid_test_busy);return end
  if not BT.db.alerts or not BT.Alerts.KindOn("boss") then BT.Print(L.raid_test_disabled);return end
  local guid,name=BT.U(UnitGUID,"target"),BT.U(UnitName,"target")
  if not guid or not name or BT.U(UnitIsPlayer,"target")~=false or BT.U(IsInInstance)~=false
    or (cmd=="fight" and (not BT.U(UnitCanAttack,"player","target") or BT.U(UnitIsDeadOrGhost,"target")~=false)) then
    BT.Print(L.raid_test_target);return
  end
  stopTrial()
  local t={guid=guid,name=clean(name),zone=clean(BT.U(GetRealZoneText))}
  BT.Alerts.CaptureSample(guid)
  if cmd=="boss" then showTrial(t,42);return end
  trial=t
  BT.Print(BT.Lf("raid_test_ready",t.name))
  BT.After(300,function()
    if trial==t then trial=nil; BT.Print(L.raid_test_cancelled) end
  end)
end

local function observe(event,unit)
  local t=trial
  if not t or (event=="UNIT_HEALTH" and unit~="target") then return end
  if not t.duration then
    local guid,now=BT.U(UnitGUID,"target"),GetTime()
    if (guid and guid~=t.guid) or (not guid and not t.start) then
      trial=nil; BT.Print(L.raid_test_cancelled);return
    end
    if guid then
      t.lost=nil
      if event=="PLAYER_REGEN_DISABLED" then t.ended=nil end
      if event=="PLAYER_REGEN_DISABLED" or BT.U(UnitAffectingCombat,"player") then
        t.start=t.start or now
      end
      if not t.start then return end
      if not BT.U(UnitIsDeadOrGhost,"target") and (not UnitHealth or BT.U(UnitHealth,"target")~=0) then
        if event=="PLAYER_REGEN_ENABLED" then t.ended=now end
        return
      end
    else
      -- The client can clear the dead target before its last health update.
      -- Only a local preview can use combat ending as corroboration.
      t.lost=t.lost or now
      if event=="PLAYER_REGEN_ENABLED" then t.ended=now end
      if not t.ended then return end
      if math.abs(t.ended-t.lost)>2 then trial=nil;BT.Print(L.raid_test_cancelled);return end
    end
    t.duration=math.max(1,math.floor(math.min(t.ended or now,t.lost or now)-t.start+.5))
  end
  if BT.db.alertHideCombat and InCombatLockdown() then
    if event=="PLAYER_REGEN_ENABLED" then
      BT.After(.1,function() if trial==t then observe("RECHECK") end end)
    end
    return
  end
  trial=nil
  showTrial(t,t.duration)
end
for _,event in ipairs({"PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","PLAYER_TARGET_CHANGED","UNIT_HEALTH"}) do
  BT.On(event,observe)
end
BT.On("PLAYER_DEAD",function() trial=nil end)
BT.On("PLAYER_LEAVING_WORLD",function() trial=nil end)

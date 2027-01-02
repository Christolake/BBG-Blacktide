-- Raid boss kills (the real BossKills.lua): only the guild's raid, one banner
-- per kill however many clients see it, the combat log when the game sends no
-- encounter events, and what guildmates announce.
local handlers, sent, alerts, timers, fleet = {}, {}, {}, {}, {}
local frame,events=nil,{}
local B = {
  On=function(event,fn) events[event]=fn end,
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, ...) local t = { k }; for _, v in ipairs({ ... }) do t[#t + 1] = tostring(v) end; return table.concat(t, ":") end,
  Clip = function(s, n) return s:sub(1, n) end,
  Now = function() return 5000 end,
  After = function(_, fn) timers[#timers + 1] = fn end,
  Comms = { On = function(k, f) handlers[k] = f end, Broadcast = function(k, ...) sent[#sent + 1] = { k, ... } end },
  Alerts = { Push = function(a) alerts[#alerts + 1] = a end },
  Security = { Budget = function() return true end },
  GuildName = function() return "Blacktide" end,
  HasSisterGuild = function() return true end,
  SameGuild = function(a, b) return a == b end,
  IsSisterGuild = function(g) return g == "The Tide Rises" end,
  IsMe = function(n) return n == "Me" end,
  Short = function(n) return n end,
  roster = { Me = {}, Mate = {} },
  db = {},
}
B.Comms.Fleet=function(...) fleet[#fleet+1]={...} end
B.Alerts.BossSource=function() return "The Tide Rises" end
B.Alerts.CompanyBoss=function(g,a) a.guild=g; B.Alerts.Push(a) end
local raidGuilds = { "Blacktide", "Blacktide", "The Tide Rises", "Strangers" }
local old = { CreateFrame, IsInRaid, GetNumGroupMembers, GetGuildInfo, GetInstanceInfo, GetTime, UnitGUID,
  UnitClassification, UnitName, UnitIsPlayer, CombatLogGetCurrentEventInfo }
CreateFrame = function()
  frame = { RegisterEvent = function() end, SetScript = function(self, _, fn) self.fn = fn end }
  return frame
end
IsInRaid = function() return true end
GetNumGroupMembers = function() return #raidGuilds end
GetGuildInfo = function(unit) return raidGuilds[tonumber(unit:match("%d+"))] end
local inRaid = true
GetInstanceInfo = function() if inRaid then return "Onyxia's Lair", "raid", 0, "", 40, 0, false, 249 end return "Orgrimmar", "none" end
local clock = 100
GetTime = function() return clock end
local units = {}
UnitGUID = function(u) return units[u] and units[u].guid end
UnitClassification = function(u) return units[u] and units[u].class end
UnitName = function(u) return units[u] and units[u].name end
UnitIsPlayer = function() return false end
local cleu
CombatLogGetCurrentEventInfo = function() return unpack(cleu) end
-- a client with secret values forbids the combat log: never even registered
local registered = {}
local realCreate = CreateFrame
CreateFrame = function() return { RegisterEvent = function(_, e) registered[e] = true end, SetScript = function() end } end
issecretvalue = function() return false end
assert(loadfile("BossKills.lua"))("Blacktide", { db = {}, L = B.L, Lf = B.Lf, On = function() end, Comms = B.Comms, Alerts = B.Alerts })
issecretvalue = nil
check(registered.ENCOUNTER_END and not registered.COMBAT_LOG_EVENT_UNFILTERED, "boss kills: no combat log where the client forbids it")
CreateFrame = realCreate
assert(loadfile("BossKills.lua"))("Blacktide", B)
local K = B.BossKills
local function test(ok, label) check(ok, "boss kills: " .. label) end
local function fire(e, ...) frame.fn(frame, e, ...) end
local function run() local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end end

test(K.GuildRaid() == 3, "most of the raid is the Company: counted")
raidGuilds = { "Blacktide", "Strangers", "Strangers", "Strangers" }
test(K.GuildRaid() == nil and not K.Killed("Onyxia", 60), "a pug with a guildmate: nothing")
raidGuilds = { "Blacktide", "Blacktide", "The Tide Rises", "Strangers" }

-- the game's events: one banner, one message, after a short random wait
B.RaidProgress={VictoryTeam=function() return "Red","Lead" end}
fire("ENCOUNTER_START", 1084, "Onyxia", 9, 40)
clock = clock + 222
fire("ENCOUNTER_END", 1084, "Onyxia", 9, 40, 1)
fire("BOSS_KILL", 1084, "Onyxia")
test(#alerts == 0 and #timers == 1, "waits a moment before announcing (BOSS_KILL adds nothing)")
run()
test(#alerts == 1 and alerts[1].title == "boss_kill_title" and alerts[1].kind == "boss" and alerts[1].text:find("3:42", 1, true), "banner with the fight time")
test(#sent == 1 and sent[1][1] == "RBK" and sent[1][3] == "Onyxia" and sent[1][4] == "222" and sent[1][5] == "3", "the guild is told")
test(B.db.encounterMaps[249] == true, "this raid sends encounter events: noted")
test(#fleet==1 and table.concat(fleet[1],"|")==table.concat(sent[1],"|"), "same victory goes to the linked guild")
test(alerts[1].chat:find("boss_kill_count:3:4",1,true) and alerts[1].text:find("Red",1,true)
  and alerts[1].text:find("bossClock",1,true) and alerts[1].text:find("bossGroup",1,true)
  and alerts[1].text:find("3/4",1,true) and not alerts[1].chat:find("|T",1,true)
  and alerts[1].text:find("boss_leader:Lead",1,true) and alerts[1].portraitName=="Onyxia",
  "observed kill includes local team, confirmed leader and actual group size")

-- another client announced it first: mine is dropped
test(K.Killed("Nefarian", 300), "a new kill waits")
handlers.RBK("Mate", "GUILD", "k", "Onyxia's Lair", "Nefarian", "301", "30")
run()
test(#alerts == 2 and #sent == 1, "the guildmate's banner shows once and mine is not sent")
handlers.RBK("Mate", "GUILD", "k", "Onyxia's Lair", "Nefarian", "301", "30")
test(#alerts == 2, "the same kill twice: one banner")
handlers.RBK("Stranger", "GUILD", "k", "Raid", "Ragnaros", "1", "1")
handlers.RBK("Mate", "WHISPER", "k", "Raid", "Ragnaros", "1", "1")
test(#alerts == 2, "only guildmates, only on the guild channel")

-- no encounter events in this instance: the combat log
B.db.encounterMaps = {}
units.target = { guid = "Creature-0-1-1-1-1-10184-1", class = "worldboss", name = "Ragnaros" }
fire("PLAYER_TARGET_CHANGED")
units.mouseover = { guid = "Creature-0-1-1-1-1-999-2", class = "elite", name = "Trash" }
fire("UPDATE_MOUSEOVER_UNIT")
cleu = { 0, "UNIT_DIED", false, "", "", 0, 0, "Creature-0-1-1-1-1-999-2" }
fire("COMBAT_LOG_EVENT_UNFILTERED")
test(#timers == 0, "an elite that dies is not a boss")
cleu = { 0, "UNIT_DIED", false, "", "", 0, 0, "Creature-0-1-1-1-1-10184-1" }
fire("COMBAT_LOG_EVENT_UNFILTERED")
run()
test(#alerts == 3 and alerts[3].text:find("Ragnaros", 1, true) and sent[#sent][3] == "Ragnaros", "a world boss dying is a kill")
B.db.encounterMaps[249] = true
units.target = { guid = "Creature-0-1-1-1-1-11502-3", class = "worldboss", name = "Majordomo" }
fire("PLAYER_TARGET_CHANGED")
cleu = { 0, "UNIT_DIED", false, "", "", 0, 0, "Creature-0-1-1-1-1-11502-3" }
fire("COMBAT_LOG_EVENT_UNFILTERED")
test(#timers == 0, "where the game sends encounter events, the combat log is not used")

local before, broadcasts, reports = #alerts, #sent, #fleet
local function remote(boss,seconds,members)
  handlers.RBK("Ally","CHANNEL","k","Onyxia's Lair",boss,seconds or "150",members or "12")
end
remote("Bad|name")
remote("Invalid","-2")
remote("Invalid","30","41")
remote("Onyxia")
test(#alerts==before,"invalid reports and echoes of local kills stay silent")
remote("First")
remote("First")
test(#alerts==before+1 and alerts[#alerts].guild=="The Tide Rises" and alerts[#alerts].kind=="boss","one linked banner")
test(not alerts[#alerts].portraitName and not alerts[#alerts].text:find("boss_leader",1,true)
  and not alerts[#alerts].text:find("boss_kill_count",1,true),"old linked reports omit unknown details")
test(#sent==broadcasts and #fleet==reports,"receivers never rebroadcast reports")
K.Killed("First",150)
run()
test(#alerts==before+1 and #sent==broadcasts+1,"linked copy cannot cancel local transmission")
K.Killed("Second",155)
remote("Second")
run()
test(#alerts==before+2 and not alerts[#alerts].guild,"pending local observation takes priority")
B.Alerts.CompanyBoss=function(g,a) a.guild=g; a.chatOnly=true; B.Alerts.Push(a) end
remote("Third")
handlers.RBK("Mate","GUILD","k","Onyxia's Lair","Third","150","12")
test(#alerts==before+4 and alerts[#alerts].bannerOnly and not alerts[#alerts].guild,
  "a linked chat line keeps the local banner without repeating the chat line")
local oldGuild=B.GuildName
K.Killed("Fourth",120)
B.GuildName=function() return "The Tide Rises" end
local sentBefore=#sent
run()
test(#sent==sentBefore,"a pending victory never follows the player to another guild")
B.GuildName=oldGuild
inRaid = false
test(not K.Killed("Hogger", 10), "outside a raid instance: nothing")

do
  local saved={IsInInstance,UnitCanAttack,UnitIsDeadOrGhost,UnitAffectingCombat,InCombatLockdown,GetRealZoneText}
  local fighting,dead,player=false,false,false
  IsInInstance=function() return false end
  UnitCanAttack=function() return true end
  UnitIsDeadOrGhost=function() return dead end
  UnitAffectingCombat=function() return fighting end
  InCombatLockdown=function() return fighting end
  UnitIsPlayer=function() return player end
  GetRealZoneText=function() return "Field" end
  units.target={guid="Creature-1",name="Wolf"}
  local outgoing,linked=#sent,#fleet
  local samples,portrait={},nil
  B.U=function(fn,...) return fn(...) end
  B.Print=function() end
  B.db.alerts,B.db.alertHideCombat=true,true
  B.Alerts.KindOn=function() return true end
  B.Alerts.CaptureSample=function(id) portrait=id end
  B.Alerts.StopRaidSample=function() end
  B.Alerts.RaidSample=function(a) samples[#samples+1]=a end
  B.Alerts.BalanceBanner=function(d,b) return {delta=d,balance=b} end
  player=true; K.Trial("boss")
  test(#samples==0,"preview rejects player targets")
  player=false; K.Trial("boss")
  test(#samples==1 and portrait=="Creature-1" and samples[1].sampleId==portrait and
    samples[1].chat:find("Wolf:Field",1,true),"preview uses the selected creature")
  K.Trial("fight")
  fighting=true
  events.PLAYER_REGEN_DISABLED("PLAYER_REGEN_DISABLED")
  clock=clock+75
  dead=true
  events.UNIT_HEALTH("UNIT_HEALTH","target")
  test(#samples==1,"test waits while combat hides alerts")
  clock=clock+20
  fighting=false
  events.PLAYER_REGEN_ENABLED("PLAYER_REGEN_ENABLED")
  test(#samples==2 and samples[2].text:find("boss_kill_time:1:15",1,true),"timer ends at death, not after combat")
  dead=false; K.Trial("fight")
  units.target.guid="Creature-2"
  events.PLAYER_TARGET_CHANGED("PLAYER_TARGET_CHANGED")
  events.PLAYER_REGEN_DISABLED("PLAYER_REGEN_DISABLED")
  dead=true
  events.UNIT_HEALTH("UNIT_HEALTH","target")
  test(#samples==2,"a different creature cannot finish the exercise")
  K.Trial("gain"); K.Trial("spend"); run()
  test(#samples==4 and samples[3].balance==30 and samples[4].balance==5,"fixed examples need no real ledger")
  for _,lostFirst in ipairs({true,false}) do
    dead=false;units.target={guid="Creature-3",name="Wolf"}
    K.Trial("fight")
    fighting=true;events.PLAYER_REGEN_DISABLED("PLAYER_REGEN_DISABLED")
    clock=clock+10
    local n=#samples
    local function lose() units.target=nil;events.PLAYER_TARGET_CHANGED("PLAYER_TARGET_CHANGED") end
    if lostFirst then lose();clock=clock+1 end
    fighting=false;events.PLAYER_REGEN_ENABLED("PLAYER_REGEN_ENABLED")
    if not lostFirst then lose() end
    test(#samples==n+1 and samples[n+1].sampleId=="Creature-3" and samples[n+1].text:find("boss_kill_time:0:10",1,true),
      "cleared target and combat exit can arrive in either order")
  end
  test(#sent==outgoing and #fleet==linked,"all local exercises stay off both channels")
  IsInInstance,UnitCanAttack,UnitIsDeadOrGhost,UnitAffectingCombat,InCombatLockdown,GetRealZoneText=unpack(saved,1,6)
end

CreateFrame, IsInRaid, GetNumGroupMembers, GetGuildInfo, GetInstanceInfo, GetTime, UnitGUID,
  UnitClassification, UnitName, UnitIsPlayer, CombatLogGetCurrentEventInfo = unpack(old, 1, 11)

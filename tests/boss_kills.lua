-- Raid boss kills (the real BossKills.lua): only the guild's raid, one banner
-- per kill however many clients see it, the combat log when the game sends no
-- encounter events, and what guildmates announce.
local handlers, sent, alerts, timers = {}, {}, {}, {}
local frame
local B = {
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, ...) local t = { k }; for _, v in ipairs({ ... }) do t[#t + 1] = tostring(v) end; return table.concat(t, ":") end,
  Clip = function(s, n) return s:sub(1, n) end,
  Now = function() return 5000 end,
  After = function(_, fn) timers[#timers + 1] = fn end,
  Comms = { On = function(k, f) handlers[k] = f end, Broadcast = function(k, ...) sent[#sent + 1] = { k, ... } end },
  Alerts = { Push = function(a) alerts[#alerts + 1] = a end },
  Security = { Budget = function() return true end },
  GuildName = function() return "Blacktide" end,
  SameGuild = function(a, b) return a == b end,
  IsSisterGuild = function(g) return g == "The Tide Rises" end,
  IsMe = function(n) return n == "Me" end,
  Short = function(n) return n end,
  roster = { Me = {}, Mate = {} },
  db = {},
}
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
fire("ENCOUNTER_START", 1084, "Onyxia", 9, 40)
clock = clock + 222
fire("ENCOUNTER_END", 1084, "Onyxia", 9, 40, 1)
fire("BOSS_KILL", 1084, "Onyxia")
test(#alerts == 0 and #timers == 1, "waits a moment before announcing (BOSS_KILL adds nothing)")
run()
test(#alerts == 1 and alerts[1].title == "boss_kill_title" and alerts[1].kind == "boss" and alerts[1].text:find("3:42", 1, true), "banner with the fight time")
test(#sent == 1 and sent[1][1] == "RBK" and sent[1][3] == "Onyxia" and sent[1][4] == "222" and sent[1][5] == "3", "the guild is told")
test(B.db.encounterMaps[249] == true, "this raid sends encounter events: noted")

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

inRaid = false
test(not K.Killed("Hogger", 10), "outside a raid instance: nothing")

CreateFrame, IsInRaid, GetNumGroupMembers, GetGuildInfo, GetInstanceInfo, GetTime, UnitGUID,
  UnitClassification, UnitName, UnitIsPlayer, CombatLogGetCurrentEventInfo = unpack(old, 1, 11)

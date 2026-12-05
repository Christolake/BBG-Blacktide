-- Members without the addon read the other ship: the chat bridge (stand-alone: the real Network.lua)
local noop = function() end
local stub = function() return setmetatable({}, { __index = function() return noop end }) end
CreateFrame = stub
C_Timer = { After = noop, NewTicker = stub }
local clock = 100
GetTime = function() return clock end
GetNormalizedRealmName = function() if SIM_REALM then return "Realm" end end
GetRealmName = function() return SIM_REALM and "Realm" or "" end
hooksecurefunc = noop
UnitClass = function() return "Mage", "MAGE" end
local timers, sent, filter = {}, {}, nil
SendChatMessage = function(text, kind) sent[#sent + 1] = { text = text, kind = kind } end
ChatFrame_AddMessageEventFilter = function(ev, fn) if ev == "CHAT_MSG_GUILD" then filter = fn end end
NUM_CHAT_WINDOWS = 0
DEFAULT_CHAT_FRAME = { AddMessage = noop }
local function run(secs)
  local stop = clock + secs
  while true do
    local best
    for i, t in ipairs(timers) do if t.at <= stop and (not best or t.at < timers[best].at) then best = i end end
    if not best then break end
    local t = table.remove(timers, best)
    clock = t.at
    t.fn()
  end
  clock = stop
end
local me = "Bridger"
local events, handlers, fleetSent = {}, {}, {}
BT = setmetatable({
  db = { versions = { Bridger = "1.3.0-beta4", Zed = "1.3.0-beta4", Old = "1.2.2" }, versionAt = {} },
  roster = { Bridger = { rankIndex = 7, online = true }, Zed = { rankIndex = 7, online = true },
             NoAddon = { rankIndex = 7, online = true }, Old = { rankIndex = 7, online = false } },
  Config = { community = { lobby = "BBGLobby", legacyChannels = {} }, fleetChatBridge = true,
    guilds = { blacktide = { displayName = "Blacktide", chatTag = "Blacktide", nameMatch = { "blacktide" } },
               tiderises = { displayName = "The Tide Rises", chatTag = "TTR", nameMatch = { "the tide rises" } } } },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k) return k end,
  Now = function() return 1800000000 end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  Short = function(n) return (tostring(n):gsub("%-[^%-]*$", "")) end,
  IsMe = function(n) return n == me end,
  HasAddon = function(n) return BT.db.versions[n] ~= nil end,
  GuildName = function() return "Blacktide" end,
  InGuild = function() return true end,
  HasSisterGuild = function() return true end,
  IsSisterGuild = function(g) return g == "The Tide Rises" end,
  GuildCfgByName = function(g) for _, c in pairs(BT.Config.guilds) do if g and g:lower() == c.nameMatch[1] then return c end end end,
  ClassHex = function() return "ffffff" end,
  MyFullName = function() return me end,
  On = function(ev, fn) events[ev] = fn end,
  After = function(s, fn) timers[#timers + 1] = { at = clock + s, fn = fn } end,
  Err = function(w, e) print("ERR", w, e) end,
  UI = stub(),
}, { __index = function() return noop end })
BT.me = me
BT.Comms = setmetatable({
  On = function(k, fn) handlers[k] = fn end,
  VersionAtLeast = function(v, min) return v == min or v > min end,
  Fleet = function(kind, ...) fleetSent[#fleetSent + 1] = { kind, ... } return true end,
  CommunityId = function() return nil end,
}, { __index = function() return noop end })
BT.Emblem = { Process = function(t) return t end }
assert(loadfile("Security.lua"))("Blacktide", BT)
BT.Registry = stub()
assert(loadfile("Network.lua"))("Blacktide", BT)
local N = BT.Network
BT.Links = false                                       -- (no alt tags here)
BT.Fleet = { Member = function() return true end }

local n = 0
local function gp(sender, verified, text, author, relayed)
  n = n + 1
  BT.Comms.fromChannel, BT.Comms.fromGuild, BT.Comms.fromOwn, BT.Comms.fromVerified = "fleet", "The Tide Rises", false, verified
  handlers.GP(sender, "CHANNEL", "x", 1, 1, "MAGE", "", text, author or "", relayed and "1" or "")
  BT.Comms.fromChannel, BT.Comms.fromGuild, BT.Comms.fromOwn, BT.Comms.fromVerified = nil, nil, true, true
end
local function last() return sent[#sent] and sent[#sent].text end

-- 1. a verified line of the other ship: written in our guild chat for the member without the addon
gp("Tess", true, "hola a todos")
run(5)
check(last() == "[TTR] Tess: hola a todos" and sent[#sent].kind == "GUILD", "bridge: a line of the other ship is written in guild chat for members without the addon")
-- 2. never an unverified one
local before = #sent
gp("Fake", false, "soy oficial")
run(5)
check(#sent == before, "bridge: a line marked (?) is never bridged")
-- 3. plain text only, never cut inside a character, at most 255 bytes
gp("Tess", true, "mirá |cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r ya |TInterface\\Icons\\x:0|t")
run(5)
check(last():find("^%[TTR%] Tess: mirá %[[^%]|]+%] ya") ~= nil and not last():find("|", 1, true), "bridge: links become their name (from the game), no escape is ever written")
gp("Tess", true, string.rep("á", 200))
run(5)
local l = last()
check(#l <= 255 and not l:find("|", 1, true) and l:sub(-3) == "..." and (l:byte(#l - 3) < 128 or l:byte(#l - 3) >= 192 or l:byte(#l - 4) >= 192), "bridge: long lines are cut to 255 bytes without breaking a character")
-- 4. a relayed line (a member of the other ship without the addon) is bridged too, under its author
gp("Tess", true, "desde abajo", "Tmem", true)
run(5)
check(last() == "[TTR] Tmem: desde abajo", "bridge: a line passed on for a member without the addon is bridged under its author")
-- 5. my bridged line never goes back to the other ship
local fb = #fleetSent
events.CHAT_MSG_GUILD(nil, last(), me)
check(#fleetSent == fb, "bridge: a line I bridged is never sent back to the other ship")
events.CHAT_MSG_GUILD(nil, "una línea mía", me)
check(#fleetSent > fb, "bridge: my own lines still go to the other ship")
-- 6. what members with the addon see
check(filter(nil, "CHAT_MSG_GUILD", "[TTR] Tess: hola a todos", "Zed") == true, "bridge: a copy of a line already shown is hidden for addon users")
check(filter(nil, "CHAT_MSG_GUILD", "[TTR] Tess: algo que no llegó", "Zed") == false, "bridge: a copy of a line they missed (old Fleet channel) shows")
check(filter(nil, "CHAT_MSG_GUILD", "[TTR] Tess: hola a todos", "NoAddon") == false, "bridge: a line typed by a person is never hidden")
check(filter(nil, "CHAT_MSG_GUILD", "[TTR] Tess: hola a todos", me) == true, "bridge: my own copy is hidden for me")
-- 7. a line another bridge already wrote is not written twice
gp("Tess", true, "solo una vez")
filter(nil, "CHAT_MSG_GUILD", "[TTR] Tess: solo una vez", "Zed")         -- (Zed wrote it first)
before = #sent
run(5)
check(#sent == before, "bridge: a line another bridge already wrote is not written again")
-- 8. only while needed, and only one bridge
BT.roster.NoAddon.online = false
gp("Tess", true, "nadie sin addon")
before = #sent
run(5)
check(#sent == before, "bridge: nobody online without the addon: nothing is written")
BT.roster.NoAddon.online = true
BT.roster.Ana = { rankIndex = 7, online = true }
BT.db.versions.Ana = "1.3.0-beta4"
gp("Tess", true, "Ana va primero")
before = #sent
run(5)
check(#sent == before, "bridge: another member with the addon sorts first: they bridge, not me")
BT.roster.Ana = nil
-- 9. leadership can turn it off
BT.Config.fleetChatBridge = false
gp("Tess", true, "apagado")
before = #sent
run(5)
check(#sent == before, "bridge: off in Config.lua: nothing is written")
BT.Config.fleetChatBridge = true
-- 10. a signed officer's announcement of the other ship
N.Bridge("The Tide Rises", "Tia", "Raid a las 21", "ann")
run(5)
check(last() == "[TTR] Tia (bridge_ann): Raid a las 21", "bridge: the other ship's officer announcements reach members without the addon")
check(filter(nil, "CHAT_MSG_GUILD", "[TTR] Tia (bridge_ann): Raid a las 21", "Zed") == false, "bridge: (an announcement copy shows for addon users who did not see the banner)")
-- 11. one person can't make the bridge flood our guild chat
run(120)
before = #sent
for i = 1, 15 do gp("Spammer", true, "spam " .. i) end
run(60)
check(#sent - before == 6, "bridge: at most 6 lines a minute from one person of the other ship (" .. (#sent - before) .. ")")
-- 12. /bt bridge explains itself
local said = {}
BT.Print = function(m) said[#said + 1] = m end
BT.Officers = { HasList = function() return true end }
BT.Crew = { SisterGuilds = function() return { "The Tide Rises" } end, SyncedAt = function() return nil end }
BT.Fleet.Id = function() return 7 end
N.BridgeStatus()
local all = table.concat(said, " / ")
check(all:find("joined", 1, true) and all:find("heard", 1, true) and all:find("bridged by me", 1, true) and all:find("not received", 1, true), "bridge: /bt bridge reports channel, lines heard, roster and the bridge")
BT = nil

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
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,   -- (Core.lua: a unit call, no secrets here)
  db = { versions = { Bridger = "1.3.0-beta4", Zed = "1.3.0-beta4", Old = "1.2.2" }, versionAt = {} },
  roster = { Bridger = { rankIndex = 7, online = true }, Zed = { rankIndex = 7, online = true },
             NoAddon = { rankIndex = 7, online = true }, Old = { rankIndex = 7, online = false } },
  Config = { community = { lobby = "BBGLobby", legacyChannels = {} }, fleetChatBridge = true,
    guilds = { blacktide = { displayName = "Blacktide", chatTag = "Blacktide", nameMatch = { "blacktide" } },
               tiderises = { displayName = "The Tide Rises", chatTag = "TTR", nameMatch = { "the tide rises" } } } },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, name) return k == "chat_via" and ("(via " .. name .. ")") or k end,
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
check(N.RelayMarker("Relay-Realm"):find("|Hplayer:Relay-Realm|h[via]|h",1,true) ~= nil,"relay marker preserves identifiable sender")
check(not N.RelayMarker("bad|Hitem:1"):find("|H",1,true),"relay marker rejects injected link syntax")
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
check(last() == "[TTR] Tmem (via Tess): desde abajo", "bridge: a line passed on for a member without the addon is bridged under its author with explicit relay provenance")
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

-- 13. bounties in guild chat for guildmates without the addon
BT.Bounty = {}
BT.Bounty.DECIDE = "@decide"
BT.Lf = function(k, ...) local t = {} for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end return k .. ":" .. table.concat(t, ",") end
local function say(b, kind) local n0 = #sent; N.SayBounty(b, kind); run(5); return #sent > n0 and sent[#sent].text or nil end
BT.roster.NoAddon.online = true
local line = say({ id = "x1", target = "Grimgor Bloodfang", reward = 505000, by = "Dale", reason = "camps |cffff0000the docks|r" }, "new")
check(line and line:find("^%[Bounty%] ") and line:find("Grimgor Bloodfang", 1, true) and line:find("50g 50s", 1, true) and not line:find("|", 1, true),
  "bounty say: a new bounty of my guild is said in guild chat, plain text (" .. tostring(line) .. ")")
check(say({ id = "x2", target = "Wolfy", reward = 1, by = "Wolf", from = "Sea Wolves" }, "new") == nil, "bounty say: never an allied guild's bounty")
check(say({ id = "x3", target = "Grimgor Bloodfang", slainBy = "Lakhae" }, "slain") == nil, "bounty say: never a kill nobody witnessed")
check(say({ id = "x3", target = "Grimgor Bloodfang", slainBy = "Lakhae", verified = true }, "slain") ~= nil, "bounty say: a witnessed kill is said")
check(say({ id = "x1", target = "Grimgor Bloodfang", reward = 505000, by = "Dale" }, "new") == nil, "bounty say: each thing once")
check(filter(nil, "CHAT_MSG_GUILD", "[Bounty] Anything", "Zed") == true and filter(nil, "CHAT_MSG_GUILD", "[Bounty] Anything", "NoAddon") == false,
  "bounty say: hidden for addon users (they had the banner), never a line a person typed")
BT.roster.NoAddon.online = false
check(say({ id = "x4", target = "Somebody", reward = 1, by = "Dale" }, "new") == nil, "bounty say: nothing when everybody online has the addon")
BT.roster.NoAddon.online = true
BT.db.bountySay = false
check(say({ id = "x5", target = "Somebody", reward = 1, by = "Dale" }, "new") == nil, "bounty say: off in the settings")
BT.db.bountySay = nil

-- 14. the Fleet's chat as one list (Whisper Messenger's panel), without the addon's own copies
N.fleetLog = {}
events.CHAT_MSG_GUILD(nil, "hello from home", "NoAddon")
events.CHAT_MSG_GUILD(nil, "[TTR] Tess: hola a todos", "Zed")
events.CHAT_MSG_GUILD(nil, "[Bounty] Grimgor Bloodfang - 1g - posted by Dale", "Zed")
gp("Tess", true, "desde el otro barco")
local texts = {}
for _, e in ipairs(N.fleetLog) do texts[#texts + 1] = e.author .. ":" .. e.text end
local joined = table.concat(texts, " / ")
check(joined:find("NoAddon:hello from home", 1, true) and joined:find("Tess:desde el otro barco", 1, true) and not joined:find("[TTR]", 1, true) and not joined:find("[Bounty]", 1, true),
  "fleet log: both ships' lines under their real authors, never the addon's copies (" .. joined .. ")")
-- the panel in Whisper Messenger
local registered, refreshed = nil, 0
_G.WhisperMessengerAPI = { Connect = function(who) return {
  RegisterPanel = function(id, p) registered = { id = id, p = p } return true end,
  RefreshPanelBadge = function() refreshed = refreshed + 1 return true end } end }
local lines = {}
CreateFrame = function(kind) local f = setmetatable({CreateTexture=stub,CreateFontString=stub}, { __index = function() return noop end })
  if kind == "ScrollingMessageFrame" then f.AddMessage = function(_, t) lines[#lines + 1] = t end; f.Clear = function() lines = {} end end
  return f end
BT.UI.colors={bg={0,0,0,1},accent={1,1,1},dim={.5,.5,.5},tabOnBorder={.7,.1,.1,1}}
BT.Font=function(n) return n end
BT.db.wmPanel = true
BT.db.wmNotify = false
assert(loadfile("WhisperLink.lua"))("Blacktide", BT)
BT.WhisperLink.Setup()
check(registered and registered.id == "blacktide_fleet" and registered.p.title == "wm_fleet_title", "whisper messenger: the Fleet panel is registered through its API")
gp("Tess", true, "silenciosa")
check(registered.p.badge() == 0 and refreshed == 0, "whisper messenger: quiet by default")
BT.db.wmNotify = true
gp("Tess", true, "una nueva")
gp("Tess", true, "otra nueva")
check(registered.p.badge() == 1 and refreshed == 1, "whisper messenger: optional unread badge coalesces messages")
registered.p.onShow(setmetatable({}, { __index = function() return noop end }))
check(registered.p.badge() == 0 and #lines >= 2 and lines[#lines]:find("otra nueva", 1, true) and lines[#lines]:find("[TTR]", 1, true), "whisper messenger: opening the panel shows the lines with their ship, and clears the badge")
_G.WhisperMessengerAPI = nil
-- BST considers only a guild-local heartbeat in the current generation.
BT.Trust={Enabled=function() return true end}
local stamp="generation"
BT.Fleet.TrustStamp=function() return stamp end
BT.Fleet.Id=function() return stamp and 7 end
BT.Officers.Full=function(n) return n end
BT.roster.Aaron={rankIndex=7,online=true}
BT.db.versions.Aaron="1.3.0-beta4"
local before=#fleetSent
events.CHAT_MSG_GUILD(nil,"legacy member message","Aaron")
check(#fleetSent>before and fleetSent[#fleetSent][1]=="GP2","BST old-version client is relayed")
handlers.CG2("Aaron","GUILD","x","-")
check(N.CompanyCapable("Aaron") and N.IBridge(),"BST capable but disconnected peer cannot relay")
handlers.CG2("Aaron","GUILD","x",BT.Security.SHA256(stamp))
before=#fleetSent
events.CHAT_MSG_GUILD(nil,"ready member sends directly","Aaron")
check(#fleetSent==before and not N.IBridge(),"BST ready peer participates in election")
run(46)
events.CHAT_MSG_GUILD(nil,"stale member is relayed","Aaron")
check(#fleetSent>before and N.IBridge(),"BST expired readiness fails over")
local old=#sent
N.Bridge("The Tide Rises","Tess","queued before revocation",nil,nil,"event")
stamp="new-generation"
run(5)
check(#sent==old,"BST pending bridge line is dropped on channel generation change")
stamp=nil;before=#fleetSent
events.CHAT_MSG_GUILD(nil,"not joined","Aaron")
check(#fleetSent==before and not N.IBridge(),"BST disconnected client does not elect itself")


local rendered
DEFAULT_CHAT_FRAME.AddMessage=function(_, line) rendered=line end
BT.Links={Tag=function() return " MAIN-TAG" end}
N.ShowChat("The Tide Rises","Tess","MAGE","ExtraName","hello","Relay",true)
check(rendered:find("(?)",1,true) and not rendered:find("ExtraName",1,true) and not rendered:find("MAIN-TAG",1,true)
  and rendered:find("Relay",1,true), "chat: unverified line hides identity embellishments but retains provenance")
N.ShowChat("The Tide Rises","Tess","MAGE","ExtraName","hello","Relay",false)
check(rendered:find("ExtraName",1,true) and rendered:find("MAIN-TAG",1,true), "chat: verified line retains identity embellishments")
BT = nil

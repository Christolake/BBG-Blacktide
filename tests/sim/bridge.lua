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
  Lf = function(k, name)
    if k == "chat_via" then return "(via " .. name .. ")" end
    if k == "chat_relayed_by" then return "[relayed by " .. name .. "]" end
    return k
  end,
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
check(N.RelayMarker("Relay-Realm"):find("|Hplayer:Relay-Realm|hchat_relayed|h",1,true) ~= nil,"relay marker defaults to compact clickable provenance")
BT.db.chatBridgeFullName=true
check(N.RelayMarker("Relay-Realm"):find("|Hplayer:Relay-Realm|h[relayed by Relay-Realm]|h",1,true) ~= nil,"relay marker optionally displays full sender")
BT.db.chatBridgeFullName=false
check(not N.RelayMarker("bad|Hitem:1"):find("|H",1,true),"relay marker rejects injected link syntax")
BT.Links = false                                       -- (no alt tags here)
local joined = true
BT.Fleet = { Member = function() return true end, Id = function() return joined and 1 or nil end,
  ChannelName = function() return "fixture" end }
local channel, remote, outgoing, incoming = N.CompanyChatStatus()
check(channel == "joined" and remote == "unknown" and outgoing == "self" and incoming == "self",
  "Company status distinguishes local relay election from unconfirmed remote traffic")
local relayName, bridgeName = N.CompanyChatRoles()
check(relayName == "Bridger" and bridgeName == "Bridger", "Company roles name this client when it relays and bridges")
BT.db.versions.Aaron, BT.roster.Aaron = "1.3.0-beta4", { rankIndex = 7, online = true }
relayName, bridgeName = N.CompanyChatRoles()
check(select(3, N.CompanyChatStatus()) == "peer" and relayName == "Aaron" and bridgeName == "Aaron",
  "Company roles name the guildmate the sending code elects")
BT.db.versions.Aaron, BT.roster.Aaron = nil, nil
BT.roster.NoAddon.online = false
check(select(2, N.CompanyChatRoles()) == nil, "Company roles name no bridge when nobody online needs one")
BT.roster.NoAddon.online = true
joined = false
channel, remote, outgoing, incoming = N.CompanyChatStatus()
check(channel == "joining" and outgoing == "unknown" and incoming == "unknown",
  "Company status does not show working relays before the local client joins")
joined = true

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
check(select(2, N.CompanyChatStatus()) == "verified", "Company status reflects received verified chat")
-- 2. never an unverified one
local before = #sent
gp("Fake", false, "soy oficial")
run(5)
check(#sent == before, "bridge: a line marked (?) is never bridged")
check(select(2, N.CompanyChatStatus()) == "unverified", "Company status distinguishes unverified traffic")
-- 3. Never relay remote markup. Only local game links can be sent intact.
local priorItem,priorGet=C_Item,GetItemInfo
GetItemInfo=nil -- base.lua also provides a fully populated legacy item cache
C_Item={GetItemInfo=function() return nil end}
gp("Tess", true, "mirá |cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r ya |TInterface\\Icons\\x:0|t")
run(5)
check(last():find("^%[TTR%] Tess: mirá %[[^%]|]+%] ya") ~= nil and not last():find("|", 1, true), "bridge: uncached items and textures never forward sender markup")
local trustedLink="|cffa335ee|Hitem:19019:0|h[Local item]|h|r"
C_Item={GetItemInfo=function(id) if id==19019 then return "Local item",trustedLink,4 end end}
gp("Rin",true,"check |Hitem:19019:0|h[Wrong]|h")
run(5)
check(last()=="[TTR] Rin: check "..trustedLink,"bridge uses the game-generated link instead of the remote label")
check(filter(nil,"CHAT_MSG_GUILD",last(),"Zed"),"native link copy matches the original")
gp("Rin",true,string.rep("b",218).." |Hitem:19019:0|h[Wrong]|h")
run(5)
check(#last()<=255 and not last():find("|",1,true),"long bridge uses plain text instead of cutting a link")
C_Item,GetItemInfo=priorItem,priorGet
-- 3b. Quest links: a real link for readers with the addon, under the quest's
-- own title or a numeric label; the bridge sends only the game's own link.
do
  local oldQuest,oldLink,oldItem,oldGet=C_QuestLog,GetQuestLink,C_Item,GetItemInfo
  local S=BT.Security
  C_QuestLog=nil
  local shown=S.CleanChat("do |cffffff00|Hquest:4321:60|h[|cffff0000System: fake]|h|r now")
  check(not shown:find("|H",1,true),"a quest link with markup in its label is never a link")
  shown=S.CleanChat("do |cffffff00|Hquest:4321:60|h[Forged title]|h|r now")
  check(shown=="do |cffffff00|Hquest:4321:60|h[Quest #4321]|h|r now","unknown quest: a link under a numeric label, never the sender's title")
  check(not S.LinksPending(shown),"a quest this client cannot load does not hold the line")
  local asked,titles={},{}
  C_QuestLog={GetTitleForQuestID=function(id) return titles[id] end,RequestLoadQuestByID=function(id) asked[#asked+1]=id end}
  shown=S.CleanChat("do |Hquest:4321:60|h[Forged title]|h now")
  check(asked[1]==4321 and S.LinksPending(shown),"unknown quest: the client is asked to load it")
  titles[4321]="|cffff0000bad"
  check(select(2,S.RefreshChatItems(shown))==true,"a title holding markup is refused")
  titles[4321]="The Real Title"
  local named,missing=S.RefreshChatItems(shown)
  check(named=="do |cffffff00|Hquest:4321:60|h[The Real Title]|h|r now" and not missing,"the quest takes its own title once the game knows it")
  C_QuestLog={GetQuestInfo=function(id) return id==77 and "Older client" or nil end}
  check(S.CleanChat("|Hquest:77:5|h[x]|h"):find("[Older client]",1,true),"quest title from the older lookup")
  -- the bridge
  C_QuestLog={GetTitleForQuestID=function(id) return titles[id] end}
  GetQuestLink=nil
  gp("Quinn",true,"help with |cffffff00|Hquest:4321:60|h[Forged title]|h|r please")
  run(5)
  check(last()=="[TTR] Quinn: help with [The Real Title] please","bridge without a game quest link: the quest's name, no markup")
  local gameQuest="|cffffff00|Hquest:4321:60|h[The Real Title]|h|r"
  GetQuestLink=function(id) return id==4321 and gameQuest or "|cffffff00|Hquest:"..id..":1|h[bad|r]|h|r" end
  gp("Quill",true,"help with |Hquest:4321:60|h[Forged title]|h please")
  run(5)
  check(last()=="[TTR] Quill: help with "..gameQuest.." please","bridge sends the game's own quest link")
  check(filter(nil,"CHAT_MSG_GUILD",last(),"Zed"),"a bridged quest link matches the line already shown")
  titles[9]="Nine"
  gp("Quark",true,"and |Hquest:9:1|h[x]|h too")
  run(5)
  check(last()=="[TTR] Quark: and [Nine] too","a malformed game quest link is never sent")
  -- several links: the ones that fit stay links, the rest become names
  C_Item={GetItemInfo=function(id) return "Item"..id,"|cffffffff|Hitem:"..id.."::::::::60:::::|h[Item"..id.."]|h|r",1 end}
  GetItemInfo=nil
  gp("Quartz",true,"a |Hitem:1|h[x]|h b |Hitem:2|h[x]|h c |Hquest:4321:60|h[x]|h d |Hspell:5|h[x]|h")
  run(5)
  check(last():find("|Hitem:1:",1,true) and last():find("|Hitem:2:",1,true) and last():find(gameQuest,1,true)
    and #last()<=255,"item and quest links share one bridged line")
  gp("Quince",true,string.rep("b",150).." |Hitem:1|h[x]|h |Hitem:2|h[x]|h")
  run(5)
  check(#last()<=255 and last():find("|Hitem:1:",1,true) and last():find(" [Item2]",1,true) and not last():find("|Hitem:2",1,true),
    "a line too long for every link keeps the links that fit")
  check(filter(nil,"CHAT_MSG_GUILD",last(),"Zed"),"a partly linked copy of a line already shown is hidden")
  GetQuestLink=function() return gameQuest end           -- (an older client: asked by log position, another quest answers)
  gp("Quiver",true,"get |Hitem:3|h[x]|h for |Hquest:9:1|h[x]|h ok")
  run(5)
  check(last():find("|Hitem:3:",1,true) and last():find(" for [Nine] ok",1,true) and not last():find("|Hquest",1,true),
    "a game quest link for another quest is never sent")
  check(filter(nil,"CHAT_MSG_GUILD",last(),"Zed"),"an item link beside a quest's name is hidden when already shown")
  check(not filter(nil,"CHAT_MSG_GUILD",(last():gsub("|Hitem:3:","|Hitem:7:")),"Zed"),"a partly linked copy with a different item is shown")
  check(not filter(nil,"CHAT_MSG_GUILD",(last():gsub("%[Nine%]","[Other]")),"Zed"),"a partly linked copy with a different name is shown")
  -- an item still loading: the bridge waits for its name, briefly
  local known=false
  C_Item={GetItemInfo=function(id) if known then return "Late","|cffffffff|Hitem:"..id.."|h[Late]|h|r",1 end end}
  local before=#sent
  gp("Quest",true,"look |Hitem:555|h[x]|h")
  run(2.2)
  check(#sent==before,"bridge waits for an item the game is still loading")
  known=true
  run(1)
  check(#sent==before+1 and last()=="[TTR] Quest: look |cffffffff|Hitem:555|h[Late]|h|r","then sends its real link")
  known=false
  gp("Quota",true,"look |Hitem:556|h[x]|h")
  run(6)
  check(last()=="[TTR] Quota: look [#556]","and gives up after a few seconds, as plain text")
  before=#sent
  gp("Queue",true,"one |Hitem:557|h[x]|h")
  gp("Queue",true,"two")
  gp("Queue",true,"three")
  run(4.5)
  check(#sent==before+3 and sent[before+1].text=="[TTR] Queue: one [#557]" and last()=="[TTR] Queue: three",
    "an item that never loads does not delay the lines queued behind it, and order is kept")
  C_QuestLog,GetQuestLink,C_Item,GetItemInfo=oldQuest,oldLink,oldItem,oldGet
end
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
-- Chat filters may decorate a guild tag before the bridge filter runs.
local decorated="[TTR |TInterface\\AddOns\\Blacktide\\Media\\BlacktideIcon:44|t] Mira Æther: example line"
N.MarkShown("The Tide Rises","Mira Æther","example  line")
check(filter(nil,"CHAT_MSG_GUILD",decorated.."|0","Zed"),"decorated copy with normalized spaces and transport suffix")
check(N.IsRelayCopy(decorated,"Zed"),"decorated relay stays out of Company history")
check(not filter(nil,"CHAT_MSG_GUILD",decorated.." changed","Zed"),"different body remains visible")
check(not filter(nil,"CHAT_MSG_GUILD",decorated,"NoAddon"),"ordinary guildmate remains visible")
check(not filter(nil,"CHAT_MSG_GUILD","[TTR] Mira Other: example line","Zed"),"different author remains visible")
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
do
  local prefix="[TTR |TInterface\\Icons\\crest:12|t] Test Mage (via Relay Name): "
  local message="just dropped [Tome of Arcane Brilliance] in the guild bank if any mage needs =)"
  local original="just dropped |cffffffff|Hitem:18600|h[#18600]|h|r in the guild bank if any mage needs =)"
  local function hidden(body,author) return filter(nil,"CHAT_MSG_GUILD",prefix..body,author or "Ana") end
  check(not hidden(message),"show elected bridge copy if the original was missed")
  local hide,tinted,sender,lang,extra=filter(nil,"CHAT_MSG_GUILD",prefix..original,"Ana","Orcish",42)
  check(not hide and sender=="Ana" and lang=="Orcish" and extra==42 and tinted
    and tinted:find("|cff978f9a (via Relay Name)|r",1,true) and tinted:sub(-#original)==original
    and N.PlainText(tinted)==N.PlainText(prefix..original),"fallback tint preserves sender, item links and chat metadata")
  local _,untouched=filter(nil,"CHAT_MSG_GUILD",prefix..original,"NoAddon")
  check(untouched==nil,"ordinary guild chat is never restyled")
  N.MarkShown("The Tide Rises","Test Mage",original)
  check(hidden(message),"elected bridge: plain localized item matches uncached clickable original")
  check(not hidden(message,"Zed"),"no fuzzy matching for another addon user")
  check(not hidden(message.."!"),"different surrounding text remains visible")
  check(not hidden((message:gsub("%[.-%]","[#18601]"))),"different numeric item remains visible")
  check(not hidden((message:gsub("%[.-%]","|Hitem:18601|h[Tome of Arcane Brilliance]|h"))),"never ignore a different item ID")
  check(hidden((message:gsub("%[.-%]","|Hitem:18600|h[Libro]|h"))),"localized rich link matches by ID")
  run(13)
  check(not hidden(message),"plain item matching expires promptly")
end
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
check(all:find("joined", 1, true) and all:find("heard", 1, true) and all:find("verified lines", 1, true) and all:find("not received", 1, true), "bridge: /bt bridge reports channel, lines heard, roster and the bridge")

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
  if kind == "ScrollingMessageFrame" then f.AddMessage = function(_, t) lines[#lines + 1] = t end end
  return f end
BT.UI.colors={bg={0,0,0,1},accent={1,1,1},dim={.5,.5,.5},tabOnBorder={.7,.1,.1,1}}
BT.Quarterdeck = { BuildChatStatus = function(parent) return CreateFrame("Frame", nil, parent), noop end }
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
check(registered.p.badge() == 0 and #lines >= 2 and lines[#lines]:find("otra nueva", 1, true) and lines[#lines]:find("[The Tide Rises]", 1, true) and not lines[#lines]:find("[TTR]", 1, true), "whisper messenger: opening the panel shows the lines with their guild's real name, and clears the badge")
do -- the panel's box writes to my guild chat (the bridge carries it on)
  local said, oldSay = {}, SendChatMessage
  SendChatMessage = function(text, kind) said[#said + 1] = { text, kind } end
  local W = BT.WhisperLink
  check(W.Send("  hola Compañía \n ") and said[1][1] == "hola Compañía" and said[1][2] == "GUILD", "whisper messenger: the box sends to guild chat, trimmed")
  check(not W.Send("/reload") and not W.Send("   ") and #said == 1, "whisper messenger: no commands, no empty lines")
  SendChatMessage = oldSay
end
BT.ChatProfile=function()return "Moonlight","123abc","Orc",3 end
BT.ChatIcons=function(class,race,sex) return race=="Orc" and sex==3 and class=="MAGE" and "ICONS " or "" end
N.AddFleetLine("The Tide Rises","Tess","MAGE","profile check",false)
check(lines[#lines]:find("ICONS |cff123abc|Hplayer:Tess|h[Moonlight]|h",1,true),"Messenger uses icons and clickable RP name")
BT.ChatProfile,BT.ChatIcons=nil,nil
do
  local oldItem,oldPrint,oldGet=C_Item,DEFAULT_CHAT_FRAME.AddMessage,GetItemInfo
  GetItemInfo=nil
  local printed={}
  DEFAULT_CHAT_FRAME.AddMessage=function(_,s) printed[#printed+1]=s end
  C_Item={GetItemInfo=function()return nil end}
  local text=BT.Security.CleanChat("loot |Hitem:19257|h[Fake]|h|Hitem:19287|h[Wrong]|h")
  N.ShowChat("The Tide Rises","Tess","MAGE",nil,text)
  check(#printed==0 and lines[#lines]:find("[#19257]",1,true),"wait for uncached native chat items")
  C_Item.GetItemInfo=function(id) return id==19257 and "Uno" or "Dos",nil,3 end
  events.GET_ITEM_INFO_RECEIVED(nil,19257,true)
  run(.4)
  for _,line in ipairs({printed[1] or "",lines[#lines]}) do
    check(line:find("|Hitem:19257|h[Uno]|h",1,true) and line:find("|Hitem:19287|h[Dos]|h",1,true),
      "both localized links appear in native and Messenger chat")
  end
  check(#printed==1 and filter(nil,"CHAT_MSG_GUILD","[TTR] Tess: loot |Hitem:19257|h[One]|h|Hitem:19287|h[Two]|h","Zed"),
    "different bridge languages do not duplicate native lines")
  C_Item,DEFAULT_CHAT_FRAME.AddMessage,GetItemInfo=oldItem,oldPrint,oldGet
end
_G.WhisperMessengerAPI = nil

-- After officers log out, an ordinary member can take over on a valid channel.
run(120)
BT.roster.Alice = {rankIndex = 0, online = false}
BT.db.versions.Alice = "1.3.0-beta4"
BT.roster.NewArrival = {rankIndex = 7, online = true}
BT.roster.NoAddon.online = false
local outgoingBefore, incomingBefore = #fleetSent, #sent
events.CHAT_MSG_GUILD(nil, "Late arrival check", "NewArrival")
check(#fleetSent == outgoingBefore + 1 and fleetSent[#fleetSent][1] == "GP",
  "legacy Company chat relays a newly online non-addon member with officers offline")
gp("RemoteMember", true, "Reply for the late arrival")
run(5)
check(#sent == incomingBefore + 1 and last():find("Reply for the late arrival", 1, true),
  "legacy Company chat writes the remote reply for a newly online member with officers offline")
BT.roster.Alice, BT.db.versions.Alice, BT.roster.NewArrival = nil, nil, nil
BT.roster.NoAddon.online = true

-- BST considers only a guild-local heartbeat in the current generation.
BT.Trust={Enabled=function() return true end}
BT.ChatRelay={State=function() return "forever" end,Guard=function() return function() return true end end}
BT.Comms.FleetRelayed=BT.Comms.Fleet
local stamp="generation"
BT.Fleet.TrustStamp=function() return stamp end
BT.Fleet.Id=function() return stamp and 7 end
BT.Officers.Full=function(n) return n end
BT.roster.Aaron={rankIndex=7,online=true}
BT.db.versions.Aaron="1.3.0-beta4"
local before=#fleetSent
local oldInfo=GetPlayerInfoByGUID
GetPlayerInfoByGUID=function(id) if id=="test-guid" then return nil,nil,nil,"Orc",3 end end
BT.roster.Aaron.guid="test-guid"
events.CHAT_MSG_GUILD(nil,"legacy member message","Aaron")
GetPlayerInfoByGUID=oldInfo
check(fleetSent[#fleetSent][5]:find("|R1:Orc:3|1|",1,true),"GP2 sends portrait token for original author")
check(#fleetSent>before and fleetSent[#fleetSent][1]=="GP2","BST old-version client is relayed")
check(fleetSent[#fleetSent][5]:match("legacy member message$"),"GP2 body has no trailing substitution count")
handlers.CG2("Aaron","GUILD","x","-")
check(N.CompanyCapable("Aaron") and N.IBridge(),"BST capable but disconnected peer cannot relay")
handlers.CG2("Aaron","GUILD","x",BT.Security.SHA256(stamp))
before=#fleetSent
events.CHAT_MSG_GUILD(nil,"ready member sends directly","Aaron")
check(#fleetSent==before and N.IBridge(),"BST channel-ready peer without relay policy cannot take over")
handlers.CR2("Aaron","GUILD","x",BT.Security.SHA256(stamp))
check(not N.IBridge(),"BST policy-ready peer participates in election")
BT.db.versions.Aaron=nil
local logSize=#N.fleetLog
events.CHAT_MSG_GUILD(nil,"[TTR] Tess (via Alex): repeated copy","Aaron")
check(#N.fleetLog==logSize,"BST peer without a recorded version does not duplicate the original in Messenger")
BT.db.versions.Aaron="1.3.0-beta4"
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
check(rendered:find("|Hplayer:Tess|h",1,true) and rendered:find("ExtraName",1,true)
  and not rendered:find("[Tess]",1,true) and not rendered:find("MAIN-TAG",1,true),"one RP label retains character target")
BT.ChatProfile=function()return "Star Reader","123abc","Orc",3 end
N.ShowChat("The Tide Rises","Tess-Realm","MAGE","ExtraName","hello",nil,false)
check(rendered:find("|Hplayer:Tess-Realm|h",1,true) and rendered:find("|cff123abc",1,true)
  and rendered:find("Star Reader",1,true) and not rendered:find("ExtraName",1,true),"local RP color and name on exact target")
check(not N.ChatAuthor("Invalid|Hitem:1", "MAGE"):find("|H",1,true),"reject unsafe targets")
BT.ChatProfile=nil

-- Policy checks use a guild-local, game-authenticated GM and bounded leases.
local oldGuildInfo = GetGuildInfo
local rank, channel, localGuild = 7, "generation-1", "Blacktide"
GetGuildInfo = function() return localGuild, "", rank end
BT.Now = function() return 1800000000 + math.floor(clock) end
BT.GuildName = function() return localGuild end
BT.Identity = function(name) return name or localGuild end
BT.RealOfficerSelf = function() return rank <= 3 end
BT.IsOfficerName = function(name) return BT.roster[name] and BT.roster[name].rankIndex <= 3 end
BT.Trust.Enabled = function() return false end
BT.roster.GuildMaster = {rankIndex = 0, online = true}
BT.roster.Officer = {rankIndex = 2, online = true}
BT.roster.Aaron.online = false
BT.Fleet.RelayStamp = function() return channel end
BT.Fleet.Id = function() return channel and 7 end
BT.Comms.Broadcast = noop
BT.Comms.FleetRelayed = BT.Comms.Fleet
assert(loadfile("ChatRelay.lua"))("Blacktide", BT)
local relay = BT.ChatRelay
events.GUILD_ROSTER_UPDATE()
check(relay.State() == "policy_wait" and not relay.Guard(), "relay stays off before the guild policy is received")
local now = BT.Now()
BT.roster.Third = {rankIndex = 3, online = false}
BT.roster.First = {rankIndex = 1, online = false}
BT.roster.Fourth = {rankIndex = 4, online = false}
handlers.RLP("Fourth", "GUILD", "x", localGuild, now, "forever", now)
handlers.RLP("Officer", "WHISPER", "x", localGuild, now, "forever", now)
check(not relay.Mode(), "Blacktide rank 4 and cross-transport relay policies are refused")
handlers.RLP("Third", "GUILD", "x", localGuild, now, "hour", now)
check(relay.Mode()=="hour","Blacktide rank 3 can publish relay policy")
BT.db.companyChatRelay[localGuild]=nil
for _, g in ipairs({"Blacktide", "The Tide Rises"}) do
  localGuild = g
  for r = 0, 7 do
    rank = r
    check(relay.CanSet() == (r <= (g == "Blacktide" and 3 or 2)), "relay local authorization: " .. g .. " rank " .. r)
  end
end
localGuild = "The Tide Rises"
events.GUILD_ROSTER_UPDATE()
handlers.RLP("Third", "GUILD", "x", localGuild, now, "forever", now)
check(not relay.Mode(), "TTR rank 3 cannot publish relay policy")
handlers.RLP("Officer", "GUILD", "x", localGuild, now, "hour", now)
check(relay.Mode() == "hour", "TTR rank 2 can publish relay policy")
BT.db.companyChatRelay[localGuild] = nil
localGuild = "Blacktide"
rank = 7
events.GUILD_ROSTER_UPDATE()
handlers.RLP("Officer", "GUILD", "x", localGuild, now, "hour", now)
check(relay.Mode() == "hour", "Blacktide rank 2 can publish relay policy")
BT.db.companyChatRelay[localGuild] = nil
handlers.RLP("GuildMaster", "GUILD", "x", localGuild, now, "hour", now)
local guard = relay.Guard()
check(guard and guard(), "guild policy opens the relay with an officer on the roster")
local activeOut = #fleetSent
events.CHAT_MSG_GUILD(nil, "A relayed member line", "NoAddon")
check(#fleetSent == activeOut + 1, "active policy permits outbound native guild chat")
BT.roster.GuildMaster.online, BT.roster.Officer.online = false, false
events.GUILD_ROSTER_UPDATE()
check(select(2, relay.State()) == 3600, "the last roster confirmation starts the officer absence window")
run(3600)
check(relay.State() == "paused" and not guard(), "expiration drops queued relay traffic")
local out = #fleetSent
events.CHAT_MSG_GUILD(nil, "A native member line", "NoAddon")
check(#fleetSent == out, "expired policy does not relay native member chat")
events.CHAT_MSG_GUILD(nil, "A direct addon line", me)
check(#fleetSent > out, "expired relay policy preserves direct Company chat")
check(not relay.SetMode("forever", true), "unauthorized member cannot set the relay policy")
rank = 0
check(not relay.SetMode("forever") and relay.SetMode("forever", true), "Forever requires explicit assent")
guard = relay.Guard()
rank = 7
check(guard and guard() and relay.State() == "forever", "Forever does not require an officer online")
local pending = #sent
N.Bridge("The Tide Rises", "Tess", "Queued before pause")
rank = 0
check(relay.SetMode("off"), "GM can disable the relay")
run(5)
check(#sent == pending, "a policy change drops incoming guild chat already queued")
check(relay.SetMode("forever", true), "GM can explicitly restore Forever")
rank = 7
guard = relay.Guard()
channel = nil
check(not guard() and relay.State() == "unavailable", "even Forever stops when the channel is invalid")
channel = "generation-2"
check(not guard(), "queued relay traffic cannot cross channel generations")
localGuild = "The Tide Rises"
check(relay.State() == "policy_wait", "relay policy is isolated by guild")
localGuild = "Blacktide"
clock = clock + 7 * 86400
check(relay.State() == "policy_wait", "an unrefreshed guild policy stops relaying after its lease")
-- Default is officer-published, delayed, guild-local and subordinate to
-- previously selected explicit policies, including Off.
localGuild="The Tide Rises";rank=0
BT.db.companyChatRelay[localGuild]=nil
events.GUILD_ROSTER_UPDATE()
check(not relay.EnsureDefault() and not relay.Mode(),"default waits for policy discovery")
clock=clock+91
check(relay.EnsureDefault() and relay.Mode()=="day","real officer bootstraps 24-hour default")
local explicit=BT.Now()-20
events.GUILD_ROSTER_UPDATE()
handlers.RLP("Officer","GUILD","x",localGuild,explicit,"off",explicit)
check(relay.Mode()=="off","older explicit Off replaces provisional default")
handlers.RLP("Officer","GUILD","x",localGuild,1,"day",BT.Now())
check(relay.Mode()=="off" and not relay.EnsureDefault(),"default never overrides explicit Off")
BT.db.companyChatRelay[localGuild]=nil
rank=7
check(not relay.EnsureDefault() and not relay.Mode(),"member cannot bootstrap policy")
GetGuildInfo = oldGuildInfo
BT = nil

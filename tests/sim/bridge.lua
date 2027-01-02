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
-- echo: how the game shows me my own guild line (nil: the server dropped it)
local echo
SendChatMessage = function(text, kind)
  sent[#sent + 1] = { text = text, kind = kind, at = clock }
  if echo then
    local back = echo
    timers[#timers + 1] = { at = clock + 0.4, fn = function() back(text) end }
  end
end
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
  db = { versions = { Bridger = "1.3.0-beta4", Zed = "1.3.0-beta4", Old = "1.2.2" }, versionAt = { Zed = 1800000000, Old = 1800000000 }, versionCaps = {} },
  roster = { Bridger = { rankIndex = 7, online = true }, Zed = { rankIndex = 7, online = true },
             NoAddon = { rankIndex = 7, online = true }, Old = { rankIndex = 7, online = false } },
  Config = { community = { lobby = "BBGLobby", legacyChannels = {} }, fleetChatBridge = true,
    guilds = { blacktide = { displayName = "Blacktide", chatTag = "Blacktide", nameMatch = { "blacktide" } },
               tiderises = { displayName = "The Tide Rises", chatTag = "TTR", nameMatch = { "the tide rises" } } } },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, name)
    if k=="bridge_heard" then return "heard" end
    if k == "chat_via" then return "(via " .. name .. ")" end
    if k == "chat_relayed_by" then return "[relayed by " .. name .. "]" end
    return k
  end,
  Now = function() return 1800000000 end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  Short = function(n) return (tostring(n):gsub("%-[^%-]*$", "")) end,
  IsMe = function(n) return n == me end,
  HasAddon = function(n)                               -- (as Core.lua)
    if BT.IsMe(n) then return true end
    if not BT.db.versions[n] then return false end
    local at = (BT.db.versionAt or {})[n]
    return not at or BT.Now() - at < 60 * 86400
  end,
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
  PeerCan = function(name, cap) return (BT.db.versionCaps[name] or ""):find(cap, 1, true) ~= nil end,   -- (as Comms.lua)
  Fleet = function(kind, ...) fleetSent[#fleetSent + 1] = { kind, ... } return true end,
  CommunityId = function() return nil end,
}, { __index = function() return noop end })
BT.Emblem = { Process = function(t) return t end }
assert(loadfile("Security.lua"))("Blacktide", BT)
BT.Registry = stub()
assert(loadfile("Network.lua"))("Blacktide", BT)
local N = BT.Network
do
  local cfg,rules=BT.GuildCfgByName,BT.Ruleset
  BT.GuildCfgByName=function() return {ruleset="HC"} end
  BT.Ruleset=function() return "RPPVP" end
  check(N.RulesetPrefix("Remote"):find("[HC]",1,true),"cross-ruleset prefix")
  BT.Ruleset=function() return "HC" end
  check(N.RulesetPrefix("Remote")=="","same ruleset stays compact")
  BT.GuildCfgByName,BT.Ruleset=cfg,rules
end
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
BT.CompanyChatPaused=function() return true end
check(not N.RelayCandidateName(),"live notification cannot announce a paused relay")
check(N.BridgeFilter(nil,"CHAT_MSG_GUILD","[TTR] Tess: hello","Unknown"),"paused client hides early green copies before heartbeats")
check(not N.BridgeFilter(nil,"CHAT_MSG_GUILD","ordinary guild message","Unknown"),"paused client keeps normal guild chat")
check(not N.IBridge() and not N.CompanyChatRoles() and select(3,N.CompanyChatStatus())=="paused", "membership pause stops both bridge roles")
BT.CompanyChatPaused=nil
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

do
  local before=#sent
  BT.ChatAuthorBlocked=function(_,name) return name=="Pending" end
  gp("Pending",true,"unlinked")
  gp("Tess",true,"forwarded unlinked","Pending",true)
  run(4)
  check(#sent==before,"a direct or forwarded line from a pending character cannot reach guild chat")
  BT.ChatAuthorBlocked=nil
end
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
-- 3c. Profession links: a recipe (an enchant or a spell link) is rebuilt under
-- the game's own name; the bridge sends only the game's own link for that ID.
do
  local oldSpell,oldLink,oldInfo,oldItem,oldGet=C_Spell,GetSpellLink,GetSpellInfo,C_Item,GetItemInfo
  local S=BT.Security
  local names={[2018]="Rough Sharpening Stone",[7418]="Enchant Bracer - Minor Health",[133]="Fireball"}
  C_Spell={GetSpellName=function(id) return names[id] end}
  GetSpellInfo,GetSpellLink=nil,nil
  local recipe="|cff71d5ff|Henchant:2018|h[Rough Sharpening Stone]|h|r"
  check(S.CleanChat("lf |cffffd000|Henchant:2018|h[Blacksmithing: Forged]|h|r pst")=="lf "..recipe.." pst",
    "a recipe link from the other guild is a link under the game's own name")
  check(S.CleanChat("|cffff0000|Henchant:2018|h[x]|h|r and |Henchant:7418|h[y]|h")
    ==recipe.." and |cff71d5ff|Henchant:7418|h[Enchant Bracer - Minor Health]|h|r","two recipe links in one line, neither with the sender's color")
  check(S.CleanChat("|cffffd000|Henchant:999|h[Forged]|h|r")=="[Forged]","a recipe the game does not know is plain text")
  check(S.CleanChat("|cffffd000|Henchant:2018:Player-1-0ABC|h[x]|h|r")=="[x]","a recipe link with other fields is plain text")
  local trade=S.CleanChat("my |cffffd000|Htrade:Player-5139-01A2B3C4:2018:164|h[Blacksmithing]|h|r list")
  check(trade=="my [Blacksmithing] list","a whole profession's link carries a player identifier: plain text")
  -- the bridge
  gp("Rhea",true,"lf |cffffd000|Henchant:2018|h[Blacksmithing: Forged]|h|r pst")
  run(5)
  check(last()=="[TTR] Rhea: lf [Rough Sharpening Stone] pst","bridge without a game recipe link: the recipe's name, no markup")
  check(filter(nil,"CHAT_MSG_GUILD",last(),"Zed"),"a recipe's name matches the line already shown")
  local gameRecipe="|cffffd000|Henchant:2018|h[Blacksmithing: Rough Sharpening Stone]|h|r"
  local gameSpell="|cff71d5ff|Hspell:133:0|h[Fireball]|h|r"
  local links={[2018]=gameRecipe,[133]=gameSpell,
    [7418]="|cffffd000|Htrade:Player-5139-01A2B3C4:7418:333|h[Enchanting]|h|r"}
  GetSpellLink=function(id) return links[id] or "|cff71d5ff|Hspell:2018:0|h[Other]|h|r" end
  -- (every guildmate with the addon compares these links by ID, and the game shows me my own lines)
  BT.db.versionCaps.Zed,BT.db.versionCaps.Old="S","S"
  echo=function(text) filter(nil,"CHAT_MSG_GUILD",text,me) end
  gp("Rhys",true,"lf |Henchant:2018|h[Forged]|h pst")
  run(5)
  check(last()=="[TTR] Rhys: lf "..gameRecipe.." pst","bridge sends the game's own recipe link")
  check(filter(nil,"CHAT_MSG_GUILD",last(),"Zed"),"a bridged recipe link matches the line already shown, whatever its label")
  check(not filter(nil,"CHAT_MSG_GUILD",(last():gsub("enchant:2018","enchant:7418")),"Zed"),"a bridged copy with another recipe is shown")
  gp("Rook",true,"cast |cff71d5ff|Hspell:133:0|h[Forged]|h|r now")
  run(5)
  check(last()=="[TTR] Rook: cast "..gameSpell.." now","bridge sends the game's own spell link")
  check(filter(nil,"CHAT_MSG_GUILD",last(),"Zed"),"a bridged spell link matches the line already shown")
  gp("Ruth",true,"got |Henchant:7418|h[x]|h here")
  run(5)
  check(last()=="[TTR] Ruth: got [Enchant Bracer - Minor Health] here","a game link of another kind is never sent")
  names[55]="Fifty-five"
  gp("Ryan",true,"and |Hspell:55|h[x]|h too")
  run(5)
  check(last()=="[TTR] Ryan: and [Fifty-five] too","a game link for another spell is never sent")
  links[55]="|cff71d5ff|Hspell:55:0|h[bad|r]|h|r"
  gp("Rory",true,"or |Hspell:55|h[x]|h then")
  run(5)
  check(last()=="[TTR] Rory: or [Fifty-five] then","a malformed game spell link is never sent")
  -- beside an item: both stay links; too long for both: the one that fits
  C_Item={GetItemInfo=function(id) return "Item"..id,"|cffffffff|Hitem:"..id.."::::::::60:::::|h[Item"..id.."]|h|r",1 end}
  GetItemInfo=nil
  gp("Rune",true,"mats |Hitem:1|h[x]|h for |Henchant:2018|h[x]|h ok")
  run(5)
  check(last():find("|Hitem:1:",1,true) and last():find(gameRecipe,1,true) and #last()<=255,"an item and a recipe link share one bridged line")
  check(filter(nil,"CHAT_MSG_GUILD",last(),"Zed"),"and that copy is hidden when already shown")
  gp("Rain",true,string.rep("b",150).." |Hitem:1|h[x]|h |Henchant:2018|h[x]|h")
  run(5)
  check(#last()<=255 and last():find("|Hitem:1:",1,true) and last():find(" [Rough Sharpening Stone]",1,true)
    and not last():find("|Henchant",1,true),"a line too long for every link writes the recipe as its name")
  check(filter(nil,"CHAT_MSG_GUILD",last(),"Zed"),"a partly linked recipe copy of a line already shown is hidden")

  echo=nil
  BT.db.versionCaps.Zed,BT.db.versionCaps.Old=nil,nil
  C_Spell,GetSpellLink,GetSpellInfo,C_Item,GetItemInfo=oldSpell,oldLink,oldInfo,oldItem,oldGet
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
do
  local original = string.rep("a", 90) .. " end"
  events.CHAT_MSG_GUILD(nil, original, me)
  local copy = "[Blacktide |Tcrest:12|t] " .. me .. ": " .. original
  check(N.IsGuildEcho(copy), "bridge: recognize a returning decorated guild line")
  check(not N.IsGuildEcho(copy .. "!"), "bridge: preserve distinct long lines")
  check(not N.IsGuildEcho("[Blacktide] Other: " .. original), "bridge: require the same author")
  local before = N.gpStats.verified + N.gpStats.unverified
  gp("Tess", true, copy, "Tmem", true)
  check(before == N.gpStats.verified + N.gpStats.unverified, "bridge: suppress relay echo before display and forwarding")
end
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
  local lines={}
  local frame={AddMessage=function(_,line) lines[#lines+1]=line end}
  local function incoming(body) return filter(frame,"CHAT_MSG_GUILD",prefix..body,"Ana") end
  check(incoming("incoming late") and #lines==0,"give repaired Company chat priority")
  N.MarkShown("The Tide Rises","Test Mage","incoming late")
  run(2)
  check(#lines==0,"direct arrival cancels pending bridge copy")
  local crew,colors,hex=BT.Crew,RAID_CLASS_COLORS,BT.ClassHex
  BT.Crew={ChatClass=function(g,n) if g=="The Tide Rises" and n=="Test Mage" then return "MAGE" end end}
  RAID_CLASS_COLORS={MAGE={}}
  BT.ClassHex=function(c) return c=="MAGE" and "|cff40c7eb" or "|cffffffff" end
  local fleet,joins=BT.Fleet,0
  BT.Fleet={Id=function() return nil end,ChannelName=function() return "Test" end,Join=function() joins=joins+1 end}
  check(incoming("fallback only"),"queue elected bridge fallback")
  run(2)
  check(#lines==1 and lines[1]:find("fallback only",1,true) and lines[1]:find("|Hplayer:Ana|h",1,true)
    and not lines[1]:find("via Relay Name",1,true) and not lines[1]:find("|Hplayer:Test Mage",1,true),
    "only copy survives with compact provenance and no invented identity")
  check(joins==1,"fallback asks to rejoin a missing Company channel")
  BT.db.chatBridgeFullName=true
  incoming("another line")
  run(2)
  check(joins==1 and lines[2]:find("via Relay Name",1,true) and lines[2]:find("relayed by Ana",1,true),
    "full provenance option and throttled recovery")
  BT.db.chatBridgeFullName=false
  local hideEarly,early,source=filter(frame,"CHAT_MSG_GUILD","[TTR] Test Mage (via Relay Name): hello","NoAddon")
  check(not hideEarly and source=="NoAddon" and early and early:find("|cff40c7ebTest Mage|r",1,true)
    and N.PlainText(early)=="[TTR] Test Mage (via Relay Name): hello","before election only color the quoted speaker")
  check(lines[1]:find("|cff40c7eb[Test Mage]|r",1,true),"bridge uses class from the source guild")
  BT.Crew,RAID_CLASS_COLORS,BT.ClassHex=crew,colors,hex
  BT.Fleet=fleet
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
check(all:find("bridge_last_copy",1,true) and all:find("bridge_senders",1,true) and not all:find("nobody yet",1,true),
  "bridge distinguishes guild copies from addon senders")
check(all:find("joined", 1, true) and all:find("heard", 1, true) and all:find("verified lines", 1, true) and all:find("not received", 1, true), "bridge: /bt bridge reports channel, lines heard, roster and the bridge")

-- 12b. Recipe and spell links in the bridged copy: two bridges, guildmates on
-- an older version, and a line the server drops.
do
  local oldSpell,oldLink,oldInfo,oldItem,oldGet=C_Spell,GetSpellLink,GetSpellInfo,C_Item,GetItemInfo
  local names={[2018]="Rough Sharpening Stone",[7418]="Enchant Bracer - Minor Health",[133]="Fireball"}
  C_Spell={GetSpellName=function(id) return names[id] end}
  GetSpellInfo=nil
  local gameRecipe="|cffffd000|Henchant:2018|h[Blacksmithing: Rough Sharpening Stone]|h|r"
  local links={[2018]=gameRecipe,[133]="|cff71d5ff|Hspell:133:0|h[Fireball]|h|r"}
  GetSpellLink=function(id) return links[id] end
  C_Item={GetItemInfo=function(id) return "Item"..id,"|cffffffff|Hitem:"..id.."::::::::60:::::|h[Item"..id.."]|h|r",1 end}
  GetItemInfo=nil
  BT.db.versionCaps.Zed,BT.db.versionCaps.Old="S","S"
  echo=function(text) filter(nil,"CHAT_MSG_GUILD",text,me) end
  run(120)
  -- (a) Two bridges: a line another bridge already wrote is not written
  -- again, whichever form that bridge wrote (its game may give no link).
  local function wrote(author,line)                    -- (what I then send, after another bridge's copy)
    local n0=#sent
    gp(author,true,line)
    return function(copy,by)
      local hidden=filter(nil,"CHAT_MSG_GUILD",copy,by or "Zed")
      run(6)
      return #sent-n0,hidden
    end
  end
  local again,hidden=wrote("Sami","lf |Henchant:2018|h[x]|h pst")("[TTR] Sami: lf [Rough Sharpening Stone] pst")
  check(again==0 and hidden,"a recipe line another bridge wrote as plain text is not written again ("..again..")")
  again,hidden=wrote("Sara","lf |Henchant:2018|h[x]|h pst")("[TTR] Sara: lf "..gameRecipe.." pst")
  check(again==0 and hidden,"a recipe line another bridge wrote as a link is not written again ("..again..")")
  again,hidden=wrote("Seth","lf |Henchant:2018|h[x]|h pst")("[TTR] Seth: lf |cff71d5ff|Hspell:2018:0|h[Piedra de afilar]|h|r pst")
  check(again==0 and hidden,"nor one written as a spell link under another language's name ("..again..")")
  again,hidden=wrote("Sven","mats |Hitem:1|h[x]|h for |Henchant:2018|h[x]|h ok")(
    "[TTR] Sven: mats |cffffffff|Hitem:1::::::::60:::::|h[Item1]|h|r for [Rough Sharpening Stone] ok")
  check(again==0 and hidden,"nor one written with its item as a link and its recipe as a name ("..again..")")
  again,hidden=wrote("Sven","mats |Hitem:1|h[x]|h for |Henchant:2018|h[x]|h now")("[TTR] Sven: mats [Item1] for [Rough Sharpening Stone] now")
  check(again==0 and hidden,"nor one written all as plain text ("..again..")")
  again,hidden=wrote("Skye","lf |Henchant:2018|h[x]|h pst")("[TTR] Skye: lf [Enchant Bracer - Minor Health] pst")
  check(again==1 and not hidden,"a copy naming another recipe is not this line: shown, and mine is still written ("..again..")")
  again=wrote("Sol","lf |Henchant:2018|h[x]|h pst")("[TTR] Sol: lf [Rough Sharpening Stone] pst","NoAddon")
  check(again==1,"a line typed by a person never stops the bridge ("..again..")")

  -- (b) Mixed builds: a guildmate on a build that compares these links by
  -- their label would see the copy twice, so the copy names the recipe.
  -- What counts is what the build says it can do, never its version number.
  local function bridged(author,line) gp(author,true,line); run(6); return last() end
  check(N.SpellLinksUnderstood(),"every guildmate with the addon understands recipe links")
  BT.db.versionCaps.Zed=nil
  check(not N.SpellLinksUnderstood(),"one guildmate on an older version does not")
  BT.db.versions.Zed="1.3.13"
  check(not N.SpellLinksUnderstood(),"nor an earlier build that already has this version's number")
  BT.db.versions.Zed="9.9.9"
  check(not N.SpellLinksUnderstood(),"nor any version number on its own")
  BT.db.versions.Zed="1.3.0-beta4"
  check(bridged("Tara","lf |Henchant:2018|h[x]|h pst")=="[TTR] Tara: lf [Rough Sharpening Stone] pst",
    "with an older version in the guild the recipe is written as its name")
  check(filter(nil,"CHAT_MSG_GUILD",last(),"Zed"),"and that copy is hidden for a reader of this version")
  check(bridged("Theo","cast |Hspell:133|h[x]|h now")=="[TTR] Theo: cast [Fireball] now","a spell too")
  local mixed=bridged("Tina","mats |Hitem:1|h[x]|h for |Henchant:2018|h[x]|h ok")
  check(mixed=="[TTR] Tina: mats |cffffffff|Hitem:1::::::::60:::::|h[Item1]|h|r for [Rough Sharpening Stone] ok",
    "item links are sent as before beside a recipe written as its name")
  BT.db.versionCaps.Zed,BT.db.versionCaps.Old="S",nil
  check(bridged("Tony","lf |Henchant:2018|h[x]|h pst")=="[TTR] Tony: lf [Rough Sharpening Stone] pst",
    "an older version that is offline now counts too (it may log in during the line)")
  BT.db.versionCaps.Old="S"
  BT.db.versions.Gone="1.2.0"                                  -- (heard once, no longer in my guild)
  local hasAddon=BT.HasAddon
  BT.HasAddon=function(n) return n~="Old" and hasAddon(n) end  -- (Old: not heard for 60 days)
  BT.db.versionCaps.Old=nil
  check(N.SpellLinksUnderstood(),"a player who left the guild or was not heard for 60 days does not count")
  check(bridged("Troy","lf |Henchant:2018|h[x]|h pst")=="[TTR] Troy: lf "..gameRecipe.." pst",
    "with every guildmate up to date the recipe is a link again")
  BT.HasAddon=hasAddon
  BT.db.versions.Gone,BT.db.versionCaps.Old=nil,"S"
  BT.db.versionCaps.Zed="QSX"
  check(N.SpellLinksUnderstood(),"a build that says more than this one understands them too")
  BT.db.versionCaps.Zed="QX"
  check(not N.SpellLinksUnderstood(),"a build that says other things only does not")
  BT.db.versionCaps.Zed="S"
  -- a version saved without its date (by a version that kept none) would
  -- count as "has the addon" for ever: it does not hold the links back
  BT.db.versions.Mem,BT.roster.Mem="1.2.0",{rankIndex=7,online=false}
  check(BT.HasAddon("Mem") and not BT.Comms.PeerCan("Mem","S") and N.SpellLinksUnderstood(),
    "a guildmate whose version has no date does not hold recipe links back")
  BT.db.versionAt.Mem=BT.Now()
  check(not N.SpellLinksUnderstood(),"(heard again on that older version, they do)")
  BT.db.versions.Mem,BT.db.versionAt.Mem,BT.roster.Mem=nil,nil,nil
  -- Saved state only. Nobody says their version in this sim: BT.db is what
  -- a reload finds, and a guildmate answers a hello once in their session.
  check(N.SpellLinksUnderstood(),"right after a reload: saved, dated guildmates that understand recipe links open them")
  check(bridged("Wade","lf |Henchant:2018|h[x]|h pst")=="[TTR] Wade: lf "..gameRecipe.." pst","and the recipe is written as a link")
  local DAY=86400
  local zedAt,oldAt=BT.db.versionAt.Zed,BT.db.versionAt.Old
  BT.db.versionAt.Zed,BT.db.versionAt.Old=nil,nil
  check(BT.HasAddon("Zed") and BT.Comms.PeerCan("Zed","S") and not N.SpellLinksUnderstood(),"no guildmate with a dated version: no recipe links")
  check(bridged("Walt","lf |Henchant:2018|h[x]|h pst")=="[TTR] Walt: lf [Rough Sharpening Stone] pst","and the recipe is written as its name")
  BT.db.versionAt[me],BT.db.versionCaps[me]=BT.Now(),"S"
  check(not N.SpellLinksUnderstood(),"my own version is no guildmate's")
  BT.db.versionAt[me],BT.db.versionCaps[me]=nil,nil
  BT.db.versions.Stranger,BT.db.versionAt.Stranger,BT.db.versionCaps.Stranger="9.9.9",BT.Now(),"S"
  check(not N.SpellLinksUnderstood(),"somebody who is not in my guild opens nothing")
  BT.db.versions.Stranger,BT.db.versionAt.Stranger,BT.db.versionCaps.Stranger=nil,nil,nil
  BT.db.versionAt.Zed,BT.db.versionCaps.Old=zedAt,nil
  check(N.SpellLinksUnderstood(),"one dated guildmate that understands them is enough; an older one without a date is ignored")
  BT.db.versionAt.Old=BT.Now()-59*DAY
  check(not N.SpellLinksUnderstood(),"one guildmate heard 59 days ago on an older version: no recipe links")
  BT.db.versionAt.Old=BT.Now()-60*DAY
  check(N.SpellLinksUnderstood(),"heard 60 days ago: no longer counted")
  BT.db.versionCaps.Old="S"
  BT.db.versionAt.Zed=BT.Now()-60*DAY
  check(not N.SpellLinksUnderstood(),"every guildmate last heard 60 days ago: nobody is known, no recipe links")
  BT.db.versionAt.Zed=BT.Now()-60*DAY+1
  check(N.SpellLinksUnderstood(),"(one second less: known)")
  BT.db.versionAt.Zed,BT.db.versionAt.Old=zedAt,oldAt
  local savedVersions,savedAt,savedCaps=BT.db.versions,BT.db.versionAt,BT.db.versionCaps
  BT.db.versions,BT.db.versionAt={},{}
  check(not N.SpellLinksUnderstood(),"a new install that knows no guildmate's version: no recipe links")
  BT.db.versions,BT.db.versionAt=nil,nil
  check(not N.SpellLinksUnderstood(),"nor with nothing saved at all")
  BT.db.versions,BT.db.versionAt,BT.db.versionCaps=savedVersions,savedAt,{}
  check(not N.SpellLinksUnderstood(),"nor when no guildmate ever said what their version can do")
  BT.db.versionCaps=savedCaps
  check(N.SpellLinksUnderstood(),"(all restored: recipe links)")
  -- a link the game answers with that is no spell or recipe link is never sent
  for _,other in ipairs({"|cffffffff|Hitem:7418|h[Enchant Bracer - Minor Health]|h|r","|cffffff00|Hquest:7418|h[Enchant Bracer - Minor Health]|h|r",
      "|cffffd000|Htrade:7418|h[Enchant Bracer - Minor Health]|h|r","|cff71d5ff|Hspellbook:7418|h[Enchant Bracer - Minor Health]|h|r"}) do
    links[7418]=other
    check(bridged("Tyra","lf |Henchant:7418|h[x]|h "..other:match("|H(%a+)"))=="[TTR] Tyra: lf [Enchant Bracer - Minor Health] "..other:match("|H(%a+)"),
      "the game's answer for a recipe is sent only as a spell or recipe link ("..other:match("|H(%a+)")..")")
  end
  links[7418]="|cff71d5ff|Hspell:7418:0|h[Enchant Bracer - Minor Health]|h|r"
  check(bridged("Tyra","lf |Henchant:7418|h[x]|h pst")=="[TTR] Tyra: lf "..links[7418].." pst","(the same recipe as a spell link is sent)")
  -- a game link over 220 bytes is never sent, even in a line it would fit
  local function longLink(n)
    local open,close="|cff71d5ff|Hspell:7418:0|h[","]|h|r"
    return open..string.rep("n",n-#open-#close)..close
  end
  links[7418]=longLink(220)
  check(#links[7418]==220 and bridged("Vera","a |Henchant:7418|h[x]|h")=="[TTR] Vera: a "..links[7418],"a game link of 220 bytes is sent")
  links[7418]=longLink(221)
  check(#links[7418]==221 and #("[TTR] Vera: b "..links[7418])<=255
    and bridged("Vera","b |Henchant:7418|h[x]|h")=="[TTR] Vera: b [Enchant Bracer - Minor Health]","a longer one is written as its name, though the line had room")
  links[7418]=nil

  -- (c) The server may drop a line over a link. A line sent with a spell or
  -- recipe link is checked against my own echo; without one it is written
  -- once more with those links as names.
  local function sends(author,line,secs)
    local n0=#sent
    gp(author,true,line)
    run(secs or 12)
    local out={}
    for i=n0+1,#sent do out[#out+1]=sent[i] end
    return out
  end
  local out=sends("Uma","lf |Henchant:2018|h[x]|h pst")
  check(#out==1 and out[1].text=="[TTR] Uma: lf "..gameRecipe.." pst","the echo arrives (chat window): the recipe link is written once ("..#out..")")
  echo=function(text) events.CHAT_MSG_GUILD(nil,text,me) end
  out=sends("Una","lf |Henchant:2018|h[x]|h pst")
  check(#out==1 and out[1].text:find("|Henchant:2018|h",1,true),"the echo arrives with guild chat in no window: written once ("..#out..")")
  echo=function(text) events.CHAT_MSG_GUILD(nil,(text:gsub("|cffffd000","|cffffffff"):gsub("Blacksmithing: ","")).."|0",me) end
  out=sends("Uri","lf |Henchant:2018|h[x]|h pst")
  check(#out==1,"an echo the game rewrote (colour, label, suffix) is still my line: written once ("..#out..")")
  echo=function(text) events.CHAT_MSG_GUILD(nil,(text:gsub("enchant:2018","enchant:7418")),me) end
  out=sends("Uxue","lf |Henchant:2018|h[x]|h pst")
  check(#out==2,"my own line with another recipe is not this line's echo ("..#out..")")
  echo=function(text) events.CHAT_MSG_GUILD(nil,"[TTR] Urs: lf [Rough Sharpening Stone] pst","NoAddon") end
  out=sends("Urs","lf |Henchant:2018|h[x]|h pst")
  check(#out==2,"the same words typed by a guildmate are not my echo ("..#out..")")
  echo=nil
  out=sends("Ugo","lf |Henchant:2018|h[x]|h pst")
  check(#out==2 and out[1].text=="[TTR] Ugo: lf "..gameRecipe.." pst" and out[2].text=="[TTR] Ugo: lf [Rough Sharpening Stone] pst",
    "no echo: the line is written once more with the recipe as its name ("..#out..")")
  check(N.ECHO_WAIT==5 and #out==2 and out[2].at-out[1].at>=5 and out[2].at-out[1].at<=5.2,"five seconds after the first copy")
  check(#out==2 and out[2].kind=="GUILD" and not out[2].text:find("|",1,true),"as plain text, to guild chat")
  out=sends("Ula","mats |Hitem:1|h[x]|h for |Henchant:2018|h[x]|h and |Hspell:133|h[x]|h")
  check(#out==2 and out[2].text=="[TTR] Ula: mats |cffffffff|Hitem:1::::::::60:::::|h[Item1]|h|r for [Rough Sharpening Stone] and [Fireball]",
    "no echo: the second copy keeps the item link, as before recipes were links")
  -- the second copy is my line too: no third
  echo=function(text) if not text:find("|Henchant",1,true) then filter(nil,"CHAT_MSG_GUILD",text,me) end end
  out=sends("Uwe","lf |Henchant:2018|h[x]|h pst",30)
  check(#out==2,"the second copy is never followed by a third ("..#out..")")
  echo=nil
  out=sends("Udo","lf |Henchant:2018|h[x]|h pst",30)
  check(#out==2,"not even when the second copy has no echo either ("..#out..")")
  -- item and quest links: exactly as before, no check and no second copy
  out=sends("Ivy","look |Hitem:1|h[x]|h")
  check(#out==1 and out[1].text:find("|Hitem:1:",1,true),"an item link without an echo is not written again ("..#out..")")
  out=sends("Ian","just words")
  check(#out==1,"a line without links is not written again ("..#out..")")
  do
    local oldQ,oldL=C_QuestLog,GetQuestLink
    local quest="|cffffff00|Hquest:4321:60|h[The Real Title]|h|r"
    C_QuestLog={GetTitleForQuestID=function() return "The Real Title" end}
    GetQuestLink=function() return quest end
    out=sends("Ike","do |Hquest:4321:60|h[x]|h")
    check(#out==1 and out[1].text=="[TTR] Ike: do "..quest,"a quest link without an echo is not written again ("..#out..")")
    C_QuestLog,GetQuestLink=oldQ,oldL
  end
  BT.db.versionCaps.Zed=nil
  out=sends("Ira","lf |Henchant:2018|h[x]|h pst")
  check(#out==1 and not out[1].text:find("|",1,true),"a recipe sent as its name is not checked or written again ("..#out..")")
  BT.db.versionCaps.Zed="S"
  -- an older version is heard between the queue and the send: the line
  -- goes out with the recipe as its name, once, and is not checked
  local n1=#sent
  gp("Ines",true,"lf |Henchant:2018|h[x]|h pst")
  check(#sent==n1 and N.SpellLinksUnderstood(),"(the line waits in the queue, made while recipe links were understood)")
  BT.db.versionCaps.Zed=nil
  run(12)
  check(#sent==n1+1 and last()=="[TTR] Ines: lf [Rough Sharpening Stone] pst",
    "an older version heard before the line is sent: the recipe is sent as its name, once ("..(#sent-n1)..")")
  BT.db.versionCaps.Zed="S"
  -- the echo in the chat window ends the wait: nothing is queued when it is over
  echo=function(text) filter(nil,"CHAT_MSG_GUILD",text,me) end
  run(120)
  n1=#sent
  gp("Uda",true,"lf |Henchant:2018|h[x]|h pst")
  run(2.1)
  local heardAt=sent[#sent].at
  run(heardAt+N.ECHO_WAIT+0.1-clock)
  local random=math.random
  math.random=function(m) return m and 1 or 0 end     -- (an idle queue then sends after exactly 0.5 seconds)
  N.Bridge("The Tide Rises","Uda","right after the wait")
  math.random=random
  run(3)
  check(#sent==n1+2 and sent[#sent].at-heardAt<N.ECHO_WAIT+0.7,
    "after an echo in the chat window no second copy takes a turn in the queue ("..(#sent-n1).." lines, "..(sent[#sent].at-heardAt).." s)")
  echo=nil
  -- the second copy passes the relay's own check again, like the first
  do
    local oldRelay,relayOk=rawget(BT,"ChatRelay"),true
    BT.ChatRelay={Guard=function() return function() return relayOk end end}
    local recipeLine=BT.Security.CleanChat("lf |Henchant:2018|h[x]|h pst")
    run(120)
    n1=#sent
    N.Bridge("The Tide Rises","Gus",recipeLine)
    run(12)
    check(#sent==n1+2 and last()=="[TTR] Gus: lf [Rough Sharpening Stone] pst","(with the relay's check passing, the second copy is written: "..(#sent-n1)..")")
    n1=#sent
    N.Bridge("The Tide Rises","Guy",recipeLine)
    run(2.1)
    check(#sent==n1+1,"(the first copy went out)")
    relayOk=false
    run(12)
    check(#sent==n1+1,"the relay's check fails while waiting: no second copy ("..(#sent-n1)..")")
    BT.ChatRelay=oldRelay
  end
  -- while waiting: another bridge writes it, or I stop being the bridge
  local n0=#sent
  gp("Uli",true,"lf |Henchant:2018|h[x]|h pst")
  run(2.1)
  check(#sent==n0+1,"(the first copy went out)")
  filter(nil,"CHAT_MSG_GUILD","[TTR] Uli: lf [Rough Sharpening Stone] pst","Zed")
  run(10)
  check(#sent==n0+1,"another bridge wrote the line meanwhile: no second copy ("..(#sent-n0)..")")
  n0=#sent
  gp("Ulf",true,"lf |Henchant:2018|h[x]|h pst")
  run(2.1)
  BT.roster.NoAddon.online=false
  run(10)
  check(#sent==n0+1,"nobody without the addon is online any more: no second copy ("..(#sent-n0)..")")
  BT.roster.NoAddon.online=true
  -- the echo only just late: it stops the second copy while that waits in the queue
  n0=#sent
  gp("Uta",true,"lf |Henchant:2018|h[x]|h pst")
  run(2.1)
  local first=sent[#sent]
  gp("Uta",true,"and another line")                    -- (the queue is busy: the second copy waits its turn)
  clock=first.at+N.ECHO_WAIT
  for i=#timers,1,-1 do                                -- (run the wait's timer only)
    if timers[i].at<=clock then local t=table.remove(timers,i); t.fn() end
  end
  events.CHAT_MSG_GUILD(nil,first.text,me)
  run(10)
  check(#sent==n0+2 and last()=="[TTR] Uta: and another line","an echo that arrives before the second copy's turn cancels it ("..(#sent-n0)..")")
  -- one line a second, second copies included
  run(120)
  n0=#sent
  for i=1,4 do gp("Usha"..i,true,"lf |Henchant:2018|h[x]|h "..i) end
  run(30)
  local spaced=true
  for i=n0+2,#sent do if sent[i].at-sent[i-1].at<0.999 then spaced=false end end
  check(#sent-n0==8 and spaced,"second copies keep the pace of a line a second ("..(#sent-n0)..")")
  -- a flood of dropped lines: second copies have the limit of first copies
  run(120)
  n0=#sent
  for i=1,15 do gp("Flood",true,"lf |Henchant:2018|h[x]|h "..i) end
  run(60)
  local rich,flat=0,0
  for i=n0+1,#sent do if sent[i].text:find("|Henchant",1,true) then rich=rich+1 else flat=flat+1 end end
  check(rich==6 and flat==6,"one person: at most 6 lines a minute, each written again at most once ("..rich.."/"..flat..")")
  -- a full queue (20 lines waiting): the second copy is dropped, like any line over the limit
  run(120)
  n0=#sent
  gp("Uma2",true,"lf |Henchant:2018|h[x]|h pst")
  run(2.1)
  first=sent[#sent]
  check(#sent==n0+1 and first.text:find("|Henchant:2018|h",1,true)~=nil,"(the first copy went out)")
  for i=1,19 do gp("Filler"..i,true,"line "..i) end
  local oldLf,oldBounty=BT.Lf,rawget(BT,"Bounty")
  BT.Lf,BT.Bounty=function(k,...) return k.." "..table.concat({...}," ") end,{}
  N.SayBounty({id="full1",target="Fullqueue",reward=1,by="Dale"},"new")
  BT.Lf,BT.Bounty=oldLf,oldBounty
  local wait
  for i,t in ipairs(timers) do if t.at==first.at+N.ECHO_WAIT then wait=table.remove(timers,i) break end end
  local dropped=N.bridgeStats.dropped
  clock=first.at+N.ECHO_WAIT
  if wait then wait.fn() end
  check(wait~=nil and N.bridgeStats.dropped==dropped+1,"with 20 lines waiting the second copy is dropped ("..(N.bridgeStats.dropped-dropped)..")")
  run(60)
  local second,fillers=0,0
  for i=n0+2,#sent do
    if sent[i].text=="[TTR] Uma2: lf [Rough Sharpening Stone] pst" then second=second+1 else fillers=fillers+1 end
  end
  check(second==0 and fillers==20,"and never written: the 20 lines that waited are ("..second.."/"..fillers..")")
  -- a line still loading an item, with a recipe: checked the same way
  do
    local known=false
    C_Item={GetItemInfo=function(id) if known then return "Late","|cffffffff|Hitem:"..id.."|h[Late]|h|r",1 end end}
    run(120)
    n0=#sent
    gp("Uzi",true,"look |Hitem:555|h[x]|h and |Henchant:2018|h[x]|h")
    run(2.2)
    known=true
    run(12)
    check(#sent==n0+2 and sent[n0+1].text=="[TTR] Uzi: look |cffffffff|Hitem:555|h[Late]|h|r and "..gameRecipe
      and sent[n0+2].text=="[TTR] Uzi: look |cffffffff|Hitem:555|h[Late]|h|r and [Rough Sharpening Stone]",
      "a line that waited for an item is checked too ("..(#sent-n0)..")")
  end
  echo=nil
  BT.db.versionCaps.Zed,BT.db.versionCaps.Old=nil,nil
  C_Spell,GetSpellLink,GetSpellInfo,C_Item,GetItemInfo=oldSpell,oldLink,oldInfo,oldItem,oldGet
end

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
check(say({ id = "x3", target = "Grimgor Bloodfang", slainBy = "Lakhae" }, "slain") == nil, "bounty say: never a kill nobody confirmed")
check(say({ id = "x3", target = "Grimgor Bloodfang", slainBy = "Lakhae", verified = true }, "slain") ~= nil, "bounty say: a confirmed kill is said")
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
BT.ChannelAccess=function() return true end
BT.CompanyOf=function() return "blacktide" end
BT.Identity=function() return "fixture" end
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
BT.Trust={Enabled=function() return true end,Domain=function() return "fixture" end}
BT.ChatRelay={State=function() return "forever" end,Guard=function() return function() return true end end}
BT.Comms.FleetRelayed=BT.Comms.Fleet
local stamp="generation"
BT.Fleet.TrustStamp=function() return stamp end
BT.Fleet.Id=function() return stamp and 7 end
do
  local original,calls=BT.Fleet.TrustStamp,0
  BT.Fleet.TrustStamp=function() calls=calls+1;return original() end
  for i=1,100 do BT.roster["Fixture"..i]={online=true} end
  local relay=N.RelayCandidateName()
  local monitor=calls
  calls=0
  N.CompanyChatStatus()
  check(relay==BT.me and monitor==1 and calls==2,"monitor and status resolve channel once per election with 100 extra peers")
  for i=1,100 do BT.roster["Fixture"..i]=nil end
  BT.Fleet.TrustStamp=original
end
BT.Officers.Full=function(n) return n end
BT.roster.Aaron={rankIndex=7,online=true}
BT.db.versions.Aaron="1.3.0-beta4"
local before=#fleetSent
local oldInfo=GetPlayerInfoByGUID
GetPlayerInfoByGUID=function(id) if id=="test-guid" then return nil,nil,nil,"Orc",3 end end
BT.roster.Aaron.guid="test-guid"
events.CHAT_MSG_GUILD(nil,"legacy member message","Aaron")
check(#fleetSent==before,"BST: a member known to have the addon is not relayed at once: its own copy may be coming")
run(2)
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
run(2)
check(#fleetSent>before and N.IBridge(),"BST expired readiness fails over")
-- the member's own addon is heard sending chat on the Company channel
do
  local n = #fleetSent
  events.CHAT_MSG_GUILD(nil, "welcome", "Aaron")
  run(1)
  N.HeardDirect("Aaron","welcome")
  run(3)
  check(#fleetSent == n, "BST: the member's own copy arrived while I waited: no relayed copy")
  -- only a frame after the line cancels: one heard before it proves nothing about this line
  events.CHAT_MSG_GUILD(nil, "its addon stopped sending", "Aaron")
  check(#fleetSent == n, "BST: still waited for")
  run(2)
  check(#fleetSent == n + 1 and fleetSent[#fleetSent][1] == "GP2" and fleetSent[#fleetSent][5]:match("its addon stopped sending$"),
    "BST: no copy of its own came after the line: it is passed on, however lately the addon was heard")
  -- the relayed copy carries the time the line was said, not the time I stopped waiting
  local realNow = BT.Now
  local said = realNow()
  events.CHAT_MSG_GUILD(nil, "timed line", "Aaron")
  BT.Now = function() return said + 2 end
  run(2)
  BT.Now = realNow
  check(#fleetSent == n + 2 and fleetSent[#fleetSent][2]:match("^(%d+)%-") == tostring(said), "BST: a held relay is stamped with the time the line was said")
  -- every spelling of the member's name counts; another member's addon does not
  events.CHAT_MSG_GUILD(nil, "spelled another way", "Aaron")
  N.HeardDirect("Aaron-Realm","spelled another way")
  run(2)
  check(#fleetSent == n + 2, "BST: the member's addon under another spelling of its name cancels too")
  events.CHAT_MSG_GUILD(nil, "another line", "Aaron")
  N.HeardDirect("Aaronson"); N.HeardDirect("Tess"); N.HeardDirect(me); N.HeardDirect(nil)
  run(2)
  check(#fleetSent == n + 3, "BST: only the member's own addon cancels its relay")
  -- a member with no version on record whose addon was heard: waited for from then on
  BT.roster.Fresh = { rankIndex = 7, online = true }
  events.CHAT_MSG_GUILD(nil, "first line", "Fresh")
  check(#fleetSent == n + 4, "BST: a member never seen with the addon is relayed without waiting")
  N.HeardDirect("Fresh")
  events.CHAT_MSG_GUILD(nil, "second line", "Fresh")
  check(#fleetSent == n + 4, "BST: once its addon was heard, the next line is waited for")
  run(1); N.HeardDirect("Fresh","second line"); run(2)
  check(#fleetSent == n + 4, "BST: ... and its own copy cancels the relay")
  -- the election changing while I wait loses nothing: the line still goes
  events.CHAT_MSG_GUILD(nil, "during a change", "Aaron")
  BT.roster.Aaa = { rankIndex = 7, online = true }
  handlers.CG2("Aaa", "GUILD", "x", BT.Security.SHA256(stamp))
  handlers.CR2("Aaa", "GUILD", "x", BT.Security.SHA256(stamp))
  run(2)
  check(#fleetSent == n + 5, "BST: a line I held is passed on even if the relay changed hands meanwhile")
  BT.roster.Aaa, BT.roster.Fresh = nil, nil
  -- cancelling can lose a line: a first name alone counts only when one guildmate has it
  BT.roster["Throk Ironjaw"] = { rankIndex = 7, online = true }
  BT.db.versions["Throk Ironjaw"] = "1.3.0-beta4"
  n = #fleetSent
  events.CHAT_MSG_GUILD(nil, "one Throk", "Throk Ironjaw")
  N.HeardDirect("Throk","one Throk")
  run(2)
  check(#fleetSent == n, "BST: the first name alone is that member when nobody shares it")
  BT.roster["Throk Stonefist"] = { rankIndex = 7, online = true }
  events.CHAT_MSG_GUILD(nil, "two Throks", "Throk Ironjaw")
  N.HeardDirect("Throk","two Throks")
  run(2)
  check(#fleetSent == n + 1, "BST: with two members of that first name, it cancels neither's relay")
  events.CHAT_MSG_GUILD(nil, "exact spelling", "Throk Ironjaw")
  N.HeardDirect("Throk-Ironjaw","exact spelling")
  run(2)
  check(#fleetSent == n + 1, "BST: the full name, however joined, still cancels")
  events.CHAT_MSG_GUILD(nil, "another realm", "Throk Ironjaw")
  N.HeardDirect("Throk Ironjaw-Other","another realm")
  run(2)
  check(#fleetSent == n + 2, "BST: the same names on another realm cancel nothing")
  BT.roster["Throk Ironjaw"], BT.roster["Throk Stonefist"], BT.db.versions["Throk Ironjaw"] = nil, nil, nil
  n=#fleetSent
  events.CHAT_MSG_GUILD(nil,"first of two","Aaron")
  events.CHAT_MSG_GUILD(nil,"second of two","Aaron")
  N.DirectFrame("Aaron","123-123456-1",1,2,BT.Officers.Full("Aaron").."|MAGE||0|second ")
  N.DirectFrame("Aaron","123-123456-1",2,2,"of two")
  run(2)
  check(#fleetSent==n+1 and fleetSent[#fleetSent][5]:match("first of two$"),"BST: direct copy cancels only its matching line")
  n=#fleetSent
  local oldGuard=BT.ChatRelay.Guard
  local allowed=true
  BT.ChatRelay.Guard=function() return function() return allowed end end
  events.CHAT_MSG_GUILD(nil,"revoked during delay","Aaron")
  allowed=false
  run(2)
  check(#fleetSent==n,"BST: losing relay authority while waiting cancels delivery")
  BT.ChatRelay.Guard=oldGuard
  -- a client that just arrived has heard nobody yet: it stands aside for a heartbeat round
  BT.roster.Plain = { rankIndex = 7, online = true }
  n = #fleetSent
  check(not N.Listening() and N.IBridge(), "BST: settled, I bridge")
  N.Arrived()                                             -- (logged in, reloaded, or joined this guild)
  check(N.Listening() and not N.IBridge(), "BST: just arrived: not the bridge yet")
  events.CHAT_MSG_GUILD(nil, "said while I listen", "Plain")
  check(#fleetSent == n, "BST: just arrived: not the relay yet")
  run(19)
  check(N.Listening(), "BST: still listening before a heartbeat round has passed")
  run(1)
  events.CHAT_MSG_GUILD(nil, "said after", "Plain")
  check(not N.Listening() and #fleetSent == n + 1 and N.IBridge(), "BST: having heard no other relay, I take it up")
  BT.roster.Plain = nil
  run(46)
end
do -- a line with its own ID is written whatever another bridge wrote; its second copy is not
  local oldSpell,oldLink,oldInfo=C_Spell,GetSpellLink,GetSpellInfo
  local gameRecipe="|cffffd000|Henchant:2018|h[Blacksmithing: Rough Sharpening Stone]|h|r"
  C_Spell={GetSpellName=function() return "Rough Sharpening Stone" end}
  GetSpellInfo,GetSpellLink=nil,function() return gameRecipe end
  BT.db.versionCaps.Zed,BT.db.versionCaps.Old="S","S"
  local recipeLine=BT.Security.CleanChat("lf |Henchant:2018|h[x]|h pst")
  local n0=#sent
  filter(nil,"CHAT_MSG_GUILD","[TTR] Tess: lf [Rough Sharpening Stone] pst","Zed")
  N.Bridge("The Tide Rises","Tess",recipeLine,nil,nil,"event-recipe")
  run(2.1)
  check(#sent==n0+1 and last()=="[TTR] Tess: lf "..gameRecipe.." pst","BST line with its own ID is written after another bridge's copy ("..(#sent-n0)..")")
  run(12)
  check(#sent==n0+1,"its second copy is not: that line is in guild chat already ("..(#sent-n0)..")")
  BT.db.versionCaps.Zed,BT.db.versionCaps.Old=nil,nil
  C_Spell,GetSpellLink,GetSpellInfo=oldSpell,oldLink,oldInfo
end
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
check(not relay.Option("strict") and not relay.Option("fresh") and not relay.Option("silent"),"legacy policy uses compatibility defaults")
handlers.RLP("Fourth","GUILD","x",localGuild,now+1,"hour",now,"111")
handlers.RLP("Third","GUILD","x",localGuild,now+1,"hour",now,"1X1")
check(not relay.Option("strict"),"malformed and unauthorized flags ignored")
handlers.RLP("Third","GUILD","x",localGuild,now+1,"hour",now,"101")
check(relay.Option("strict") and not relay.Option("fresh") and relay.Option("silent"),"senior policy is applied")
rank=4
check(not relay.Toggle("fresh"),"rank 4 cannot toggle")
rank=0
check(relay.Toggle("fresh") and relay.Option("fresh") and relay.Mode()=="hour","senior toggle preserves duration")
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
-- a bridge's copy written by a guildmate whose addon I have not heard of yet
events.CHAT_MSG_GUILD(nil, "[TTR] Tess: hola a todos", "NoAddon")
events.CHAT_MSG_GUILD(nil, "[Blacktide] Scout Example: hello", "NoAddon")
events.CHAT_MSG_GUILD(nil, "[The Tide Rises] Tess (via Tmem): hola", "NoAddon")
check(#fleetSent == activeOut + 1, "a line shaped like a bridge copy is never relayed, whoever wrote it")
events.CHAT_MSG_GUILD(nil, "[Notes] Tess: an ordinary line", "NoAddon")
check(#fleetSent == activeOut + 2, "brackets that name no Company guild are relayed as usual")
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

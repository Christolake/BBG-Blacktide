-- The guild's channel details (CK): who is believed, and old stored revisions (stand-alone)
local noop = function() end
local stub = function() return setmetatable({}, { __index = function() return noop end }) end
CreateFrame = stub
C_Timer = { After = noop, NewTicker = stub }
local clock = 100
GetTime = function() return clock end
GetNormalizedRealmName = function() if SIM_REALM then return "Realm" end end
GetRealmName = function() return SIM_REALM and "Realm" or "" end
hooksecurefunc = noop
local NOW = 1800000000
local officer = "Lakynn Timesong"
local events = {}
BT = setmetatable({
  On = function(event, fn) events[event] = events[event] or {}; table.insert(events[event], fn) end,
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,   -- (Core.lua: a unit call, no secrets here)
  db = { communityByGuild = { Blacktide = { rev = 0, by = "", allies = {}, chan = { name = "BBGold", pw = "pw", rev = NOW + 999999 } } } },
  roster = { [officer] = { rankIndex = 1 }, Mem = { rankIndex = 7 } },
  Config = { community = { lobby = "BBGLobby", legacyChannels = {} } },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k) return k end,
  Now = function() return NOW end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  Short = function(n) return (tostring(n):gsub("%-[^%-]*$", "")) end,
  IsOfficerName = function(n) local r = n and BT.roster[n]; return r ~= nil and r.rankIndex <= 3 end,
  GuildName = function() return "Blacktide" end,
  InGuild = function() return true end,
  Err = function(w, e) print("ERR", w, e) end,
  UI = stub(),
}, { __index = function() return noop end })
local handlers = {}
BT.Comms = setmetatable({ On = function(k, fn) handlers[k] = fn end }, { __index = function() return noop end })
assert(loadfile("Security.lua"))("Blacktide", BT)
BT.Registry = stub()
assert(loadfile("Network.lua"))("Blacktide", BT)
local N = BT.Network
local function chan() return N.Data().chan end
check(chan() == nil, "channel: poisoned stored credentials are discarded")
for _, invalid in ipairs({-1, 1.5, "bad", NOW + 999999}) do
  BT.db.communityByGuild.Blacktide.chan = {name="BBGold", pw="Passw0rd22", rev=invalid}
  check(chan() == nil, "channel: invalid saved revision is discarded")
end
BT.db.communityByGuild.Blacktide.chan = {name="BBGold", pw="Passw0rd22", rev=NOW}
-- a CK by whisper is never believed, even from our officer
handlers.CK(officer, "WHISPER", "x", NOW + 10, "BBGwhisper", "Passw0rd22")
check(chan().name == "BBGold", "channel: a whispered CK is ignored")
handlers.CK(officer, "GUILD", "x", NOW + 99999, "BBGfuture", "Passw0rd22")
check(chan().name == "BBGold", "channel: a CK far in the future is ignored")
handlers.CK(officer, "GUILD", "x", NOW + 0.5, "BBGfraction", "Passw0rd22")
check(chan().name == "BBGold", "channel: fractional revisions rejected")
handlers.CK("Mem", "GUILD", "x", NOW + 10, "BBGmember", "Passw0rd22")
check(chan().name == "BBGold", "channel: a CK from a member is ignored")
handlers.CK(officer .. "-OtherRealm", "GUILD", "x", NOW + 10, "BBGfake", "Passw0rd22")
check(chan().name == "BBGold", "channel: foreign namesake officer ignored")
handlers.CK(officer, "GUILD", "x", NOW + 10, "BBGnew", "Passw0rd22")
check(chan().name == "BBGnew" and chan().rev == NOW + 10, "channel: legitimate CK stored")

-- A login after the last CK must get its own answer, even inside the cooldown.
local oldAfter, oldBroadcast, oldRealOfficer = BT.After, BT.Comms.Broadcast, BT.RealOfficerSelf
local timers, replies, isOfficer = {}, 0, true
BT.RealOfficerSelf = function() return isOfficer end
BT.After = function(delay, fn) timers[#timers+1] = {delay=delay, fn=fn} end
BT.Comms.Broadcast = function(kind) if kind == "CK" then replies=replies+1 end end
clock=105
handlers.KQ("Mem", "GUILD", "x", 0)
check(#timers == 1 and timers[1].delay >= 25, "channel: late login waits out cooldown")
handlers.KQ("Mem", "GUILD", "x", 0)
check(#timers == 1, "channel: repeated requester rate limited")
handlers.CK(officer, "GUILD", "x", NOW+11, "bad", "x")
clock=131; timers[1].fn()
check(replies==1, "channel: invalid CK cannot cancel pending recovery")
clock=200; handlers.KQ("Mem", "GUILD", "x", 0)
isOfficer=false; timers[2].fn()
check(replies==1, "channel: demoted officer cannot send delayed credentials")
isOfficer=true; clock=270; handlers.KQ("Mem", "GUILD", "x", 0)
BT.roster.Mem=nil; timers[3].fn()
check(replies==1, "channel: departed requester cannot receive delayed credentials")
BT.roster.Mem={rankIndex=7}
BT.After, BT.Comms.Broadcast, BT.RealOfficerSelf = oldAfter, oldBroadcast, oldRealOfficer

-- #28: capture the real registered chat filters, not a copy of their code.
local filters = {}
local oldFilter, oldChannelName, oldSecret = ChatFrame_AddMessageEventFilter, GetChannelName, issecretvalue
ChatFrame_AddMessageEventFilter = function(event, fn) filters[event] = fn end
for _, fn in ipairs(events.PLAYER_LOGIN or {}) do fn() end
local filter = assert(filters.CHAT_MSG_CHANNEL)
local function chat(msg, sender, display, number, base)
  return filter(nil, "CHAT_MSG_CHANNEL", msg, sender, nil, display, nil, nil, nil, number, base)
end
BT.db.communityByGuild.Blacktide.chan.name = "Blacktide"
check(not chat("Join Blacktide!", "Player", "3. General", 3, "General"), "public chat containing channel name remains visible")
check(not chat("Hello", "Blacktide", "3. General", 3, "General"), "sender name cannot hide public chat")
check(not chat("Hello", "Player", "3. Blacktide Fans", 3, "Blacktide Fans"), "channel matching is exact")
check(chat("Hello", "Player", "5. BLACKTIDE", 5, "BLACKTIDE"), "private channel lines are hidden case-insensitively")
check(chat("Hello", "Player", "5. Blacktide", 5, nil), "display channel works without base name")
check(not chat("Blacktide", "Player", "5. Blacktide", 5, "General"), "base name takes precedence")
check(chat("Hello", "Player", "6. BBGLobby", 6, "BBGLobby"), "internal lobby stays hidden")
GetChannelName = function(name) return name == "Blacktide" and 5 or 0 end
check(chat("Hello", "Player", nil, 5, nil), "channel-number fallback")
check(not chat("Blacktide", "Player", nil, 3, nil), "unknown public channel never hides by message")
check(not chat("Blacktide", "Player", nil, nil, nil), "missing channel metadata does not hide public chat")
local notice = assert(filters.CHAT_MSG_CHANNEL_NOTICE)
check(notice(nil, "CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", nil, nil, "5. Blacktide", nil, nil, nil, 5, "Blacktide"), "private channel notices stay hidden")
-- Fleet changes its active name BEFORE the old channel sends leave notices.
do
  local oldJoin,oldLeave,oldClock=JoinTemporaryChannel,LeaveChannelByName,clock
  local previous,ready=BT.Fleet,N.WorldChannelsReady
  local delayed,attempts={},0
  local fixture={L=BT.L,Security=BT.Security,Comms={On=noop},On=noop,After=noop,
    GuildName=function() return "Blacktide" end,ChannelAccess=function() return true end,
    Network=N,db={fleetChan={name="BBGFexample01",pw="fixture"}},HasSisterGuild=function() return true end}
  assert(loadfile("Company.lua"))("Blacktide",fixture)
  BT.Fleet=fixture.Fleet
  JoinTemporaryChannel=function() attempts=attempts+1 end
  GetChannelName=function(n) return n=="BBGFexample01" and 10 or 0 end
  LeaveChannelByName=noop
  fixture.Fleet.Join()
  fixture.db.fleetChan=nil
  fixture.Fleet.Join()
  local function retired(event,base)
    return filters[event](nil,event,"YOU_LEFT","Member",nil,"10. BBGFexample01",nil,nil,nil,10,base)
  end
  for _,event in ipairs({"CHAT_MSG_CHANNEL_NOTICE","CHAT_MSG_CHANNEL_NOTICE_USER","CHAT_MSG_CHANNEL_JOIN","CHAT_MSG_CHANNEL_LEAVE"}) do
    check(retired(event,"bbgfexample01") and retired(event,nil),"rotation hides "..event)
    check(not retired(event,"General") and not retired(event,"BBGFexample02"),"only exact former channel notices")
  end
  check(not retired("CHAT_MSG_CHANNEL","BBGFexample01"),"old names cannot filter ordinary messages")
  clock=clock+61
  check(not retired("CHAT_MSG_CHANNEL_NOTICE","BBGFexample01"),"retired filter expires")
  BT.After=function(sec,fn) if sec==5 then delayed[#delayed+1]=fn end end
  N.WorldChannelsReady=function() return false end
  fixture.db.fleetChan={name="BBGFexample03",pw="fixture"}
  fixture.Fleet.Join()
  fixture.db.fleetChan=nil
  fixture.Fleet.Join()
  N.WorldChannelsReady=function() return true end
  delayed[1]()
  check(attempts==0,"delayed Fleet join skips a retired channel")
  BT.After,BT.Fleet,N.WorldChannelsReady=oldAfter,previous,ready
  JoinTemporaryChannel,LeaveChannelByName,clock=oldJoin,oldLeave,oldClock
end
-- Emblem transformation errors/secret values must leave the original line alone.
BT.Config.guilds = { blacktide = { emblem = { quick = { "blacktide" }, direct = { "blacktide" } }, logo = "logo" } }
BT.db.emblemChat = true
assert(loadfile("Emblem.lua"))("Blacktide", BT)
events.PLAYER_LOGIN[#events.PLAYER_LOGIN]()
local emblem = assert(filters.CHAT_MSG_CHANNEL)
local hide, decorated, sender = emblem(nil, "CHAT_MSG_CHANNEL", "Blacktide!", "Player")
check(not hide and decorated:find("|Tlogo:", 1, true) and sender == "Player", "emblems preserve message visibility and arguments")
check(BT.Emblem.Process("[Blacktide] Player: hello")=="[Blacktide] Player: hello","guild tag stays plain")
local tagged=BT.Emblem.Process("[ BLACK TIDE ] Player: Blacktide!")
check(tagged:find("[ BLACK TIDE ] Player: Blacktide |Tlogo:",1,true)==1,"tag does not consume the emblem in ordinary prose")
local originalProcess = BT.Emblem.Process
BT.Emblem.Process = function() error("failed texture transformation") end
check(emblem(nil, "CHAT_MSG_CHANNEL", "Blacktide!") == false, "failed emblem transformation keeps original")
issecretvalue = function(value) return value == "secret message" end
BT.Emblem.Process = function() error("secret message must not be processed") end
check(emblem(nil, "CHAT_MSG_CHANNEL", "secret message") == false, "secret chat remains untouched")
BT.Emblem.Process = originalProcess
ChatFrame_AddMessageEventFilter, GetChannelName, issecretvalue = oldFilter, oldChannelName, oldSecret
BT.db.communityByGuild.Blacktide.chan.name = "BBGnew"

-- ---------------------------------------------------------------------------
--  Who is speaking on the Armada channel: a first contact is not verified
-- ---------------------------------------------------------------------------
BT.db.senderGuild = {}
BT.SameGuild = function(a, b) return type(a) == "string" and type(b) == "string" and a:lower() == b:lower() end
BT.Registry = { IsMember = function(g) return g == "Sea Wolves" or g == "Blacktide" end }
local ok, own, verified = N.Authenticate("Wolf", "Sea Wolves")
check(ok and not own and verified == false, "armada: a first contact is believed but not verified")
ok, own, verified = N.Authenticate("Wolf", "Sea Wolves")
check(ok and verified == false, "community: repetition is not verification")
check(not N.Authenticate("Wolf", "Blacktide"), "armada: a known sender claiming my guild: refused")
check(not N.Authenticate("Wolf", "Other Guild"), "armada: a known sender claiming another guild: refused")
check(N.SeenGuildOf("Wolf") == nil, "armada: a pin is not a guild the game showed")
check(BT.db.senderGuild.Wolf == nil, "unverified claims are not persisted")
BT.db.senderGuild.Wolf = {g="Other Guild",t=NOW}
check(N.Authenticate("Wolf", "Sea Wolves"), "legacy unverified binding is discarded")
check(BT.db.senderGuild.Wolf == nil, "legacy binding removed")
BT.db.senderGuild.Wolf = {g="Sea Wolves",v=true,t=NOW}
check(N.SeenGuildOf("Wolf") == "Sea Wolves", "armada: seen in the world: the game's guild")
do
  local oldName, oldGuild, oldExists, oldPlayer, oldSame = UnitName, GetGuildInfo, UnitExists, UnitIsPlayer, UnitIsUnit
  local oldFull, oldKey = BT.UnitFullName, BT.SenderKey
  UnitExists, UnitIsPlayer, UnitIsUnit = function() return true end, function() return true end, function() return false end
  GetGuildInfo = function() return "Sea Wolves" end
  BT.SenderKey = function(n, r) return n .. "-" .. r end
  BT.UnitFullName = function() return "Bo Ray" end
  UnitName = function() return "Bo", "Ray" end
  N.VerifyUnit("target")
  check(N.SeenGuildOf("Bo Ray") == "Sea Wolves" and not N.SeenGuildOf("Bo Ray-Ray"),
    "Forever: a confirmed surname is not a realm")
  UnitName = function() return "Bo Ray", "Elsewhere" end
  BT.db.senderGuild["Bo Ray"] = nil
  N.VerifyUnit("target")
  check(not N.SeenGuildOf("Bo Ray") and N.SeenGuildOf("Bo Ray-Elsewhere") == "Sea Wolves",
    "a genuine realm stays in the observed player's key")
  UnitName, GetGuildInfo, UnitExists, UnitIsPlayer, UnitIsUnit = oldName, oldGuild, oldExists, oldPlayer, oldSame
  BT.UnitFullName, BT.SenderKey = oldFull, oldKey
end

-- ---------------------------------------------------------------------------
--  Fleet guild chat (GP) from the other ship
-- ---------------------------------------------------------------------------
BT.IsSisterGuild = function(g) return g == "The Tide Rises" end
BT.Security.CleanChat = BT.Security.CleanChat or function(t) return t end
local shown
N.ShowChat = function(g, author, class, full, text, via, unverified, race, sex) shown = { g = g, author = author, full = full, text = text, via = via, unverified = unverified, race=race, sex=sex } end
local roster
BT.Fleet = { Member = function(g, name) if not roster then return nil end; return roster[name] ~= nil end }
local n = 0
local function gp(sender, verified, text, author, relayed)
  shown, n = nil, n + 1
  BT.Comms.fromChannel, BT.Comms.fromGuild, BT.Comms.fromOwn, BT.Comms.fromVerified = "fleet", "The Tide Rises", false, verified
  handlers.GP(sender, "CHANNEL", "x", 1, 1, "MAGE", "", text .. n, author or "", relayed and "1" or "")
  BT.Comms.fromChannel, BT.Comms.fromGuild, BT.Comms.fromOwn, BT.Comms.fromVerified = nil, nil, true, true
  return shown
end
local s = gp("Tess", false, "hi")
check(s and s.unverified == true, "fleet chat: a sender the other ship's roster can't confirm yet: shown marked unverified")
s = gp("Tess", true, "hi")
check(s and not s.unverified and s.author == "Tess", "fleet chat: a confirmed sender: a normal line")
roster = { Tess = true, Tmem = true }
check(gp("Tess", true, "x", "Stranger", true) == nil, "fleet chat: a relayed line whose author is not on that ship's roster: dropped")
s = gp("Tess", true, "x", "Tmem", true)
check(s and s.author == "Tmem" and s.via == "Tess" and not s.unverified, "fleet chat: a relayed line of a member: shown, with who passed it on")
check(gp("Tess", false, "x", "Tmem", true) == nil, "fleet chat: an unverified sender cannot pass lines on")
roster = nil
s = gp("Tess", true, "x", "Tmem", true)
check(s and s.unverified == true, "fleet chat: relayed while the roster is unknown: marked unverified")
do
  local function legacy(sender, text, author, relayed)
    shown = nil
    BT.Comms.fromChannel, BT.Comms.fromGuild, BT.Comms.fromOwn, BT.Comms.fromVerified = "fleet", "The Tide Rises", false, true
    handlers.GP(sender, "CHANNEL", "x", 1, 1, "MAGE", "", text, author or "", relayed and "1" or "")
    BT.Comms.fromChannel, BT.Comms.fromGuild, BT.Comms.fromOwn, BT.Comms.fromVerified = nil, nil, true, true
    return shown
  end
  check(legacy("Throk-Ironjaw", "welcome aboard") ~= nil, "fleet chat: a direct line under a two-part name is shown")
  check(legacy("Tess", "welcome aboard", "Throk Ironjaw", true) == nil, "fleet chat: its relayed copy under the spaced name is not shown again")
  check(legacy("Tess", "welcome aboard", "Throk Stonefist", true) ~= nil, "fleet chat: the same words from a member who shares the first name are shown")
end
-- a bridge's copy of our own line, passed back by a relayer that did not know the bridge: an echo
check(gp("Tess", true, "[Blacktide] Scout Example: hello ", "Tmem", true) == nil, "fleet chat: a relayed line shaped like a bridge copy of my guild's chat is dropped")
check(gp("Tess", true, "[The Tide Rises] Tess: hi ", "Tmem", true) == nil, "fleet chat: ... and one naming the other guild")
roster = { Tess = true, Tmem = true }
check(gp("Tess", true, "[blacktide]  Scout: x ", "Tmem", true) == nil, "fleet chat: ... whatever the case, and from a confirmed author too")
s = gp("Tess", true, "[Notes] Scout: x ", "Tmem", true)
check(s and s.author == "Tmem", "fleet chat: brackets that name no Company guild are an ordinary line")
s = gp("Tess", true, "selling [Blacktide] tabard: cheap ", "Tmem", true)
check(s and s.author == "Tmem", "fleet chat: a guild's name later in the line is an ordinary line")
s = gp("Tess", true, "[Blacktide] Scout: typed by hand ")
check(s and s.author == "Tess", "fleet chat: a member's own line is never taken for an echo")
roster = nil
-- A link can cross a transport fragment. Sanitize only after assembly.
local previousClean = BT.Security.CleanChat
local fragmented = "|cnIQ1:|Hitem:15846:::::::47:1485:::::::Player-7057-00AA9014:|h[Salt Shaker]|h|r"
local sanitizerCalls = 0
BT.Security.CleanChat = function(t)
  sanitizerCalls = sanitizerCalls + 1
  if t == fragmented then return "[Salt Shaker]" end
  return "bad fragment"
end
BT.Comms.fromChannel, BT.Comms.fromGuild, BT.Comms.fromOwn, BT.Comms.fromVerified = "fleet", "The Tide Rises", false, true
BT.db.communitySeen = BT.db.communitySeen or {}
handlers.GC("Tess", "CHANNEL", "x", 1, 1, "MAGE", "Tess\t Vale", "Community alias check")
check(shown and shown.full == "Tess Vale", "legacy GC sanitizes display names")
shown=nil
sanitizerCalls = 0
handlers.GP("Tess", "CHANNEL", "x", 1, 2, "MAGE", "Tess\t Vale", fragmented:sub(1,42), "", "")
check(not shown and sanitizerCalls==0, "legacy GP waits for complete message before cleaning")
handlers.GP("Tess", "CHANNEL", "x", 2, 2, "MAGE", "Tess\t Vale", fragmented:sub(43), "", "")
check(shown and shown.text=="[Salt Shaker]" and sanitizerCalls==1, "legacy GP reassembles an item link before cleaning")
check(shown and shown.full == "Tess Vale", "legacy GP sanitizes display names after reassembly")
BT.Security.CleanChat = previousClean
-- BST chat uses separate message IDs and preserves relay attribution.
BT.Trust={Enabled=function() return true end}
BT.Officers={Full=function(n) return n end}
BT.Fleet.TrustStamp=function() return "generation-1" end
roster={Tess=true,Tmem=true}
local function gp2(sender,verified,id,part,total,text)
  BT.Comms.fromChannel,BT.Comms.fromGuild,BT.Comms.fromOwn,BT.Comms.fromVerified="fleet","The Tide Rises",false,verified
  handlers.GP2(sender,"CHANNEL","x",tostring(NOW).."-123456-"..id,tostring(part),tostring(total),text)
end
shown=nil
gp2("Tess",true,"1",2,2,"world")
gp2("Tess",true,"2",1,2,"Tmem|MAGE||1|different")
gp2("Tess",true,"1",1,2,"Tmem|MAGE||1|hello ")
check(shown and shown.text=="hello world" and shown.via=="Tess" and shown.author=="Tmem","BST chat interleaved fragments stay separate and show relay")
shown=nil
gp2("Tess",true,"1",1,2,"Tmem|MAGE||1|replay ")
gp2("Tess",true,"1",2,2,"attack")
check(not shown,"BST chat rejects repeated message identity")
gp2("Tess",true,"3",1,1,"Stranger|MAGE||1|forged")
check(not shown,"BST chat refuses out-of-roster relay author")
gp2("Tess",false,"4",1,1,"Tmem|MAGE||1|fake relay")
check(not shown,"BST chat refuses unverified relay reporter")
gp2("Tess",false,"5",1,1,"Tmem|MAGE||0|unverified direct")
check(shown and shown.author=="Tess" and shown.unverified,"BST direct identity is game sender, not claimed author")
shown=nil
gp2("Tess",true,"6",1,1,"Tess|MAGE||0|repeat")
check(shown and shown.text=="repeat","BST direct message shown")
shown=nil
gp2("Tess",true,"7",1,1,"Tess|MAGE||0|repeat")
check(shown and shown.text=="repeat","BST distinct direct event with same text is not discarded")
do
  local function line(sender,id,body,expected,why)
    shown=nil
    gp2(sender,true,tostring(id),1,1,body)
    check((shown~=nil)==expected,why)
  end
  local direct="Tmem|MAGE||0|welcome"
  local relay="Tmem|MAGE||1|welcome"
  line("Tmem",101,direct,true,"direct welcome is shown")
  line("Tess",102,relay,false,"relay after direct is one welcome")
  line("Other",103,relay,false,"a second relay does not add another welcome")
  line("Tess",104,relay,true,"a distinct repeat from the same relay survives")
  line("Tmem",105,direct,false,"direct copy after the second relay is suppressed")
  line("Tmem",106,direct,true,"a third direct welcome survives")
  line("Tess",107,"Tess|MAGE||0|welcome",true,"another author can welcome too")
  line("Tess",108,relay.."!",true,"punctuation distinguishes messages")
  line("Tmem",110,direct.." again",true,"original before fragment repair")
  local earlier=clock
  clock=clock+12
  line("Tess",111,relay.." again",false,"delayed repair uses original send time")
  clock=earlier
  local old=NOW
  NOW=NOW+5
  line("Other",109,relay,true,"a later identical greeting is a new event")
  NOW=old
end
-- Forever's two names: the channel sender and the guild chat author of one
-- speaker are not always spelled alike.
do
  local function line(sender,id,body,expected,why)
    shown=nil
    gp2(sender,true,tostring(id),1,1,body)
    check((shown~=nil)==expected,why)
  end
  roster["Throk Ironjaw"]=true
  roster["Throk Stonefist"]=true
  roster["Throk Ironjaw-Other"]=true
  line("Throk-Ironjaw",201,"x|MAGE||0|welcome all",true,"two names: the direct line is shown")
  line("Tess",202,"Throk Ironjaw|MAGE||1|welcome all",false,"two names: its relayed copy under the spaced name is the same line")
  line("Tess",203,"Throk Ironjaw|MAGE||1|hail",true,"two names: a relayed line is shown")
  line("Throk",204,"x|MAGE||0|hail",false,"two names: its direct copy under the first name alone is the same line")
  line("Throk Ironjaw",205,"x|MAGE||0|hail",true,"two names: a repeat by the same route still appears")
  line("Tess",211,"Throk Ironjaw-Other|MAGE||1|hail",true,"two names: the same names on another realm are another speaker")
  line("Throkk",206,"x|MAGE||0|welcome all",true,"two names: a longer first name is someone else")
  -- two members who share a first name are two speakers
  line("Throk-Ironjaw",207,"x|MAGE||0|same words",true,"shared first name: one member's direct line")
  line("Tess",208,"Throk Stonefist|MAGE||1|same words",true,"shared first name: another member's relayed line is not taken for its copy")
  line("Tess",209,"Throk Ironjaw|MAGE||1|same words",false,"shared first name: the first member's own relayed copy still is")
  line("Throk-Otherrealm",210,"x|MAGE||0|same words",true,"a same-named player of another realm is someone else")
  roster["Throk Ironjaw"],roster["Throk Stonefist"],roster["Throk Ironjaw-Other"]=nil,nil,nil
end
do
  local function parts(n) local a,b=N.NameParts(n); return a.."|"..b end
  check(parts("Throk Ironjaw")=="throk|ironjaw" and parts("Throk Ironjaw-Ironjaw")=="throk|ironjaw"
    and parts("Throk-Ironjaw")=="throk|ironjaw" and parts(" THROK ")=="throk|" and parts("")=="|" and parts(nil)=="|",
    "every spelling of a name splits into the same first name and rest")
  check(parts("Throk Ironjaw-Other")=="throk|ironjawother" and not N.SameSpeaker("ironjaw","ironjawother"),
    "the same two names on another realm are someone else")
  check(N.SameSpeaker("ironjaw","ironjaw") and N.SameSpeaker("","ironjaw") and N.SameSpeaker("ironjaw","") and not N.SameSpeaker("ironjaw","stonefist"),
    "the rest must match unless one spelling has none")
end
gp2("Tess",true,"8",1,1,"Tmem|MAGE|R1:Orc:3|1|portrait")
check(shown and shown.race=="Orc" and shown.sex==3 and shown.full=="","verified relay portrait separated from RP name")
gp2("Tess",true,"9",1,1,"Tmem|MAGE|R1:Orc:9|1|invalid portrait")
check(shown and shown.text=="invalid portrait" and not shown.race and not shown.sex and shown.full=="","invalid portrait ignored")
do
  local copy="[Blacktide] River Stone: meet at camp"
  N.RememberGuildLine("River Stone","meet at camp")
  shown=nil
  gp2("Tess",true,"10",1,2,"Tmem|MAGE||1|[Blacktide] River ")
  gp2("Tess",true,"10",2,2,"Stone: meet at camp")
  check(not shown,"BST suppresses a returning guild message after reassembly")
  gp2("Tess",true,"11",1,1,"Tess|MAGE||0|"..copy)
  check(shown and shown.text==copy,"BST keeps a directly typed quote")
  shown=nil
  gp2("Tess",true,"12",1,1,"Tmem|MAGE||1|"..copy.." now")
    check(not shown,"BST also rejects a bridge copy absent from local history")
    gp2("Tess",true,"13",1,1,"Tmem|MAGE||1|meet at camp now")
    check(shown and shown.text=="meet at camp now","BST keeps ordinary messages from the same author")
  local oldClock=clock
  clock=clock+31
  check(not N.IsGuildEcho(copy),"guild echo matching expires")
  clock=oldClock
end
BT.Trust=nil
-- joining a channel: never a burst ("You are doing that too fast")
local joins = 0
JoinTemporaryChannel = function() joins = joins + 1 end
GetChannelName = function() return 0 end
for _ = 1, 20 do N.TryJoin("BBGFtest", "pw") end
check(joins == 1, "join: twenty asks in a row are one try")
clock = clock + 31
N.TryJoin("BBGFtest", "pw")
clock = clock + 31
N.TryJoin("BBGFtest", "pw")
check(joins == 2, "join: then it waits longer after each try that did not take (" .. joins .. ")")
GetChannelName = function() return 7 end
check(N.TryJoin("BBGFtest", "pw") == false, "join: nothing once joined")
do
  local after,channel=BT.After,GetChannelName
  local delayed
  GetChannelName=function() return 0 end
  clock=clock+100
  BT.After=function(sec,fn) if sec==1.5 then delayed=fn end end
  N.TryJoin("BBGFfirst","fixture")
  N.TryJoin("BBGFsecond","fixture")
  check(joins==3 and delayed,"different channel joins are staggered too")
  clock=clock+1.5
  delayed()
  check(joins==4,"second channel still joins")
  BT.After,GetChannelName=after,channel
end


-- Guild membership changes should request credentials, even without a relog.
local guild, askedKinds, jobs = "Blacktide", {}, {}
local prevGuild, prevIn, prevAfter, prevBroadcast = BT.GuildName, IsInGuild, BT.After, BT.Comms.Broadcast
BT.GuildName=function() return guild end
IsInGuild=function() return guild~=nil end
BT.After=function(delay,fn) if delay==20 then jobs[#jobs+1]=fn end end
BT.Comms.Broadcast=function(kind) askedKinds[#askedKinds+1]=kind end
for _,fn in ipairs(events.PLAYER_LOGIN or {}) do fn() end
local function change(g)
  guild=g; for _,fn in ipairs(events.PLAYER_GUILD_UPDATE or {}) do fn() end
end
change(nil); change("The Tide Rises"); change("The Tide Rises")
check(#jobs==2, "community: only login and actual guild join schedule credential requests")
jobs[1]()
check(#askedKinds==0, "community: stale login request is cancelled on guild change")
jobs[2]()
check(#askedKinds==2 and askedKinds[1]=="CQ" and askedKinds[2]=="KQ", "community: new guild membership requests configuration and credentials")
BT.GuildName, IsInGuild, BT.After, BT.Comms.Broadcast=prevGuild, prevIn, prevAfter, prevBroadcast
-- our hidden channels never take /1 from the game's own: they wait for them,
-- and are moved after them (the chat settings' drag and drop)
do
  local list = { { 1, "BBGlobby" }, { 2, "General - Elwynn Forest" }, { 3, "Trade - City" } }
  local oldList, oldCI = GetChannelList, C_ChatInfo
  GetChannelList = function()
    local out = {}
    for _, c in ipairs(list) do out[#out + 1] = c[1]; out[#out + 1] = c[2]; out[#out + 1] = false end
    return unpack(out)
  end
  local N = BT.Network
  local oldOurs = N.ChannelName
  C_ChatInfo = { SwapChatChannelsByChannelIndex = function(a, b)
    local x, y
    for _, c in ipairs(list) do if c[1] == a then x = c elseif c[1] == b then y = c end end
    x[1], y[1] = b, a
  end }
  if N.ChannelsAfterWorld then
    local lobby = (BT.Config.community or {}).lobby
    if lobby then
      list[1][2] = lobby
      check(N.ChannelsAfterWorld(), "channels: ours moved after the game's own")
      table.sort(list, function(a, b) return a[1] < b[1] end)
      check(list[3][2] == lobby and list[1][2]:find("General", 1, true), "channels: General back to /1")
      check(N.WorldChannelsReady(), "channels: the game's own are in")
      list = { { 1, lobby } }
      check(not N.WorldChannelsReady(), "channels: only ours: wait for the game's own")
    end
  end
  GetChannelList, C_ChatInfo = oldList, oldCI
end

BT = nil


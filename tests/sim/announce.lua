-- Announcements received from other guilds (stand-alone)
-- AP / AC receiving: banner only for signed officers of the sender's guild
local F = dofile("tests/fixtures.lua")
local clock = 0
GetTime = function() return clock end
GetNormalizedRealmName = function() if SIM_REALM then return "Realm" end end
GetRealmName = function() return SIM_REALM and "Realm" or "" end
C_Timer = { NewTicker = function() return {} end, After = function() end }
CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end
local handlers, pushed, chat, events = {}, {}, {}, {}
local noop = function() end
BT = setmetatable({
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,   -- (Core.lua: a unit call, no secrets here)
  db = {}, roster = {},
  Config = { guilds = {
    blacktide = { key = "blacktide", displayName = "Blacktide", nameMatch = { "blacktide" }, company = "blacktide", officerMaxRank = 3 },
    tiderises = { key = "tiderises", displayName = "The Tide Rises", nameMatch = { "the tide rises" }, company = "blacktide", officerMaxRank = 2 },
    other = { key = "other", displayName = "Sea Wolves", nameMatch = { "sea wolves" } } },
    authority = { guild = "Blacktide", e = "010001", keys = { { name = "Test", role="gm", n= F.n } } } },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, a) return k .. ":" .. tostring(a) end,
  Now = function() return F.now end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  GuildName = function() return "Blacktide" end,
  InGuild = function() return true end,
  HasSisterGuild = function() return true end,
  CompanyOf = function(g) if g and (g:lower() == "blacktide" or g:lower() == "the tide rises") then return "blacktide" end end,
  IsSisterGuild = function(g) return g == "The Tide Rises" end,
  GuildCfgByName = function(g) for _, c in pairs(BT.Config.guilds) do if g and g:lower() == c.nameMatch[1] then return c end end end,
  Print = noop, Err = function(w, e) print("ERR", w, e) end, On = function(ev,fn) events[ev]=fn end, After = noop,
  GuildEmblem = noop,
  UI = setmetatable({}, { __index = function() return noop end }),
}, { __index = function(_, k) return noop end })
BT.Comms = { On = function(k, fn) handlers[k] = fn end, Lobby = noop, Broadcast = noop, LobbyId = function() return 1 end }
BT.Network = {
  ShowChat = function(g, sender, class, full, text) chat[#chat + 1] = g .. "|" .. sender .. "|" .. text end,
  ShowsBanners = function(g) return g == "The Tide Rises" or g == "Sea Wolves" end, IsAlly = function() return true end,     -- (Sea Wolves: banners ticked)
  ColoredGuild = function(g) return g end,
}
local function load(file) assert(loadfile(file))("Blacktide", BT) end
local productionConfig = {}
assert(loadfile("Config.lua"))("Blacktide", productionConfig)
BT.CompanyOfficerMaxRank = productionConfig.CompanyOfficerMaxRank
load("Security.lua"); load("Officers.lua"); load("Alerts.lua")
do
  local oldClub,oldChatInfo=C_Club,C_ChatInfo
  local oldGetter,oldSecret=GetGuildRosterMOTD,issecretvalue
  local calls=0
  GetGuildRosterMOTD=function() calls=calls+1;error("protected query") end
  issecretvalue=function(v) return v=="hidden" end
  for _,mode in ipairs({"normal","missing","secret","late","changed","early","afterGreeting","reload","locked","otherClub","hiddenClub"}) do
    local login,callbacks,timers,alerts={},{},{},{}
    local guild="Home"
    C_ChatInfo={InChatMessagingLockdown=function() return mode=="locked" end}
    C_Club={GetGuildClubId=function() return 1 end,GetClubInfo=function()
      if mode=="locked" then calls=calls+1 end
      return {name=mode=="otherClub" and "Other" or "Home",
        broadcast=mode=="hiddenClub" and "hidden" or (mode=="reload" or mode=="otherClub" or mode=="locked") and " Rally here " or ""}
    end}
    local client=setmetatable({
      db={},me="Demo",GuildName=function() return guild end,
      MyGuildCfg=function() return {displayName=guild} end,
      On=function(event,fn)
        if event=="PLAYER_LOGIN" then login[#login+1]=fn else callbacks[event]=fn end
      end,
      After=function(delay,fn) timers[delay]=fn end,
      Comms=setmetatable({On=noop},{__index=function() return noop end}),
    },{__index=BT})
    assert(loadfile("Alerts.lua"))("Blacktide",client)
    client.Alerts.Push=function(a) alerts[#alerts+1]=a end
    for _,fn in ipairs(login) do fn("PLAYER_LOGIN") end
    local function message(value) callbacks.GUILD_MOTD("GUILD_MOTD",value) end
    if mode=="normal" or mode=="changed" then message("  Rally here  ") end
    if mode=="early" then
      guild=nil;message("Rally here");guild="Home"
      callbacks.PLAYER_GUILD_UPDATE("PLAYER_GUILD_UPDATE")
    end
    if mode=="secret" then message("hidden") end
    if mode=="changed" then guild="Other";callbacks.PLAYER_GUILD_UPDATE("PLAYER_GUILD_UPDATE") end
    timers[18]()
    check(#alerts==((mode=="normal" or mode=="early" or mode=="reload") and 1 or 0),"welcome first timer: "..mode)
    if mode=="late" then message("Rally here") end
    timers[24]()
    if mode=="afterGreeting" then
      message("Late bulletin")
      check(#alerts==2 and alerts[2].bannerOnly and alerts[2].text=="Late bulletin","late MOTD without repeating the greeting")
    else timers[90]() end
    message("Updated")
    check(#alerts==(mode=="afterGreeting" and 2 or 1) and alerts[1].kind=="welcome" and client.Alerts.CurrentMotd()=="Updated","one greeting and fresh editor value: "..mode)
    check((alerts[1].text:find("Rally here",1,true)~=nil)==(mode=="normal" or mode=="late" or mode=="early" or mode=="reload"),"welcome guild scope: "..mode)
    if mode=="reload" then
      check(alerts[1].text:sub(alerts[1].typeFrom)=="Rally here","only the bulletin is animated")
    end
    message("   ")
    check(not client.Alerts.CurrentMotd(),"empty MOTD clears editor")
  end
  check(calls==0,"welcome never calls the protected MOTD getter")
  -- Only full greetings restart the six-hour interval.
  do
    local db,bulletin={welcomeSeen={Demo={day="2026-12-14"}}}, "Rally here"
    local function at(day,hour,min) return os.time({year=2026,month=12,day=day,hour=hour,min=min or 0}) end
    local now=at(14,22)
    local oldDate,oldTime=date,time
    date,time=os.date,function() return now end
    C_ChatInfo={InChatMessagingLockdown=function() return false end}
    C_Club={GetGuildClubId=function() return 1 end,GetClubInfo=function() return {name="Home",broadcast=bulletin} end}
    local function login()
      local hooks,timers,alerts={},{},{}
      local client=setmetatable({
        db=db,me="Demo",GuildName=function() return "Home" end,
        MyGuildCfg=function() return {displayName="Home"} end,
        On=function(event,fn) if event=="PLAYER_LOGIN" then hooks[#hooks+1]=fn end end,
        After=function(delay,fn) timers[delay]=fn end,
        Comms=setmetatable({On=noop},{__index=function() return noop end}),
      },{__index=BT})
      assert(loadfile("Alerts.lua"))("Blacktide",client)
      client.Alerts.Push=function(a) alerts[#alerts+1]=a end
      for _,fn in ipairs(hooks) do fn("PLAYER_LOGIN") end
      timers[18]();timers[24]()
      return alerts
    end
    local a=login()
    check(#a==1 and a[1].kind=="welcome" and not a[1].bannerOnly,"first login upgrades daily greeting")
    now=at(15,3)
    check(#login()==0,"midnight does not reset the greeting")
    bulletin="New plan"
    now=at(15,4)-1
    a=login()
    check(#a==1 and a[1].bannerOnly and a[1].text=="New plan","one second early: only the new guild message")
    check(#login()==0,"... and only once")
    now=at(15,4)
    a=login()
    check(#a==1 and not a[1].bannerOnly,"exactly six hours: greeting again")
    now=at(15,6)
    check(#login()==0,"old 6 am reset does not repeat the greeting")
    for _,hour in ipairs({10,16,22}) do
      now=at(15,hour)
      check(#login()==1 and #login()==0,"one greeting at hour "..hour)
    end
    date,time=oldDate,oldTime
  end
  C_Club,C_ChatInfo=oldClub,oldChatInfo
  GetGuildRosterMOTD,issecretvalue=oldGetter,oldSecret
end
do
  local A = BT.Alerts
  local decorated=A.DiscordText("Check Discord in #valley-of-wisdom!")
  local oldFonts=BT.GameFonts
  BT.GameFonts=function() return false end
  check(A.DiscordText("Discord",true):find("Discord:14:14:0:3|t",1,true),"banner icon aligned to custom font")
  BT.GameFonts=function() return true end
  check(A.DiscordText("#valley-of-wisdom",true):find("Discord:12:12:0:2|t",1,true),"channel icon aligned to game font")
  BT.GameFonts=oldFonts
  check(decorated:find("Discord:0:0:0:0|t",1,true),"chat icon uses the line font size")
  local _,icons=decorated:gsub("|T","")
  check(icons==1 and decorated:find("5865f2Discord|r",1,true) and decorated:find("a5afff#valley-of-wisdom|r!",1,true),"Discord brand and channel share a single icon")
  check(A.DiscordText("#valley-of-wisdom"):find("Media\\Discord:",1,true),"standalone Discord channel gets its own icon")
  local untouched="https://discord.gg/test #123 |Hitem:99|h[Discord #test-room]|h discordance"
  check(A.DiscordText(untouched)==untouched,"links, numeric IDs and word fragments unchanged")
  BT.db.discordLabels=false
  check(A.DiscordText("DISCORD #test-room")=="DISCORD #test-room","Discord presentation can be disabled")
  BT.db.discordLabels=nil
  local gold="|cffb89a62"
  local sample=A.BannerText('Read "Raid and Loot Rules" and “BBG Blacktide” in «Discord».')
  check(sample:find(gold.."Raid and Loot Rules|r",1,true) and sample:find(gold.."BBG Blacktide|r",1,true)
    and sample:find("5865f2Discord|r",1,true),"paired quotations in gold preserve Discord branding")
  local item='|cff0070dd|Hitem:1|h[The "Blue" Ring]|h|r'
  check(A.BannerText(item)==item and A.BannerText('"'..item..' and more"'):find(item..gold.." and more|r",1,true),"quoted item links intact and gold resumed")
  check(A.BannerText([[Don't change "unfinished]])==[[Don't change "unfinished]] and
    A.BannerText("Read 'the rules'"):find(gold.."the rules|r",1,true),"apostrophes and unpaired quotes preserved")
  BT.db.quoteHighlight=false
  check(A.BannerText('"Rules"')=='"Rules"',"quote highlighting can be disabled")
  BT.db.quoteHighlight=nil
  local oldCfg, oldTag = BT.MyGuildCfg, BT.PlayerTag
  local oldChat, oldNext = DEFAULT_CHAT_FRAME, A.Next
  local oldWM,wm=BT.WhisperLink,{}
  BT.WhisperLink={Alert=function(line) wm[#wm+1]=line end}
  local shown, echoes = 0, 0
  local lastLine
  DEFAULT_CHAT_FRAME = {AddMessage=function(_,line) echoes=echoes+1;lastLine=line end}
  BT.MyGuildCfg = function() return BT.Config.guilds.blacktide end
  BT.PlayerTag = function(who) return who end
  BT.BannerIcon = function() return "icon" end
  BT.db.alerts, BT.db.alertChat = true, true
  A.Next = function() shown=shown+1 end
  check(A.KindOn("crafting") and A.KindOn("gathering") and A.KindOn("secondary"), "profession defaults")
  BT.db.alertKinds={profession=false}
  A.SetKind("gathering",true)
  check(not A.KindOn("crafting") and A.KindOn("gathering") and not A.KindOn("secondary"), "legacy mute with one override")
  for _,id in ipairs({164,186,182,393,185,356,129}) do
    A.AnnounceProfession("Member"..id,A.ProfessionName(id),300,id)
  end
  check(shown==3 and echoes==7,"only gathering banners, all professions in chat")
  A.SetKind("gathering",false)
  A.SetKind("secondary",true)
  for _,id in ipairs({171,186,185,356,129}) do
    A.AnnounceProfession("Other"..id,A.ProfessionName(id),300,id)
  end
  check(shown==6 and echoes==12,"secondary banners with all categories in chat")
  BT.db.alerts,BT.db.alertChat,BT.db.emblemChat=false,false,false
  A.Push({title="Test",text="Optional"})
  check(shown==6 and echoes==13 and not lastLine:find("|T",1,true),"legacy chat mute ignored, logo hidden")
  A.Push({title="Test",text="Unverified",sound="officer"})
  check(shown==6 and echoes==14,"sound alone does not force a banner")
  A.Push({title="Test",text="Council",sound="officer",verified=true})
  A.Push({title="Test",text="Council",sound="officer",verified=true})
  check(shown==7 and echoes==15,"verified announcement mandatory and deduplicated")
  check(#wm==15 and wm[15]==lastLine,"WM receives deduplicated banner text")
  A.Push({kind="welcome",text="Welcome"})
  check(#wm==15,"greeting stays out of WM")
  DEFAULT_CHAT_FRAME=nil
  A.Push({kind="level",chatOnly=true,text="Remote milestone",guild="Other"})
  check(#wm==16 and wm[16]:find("Remote milestone",1,true),"remote milestone reaches WM independently")
  BT.WhisperLink=oldWM
  BT.db.emblemChat=nil
  BT.db.alertKinds, BT.db.alerts, BT.db.alertChat = nil,nil,nil
  DEFAULT_CHAT_FRAME, A.Next = oldChat, oldNext
  BT.MyGuildCfg, BT.PlayerTag = oldCfg, oldTag
end
BT.Alerts.Push = function(a) pushed[#pushed + 1] = a end
BT.Alerts.GuildColor = function() return { 1, 0, 0 } end

local function recv(kind, sender, guild, text, unverified)
  BT.Comms.fromGuild, BT.Comms.fromOwn = guild, false
  BT.Comms.fromChannel = (kind == "AP") and "fleet" or "community"
  BT.Comms.fromVerified = not unverified
  clock = clock + 1
  handlers[kind](sender, "CHANNEL", "x", text)
  BT.Comms.fromGuild, BT.Comms.fromOwn = nil, true
end
local function last() return pushed[#pushed], chat[#chat] end

-- no signed list yet
recv("AP", "Tia", "The Tide Rises", "raid at 8")
check(#pushed == 0 and chat[1] == "The Tide Rises|Tia|raid at 8", "no signed list: a chat line, no banner")

-- install the signed list (v2: Tia is a Tide Rises officer)
local d = SIM_REALM and F.officers.v2 or F.officers.plain
local all = d.text .. "|" .. d.sig
local chunks = {}
for i = 1, #all, 170 do chunks[#chunks + 1] = all:sub(i, i + 169) end
for i, c in ipairs(chunks) do handlers.OD("Carol", "GUILD", "x", i, #chunks, d.version, c) end
check(BT.Officers.IsOfficer("The Tide Rises", "Tia"), "signed list installed")

recv("AP", "Tia", "The Tide Rises", "raid at 9")
local p = pushed[#pushed]
check(#pushed == 1 and p.title == "alert_t_company_officer:The Tide Rises" and not p.chatOnly and p.verified == true, "signed officer of the sister guild: officer banner with verified seal")

recv("AP", "Mallory", "The Tide Rises", "free gold|nsecond line\nfake")
check(#pushed == 1 and chat[#chat] == "The Tide Rises|Mallory|free gold/nsecond line fake", "not signed: plain chat line, no banner, no control chars, no escapes")

recv("AP", "Alice", "Sea Wolves", "hi")
check(#pushed == 1 and #chat == 2, "AP from a guild outside the company is dropped")

local nChat = #chat
recv("AC", "Alice", "The Tide Rises", "claims tide")
check(#pushed == 1 and #chat == nChat, "an Armada (AC) message claiming to be the other ship of the Fleet: dropped")
recv("AP", "Stranger", "The Tide Rises", "unverified claim", true)
check(#pushed == 1 and #chat == nChat, "an unverified speaker on the Fleet channel (AP): dropped")

recv("AC", "Wolf", "Sea Wolves", "armada news")
local p2 = pushed[#pushed]
check(#pushed == 2 and p2.title == "alert_t_allied" and p2.text:find("alert_unverified", 1, true) and p2.color[1] == 0.55 and not p2.verified, "allied guild with banners ticked: ALLIED banner, marked not verified, grey")
recv("AC", "Shark", "Other Guild", "hi")
check(#pushed == 2 and chat[#chat] == "Other Guild|Shark|hi", "allied guild without banners ticked: chat line")

-- receiver-side limit: 5 per sender every 10 minutes
local before = #pushed
for i = 1, 8 do recv("AP", "Tia", "The Tide Rises", "spam " .. i) end
check(#pushed - before == 3, "receiver limit: 5 per sender per 10 min (2 used before), got " .. (#pushed - before))


-- a guildmate mastered a profession (PM): the name shown is the addon's own, from the id
local realProfession = BT.Alerts.AnnounceProfession
local prof
BT.Alerts.AnnounceProfession = function(who, name, rank) prof = name end
local function pm(sender, skill, id) BT.roster[sender]={};prof = nil; handlers.PM(sender, "GUILD", "x", skill, 300, id) return prof end
check(pm("Mem1", "Forge", "164") == "prof_164", "profession: by its id")
check(pm("Mem2", "Anything |cffff0000at all|r", "164") == "prof_164", "profession: with an id, the text sent is never shown")
check(pm("Mem3", "Herrería", nil) == "prof_164", "profession: an older version (no id): a name the addon knows")
check(pm("Mem4", "Evil Corp", nil) == nil, "profession: an unknown name and no id: nothing")
check(pm("Mem5", "Evil Corp", "9999") == nil, "profession: an id that is not a profession: nothing")
check(pm("Mem6", "Mining", nil) == "prof_186", "profession: gathering ones too")

-- Real local event captures both Lua return values and shares persistent IDs.
BT.me="Miner";BT.db.announced={};BT.MyGuildCfg=function() return BT.Config.guilds.blacktide end
BT.IsMe=function(n)return n==BT.me end
local sent={}
BT.Comms.Broadcast=function(...) sent[#sent+1]={...} end
BT.Comms.Fleet=function(...) sent[#sent+1]={...} end
SKILL_RANK_UP="Your skill in %s has increased to %d."
GetNumSkillLines=nil;GetSkillLineInfo=nil
events.CHAT_MSG_SKILL(nil,"Your skill in Mining has increased to 300.")
check(prof=="prof_186" and #sent==2 and sent[1][1]=="PM" and sent[2][4]==186,"mining 300 detected and sent on both routes")
events.CHAT_MSG_SKILL(nil,"Your skill in Mining has increased to 300.")
check(#sent==2,"duplicate skill event suppressed")
events.CHAT_MSG_SKILL(nil,"Your skill in Herbalism has increased to 300.")
check(prof=="prof_182" and #sent==4,"different profession independently celebrated")
events.CHAT_MSG_SKILL(nil,"Your skill in Swords has increased to 300.")
check(#sent==4,"weapon skill excluded")
BT.Comms.fromChannel="fleet";BT.Comms.fromOwn=false;BT.Comms.fromGuild="The Tide Rises";BT.Comms.fromVerified=false
local oldAP, oldTag = BT.Alerts.AnnounceProfession, BT.PlayerTag
BT.Alerts.AnnounceProfession, BT.PlayerTag = realProfession, tostring
local nProf = #pushed
BT.db.companyAlerts="off"
handlers.PM("UnknownMiner","CHANNEL","x","Mining",300,186)
BT.Comms.fromVerified=true
handlers.PM("OtherMiner","CHANNEL","x","Mining",300,186)
check(#pushed==nProf,"profession milestones off for both sender verdicts")
BT.db.companyAlerts="chat"
handlers.PM("OtherMiner","CHANNEL","x","Mining",300,186)
check(#pushed==nProf+1 and pushed[#pushed].chatOnly and not pushed[#pushed].unverified,"verified profession respects chat mode")
BT.db.companyAlerts=nil
BT.Comms.fromVerified=false
handlers.PM("UnknownMiner","CHANNEL","x","Mining",300,186)
check(#pushed==nProf+2 and pushed[#pushed].chatOnly and pushed[#pushed].unverified=="UnknownMiner","unchecked profession marked in chat only")
BT.Comms.fromVerified=nil
handlers.PM("NoVerdict","CHANNEL","x","Mining",300,186)
check(#pushed==nProf+2,"sister milestone with no verdict rejected")
BT.Comms.fromVerified=true
BT.Alerts.AnnounceProfession, BT.PlayerTag = oldAP, oldTag
prof=nil;handlers.PM("Outsider","GUILD","x","Mining",300,186)
check(not prof,"non-roster guild milestone rejected")

-- Riding observations are silent even after a delayed skill/spell refresh.
BT.me="LateWarlock";BT.db.seeded={LateWarlock=true,NewRider=true,Paladin=true}
BT.Config.guilds.blacktide.ridingSpells={mount={33388},epicmount={33391}}
local known={}
IsPlayerSpell=function(id)return known[id]==true end
C_SpellBook=nil
BT.After=function(_,fn)fn()end
local initial=#pushed
local sentInitial=#sent
events.SPELLS_CHANGED()
known[33388]=true
events.SPELLS_CHANGED()
check(#pushed==initial and #sent==sentInitial and BT.db.announced.LateWarlock.mount,"late Warlock Riding observation silent")
events.LEARNED_SPELL_IN_SKILL_LINE(nil,5784)
check(#pushed==initial,"Felsteed spell does not announce Riding")
BT.me="Paladin";known[33391]=true
events.SKILL_LINES_CHANGED()
events.LEARNED_SPELL_IN_SKILL_LINE(nil,23214)
check(#pushed==initial and BT.db.announced.Paladin.epicmount,"existing Paladin epic riding silent")
BT.me="NewRider";known={}
events.LEARNED_SPELL_IN_SKILL_LINE(nil,33388)
check(#pushed==initial+1 and #sent==sentInitial+2 and sent[#sent-1][1]=="M" and sent[#sent][1]=="M" and sent[#sent][2]=="basic","explicit basic riding training announces, to the guild and the Company")
events.LEARNED_SPELL_IN_SKILL_LINE(nil,33388)
check(#pushed==initial+1,"duplicate riding learning suppressed")
events.CHAT_MSG_SKILL(nil,"Your skill in Riding has increased to 150.")
check(#pushed==initial+2 and sent[#sent][2]=="epic","explicit epic riding skill milestone announces")
events.LEARNED_SPELL_IN_SKILL_LINE(nil,33391)
check(#pushed==initial+2,"epic training and skill event deduplicated")
-- The Company's other guild: level, gear, riding and exalted milestones as a banner naming their guild (default)
do
  local before = #pushed
  BT.Config.guilds.tiderises.milestones = { levels = { 10, 60 } }
  BT.Comms.fromChannel, BT.Comms.fromOwn, BT.Comms.fromGuild, BT.Comms.fromVerified = "fleet", false, "The Tide Rises", true
  check(BT.Alerts.BossSource("CHANNEL")=="The Tide Rises","verified linked guild can report a victory")
  local sister,own=BT.IsSisterGuild,BT.GuildName
  BT.GuildName=function() return "The Tide Rises" end
  BT.IsSisterGuild=function(g) return g=="Blacktide" end
  BT.Comms.fromGuild="Blacktide"
  check(BT.Alerts.BossSource("CHANNEL")=="Blacktide","victory source works in the opposite direction")
  BT.IsSisterGuild,BT.GuildName,BT.Comms.fromGuild=sister,own,"The Tide Rises"
  BT.Comms.fromVerified=false
  check(not BT.Alerts.BossSource("CHANNEL"),"unverified boss report ignored")
  BT.Comms.fromVerified=true
  BT.Comms.fromOwn=true
  check(not BT.Alerts.BossSource("CHANNEL"),"own Company echo ignored")
  BT.Comms.fromOwn=false
  handlers.L("TideMember", "CHANNEL", "x", 60)
  local p = pushed[#pushed]
  check(#pushed == before + 1 and not p.chatOnly and p.guild == "The Tide Rises" and p.kind == "level" and p.title == BT.Lf("alert_t_ding", 60)
    and p.sound == "level_max" and p.text:find("\n", 1, true) and p.text:find("The Tide Rises", 1, true) and not p.chat:find("\n", 1, true),
    "company level milestone: a banner naming the other guild, and a one-line chat copy")
  handlers.L("TideMember", "CHANNEL", "x", 60)
  check(#pushed == before + 1, "company level milestone: once per member and level")
  handlers.L("TideMember", "CHANNEL", "x", 37)
  check(#pushed == before + 1, "company level: only the other guild's milestone levels")
  handlers.M("TideRider", "CHANNEL", "x", "epic")
  check(#pushed == before + 2 and not pushed[#pushed].chatOnly and pushed[#pushed].sound == "mount" and pushed[#pushed].guild == "The Tide Rises", "company riding: banner")
  handlers.M("TideRider", "CHANNEL", "x", "<script>")
  check(#pushed == before + 2, "company riding: unknown kind dropped")
  BT.Comms.fromVerified = false
  handlers.L("Fake", "CHANNEL", "x", 10)
  handlers.M("Fake", "CHANNEL", "x", "basic")
  check(#pushed == before + 4 and pushed[#pushed].chatOnly == true and pushed[#pushed - 1].chatOnly == true
    and pushed[#pushed].guild == "The Tide Rises" and not pushed[#pushed].text:find("\n", 1, true),
    "company milestones: a sender we can't check yet gets a chat line, never a banner")
  handlers.L("Fake", "CHANNEL", "x", 10)
  check(#pushed == before + 4, "... and still once per member and level")
  check(pushed[#pushed].unverified == "Fake", "... marked as unchecked, with the sender's name")
  handlers.L("Fake", "CHANNEL", "x", 60)
  check(#pushed == before + 4, "company milestones: two lines per unchecked sender in ten minutes")
  local shownNow = #pushed
  for i = 1, 8 do handlers.L("Crowd" .. i, "CHANNEL", "x", 10) end
  -- (six in all: the profession line further up, Fake's two, and three of these)
  check(#pushed == shownNow + 3, "company milestones: six lines from unchecked senders per guild in ten minutes")
  BT.Comms.fromVerified = nil
  handlers.L("Nobody", "CHANNEL", "x", 10)
  check(#pushed == shownNow + 3, "company milestones: no verdict at all is dropped")
  before = #pushed - 2
  BT.Comms.fromVerified, BT.Comms.fromOwn = true, true
  handlers.L("Echo", "CHANNEL", "x", 10)
  check(#pushed == before + 2, "company milestones: our own guild's echo on the channel is dropped")
  BT.Comms.fromOwn, BT.Comms.fromGuild = false, "Sea Wolves"
  handlers.M("Wolf", "CHANNEL", "x", "basic")
  check(#pushed == before + 2, "company milestones: a guild outside the Company is dropped")
  BT.Comms.fromChannel, BT.Comms.fromGuild = "community", "The Tide Rises"
  handlers.M("Ally", "CHANNEL", "x", "basic")
  handlers.E("Ally","CHANNEL","x",4)
  check(#pushed == before + 2, "company milestones: only on the Company channel")
  BT.Comms.fromChannel="fleet"
  handlers.E("Member","CHANNEL","x",3)
  handlers.E("Member","CHANNEL","x",4)
  handlers.E("Member","CHANNEL","x",4)
  handlers.E("Member","CHANNEL","x",5)
  local last=pushed[#pushed]
  check(#pushed==before+4 and last.kind=="gear" and not last.chatOnly and last.title=="alert_t_legendary" and last.sound=="legendary"
    and last.guild=="The Tide Rises", "verified Company gear milestones once per quality, as banners")
  -- the setting: one chat line, or nothing
  BT.db.companyAlerts="chat"
  handlers.L("ChatOnly", "CHANNEL", "x", 60)
  last=pushed[#pushed]
  check(#pushed==before+5 and last.chatOnly and last.guild=="The Tide Rises" and not last.text:find("\n",1,true), "company milestones as a chat line when chosen")
  BT.db.companyAlerts="off"
  handlers.L("Nobody", "CHANNEL", "x", 60)
  handlers.M("Nobody", "CHANNEL", "x", "epic")
  handlers.E("Nobody","CHANNEL","x",5)
  check(#pushed==before+5, "company milestones off: nothing shown")
  check(not BT.Alerts.BossSource("CHANNEL"),"linked boss notices respect disabled Company alerts")
  BT.db.companyAlerts="chat"
  BT.Alerts.CompanyBoss("The Tide Rises",{kind="boss",text="Example"})
  check(pushed[#pushed].chatOnly and pushed[#pushed].kind=="boss","chat-only boss report")
  table.remove(pushed)
  BT.db.companyAlerts=nil
  -- a member of the other guild without the addon: passed on by their relay
  local oldTag,oldShort=BT.PlayerTag,BT.Short
  BT.PlayerTag=function(n) return n end
  BT.Short=function(n) return n end
  local oldFleet,oldShows=BT.Fleet,BT.Network.ShowsBanners
  local members={["Quiet One"]={},["Loud Two"]={},["Third-Realm"]={}}
  for i=1,12 do members["Name"..string.rep("a",i)]={} end
  BT.Fleet={MentionMembers=function(g) return g=="The Tide Rises" and members or nil end}
  clock=clock+700                                        -- (a fresh ten minutes for the guild's banners)
  handlers.LR("Relay", "CHANNEL", "x", "Quiet One", 60)
  last=pushed[#pushed]
  check(#pushed==before+6 and not last.chatOnly and last.kind=="level" and last.guild=="The Tide Rises" and last.chat:find("Quiet One",1,true),
    "relayed level of a member on the other guild's roster: banner")
  handlers.LR("Relay", "CHANNEL", "x", "Quiet One", 60)
  handlers.LR("Relay", "CHANNEL", "x", "QUIET ONE", 60)
  handlers.L("Quiet One", "CHANNEL", "x", 60)
  check(#pushed==before+6, "relayed level: once per member and level, whoever says it and however it is written")
  handlers.LR("Relay", "CHANNEL", "x", "Stranger", 60)
  last=pushed[#pushed]
  check(#pushed==before+7 and last.chatOnly, "relayed level of a name not on their roster: a chat line, never a banner")
  handlers.LR("Relay", "CHANNEL", "x", "Loud Two", 37)
  handlers.LR("Relay", "CHANNEL", "x", "bad|cffff0000name", 60)
  handlers.LR("Relay", "CHANNEL", "x", "[Officer] Loud Two", 60)
  handlers.LR("Relay", "CHANNEL", "x", "Loud Two: free gold", 60)
  handlers.LR("Relay", "CHANNEL", "x", string.rep("a",41), 60)
  handlers.LR("Relay", "CHANNEL", "x", "", 60)
  BT.roster.OurOwn={level=60}
  handlers.LR("Relay", "CHANNEL", "x", "OurOwn", 60)
  handlers.LR("Relay", "CHANNEL", "x", "ourown", 60)
  BT.roster.OurOwn=nil
  check(#pushed==before+7, "relayed level: other levels, markup, brackets, punctuation, long or empty names and our own members are dropped")
  BT.Comms.fromVerified=false
  handlers.LR("Fake", "CHANNEL", "x", "Loud Two", 60)
  BT.Comms.fromVerified=true
  check(#pushed==before+7, "relayed level: an unverified sender is dropped")
  for i=1,12 do handlers.LR("Flood", "CHANNEL", "x", "Name"..string.rep("a",i), 60) end
  local banners=0
  for i=before+8,#pushed do if not pushed[i].chatOnly then banners=banners+1 end end
  check(#pushed==before+13, "relayed level: at most six from one sender in ten minutes")
  check(banners==3, "at most four banners from the whole guild in ten minutes: the rest are chat lines ("..banners..")")
  clock=clock+700
  BT.Network.ShowsBanners=function() return false end
  handlers.M("Blocked Rider", "CHANNEL", "x", "epic")
  check(pushed[#pushed].chatOnly and pushed[#pushed].kind=="mount", "a guild whose banners our officers turned off: chat line only")
  BT.Fleet,BT.Network.ShowsBanners=oldFleet,oldShows
  BT.PlayerTag,BT.Short=oldTag,oldShort
  -- sending: only the guild's relay passes on a member without the addon
  local oldRoles,oldHas=BT.Network.CompanyChatRoles,BT.HasAddon
  local relay
  BT.Network.CompanyChatRoles=function() return relay end
  BT.HasAddon=function(n) return n=="WithAddon" end
  local n=#sent
  BT.Alerts.RelayLevel("NoAddon",60)
  check(#sent==n, "a client that is not the relay passes nothing on")
  relay=BT.me
  BT.Alerts.RelayLevel("WithAddon",60)
  BT.Alerts.RelayLevel("NoAddon",60)
  check(#sent==n+1 and sent[#sent][1]=="LR" and sent[#sent][2]=="NoAddon" and sent[#sent][3]==60,
    "the relay passes on a level milestone of a member without the addon, and only theirs")
  BT.Network.CompanyChatRoles,BT.HasAddon=oldRoles,oldHas
end

do
  clock=clock+700
  BT.PlayerTag=tostring
  BT.Short=tostring
  local old={rank="Grunt",rankIndex=9}
  local new={rank="Ravager",rankIndex=7}
  local n=#pushed
  BT.Network.CompanyChatRoles=function()return BT.me end
  BT.Comms.FleetRelayed=BT.Comms.Fleet
  local sentBefore=#sent
  BT.Alerts.RavagerChange("Scout",nil,new)
  BT.Alerts.RavagerChange("Scout",{rank="Iron Lord",rankIndex=5},new)
  check(#pushed==n and #sent==sentBefore,"no Ravager banner on baseline or demotion")
  BT.Alerts.RavagerChange("Scout",old,new)
  check(#pushed==n+1 and sent[#sent][1]=="RV1","Ravager promotion and outbound relay")
  BT.Network.ShowsBanners=function()return true end
  BT.Crew={ChatRoster=function()return {Runner=new} end}
  BT.Comms.fromGuild="The Tide Rises";BT.Comms.fromOwn=false;BT.Comms.fromChannel="fleet"
  BT.Comms.fromVerified=false
  handlers.RV1("Relay","CHANNEL","x","Runner")
  BT.Comms.fromVerified=true
  handlers.RV1("Relay","CHANNEL","x","Stranger")
  check(#pushed==n+1,"unverified or absent Ravager ignored")
  handlers.RV1("Relay","CHANNEL","x","Runner")
  BT.Alerts.RavagerChange("Runner",old,new,"The Tide Rises")
  check(#pushed==n+2 and pushed[#pushed].guild=="The Tide Rises" and not pushed[#pushed].chatOnly,"one verified sister banner including roster fallback")
  local reviews=0
  BT.Print=function()reviews=reviews+1 end
  BT.roster.Scout=old
  BT.CanSeeWarCouncil=function()return false end
  handlers.RP14("Scout","WHISPER","x")
  BT.CanSeeWarCouncil=function()return true end
  handlers.RP14("Scout","GUILD","x")
  handlers.RP14("Scout","WHISPER","x","Other")
  check(reviews==0,"private and self-only officer review")
  handlers.RP14("Scout","WHISPER","x")
  handlers.RP14("Scout","WHISPER","x")
  BT.roster.Runner=new
  handlers.RP14("Runner","WHISPER","x")
  check(reviews==1,"one review and none for existing Ravager")
  BT.roster[BT.me]=old
  local rank=13
  BT.Plates={PvPRank=function()return rank end}
  BT.WhisperTarget=tostring
  BT.IsOfficerName=function()return false end
  BT.IsObserverName=function()return false end
  BT.HasAddon=function()return true end
  BT.roster.Leader={online=true,rank="Iron Lord"}
  BT.roster.Member={online=true,rank="Grunt"}
  local reports={}
  BT.Comms.Paced=function(name,_,kind)reports[#reports+1]=name..kind end
  BT.Alerts.RavagerSelf()
  check(#reports==0,"rank 13 does not report")
  rank=14
  BT.Alerts.RavagerSelf()
  BT.Alerts.RavagerSelf()
  local guard=BT.Alerts.RavagerGuard("Leader")
  check(#reports==1 and reports[1]=="LeaderRP14" and guard(),"one private report to eligible Iron Lord")
  BT.roster.Leader.rank="Grunt"
  check(not guard(),"recipient demotion cancels queued report")
  BT.roster.Leader.rank="Iron Lord"
  BT.roster[BT.me]=new
  check(not guard(),"promotion cancels pending review")
end

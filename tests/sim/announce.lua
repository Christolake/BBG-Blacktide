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
  local A = BT.Alerts
  local oldCfg, oldTag = BT.MyGuildCfg, BT.PlayerTag
  local oldChat, oldNext = DEFAULT_CHAT_FRAME, A.Next
  local shown, echoes = 0, 0
  DEFAULT_CHAT_FRAME = {AddMessage=function() echoes=echoes+1 end}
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
  check(shown==3 and echoes==3,"only gathering banners and local echoes")
  A.SetKind("gathering",false)
  A.SetKind("secondary",true)
  for _,id in ipairs({171,186,185,356,129}) do
    A.AnnounceProfession("Other"..id,A.ProfessionName(id),300,id)
  end
  check(shown==6 and echoes==6,"cooking, fishing and first aid are secondary")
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
prof=nil;handlers.PM("OtherMiner","CHANNEL","x","Mining",300,186)
check(not prof,"unverified sister milestone rejected")
BT.Comms.fromVerified=true
handlers.PM("OtherMiner","CHANNEL","x","Mining",300,186)
check(prof=="prof_186","verified sister milestone accepted")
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
-- The Company's other guild: level, riding and exalted milestones as one chat line, never a banner
do
  local before = #pushed
  BT.Config.guilds.tiderises.milestones = { levels = { 10, 60 } }
  BT.Comms.fromChannel, BT.Comms.fromOwn, BT.Comms.fromGuild, BT.Comms.fromVerified = "fleet", false, "The Tide Rises", true
  handlers.L("TideMember", "CHANNEL", "x", 60)
  local p = pushed[#pushed]
  check(#pushed == before + 1 and p.chatOnly and p.guild == "The Tide Rises" and p.kind == "level", "company level milestone: a chat line tagged with the other guild")
  handlers.L("TideMember", "CHANNEL", "x", 60)
  check(#pushed == before + 1, "company level milestone: once per member and level")
  handlers.L("TideMember", "CHANNEL", "x", 37)
  check(#pushed == before + 1, "company level: only the other guild's milestone levels")
  handlers.M("TideRider", "CHANNEL", "x", "epic")
  check(#pushed == before + 2 and pushed[#pushed].chatOnly and pushed[#pushed].guild == "The Tide Rises", "company riding: chat line")
  handlers.M("TideRider", "CHANNEL", "x", "<script>")
  check(#pushed == before + 2, "company riding: unknown kind dropped")
  BT.Comms.fromVerified = false
  handlers.L("Fake", "CHANNEL", "x", 10)
  handlers.M("Fake", "CHANNEL", "x", "basic")
  check(#pushed == before + 2, "company milestones: an unverified sender is dropped")
  BT.Comms.fromVerified, BT.Comms.fromOwn = true, true
  handlers.L("Echo", "CHANNEL", "x", 10)
  check(#pushed == before + 2, "company milestones: our own guild's echo on the channel is dropped")
  BT.Comms.fromOwn, BT.Comms.fromGuild = false, "Sea Wolves"
  handlers.M("Wolf", "CHANNEL", "x", "basic")
  check(#pushed == before + 2, "company milestones: a guild outside the Company is dropped")
  BT.Comms.fromChannel, BT.Comms.fromGuild = "community", "The Tide Rises"
  handlers.M("Ally", "CHANNEL", "x", "basic")
  check(#pushed == before + 2, "company milestones: only on the Company channel")
end

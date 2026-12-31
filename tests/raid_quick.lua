-- A quick Dad KP raid (RaidPointsSession.QuickStart) on the officers' journal:
-- the real journal, ledger and session; a simulated raid group and rolls.
local wall, guild = 1800000000, "Blacktide"
local events = {}
local function test(ok, label) check(ok, "quick raid: " .. label) end
local BT = { db = {}, me = "Lead", Now = function() return wall end,
  Trim = function(s) return s:match("^%s*(.-)%s*$") end,
  GuildName = function() return guild end, InGuild = function() return true end,
  Short = function(n) return n end, On = function(k, f) events[k] = f end, After = function() end, Print = function() end,
  L = setmetatable({}, { __index = function(_, k) return k end }), ExperimentalVisible = function() return true end }
BT.Lf = function(k) return k end
assert(loadfile("Config.lua"))("Blacktide", BT)
BT.Config.spoilsTeams = {}
assert(loadfile("Security.lua"))("Blacktide", BT)
assert(loadfile("LibDeflate.lua"))("Blacktide", BT)
assert(loadfile("Compression.lua"))("Blacktide", BT)
BT.roster = { Lead = { rankIndex = 0, rank = "Guild Master" } }
BT.IsOfficerName = function(n) return n == "Lead" end
BT.RealOfficerSelf = function() return true end
BT.RaidTeams = { IsIronLord = function() return false end }
BT.Comms = { On = function() end, Broadcast = function() end }
assert(loadfile("RaidPoints.lua"))("Blacktide", BT)
assert(loadfile("RaidLedger.lua"))("Blacktide", BT)
assert(loadfile("RaidPointsSession.lua"))("Blacktide", BT)
local R, G, S = BT.RaidPoints, BT.RaidLedger, BT.RaidPointsSession

local previous = {}
for _, k in ipairs({ "IsInRaid", "GetNumGroupMembers", "UnitGUID", "UnitName", "UnitIsConnected", "GetGuildInfo",
  "RANDOM_ROLL_RESULT", "GetNormalizedRealmName", "GetCurrentRegion" }) do previous[k] = { _G[k] } end
-- the raid: Lead (master looter), Ana and Bo of Red, Dee of Blue, Gus a guest of another guild
local units = { raid1 = "Lead", raid2 = "Ana", raid3 = "Bo", raid4 = "Dee", raid5 = "Gus" }
local online = { Lead = true, Ana = true, Bo = true, Dee = true, Gus = true, Cy = true }
local guildOf = { Gus = "Other Guild" }
local count = 5
IsInRaid = function() return true end
GetNumGroupMembers = function() return count end
UnitGUID = function(u) local n = u == "player" and "Lead" or units[u]; return n and ("Player-" .. n) end
UnitName = function(u) return units[u], "" end
UnitIsConnected = function(u) return online[units[u]] == true end
GetGuildInfo = function(u) return guildOf[units[u]] or guild end
GetNormalizedRealmName = function() return "Forever" end
GetCurrentRegion = function() return 1 end
RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
BT.UnitFullName = function(u) return units[u] end
BT.MasterLooterUnit = function() return "raid1" end

test(G.AddRaiders({ { name = "Lead", team = "Raid Team Red" }, { name = "Ana", team = "Raid Team Red" },
  { name = "Bo", team = "Raid Team Red" }, { name = "Cy", team = "Raid Team Red" }, { name = "Dee", team = "Raid Team Blue" } }),
  "the teams are in the journal")

-- Run the actual loot controller and the ledger together. The session and
-- loot handlers both receive the same native roll, in TOC order.
do
  local officer, teams = BT.RealOfficerSelf, BT.RaidTeams
  BT.RealOfficerSelf = function() return false end
  BT.RaidTeams = { IsIronLord = function() return true end,
    TeamsLedBy = function() return { ["raid team blue"] = true } end }
  local ok, why, team = S.QuickStart()
  test(not ok and why == "team" and team == "Raid Team Red" and not S.View(), "wrong team refused before opening")
  BT.RealOfficerSelf, BT.RaidTeams = officer, teams

  local saved = {}
  for _, k in ipairs({"UnitIsUnit","UnitExists","GetLootSlotLink","GetNumLootItems","GetTime",
    "GetMasterLootCandidate","GiveMasterLoot","SendChatMessage"}) do saved[k] = { _G[k] } end
  local receive, on = events.CHAT_MSG_SYSTEM, BT.On
  local handlers, comm, deliveries = {}, {}, 0
  BT.On = function(ev, fn) handlers[ev] = fn end
  BT.Comms.Group = function() return true end
  BT.Comms.On = function(k, fn) comm[k] = fn end
  BT.SafeName = function(s) return s end
  units.player = "Lead"
  UnitIsUnit = function(a,b) return units[a] and units[a] == units[b] end
  UnitExists = function(u) return units[u] ~= nil end
  GetTime = function() return wall end
  GetLootSlotLink = function() return "|cffa335ee|Hitem:18205::::::::60:::::|h[Test]|h|r" end
  GetNumLootItems = function() return 1 end
  GetMasterLootCandidate = function(_,i) if i == 1 then return "Ana" end end
  GiveMasterLoot = function() deliveries = deliveries + 1 end
  SendChatMessage = function() end
  assert(loadfile("LootRoll.lua"))("Blacktide",BT)
  local LR = BT.LootRoll
  do
    local info,ui,menu=GetInstanceInfo,BT.UI
    local map=101
    GetInstanceInfo=function() return "Raid","raid",1,nil,40,nil,nil,map end
    BT.UI={Menu=function(_,items) menu=items end}
    test(select(2,LR.StartRaid())=="decision" and menu and not S.View(),"automatic start asks before opening a session")
    BT.RealOfficerSelf=function() return false end
    menu[1].onClick()
    menu[2].onClick()
    test(not S.View() and not BT.db.skippedRaids,"recheck authority for both choices")
    BT.RealOfficerSelf=officer
    menu[2].onClick()
    test(select(2,LR.Open(1,true))=="skipped" and not LR.Round() and not S.View(),"skip blocks managed loot and accounting")
    menu=nil
    online.Bo=false
    test(select(2,LR.StartRaid())=="skipped" and not menu,"skip survives roster changes")
    online.Bo=true
    map=102
    test(select(2,LR.StartRaid())=="decision","new instance asks again")
    map=101
    menu[1].onClick()
    test(not S.View() and select(2,LR.StartRaid())=="skipped","stale choice cannot start another raid")
    handlers.GROUP_LEFT()
    test(select(2,LR.StartRaid())=="decision","a new group at the same map asks again")
    menu[2].onClick()
    local original=BT.LootRoll
    local oldOn=BT.On
    BT.On=function() end
    assert(loadfile("LootRoll.lua"))("Blacktide",BT)
    test(select(2,BT.LootRoll.StartRaid())=="skipped","skip survives a controller reload")
    BT.LootRoll,BT.On=original,oldOn
    test(LR.StartRaid(true) and S.Quick(),"explicit start overrides the skipped raid")
    S.Abort()
    test(select(2,LR.StartRaid())=="decision","explicit activation cleared that skip")
    menu[1].onClick()
    test(S.Quick(),"Start on the original menu starts only the checked team")
    S.Abort()
    GetInstanceInfo,BT.UI=info,ui
  end
  test(G.StartPractice(1) and LR.StartRaid() and LR.Open(1), "practice opens a real controller round")
  local id = LR.Round().id
  local _, phase, crew = S.QuickPeople()
  test(phase == 1 and crew == G.PRACTICE_TEAM, "declaration board identifies the active team")
  test(LR.SetChoice("bo","greed",id), "manual off spec")
  test(LR.Choose("pass") and LR.SetChoice("dee","pass",id), "explicit passes")
  local started, reason, who = LR.StartRolls()
  test(not started and reason == "unclassified" and who == "Ana" and LR.View().pending == 1,
    "silence is not a pass in a quick raid")
  test(not LR.SetChoice("ana","greed","old") and LR.SetChoice("ana","greed",id) and LR.StartRolls(),
    "the master records the answer from chat before rolling")
  for _, msg in ipairs({"Ana rolls 99 (1-100)","Bo rolls 10 (1-100)"}) do
    receive(nil,msg)
    handlers.CHAT_MSG_SYSTEM(nil,msg)
  end
  test(LR.Close() and LR.Round().winner.name == "Ana" and LR.View().rows[1].total == 99,
    "manual and addon choices compete at the same priority")
  test(LR.SetChoice("bo","need",id) and LR.Round().winner.name == "Bo", "correct a manual choice before delivery")
  test(LR.SetChoice("bo","greed",id) and LR.Round().winner.name == "Ana" and LR.Round().rolls.ana==99, "undo without rerolling")
  test(not LR.Give({}) and deliveries==0, "reject stale practice delivery confirmation")
  test(LR.Give() and deliveries == 0 and LR.RecordDelivery(), "default practice only simulates")
  test(not LR.SetChoice("bo","need",id), "no changes after delivery")
  test(LR.Open(1) and LR.Choose("pass") and LR.SetChoice("ana","need") and LR.SetChoice("bo","pass")
    and LR.SetChoice("dee","pass") and LR.StartRolls(), "another drop for explicit real delivery")
  receive(nil,"Ana rolls 67 (1-100)")
  handlers.CHAT_MSG_SYSTEM(nil,"Ana rolls 67 (1-100)")
  test(LR.Close() and LR.Give(LR.Round()) and deliveries==1 and LR.RecordDelivery(), "explicit real handoff with practice accounting")
  test(not LR.Give(LR.Round()) and deliveries==1,"delivery is final")
  local commit = G.Commit
  G.Commit = function() return false,"stale" end
  test(not LR.EndRaid() and S.View().stage == "running" and S.View().receipts == 2, "failed save keeps receipts")
  G.Commit = commit
  test(LR.EndRaid() and not S.View(), "retry saves the same raid")
  local scores = {}
  BT.Comms.Group = function(kind,round,guid,base,bonus)
    if kind=="MLT" then scores[#scores+1]={guid,base,bonus} end
    return true
  end
  test(G.StartPractice(2) and LR.StartRaid(), "Phase II controller")
  for _,p in ipairs(S.View().people) do
    if p.name=="Ana" then assert(S.QuickDeclare(p.id,"dps",true)) end
  end
  local originalLink = GetLootSlotLink
  GetLootSlotLink = function() return "|cffffffff|Hitem:2589|h[Linen Cloth]|h|r" end
  assert(LR.Open(1) and LR.Choose("pass") and LR.SetChoice("ana","need") and LR.SetChoice("bo","need")
    and LR.SetChoice("dee","pass") and LR.StartRolls())
  local function native(msg) receive(nil,msg); handlers.CHAT_MSG_SYSTEM(nil,msg) end
  native("Ana rolls 45 (1-100)")
  test(#scores==0, "wait until a second wish actually rolls")
  native("Bo rolls 75 (1-100)")
  test(#scores==1 and scores[1][1]=="Player-Ana" and scores[1][2]==45 and scores[1][3]==40,
    "master sends the activated raider the exact native roll and contested bonus")
  test(LR.Close() and LR.Round().winner.name=="Ana" and LR.Give() and LR.RecordDelivery() and LR.EndRaid(),
    "Linen Cloth resolves through practice accounting")
  GetLootSlotLink = originalLink
  test(G.StartPractice(1) and LR.StartRaid() and LR.Open(1), "another practice round")
  test(LR.Choose("pass") and LR.SetChoice("ana","need") and LR.SetChoice("bo","pass")
    and LR.SetChoice("dee","pass") and LR.StartRolls(), "waiting for one roll")
  test(not LR.Close() and LR.SetChoice("ana","pass") and LR.Close() and not LR.Round(),
    "a raider without the addon can explicitly pass while waiting")
  G.StopPractice()
  BT.RealOfficerSelf = function() return false end
  local opened, reason2, link = LR.Open(1)
  test(not opened and reason2 == "plain" and not LR.Round(), "plain roll requires a decision")
  test(not LR.Open(1,true,"stale") and LR.Open(1,true,link) and LR.Cancel(), "confirmation tied to the item")
  BT.RealOfficerSelf, BT.On, BT.LootRoll, units.player = officer, on, nil, nil
  for k, v in pairs(saved) do _G[k] = v[1] end
end

local ok, crew = S.QuickStart()
test(ok and crew == "Raid Team Red" and S.Quick(), "the raid starts for the team most of it is on")
local v = S.View()
local byName = {}
for _, p in ipairs(v.people) do byName[p.name] = p end
test(byName.Ana.present and byName.Ana.attendance == "present" and byName.Lead.present and not byName.Cy.present
  and not byName.Dee and not byName.Gus, "Red in the raid present; Cy (not here) absent; Blue and the guest aren't counted")
test(not S.QuickStart(), "one raid at a time")
test(S.OpenRound(2589) and not S.View().people[1].wish and S.CancelRound(), "no synthetic wishlist outside practice")
test(not G.StartPractice(1) and S.Quick(), "practice cannot replace a live raid")
online.Bo = false
test(S.QuickRefresh() and S.OpenRound(18205) and S.CancelRound(), "offline between drops does not block loot")
online.Bo = true
test(S.QuickRefresh(), "the player rejoins before the next drop")

-- Cy joins: present from the next item
units.raid6, count = "Cy", 6
test(S.QuickRefresh() and S.View() and (function()
  for _, p in ipairs(S.View().people) do if p.name == "Cy" then return p.present and p.attendance == "present" end end
end)(), "someone of the team who joins later is present")

-- an item: Ana Need, Bo Greed, the others pass; the guest's roll is ignored
test(S.OpenRound(18205), "an item opens with a guest in the raid")
local ids = {}
for _, p in ipairs(S.View().people) do ids[p.name] = p.id end
test(S.Classify(ids.Ana, "main") and S.Classify(ids.Bo, "off") and S.Classify(ids.Lead, "pass") and S.Classify(ids.Cy, "pass"), "classified")
test(S.BeginRoll(), "the rolls start")
events.CHAT_MSG_SYSTEM(nil, "Ana rolls 40 (1-100)")
events.CHAT_MSG_SYSTEM(nil, "Bo rolls 90 (1-100)")
events.CHAT_MSG_SYSTEM(nil, "Gus rolls 100 (1-100)")
test(S.CloseRoll(), "the roll closes")
local rv = S.View().round
test(rv.state == "result" and rv.winners[1] == "Ana", "Need (main spec) wins over a higher Greed; the guest doesn't count")
test(S.ConfirmDelivery(true), "the delivery is recorded")

-- another officer saves a change meanwhile: the raid carries on
local bo
for _, m in ipairs(R.View().members) do if m.main == "Dee" then bo = m.id end end
test(G.Adjust(bo, 5, "bonus") and S.Quick(), "a change saved during the raid doesn't end it")

-- the end: one revision with attendance and the item
local draft = S.Draft()
test(draft and G.Commit(draft), "the raid's Dad KP is saved")
S.Abort()
local view = R.View()
local bal, loot = {}, nil
for _, m in ipairs(view.members) do bal[m.main] = m.balance end
for _, h in ipairs(view.history) do if h.kind == "loot" then loot = h end end
test(bal.Ana == 5 and bal.Bo == 5 and bal.Cy == 5 and bal.Lead == 5 and bal.Dee == 5, "attendance: +5 for Red's four present; Blue only its bonus")
test(loot and loot.item == 18205 and loot.by == "Lead", "the item, and who saved the raid")

-- the raid's export: Discord text and CSV, from what was saved
BT.UI = {}
assert(loadfile("RaidExport.lua"))("Blacktide", BT)
local X = BT.RaidExport
local raids = X.Raids()
test(#raids == 1 and raids[1].team == "Raid Team Red" and raids[1].attendees == 4 and raids[1].by == "Lead", "the raid in the list: team, attendance, who saved it")
local sum = X.Summary(raids[1].id)
local text, csv = X.Discord(sum), X.CSV(sum)
test(text:find("Raid Team Red", 1, true) and text:find("raid_export_attendance (4): Ana, Bo, Cy, Lead", 1, true)
  and text:find("18205 -> Ana", 1, true) and text:find("Bo 90", 1, true) and text:find("Ana 40 (raid_export_won)", 1, true)
  and not text:find("|c", 1, true) and not text:find("|H", 1, true), "Discord: attendance, item, rolls, no game markup")
local lines = 0
for _ in csv:gmatch("[^" .. string.char(10) .. "]+") do lines = lines + 1 end
test(csv:find("^raid,date,team,type,player") and lines == 1 + 4 + 1 + 2 and csv:find(",present,Ana,", 1, true)
  and csv:find(",roll,Bo,", 1, true) and csv:find(",90,0,90,,,loss", 1, true), "CSV: a header, then attendance, the item and each roll")
test(not X.Summary("nope"), "no summary for an unknown raid")
-- bosses from this character's records, in the raid's time
BT.RaidProgress = { Data = function() return { k = { bosses = { [1] = { name = "Onyxia", tries = {
  { time = wall + 60, seconds = 252, win = true }, { time = wall + 30, seconds = 90, win = false }, { time = wall - 99999, seconds = 1, win = true } } } } } } end }
local sum2 = X.Summary(raids[1].id)
test(#sum2.bosses == 1 and sum2.bosses[1].wipes == 1 and X.Discord(sum2):find("Onyxia (4:12, raid_export_wipe", 1, true)
  and X.CSV(sum2):find(",boss,,Onyxia,,,,,,kill,4:12,1", 1, true), "the boss killed during the raid, its time and wipes")
-- the example: a whole made-up raid
local ex = X.ExampleSummary()
local exText = X.Discord(ex)
test(#ex.attendance == 9 and #ex.loot == 3 and #ex.bosses == 1 and exText:find("loot_roll_example", 1, true)
  and exText:find("62+50=112", 1, true), "the example raid: attendance, items, a boss and a Dad KP roll")

-- one Dad KP raid per team a night (the guide counts scheduled raids)
local okT, whyT = S.QuickStart()
test(not okT and whyT == "tonight", "a second start the same night: no second attendance")
wall = wall + 13 * 3600
-- Cy comes on a confirmed alt
units.raid6, online.Cyalt = "Cyalt", true
BT.Links = { MainOf = function(n) if n == "Cyalt" then return "Cy", "confirmed" end end }
test(S.QuickStart(), "the next night starts again")
local function person(n) for _, p in ipairs(S.View().people) do if p.name == n then return p end end end
test(person("Cy").attendance == "present" and not person("Cy").present and person("Cy").alt == "cyalt",
  "a member on an alt: present on their main, rolling as a guest")
test(person("Ana").spec == "dps" and S.QuickDeclare(person("Ana").id, "healer", true)
  and person("Ana").spec == "healer" and not person("Ana").active and person("Ana").declared,
  "Main Spec declared (Phase I: no Dad KP to activate)")
test(not S.QuickDeclare(person("Ana").id, "mage", false), "only Tank, Healer or DPS")
test(S.OpenRound(18205) and S.Classify(person("Ana").id, "main") and person("Ana").locked, "Ana takes part in a roll")
test(not S.QuickDeclare(person("Ana").id, "dps", false), "then her declaration is locked")
test(not S.QuickStandby(person("Cy").id), "no standby in Phase I")
S.CancelRound()
local d2 = S.Draft()
test(d2 and G.Commit(d2), "the second night is saved")
S.Abort()
local bal2 = {}
for _, m in ipairs(R.View().members) do bal2[m.main] = m.balance end
test(bal2.Cy == 10 and bal2.Ana == 10, "the member on an alt earns the attendance on their main")

-- practice: the whole quick raid on a made-up journal of the raid's guildmates; nothing saved or sent
local realRaw = BT.db.raidLedger[guild].raw
local sentKinds = {}
BT.Comms.Broadcast = function(k) sentKinds[#sentKinds + 1] = k end
local wasOfficer = BT.RealOfficerSelf
BT.RealOfficerSelf = function() return false end          -- (anyone may practice)
test(not G.CanEdit(), "not an officer nor a leader: no Dad KP")
test(G.StartPractice(2) and G.Practicing() and G.CanEdit() and R.View().phase == 2, "practice on, Phase II")
local pv = R.View()
test(#pv.members == 5 and pv.members[1].crew == "Raid Team Argenthum", "the raid's guildmates on one team (the guest isn't)")
test(S.QuickStart(), "a practice raid starts")
local function pp(n) for _, p in ipairs(S.View().people) do if p.name == n then return p end end end
test(pp("Ana").balance == 40 and pp("Bo").balance == 30, "Phase II: everyone starts with some Dad KP")
test(S.QuickDeclare(pp("Ana").id, "healer", true) and pp("Ana").active, "Phase II: Dad KP can be activated")
test(S.OpenRound(18205) and S.Classify(pp("Ana").id, "main") and S.Classify(pp("Bo").id, "pass")
  and S.Classify(pp("Lead").id, "pass") and S.Classify(pp("Cyalt").id, "pass") and S.Classify(pp("Dee").id, "pass")
  and S.BeginRoll(), "a round")
events.CHAT_MSG_SYSTEM(nil, "Ana rolls 33 (1-100)")
test(S.CloseRoll() and S.ConfirmDelivery(true), "Ana wins it (Main Spec, no contest: no debit)")
local d3 = S.Draft()
local okP, howP = G.Commit(d3)
S.Abort()
test(okP and howP == "practice" and #sentKinds == 0 and BT.db.raidLedger[guild].raw == realRaw, "saved only in practice: nothing sent, the guild's Dad KP untouched")
local pb = {}
for _, m in ipairs(R.View().members) do pb[m.main] = m.balance end
test(pb.Ana == 50 and pb.Bo == 40, "practice balances: +10 attendance")
-- the Company's other guild: an alt counts as its main; anyone else, the raid's runner decides
S.Abort()
units.raid7, online.Tidey = "Tidey", true
units.raid8, online.Anatide = "Anatide", true
guildOf.Tidey, guildOf.Anatide = "The Tide Rises", "The Tide Rises"
count = 8
BT.IsSisterGuild = function(g) return g == "The Tide Rises" end
BT.Links = { MainOf = function(n) if n == "Anatide" then return "Ana", "confirmed" end end }
units.raid2, online.Ana = "Nobody", false
wall = wall + 60
test(S.QuickStart(), "a practice raid with the other guild in it")
local unknown = S.QuickUnknown()
test(#unknown == 1 and unknown[1].name == "Tidey", "only the one with no character here is asked about (the alt counts as Ana)")
local function who(n) for _, p in ipairs(S.View().people) do if p.name == n then return p end end end
test(who("Ana") and who("Ana").alt == "anatide" and who("Ana").attendance == "present", "the other guild's alt: present on its main")
local timers, asks = {}, 0
local oldCommOn, guestHandlers = BT.Comms.On, {}
BT.Comms.On = function(kind,fn) guestHandlers[kind]=fn end
local oldAfter, oldOn, oldTime, oldSame = BT.After, BT.On, GetTime, UnitIsUnit
BT.On = function() end
GetTime = function() return wall end
UnitIsUnit = function(a,b) return UnitGUID(a) == UnitGUID(b) end
BT.After = function(delay, fn) timers[delay] = fn end
BT.Comms.Group = function(kind, target, phase, team, spec, state, active, raid, guid)
  if kind == "MLA" and state == "ask" then
    test(target == "Tidey" and phase == 2 and raid == S.QuickId() and guid == "Player-Tidey", "only the new guest is asked")
    asks = asks + 1
  end
end
assert(loadfile("LootRoll.lua"))("Blacktide", BT)
test(BT.LootRoll.Adopt("Tidey") and asks == 1, "the guest is asked immediately")
timers[2]()
test(asks == 2, "a lost request is retried")
guestHandlers.MLH("Tidey","WHISPER")
test(asks==2,"ignore non-group declaration requests")
guestHandlers.MLH("Tidey","RAID")
test(asks==3,"guest requests their own declaration from the master")
BT.Comms.On=oldCommOn
test(who("Tidey") and who("Tidey").present and #S.QuickUnknown() == 0, "Tidey is present from now on, nobody left to ask")
-- a declaration stands: only the raid's runner changes it, and that is noted
local tid = who("Tidey").id
test(who("Tidey").balance==20, "adopted practice raider has pretend points")
test(S.QuickDeclare(tid, "tank", true) and who("Tidey").declared, "Tidey declares")
timers[5]()
timers[12](); timers[25]()
test(asks == 3, "no further requests after declaration")
BT.LootRoll, BT.After, BT.On, GetTime, UnitIsUnit = nil, oldAfter, oldOn, oldTime, oldSame
test(S.OpenRound(2589) and who("Tidey").wish and who("Bo").wish, "practice Linen Cloth on both wishlists")
for _,p in ipairs(S.View().people) do
  if p.present then assert(S.Classify(p.id,(p.name=="Tidey" or p.name=="Bo") and "wish" or "pass")) end
end
assert(S.BeginRoll())
events.CHAT_MSG_SYSTEM(nil,"Tidey rolls 62 (1-100)")
test(who("Tidey").total==62,"one wish gets no bonus")
events.CHAT_MSG_SYSTEM(nil,"Bo rolls 77 (1-100)")
test(who("Tidey").total==82 and who("Bo").total==77 and S.CloseRoll() and S.View().round.winners[1]=="Tidey",
  "only active contested wish receives the bonus")
test(not S.QuickDeclare(tid, "dps", false), "once declared, Tidey can't change it")
test(S.QuickDeclare(tid, "dps", false, true) and who("Tidey").spec == "dps", "the raid's runner changes it")
local ch = S.QuickChanges()
test(#ch == 1 and ch[1].name == "Tidey" and ch[1].from == "tank" and ch[1].to == "dps" and BT.db.raidNotes[S.QuickId()] == ch,
  "the change is noted for the raid's summary")
S.Abort()
test(G.StopPractice() and not G.Practicing() and R.View().members[1].crew ~= "Raid Team Argenthum", "practice off: back to the real journal")
BT.RealOfficerSelf = wasOfficer

-- practice in a dungeon: a party of two works too (a real raid still needs a raid group)
do
  local oldInRaid, oldInGroup, oldExists, oldML = IsInRaid, IsInGroup, UnitExists, BT.MasterLooterUnit
  IsInRaid = function() return false end
  IsInGroup = function() return true end
  UnitExists = function(u) return u == "party1" end
  -- (WoW: Forever: UnitName gives the first name and the SURNAME as its realm)
  units.player, units.party1, online["Bo Ray"] = "Lead", "Bo Ray", true
  local oldUnitName = UnitName
  UnitName = function(u) local n = units[u] or ""; local a, b = n:match("^(%S+) (%S+)$"); if a then return a, b end return n, "" end
  BT.MasterLooterUnit = function() return "player" end
  BT.RealOfficerSelf = function() return true end
  test(not S.QuickStart(), "a party, no practice: no Dad KP raid")
  wall = wall + 120
  test(G.StartPractice(1) and S.QuickStart(), "a party in practice: the raid starts")
  local names = {}
  for _, p in ipairs(S.View().people) do if p.present then names[#names + 1] = p.name end end
  table.sort(names)
  test(table.concat(names, ",") == "Bo Ray,Lead", "both party members are present (a surname given as the realm is no other realm)")
  -- the raid goes on item after item: declarations stand, the same raid
  local function pq(n) for _, p in ipairs(S.View().people) do if p.name == n then return p end end end
  local qid = S.QuickId()
  test(S.QuickDeclare(pq("Lead").id, "healer", false) and S.QuickDeclare(pq("Bo Ray").id, "dps", false), "both declare")
  for round = 1, 2 do
    test(S.OpenRound(18205) and S.Classify(pq("Lead").id, "main") and S.Classify(pq("Bo Ray").id, "pass") and S.BeginRoll(), "practice round " .. round)
    events.CHAT_MSG_SYSTEM(nil, "Lead rolls 33 (1-100)")
    test(S.CloseRoll() and S.ConfirmDelivery(true), "practice round " .. round .. " delivered")
    test(S.Quick() and S.QuickId() == qid and pq("Bo Ray").declared and pq("Lead").declared,
      "after item " .. round .. ": the same raid, declarations stand")
  end
  UnitName = oldUnitName
  S.Abort()
  G.StopPractice()
  IsInRaid, IsInGroup, UnitExists, BT.MasterLooterUnit = oldInRaid, oldInGroup, oldExists, oldML
end

for k, v2 in pairs(previous) do _G[k] = v2[1] end

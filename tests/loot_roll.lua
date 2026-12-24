-- Master loot rolls (LootRoll.lua): the real module and the real Spoils of War
-- roll parser, with a simulated group, loot window and game roll lines.
local function test(ok, label) check(ok, "loot roll: " .. label) end

local saved = {}
local names = { "IsInRaid", "IsInGroup", "GetNumGroupMembers", "UnitName", "UnitExists", "UnitIsUnit", "UnitGUID",
  "GetLootMethod", "GetNormalizedRealmName", "GetRealmName", "GetNumLootItems", "GetLootSlotLink", "GetLootThreshold",
  "GetItemInfo", "GetMasterLootCandidate", "GiveMasterLoot", "SendChatMessage", "RandomRoll", "RANDOM_ROLL_RESULT", "GetTime",
  "C_PartyInfo", "Enum", "GetRaidRosterInfo" }
for _, k in ipairs(names) do saved[k] = { _G[k] } end

-- the group: me ("Lead") and two members; one stranger outside it
local units = { player = "Lead", raid1 = "Lead", raid2 = "Ann", raid3 = "Bob" }
local mlIndex = 1
local now = 1000
IsInRaid = function() return true end
IsInGroup = function() return true end
GetNumGroupMembers = function() return 3 end
UnitName = function(u) return units[u], nil end
UnitExists = function(u) return units[u] ~= nil end
UnitIsUnit = function(a, b) return units[a] ~= nil and units[a] == units[b] end
UnitGUID = function(u) return units[u] and ("Player-" .. units[u]) end
GetLootMethod = function() return "master", nil, mlIndex end
C_PartyInfo, Enum, GetRaidRosterInfo = nil, nil, nil
GetNormalizedRealmName = function() return "Realm" end
GetTime = function() return now end
RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
local link = "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r"
local lootOpen = true
GetNumLootItems = function() return lootOpen and 1 or 0 end
GetLootSlotLink = function(s) return lootOpen and s == 1 and link or nil end
GetLootThreshold = function() return 2 end
GetItemInfo = function(x) if type(x) == "string" and x:find("item:19019", 1, true) then return "Thunderfury", link, 5 end end
local candidates = { "Lead", "Ann", "Bob" }
GetMasterLootCandidate = function(slot, i) return candidates[i] end
local given
GiveMasterLoot = function(slot, i) given = { slot = slot, index = i } end
local said = {}
SendChatMessage = function(text, ch) said[#said + 1] = { text = text, ch = ch } end
local rolledByMe = 0
RandomRoll = function(lo, hi) rolledByMe = rolledByMe + 1 end

local sent, comm, events = {}, {}, {}
local BT = {
  db = {lootRollAnnounce=true}, roster = {}, rosterFull = {},
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Now = function() return 1800000000 end,
  Print = function() end, Err = function(w, e) print("ERR", w, e) end,
  On = function(ev, fn) events[ev] = events[ev] or {}; table.insert(events[ev], fn) end,
  After = function() end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  Short = function(n) return (tostring(n):gsub("%-[^%s%-]*$", "")) end,
  RaidPoints = {},
}
BT.Lf = function(k, ...) return k end
BT.SafeName = function(s, max) return (tostring(s or ""):gsub("[|%c]", "")):sub(1, max or 40) end
BT.SenderKey = function(name, realm)
  if realm and realm ~= "" then name = tostring(name) .. "-" .. tostring(realm):gsub("[%s%-]", "") end
  return BT.SafeName(name, 60)
end
BT.UnitFullName = function(u) return units[u] end
BT.Security = { Budget = function() return true end }
BT.Comms = {
  On = function(kind, fn) comm[kind] = fn end,
  Group = function(kind, ...) sent[#sent + 1] = { kind = kind, ... }; return true end,
}
local function fire(ev, ...) for _, fn in ipairs(events[ev] or {}) do fn(ev, ...) end end
local function last(kind) for i = #sent, 1, -1 do if sent[i].kind == kind then return sent[i] end end end

-- the real master looter helper from Core.lua (old and new loot method APIs)
do
  local fh = assert(io.open("Core.lua")); local core = fh:read("*a"); fh:close()
  local src = core:match("(function BT%.MasterLooterUnit%(%).-\nend\n)")
  assert(src, "BT.MasterLooterUnit not found in Core.lua")
  assert(loadstring("local BT = ...\n" .. src))(BT)
end
assert(loadfile("RaidPointsSession.lua"))("Blacktide", BT)
assert(loadfile("LootRoll.lua"))("Blacktide", BT)
local LR = BT.LootRoll

-- items: only item strings, from links or bare
test(LR.ItemString(link) == "item:19019::::::::60:::::", "item string taken from a link")
test(LR.ItemString("item:123:0") == "item:123:0", "bare item string")
test(not LR.ItemString("spell:123") and not LR.ItemString("item:abc") and not LR.ItemString("item:0"), "non-items refused")

-- only the game's master looter opens a roll
do
  local threshold, info = GetLootThreshold, GetItemInfo
  GetLootThreshold = function() return 3 end
  for quality=2,4 do
    GetItemInfo = function() return "Test item", link, quality end
    test(#LR.LootItems() == (quality >= 3 and 1 or 0), "rare master loot threshold, quality " .. quality)
  end
  GetLootThreshold, GetItemInfo = threshold, info
end

mlIndex = 2
test(not LR.Open(1), "not the master looter: refused")
mlIndex = 1
test(LR.IAmMasterLooter() and LR.Open(1), "master looter opens a roll from the loot window")
local open = last("MLO")
test(open and open[2] == "item:19019::::::::60:::::", "MLO carries only the item string")
local id = open[1]
test(#said == 1 and said[1].ch == "RAID", "raid chat announcement")
test(not LR.Open(1), "one roll at a time")

-- choices: group members only, on the group channel, known values only
comm.MLC("Ann", "RAID", "-", id, "need")
comm.MLC("Bob", "RAID", "-", id, "greed")
comm.MLC("Zed", "RAID", "-", id, "need")          -- not in my group
comm.MLC("Bob", "WHISPER", "-", id, "need")       -- wrong route
comm.MLC("Ann", "RAID", "-", "beef", "pass")      -- another roll id
comm.MLC("Bob", "RAID", "-", id, "always")        -- unknown choice
local r = LR.Round()
test(r.choices.ann == "need" and r.choices.bob == "greed" and not r.choices.zed, "choices recorded per group member")

-- rolls: only the game's own line, only in the rolling phase
fire("CHAT_MSG_SYSTEM", "Ann rolls 50 (1-100)")
test(not r.rolls.ann, "a roll before the rolling phase is ignored")
test(LR.StartRolls() and last("MLR")[2] == "", "rolling started for everyone")
fire("CHAT_MSG_SYSTEM", "Ann rolls 40 (1-100)")
fire("CHAT_MSG_SYSTEM", "Ann rolls 100 (1-100)")   -- a second roll
fire("CHAT_MSG_SYSTEM", "Bob rolls 99 (1-50)")     -- wrong range
fire("CHAT_MSG_SYSTEM", "Zed rolls 100 (1-100)")   -- stranger
fire("CHAT_MSG_SYSTEM", "Bob rolls 99 (1-100) !")  -- not the exact system line
fire("CHAT_MSG_SYSTEM", "Bob rolls 99 (1-100)")
fire("CHAT_MSG_SYSTEM", "Lead rolls 10 (1-100)")   -- a plain /roll without choosing
test(r.rolls.ann == 40 and r.rolls.bob == 99 and not r.rolls.zed, "first real roll per member only")
test(r.choices.lead == "greed" and r.manual.lead, "a plain /roll counts as Greed, marked")
local rank = LR.Ranking()
test(rank[1].key == "ann" and rank[1].lead and rank[2].key == "bob" and not rank[2].lead and rank[3].key == "lead",
  "Need before Greed, then the highest roll")
test(not LR.SetChoice("bob", "need"), "an answer given in Blacktide can't be changed by the master looter")
test(LR.SetChoice("lead", "need") and r.choices.lead == "need", "the master looter can make a plain /roll Need")
test(LR.Ranking()[1].key == "ann", "still Need 40 over Need 10")

-- the winner, then the game's master loot hand-off
test(LR.Close() and r.phase == "result" and r.winner.key == "ann", "winner picked")
local beforeGUID=UnitGUID
UnitGUID=function(unit) if unit=="raid2" then return "replaced" end return beforeGUID(unit) end
test(not LR.Give() and not given,"a changed winner identity cannot receive the item")
UnitGUID=beforeGUID
test(LR.Give() and given and given.slot == 1 and given.index == 2, "GiveMasterLoot to the winner's candidate index")
local w = last("MLW")
test(w and w[2] == "Ann" and w[3] == "need" and w[4] == 40, "result sent to the group")

-- a tie is re-rolled between the tied players only
test(LR.Open(1), "next roll")
r = LR.Round()
id = r.id
comm.MLC("Ann", "RAID", "-", id, "need")
comm.MLC("Bob", "RAID", "-", id, "need")
test(LR.StartRolls(), "rolling")
fire("CHAT_MSG_SYSTEM", "Ann rolls 70 (1-100)")
fire("CHAT_MSG_SYSTEM", "Bob rolls 70 (1-100)")
test(LR.Close() and r.phase == "tie" and r.tie.ann and r.tie.bob, "tie detected")
test(LR.Reroll() and last("MLR")[2] == "Ann;Bob", "re-roll between the tied players")
comm.MLC("Ann", "RAID", "-", id, "pass")
test(r.choices.ann == "need", "no passing out of a tie re-roll")
fire("CHAT_MSG_SYSTEM", "Lead rolls 100 (1-100)")  -- not in the tie
fire("CHAT_MSG_SYSTEM", "Ann rolls 20 (1-100)")
fire("CHAT_MSG_SYSTEM", "Bob rolls 30 (1-100)")
test(not r.rolls.lead and r.rolls.bob == 30, "only the tied players' new rolls count")
test(LR.Close() and r.winner.key == "bob", "tie settled by the re-roll")
lootOpen = false
test(not LR.Give(), "no hand-out when the loot window is closed")
test(LR.AnnounceWinner() and r.phase == "done", "the winner can still be announced")
lootOpen = true

local timers = {}
BT.After = function(delay, fn) timers[#timers+1]=fn end
test(LR.Open(1), "open for retry")
local retryId = LR.Round().id
timers[1]()
test(last("MLO")[1]=="~"..retryId, "master sends the offer again")
test(LR.StartRolls(), "start for retry")
timers[2]()
test(last("MLR")[1]=="~"..retryId, "master sends the roll prompt again")
LR.Cancel()
local sentCount=#sent
timers[1](); timers[2]()
test(#sent==sentCount, "no retries after cancel")
BT.After = function() end

-- A new corpse must not inherit an unstarted choice, even for identical loot.
local oldSource, corpse = GetLootSourceInfo, "first"
GetLootSourceInfo=function() return corpse,1 end
BT.After=function(delay,fn) if delay==0.3 then fn() end end
assert(LR.Open(1))
fire("LOOT_CLOSED")
test(not LR.StartRolls(), "cannot start the old selection while closed")
fire("LOOT_OPENED")
test(LR.Round() and LR.Round().phase=="choose","same corpse keeps its offer")
fire("LOOT_CLOSED")
corpse="second"
fire("LOOT_OPENED")
test(not LR.Round() and last("MLW")[2]=="","new corpse clears the previous choice")
assert(LR.Open(1) and LR.StartRolls())
fire("LOOT_CLOSED")
corpse="third"
fire("LOOT_OPENED")
test(LR.Round().phase=="roll","preserve rolling on a corpse change")
fire("CHAT_MSG_SYSTEM","Ann rolls 44 (1-100)")
test(LR.Close() and not LR.Give(),"same link on another corpse cannot be awarded")
LR.Cancel()
BT.After=function() end
GetLootSourceInfo=oldSource

-- nobody can force a pick before anyone rolled
test(LR.Open(1) and LR.StartRolls() and not LR.Close(), "no winner without a roll")
test(LR.Cancel() and last("MLW")[2] == "" and not LR.Round(), "cancel tells the group")

-- member side: Ann is the master looter, I am a member
mlIndex = 2
test(LR.RequestDeclaration(true) and last("MLH"),"member can request the declaration without reload")
comm.MLO("Bob", "RAID", "-", "abc123", "item:19019")       -- not the master looter
test(not LR.Offer() or LR.Offer().phase == "done", "offer only from the game's master looter")
comm.MLO("Ann", "PARTY", "-", "abc123", "spell:1")         -- not an item
comm.MLO("Ann", "RAID", "-", "abc123", "item:19019")
local o = LR.Offer()
test(o and o.id == "abc123" and o.phase == "choose" and o.mlName == "Ann", "offer from the master looter")
local before = #sent
test(LR.Choose("need") and sent[#sent].kind == "MLC" and sent[#sent][2] == "need" and #sent == before + 1, "my choice goes to the group")
test(not LR.Roll(), "no roll before the master looter starts")
comm.MLR("Bob", "RAID", "-", "abc123", "")                 -- not the master looter
test(o.phase == "choose", "only the master looter starts the rolls")
comm.MLR("Ann", "RAID", "-", "abc123", "")
test(o.phase == "roll" and o.mayRoll and LR.Roll() and rolledByMe == 1, "Roll makes one real game roll")
test(not LR.Roll() and rolledByMe == 1, "only once")
BT.Identity=function()return "fixture" end
BT.GuildName=function()return "Guild" end
fire("CHAT_MSG_SYSTEM","Lead rolls 67 (1-100)")
fire("CHAT_MSG_SYSTEM","Lead rolls 99 (1-100)")
test(#LR.MyRolls()==1 and LR.MyRolls()[1].roll==67,"own first roll saved separately")
BT.Identity=function()return "other" end
test(#LR.MyRolls()==0,"no cross-guild roll history")
comm.MLR("Ann", "RAID", "-", "abc123", "Bob;Ann")          -- a tie without me
test(o.phase == "roll" and not o.mayRoll, "a tie re-roll only for the tied players")
comm.MLR("Ann", "RAID", "-", "abc123", "Lead;Ann")
test(o.mayRoll, "my name in the tie: I roll again")
comm.MLW("Bob", "RAID", "-", "abc123", "Bob", "need", 99)  -- not the master looter
test(o.phase == "roll", "only the master looter announces the result")
comm.MLW("Ann", "RAID", "-", "abc123", "Ann|Tfake|t", "need", 250)
test(o.phase == "done" and o.winner == "AnnTfaket" and o.roll == nil, "result cleaned: no escapes, no impossible roll")

-- The next item can arrive before the previous popup's timer expires.
local shown = 0
LR.ShowOffer = function() shown = shown + 1 end
comm.MLO("Ann","RAID","-","~abc124","item:2589","2")
local second = LR.Offer()
test(second ~= o and second.item == 2589 and second.phase == "choose" and not second.rolled and shown == 1,
  "a lost second offer is recovered by its retry")
test(LR.Choose("need"), "choose on the second item")
comm.MLO("Ann","RAID","-","abc124","item:2589","2")
comm.MLO("Ann","RAID","-","~abc123","item:19019")
comm.MLW("Ann","RAID","-","abc123","Ann","need",55)
test(LR.Offer()==second and second.mine=="need" and shown==1, "late messages preserve the new choice")
comm.MLR("Ann","RAID","-","~abc124","")
test(shown==2 and LR.Roll() and rolledByMe==2, "the second roll opens even if its first prompt was lost")
comm.MLR("Ann","RAID","-","abc124","")
test(not LR.Roll() and shown==2, "duplicate roll prompt never grants a second roll")
comm.MLW("Ann","RAID","-","abc124","Lead","need",88)
comm.MLR("Ann","RAID","-","~abc124","")
test(second.phase=="done" and shown==2, "closed rounds stay closed")
LR.ShowOffer = nil
local scores = {}
BT.DiceRolls={PersonalScore=function(a,b) scores[#scores+1]=a+b end}
comm.MLO("Ann","RAID","-","abc125","item:2589","2")
LR.declared={ml="Ann",active=true,at=GetTime()}
assert(LR.Choose("need"))
comm.MLR("Ann","RAID","-","abc125","","1")
test(LR.WaitForScore(62),"hold own native d100 for the master score")
comm.MLT("Bob","RAID","-","abc125","Player-Lead","62","30")
comm.MLT("Ann","RAID","-","abc125","Player-Lead","61","20")
test(#scores==0,"wrong sender and mismatched roll cannot animate")
comm.MLT("Ann","RAID","-","abc125","Player-Lead","62","20")
comm.MLT("Ann","RAID","-","abc125","Player-Lead","62","20")
test(#scores==1 and scores[1]==82,"one personal animation for roll plus bonus")
BT.DiceRolls=nil

-- A practice offer recovered on retry and its tie stay out of personal history.
comm.MLO("Ann","RAID","-","~abc126","item:2589","","P")
assert(LR.Choose("greed"))
comm.MLR("Ann","RAID","-","abc126","")
fire("CHAT_MSG_SYSTEM","Lead rolls 52 (1-100)")
comm.MLR("Ann","RAID","-","abc126","Lead;Ann")
fire("CHAT_MSG_SYSTEM","Lead rolls 79 (1-100)")
test(LR.Offer().observed and #LR.MyRolls()==0,"practice and tie observed but never saved for members")
BT.Identity=function()return "fixture" end
local stale=LR.PrepareClearMyRolls()
BT.Identity=function()return "other" end
test(not stale() and not LR.PrepareClearMyRolls(),"confirmation bound to the guild and unavailable when empty")
BT.Identity=function()return "fixture" end
comm.MLO("Ann","RAID","-","abc127","item:2589","2")
assert(LR.Choose("need"))
comm.MLR("Ann","RAID","-","abc127","")
fire("CHAT_MSG_SYSTEM","Lead rolls 54 (1-100)")
test(not stale() and #LR.MyRolls()==2,"new real rolls invalidate an old confirmation")
local clear=LR.PrepareClearMyRolls()
local oldGUID=UnitGUID
UnitGUID=function()return "other-character" end
test(not clear() and #LR.MyRolls()==0,"no cross-character deletion")
UnitGUID=oldGUID
test(clear() and #LR.MyRolls()==0 and not clear(),"explicit clear applies once")

-- the master looter on newer clients: C_PartyInfo.GetLootMethod (a number)
GetLootMethod = nil
C_PartyInfo = { GetLootMethod = function() return 2, nil, 1 end }
test(BT.MasterLooterUnit() == "raid1", "C_PartyInfo.GetLootMethod: master loot as a number")
Enum = { LootMethod = { Masterlooter = 2, Group = 3 } }
C_PartyInfo.GetLootMethod = function() return 3, nil, 1 end
test(BT.MasterLooterUnit() == nil, "group loot is not master loot")
C_PartyInfo.GetLootMethod = function() return 2, nil, nil end
GetRaidRosterInfo = function(i) return units["raid" .. i], 0, 1, 60, "Warrior", "WARRIOR", "", true, false, nil, i == 3 end
test(BT.MasterLooterUnit() == "raid3", "no index from the game: the raid roster's master looter flag")
C_PartyInfo, Enum, GetRaidRosterInfo = nil, nil, nil
GetLootMethod = function() return "master", nil, 1 end
test(BT.MasterLooterUnit() == "raid1", "older clients: the global GetLootMethod")

-- Spoils of War: the round is decided there, never silently around it
mlIndex = 1
local realS = BT.RaidPointsSession
local sv = { stage = "running", people = {}, round = { state = "rolling" } }
BT.RealOfficerSelf = function() return true end
BT.RaidPointsSession = setmetatable({
  View = function() return sv end,
  OpenRound = function() return true end,
  Classify = function() return true end,
  BeginRoll = function() return true end,
  CancelRound = function() return false end,
}, { __index = realS })
local ok, why = LR.Open(1)
test(not ok and why == "session_round" and not LR.Round(), "an open Spoils of War round blocks a new roll")
sv.round = nil
BT.RaidPointsSession.OpenRound = function() return false end
ok, why = LR.Open(1)
test(not ok and why == "session" and not LR.Round(), "no silent plain roll when the session refuses the item")
BT.RaidPointsSession.OpenRound = function() sv.round = { state = "classify" } return true end
sv.people = { { id = "ann", name = "Ann", present = true, attendance = "present" }, { id = "bob", name = "Bob", present = true } }
local why3, absent
ok, why3, absent = LR.Open(1)
test(not ok and why3 == "session_attendance" and absent == "Bob" and not sv.round, "attendance before a Spoils of War roll")
sv.people[2].attendance = "present"
BT.RaidLedger={Practicing=function()return true end}
test(LR.Open(1) and LR.Round().session, "the round goes to Spoils of War")
test(last("MLO")[4]=="P" and LR.Choose("need"),"practice flag reaches members even without a phase")
sv.people[1].tier = "main"
local why2, missing
ok, why2, missing = LR.StartRolls()
test(not ok and why2 == "unclassified" and missing == "Bob", "no silent pass: unclassified members are named")
sv.people[2].tier = "pass"
test(LR.StartRolls(), "rolls start once everyone is classified")
sv.round.state = "rolling"
ok, why = LR.Cancel()
test(not ok and why == "session_cancel" and LR.Round(), "a delegated round in progress stays in Spoils of War")
-- the team passed: a guest (here Lead, not on the team) may still have it, without Dad KP
fire("CHAT_MSG_SYSTEM", "Lead rolls 77 (1-100)")
test(LR.Offer().observed and #LR.MyRolls()==0,"master looter practice stays out of personal history")
BT.RaidPointsSession.CloseRoll = function() sv.round = nil return true end
test(LR.Close() and LR.Round().phase == "result" and LR.Round().winner.name == "Lead" and not LR.Round().session,
  "the team passed: the guest's roll wins, outside Dad KP")
BT.RaidPointsSession = realS

for k, v in pairs(saved) do _G[k] = v[1] end
print("Loot roll checks done")

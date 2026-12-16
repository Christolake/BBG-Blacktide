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

local ok, crew = S.QuickStart()
test(ok and crew == "Raid Team Red" and S.Quick(), "the raid starts for the team most of it is on")
local v = S.View()
local byName = {}
for _, p in ipairs(v.people) do byName[p.name] = p end
test(byName.Ana.present and byName.Ana.attendance == "present" and byName.Lead.present and not byName.Cy.present
  and not byName.Dee and not byName.Gus, "Red in the raid present; Cy (not here) absent; Blue and the guest aren't counted")
test(not S.QuickStart(), "one raid at a time")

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

for k, v2 in pairs(previous) do _G[k] = v2[1] end

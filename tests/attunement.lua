-- Raid attunements (the real Attunement.lua): my own from items and quests,
-- guildmates' from what they share; unknown without a word from them.
local handlers, sent, events = {}, {}, {}
local bags, quests = {}, {}
local B = {
  db = {}, me = "Me", Now = function() return 1800000000 end,
  GuildName = function() return "Blacktide" end, InGuild = function() return true end,
  IsMe = function(n) return n == "Me" end, Short = function(n) return n end,
  roster = { Me = {}, Ana = {}, Bob = {} },
  Security = { Budget = function() return true end },
  After = function(_, f) f() end, On = function(e, f) events[e] = f end,
  Comms = { On = function(k, f) handlers[k] = f end, Broadcast = function(k, ...) sent[#sent + 1] = { k, ... } end },
}
assert(loadfile("Config.lua"))("Blacktide", B)
-- (a second raid, so a cell shows one green and one red)
B.Config.attunements[#B.Config.attunements + 1] = { key = "test", short = "Test", quests = { 99999 } }
local oldItem, oldQuest = GetItemCount, IsQuestFlaggedCompleted
local oldC1, oldC2 = C_Item, C_QuestLog
C_Item, C_QuestLog = nil, nil
GetItemCount = function(id) return bags[id] or 0 end
IsQuestFlaggedCompleted = function(id) return quests[id] == true end
assert(loadfile("Attunement.lua"))("Blacktide", B)
local A = B.Attunement
local function test(ok, label) check(ok, "attunement: " .. label) end

test(not next((A.Mine())), "nothing yet")
bags[16309] = 1
test(A.Mine().onyxia and not A.Mine().test, "Drakefire Amulet: Onyxia")
bags[16309] = nil; quests[6602] = true
test(A.Mine().onyxia, "the Horde quest done counts even without the amulet")
local me = A.Of("Me")
test(me.onyxia == true and me.test == false and A.Cell("Me"):find("6fae8fOny", 1, true) and A.Cell("Me"):find("d8423fTest", 1, true), "my cell: Onyxia green, the other red")

A.Share(true)
test(sent[#sent][1] == "ATN" and sent[#sent][3] == "onyxia", "shares the raid keys")
test(A.Of("Ana") == nil and A.Cell("Ana") == nil, "a guildmate without a word: unknown, no cell")
handlers.ATN("Ana", "GUILD", "bt", 1800000000, "onyxia,test,made-up")
test(A.Of("Ana").onyxia and A.Of("Ana").test, "a guildmate's word is kept")
handlers.ATN("Ana", "GUILD", "bt", 1799999000, "")
test(A.Of("Ana").onyxia, "an older word doesn't replace a newer one")
handlers.ATN("Stranger", "GUILD", "bt", 1800000000, "onyxia")
handlers.ATN("Bob", "WHISPER", "bt", 1800000000, "onyxia")
test(A.Of("Stranger") == nil and A.Of("Bob") == nil, "only guildmates, only on the guild channel")

-- The Barrow Deeps: the Watchers' standing until the brooch is made
local oldNum, oldInfo, oldRep = GetNumFactions, GetFactionInfo, C_Reputation
C_Reputation = nil
local factions = {}
GetNumFactions = function() return #factions end
GetFactionInfo = function(i) return factions[i][1], "", factions[i][2] end
test(A.Cell("Me"):find("d8423fBD+", 1, true), "never met The Watchers: BD+ red")
factions = { { "Darnassus", 8 }, { "The Watchers", 5 } }
local _, rep = A.Mine()
test(rep.barrow == 5 and A.Cell("Me"):find("b89a62BD+ Friendly", 1, true), "Friendly with The Watchers: shown, not yet green")
bags["Brooch of the Wardens"] = 1
test(A.Mine().barrow and A.Cell("Me"):find("6fae8fBD+", 1, true), "the brooch made: green")
bags["Brooch of the Wardens"] = nil
A.Share(true)
test(sent[#sent][3]:find("barrow:5", 1, true), "the standing is shared")
handlers.ATN("Bob", "GUILD", "bt", 1800000001, "onyxia,barrow:6,onyxia:9")
local _, bobRep = A.Of("Bob")
test(bobRep.barrow == 6 and bobRep.onyxia == nil and A.Cell("Bob"):find("BD+ Honored", 1, true), "a guildmate's standing, only for a raid with a faction")
GetNumFactions, GetFactionInfo, C_Reputation = oldNum, oldInfo, oldRep

GetItemCount, IsQuestFlaggedCompleted, C_Item, C_QuestLog = oldItem, oldQuest, oldC1, oldC2

-- Officer names: exact roster lookup (stand-alone)
local noop = function() end
local stub = setmetatable({}, { __index = function() return noop end })
CreateFrame = function() return setmetatable({}, { __index = function() return noop end }) end
C_Timer = { After = noop, NewTicker = function() return stub end }
GetTime = function() return 0 end
time = os.time
GetGuildInfo = function() return "Blacktide", "Grunt", 7 end
GetNormalizedRealmName = function() if SIM_REALM then return "Realm" end end
GetRealmName = function() return SIM_REALM and "Realm" or "" end
local BT = setmetatable({}, { __index = function() return nil end })
assert(loadfile("Core.lua"))("Blacktide", BT)
BT.roster = { Alice = { rankIndex = 0 }, Mem = { rankIndex = 7 }, ["Lakynn Timesong"] = { rankIndex = 1 } }
BT.Network = { OfficerRankChoice = function() return nil end }
BT.Config = BT.Config or {}
BT.Config.guilds = { blacktide = { key = "blacktide", displayName = "Blacktide", nameMatch = { "blacktide" }, officerMaxRank = 3 } }
check(BT.IsOfficerName("Alice") == true, "our officer Alice is an officer")
check(BT.IsOfficerName("Alice-OtherRealm") == false, "Alice-OtherRealm (another realm) is NOT our officer")
check(BT.IsOfficerName("Mem") == false, "a member is not an officer")
check(BT.IsOfficerName(nil) == false, "no name: no officer")
check(BT.IsOfficerName("Lakynn Timesong") == true, "a two-word officer name still matches")
check(BT.IsOfficerName("Lakynn Timesong-OtherRealm") == false, "a two-word name from another realm is NOT our officer")
check(BT.IsOfficerName("Lakynn") == false, "half of a two-word name is NOT our officer")
-- Fleet guilds: officer ranks fixed by Config.lua, whatever the guild chose
BT.Config.guilds.blacktide.company = "blacktide"
BT.Config.guilds.tiderises = { key = "tiderises", displayName = "The Tide Rises", nameMatch = { "the tide rises" }, company = "blacktide", officerMaxRank = 2 }
BT.Config.guilds.wolves = { key = "wolves", displayName = "Sea Wolves", nameMatch = { "sea wolves" }, officerMaxRank = 3 }
BT.Network.OfficerRankChoice = function() return 6 end
GetGuildInfo = function() return "Blacktide", "Grunt", 7 end
check(BT.OfficerMaxRank() == 3, "Blacktide: a stored choice of 6 is ignored, officers are ranks 0-3")
GetGuildInfo = function() return "The Tide Rises", "Grunt", 7 end
check(BT.OfficerMaxRank() == 2, "The Tide Rises: a stored choice of 6 is ignored, officers are ranks 0-2")
GetGuildInfo = function() return "Sea Wolves", "Grunt", 7 end
check(BT.OfficerMaxRank() == 6, "an allied guild outside the Fleet still uses its own choice")

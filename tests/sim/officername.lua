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
assert(loadfile("Config.lua"))("Blacktide", BT)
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

-- Future guilds inherit TTR's rules without individual rank exceptions.
BT.Config.guilds.bt2 = { key="bt2", displayName="Blacktide 2", nameMatch={"blacktide 2"}, company="blacktide", officerMaxRank=9 }
BT.Config.guilds.tsr = { key="tsr", displayName="Tides Still Rises", nameMatch={"tides still rises"}, company="blacktide" }
for _,g in ipairs({"Blacktide 2","Tides Still Rises"}) do
  GetGuildInfo = function() return g, "Blood Guard", 2 end
  check(BT.OfficerMaxRank()==2 and BT.RealOfficerSelf(), g..": rank 2 eligible")
  GetGuildInfo = function() return g, "Grunt", 3 end
  check(not BT.RealOfficerSelf() and not BT.IsOfficerSelf(), g..": rank 3 denied")
  check(BT.HasSisterGuild() and BT.IsSisterGuild("Blacktide") and BT.IsSisterGuild("The Tide Rises"), g..": both existing guilds linked")
  check(not BT.IsSisterGuild(g:lower()) and not BT.IsSisterGuild("Blacktide 3") and not BT.IsSisterGuild("Sea Wolves"), g..": no self, prefix, or unrelated guild")
end
GetGuildInfo = function() return "Blacktide", "Blood Guard", 3 end
check(BT.RealOfficerSelf() and BT.IsSisterGuild("Tides Still Rises") and BT.IsSisterGuild("Blacktide 2"), "primary rank 3 and both future guilds")
BT.Config.guilds.blacktide.faction="Horde"
local oldFaction=UnitFactionGroup
UnitFactionGroup=function() return "Alliance" end
check(not BT.InGuild() and not BT.HasSisterGuild() and not BT.RealOfficerSelf(), "same-named guild of wrong faction denied")
UnitFactionGroup=oldFaction

-- view-only ranks (Config observerRanks): War Council to look at, officer rights never
BT.Config.guilds.blacktide.observerRanks = { "Stone Guard" }
GetGuildInfo = function() return "Blacktide", "Stone Guard", 4 end
check(BT.ObserverSelf() and BT.CanSeeWarCouncil() and not BT.IsOfficerSelf() and not BT.RealOfficerSelf(), "Stone Guard: sees War Council, is not an officer")
GetGuildInfo = function() return "Blacktide", "Iron Lord", 5 end
check(BT.CanSeeWarCouncil() and BT.CouncilObserver() and not BT.ObserverSelf() and not BT.RealOfficerSelf(), "Iron Lord sees War Council without membership or officer rights")
GetGuildInfo = function() return "Blacktide", "stone guard", 4 end
check(BT.ObserverSelf(), "the rank name matches whatever its case")
GetGuildInfo = function() return "Blacktide", "Grunt", 7 end
check(not BT.ObserverSelf() and not BT.CanSeeWarCouncil(), "other members see nothing new")
GetGuildInfo = function() return "Blacktide", "Blood Guard", 3 end
check(not BT.ObserverSelf() and BT.CanSeeWarCouncil(), "an officer is an officer, not an observer")
-- what the game lets the rank do
CanGuildInvite, CanEditMOTD = function() return true end, nil
check(BT.GameCan("invite") and not BT.GameCan("motd") and not BT.GameCan("bogus"), "the game's own permissions, nothing else")
CanGuildInvite = nil

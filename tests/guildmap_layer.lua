-- Guild map: guildmates the game showed me (nameplate, target, mouseover) are
-- "on my layer" for 10 minutes in that zone; the others are drawn almost
-- black. (Stand-alone: the real GuildMap.lua.)
local noop = function() end
local clock, myMap = 100, 1429
local oldGT, oldCF, oldMap, oldUIP, oldUIU, oldUN, oldUE = GetTime, CreateFrame, C_Map, UnitIsPlayer, UnitIsUnit, UnitName, UnitExists
GetTime = function() return clock end
wipe = wipe or function(t) for k in pairs(t) do t[k] = nil end return t end
CreateFrame = function() return setmetatable({}, { __index = function() return noop end }) end
C_Map = { GetBestMapForUnit = function() return myMap end }
local units = {}
UnitIsPlayer = function(u) return units[u] ~= nil end
UnitIsUnit = function() return false end
UnitName = function(u) return units[u] end
UnitExists = function(u) return units[u] ~= nil end
local events, handlers = {}, {}
local bt = setmetatable({
  db = { guildMap = true, guildMapConsent = true },
  roster = { Smith = {}, Far = {} },
  InGuild = function() return true end,
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,
  Short = function(n) return (tostring(n):gsub("%-[^%-]*$", "")) end,
  IsMe = function(n) return n == "Me" end,
  On = function(ev, fn) events[ev] = fn end,
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Comms = { On = function(k, fn) handlers[k] = fn end, Broadcast = noop },
  Security = { Budget = function() return true end },
}, { __index = function() return noop end })
assert(loadfile("GuildMap.lua"))("Blacktide", bt)
local G = bt.GuildMap

assert(not G.OnMyLayer("Smith"), "nobody is confirmed before the game shows them")
units.nameplate3 = "Smith"
events.NAME_PLATE_UNIT_ADDED(nil, "nameplate3")
assert(G.OnMyLayer("Smith"), "a guildmate whose nameplate I see is on my layer")
assert(not G.OnMyLayer("Far"), "one I never saw is not confirmed")
units.target = "Far"
events.PLAYER_TARGET_CHANGED()
assert(G.OnMyLayer("Far"), "my target too")
units.target = "Jaro Stonehide"
events.PLAYER_TARGET_CHANGED()
assert(G.OnMyLayer("jaro stonehide-Forever"), "a pin spelled with a realm or in other case finds the one I saw")
-- the game hides the name (a secret): read from the GUID instead
local oldIS, oldGUID, oldPI = issecretvalue, UnitGUID, GetPlayerInfoByGUID
issecretvalue = function(v) return v == "HIDDEN" end
UnitName = function(u) return units[u] and "HIDDEN" end
UnitGUID = function(u) return units[u] and "Player-1-" .. units[u] end
GetPlayerInfoByGUID = function(g) return "Orc", "WARRIOR", "Orc", "Orc", 2, (g:gsub("^Player%-1%-", "")), "" end
units.nameplate4 = "Hidden Mate"
events.NAME_PLATE_UNIT_ADDED(nil, "nameplate4")
assert(G.OnMyLayer("Hidden Mate"), "a hidden name is read from the player's GUID")
issecretvalue, UnitGUID, GetPlayerInfoByGUID = oldIS, oldGUID, oldPI
UnitName = function(u) return units[u] end
clock = clock + 601
assert(not G.OnMyLayer("Smith"), "after 10 minutes unseen it is no longer confirmed")
events.NAME_PLATE_UNIT_ADDED(nil, "nameplate3")
assert(G.OnMyLayer("Smith"))
myMap = 1411
assert(not G.OnMyLayer("Smith"), "another zone: not confirmed (the layer may differ)")
myMap = 1429
events.ZONE_CHANGED_NEW_AREA()
assert(not G.OnMyLayer("Smith"), "a zone change forgets every confirmation")

GetTime, CreateFrame, C_Map, UnitIsPlayer, UnitIsUnit, UnitName, UnitExists = oldGT, oldCF, oldMap, oldUIP, oldUIU, oldUN, oldUE
print("Guild map layer confirmation OK")

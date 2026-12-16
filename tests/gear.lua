-- Gear shared with the Company (the real Gear.lua): my own gear read from the
-- game and sent in parts, others' taken only from the Company, item level,
-- and the slots left without an enchant.
local handlers, sent, fleet, events = {}, {}, {}, {}
local clock = 1800000000
local B = {
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, ...) local t = { k }; for _, v in ipairs({ ... }) do t[#t + 1] = tostring(v) end; return table.concat(t, ":") end,
  Now = function() return clock end,
  Short = function(n) return (n:gsub("%-.*$", "")) end,
  IsMe = function(n) return n == "Lakhae Sunblight" end,
  InGuild = function() return true end,
  HasSisterGuild = function() return true end,
  IsSisterGuild = function(g) return g == "The Tide Rises" end,
  After = function(_, f) f() end,
  me = "Lakhae Sunblight",
  roster = { ["Lakhae Sunblight"] = {}, Member = {} },
  db = {},
  Security = { Budget = function() return true end },
  On = function(e, f) events[e] = f end,
}
B.Comms = {
  On = function(k, f) handlers[k] = f end,
  Broadcast = function(k, ...) sent[#sent + 1] = { k, ... } end,
  Fleet = function(k, ...) fleet[#fleet + 1] = { k, ... } end,
}
-- the game: my links, and what the item cache knows (name, level, slot type)
local items = { [100] = { 60, "INVTYPE_CHEST" }, [101] = { 58, "INVTYPE_2HWEAPON" }, [102] = { 50, "INVTYPE_WRIST" },
  [103] = { 62, "INVTYPE_SHIELD" }, [104] = { 55, "INVTYPE_HOLDABLE" }, [105] = { 57, "INVTYPE_HEAD" } }
local links = {
  [5] = "|cffa335ee|Hitem:100:1891:0:0:0:0:0:0:60|h[Chest]|h|r",
  [9] = "|cffa335ee|Hitem:102:0:0:0:0:0:-14:0:60|h[Wrist]|h|r",
  [16] = "|cffa335ee|Hitem:101:0:0:0:0:0:0:0:60|h[Axe]|h|r",
  [1] = "|cffa335ee|Hitem:105:0:0:0:0:0:0:0:60|h[Helm]|h|r",
}
local old = { C_Timer, C_Item, GetItemInfo, GetInventoryItemLink, UnitLevel }
C_Timer, C_Item = nil, nil
GetItemInfo = function(id)
  local i = items[tonumber(tostring(id):match("^item:(%d+)") or id)]
  if i then return "Item", nil, 4, i[1], 0, "", "", 1, i[2], 1 end
end
GetInventoryItemLink = function(_, slot) return links[slot] end
UnitLevel = function() return 60 end
assert(loadfile("Gear.lua"))("Blacktide", B)
local G = B.Gear
local function test(ok, label) check(ok, "gear: " .. label) end

local mine = G.Mine()
test(mine[5].item == 100 and mine[5].enchant == 1891 and mine[9].suffix == -14 and not mine[2], "my gear read from the game: item, enchant, suffix")
test(G.ShareMine() and sent[1][1] == "GRS" and sent[1][5] == "60" and fleet[1][1] == "GRS", "sent to my guild and to the Company")
test(not G.ShareMine(), "not again while it is the same")
local lvl = G.ItemLevel(mine)
test(math.abs(lvl - (60 + 58 * 2 + 50 + 57) / 17) < 0.01, "item level over 17 slots; a two-hander counts twice")
local missing = G.Missing(mine, 60)
table.sort(missing)
test(#missing == 3 and missing[1] == 1 and missing[2] == 9 and missing[3] == 16, "no enchant: wrist, weapon, and the head at 60")
test(#G.Missing(mine, 40) == 2, "the head only counts at 60")
test(G.Enchantable(17, 103, 60) and not G.Enchantable(17, 104, 60) and not G.Enchantable(2, 100, 60), "a shield takes an enchant; an off-hand frill or a neck does not")

-- others' gear, in parts; only from the Company
handlers.GRS("Member", "GUILD", "k", tostring(clock), "2", "2", "58", "16.101.1900.0")
test(not G.Of("Member"), "gear waits for all its parts")
handlers.GRS("Member", "GUILD", "k", tostring(clock), "1", "2", "58", "5.100.0.0,9.102.1883.-14")
local e = G.Of("Member")
test(e and e.level == 58 and e.slots[5].item == 100 and e.slots[16].enchant == 1900 and e.slots[9].suffix == -14, "all parts put together")
test(#G.Missing(e.slots, e.level) == 1, "their chest has no enchant")
handlers.GRS("Stranger", "GUILD", "k", tostring(clock), "1", "1", "60", "5.100.0.0")
handlers.GRS("Member", "WHISPER", "k", tostring(clock + 5), "1", "1", "60", "5.999.0.0")
test(not G.Of("Stranger") and G.Of("Member").slots[5].item == 100, "only guildmates, only on the guild or Company channel")
B.Comms.fromChannel, B.Comms.fromVerified, B.Comms.fromOwn, B.Comms.fromGuild = "fleet", true, false, "The Tide Rises"
handlers.GRS("Tidal", "CHANNEL", "k", tostring(clock), "1", "1", "60", "15.100.0.0,99.100.0.0")
test(G.Of("Tidal") and G.Of("Tidal").slots[15] and not G.Of("Tidal").slots[99], "the other guild's members share theirs; unknown slots dropped")
handlers.GRS("Member", "GUILD", "k", tostring(clock - 100), "1", "1", "60", "5.999.0.0")
test(G.Of("Member").slots[5].item == 100, "an older copy never replaces a newer one")
clock = clock + 31 * 86400
test(not G.Of("Member"), "kept 30 days")

C_Timer, C_Item, GetItemInfo, GetInventoryItemLink, UnitLevel = unpack(old, 1, 5)

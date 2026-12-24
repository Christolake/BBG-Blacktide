-- Guild Records (the real Records.lua): counting what reaches my own bags,
-- what goes out, and what is believed from others.
local GLOBALS = { "GetTime", "IsFishingLoot", "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE",
  "LOOT_ITEM_CREATED_SELF", "LOOT_ITEM_CREATED_SELF_MULTIPLE" }
local old = {}
for _, k in ipairs(GLOBALS) do old[k] = _G[k] end
local now = 1000
GetTime = function() return now end
local fishing = false
IsFishingLoot = function() return fishing end
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
LOOT_ITEM_CREATED_SELF = "You create: %s."
LOOT_ITEM_CREATED_SELF_MULTIPLE = "You create: %sx%d."

local handlers, evs, sent, pushed, later = {}, {}, {}, {}, {}
local guildName, loading = "Blacktide", false
local bt = {
  db = { recipes = { [2657] = { out = 2840 }, [7421] = { out = 0 }, [3170] = { out = 118 } } },
  me = "Demo", roster = { Mate = {}, Other = {}, Leaver = {} }, rosterCount = 3,
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, ...) local t = { ... }; for i, v in ipairs(t) do t[i] = tostring(v) end; return k .. ":" .. table.concat(t, ",") end,
  Short = function(n) return (tostring(n):gsub("%-.*$", "")) end,
  IsMe = function(n) return n == "Demo" end,
  InGuild = function() return true end,
  GuildName = function() return guildName end,
  GuildLoading = function() return loading end,
  HasSisterGuild = function() return true end,
  IsSisterGuild = function(g) return g == "The Tide Rises" or g == "the tide rises" end,
  GuildCfgByName = function(g) if g == "The Tide Rises" or g == "the tide rises" then return { displayName = "The Tide Rises" } end end,
  Now = function() return now end,
  After = function(t, fn) later[#later + 1] = { t = t, fn = fn } end,
  On = function(e, f) evs[e] = f end,
  Alerts = { Push = function(a) pushed[#pushed + 1] = a end },
  Professions = { CompanyGuildOf = function(who) if who == "Tide" then return "The Tide Rises" end end },
}
bt.Comms = {
  On = function(k, fn) handlers[k] = fn end,
  Broadcast = function(kind, ...) sent[#sent + 1] = { "GUILD", kind, ... } end,
  Fleet = function(kind, ...) sent[#sent + 1] = { "FLEET", kind, ... } end,
}
assert(loadfile("Security.lua"))("Blacktide", bt)
assert(loadfile("Records.lua"))("Blacktide", bt)
local R = bt.Records

local function link(id) return "|cffffffff|Hitem:" .. id .. "::::::::60:::::|h[Thing]|h|r" end
local function loot(id, n) evs.CHAT_MSG_LOOT("CHAT_MSG_LOOT", "You receive loot: " .. link(id) .. (n and ("x" .. n) or "") .. ".") end
local function made(id, n) evs.CHAT_MSG_LOOT("CHAT_MSG_LOOT", "You create: " .. link(id) .. (n and ("x" .. n) or "") .. ".") end
local function cast(spell, unit) evs.UNIT_SPELLCAST_SUCCEEDED("UNIT_SPELLCAST_SUCCEEDED", unit or "player", "Cast-1", spell) end
-- one fishing catch: the window, what reached my bags, the window closing
local function catch(items)
  fishing = true
  evs.LOOT_READY(); evs.LOOT_OPENED()
  for _, it in ipairs(items) do loot(it[1], it[2]) end
  evs.LOOT_CLOSED()
  fishing = false
end
local function me() return bt.db.records and bt.db.records.mine and bt.db.records.mine.Demo end
local function seen(g, who) return bt.db.records.seen[g] and bt.db.records.seen[g][who] end
local function total(k) return me() and me().t[k] or nil end

-- every weighted fish names a known species; every gathered item a known total
local species, totals = {}, {}
for _, sp in ipairs(R.SPECIES) do species[sp] = true end
for _, k in ipairs(R.TOTALS) do totals[k] = true end
local n = 0
for id, f in pairs(R.FISH) do n = n + 1; assert(species[f[1]] and f[2] > 0 and id > 0, "a fish with a species and a weight") end
assert(n == 36, "36 weighted fish")
for id, keys in pairs(R.ITEMS) do for _, k in ipairs(keys) do assert(totals[k] and id > 0, "a gathered item counts toward a known total") end end
for _, g in ipairs(R.GROUPS) do for _, v in ipairs(g.views) do
  assert(totals[v] or v == "big" or v == "species" or v == "recipes", "every view of the page is one the list knows")
end end

-- loot with nothing before it: not mine to count
loot(765, 2)
assert(not me(), "a herb looted with no gathering cast (a mob's drop) is not counted")
-- fishing: what reaches my bags from a fishing window
catch({ { 6358 } })
assert(total("fish") == 1 and #sent == 0 and #later == 1, "one fish caught: counted, one copy on its way")
catch({ { 6358, 2 }, { 6359 } })
assert(total("fish") == 4 and #later == 1, "stacks count by quantity; still one copy on its way")
-- another player's loot line, and a window that is not a catch
fishing = true
evs.LOOT_OPENED()
evs.CHAT_MSG_LOOT("CHAT_MSG_LOOT", "Mate receives loot: " .. link(6358) .. ".")
evs.LOOT_CLOSED()
fishing = false
assert(total("fish") == 4, "what someone else received is never mine")
evs.LOOT_OPENED(); loot(6358, 5); evs.LOOT_CLOSED()
assert(total("fish") == 4, "a loot window that is not a catch counts nothing")
-- the line can come just after the window closes, not long after
fishing = true; evs.LOOT_READY(); evs.LOOT_CLOSED(); fishing = false
now = now + 1; loot(6358)
assert(total("fish") == 5, "a catch whose line arrives just after the window closed still counts")
now = now + 5; loot(6358)
assert(total("fish") == 5, "... but not long after")
-- incidental loot in a fishing window
catch({ { 3820 }, { 2589, 2 } })
assert(total("fish") == 5 and not total("herb"), "incidental loot does not inflate fishing or gathering")
catch({ { 6291 } })
assert(total("fish") == 6 and not total("herb"), "a regular fish counts")

-- gathering: my own cast, then what I receive
cast(2366); evs.LOOT_OPENED(); loot(765, 2); loot(2589, 3); evs.LOOT_CLOSED()
assert(total("herb") == 2 and total("fish") == 6, "herbs after my gathering cast count; other loot in the window does not")
cast(2575); loot(2770, 3); loot(12363, 2); loot(765)
assert(total("ore") == 3 and total("crystal") == 2 and total("herb") == 2, "mining counts ore and crystals, never herbs")
cast(8613); loot(2318); loot(2770)
assert(total("skin") == 1 and total("ore") == 3, "skinning counts leather only")
cast(2366); loot(13468)
assert(total("herb") == 3 and total("lotus") == 1, "a Black Lotus is a herb and a rare find")
cast(2366, "party1"); now = now + 20; loot(765)
assert(total("herb") == 3, "someone else's cast, or a cast long ago, explains nothing")
cast(2366); now = now + 9; loot(765)
assert(total("herb") == 3, "the cast only covers the next few seconds")
-- the copy goes to the guild and the Company
later[1].fn()
assert(#sent == 2 and sent[1][1] == "GUILD" and sent[2][1] == "FLEET" and sent[1][2] == "GRC"
  and sent[1][3] == "fish:6.herb:3.ore:3.skin:1.lotus:1.crystal:2" and sent[1][4] == "", "the routine copy: my totals in a fixed order, no bests yet")

-- crafting: the product of the recipe I just cast
made(8079, 2)
assert(not total("craft"), "a created item with no recipe cast and no profession window (conjured water) is not a craft")
cast(2657); made(2840)
assert(total("craft") == 1, "the recipe's own product counts")
cast(3170); made(118, 3)
assert(total("craft") == 4, "... by quantity")
cast(2657); made(8079)
assert(total("craft") == 4, "something else created right after a recipe is not that craft")
cast(2657); now = now + 10; made(2840)
assert(total("craft") == 4, "a product long after the cast is not counted twice over")
cast(7421)
assert(total("craft") == 5, "an enchant creates nothing: the cast itself counts")
evs.CHAT_MSG_LOOT("CHAT_MSG_LOOT", "Mate creates: " .. link(2840) .. ".")
assert(total("craft") == 5, "other players' crafts do not count")
-- a recipe the Workshop has not seen yet: the profession window stands in
evs.TRADE_SKILL_SHOW(); made(2841); evs.TRADE_SKILL_CLOSE(); made(2841)
assert(total("craft") == 6, "an unrecorded recipe counts while the profession window is open, not after")
evs.CRAFT_SHOW(); made(11287); evs.CRAFT_CLOSE()
assert(total("craft") == 7, "the enchanting window too")

-- a weighted fish: a personal best, sent at once; never a banner or a chat line
sent = {}
catch({ { 6311 } })                                  -- 22 Pound Catfish
assert(total("fish") == 7 and me().sp.catfish == 6311, "a weighted fish is my best of its species")
assert(#sent == 2 and sent[1][3]:find("^fish:7%.") and sent[1][3]:find("craft:7", 1, true) and sent[1][4] == "6311", "a new best goes out at once")
assert(R.FishName(6311) == "rec_fish_name:rec_sp_catfish,22", "the fish in our own words")
sent = {}
catch({ { 6309 } })                                  -- 17 Pound Catfish
assert(me().sp.catfish == 6311 and total("fish") == 8 and #sent == 0, "a lighter catch: counted, the best stays")
-- a copy queued before a best was sent does not fire on top of it
local queued = later[#later]
catch({ { 13914 } })                                 -- 70 Pound Mightfish
assert(me().sp.mightfish == 13914 and #sent == 2 and sent[1][4] == "6311.13914", "bests travel one per species, in a fixed order")
catch({ { 6358 } })
queued.fn()
assert(#sent == 2, "the copy that was waiting before the best went out is dropped")
later[#later].fn()
assert(#sent == 4, "the newer one still goes")
catch({ { 13907 } })                                 -- 7 Pound Lobster
assert(me().sp.lobster == 13907 and total("fish") == 11, "one best per species")

-- receiving: a guildmate
handlers.GRC("Mate", "GUILD", "x", "fish:40.herb:12.bogus:9", "6364.13915")
local m = seen("Blacktide", "Mate")
assert(m.t.fish == 40 and m.t.herb == 12 and m.t.bogus == nil and m.sp.catfish == 6364 and m.sp.mightfish == 13915,
  "a guildmate's numbers are kept; an unknown total is ignored")
handlers.GRC("Stranger", "GUILD", "x", "fish:999", "13917")
handlers.GRC("Demo", "GUILD", "x", "fish:999", "13917")
assert(not seen("Blacktide", "Stranger") and not seen("Blacktide", "Demo") and total("fish") == 11, "not from outside the roster, not my own echo")
now = now + 100
handlers.GRC("Mate", "GUILD", "x", "fish:41", "6364.13917")     -- 103 Pound Mightfish
assert(m.sp.mightfish == 13917 and m.t.fish == 41 and m.t.herb == 12, "a heavier fish replaces the best; a total left out stays")
handlers.GRC("Mate", "GUILD", "x", "fish:10", "")
assert(m.t.fish == 41 and m.sp.mightfish == 13917, "a lower total or missing bests change nothing")
now = now + 10
handlers.GRC("Mate", "GUILD", "x", "fish:900000.ore:900000", "")
assert(m.t.fish == 41 + 5 + 60 and m.t.ore == 5 + 60, "a jump beyond what play allows is held back, total by total")
-- bad fields: nothing kept, no empty entry
handlers.GRC("Other", "GUILD", "x", "fish:-5", "13917")
handlers.GRC("Other", "GUILD", "x", "fish:1.5", "13917")
handlers.GRC("Other", "GUILD", "x", "herb:3.fish:99999999", "13917")
handlers.GRC("Leaver", "GUILD", "x", "fish:abc", "13917")
handlers.GRC("Leaver", "GUILD", "x", "", "")
handlers.GRC("Leaver", "GUILD", "x", "bogus:5", "999999")
assert(not seen("Blacktide", "Other") and not seen("Blacktide", "Leaver"), "a bad total drops the whole message; nothing valid leaves no entry")
handlers.GRC("Other", "GUILD", "x", "fish:3", "999999.abc.6358.6292")
local o = seen("Blacktide", "Other")
assert(o.t.fish == 3 and o.sp.mudsnapper == 6292 and not next(o.sp, "mudsnapper"), "only known weighted fish count as a best")
-- a sender's copies are limited (six in ten minutes; three are used)
for i = 1, 8 do handlers.GRC("Other", "GUILD", "x", "fish:" .. (3 + i), "") end
assert(o.t.fish == 3 + 2, "past six copies in ten minutes, a sender is ignored")
assert(#pushed == 0, "nothing in all of this raised an alert")

-- the Company's other guild: verified members only, under our own name for the guild
bt.Comms.fromChannel, bt.Comms.fromVerified, bt.Comms.fromOwn, bt.Comms.fromGuild = "fleet", true, false, "the tide rises"
handlers.GRC("Tide", "CHANNEL", "x", "fish:100", "13880")
assert(seen("The Tide Rises", "Tide").t.fish == 100 and not seen("the tide rises", "Tide"), "the other guild's member, filed under our name for that guild")
bt.Comms.fromVerified = false
handlers.GRC("Fake", "CHANNEL", "x", "fish:100", "13880")
bt.Comms.fromVerified, bt.Comms.fromOwn = true, true
handlers.GRC("Echo", "CHANNEL", "x", "fish:100", "13880")
bt.Comms.fromOwn, bt.Comms.fromGuild = false, "Sea Wolves"
handlers.GRC("Wolf", "CHANNEL", "x", "fish:100", "13880")
assert(not seen("The Tide Rises", "Fake") and not seen("The Tide Rises", "Echo") and not bt.db.records.seen["Sea Wolves"],
  "not from an unverified sender, our own echo, or a guild outside the Company")
bt.Comms.fromChannel, bt.Comms.fromVerified, bt.Comms.fromOwn, bt.Comms.fromGuild = nil, true, true, nil

-- reading: my own counts sit beside what I heard
local guild, all = R.Totals("fish")
assert(guild == 11 + 106 + 5 and all == guild + 100, "the guild's total and the Company's")
guild, all = R.Totals("herb")
assert(guild == 3 + 12 and all == guild, "each total has its own sums")
local rows = R.List("fish")
assert(rows[1].name == "Mate" and rows[1].rank == 1 and rows[2].name == "Tide" and rows[2].own == false and rows[2].guild == "The Tide Rises"
  and rows[3].name == "Demo" and rows[3].own == true, "fish caught: most first, the other guild's members marked, me among them")
rows = R.List("ore")
assert(#rows == 2 and rows[1].name == "Mate" and rows[1].value == 65 and rows[2].name == "Demo" and rows[2].value == 3, "ore mined: its own ranking")
rows = R.List("craft")
assert(#rows == 1 and rows[1].name == "Demo" and rows[1].value == 7, "items crafted")
rows = R.List("big")
assert(rows[1].name == "Mate" and rows[1].value == 103 and rows[1].item == 13917 and rows[2].name == "Demo" and rows[2].value == 70,
  "biggest catch: each member's heaviest")
rows = R.List("species")
assert(#rows == #R.SPECIES and rows[1].species == "mudsnapper" and rows[1].name == "Other"
  and rows[2].species == "catfish" and rows[2].name == "Mate" and rows[2].value == 32
  and rows[3].species == "salmon" and rows[3].name == nil and rows[3].value == 0, "species records: one row each, empty where nobody has one")
local lb, who = R.GuildRecord("Blacktide")
assert(lb == 103 and who == "Mate", "the guild record and who holds it")
assert(R.IsTotal("herb") and not R.IsTotal("big") and not R.IsTotal("recipes"), "which views have sums")

-- recipes known: from what the Workshop already holds
bt.db.prof = {
  Mate = { [164] = { ids = { 1, 2, 3 } }, [186] = { ids = {} } },
  Demo = { [171] = { ids = { 5, 6 } }, [185] = { ids = { 7, 8, 9, 10 } } },
  Tide = { [197] = { ids = { 11 } } },
  Gone = { [197] = { ids = { 12, 13 } } },
}
rows = R.List("recipes")
assert(#rows == 3 and rows[1].name == "Demo" and rows[1].value == 6 and rows[1].own == true
  and rows[2].name == "Mate" and rows[2].value == 3 and rows[3].name == "Tide" and rows[3].guild == "The Tide Rises" and rows[3].own == false,
  "recipes known: summed across professions; someone of neither guild is left out")

-- members who left go; the other guild's go when long unheard; strangers' guilds go
bt.db.records.seen["Sea Wolves"] = { Wolf = { t = { fish = 5 }, at = now } }
bt.roster.Other = nil
R.Prune()
assert(seen("Blacktide", "Mate") and not seen("Blacktide", "Other") and seen("The Tide Rises", "Tide") and not bt.db.records.seen["Sea Wolves"],
  "pruning: a member who left, and a guild outside the Company")
now = now + 61 * 86400
R.Prune()
assert(not seen("The Tide Rises", "Tide") and seen("Blacktide", "Mate"), "pruning: the other guild's member unheard for two months")
bt.rosterCount = 0
bt.roster = {}
R.Prune()
assert(seen("Blacktide", "Mate"), "pruning: never against a roster that has not loaded")

-- while the guild's name is still loading, my catches still count
guildName, loading = nil, true
catch({ { 6358 } })
assert(total("fish") == 12, "counted before the guild is known")
guildName, loading = "Blacktide", false

-- my counts follow me when my full name becomes known
bt.me = "Demo-Realm"
assert(bt.db.records.mine.Demo and R.List("fish") and bt.db.records.mine["Demo-Realm"].t.fish == 12 and not bt.db.records.mine.Demo,
  "counts made under the short name move to the full one")
bt.me = "Demo"; bt.db.records.mine.Demo, bt.db.records.mine["Demo-Realm"] = bt.db.records.mine["Demo-Realm"], nil

-- a client without IsFishingLoot: the fishing cast stands in
IsFishingLoot = nil
cast(7620); now = now + 20; loot(6358)
assert(total("fish") == 13, "without IsFishingLoot, loot after my fishing cast is a catch")
IsFishingLoot = function() return fishing end

-- a client whose strings put the arguments in a numbered order
assert(loadfile("Records.lua"))("Blacktide", bt)
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "Recibes botin: %1$s.", "Recibes botin: %1$sx%2$d."
R = bt.Records
fishing = true; evs.LOOT_OPENED()
evs.CHAT_MSG_LOOT("CHAT_MSG_LOOT", "Recibes botin: " .. link(6358) .. "x2.")
evs.LOOT_CLOSED(); fishing = false
assert(total("fish") == 15, "numbered format arguments still make a working pattern")

cast(2657); made(2840, 40)
assert(total("craft") == 47, "a large craft counts the entire stack")
bt.roster.NewMember = {}
handlers.GRC("NewMember", "GUILD", "x", "fish:5000000.ore:12", "")
local first = seen("Blacktide", "NewMember")
assert(first.t.fish == 1000 and first.t.ore == 12, "first report is bounded per total")
now = now + 120
handlers.GRC("NewMember", "GUILD", "x", "fish:5000000", "")
assert(first.t.fish == 1120, "later reports catch up gradually")

-- nothing to tell: nothing sent
bt.db.records = nil
sent = {}
assert(R.Send() == false and #sent == 0 and #pushed == 0, "with nothing recorded, nothing is sent; and never an alert")

for _, k in ipairs(GLOBALS) do _G[k] = old[k] end
print("Guild Records OK")

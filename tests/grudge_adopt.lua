-- Grudgekeeper's saved guild orders (the real GrudgeLink.lua): shown by
-- themselves at login, fulfilled ones waiting for payment, my own moved to MY
-- Blacktide bounties (never anyone else's), and its "wanted" list.
local events, prints, saved, menus = {}, {}, {}, {}
local now = 1800000000
local B = {
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, ...) local t = { k }; for _, v in ipairs({ ... }) do t[#t + 1] = tostring(v) end; return table.concat(t, ":") end,
  On = function(e, f) events[e] = events[e] or {}; table.insert(events[e], f) end,
  After = function(_, f) f() end,
  Now = function() return now end,
  Print = function(s) prints[#prints + 1] = s end,
  Short = function(n) return n end,
  Clip = function(s, n) return s:sub(1, n) end,
  IsMe = function(n) return n == "Me Myself" end,
  GuildName = function() return "Blacktide" end,
  InGuild = function() return true end,
  me = "Me Myself",
  roster = { ["Me Myself"] = {}, ["Other Poster"] = {} },
  db = {},
  Security = { CleanName = function(s, n) return (s or ""):gsub("[%c|]", ""):sub(1, n or 40) end,
    CleanText = function(s, n) return (s or ""):gsub("[%c|]", ""):sub(1, n or 80) end },
  UI = { Menu = function(title, items) menus[#menus + 1] = { title = title, items = items } end },
}
local bounties = {}
B.Bounty = {
  ForTarget = function(t) return bounties[t] end,
  Save = function(f) saved[#saved + 1] = f; local b = { id = "b" .. #saved, target = f.target }; bounties[f.target] = b; return b end,
  Ago = function() return "1h" end,
}
local old = { C_AddOns, GrudgekeeperDB }
C_AddOns = { IsAddOnLoaded = function(n) return n == "Grudgekeeper" end }
GrudgekeeperDB = { guilds = { Blacktide = {
  orders = {
    a = { id = 1, state = "o", by = "Me Myself", n = "Spy One", c = "ROGUE", r = "Human", l = 60, reward = 50000, t = now - 86400, exp = now + 5 * 86400, note = "camped me" },
    b = { id = 2, state = "o", by = "Other Poster", n = "Spy Two", c = "MAGE", l = 50, reward = 10000, t = now - 86400, exp = now + 86400 },
    c = { id = 3, state = "p", by = "Other Poster", n = "Spy Three", l = 40, reward = 10000, t = now - 10 * 86400, exp = now - 3 * 86400, doneBy = "Me Myself", doneAt = now - 4 * 86400 },
    d = { id = 4, state = "e", by = "Me Myself", n = "Old One", reward = 10000, t = now - 30 * 86400, exp = now - 16 * 86400 },
    e = { id = 5, state = "o", by = "Me Myself", n = "Spy Two", reward = 10000, t = now - 3600, exp = now + 2 * 86400 },
  },
  wanted = { ["Ganker Prime"] = { c = "WARRIOR", l = 60, last = now - 600, victims = { a = 1, b = 1, c = 1 } } },
} } }
assert(loadfile("GrudgeLink.lua"))("Blacktide", B)
local G = B.GrudgeLink
local function test(ok, label) check(ok, "grudgekeeper: " .. label) end
local function fire(e) for _, f in ipairs(events[e] or {}) do f(e) end end

-- shown by themselves at login, and kept until turned off
fire("PLAYER_LOGIN")
test(G.Imported(), "the guild's orders show by themselves at login")
local items = G.BoardItems()
local byTarget = {}
for _, b in ipairs(items) do byTarget[b.target] = b end
test(byTarget["Spy One"] and byTarget["Spy Two"] and byTarget["Spy Three"] and not byTarget["Old One"], "open and fulfilled-unpaid orders; expired ones stay out")
test(byTarget["Spy Three"].status == "slain" and byTarget["Spy Three"].gkPaid and byTarget["Spy Three"].slainBy == "Me Myself", "a fulfilled order shows as waiting to be paid")
test(byTarget["Spy One"].status == "active" and byTarget["Spy One"].gk, "an open one: read only, from Grudgekeeper")
G.ToggleImport()
test(not G.Imported() and B.db.gkAutoImport == false, "turned off, and remembered")
fire("PLAYER_LOGIN")
test(not G.Imported(), "stays off at the next login")
G.ToggleImport()
test(G.Imported() and B.db.gkAutoImport == true, "turned back on")

-- my own orders become MY bounties; never anyone else's
local mine = G.MineToAdopt()
test(#mine == 2, "only my own open orders (not the expired one, not the other poster's)")
G.AskAdopt()
test(menus[#menus].title:find("gk_adopt_q:2", 1, true), "asks first")
menus[#menus].items[1].onClick()
test(#saved == 2, "two bounties posted")
local s1
for _, f in ipairs(saved) do if f.target == "Spy One" then s1 = f end end
test(s1 and s1.payer == "Me Myself" and s1.reward == 50000 and s1.reason == "camped me" and s1.days == 5 and s1.class == "ROGUE",
  "posted by me, paid by me, with the order's reward, reason, days and class")
test(#G.MineToAdopt() == 0, "each order moves once")
B.db.gkAdopted = {}
bounties = {}
bounties["Spy One"] = { id = "x" }
test(#G.MineToAdopt() == 1, "a target that already has a bounty is skipped")

-- Grudgekeeper's wanted list
G.ShowWanted()
test(prints[#prints - 1]:find("gk_wanted_head:1", 1, true) and prints[#prints]:find("Ganker Prime", 1, true) and prints[#prints]:find(":3:", 1, true),
  "wanted: who killed guildmates, with their victims")

C_AddOns, GrudgekeeperDB = old[1], old[2]

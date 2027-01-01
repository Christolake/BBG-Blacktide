local ADDON, BT = ...

-- ============================================================================
--  Guild Records: running totals and personal bests
--
--  No contests: nothing starts or ends. Every client counts its OWN catches,
--  gathers and crafts as they happen (so something sold later still counts),
--  tells the guild and the Company its own numbers, and keeps the highest it
--  has heard from each member.
--
--  Totals (R.TOTALS), each a count that only grows:
--    fish     known fish and shellfish from a fishing catch
--    herb / ore / skin   what I receive right after my own gathering cast,
--             by item id (R.ITEMS), so it reads the same in every language
--    lotus / crystal     Black Lotus and Arcane Crystals, the rare finds
--    craft    items I make with a profession, and enchants I cast
--  Bests:
--    the game's weighted fish ("22 Pound Catfish"), by item id (R.FISH): one
--    best per species and member
--  Read from what the Workshop already knows (no message of its own):
--    recipes  recipes known across a member's professions
--
--  How a catch is recognised (as Fishing Buddy, FarmLog, GatherLite and
--  TradeSkillMaster do): the game's own "You receive loot" / "You create"
--  line says what reached MY bags, and how many; what it came from is the
--  loot window being a fishing one, or my own gathering or recipe cast a
--  moment before. Loot another player takes is never mine.
--
--  Wire (guild channel and the Company's Fleet channel, Comms.lua):
--    GRC totals ids
--        totals  my totals as key:count joined by "." ("fish:120.herb:55")
--        ids     my heaviest fish per species: item ids joined by "."
--
--  Quiet by design: no banner, no chat line, no sound. The page shows it.
--
--  Trust: the numbers are the sender's own word. A member only speaks for
--  themselves; a total can only grow as fast as play allows; a best must be
--  one of the known fish. No prize hangs on any of it.
-- ============================================================================
local R = {}
BT.Records = R

local L = BT.L
local MAX_TOTAL = 5000000
local RATE = 0.5            -- a believable total grows at most this many a second...
local SLACK = 60            -- ... plus this many
local FIRST_TOTAL = 1000    -- initial allowance per total for a newly seen member
local SEND_GAP = 120        -- my numbers go out at most this often while I play
local KEEP = 60 * 86400     -- the other guild's members are forgotten after this long unheard
local SPECIES = { "mudsnapper", "catfish", "salmon", "redgill", "grouper", "lobster", "mightfish" }
R.SPECIES = SPECIES
local TOTALS = { "fish", "herb", "ore", "skin", "lotus", "crystal", "craft" }
R.TOTALS = TOTALS
local IS_TOTAL = {}
for _, k in ipairs(TOTALS) do IS_TOTAL[k] = true end

-- the page's views, grouped (RecordsUI.lua)
R.GROUPS = {
  { key = "fishing", views = { "fish", "big", "species" } },
  { key = "gathering", views = { "herb", "ore", "skin", "lotus", "crystal" } },
  { key = "crafting", views = { "craft", "recipes" } },
}

-- my own casts that open a catch: spell id -> source
local SOURCE = {
  [2366] = "herb", [2368] = "herb", [3570] = "herb", [11993] = "herb",
  [2575] = "ore", [2576] = "ore", [3564] = "ore", [10248] = "ore",
  [8613] = "skin", [8617] = "skin", [8618] = "skin", [10768] = "skin",
  [7620] = "fish", [7731] = "fish", [7732] = "fish", [18248] = "fish",
}
-- which totals a source may add to
local COUNTS = { herb = { herb = true, lotus = true }, ore = { ore = true, crystal = true }, skin = { skin = true } }
local GATHER_FOR = 8        -- a gathering cast explains the loot of the next few seconds
local FISH_FOR = 35         -- (clients without IsFishingLoot: a fishing cast, until the bobber is gone)
local LOOT_GRACE = 2        -- the loot line can come just after the window closes
local CRAFT_FOR = 3         -- "You create" follows the recipe's cast

-- gathered items: item id -> the totals it counts toward
local function set(key, ids, into)
  for _, id in ipairs(ids) do
    into[id] = into[id] or {}
    table.insert(into[id], key)
  end
  return into
end
R.ITEMS = {}
set("herb", { 765, 2447, 2449, 785, 2450, 2452, 3820, 2453, 3355, 3369, 3356, 3357, 3818, 3821, 3358, 3819, 4625,
  8831, 8836, 8838, 8839, 8845, 8846, 13464, 13463, 13465, 13466, 13467, 13468, 8153 }, R.ITEMS)
set("ore", { 2770, 2771, 2775, 2772, 2776, 3858, 7911, 10620, 11370 }, R.ITEMS)
set("skin", { 2934, 2318, 783, 2319, 4232, 4234, 4235, 4304, 8169, 8170, 8171, 15417, 15419, 15416, 15414, 15412,
  15415, 8165, 8154, 15408, 4461, 8167, 7286, 7392, 17012, 15423, 15422, 20381, 7428, 5784, 5785 }, R.ITEMS)
set("lotus", { 13468 }, R.ITEMS)
set("crystal", { 12363 }, R.ITEMS)

-- the game's weighted fish: item id -> { species, pounds }
R.FISH = {
  [6292] = { "mudsnapper", 10 }, [6294] = { "mudsnapper", 12 }, [6295] = { "mudsnapper", 15 },
  [6309] = { "catfish", 17 }, [6310] = { "catfish", 19 }, [6311] = { "catfish", 22 },
  [6363] = { "catfish", 26 }, [6364] = { "catfish", 32 },
  [13901] = { "salmon", 15 }, [13902] = { "salmon", 18 }, [13903] = { "salmon", 22 },
  [13904] = { "salmon", 25 }, [13905] = { "salmon", 29 }, [13906] = { "salmon", 32 },
  [13885] = { "redgill", 34 }, [13886] = { "redgill", 37 }, [13882] = { "redgill", 42 },
  [13883] = { "redgill", 45 }, [13884] = { "redgill", 49 }, [13887] = { "redgill", 52 },
  [13876] = { "grouper", 40 }, [13877] = { "grouper", 47 }, [13878] = { "grouper", 53 },
  [13879] = { "grouper", 59 }, [13880] = { "grouper", 68 },
  [13907] = { "lobster", 7 }, [13908] = { "lobster", 9 }, [13909] = { "lobster", 12 },
  [13910] = { "lobster", 15 }, [13911] = { "lobster", 19 }, [13912] = { "lobster", 21 },
  [13913] = { "lobster", 22 },
  [13914] = { "mightfish", 70 }, [13915] = { "mightfish", 85 }, [13916] = { "mightfish", 92 },
  [13917] = { "mightfish", 103 },
}
-- Ordinary catches on the level-60 client. A fishing window can also
-- contain herbs, containers and other items that are not catches.
local ordinary = {}
for _, id in ipairs({
  4603, 6289, 6291, 6303, 6308, 6317, 6358, 6359, 6361, 6362, 6522, 8365,
  8959, 13422, 13754, 13755, 13756, 13757, 13758, 13759, 13760, 13888,
  13889, 13893, 19803, 19805, 19806, 19807,
}) do ordinary[id] = true end
local FISH = R.FISH

local function pounds(id) local f = id and FISH[id]; return f and f[2] or 0 end

-- "Catfish, 22 lb": our own words, never the item's text
function R.FishName(id)
  local f = FISH[id]
  if not f then return "?" end
  return BT.Lf("rec_fish_name", L["rec_sp_" .. f[1]], f[2])
end

-- ---------------------------------------------------------------------------
--  What I hold (BT.db.records):
--    mine[character] = { t = { total = n }, sp = { species = item id } }    my own counts
--    seen[guild][member] = the same, plus at (when I last heard them)
-- ---------------------------------------------------------------------------
local function shape(e)
  if type(e.sp) ~= "table" then e.sp = {} end
  if type(e.t) ~= "table" then e.t = {} end
  return e
end
local function db()
  local d = BT.db
  if type(d.records) ~= "table" then d.records = {} end
  if type(d.records.seen) ~= "table" then d.records.seen = {} end
  if type(d.records.mine) ~= "table" then d.records.mine = {} end
  return d.records
end
local function store() return db().seen end
local function entry(guild, name, create)
  local seen = store()
  local g = seen[guild]
  if type(g) ~= "table" then
    if not create then return nil end
    g = {}
    seen[guild] = g
  end
  local e = g[name]
  if type(e) ~= "table" then
    if not create then return nil end
    e = {}
    g[name] = e
  end
  return shape(e)
end
local function count(e, key) return type(e) == "table" and type(e.t) == "table" and tonumber(e.t[key]) or 0 end

-- my own counts belong to the character, whatever guild it is in (so nothing
-- is lost while the guild's name is still loading)
local function mine(create)
  if not BT.me or not BT.db then return nil end
  local m = db().mine
  local short = BT.Short(BT.me)
  if short ~= BT.me and type(m[short]) == "table" and m[BT.me] == nil then
    m[BT.me], m[short] = m[short], nil               -- (counted before my full name was known)
  end
  if type(m[BT.me]) ~= "table" then
    if not create then return nil end
    m[BT.me] = {}
  end
  return shape(m[BT.me])
end

-- every entry I hold: fn(guild, name, entry, isMine); my own under my guild
local function each(fn)
  local mineG = BT.GuildName and BT.GuildName()
  local me = mine()
  if me then fn(mineG, BT.me, me, true) end
  for g, members in pairs(store()) do
    for name, e in pairs(type(members) == "table" and members or {}) do
      if type(e) == "table" and not (g == mineG and BT.IsMe(name)) then fn(g, name, shape(e), false) end
    end
  end
end

-- the heaviest fish of an entry: item id, pounds
local function biggest(e)
  local best, lb = nil, 0
  for _, id in pairs(e.sp) do
    local p = pounds(id)
    if p > lb then best, lb = id, p end
  end
  return best, lb
end

-- the guild's heaviest so far (one species, or any): pounds, holder
function R.GuildRecord(guild, species)
  local lb, who = 0, nil
  each(function(g, name, e)
    if g ~= guild then return end
    for sp, id in pairs(e.sp) do
      local p = pounds(id)
      if (not species or sp == species) and p > lb then lb, who = p, name end
    end
  end)
  return lb, who
end

-- Members who left my guild go; the other guild's go once unheard for long.
function R.Prune()
  if not BT.db then return end
  local seen, mineG, now = store(), BT.GuildName and BT.GuildName(), BT.Now()
  for g, members in pairs(seen) do
    if type(members) ~= "table" or (g ~= mineG and not BT.IsSisterGuild(g)) then
      if not BT.GuildLoading or not BT.GuildLoading() then seen[g] = nil end
    else
      for name, e in pairs(members) do
        local gone
        if type(e) ~= "table" then gone = true
        elseif g == mineG then gone = (BT.rosterCount or 0) > 0 and not BT.roster[name]
        else gone = now - (tonumber(e.at) or 0) > KEEP end
        if gone then members[name] = nil end
      end
    end
  end
end

-- ---------------------------------------------------------------------------
--  Sending my own numbers
-- ---------------------------------------------------------------------------
local sentAt, pending, ticket = -1e9, false, 0

local function ids(e)
  local list = {}
  for _, sp in ipairs(SPECIES) do
    if e.sp[sp] and FISH[e.sp[sp]] then list[#list + 1] = tostring(e.sp[sp]) end
  end
  return table.concat(list, ".")
end
local function totals(e)
  local list = {}
  for _, k in ipairs(TOTALS) do
    if count(e, k) > 0 then list[#list + 1] = k .. ":" .. count(e, k) end
  end
  return table.concat(list, ".")
end

function R.Send()
  local e = mine()
  if not e or not (BT.InGuild and BT.InGuild()) then return false end
  local t, list = totals(e), ids(e)
  if t == "" and list == "" then return false end
  sentAt, pending, ticket = GetTime(), false, ticket + 1     -- (a copy still waiting is no longer needed)
  BT.Comms.Broadcast("GRC", t, list)
  if BT.HasSisterGuild and BT.HasSisterGuild() and BT.Comms.Fleet then BT.Comms.Fleet("GRC", t, list) end
  return true
end

-- after a change: one copy once I have played for a while, not one per item
local function sendSoon()
  if pending then return end
  pending, ticket = true, ticket + 1
  local my = ticket
  local wait = math.max(5, SEND_GAP - (GetTime() - sentAt))
  BT.After(wait, function()
    if not pending or my ~= ticket then return end
    pending = false
    R.Send()
  end)
end

-- ---------------------------------------------------------------------------
--  My own counts
-- ---------------------------------------------------------------------------
local function quantity(n)
  n = math.floor(tonumber(n) or 1)
  if n < 1 then return 1 end
  return math.min(n, MAX_TOTAL)
end
local function add(e, key, n)
  e.t[key] = math.min(MAX_TOTAL, count(e, key) + n)
end

-- an item that just reached my bags; source: "fish", "herb", "ore" or "skin"
function R.Looted(id, n, source)
  if source == "fish" and not (ordinary[id] or FISH[id]) then return end
  local e = mine(true)
  if not e then return end
  n = quantity(n)
  local counted, best = false, false
  if source == "fish" then
    add(e, "fish", n)
    counted = true
    local f = FISH[id]
    if f and pounds(e.sp[f[1]]) < f[2] then e.sp[f[1]], best = id, true end
  else
    local may = COUNTS[source]
    for _, k in ipairs(R.ITEMS[id] or {}) do
      if may and may[k] then add(e, k, n); counted = true end
    end
  end
  if not counted then return end
  if best then R.Send() else sendSoon() end       -- (a new personal best goes out at once)
  if R.Refresh then R.Refresh() end
end

-- items I made with a profession, or an enchant I cast
function R.Crafted(n)
  local e = mine(true)
  if not e then return end
  add(e, "craft", quantity(n))
  sendSoon()
  if R.Refresh then R.Refresh() end
end

-- The game's own lines, turned into patterns once (every language; the
-- "x5" form is tried first, since the single form would swallow it).
local function pattern(s)
  if type(s) ~= "string" or s == "" then return false end
  s = s:gsub("%%%d+%$", "%%")                        -- (%1$s -> %s)
  s = s:gsub("([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
  s = s:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
  return "^" .. s .. "$"
end
local pats
local function patterns()
  if not pats then
    pats = {
      lootMany = pattern(LOOT_ITEM_SELF_MULTIPLE), loot = pattern(LOOT_ITEM_SELF),
      madeMany = pattern(LOOT_ITEM_CREATED_SELF_MULTIPLE), made = pattern(LOOT_ITEM_CREATED_SELF),
    }
  end
  return pats
end
-- the item and how many, when msg is that line
local function read(msg, many, one)
  local link, n
  if many then link, n = msg:match(many) end
  if not link and one then link, n = msg:match(one), 1 end
  local id = link and tonumber(link:match("item:(%d+)"))
  if not id then return nil end
  return id, tonumber(n) or 1
end

-- what my next loot comes from, and until when
local source, sourceUntil = nil, 0
local windowOpen, windowSeen = false, false
local craft, crafting = nil, false                   -- the recipe I just cast; a profession window is open

local function lootEvent()
  windowOpen = true
  if windowSeen then return end                      -- (LOOT_READY and LOOT_OPENED: one window)
  windowSeen = true
  if type(IsFishingLoot) == "function" then
    local ok, fishing = pcall(IsFishingLoot)
    if ok and fishing then source, sourceUntil = "fish", GetTime() + GATHER_FOR
    elseif source == "fish" then source = nil end    -- (the game says this window is not a catch)
  end
end
BT.On("LOOT_READY", lootEvent)
BT.On("LOOT_OPENED", lootEvent)
BT.On("LOOT_CLOSED", function()
  windowOpen, windowSeen = false, false
  if source then sourceUntil = math.min(sourceUntil, GetTime() + LOOT_GRACE) end
end)

BT.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spell)
  if unit ~= "player" or type(spell) ~= "number" then return end
  local s = SOURCE[spell]
  if s == "fish" then
    -- only where the game can't tell a fishing loot window apart
    if type(IsFishingLoot) ~= "function" then source, sourceUntil = "fish", GetTime() + FISH_FOR end
    return
  elseif s then
    source, sourceUntil = s, GetTime() + GATHER_FOR
    return
  end
  local rec = type(BT.db and BT.db.recipes) == "table" and BT.db.recipes[spell] or nil
  if type(rec) == "table" then
    local out = tonumber(rec.out) or 0
    if out > 0 then craft = { out = out, till = GetTime() + CRAFT_FOR }
    else R.Crafted(1) end                            -- (an enchant: nothing is created)
  end
end)

BT.On("TRADE_SKILL_SHOW", function() crafting = true end)
BT.On("TRADE_SKILL_CLOSE", function() crafting = false end)
BT.On("CRAFT_SHOW", function() crafting = true end)
BT.On("CRAFT_CLOSE", function() crafting = false end)

BT.On("CHAT_MSG_LOOT", function(_, msg)
  if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
  local p = patterns()
  local now = GetTime()
  -- something I made: the product of the recipe I just cast; with no recipe
  -- on record, anything made while a profession window is open
  local id, n = read(msg, p.madeMany, p.made)
  if id then
    local known = craft and now <= craft.till
    if (known and craft.out == id) or (not known and crafting) then R.Crafted(n) end
    craft = nil
    return
  end
  id, n = read(msg, p.lootMany, p.loot)
  if id and type(BT.Journal)=="table" and BT.Journal.Loot then BT.Journal.Loot(id,msg) end
  if not source or now > sourceUntil then return end
  if id then R.Looted(id, n, source) end
end)

local function loginSend(tries)
  if BT.GuildLoading and BT.GuildLoading() and tries < 4 then
    BT.After(20, function() loginSend(tries + 1) end)
    return
  end
  R.Prune()
  R.Send()
end
BT.On("PLAYER_LOGIN", function() BT.After(25, function() loginSend(0) end) end)

-- ---------------------------------------------------------------------------
--  Receiving: a member's own numbers
-- ---------------------------------------------------------------------------
local function speaker(sender, dist)
  if dist == "GUILD" then
    if not BT.roster[sender] or BT.IsMe(sender) then return nil end
    return BT.GuildName()
  elseif dist == "CHANNEL" then
    local C = BT.Comms
    if C.fromChannel ~= "fleet" or C.fromVerified ~= true or C.fromOwn ~= false then return nil end
    if not BT.IsSisterGuild(C.fromGuild) then return nil end
    local cfg = BT.GuildCfgByName(C.fromGuild)
    return cfg and cfg.displayName or nil                -- (our own config's name, never the wire's text)
  end
  return nil
end

BT.Comms.On("GRC", function(sender, dist, gk, tlist, list)
  local guild = speaker(sender, dist)
  if not guild then return end
  if not BT.Security.Budget("records:" .. sender, 6, 600) then return end
  -- totals: known keys only, whole numbers in range; one bad value drops the message
  local got, n = {}, 0
  for part in tostring(tlist or ""):gmatch("[^.]+") do
    n = n + 1
    if n > #TOTALS + 4 then return end
    local k, v = part:match("^(%a+):(%d+)$")
    local num = tonumber(v)
    if not num or num > MAX_TOTAL then return end
    if IS_TOTAL[k] then got[k] = num end
  end
  -- bests: known fish only
  local fish = {}
  n = 0
  for part in tostring(list or ""):gmatch("[^.]+") do
    n = n + 1
    if n > #SPECIES then break end
    local id = tonumber(part)
    if id and FISH[id] then fish[#fish + 1] = id end
  end
  if not next(got) and #fish == 0 then return end        -- (nothing to keep: no entry for it)
  local e = entry(guild, sender, true)
  local now = BT.Now()
  -- a total only grows, and only as fast as play allows since we last heard
  local room = e.at and (math.floor(math.max(0, now - e.at) * RATE) + SLACK) or FIRST_TOTAL
  for k, num in pairs(got) do
    local have = count(e, k)
    if num > have + room then num = have + room end
    if num > have then e.t[k] = num end
  end
  e.at = now
  -- one best per species, never lighter than what we hold
  for _, id in ipairs(fish) do
    local f = FISH[id]
    if pounds(e.sp[f[1]]) < f[2] then e.sp[f[1]] = id end
  end
  if R.Refresh then R.Refresh() end
end)

-- ---------------------------------------------------------------------------
--  Reading (RecordsUI.lua)
-- ---------------------------------------------------------------------------
function R.IsTotal(view) return IS_TOTAL[view] == true end

-- one total: my guild's sum, and the whole Company's
function R.Totals(key)
  local mineG, guild, all = BT.GuildName and BT.GuildName(), 0, 0
  each(function(g, _, e)
    local n = count(e, key)
    all = all + n
    if g == mineG then guild = guild + n end
  end)
  return guild, all
end

-- recipes known, from what the Workshop holds (Professions.lua): member -> count
local function recipeRows(rows, mineG)
  local P = BT.Professions
  for who, profs in pairs(type(BT.db.prof) == "table" and BT.db.prof or {}) do
    local n = 0
    for _, d in pairs(type(profs) == "table" and profs or {}) do
      if type(d) == "table" and type(d.ids) == "table" then
        for _ in pairs(d.ids) do n = n + 1 end
      end
    end
    if n > 0 and type(who) == "string" then
      local own = BT.roster[who] ~= nil or BT.IsMe(who)
      local guild = own and mineG or (P and P.CompanyGuildOf and P.CompanyGuildOf(who)) or nil
      if guild then rows[#rows + 1] = { name = who, guild = guild, own = own, value = n } end
    end
  end
end

-- view: a total's key, "big" (heaviest fish per member), "species" (the
-- record of each fish), "recipes"
function R.List(view)
  local rows = {}
  local mineG = BT.GuildName and BT.GuildName()
  if view == "species" then
    for _, sp in ipairs(SPECIES) do
      local best
      each(function(g, name, e)
        local id = e.sp[sp]
        if pounds(id) > 0 and (not best or pounds(id) > best.value) then
          best = { name = name, guild = g, own = g == mineG, value = pounds(id), item = id, species = sp }
        end
      end)
      rows[#rows + 1] = best or { species = sp, value = 0 }
    end
    return rows
  end
  if view == "recipes" then
    recipeRows(rows, mineG)
  else
    each(function(g, name, e)
      if view == "big" then
        local id, lb = biggest(e)
        if id then rows[#rows + 1] = { name = name, guild = g, own = g == mineG, value = lb, item = id } end
      elseif IS_TOTAL[view] and count(e, view) > 0 then
        rows[#rows + 1] = { name = name, guild = g, own = g == mineG, value = count(e, view) }
      end
    end)
  end
  table.sort(rows, function(a, b)
    if a.value ~= b.value then return a.value > b.value end
    return tostring(a.name) < tostring(b.name)
  end)
  for i, r in ipairs(rows) do r.rank = i end
  return rows
end

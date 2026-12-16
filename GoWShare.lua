local ADDON, BT = ...
-- ============================================================================
--  Guilds of WoW, shared with the Company by itself. Nobody has to press
--  "import": whatever a member's own GoW (and its desktop app) holds is read at
--  login and every 15 minutes, and passed on to everyone with Blacktide in both
--  guilds - so members without GoW, or whose GoW account sees less, see it too.
--
--   * Wishlists: each member's client reads THEIR OWN wishlist (the character
--     whose name and realm match, surname or not) and shares it. Only one's own:
--     the sender's name is the one thing the game vouches for.
--   * Teams: an officer whose GoW holds the guild's teams (a roster manager on
--     the website) shares them with their members. Taken only from a real
--     officer of my guild or a signed officer of the other.
--   * Musters: a member whose GoW holds the guild's events publishes the new
--     ones in Musters (Voyages.lua, V.ImportGoW): an officer's are confirmed, a
--     member's wait for an officer, as when imported by hand.
--  What arrives is kept with its date and replaced by anything newer; GoWBridge
--  uses it whenever this client's own GoW has nothing (Spoils, the planner).
--  Planning data only: never points, attendance or a Dad KP identity.
--
--  Wire (guild channel and the Company's channel, Comms.lua):
--    GWS at part total ids            my wishlist (item ids "1.2.3"), in parts
--    GWQ                              "send me your wishlists" (login)
--    GTH at teams                     (officer) a teams snapshot begins
--    GTT at id name members           (officer) one team: "Name-Realm,..." (a
--                                     team may come in several GTT)
--    GTQ                              "send me the teams" (login)
-- ============================================================================
local S = {}
BT.GoWShare = S
local L = BT.L

local PER_PART, MAX_ITEMS, MAX_PARTS = 24, 72, 3
local MAX_TEAMS, MAX_MEMBERS, KEEP = 20, 60, 30 * 86400
local EVERY = 900

local function now() return BT.Now() end
local function plain(v, max)
  return type(v) == "string" and not (issecretvalue and issecretvalue(v)) and #v > 0 and #v <= max and not v:find("[%c|%^,]") and v or nil
end
local function db()
  BT.db.gowShare = BT.db.gowShare or {}
  local d = BT.db.gowShare
  d.wishes, d.teams = d.wishes or {}, d.teams or {}
  return d
end

-- A GoW character name against one of ours: the same, or the same first name
-- when one side carries the surname Forever adds ("Lakhae" / "Lakhae Sunblight").
-- The second result says how: "exact", or "first name" (one side had the surname).
function S.SameCharacter(a, b)
  if type(a) ~= "string" or type(b) ~= "string" then return false end
  a, b = BT.Short(a):lower(), BT.Short(b):lower()
  if a == b then return true, "exact" end
  local fa, fb = a:match("^(%S+)"), b:match("^(%S+)")
  if fa == fb and (not a:find(" ", 1, true) or not b:find(" ", 1, true)) then return true, "first name" end
  return false
end

-- ---------------------------------------------------------------------------
--  My own wishlist, from my GoW (only the items still wanted)
-- ---------------------------------------------------------------------------
function S.MyItems()
  local g = rawget(_G, "GuildsOfWow")
  local state = type(g) == "table" and type(g.Wishlists) == "table" and g.Wishlists.state
  if type(state) ~= "table" then return nil end
  local me = BT.me or (UnitName and UnitName("player"))
  local items, seen = {}, {}
  S.lastMatch = { me = me, from = {} }
  local function found(where, name, how)
    local key = where .. ":" .. tostring(name)
    if not S.lastMatch.from[key] then S.lastMatch.from[key] = { where = where, name = name, how = how } end
  end
  local function add(item)
    local id = type(item) == "table" and tonumber(item.itemId)
    if id and id >= 1 and id <= 99999999 and id % 1 == 0 and not item.isObtained and not seen[id] and #items < MAX_ITEMS then
      seen[id] = true
      items[#items + 1] = id
    end
  end
  for _, item in ipairs(type(state.allItems) == "table" and state.allItems or {}) do
    local ok, how = S.SameCharacter(item.characterName, me)
    if ok then add(item); found("personal", item.characterName, how) end
  end
  local data = state.guildWishlistData
  if type(data) == "table" and data.guild == BT.GuildName() then
    for _, entry in ipairs(type(data.wishlists) == "table" and data.wishlists or {}) do
      local ok, how
      if type(entry) == "table" then ok, how = S.SameCharacter(entry.name, me) end
      if ok then
        for _, item in ipairs(type(entry.wishlist) == "table" and entry.wishlist or {}) do add(item) end
        found("guild", entry.name, how)
      end
    end
  end
  table.sort(items)
  return items
end

local function shout(kind, ...)
  BT.Comms.Broadcast(kind, ...)
  if BT.HasSisterGuild and BT.HasSisterGuild() and BT.Comms.Fleet then BT.Comms.Fleet(kind, ...) end
end
local lastSent
function S.ShareMine(force)
  if not BT.InGuild() then return false end
  local items = S.MyItems()
  if not items then return false end
  local mine = db().wishes[(BT.me or "?"):lower()]
  -- an emptied list goes out too (it replaces the old one), but never a first empty one
  if #items == 0 and not (lastSent and lastSent ~= "") and not (mine and mine.items and #mine.items > 0) then return false end
  local key = table.concat(items, ".")
  if key == lastSent and not force then return false end
  lastSent = key
  local at = now()
  local total = math.max(1, math.min(MAX_PARTS, math.ceil(#items / PER_PART)))
  for part = 1, total do
    local slice = {}
    for i = (part - 1) * PER_PART + 1, math.min(#items, part * PER_PART) do slice[#slice + 1] = items[i] end
    shout("GWS", tostring(at), tostring(part), tostring(total), table.concat(slice, "."))
  end
  db().wishes[(BT.me or "?"):lower()] = { name = BT.me, items = items, at = at }
  return true
end

-- ---------------------------------------------------------------------------
--  Teams, from an officer whose GoW holds them
-- ---------------------------------------------------------------------------
local function liveTeams()
  local B = BT.GoWBridge
  if not B or not B.LiveTeams then return nil end
  local teams, status = B.LiveTeams()
  if status ~= "ok" then return nil end
  local out = {}
  for i, t in ipairs(teams) do
    if i > MAX_TEAMS then break end
    local members = B.LiveMembers(t.id)
    if type(members) == "table" then
      local names = {}
      for j, m in ipairs(members) do if j <= MAX_MEMBERS then names[#names + 1] = m.name .. "-" .. m.realm end end
      out[#out + 1] = { id = t.id, name = t.name, members = names }
    end
  end
  return #out > 0 and out or nil
end
local lastTeams
local function leads()
  return BT.RealOfficerSelf() or (BT.RaidTeams and BT.RaidTeams.IsIronLord and BT.RaidTeams.IsIronLord()) or false
end
function S.ShareTeams(force)
  if not leads() then return false end
  local teams = liveTeams()
  if not teams then return false end
  local parts = {}
  for _, t in ipairs(teams) do parts[#parts + 1] = t.id .. ":" .. table.concat(t.members, ",") end
  local key = table.concat(parts, "|")
  if key == lastTeams and not force then return false end
  lastTeams = key
  local at = now()
  shout("GTH", tostring(at), tostring(#teams))
  for _, t in ipairs(teams) do
    -- names in chunks that keep each message short
    local chunk, size = {}, 0
    local function flush()
      shout("GTT", tostring(at), t.id, t.name, table.concat(chunk, ","))
      chunk, size = {}, 0
    end
    for _, n in ipairs(t.members) do
      if size + #n + 1 > 150 then flush() end
      chunk[#chunk + 1] = n; size = size + #n + 1
    end
    flush()
  end
  db().teams = { at = at, by = BT.me, guild = BT.GuildName(), list = teams }
  return true
end

-- what GoWBridge serves when this client's own GoW holds nothing
function S.Teams()
  local t = db().teams
  if not t.list or now() - (t.at or 0) > KEEP then return nil end
  return t.list, t.at, t.by
end
function S.Wishes(name)
  for key, w in pairs(db().wishes) do
    if now() - (w.at or 0) <= KEEP and S.SameCharacter(w.name or key, name) then return w.items, w.at end
  end
end
function S.AllWishes()
  local out = {}
  for _, w in pairs(db().wishes) do if now() - (w.at or 0) <= KEEP then out[#out + 1] = w end end
  return out
end

-- ---------------------------------------------------------------------------
--  Receiving
-- ---------------------------------------------------------------------------
local function fromCompany(sender, dist)
  if BT.IsMe(sender) then return nil end
  if dist == "GUILD" then return BT.roster[sender] and BT.GuildName() or nil end
  if dist ~= "CHANNEL" then return nil end
  local C = BT.Comms
  if C.fromChannel ~= "fleet" or C.fromVerified ~= true or C.fromOwn ~= false then return nil end
  return BT.IsSisterGuild and BT.IsSisterGuild(C.fromGuild) and C.fromGuild or nil
end
local function officerOf(sender, dist)
  local g = fromCompany(sender, dist)
  if not g then return nil end
  if dist == "GUILD" then
    -- an officer, or an Iron Lord (the guild rank, or a team's leader in Config)
    local r = BT.roster and (BT.roster[sender] or BT.roster[BT.Short and BT.Short(sender) or sender])
    local rank = r and type(r.rank) == "string" and r.rank:lower()
    local leader = false
    for _, t in ipairs(BT.Config and BT.Config.spoilsTeams or {}) do
      if t.leader and S.SameCharacter(t.leader, sender) then leader = true end
    end
    return (BT.IsOfficerName(sender) or rank == "iron lord" or leader) and g or nil
  end
  return BT.Officers and BT.Officers.CompanyOfficerGuild and BT.Officers.CompanyOfficerGuild(sender) and g or nil
end

local parts = {}
BT.Comms.On("GWS", function(sender, dist, gk, at, part, total, ids)
  if not fromCompany(sender, dist) or not BT.Security.Budget("gws:" .. sender, 12, 300) then return end
  at, part, total = tonumber(at), tonumber(part), tonumber(total)
  if not at or at > now() + 300 or not part or not total or total < 1 or total > MAX_PARTS or part < 1 or part > total then return end
  local p = parts[sender]
  if not p or p.at ~= at then p = { at = at, got = {}, n = 0 }; parts[sender] = p end
  if p.got[part] then return end
  local list = {}
  for id in (ids or ""):gmatch("%d+") do
    id = tonumber(id)
    if id and id >= 1 and id <= 99999999 and #list < PER_PART then list[#list + 1] = id end
  end
  p.got[part], p.n = list, p.n + 1
  if p.n < total then return end
  local items = {}
  for i = 1, total do for _, id in ipairs(p.got[i] or {}) do if #items < MAX_ITEMS then items[#items + 1] = id end end end
  parts[sender] = nil
  local key = sender:lower()
  local old = db().wishes[key]
  if old and (old.at or 0) >= at then return end
  db().wishes[key] = { name = sender, items = items, at = at }
end)

BT.Comms.On("GWQ", function(sender, dist)
  if not fromCompany(sender, dist) or not BT.Security.Budget("gwq", 2, 300) then return end
  BT.After(2 + math.random() * 10, function() S.ShareMine(true) end)
end)
BT.Comms.On("GTQ", function(sender, dist)
  if not fromCompany(sender, dist) or not BT.Security.Budget("gtq", 2, 300) then return end
  BT.After(2 + math.random() * 6, function() S.ShareTeams(true) end)
end)

local incoming
BT.Comms.On("GTH", function(sender, dist, gk, at, count)
  local g = officerOf(sender, dist)
  if not g or not BT.Security.Budget("gth:" .. sender, 4, 300) then return end
  at, count = tonumber(at), tonumber(count)
  if not at or at > now() + 300 or not count or count < 1 or count > MAX_TEAMS then return end
  local have = db().teams
  if have.guild == g and (have.at or 0) >= at then return end
  incoming = { at = at, by = sender, guild = g, list = {}, byId = {} }
end)
BT.Comms.On("GTT", function(sender, dist, gk, at, id, name, members)
  local g = officerOf(sender, dist)
  local p = incoming
  if not g or not p or p.by ~= sender or tonumber(at) ~= p.at then return end
  id, name = plain(id, 40), plain(name, 80)
  if not id or not id:match("^[%w_-]+$") or not name then return end
  local t = p.byId[id]
  if not t then
    if #p.list >= MAX_TEAMS then return end
    t = { id = id, name = name, members = {} }
    p.byId[id] = t
    p.list[#p.list + 1] = t
  end
  for n in (members or ""):gmatch("[^,]+") do
    if #t.members < MAX_MEMBERS and plain(n, 141) and n:match("^[^%-]+%-.+$") then t.members[#t.members + 1] = n end
  end
  -- (kept as it arrives: a lost part leaves a shorter team, never a wrong one)
  if g == BT.GuildName() then db().teams = { at = p.at, by = p.by, guild = g, list = p.list } end
end)

-- ---------------------------------------------------------------------------
--  /bt gow: what this client has from Guilds of WoW, under which name, and
--  what came from the others (for checking names in the future)
-- ---------------------------------------------------------------------------
local function line(text) BT.Print(text) end
local function ago(t) return t and date("%d/%m %H:%M", t) or "?" end
function S.Diagnose()
  local gold, dim, red = "|cffb89a62", "|cff978f9a", "|cffd8423f"
  line(gold .. L.gs_diag_title .. "|r")
  -- my names, as each side sees them
  local unitName = UnitName and UnitName("player") or "?"
  local realm = GetNormalizedRealmName and GetNormalizedRealmName() or "?"
  local r = BT.roster and BT.roster[BT.me or ""]
  line(BT.Lf("gs_diag_names", tostring(BT.me), tostring(unitName), tostring(r and r.full or "?"), tostring(realm)))
  -- what my GoW holds
  local g = rawget(_G, "GuildsOfWow")
  local state = type(g) == "table" and type(g.Wishlists) == "table" and g.Wishlists.state
  if type(state) ~= "table" then
    line(red .. L.gs_diag_nogow .. "|r")
  else
    local chars, guildChars = {}, {}
    for _, item in ipairs(type(state.allItems) == "table" and state.allItems or {}) do
      local k = tostring(item.characterName) .. "-" .. tostring(item.characterRealmNormalized)
      chars[k] = (chars[k] or 0) + 1
    end
    local data = state.guildWishlistData
    for _, entry in ipairs(type(data) == "table" and type(data.wishlists) == "table" and data.wishlists or {}) do
      if type(entry) == "table" then guildChars[#guildChars + 1] = tostring(entry.name) .. "-" .. tostring(entry.realmNameNormalized) end
    end
    local list = {}
    for k, n in pairs(chars) do list[#list + 1] = k .. " (" .. n .. ")" end
    table.sort(list)
    line(BT.Lf("gs_diag_personal", #list > 0 and table.concat(list, ", ") or dim .. "-|r"))
    line(BT.Lf("gs_diag_guild", type(data) == "table" and tostring(data.guild) or dim .. "-|r", #guildChars))
    local items = S.MyItems() or {}
    local how = {}
    for _, f in pairs(S.lastMatch and S.lastMatch.from or {}) do
      how[#how + 1] = BT.Lf("gs_diag_match", f.name, f.where == "guild" and L.gs_diag_where_guild or L.gs_diag_where_personal,
        f.how == "exact" and L.gs_diag_how_exact or L.gs_diag_how_first)
    end
    if #how == 0 then line(red .. BT.Lf("gs_diag_nomatch", tostring(BT.me)) .. "|r")
    else for _, h in ipairs(how) do line(h) end end
    line(BT.Lf("gs_diag_items", #items, lastSent and L.gs_diag_sent or L.gs_diag_notsent))
  end
  -- teams and events from my own GoW
  local live, status
  if BT.GoWBridge and BT.GoWBridge.LiveTeams then live, status = BT.GoWBridge.LiveTeams() end
  line(BT.Lf("gs_diag_teams_live", live and #live or 0, tostring(status)))
  local V = BT.Voyages
  line(BT.Lf("gs_diag_events", V and V.HasGoW and V.HasGoW() and L.yes or L.no))
  -- what came from the others
  local shared = S.AllWishes()
  table.sort(shared, function(a, b) return (a.at or 0) > (b.at or 0) end)
  line(BT.Lf("gs_diag_shared", #shared))
  for i, w in ipairs(shared) do
    if i > 12 then line(dim .. "  ..." .. "|r") break end
    line(BT.Lf("gs_diag_shared_line", tostring(w.name), #(w.items or {}), ago(w.at)))
  end
  local teams, at, by = S.Teams()
  if teams then
    line(BT.Lf("gs_diag_teams_shared", #teams, tostring(by), ago(at)))
    for _, t in ipairs(teams) do line("  " .. t.name .. ": " .. table.concat(t.members, ", ")) end
  else
    line(dim .. L.gs_diag_noteams .. "|r")
  end
end

-- ---------------------------------------------------------------------------
--  By itself: at login, then every 15 minutes
-- ---------------------------------------------------------------------------
function S.Tick()
  if not BT.db or not BT.InGuild() then return end
  S.ShareMine()
  S.ShareTeams()
  local V = BT.Voyages
  if V and V.On and V.On() and V.HasGoW and V.HasGoW() and V.ImportGoW then
    local n = V.ImportGoW(false, true)
    if (n or 0) > 0 then BT.Print(BT.Lf("gs_events", n)) end
  end
end
BT.On("PLAYER_LOGIN", function()
  BT.After(60, function()
    if not BT.db or not BT.InGuild() then return end
    shout("GWQ")
    if not S.Teams() then shout("GTQ") end
    S.Tick()
  end)
end)
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(EVERY, function() pcall(S.Tick) end) end
-- something looted: GoW marks a wished item obtained, so the list may be shorter now
local lootCheck
BT.On("CHAT_MSG_LOOT", function()
  if lootCheck or not BT.db then return end
  lootCheck = true
  BT.After(8, function() lootCheck = nil; pcall(S.ShareMine) end)
end)

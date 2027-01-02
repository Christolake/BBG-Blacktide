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
-- A member's own shared list, or the pasted import's (read where it is kept,
-- so it ends with the import: eight days, this guild) - whichever is newer.
local function sharedWishes(name)
  if type(name) ~= "string" then return nil end
  local wishes = db().wishes
  local w = wishes[BT.Short(name):lower()]          -- (the usual case: no walk of the whole table)
  if w and now() - (w.at or 0) <= KEEP then return w end
  for key, other in pairs(wishes) do
    if now() - (other.at or 0) <= KEEP and S.SameCharacter(other.name or key, name) then return other end
  end
end
function S.Wishes(name)
  local w = sharedWishes(name)
  local items, at = nil, nil
  if S.ImportedItems then items, at = S.ImportedItems(name) end
  if items and (not w or (w.at or 0) < at) then return items, at, true end
  if w then return w.items, w.at end
end
function S.AllWishes()
  local out, have = {}, {}
  for key, w in pairs(db().wishes) do
    if now() - (w.at or 0) <= KEEP then out[#out + 1] = w; have[key] = #out end
  end
  local i = S.Imported and S.Imported()
  for key, entry in pairs(i and i.list or {}) do
    local at = have[key]
    local row = { name = entry.name, items = entry.items, at = i.at, imported = true }
    if not at then out[#out + 1] = row
    elseif (out[at].at or 0) < i.at then out[at] = row end
  end
  return out
end

-- ---------------------------------------------------------------------------
--  The guild's wishlists, pasted by an officer or an Iron Lord (Spoils of War >
--  Administration). For the weeks nobody's GoW desktop app wrote them into the
--  game: tools/gow_wishlist.py turns the Guilds of WoW website's wishlist JSON
--  into one line,
--    BTWISH1;<unix time>;<characters>;<items>;Name:1.2.3;Other Name:4.5
--  (only items still wanted). Kept on this client alone, never sent: whoever
--  runs a raid pastes it themselves. Only characters on my guild's roster are
--  taken. A member's own newer list (GWS) still replaces theirs in what the
--  planner shows; the import itself is kept whole for the raid session.
-- ---------------------------------------------------------------------------
local IMPORT_TEXT, IMPORT_CHARS, IMPORT_AGE = 60000, 300, 8 * 86400
S.ImportMaxLetters = IMPORT_TEXT
function S.IsImportText(text)
  return type(text) == "string" and text:match("^%s*BTWISH1;") ~= nil
end
-- text -> { at =, list = { { name =, items = {} }, ... } }, or nil and why
function S.ParseImport(text)
  if type(text) ~= "string" or #text > IMPORT_TEXT then return nil, "size" end
  text = text:match("^%s*(.-)%s*$")
  local at, chars, total, body = text:match("^BTWISH1;(%d+);(%d+);(%d+);(.+)$")
  if not at or #at > 12 or #chars > 4 or #total > 6 then return nil, "format" end
  at, chars, total = tonumber(at), tonumber(chars), tonumber(total)
  if chars < 1 or chars > IMPORT_CHARS then return nil, "format" end
  local list, seen, count = {}, {}, 0
  for entry in (body .. ";"):gmatch("([^;]*);") do
    local name, ids = entry:match("^([^:]+):([%d%.]*)$")
    name = name and plain(name, 60)
    if not name or name:find("-", 1, true) or name:match("^%s") or name:match("%s$") or seen[name:lower()]
      or #list >= IMPORT_CHARS or ids:find("..", 1, true) or ids:match("^%.") or ids:match("%.$") then return nil, "format" end
    seen[name:lower()] = true
    local items, have = {}, {}
    for id in ids:gmatch("%d+") do
      local n = #id <= 8 and tonumber(id)
      if not n or n < 1 or have[n] or #items >= MAX_ITEMS then return nil, "format" end
      have[n] = true
      items[#items + 1] = n
    end
    count = count + #items
    list[#list + 1] = { name = name, items = items }
  end
  -- the counts in the head catch a paste that was cut short
  if #list ~= chars or count ~= total then return nil, "cut" end
  return { at = at, list = list }
end
-- an imported name against my guild's roster: the same name, or the one
-- member it can only be when a side lacks Forever's surname
local function rosterKeys()
  local exact, first = {}, {}
  for key in pairs(BT.roster or {}) do
    if type(key) == "string" then
      local short = BT.Short(key):lower()
      exact[short] = key
      local f = short:match("^(%S+)")
      if f then first[f] = first[f] or {}; first[f][#first[f] + 1] = key end
    end
  end
  return exact, first
end
local function rosterKey(name, exact, first)
  local short = name:lower()
  if exact[short] then return exact[short] end
  local found
  for _, key in ipairs(first[short:match("^(%S+)") or ""] or {}) do
    if S.SameCharacter(name, key) then
      if found then return nil end
      found = key
    end
  end
  return found
end
local function mayImport()
  return (BT.RaidTeams and BT.RaidTeams.CanAdminister and BT.RaidTeams.CanAdminister()) or BT.RealOfficerSelf() == true
end
-- ok, { chars =, items =, unknown = { names not on the roster }, at = }  /  false, why
function S.Import(text)
  if not BT.InGuild() or not mayImport() then return false, "rank" end
  local parsed, why = S.ParseImport(text)
  if not parsed then return false, why end
  if parsed.at > now() + 300 then return false, "future" end
  if now() - parsed.at > IMPORT_AGE then return false, "old" end
  local d = db()
  local guild = BT.GuildName()
  if d.import and d.import.guild == guild and d.import.scope==(BT.Identity and BT.Identity()) and (d.import.at or 0) > parsed.at then return false, "older" end
  local exact, first = rosterKeys()
  local list, unknown, taken, n, items = {}, {}, {}, 0, 0
  for _, entry in ipairs(parsed.list) do
    local key = rosterKey(entry.name, exact, first)
    if not key or taken[key] then
      unknown[#unknown + 1] = entry.name
    else
      taken[key] = true
      list[key:lower()] = { name = key, items = entry.items }
      n, items = n + 1, items + #entry.items
    end
  end
  table.sort(unknown)
  if n == 0 then return false, "roster", unknown end
  -- Kept apart from what members shared (never copied into it): the planner and
  -- the rosters read it through S.Wishes, where a member's own newer list wins,
  -- and it is gone from every view when it expires.
  d.import = { scope=BT.Identity and BT.Identity(), at = parsed.at, by = BT.me, guild = guild, chars = n, items = items, list = list }
  return true, { chars = n, items = items, unknown = unknown, at = parsed.at }
end
-- the import this client holds for my guild, while it is at most eight days old
function S.Imported()
  local i = db().import
  if type(i) ~= "table" or type(i.list) ~= "table" or i.guild ~= BT.GuildName() or i.scope~=(BT.Identity and BT.Identity()) then return nil end
  if now() - (i.at or 0) > IMPORT_AGE or (i.at or 0) > now() + 300 then return nil end
  return i
end
-- one character's items in it (a list), or nil when they are not in the import
function S.ImportedItems(name)
  local i = S.Imported()
  if not i or type(name) ~= "string" then return nil end
  local exactHit = i.list[BT.Short(name):lower()]
  if exactHit then return exactHit.items, i.at end
  local found
  for _, entry in pairs(i.list) do
    if S.SameCharacter(entry.name, name) then
      if found then return nil end
      found = entry
    end
  end
  if found then return found.items, i.at end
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
    -- an officer, or a team's leader (in Config, or confirmed by an officer)
    local leader = false
    for _, t in ipairs(BT.Config and BT.Config.spoilsTeams or {}) do
      if t.leader and S.SameCharacter(t.leader, sender) then leader = true end
    end
    -- a team's leader an officer confirmed (while their rank allows it)
    if BT.RaidTeams and BT.RaidTeams.LeadsAny and BT.RaidTeams.LeadsAny(sender) then leader = true end
    return (BT.IsOfficerName(sender) or leader) and g or nil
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
  local imp = S.Imported()
  line(imp and BT.Lf("gs_import_have", imp.chars or 0, imp.items or 0, ago(imp.at), tostring(imp.by)) or dim .. L.gs_import_none .. "|r")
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

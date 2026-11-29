local ADDON, BT = ...

-- ============================================================================
--  Bounty: data, sync between members and detection.
--  (The board, the scrolls and the form live in Roleplay.lua.)
--
--  * A member posts a bounty on a player: name, race, class, level, guild,
--    guild rank, reason, reward (gold), who pays (the poster, the guild bank
--    or someone else), how long it stands (days or until slain), last seen.
--  * When a guild member lands the killing blow on a wanted player
--    (combat log PARTY_KILL), the bounty is claimed and the whole guild sees
--    the "BOUNTY CLAIMED" banner. Posters and officers can also mark a bounty
--    as slain by hand when the kill was not detected.
--  * Every member that sees a wanted player (target, mouseover, nameplate or
--    combat log) updates "last seen" for everybody.
--  * Auto bounty: when the same player kills you N times (Settings), a popup
--    offers to post a bounty on them.
--
--  Wire messages (see Comms.lua):
--    B1  id rev target race class level sex guild rank by posted expires reward payer from
--    B2  id rev reason
--    B3  id status slainBy slainAt slainZone seen seenAt seenBy
--    BN  id                 new bounty posted (banner)
--    BK  id killer zone     bounty claimed (banner)
--    BQ                     "send me the board" (login)
--    BZ                     "I am answering the BQ" (the others stay quiet)
-- ============================================================================
local L = BT.L
local B = {}
BT.Bounty = B

B.RACES = { "Human", "Dwarf", "NightElf", "Gnome", "Orc", "Scourge", "Tauren", "Troll" }
B.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
B.DURATIONS = { 0, 1, 3, 7, 14, 30 }    -- days; 0 = until slain
B.GUILDBANK = "@guildbank"
B.SKULL = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"
B.RACE_ID = { Human = 1, Orc = 2, Dwarf = 3, NightElf = 4, Scourge = 5, Tauren = 6, Gnome = 7, Troll = 8 }

local STATUS_RANK = { active = 1, slain = 3, removed = 3 }
local GOLD_NAME = "|cffffb21a"
local DAY = 86400

local function cfg() return BT.Config.bounty end

-- Text that came from another player: no escape sequences (links, textures, colors).
local function clean(s, max)
  s = tostring(s or ""):gsub("|", "/")
  if max then s = BT.Clip(s, max) end
  return s
end

local function zoneText()
  local z = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
  local sub = GetSubZoneText and GetSubZoneText() or ""
  if sub ~= "" and sub ~= z then return z .. " - " .. sub end
  return z
end
B.ZoneText = zoneText

-- ---------------------------------------------------------------------------
--  Display helpers (shared with the UI)
-- ---------------------------------------------------------------------------
function B.Money(copper)
  copper = tonumber(copper) or 0
  if copper <= 0 then return L.bounty_no_reward end
  if GetCoinTextureString then
    local ok, s = pcall(GetCoinTextureString, copper)
    if ok and s then return s end
  end
  local g, s = math.floor(copper / 10000), math.floor(copper / 100) % 100
  if s > 0 then return g .. "g " .. s .. "s" end
  return g .. "g"
end

function B.PayerText(b)
  if b.payer == B.GUILDBANK then return L.payer_guildbank end
  if not b.payer or b.payer == "" then return b.by or "?" end
  return b.payer
end

function B.RaceName(raceFile, sex)
  if not raceFile or raceFile == "" then return L.unknown end
  local key = "race_" .. raceFile
  local v = L[key]
  if v == key then return raceFile end
  return v
end

function B.ClassName(classFile)
  if not classFile or classFile == "" then return L.unknown end
  return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classFile]) or classFile
end

function B.Date(t)
  t = tonumber(t)
  if not t or t <= 0 then return "?" end
  return date("%Y-%m-%d", t)
end

function B.Ago(t)
  t = tonumber(t)
  if not t or t <= 0 then return "" end
  local d = math.max(0, BT.Now() - t)
  if d < 3600 then return BT.Lf("ago_min", math.max(1, math.floor(d / 60))) end
  if d < DAY then return BT.Lf("ago_hours", math.floor(d / 3600)) end
  return BT.Lf("ago_days", math.floor(d / DAY))
end

-- ---------------------------------------------------------------------------
--  State
-- ---------------------------------------------------------------------------
local function db() return BT.db.bounties end

function B.Get(id) return id and db()[id] end

-- "active", "expired", "slain" or "removed"
function B.State(b)
  if b.status == "slain" or b.status == "removed" then return b.status end
  if (b.expires or 0) > 0 and BT.Now() > b.expires then return "expired" end
  return "active"
end

function B.IsActive(b) return B.State(b) == "active" end

-- Bounties of allied guilds can only be changed by their poster.
function B.CanManage(b)
  if b == nil then return false end
  if b.from then return b.by == BT.me end
  return b.by == BT.me or BT.IsOfficerSelf()
end

-- "Grimgor Bloodfang" if known, else the character name.
function B.Display(b)
  if b.full and b.full ~= "" then return b.full end
  return BT.RPName(b.target) or b.target or "?"
end

-- Active bounty on that player, if any.
local wanted = {}   -- short name -> id (active only), rebuilt by B.Reindex
function B.Reindex()
  wanted, B.byFirst = {}, {}
  for id, b in pairs(db()) do
    if B.IsActive(b) and b.target then
      wanted[b.target] = id
      -- first name only (some game events may give just that): only if unique
      local first = b.target:match("^(%S+)")
      if first and first ~= b.target then B.byFirst[first] = (B.byFirst[first] == nil) and id or false end
    end
  end
  B.wantedCount = 0
  for _ in pairs(wanted) do B.wantedCount = B.wantedCount + 1 end
end

function B.ForTarget(name)
  if not name then return nil end
  local id = wanted[name] or wanted[BT.Short(name)]
  if not id and not name:find(" ", 1, true) then id = B.byFirst[BT.Short(name)] or nil end
  local b = id and db()[id]
  if b and B.IsActive(b) then return b end
  return nil
end

-- filter: "active", "closed" or "all"
function B.List(filter)
  local out = {}
  for _, b in pairs(db()) do
    local st = B.State(b)
    if b.target and st ~= "removed" then
      if filter == "all" or (filter == "active" and st == "active") or (filter == "closed" and st ~= "active") then
        out[#out + 1] = b
      end
    end
  end
  table.sort(out, function(a, c)
    local aa, ca = B.IsActive(a), B.IsActive(c)
    if aa ~= ca then return aa end
    if (a.reward or 0) ~= (c.reward or 0) and aa then return (a.reward or 0) > (c.reward or 0) end
    return (a.posted or 0) > (c.posted or 0)
  end)
  return out
end

-- Best bounty hunters (claimed bounties still on the board).
function B.Hunters()
  local n = {}
  for _, b in pairs(db()) do
    if b.status == "slain" and b.slainBy and b.slainBy ~= "" then n[b.slainBy] = (n[b.slainBy] or 0) + 1 end
  end
  local out = {}
  for who, c in pairs(n) do out[#out + 1] = { name = who, n = c } end
  table.sort(out, function(a, c) if a.n ~= c.n then return a.n > c.n end return a.name < c.name end)
  return out
end

local listeners = {}
function B.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed()
  B.Reindex()
  for _, fn in ipairs(listeners) do
    local ok, err = pcall(fn)
    if not ok then BT.Err("bounty refresh", err) end
  end
end
B.Changed = changed

local function prune()
  local keep = (cfg().keepClosedDays or 30) * DAY
  local now = BT.Now()
  for id, b in pairs(db()) do
    if not b.target then
      -- half-received record (its main part never arrived)
      if now - (b.created or 0) > DAY then db()[id] = nil end
    elseif B.State(b) ~= "active" then
      local last = math.max(b.slainAt or 0, b.expires or 0, b.r1 or 0, b.posted or 0)
      if now - last > keep then db()[id] = nil end
    end
  end
  for name, d in pairs(BT.db.deathsBy) do
    if now - (d.last or 0) > 30 * DAY then BT.db.deathsBy[name] = nil end
  end
end

-- ---------------------------------------------------------------------------
--  Who is who: live units and a small cache of players seen recently
-- ---------------------------------------------------------------------------
local function unitName(unit) return BT.UnitFullName(unit) end

-- Returns a unit token for that player if the client can see them right now.
function B.FindUnit(name)
  if not name or name == "" then return nil end
  local function match(u)
    return UnitExists(u) and UnitIsPlayer(u) and unitName(u) == name
  end
  for _, u in ipairs({ "target", "mouseover", "focus", "targettarget" }) do
    if match(u) then return u end
  end
  for i = 1, 40 do
    local u = "nameplate" .. i
    if match(u) then return u end
  end
  for i = 1, 4 do if match("party" .. i) then return "party" .. i end end
  for i = 1, 40 do if match("raid" .. i) then return "raid" .. i end end
  return nil
end

local function infoFromUnit(unit)
  local _, raceFile = UnitRace(unit)
  local _, classFile = UnitClass(unit)
  local guild, rank = nil, nil
  if GetGuildInfo then guild, rank = GetGuildInfo(unit) end
  return {
    race = raceFile, class = classFile, level = UnitLevel(unit), sex = UnitSex(unit),
    guild = guild or "", rank = rank or "", t = BT.Now(), zone = zoneText(),
  }
end

local function rememberInfo(name, info)
  if not name or name == "?" or BT.IsMe(name) then return end
  local seen = BT.db.seen
  local old = seen[name] or {}
  for k, v in pairs(info) do
    if v ~= nil and v ~= "" then old[k] = v end
  end
  seen[name] = old
end

local seenCount = 0
local function capSeen()
  seenCount = seenCount + 1
  if seenCount < 50 then return end
  seenCount = 0
  local all = {}
  for name, d in pairs(BT.db.seen) do all[#all + 1] = { name = name, t = d.t or 0 } end
  if #all <= 500 then return end
  table.sort(all, function(a, c) return a.t < c.t end)
  for i = 1, #all - 400 do BT.db.seen[all[i].name] = nil end
end

local function rememberGUID(name, guid)
  if not guid or not GetPlayerInfoByGUID then return end
  local ok, _, classFile, _, raceFile, sex = pcall(GetPlayerInfoByGUID, guid)
  if ok and classFile then
    rememberInfo(name, { class = classFile, race = raceFile, sex = sex, t = BT.Now() })
  end
end

-- Everything known about a player: live unit first, then the cache.
function B.Lookup(name)
  name = BT.Short(BT.Trim(name))
  if name == "?" then return nil end
  local unit = B.FindUnit(name)
  if unit then
    local info = infoFromUnit(unit)
    rememberInfo(name, info)
    info.unit = unit
    return info
  end
  local s = BT.db.seen[name]
  if s then
    local c = {}
    for k, v in pairs(s) do c[k] = v end
    return c
  end
  return nil
end

-- ---------------------------------------------------------------------------
--  Sending
-- ---------------------------------------------------------------------------
-- Guild always; the BBG Community too unless the bounty is guild-only.
-- A bounty of an allied guild (b.from) is only theirs to share: we only pass
-- on sightings, likenesses and kills about it (they never create a bounty).
-- commOnly: answering an allied guild's sync request (community only).
local commOnly = false
local RELAY_KINDS = { B3 = true, B5 = true, BK = true, BV = true }
local function out(b, kind, ...)
  if not commOnly then BT.Comms.Broadcast(kind, ...) end
  if b.share ~= false and (not b.from or RELAY_KINDS[kind]) then BT.Comms.Community(kind, ...) end
end

-- the last field (origin guild) only matters inside the guild: on the
-- community channel the origin is the sender's authenticated guild
local function send1(b)
  out(b, "B1", b.id, b.r1 or 0, b.target, b.race or "", b.class or "", b.level or 0, b.sex or 0,
    b.guild or "", b.rank or "", b.by or "", b.posted or 0, b.expires or 0, b.reward or 0, b.payer or "", b.from or "")
end
local function send2(b)
  out(b, "B2", b.id, b.r2 or 0, b.reason or "")
end
local function send3(b)
  out(b, "B3", b.id, b.status or "active", b.slainBy or "", b.slainAt or 0, b.slainZone or "",
    b.seen or "", b.seenAt or 0, b.seenBy or "", b.verified and (b.verifiedBy or "") or "")
end
local function send4(b)
  out(b, "B4", b.id, b.r1 or 0, b.full or "", b.share == false and 0 or 1)
end
local function sendAll(b) send1(b); send2(b); send3(b); send4(b); if B.SendLook then B.SendLook(b) end end

-- ---------------------------------------------------------------------------
--  Banners
-- ---------------------------------------------------------------------------
local function bannerNew(b)
  if not BT.db.bountyAlerts then return end
  BT.Alerts.Push({
    title = L.alert_t_bounty_new,
    text = BT.Lf("alert_bounty_new", GOLD_NAME .. B.Display(b) .. "|r", b.by or "?") .. "\n" ..
           BT.Lf("alert_bounty_reward", B.Money(b.reward), B.PayerText(b)),
    chat = BT.Lf("alert_bounty_new", B.Display(b), b.by or "?"),
    icon = B.SKULL,
    sound = "bounty_new",
  })
end

local function bannerClaimed(b, force)
  if not BT.db.bountyAlerts and not force then return end
  BT.Alerts.Push({
    title = L.alert_t_bounty_claimed,
    text = BT.Lf("alert_bounty_claimed", GOLD_NAME .. BT.FullName(b.slainBy) .. "|r", B.Display(b)) .. "\n" ..
           BT.Lf("alert_bounty_reward", B.Money(b.reward), B.PayerText(b)) ..
           (b.verified and "" or ("\n|cffbbbbbb" .. L.bounty_unverified .. "|r")),
    chat = BT.Lf("alert_bounty_claimed", BT.FullName(b.slainBy), B.Display(b)),
    icon = B.SKULL,
    sound = "bounty_claimed",
  })
end

-- ---------------------------------------------------------------------------
--  Actions
-- ---------------------------------------------------------------------------
-- f = { target, race, class, level, sex, guild, rank, reason, days, reward, payer, seen }
-- Returns the bounty, or nil + error key.
function B.Save(f, id)
  local target = BT.Short(BT.Trim(f.target))
  if target == "?" or target == "" then return nil, "bounty_err_name" end
  if BT.IsMe(target) then return nil, "bounty_err_self" end
  if BT.roster[target] then return nil, "bounty_err_guild" end
  local reason = BT.Trim(f.reason)
  if reason == "" then return nil, "bounty_err_reason" end
  if f.payer == B.GUILDBANK and not BT.IsOfficerSelf() then return nil, "bounty_err_bank" end

  local now = BT.Now()
  local b = id and db()[id]
  local isNew = not b
  if isNew then
    local other = B.ForTarget(target)
    if other then return nil, "bounty_err_exists" end
    b = {
      id = string.format("%x%03d", now, math.random(0, 999)) .. BT.Clip((BT.me:gsub("[%s%^]", "")), 8),
      by = BT.me, posted = now, status = "active",
    }
    db()[b.id] = b
  elseif not B.CanManage(b) then
    return nil, "bounty_err_perm"
  end

  b.target = target
  b.race = f.race or ""
  b.class = f.class or ""
  b.level = tonumber(f.level) or 0
  b.sex = tonumber(f.sex) or 0
  b.guild = BT.Clip(BT.Trim(f.guild), 30)
  b.rank = BT.Clip(BT.Trim(f.rank), 24)
  b.reason = clean(reason, 150)
  b.full = BT.Clip(clean(BT.Trim(f.full)), 40)
  b.share = (f.share ~= false)
  local days = tonumber(f.days) or 0
  if isNew or days ~= (b.days or 0) then
    b.expires = (days > 0) and (now + days * DAY) or 0
  end
  b.days = days
  b.reward = math.max(0, math.min(tonumber(f.reward) or 0, 99999999))
  b.payer = (f.payer == B.GUILDBANK) and B.GUILDBANK or BT.Clip(BT.Short(BT.Trim(f.payer ~= "" and f.payer or BT.me)), 40)
  local seen = BT.Trim(f.seen)
  if seen ~= "" and seen ~= b.seen then
    b.seen, b.seenAt, b.seenBy = BT.Clip(seen, 60), now, BT.me
  end
  b.r1, b.r2 = now, now

  sendAll(b)
  if isNew then
    out(b, "BN", b.id)
    bannerNew(b)
  end
  local u = B.FindUnit(b.target)
  if u then B.Capture(b, u, true) end
  changed()
  return b
end

function B.Remove(id)
  local b = db()[id]
  if not b or not B.CanManage(b) then return false end
  b.status = "removed"
  send3(b)
  changed()
  return true
end

-- killer: name of the guild member who slew the target.
-- manual: the poster or an officer marks it by hand, which also verifies it.
-- An automatic claim stays unverified until another player witnesses it.
function B.Claim(b, killer, zone, manual)
  if not b or b.status == "slain" or b.status == "removed" then return false end
  b.status = "slain"
  b.slainBy = BT.Short(killer)
  b.slainAt = BT.Now()
  b.slainZone = BT.Clip(zone or zoneText(), 60)
  b.slainOrigin = nil
  b.announced = true
  b.verified, b.verifiedBy = manual and true or nil, manual and BT.me or nil
  b.manual = manual or nil
  B.lastSlainAt = GetTime()
  send3(b)
  out(b, "BK", b.id, b.slainBy, b.slainZone)
  bannerClaimed(b, true)
  changed()
  return true
end

-- Manual claim by the poster or an officer. It counts as verified only when
-- someone else is named as the killer (nobody verifies their own kill).
function B.MarkSlain(id, killer)
  local b = db()[id]
  killer = BT.Short(BT.Trim(killer))
  if not b or not B.CanManage(b) or killer == "?" then return false end
  return B.Claim(b, killer, b.seen, not BT.IsMe(killer))
end

-- The poster or an officer confirms a kill nobody witnessed (not their own).
function B.Confirm(id)
  local b = db()[id]
  if not b or b.status ~= "slain" or b.verified or not B.CanManage(b) then return false end
  if BT.IsMe(b.slainBy) then return false end
  b.verified, b.verifiedBy, b.manual = true, BT.me, true
  send3(b)
  changed()
  return true
end

-- ---------------------------------------------------------------------------
--  Receiving
-- ---------------------------------------------------------------------------
local syncPending, syncToken = false, 0

-- Every bounty belongs to the guild that posted it: b.from = nil for my
-- guild, else the allied guild's name. Rules for what we receive:
--  * only that guild's members (authenticated, see Comms.lua) may create it
--    or change its status; another guild can never overwrite it;
--  * once created, my guild's bounties change (main fields, removal) only
--    from their poster or an officer of my guild. An allied guild's bounty
--    changes only from members of that guild: we can't see their ranks, and
--    their sync answers come from any member. "by" and origin never change;
--  * the guild bank is only promised by an officer of my guild (or, for an
--    allied bounty, by its poster in person);
--  * sightings, likenesses and kills may come from any member or ally.
local MAX_BOUNTIES, MAX_ALLIED, MAX_PER_ALLY = 300, 300, 100
-- witnesses (see "Witnesses" below); declared here so the B3 handler sees them
local WITNESS_WINDOW = 60     -- seconds between a claim and the death a witness saw
local deathSeen = {}          -- bounty target -> BT.Now() of the death I saw
local function originKey(o) return o and o:lower() or "" end
local FUTURE = 300          -- seconds of clock difference tolerated
local syncUntil = 0         -- GetTime() until which a sync answer is expected

-- ok, origin (nil = my guild) of the message being handled
local function msgOrigin(dist)
  if dist == "GUILD" then return true, nil end
  if dist == "CHANNEL" and BT.Comms.fromChannel == "community" then
    if BT.Comms.fromOwn then return true, nil end
    return true, BT.Comms.fromGuild
  end
  return false
end

local function sameOrigin(b, origin)
  if b.from == nil then return origin == nil end
  return origin ~= nil and BT.SameGuild(b.from, origin)
end

local function canEdit(sender, b, origin)
  if not sameOrigin(b, origin) then return false end
  if sender == b.by then return true end
  if b.from == nil then return BT.IsOfficerName(sender) end
  return true      -- a member of the allied guild that owns it
end

local function bankAuthority(sender, b, origin)
  if not sameOrigin(b, origin) then return false end
  if b.from then return sender == b.by end
  return BT.IsOfficerName(sender)
end

-- Separate caps: allied guilds can never use up room meant for my guild.
local function roomFor(origin)
  local own, allied, mine = 0, 0, 0
  for _, b in pairs(db()) do
    if b.from then
      allied = allied + 1
      if origin and BT.SameGuild(b.from, origin) then mine = mine + 1 end
    else
      own = own + 1
    end
  end
  if origin == nil then return own < MAX_BOUNTIES end
  return allied < MAX_ALLIED and mine < MAX_PER_ALLY
end

local function stamp(t)
  t = tonumber(t) or 0
  return math.max(0, math.min(t, BT.Now() + FUTURE))
end

local function inList(v, list)
  for _, x in ipairs(list) do if x == v then return true end end
  return false
end

BT.Comms.On("B1", function(sender, dist, gk, id, rev, target, race, class, level, sex, guild, rank, by, posted, expires, reward, payer, from)
  local ok, origin = msgOrigin(dist)
  if not ok or B.IsWiped(posted) then return end
  -- inside the guild a member may pass on an allied guild's bounty: its
  -- origin travels in the last field (guildmates are trusted to relay)
  if dist == "GUILD" then
    from = BT.SafeName(from)
    if from ~= "" and not BT.SameGuild(from, BT.GuildName()) then origin = from end
  end
  id = clean(id, 40)
  if id == "" then return end
  rev = tonumber(rev) or 0
  target = BT.Short(clean(target, 40))
  if target == "?" or BT.roster[target] then return end
  by = BT.Short(clean(by, 40))
  payer = clean(payer, 40)
  local b = db()[id]
  if b then
    if not sameOrigin(b, origin) then return end
    if rev <= (b.r1 or -1) then
      -- same version again from someone who can promise the guild bank (the
      -- poster's login re-send, an officer's sync): confirm the bank payer
      if rev == b.r1 and payer == B.GUILDBANK and b.payer ~= B.GUILDBANK and bankAuthority(sender, b, origin) then
        b.payer, b.bankOk = B.GUILDBANK, true
        changed()
      end
      return
    end
    if not canEdit(sender, b, origin) then return end
  else
    if not roomFor(origin) then return end
    -- new records: a few a minute per player, more while a sync answer we
    -- asked for is arriving (it sends the whole board at once)
    local inSync = GetTime() < syncUntil
    if not BT.Comms.Allow("B1new:" .. sender, inSync and 150 or 10, 60) then return end
    -- a big board takes a while to arrive: keep the window open while it does
    if inSync then syncUntil = math.max(syncUntil, GetTime() + 20) end
    -- my guild's bounty: the poster must be a guild member (or me)
    if origin == nil and not BT.roster[by] and not BT.IsMe(by) then return end
    b = { id = id, status = "active", r1 = -1, r2 = -1, created = BT.Now(),
          from = origin, by = by, posted = stamp(posted) }
    db()[id] = b
  end
  b.r1 = rev
  b.target = target
  b.race = inList(race, B.RACES) and race or ""
  b.class = inList(class, B.CLASSES) and class or ""
  b.level = math.max(0, math.min(tonumber(level) or 0, 100))
  b.sex = math.max(0, math.min(tonumber(sex) or 0, 3))
  b.guild = clean(guild, 30)
  b.rank = clean(rank, 24)
  b.expires = math.max(0, tonumber(expires) or 0)
  b.reward = math.max(0, math.min(tonumber(reward) or 0, 99999999))
  if payer == B.GUILDBANK then
    -- my guild's bank: only from an officer (poster or sync relay). An allied
    -- guild's bank: only from its poster in person; shown as theirs (the
    -- board names the guild). Kept once confirmed.
    if bankAuthority(sender, b, origin) or (b.payer == B.GUILDBANK and b.bankOk) then
      b.payer, b.bankOk = B.GUILDBANK, true
    else
      b.payer = b.by
    end
  else
    b.payer = BT.Short(payer)
  end
  b.days = (b.expires > 0) and math.floor((b.expires - (b.posted or 0)) / DAY + 0.5) or 0
  changed()
end)

-- first value from the bounty's guild, later changes from the poster / officer
local function mayUpdate(sender, dist, b, revField)
  local ok, origin = msgOrigin(dist)
  if not ok or not b or not b.target or not sameOrigin(b, origin) then return false end
  if (b[revField] or -1) >= 0 and not canEdit(sender, b, origin) then return false end
  return true
end

BT.Comms.On("B4", function(sender, dist, gk, id, rev, full, share)
  local b = db()[clean(id, 40)]
  if not mayUpdate(sender, dist, b, "r4") then return end
  rev = tonumber(rev) or 0
  if rev < (b.r4 or -1) then return end
  b.r4 = rev
  b.full = clean(full, 40)
  b.share = (share ~= "0")
  changed()
end)

BT.Comms.On("B2", function(sender, dist, gk, id, rev, reason)
  local b = db()[clean(id, 40)]
  if not mayUpdate(sender, dist, b, "r2b") then return end
  rev = tonumber(rev) or 0
  if rev <= (b.r2 or -1) then return end
  b.r2, b.r2b = rev, rev
  b.reason = clean(reason, 150)
  changed()
end)

BT.Comms.On("B3", function(sender, dist, gk, id, status, slainBy, slainAt, slainZone, seen, seenAt, seenBy, verifiedBy)
  local ok, origin = msgOrigin(dist)
  local b = db()[clean(id, 40)]
  if not ok or not b or not b.target then return end
  -- status only moves forward (active -> slain / removed):
  --  removed: only who may edit it (canEdit)
  --  slain:   the same, or the killer reporting their own kill (kills are
  --           self-reported, as they always were; limited per player)
  local rNew, rOld = STATUS_RANK[status] or 0, STATUS_RANK[b.status] or 0
  slainBy = BT.Short(clean(slainBy, 40))
  slainAt = stamp(slainAt)
  local authority = canEdit(sender, b, origin)
  local function mayClaim()
    return authority or (slainBy == sender and BT.Comms.Allow("killB3:" .. sender, 3, 600))
  end
  local allowed = false
  if rNew > rOld then
    if status == "removed" then
      allowed = authority
    elseif status == "slain" then
      allowed = mayClaim()
    end
  elseif status == "slain" and b.status == "slain" and slainBy ~= b.slainBy and slainBy ~= "?"
         and not b.manual                                          -- a hand-made claim/confirmation stands
         and BT.Now() - (b.slainAt or 0) <= WITNESS_WINDOW * 2     -- only right after the kill
         and math.abs(slainAt - (b.slainAt or 0)) <= WITNESS_WINDOW
         and (slainAt < (b.slainAt or 0) or (slainAt == b.slainAt and slainBy < (b.slainBy or ""))) then
    -- two claims for the same kill (a group all got the honor line): every
    -- client keeps the EARLIEST claim (then the lower name), so all boards agree
    allowed = mayClaim()
  end
  if allowed then
    b.status = status
    if status == "slain" then
      b.slainBy = slainBy
      b.slainAt = slainAt
      b.slainZone = clean(slainZone, 60)
      b.slainOrigin = origin
      b.verified, b.verifiedBy, b.witnessSent, b.manual = nil, nil, nil, nil
      -- the poster / an officer marking a kill for someone else: a hand-made
      -- claim, so the group tie-break can't replace it on any client
      if authority and slainBy ~= sender then b.manual = true end
      B.lastSlainAt = GetTime()
    end
  end
  -- "verified" also travels with the status (sync), about the SAME claim.
  -- Nobody verifies their own kill: neither the claimer nor a relay by them
  -- counts. Relays come from the bounty's guild or my guild (strict mode:
  -- only from who may edit the bounty). Live witnesses use BV below.
  verifiedBy = BT.Short(clean(verifiedBy, 40))
  if b.status == "slain" and not b.verified and verifiedBy ~= "?" and slainBy == b.slainBy
     and verifiedBy ~= b.slainBy and sender ~= b.slainBy then
    local relayOk
    if cfg().strictWitness then relayOk = authority else relayOk = sameOrigin(b, origin) or origin == nil end
    if relayOk then
      b.verified, b.verifiedBy = true, verifiedBy
      -- confirmed by hand (poster / officer, not the killer): it stands everywhere
      if authority and verifiedBy == sender then b.manual = true end
    end
  end
  -- sightings: anyone of my guild or an allied guild
  seenAt = stamp(seenAt)
  if seenAt > (b.seenAt or 0) and seen and seen ~= "" then
    b.seen, b.seenAt, b.seenBy = clean(seen, 60), seenAt, BT.Short(clean(seenBy, 40))
  end
  if allowed and status == "slain" and B.CheckWitness then B.CheckWitness(b) end
  changed()
end)

BT.Comms.On("BN", function(sender, dist, gk, id)
  local ok, origin = msgOrigin(dist)
  local b = db()[clean(id, 40)]
  if ok and b and sameOrigin(b, origin) and B.IsActive(b) and b.by == sender and not b.newShown
     and BT.Comms.Allow("BN:" .. sender, 3, 300) then
    b.newShown = true
    bannerNew(b)
  end
end)

BT.Comms.On("BK", function(sender, dist, gk, id, killer, zone)
  local ok, origin = msgOrigin(dist)
  local b = db()[clean(id, 40)]
  killer = BT.Short(clean(killer, 40))
  if not ok or not b or b.announced or b.status == "removed" then return end
  -- the killer reports their own kill (limited per player); posters and
  -- officers may confirm one by hand
  if killer == sender then
    if not canEdit(sender, b, origin) and not BT.Comms.Allow("killBK:" .. sender, 3, 600) then return end
  elseif not canEdit(sender, b, origin) then
    return
  end
  if b.status ~= "slain" then
    b.status, b.slainBy, b.slainAt, b.slainZone = "slain", killer, BT.Now(), clean(zone, 60)
    b.slainOrigin, b.verified, b.verifiedBy, b.manual = origin, nil, nil, nil
    B.lastSlainAt = GetTime()
  end
  b.announced = true
  if B.CheckWitness then B.CheckWitness(b) end
  bannerClaimed(b)
  changed()
end)

-- ---------------------------------------------------------------------------
--  Witnesses
--  An automatic claim is the killer's own word. It becomes "verified" when
--  another addon user (not the killer) reports seeing the wanted player die
--  within WITNESS_WINDOW seconds of the claim: honor-kill line, the player
--  dead on target / mouseover / nameplate, or the combat log where allowed.
--    BV  id t claimer   "I saw the target of <id> die at server time t" (about that claim)
--  Config.bounty.strictWitness: the witness must also be an officer of my
--  guild or from another guild than the claim (stops two alts vouching).
-- ---------------------------------------------------------------------------
BT.Comms.On("BV", function(sender, dist, gk, id, t, claimer)
  local ok, origin = msgOrigin(dist)
  local b = db()[clean(id, 40)]
  if not ok or not b or b.status ~= "slain" or b.verified then return end
  if sender == b.slainBy then return end                 -- nobody witnesses their own kill
  claimer = BT.Short(clean(claimer, 40))
  if claimer ~= "?" and claimer ~= b.slainBy then return end   -- about another claim (two claims raced)
  if not BT.Comms.Allow("BV:" .. sender, 10, 600) then return end
  t = tonumber(t) or 0
  local now = BT.Now()
  if t > now + FUTURE or math.abs(t - (b.slainAt or 0)) > WITNESS_WINDOW then return end
  if now - (b.slainAt or 0) > 900 then return end          -- witnesses come right after the kill
  if cfg().strictWitness and originKey(origin) == originKey(b.slainOrigin) and not BT.IsOfficerName(sender) then return end
  b.verified, b.verifiedBy = true, sender
  if BT.db.bountyAlerts then
    BT.Print(BT.Lf("bounty_verified", B.Display(b), BT.FullName(b.slainBy), BT.FullName(sender)))
  end
  changed()
end)

-- Login sync: one member answers (the first to say BZ), everybody merges.
local function syncPayload()
  local keep = (cfg().keepClosedDays or 30) * DAY
  local now, out = BT.Now(), {}
  for _, b in pairs(db()) do
    if b.target and (b.r1 or -1) >= 0 then
      local last = math.max(b.slainAt or 0, b.expires or 0, b.r1 or 0)
      if B.IsActive(b) or now - last < keep then out[#out + 1] = b end
    end
  end
  return out
end

-- Sync requests: from my guild (login) or from an allied guild (community).
-- One member answers (the first to say BZ / BZC), everybody merges. Allied
-- guilds only get our own guild's shared bounties.
local syncPendingC, syncTokenC = false, 0
BT.Comms.On("BQ", function(sender, dist, gk)
  local ok, origin = msgOrigin(dist)
  if not ok then return end
  local community = (dist == "CHANNEL")
  if community and BT.Comms.fromOwn then return end   -- my guild already syncs on the guild channel
  if community and not BT.Comms.Allow("BQ:" .. tostring(origin):lower(), 1, 60) then return end
  if not community and not BT.Comms.Allow("BQg:" .. sender, 1, 30) then return end
  local list = syncPayload()
  if #list == 0 then return end
  if community then
    syncTokenC = syncTokenC + 1
    local token = syncTokenC
    syncPendingC = true
    BT.After(3 + math.random() * 12, function()
      if not syncPendingC or token ~= syncTokenC then return end
      syncPendingC = false
      BT.Comms.Broadcast("BZC")
      commOnly = true
      for _, b in ipairs(syncPayload()) do if b.share ~= false and not b.from then sendAll(b) end end
      commOnly = false
    end)
    return
  end
  -- officers answer first: edits are only accepted from the poster or an
  -- officer, so an officer's copy brings later edits to members who were away
  syncToken = syncToken + 1
  local token = syncToken
  syncPending = true
  local delay = BT.IsOfficerSelf() and (0.5 + math.random() * 2) or (6 + math.random() * 8)
  BT.After(delay, function()
    if not syncPending or token ~= syncToken then return end
    syncPending = false
    BT.Comms.Broadcast("BZ")
    for _, b in ipairs(syncPayload()) do sendAll(b) end
  end)
end)

BT.Comms.On("BZ", function(sender, dist) if dist == "GUILD" then syncPending = false end end)
BT.Comms.On("BZC", function(sender, dist) if dist == "GUILD" then syncPendingC = false end end)

-- Ask the allied guilds for their board (login, new alliance). Max once a minute.
local lastCommunitySync = 0
function B.RequestCommunitySync(force)
  if not force and GetTime() - lastCommunitySync < 60 then return end
  lastCommunitySync = GetTime()
  if BT.Comms.Community("BQ") then syncUntil = GetTime() + 90 end
end
BT.On("PLAYER_LOGIN", function() BT.After(35, B.RequestCommunitySync) end)

BT.On("PLAYER_LOGIN", function()
  BT.After(1, function()
    prune()
    B.Reindex()
  end)
  BT.After(22, function()
    if not BT.InGuild() then return end
    BT.Comms.Broadcast("BQ")
    syncUntil = GetTime() + 90
    -- my own bounties: whoever answers might not have them yet
    for _, b in pairs(db()) do
      if b.by == BT.me and b.target and (b.r1 or -1) >= 0 then sendAll(b) end
    end
  end)
end)

-- ---------------------------------------------------------------------------
--  Sightings and "wanted player nearby"
-- ---------------------------------------------------------------------------
local lastSighting, lastWarn = {}, {}

local function sighted(name)
  local b = B.ForTarget(name)
  if not b then return end
  local now = BT.Now()
  if now - (lastSighting[b.id] or 0) >= (cfg().sightingEvery or 120) then
    lastSighting[b.id] = now
    b.seen, b.seenAt, b.seenBy = BT.Clip(zoneText(), 60), now, BT.me
    send3(b)
    changed()
  end
  if BT.db.bountyWarn and now - (lastWarn[b.id] or 0) >= (cfg().warnEvery or 300) then
    lastWarn[b.id] = now
    BT.Print(BT.Lf("bounty_nearby", b.target, B.Money(b.reward)))
    BT.PlaySound("bounty_new")
  end
end

-- ---------------------------------------------------------------------------
--  Witness side: noticing that a wanted player died
-- ---------------------------------------------------------------------------
-- Bounty on that player that is active, or was claimed in the last 5 minutes.
local function recentFor(name)
  local b = B.ForTarget(name)
  if b then return b end
  local now = BT.Now()
  for _, x in pairs(db()) do
    if x.target == name and x.status == "slain" and now - (x.slainAt or 0) <= 300 then return x end
  end
  return nil
end

-- Someone else claimed it and I saw the death close enough in time: mark it
-- verified here and tell the others (after a short random wait, so a group of
-- witnesses doesn't all send at once; whoever is first is enough).
function B.CheckWitness(b)
  if not b or b.status ~= "slain" or b.verified or b.witnessSent then return end
  if not b.slainBy or BT.IsMe(b.slainBy) then return end
  local t = deathSeen[b.target]
  if not t or math.abs(t - (b.slainAt or 0)) > WITNESS_WINDOW then return end
  -- strict mode: a non-officer of the claim's own guild doesn't count here
  -- either (the same rule every other client applies to my BV)
  if cfg().strictWitness and originKey(nil) == originKey(b.slainOrigin) and not BT.IsOfficerSelf() then return end
  b.witnessSent = true
  local claimer = b.slainBy
  BT.After(math.random() * 3, function()
    if b.status ~= "slain" or b.slainBy ~= claimer then b.witnessSent = nil return end
    local others = b.verified and b.verifiedBy and not BT.IsMe(b.verifiedBy)
    b.verified, b.verifiedBy = true, b.verifiedBy or BT.me
    if not others then out(b, "BV", b.id, t, claimer) end
    changed()
  end)
end

-- One death = one time: the first moment I saw it, kept for the window only.
local function noteDeath(name)
  if not name or name == "?" then return end
  local b = recentFor(name)
  if not b then return end
  local now, old = BT.Now(), deathSeen[b.target]
  if not old or now - old > WITNESS_WINDOW * 2 then deathSeen[b.target] = now end
  B.CheckWitness(b)
end
B.NoteDeath = noteDeath

local function watching()
  return (B.wantedCount or 0) > 0 or (B.lastSlainAt and GetTime() - B.lastSlainAt < 300)
end

-- A unit only counts as "saw it die" if I saw that player ALIVE shortly
-- before (a corpse or ghost found later is not a witness).
local lastAlive = {}          -- wanted target -> BT.Now() last seen alive

-- Cheap pre-check on the plain unit name before the full-name lookup (this
-- runs on health events): a wanted player, or a target claimed recently.
local function maybeWanted(short)
  if type(short) ~= "string" or (issecretvalue and issecretvalue(short)) then return false end
  if wanted[short] or (B.byFirst and B.byFirst[short]) then return true end
  local first = short:match("^(%S+)")
  if first and B.byFirst and B.byFirst[first] then return true end
  if B.lastSlainAt and GetTime() - B.lastSlainAt < 300 then
    for target in pairs(deathSeen) do if target:find(short, 1, true) then return true end end
    for _, x in pairs(db()) do
      if x.status == "slain" and x.target and x.target:find(short, 1, true) and BT.Now() - (x.slainAt or 0) <= 300 then return true end
    end
  end
  return false
end

local function deadUnit(unit)
  if not unit or not UnitExists(unit) or not UnitIsPlayer(unit) or UnitIsUnit(unit, "player") then return end
  if not maybeWanted(UnitName(unit)) then return end
  local name = unitName(unit)
  if not name then return end
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit) then
    local b = recentFor(name)
    if b and BT.Now() - (lastAlive[b.target] or 0) <= WITNESS_WINDOW then noteDeath(name) end
  else
    local b = B.ForTarget(name)
    if b then lastAlive[b.target] = BT.Now() end
  end
end

local function onHealth(_, unit)
  if type(unit) ~= "string" or not watching() then return end
  if unit == "target" or unit == "mouseover" or unit:find("^nameplate") then deadUnit(unit) end
end
BT.On("UNIT_HEALTH", onHealth)

local function rememberUnit(unit)
  if not unit or not UnitExists(unit) or not UnitIsPlayer(unit) or UnitIsUnit(unit, "player") then return end
  if watching() then deadUnit(unit) end
  local name = unitName(unit)
  if not name or BT.roster[name] then return end
  rememberInfo(name, infoFromUnit(unit))
  capSeen()
  if B.wantedCount and B.wantedCount > 0 then
    sighted(name)
    local b = B.ForTarget(name)
    if b then B.Capture(b, unit) end
  end
end

BT.On("PLAYER_TARGET_CHANGED", function() rememberUnit("target") end)
BT.On("UPDATE_MOUSEOVER_UNIT", function() rememberUnit("mouseover") end)
BT.On("NAME_PLATE_UNIT_ADDED", function(_, unit) rememberUnit(unit) end)

-- ---------------------------------------------------------------------------
--  Combat log: kills, deaths, sightings
-- ---------------------------------------------------------------------------
local band = bit and bit.band
local TYPE_PLAYER = COMBATLOG_OBJECT_TYPE_PLAYER or 0x400
local HOSTILE = COMBATLOG_OBJECT_REACTION_HOSTILE or 0x40
local myGUID, lastAttacker

local function isPlayer(flags) return band and type(flags) == "number" and band(flags, TYPE_PLAYER) > 0 end
local function isHostilePlayer(flags) return isPlayer(flags) and band(flags, HOSTILE) > 0 end

local function onMyKill(name, guid)
  local b = B.ForTarget(name)
  if b then B.Claim(b, BT.me, zoneText()) end
end

local function onCombatLog()
  if not CombatLogGetCurrentEventInfo then return end
  local _, sub, _, sGUID, sName, sFlags, _, dGUID, dName, dFlags = CombatLogGetCurrentEventInfo()
  if type(sub) ~= "string" or (issecretvalue and issecretvalue(sub)) then return end
  myGUID = myGUID or UnitGUID("player")

  -- any player death I can see: witness material for someone else's claim
  if (sub == "UNIT_DIED" or sub == "PARTY_KILL") and type(dName) == "string" and isPlayer(dFlags) and watching() then
    noteDeath(BT.Short(dName))
  end
  if sub == "PARTY_KILL" then
    if (sGUID == myGUID or (sGUID and sGUID == UnitGUID("pet"))) and type(dName) == "string" and isPlayer(dFlags) then
      onMyKill(BT.Short(dName), dGUID)
    end
    return
  end
  if dGUID == myGUID and sGUID ~= myGUID and type(sName) == "string" and isHostilePlayer(sFlags)
     and (sub:find("_DAMAGE", 1, true) or sub == "SWING_DAMAGE") then
    lastAttacker = { name = BT.Short(sName), guid = sGUID, t = GetTime() }
  end
  if B.wantedCount and B.wantedCount > 0 then
    if type(sName) == "string" and isPlayer(sFlags) and B.ForTarget(BT.Short(sName)) then sighted(BT.Short(sName)) end
    if type(dName) == "string" and isPlayer(dFlags) and B.ForTarget(BT.Short(dName)) then sighted(BT.Short(dName)) end
  end
end

-- Some clients (like this one) forbid addons from reading the combat log:
-- registering it raises ADDON_ACTION_FORBIDDEN. Only use it where allowed.
B.combatLog = (CombatLogGetCurrentEventInfo ~= nil) and (issecretvalue == nil)
if B.combatLog then BT.On("COMBAT_LOG_EVENT_UNFILTERED", onCombatLog) end

-- Without the combat log --------------------------------------------------
-- Kills: the honor-kill line ("Name dies, honorable kill...") for a wanted
-- player. Everyone in the group gets that line and it does not say who
-- landed the blow, so in a group the claim waits a moment: if a groupmate's
-- claim arrives first, this client becomes its witness instead.
local function honorName(msg)
  for name in pairs(wanted) do
    if msg:find(name, 1, true) then return name end
  end
  local now = BT.Now()
  for _, b in pairs(db()) do
    if b.target and b.status == "slain" and now - (b.slainAt or 0) <= 300 and msg:find(b.target, 1, true) then return b.target end
  end
  return nil
end

BT.On("CHAT_MSG_COMBAT_HONOR_GAIN", function(_, msg)
  if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
  local name = honorName(msg)
  if not name then return end
  noteDeath(name)                      -- a witness for someone else's claim
  if B.combatLog then return end       -- there, kills come from the combat log
  local grouped = (IsInGroup and IsInGroup()) or (GetNumGroupMembers and GetNumGroupMembers() > 0)
  local function claim()
    local b = B.ForTarget(name)
    if b then B.Claim(b, BT.me, zoneText()) end
  end
  if grouped then BT.After(0.5 + math.random() * 2, claim) else claim() end
end)

-- Deaths: the last hostile player who had you targeted.
local function watchUnit(unit)
  if not unit or not UnitExists(unit) or not UnitIsPlayer(unit) then return end
  if not (UnitCanAttack and UnitCanAttack(unit, "player")) then return end
  if UnitIsUnit(unit .. "target", "player") then
    local n = BT.UnitFullName(unit)
    if n then lastAttacker = { name = n, guid = UnitGUID(unit), t = GetTime() } end
  end
end
B.WatchUnit = watchUnit

BT.On("UNIT_TARGET", function(_, unit)
  if B.combatLog or type(unit) ~= "string" then return end
  if unit == "target" or unit == "mouseover" or unit:find("^nameplate") then watchUnit(unit) end
end)

-- Auto bounty: the same player killed you N times.
local function offerAutoBounty(name, n)
  local function go()
    if not BT.Roleplay or not BT.UI then return end
    local info = B.Lookup(name) or {}
    BT.UI.Menu(BT.Lf("autobounty_q", name, n), {
      { text = L.autobounty_yes, onClick = function()
          BT.db.deathsBy[name].n = 0
          BT.Roleplay.OpenForm(nil, {
            target = name, race = info.race, class = info.class, level = info.level, sex = info.sex,
            guild = info.guild, rank = info.rank, seen = zoneText(),
            reason = BT.Lf("autobounty_reason", n),
          })
        end },
      { text = L.autobounty_no, onClick = function() BT.db.deathsBy[name].n = 0 end },
    })
  end
  BT.After(1.5, go)
end

BT.On("PLAYER_DEAD", function()
  if not B.combatLog and not lastAttacker then
    watchUnit("target")
    for i = 1, 40 do watchUnit("nameplate" .. i) end
  end
  local a = lastAttacker
  lastAttacker = nil
  if not a or GetTime() - a.t > (cfg().attackerWindow or 15) then return end
  if BT.roster[a.name] then return end
  rememberGUID(a.name, a.guid)
  local d = BT.db.deathsBy[a.name] or { n = 0, total = 0 }
  d.n, d.total, d.last = (d.n or 0) + 1, (d.total or 0) + 1, BT.Now()
  d.zone = zoneText()
  BT.db.deathsBy[a.name] = d
  local limit = tonumber(BT.db.autoBounty) or 0
  if limit > 0 and d.n >= limit and not B.ForTarget(a.name) then
    offerAutoBounty(a.name, d.total)
  end
end)

-- Used by the "Test" entry of the board (shows both banners locally).
function B.TestBanners()
  local fake = { target = "Grimgor", by = BT.me or "?", reward = 500000, payer = B.GUILDBANK, slainBy = BT.me or "?" }
  bannerNew(fake)
  bannerClaimed(fake, true)
end

-- ---------------------------------------------------------------------------
--  Cleanup / debugging
--  Wipe(): empties the board. An officer can do it for the whole guild:
--  every member then ignores any bounty posted before that moment, so the old
--  ones can't come back with the login sync.
-- ---------------------------------------------------------------------------
local function wipeBefore(t)
  BT.db.bountyWipe = math.max(BT.db.bountyWipe or 0, t)
  for id, b in pairs(db()) do
    if (b.posted or 0) <= t then db()[id] = nil end
  end
  changed()
end

function B.Wipe(forGuild)
  local t = BT.Now()
  wipeBefore(t)
  if forGuild and BT.IsOfficerSelf() then BT.Comms.Broadcast("BW", t) end
  BT.Print(forGuild and L.bounty_wiped_guild or L.bounty_wiped)
end

BT.Comms.On("BW", function(sender, dist, gk, t)
  if dist ~= "GUILD" or not BT.IsOfficerName(sender) then return end
  t = tonumber(t) or 0
  if t <= (BT.db.bountyWipe or 0) then return end
  wipeBefore(t)
  BT.Print(BT.Lf("bounty_wiped_by", sender))
end)

function B.IsWiped(posted)
  return (tonumber(posted) or 0) <= (BT.db.bountyWipe or 0)
end

function B.Debug()
  local total, active, closed, broken = 0, 0, 0, 0
  for _, b in pairs(db()) do
    total = total + 1
    if not b.target then broken = broken + 1
    elseif B.IsActive(b) then active = active + 1
    else closed = closed + 1 end
  end
  BT.Print(BT.Lf("bounty_debug", total, active, closed, broken, B.wantedCount or 0))
  BT.Print("me = " .. tostring(BT.me) .. " | combat log: " .. (B.combatLog and "yes" or "no (honor kills + targeting)") ..
           " | wipe: " .. (BT.db.bountyWipe and B.Date(BT.db.bountyWipe) or "-"))
end

-- ---------------------------------------------------------------------------
--  Likeness ("offline portrait")
--  The game can't save a picture of another player, so we save what they
--  look like: race, gender and (when the game lets us inspect them) their
--  visible gear. Captured whenever a member sees the wanted player, shared
--  with everybody (newest wins), and used by the board to rebuild the model
--  when they are not around.
--    B5  id t raceID sex items by     items = slot:itemID,slot:itemID,...
-- ---------------------------------------------------------------------------
local LOOK_SLOTS = { 1, 3, 4, 5, 6, 7, 8, 9, 10, 15, 16, 17, 18, 19 }
local lastLook, inspecting = {}, nil

function B.SendLook(b)
  local k = b.look
  if k and (k.race or 0) > 0 then out(b, "B5", b.id, k.t or 0, k.race or 0, k.sex or 0, k.items or "", k.by or "") end
end

function B.Capture(b, unit, force)
  if not b or not unit or not UnitExists(unit) then return end
  local now = BT.Now()
  if not force and now - (lastLook[b.id] or 0) < 600 then return end
  lastLook[b.id] = now
  local _, raceFile, raceID = UnitRace(unit)
  raceID = tonumber(raceID) or (raceFile and B.RACE_ID[raceFile]) or 0
  if raceID == 0 then return end
  local old = b.look
  b.look = { t = now, race = raceID, sex = UnitSex(unit) or 0, items = old and old.items or "", by = BT.me }
  if (not b.race or b.race == "") and raceFile then b.race = raceFile end
  if (b.sex or 0) == 0 then b.sex = b.look.sex end
  -- gear: only if the game lets us inspect that player
  if CanInspect and NotifyInspect and not InCombatLockdown() then
    local ok, can = pcall(CanInspect, unit)
    if ok and can then
      inspecting = { guid = UnitGUID(unit), unit = unit, b = b, t = GetTime() }
      pcall(NotifyInspect, unit)
    end
  end
  B.SendLook(b)
  changed()
end

BT.On("INSPECT_READY", function(_, guid)
  local i = inspecting
  if not i or i.guid ~= guid or GetTime() - i.t > 5 then return end
  inspecting = nil
  if UnitGUID(i.unit) ~= guid then return end
  local ids = {}
  for _, s in ipairs(LOOK_SLOTS) do
    local id = GetInventoryItemID(i.unit, s)
    if id then ids[#ids + 1] = s .. ":" .. id end
  end
  if #ids > 0 and i.b.look then
    i.b.look.items = table.concat(ids, ",")
    i.b.look.t = BT.Now()
    B.SendLook(i.b)
    changed()
  end
end)

-- likeness: from any member or ally, only for a bounty we already have
BT.Comms.On("B5", function(sender, dist, gk, id, t, race, sex, items, by)
  if dist ~= "GUILD" and not (dist == "CHANNEL" and BT.Comms.fromChannel == "community") then return end
  local b = db()[clean(id, 40)]
  if not b or not b.target then return end
  t = math.min(tonumber(t) or 0, BT.Now() + 300)
  if b.look and (b.look.t or 0) >= t then return end
  items = BT.Clip(tostring(items or ""), 200)
  if not items:match("^[%d:,]*$") then items = "" end
  b.look = { t = t, race = math.max(0, math.min(tonumber(race) or 0, 20)), sex = math.max(0, math.min(tonumber(sex) or 0, 3)),
             items = items, by = BT.Short(clean(by, 40)) }
  changed()
end)

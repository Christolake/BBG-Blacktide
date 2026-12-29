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
--    B1  id rev target race class level sex guild rank by posted expires reward payer
--    B2  id rev reason
--    B3  id status slainBy slainAt slainZone seen seenAt seenBy verifiedBy [evidence]
--    BN  id                 new bounty posted (banner)
--    BK  id killer zone [slainAt evidence]     bounty claimed (banner)
--    BV                     retired (a witness's vouch, 1.3.12 and older): never sent, ignored
--    BQ                     "send me the board" (login)
--    BZ                     "I am answering the BQ" (the others stay quiet)
-- ============================================================================
local L = BT.L
local Sec = BT.Security
local B = {}
BT.Bounty = B

B.RACES = { "Human", "Dwarf", "NightElf", "Gnome", "Orc", "Scourge", "Tauren", "Troll", "SkyborneAlliance", "SkyborneHorde" }
B.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
B.DURATIONS = { 0, 1, 3, 7, 14, 30 }    -- days; 0 = until slain
B.GUILDBANK = "@guildbank"
B.SKULL = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"
-- banner art: the approved Campfire warrant, with local posted / claimed badges
B.BANNER_NEW = "Interface\\AddOns\\Blacktide\\Media\\alerts\\bountyPosted"
B.BANNER_DEAD = "Interface\\AddOns\\Blacktide\\Media\\alerts\\bountyClaimed"
B.RACE_ID = { Human = 1, Orc = 2, Dwarf = 3, NightElf = 4, Scourge = 5, Tauren = 6, Gnome = 7, Troll = 8,
              SkyborneAlliance = 95, SkyborneHorde = 96 }

-- Race token of a unit. WoW: Forever's Skyborne come with a race id (95 High Order
-- Skyborne, Alliance; 96 Windshaper Skyborne, Horde) whose file token we do not
-- know, so they are recognized by that id; every other race keeps its file token.
local SKYBORNE = { [95] = "SkyborneAlliance", [96] = "SkyborneHorde" }
function B.RaceKey(raceFile, raceID)
  return SKYBORNE[tonumber(raceID) or 0] or raceFile
end

local STATUS_RANK = { active = 1, slain = 3, removed = 3 }
local GOLD_NAME = "|cffb89a62"
local DAY = 86400

local function cfg() return BT.Config.bounty end

-- Text that came from another player: no escape sequences (links, textures, colors).
local function clean(s, max)
  s = tostring(s or ""):gsub("%c", " "):gsub("|", "/")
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
  copper = math.floor(tonumber(copper) or 0)
  if copper <= 0 then return L.bounty_no_reward end
  -- Use the game's actual coin icons even on clients without GetCoinTextureString.
  -- Height 0 follows the containing font size (cards, pergaments, chat, tooltips).
  local parts = {}
  local function coin(amount, kind)
    if amount > 0 then
      parts[#parts + 1] = amount .. "|TInterface\\MoneyFrame\\UI-" .. kind .. "Icon:0|t"
    end
  end
  coin(math.floor(copper / 10000), "Gold")
  coin(math.floor(copper / 100) % 100, "Silver")
  coin(copper % 100, "Copper")
  return table.concat(parts, " ")
end

-- "Let an officer decide": posted without an amount; an officer sets who pays
-- (the poster, the guild bank, someone else) and how much, by editing it.
B.DECIDE = "@decide"

function B.PayerText(b)
  if b.payer == B.DECIDE then return L.payer_decide end
  if b.payer == B.GUILDBANK then return L.payer_guildbank end
  local payer = (b.payer and b.payer ~= "") and b.payer or (b.by or "?")
  if type(BT.BountyPay) == "table" and not BT.BountyPay.RewardAuthorized(b) then return payer .. " (" .. L.pay_consent_pending .. ")" end
  return payer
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

-- the wanted player in a banner: class colour + (level) from the bounty's own data
function B.Tag(b)
  return BT.PlayerTag(b.target, { class = b.class, level = b.level, display = B.Display(b) })
end

local function canManageName(sender, b)
  return b.by == sender or BT.IsOfficerName(sender)
end

-- Who may close or rewrite a bounty that already exists: its poster; for my
-- guild's bounties also an officer on MY roster (server data). Bounties of
-- other guilds: only their poster. Relays (login sync) may still ADD
-- bounties and sightings, never close or rewrite one.
local function mayChange(sender, b)
  if not b.by or b.by == "" then return true end   -- first we hear of it
  if b.by == sender then return true end
  if b.from then return false end
  return BT.IsOfficerName(sender)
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
    if b.target and not b.from and st ~= "removed" then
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
    return BT.U(UnitExists, u) and BT.U(UnitIsPlayer, u) and unitName(u) == name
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

-- (a "secret" value - see BT.U in Core.lua - is never kept: it reads as unknown)
local function plain(v) if issecretvalue and issecretvalue(v) then return nil end return v end
local function infoFromUnit(unit)
  local _, raceFile, raceID = UnitRace(unit)
  raceFile = B.RaceKey(plain(raceFile), plain(raceID))
  local _, classFile = UnitClass(unit)
  local guild, rank = nil, nil
  if GetGuildInfo then guild, rank = GetGuildInfo(unit) end
  guild, rank = plain(guild), plain(rank)
  -- the other faction? (Rivals.lua counts deaths to enemy players only)
  local theirs, ours = plain(UnitFactionGroup and UnitFactionGroup(unit)), plain(UnitFactionGroup and UnitFactionGroup("player"))
  local enemy = nil
  if type(theirs) == "string" and type(ours) == "string" then enemy = theirs ~= ours end
  return {
    race = raceFile, class = plain(classFile), level = BT.U(UnitLevel, unit), sex = BT.U(UnitSex, unit),
    guild = guild or "", rank = rank or "", t = BT.Now(), zone = zoneText(), enemy = enemy,
  }
end

-- UnitLevel may return -1 (skull) or an unavailable value. A real observed
-- level must not be overwritten by that sentinel.
local function positiveLevel(v)
  if issecretvalue and issecretvalue(v) then return nil end
  local n = tonumber(v)
  if n and n >= 1 and n <= 100 and n == math.floor(n) then return n end
end

-- Presentation only: prefer a recent numeric observation over the poster's
-- saved level, but never guess one from the skull or the player's own level.
function B.DisplayLevel(b)
  local posted = positiveLevel(b.level)
  local seen = BT.db and BT.db.seen and BT.db.seen[b.target]
  local known = seen and positiveLevel(seen.level)
  if known and (not posted or (seen.levelAt or seen.t or 0) >= (b.posted or 0)) then return known end
  return posted or known
end

local function rememberInfo(name, info)
  if not name or name == "?" or BT.IsMe(name) then return end
  local seen = BT.db.seen
  local old = seen[name] or {}
  for k, v in pairs(info) do
    if k == "level" then
      local n = positiveLevel(v)
      if n then old.level, old.levelAt = n, info.t or BT.Now() end
    elseif v ~= nil and v ~= "" then old[k] = v end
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
    info.level = positiveLevel(info.level) or positiveLevel((BT.db.seen[name] or {}).level)
    info.unit = unit
    return info
  end
  local s = BT.db.seen[name]
  if s then
    local c = {}
    for k, v in pairs(s) do c[k] = v end
    c.level = positiveLevel(c.level)
    return c
  end
  return nil
end

-- ---------------------------------------------------------------------------
--  Sending
-- ---------------------------------------------------------------------------
-- Guild always; the BBG Community too unless the bounty is guild-only.
-- commOnly: answering an allied guild's sync request (community only).
local commOnly = false
-- An allied guild's bounty (b.from) is never re-shared on the community as
-- ours: only its sightings / looks / kills travel.
local DESCRIPTION = { B1 = true, B2 = true, B4 = true }
local function out(b, kind, ...)
  if not commOnly then BT.Comms.Broadcast(kind, ...) end
  if b.share ~= false and not (b.from and DESCRIPTION[kind]) then BT.Comms.Community(kind, ...) end
end

local function send1(b)
  out(b, "B1", b.id, b.r1 or 0, b.target, b.race or "", b.class or "", b.level or 0, b.sex or 0,
    b.guild or "", b.rank or "", b.by or "", b.posted or 0, b.expires or 0, b.reward or 0, b.payer or "")
end
local function send2(b)
  out(b, "B2", b.id, b.r2 or 0, b.reason or "")
end
local function send3(b)
  out(b, "B3", b.id, b.status or "active", b.slainBy or "", b.slainAt or 0, b.slainZone or "",
    b.seen or "", b.seenAt or 0, b.seenBy or "", b.verified and (b.verifiedBy or "") or "", b.evidence or "")
end
local function send4(b)
  out(b, "B4", b.id, b.r1 or 0, b.full or "", b.share == false and 0 or 1)
end
local function sendAll(b) send1(b); send2(b); send3(b); send4(b); if B.SendLook then B.SendLook(b) end end

-- ---------------------------------------------------------------------------
--  Banners
-- ---------------------------------------------------------------------------
-- ---------------------------------------------------------------------------
--  Unread bounties: the minimap's count (Main.lua). New ones posted by someone
--  else, and claimed ones killed by someone else; read once their scroll is
--  opened (or all at once). Local only - nothing is sent.
-- ---------------------------------------------------------------------------
local function unreadDb()
  BT.db.bountyUnread = BT.db.bountyUnread or {}
  return BT.db.bountyUnread
end
local function noticesChanged() if B.OnNotice then pcall(B.OnNotice) end end

local function notice(b, kind)
  if not b or not b.id or not BT.db or b.from then return end           -- (my guild's bounties)
  if kind == "new" and b.by and BT.IsMe(b.by) then return end
  if kind == "claimed" and b.slainBy and BT.IsMe(b.slainBy) then return end
  local u = unreadDb()
  u[b.id] = { k = kind, t = BT.Now() }
  local n, oldest, oldKey = 0, nil, nil
  for id, x in pairs(u) do
    n = n + 1
    if not oldest or (x.t or 0) < oldest then oldest, oldKey = x.t or 0, id end
  end
  if n > 30 and oldKey then u[oldKey] = nil end
  noticesChanged()
end
B.Notice = notice                     -- (tests)

-- the unread ones, newest first: { { b = bounty, kind = "new" | "claimed" } }
function B.Unread()
  local out, u = {}, unreadDb()
  for id, x in pairs(u) do
    local b = db()[id]
    -- gone, taken down, or a "new" one that is no longer open (expired): nothing to read
    if not b or b.status == "removed" or (x.k == "new" and not B.IsActive(b)) then
      u[id] = nil
    else
      out[#out + 1] = { b = b, kind = x.k, t = x.t or 0 }
    end
  end
  table.sort(out, function(a, c) return a.t > c.t end)
  return out
end

function B.MarkRead(id)
  if id and unreadDb()[id] then unreadDb()[id] = nil; noticesChanged() end
end

function B.MarkAllRead()
  if next(unreadDb()) then BT.db.bountyUnread = {}; noticesChanged() end
end

-- where the wanted player was last seen: the bounty's sightings, else what this client saw
function B.LastSeen(b)
  if type(b.seen) == "string" and b.seen ~= "" then return b.seen end
  local s = BT.db and BT.db.seen and BT.db.seen[b.target]
  return s and type(s.zone) == "string" and s.zone ~= "" and s.zone or nil
end

local function bannerNew(b)
  notice(b, "new")
  if BT.Network and BT.Network.SayBounty then BT.Network.SayBounty(b, "new") end
  -- the wanted player in their class colour, and where they were last seen
  local where = B.LastSeen(b)
  local seenLine = where and BT.Lf("bounty_last_seen", where) or nil
  BT.Alerts.Push({
    title = L.alert_t_bounty_new,
    text = BT.Lf("alert_bounty_new", B.Tag(b), b.by or "?") .. "\n" ..
           BT.Lf("alert_bounty_reward", B.Money(b.reward), B.PayerText(b)) ..
           (seenLine and ("\n" .. seenLine) or ""),
    chat = BT.Lf("alert_bounty_new", BT.PlayerTag(b.target, { class = b.class, display = B.Display(b), noLevel = true }), b.by or "?") ..
           (seenLine and (" " .. seenLine) or ""),
    icon = B.BANNER_NEW,
    sound = "bounty_new",
    -- another guild's bounty: chat line unless my officers show their banners
    chatOnly = not BT.db.bountyAlerts or (b.from ~= nil and not BT.Network.ShowsBanners(b.from)),
  })
end

-- Only an officer of my guild confirms a kill (B.CanConfirmKill), so the
-- short status and the hunter's chat line always name an officer.
local sameActor
function B.AwaitingLabel(b) return L.bounty_unverified end

-- C reads "Confirmed by". A kill verified without it (saved by an older
-- version: V or nothing, a witness's vouch or a confirmation) reads
-- "Verified by": never infer who clicked from a record that does not say.
function B.ClaimLabel(b)
  if b.verified then
    local key=b.evidence=="C" and "detail_confirmed" or "detail_verified"
    return BT.Lf(key,b.verifiedBy or "?")
  end
  return b.evidence=="D" and L.bounty_detected or B.AwaitingLabel(b)
end

local function bannerClaimed(b, force)
  notice(b, "claimed")
  BT.Alerts.Push({
    title = L.alert_t_bounty_claimed,
    text = BT.Lf("alert_bounty_claimed", BT.PlayerTag(b.slainBy), B.Tag(b)) .. "\n" ..
           BT.Lf("alert_bounty_reward", B.Money(b.reward), B.PayerText(b)) ..
           ("\n|cffddd6cc" .. B.ClaimLabel(b) .. "|r"),
    chat = BT.Lf("alert_bounty_claimed", BT.FullName(b.slainBy), B.Display(b)),
    icon = B.BANNER_DEAD,
    sound = "bounty_claimed",
    chatOnly = not force and (not BT.db.bountyAlerts or (b.from ~= nil and not BT.Network.ShowsBanners(b.from))),
  })
end

-- ---------------------------------------------------------------------------
--  Actions
-- ---------------------------------------------------------------------------
-- Paying from the guild bank: an officer whose rank may take gold out of it
-- (the game's own answer; where the client can't tell, any officer).
function B.CanUseBank()
  if not BT.IsOfficerSelf() then return false end
  if CanWithdrawGuildBankMoney then
    local ok, can = pcall(CanWithdrawGuildBankMoney)
    if ok and type(can) == "boolean" then return can end
  end
  return true
end

-- A typed name in the wrong case ("grimgor", "GRIMGOR", "GrimGor") never
-- matches the player the game shows, so that bounty would never be sighted,
-- warned about or claimed. Spell it as a player I have seen; else the way the
-- game spells every name: one capital, the rest lower case.
-- Letters: A-Z and the accented Latin ones the game allows in names
-- (U+00C0-U+00DE and U+00E0-U+00FE, two bytes each in UTF-8, "\195" then
-- \128-\158 or \160-\190; not the signs U+00D7 and U+00F7). Any other
-- byte is left as typed. The typed name is never used as a pattern.
local function lowerLetter(c) return string.char(c:byte() + 32) end
local function lowerAccent(c) return c ~= "\151" and "\195" .. string.char(c:byte() + 32) or nil end
local function lowerName(s)
  return (s:gsub("[A-Z]", lowerLetter):gsub("\195([\128-\158])", lowerAccent))
end
local function capitalize(word)
  local a, b = word:byte(1, 2)
  if a >= 97 and a <= 122 then return string.char(a - 32) .. word:sub(2) end
  if a == 195 and b and b >= 160 and b <= 190 and b ~= 183 then return "\195" .. string.char(b - 32) .. word:sub(3) end
  return word
end
local function properName(name)
  local seen = BT.db and BT.db.seen
  local low = lowerName(name)
  if type(seen) == "table" then
    if seen[name] then return name end
    local found
    for known in pairs(seen) do
      -- (the same length: only the case differs; the first by name if two do)
      if type(known) == "string" and #known == #name and lowerName(known) == low and (not found or known < found) then found = known end
    end
    if found then return found end
  end
  return (low:gsub("%S+", capitalize))
end
B.ProperName = properName             -- (tests)
B.CLAIM_HINT_AFTER = 8                -- seconds after my own kill before the hint (see B.Claim)
-- Who confirms a kill (the guild's decision): up to 50g the hunter's own addon
-- does, from the killing blow it detected; over 50g only an officer does, and
-- the hunter sends them the screenshot taken at the kill. Any officer (or the
-- poster) can reopen a claimed bounty and ask for that screenshot.
B.LARGE = 500000                      -- copper: 50g
function B.Large(b) return (tonumber(b and b.reward) or 0) > B.LARGE end
-- a detected killing blow (evidence D) confirms itself on a bounty up to 50g
local function selfConfirms(b) return not b.from and not B.Large(b) end

-- f = { target, race, class, level, sex, guild, rank, reason, days, reward, payer, seen }
-- Returns the bounty, or nil + error key.
function B.Save(f, id)
  local target = BT.Short(BT.Trim(f.target))
  if target ~= "?" and target ~= "" then target = properName(target) end
  if target == "?" or target == "" then return nil, "bounty_err_name" end
  if BT.IsMe(target) then return nil, "bounty_err_self" end
  if BT.roster[target] then return nil, "bounty_err_guild" end
  local reason = BT.Trim(f.reason)
  if reason == "" then return nil, "bounty_err_reason" end
  if f.payer == B.GUILDBANK and not B.CanUseBank() then return nil, "bounty_err_bank" end
  -- always a reward ("Let an officer decide" is gone: an officer who can use
  -- the guild bank pays from it instead)
  if f.payer == B.DECIDE or (tonumber(f.reward) or 0) <= 0 then return nil, "bounty_err_reward" end

  local now = BT.Now()
  local b = id and db()[id]
  local isNew = not b
  if isNew and type(BT.BountyPay) == "table" and BT.BountyPay.Locked(BT.me) then return nil, "bounty_err_debt" end   -- (owes: pay first)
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
  b.level = positiveLevel(f.level) or 0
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
  b.reward = math.floor(math.max(0, math.min(tonumber(f.reward) or 0, 99999999)))
  if f.payer == B.DECIDE then
    b.payer, b.reward = B.DECIDE, 0
  else
    b.payer = (f.payer == B.GUILDBANK) and B.GUILDBANK or BT.Clip(BT.Trim(f.payer ~= "" and f.payer or BT.me), 40)
  end
  local seen = BT.Trim(f.seen)
  if seen ~= "" and seen ~= b.seen then
    b.seen, b.seenAt, b.seenBy = BT.Clip(seen, 60), now, BT.me
  end
  b.r1, b.r2 = math.max(now, (b.r1 or 0) + 1), now
  if BT.InGuild() and not b.from then b.boardGuild=BT.Identity() end

  sendAll(b)
  if BT.BountyPay and b.by == BT.me and b.payer == BT.me then BT.BountyPay.Consent(b.id, b.r1, b.reward) end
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
function sameActor(a, b)
  if a == b then return true end
  return type(BT.Rivals) == "table" and BT.Rivals.SamePlayer and BT.Rivals.SamePlayer(a, b) or false
end

-- D = the hunter's client detected a killing blow: a claim, never verified.
-- C = confirmed by hand by someone who may (B.CanConfirmKill): the only way
-- a kill becomes verified. (V, a witness's vouch, is no longer given: see
-- the mixed-versions note above the B3 handler.)
function B.Claim(b, killer, zone, manual, detected)
  if not b or b.status == "slain" or b.status == "removed" then return false end
  b.status = "slain"
  b.slainBy = BT.Short(killer)
  b.slainAt = BT.Now()
  b.slainZone = BT.Clip(zone or zoneText(), 60)
  b.claim = nil
  local byHand = manual and BT.IsOfficerSelf() and not BT.IsMe(b.slainBy) and not sameActor(BT.me,b.slainBy)
  b.evidence=byHand and "C" or (detected and not manual and b.slainBy==BT.me and "D" or nil)
  local auto = not byHand and b.evidence=="D" and selfConfirms(b)
  b.verified = (byHand or auto) or nil
  b.verifiedBy = byHand and BT.me or (auto and b.slainBy) or nil
  b.announced = true
  B.lastSlainAt = GetTime()
  send3(b)
  out(b, "BK", b.id, b.slainBy, b.slainZone, b.slainAt, b.evidence or "")
  bannerClaimed(b, true)
  changed()
  -- my own kill: say what still has to happen before the reward is owed (a
  -- moment later, clear of the banner; not if it was confirmed meanwhile).
  -- A bounty chat line, so it follows 'Bounty banners (new / claimed)'. It
  -- names only those who can confirm this kill (as B.AwaitingLabel).
  if BT.IsMe(b.slainBy) and not b.verified then
    local at = b.slainAt
    BT.After(B.CLAIM_HINT_AFTER, function()
      if BT.db.bountyAlerts and db()[b.id] == b and b.status == "slain" and b.slainAt == at and not b.verified
        and BT.IsMe(b.slainBy) then
        BT.Print(BT.Lf(B.Large(b) and "bounty_claim_next_large" or "bounty_claim_next", B.Display(b)))
      end
    end)
  end
  return true
end

-- Manual claim by the poster or an officer (verified only when an officer's).
function B.MarkSlain(id, killer)
  local b = db()[id]
  killer = BT.Short(BT.Trim(killer))
  if not b or not B.CanManage(b) or killer == "?" or BT.IsMe(killer) or sameActor(BT.me,killer) then return false end
  return B.Claim(b, killer, b.seen, true)
end

-- Confirming a kill by hand: the only way it becomes verified. Who may: an
-- officer of MY guild, for my guild's bounties and for a saved bounty of
-- another guild (b.from) alike. Not the poster. Never the hunter, nor a
-- linked character of the hunter (sameActor).
function B.CanConfirmKill(b)
  if not b or b.status ~= "slain" or b.verified or not b.slainBy then return false end
  if not BT.IsOfficerSelf() then return false end
  return not (BT.IsMe(b.slainBy) or sameActor(BT.me, b.slainBy))
end

function B.ConfirmKill(id)
  local b = db()[id]
  if not B.CanConfirmKill(b) then return false end
  b.verified, b.verifiedBy, b.evidence = true, BT.me, "C"
  if BT.Network and BT.Network.SayBounty then BT.Network.SayBounty(b, "slain") end
  send3(b)
  changed()
  return true
end

-- ---------------------------------------------------------------------------
--  Receiving
-- ---------------------------------------------------------------------------
local syncPending, syncToken = false, 0

local MAX_BOUNTIES = 400   -- saved records (active + recently closed), all guilds

local function getOrCreate(id, sender)
  id = clean(id, 40)
  if id == "" then return nil end
  local b = db()[id]
  if not b then
    local n = 0
    for _ in pairs(db()) do n = n + 1 end
    if n >= MAX_BOUNTIES then return nil end
    if sender and not Sec.Budget("bounty_new:" .. sender, 30, 600) then return nil end
    b = { id = id, status = "active", r1 = -1, r2 = -1, created = BT.Now() }
    db()[id] = b
  end
  return b
end

local function guildOnly(dist) return dist == "GUILD" or dist == "CHANNEL" end

local function inList(v, list)
  for _, x in ipairs(list) do if x == v then return true end end
  return false
end

-- Where did this message come from, as far as the SERVER can tell?
--   "guild": my guild channel, or the community channel from a sender the
--            Comms layer verified on my roster
--   "foreign": the community channel, claiming another guild (unverifiable)
local function origin(dist)
  if dist == "GUILD" or BT.Comms.fromOwn then return "guild" end
  return "foreign"
end

-- A bounty is CREATED only by its full description (B1). The other parts
-- (B2-B5) are ignored until then, so nobody can plant a record first.
-- For my guild's bounties the named poster must be on my roster; a version
-- from my guild replaces one that first arrived from outside.
BT.Comms.On("B1", function(sender, dist, gk, id, rev, target, race, class, level, sex, guild, rank, by, posted, expires, reward, payer)
  if B.IsWiped(posted) then return end
  if not guildOnly(dist) then return end
  rev, posted, expires = tonumber(rev), tonumber(posted), tonumber(expires)
  local now = BT.Now()
  if not rev or rev ~= math.floor(rev) or rev < 0 or rev > now + 300
    or not posted or posted ~= math.floor(posted) or posted < 0 or posted > now + 300
    or not expires or expires ~= math.floor(expires) or expires < 0
    or (expires ~= 0 and (expires < posted or expires > now + 30 * DAY + 300)) then return end
  by = BT.Short(clean(by, 40))
  local from = origin(dist)
  if from == "guild" and not Sec.IsGuildmate(by) then return end   -- invented poster
  local b = db()[clean(id, 40)]
  if b then
    if rev <= (b.r1 or -1) then return end
    if not mayChange(sender, b) then return end                      -- someone else's bounty
    if b.from and from == "guild" then return end                    -- an allied guild's bounty stays theirs
    if not b.from and from ~= "guild" then return end                -- and my guild's bounty stays ours
  end
  target = BT.Short(clean(target, 40))
  if target == "?" then return end
  local wasBank = b and b.payer == B.GUILDBANK
  if not b and from ~= "guild" and BT.Comms.fromVerified == false then return end   -- (a first contact never puts one on the board)
  if not b and from == "guild" and type(BT.BountyPay) == "table" and BT.BountyPay.Locked(by) then return end   -- (its poster owes for 3+ days: pay first)
  b = b or getOrCreate(id, sender)
  if not b then return end
  local knownBy = (b.by and b.by ~= "") and b.by or nil
  b.r1 = rev
  if from=="guild" and BT.InGuild() then b.boardGuild=BT.Identity() end
  b.target = target
  b.race = inList(race, B.RACES) and race or ""
  b.class = inList(class, B.CLASSES) and class or ""
  b.level = positiveLevel(level) or 0
  b.sex = tonumber(sex) or 0
  b.guild = clean(guild, 30)
  b.rank = clean(rank, 24)
  b.by = knownBy or by                                               -- the poster never changes
  b.posted = tonumber(posted) or 0
  b.expires = tonumber(expires) or 0
  b.reward = math.floor(math.max(0, math.min(tonumber(reward) or 0, 99999999)))
  payer = clean(payer, 40)
  -- only officers spend the guild bank: the SENDER must be a real officer of
  -- my guild (the poster, or an officer re-syncing it), or the bounty already
  -- was a guild-bank one; the "posted by" name in the message proves nothing
  if payer == B.GUILDBANK and not (from == "guild" and BT.IsOfficerName(b.by)
      and (BT.IsOfficerName(sender) or wasBank)) then
    payer = b.by
  end
  b.payer = payer
  if b.payer == B.DECIDE then b.reward = 0 end
  b.days = (b.expires > 0) and math.floor((b.expires - b.posted) / DAY + 0.5) or 0
  if from == "guild" then b.from = nil elseif not b.from then b.from = BT.Comms.fromGuild end
  changed()
end)

BT.Comms.On("B4", function(sender, dist, gk, id, rev, full, share)
  if not guildOnly(dist) then return end
  rev = tonumber(rev) or 0
  local b = db()[clean(id, 40)]
  if not b or not b.target or rev < (b.r4 or -1) then return end
  if not mayChange(sender, b) then return end
  b.r4 = rev
  b.full = clean(full, 40)
  b.share = (share ~= "0")
  changed()
end)

BT.Comms.On("B2", function(sender, dist, gk, id, rev, reason)
  if not guildOnly(dist) then return end
  rev = tonumber(rev) or 0
  local b = db()[clean(id, 40)]
  if not b or not b.target or rev <= (b.r2 or -1) then return end
  if not mayChange(sender, b) then return end
  b.r2 = rev
  b.reason = clean(reason, 150)
  changed()
end)

-- A kill claimed by someone who is neither the poster nor one of my officers:
--   from a guildmate (server-verified)  -> accepted (the poster or an officer can reopen it)
--   from outside my guild               -> kept as an UNCONFIRMED claim: no banner,
--                                          the poster or an officer confirms or rejects it
local function claimFrom(sender, dist, b, killer)
  if mayChange(sender, b) then return "accept" end
  if killer ~= sender then return "refuse" end
  if not Sec.Budget("bounty_claim:" .. sender, 5, 600) then return "refuse" end   -- a few claims per 10 min
  if origin(dist) == "guild" and Sec.IsGuildmate(sender) then return "accept" end
  return "pending"
end

-- a claim another addon reported (GrudgeLink.lua): never closes the bounty by
-- itself - the poster or an officer confirms it
function B.ClaimUnconfirmed(b, killer, zone, label)
  if not b or b.status ~= "active" or (b.claim and b.claim.by == killer) then return false end
  b.claim = { by = BT.Short(killer), at = BT.Now(), zone = clean(zone, 60), guild = clean(label or "?", 30) }
  changed()
  return true
end

local function pendingClaim(b, killer, zone)
  if b.claim and b.claim.by == killer then return end
  b.claim = { by = killer, at = BT.Now(), zone = clean(zone, 60), guild = BT.Comms.fromGuild }
  changed()
end

-- A self-report is never proof. Only the rostered hunter can supply D,
-- for the exact claim accepted above, never via a third-party relay.
local function recordDetection(b,sender,dist,killer,at,evidence)
  if evidence=="D" and not b.from and origin(dist)=="guild" and Sec.IsGuildmate(sender)
    and sender==killer and b.slainBy==killer and not b.verified and b.slainAt==at
    and at>=(b.posted or 0) and at>(b.reopenedAt or 0)
    and ((b.expires or 0)==0 or at<=b.expires) then
    b.evidence="D"
    if selfConfirms(b) then b.verified, b.verifiedBy = true, killer end
  end
end

-- Mixed versions. In 1.3.12 and older a guildmate's addon that saw the death
-- vouched for the kill (BV) and that made it verified (evidence V in the
-- 1.3.13 test builds, none before). That is gone: a kill is verified only
-- when someone who may confirm it does so by hand.
--   * BV is never sent and a received one changes nothing (reserved below).
--   * "Verified" in a B3 is believed, as before, only from the confirmer's own
--     client, on my guild's channel, when the game's roster says they may
--     confirm that kill, never from the hunter or a linked character of the
--     hunter. Evidence C is a confirmation by hand. No evidence is all that
--     1.3.12 and older send, for a confirmation and for their own vouch
--     alike: taken, since the sender is someone who may confirm that kill
--     (refusing it would lose every confirmation made on those versions).
--     An explicit V (or anything else) is refused, also from an officer: it
--     is a witness's vouch, not a decision.
--   * A kill already saved as verified stays verified, V included: nothing is
--     un-verified here, so debts and locks that rest on it do not move.
--   * An older client may still show "verified" for a kill I show as waiting,
--     until someone who may confirms it; then both agree.
local function mayConfirm(sender, b)
  return BT.IsOfficerName(sender) == true
end

BT.Comms.On("B3", function(sender, dist, gk, id, status, slainBy, slainAt, slainZone, seen, seenAt, seenBy, verifiedBy, evidence)
  if not guildOnly(dist) then return end
  local b = db()[clean(id, 40)]
  if not b or not b.target then return end
  slainAt = tonumber(slainAt) or 0
  if slainAt < 0 or slainAt > BT.Now() + 300 or slainAt ~= math.floor(slainAt) then return end
  -- status only moves forward (active -> slain / removed); a reopened bounty
  -- ignores closings dated before the reopening
  local rNew, rOld = STATUS_RANK[status] or 0, STATUS_RANK[b.status] or 0
  if rNew > rOld and not (status == "slain" and slainAt <= (b.reopenedAt or 0)) then
    local killer = BT.Short(clean(slainBy, 40))
    local verdict = (status == "slain") and claimFrom(sender, dist, b, killer)
      or (mayChange(sender, b) and "accept" or "refuse")
    if verdict == "accept" then
      b.status = status
      if status == "slain" then
        b.slainBy, b.slainAt, b.slainZone = killer, slainAt, clean(slainZone, 60)
        b.claim = nil
        b.verified, b.verifiedBy, b.evidence = nil, nil, nil
        B.lastSlainAt = GetTime()
      end
    elseif verdict == "pending" then
      pendingClaim(b, killer, slainZone)
    end
  end
  seenAt = tonumber(seenAt) or 0
  if seenAt > (b.seenAt or 0) and seenAt <= BT.Now() + 300 and seen and seen ~= "" then
    b.seen, b.seenAt, b.seenBy = clean(seen, 60), seenAt, BT.Short(clean(seenBy, 40))
  end
  if status=="slain" and b.status=="slain" then
    recordDetection(b,sender,dist,BT.Short(clean(slainBy,40)),slainAt,evidence)
  end
  -- "verified" travels with the status (sync), about the SAME claim. It is
  -- believed from my guild only, from the confirmer in person, never from
  -- the killer (see "Mixed versions" above).
  verifiedBy = BT.Short(clean(verifiedBy, 40))
  if status=="slain" and b.status == "slain" and not b.verified and verifiedBy ~= "?" and verifiedBy ~= b.slainBy
     and (evidence == "C" or evidence == nil or evidence == "")
     and sender == verifiedBy and not sameActor(sender, b.slainBy) and mayConfirm(sender, b)
     and origin(dist) == "guild" and slainAt == b.slainAt and BT.Short(clean(slainBy, 40)) == b.slainBy then
    b.verified, b.verifiedBy = true, verifiedBy
    b.evidence=evidence=="C" and "C" or nil
  end
  changed()
end)

BT.Comms.On("BN", function(sender, dist, gk, id)
  if not guildOnly(dist) then return end
  local b = db()[id]
  if b and B.IsActive(b) and b.by == sender and not b.newShown then
    b.newShown = true
    bannerNew(b)
  end
end)

BT.Comms.On("BK", function(sender, dist, gk, id, killer, zone, at, evidence)
  if not guildOnly(dist) then return end
  local b = db()[id]
  killer = BT.Short(clean(killer, 40))
  if not b or not b.target or b.announced or b.status == "removed" then return end
  if at==nil and b.reopenedAt then return end
  if at~=nil then
    at=tonumber(at)
    if not at or at~=math.floor(at) or at<=(b.reopenedAt or 0) or at>BT.Now()+300 or at<(b.posted or 0) then return end
  end
  if b.status=="slain" and (killer~=b.slainBy or (at and at~=b.slainAt)) then return end
  local verdict = claimFrom(sender, dist, b, killer)
  if verdict == "pending" then pendingClaim(b, killer, zone) return end
  if verdict ~= "accept" then return end
  if b.status ~= "slain" then
    b.status, b.slainBy, b.slainAt, b.slainZone = "slain", killer, at or BT.Now(), clean(zone, 60)
    b.verified, b.verifiedBy, b.evidence = nil, nil, nil
    B.lastSlainAt = GetTime()
  end
  if at then recordDetection(b,sender,dist,killer,at,evidence) end
  b.claim = nil
  b.announced = true
  bannerClaimed(b)
  changed()
end)

-- Reopen a claimed bounty (poster or my officers): undo a false claim.
local function resetClaim(b,at)
  b.status, b.slainBy, b.slainAt, b.slainZone, b.claim = "active", nil, nil, nil, nil
  b.announced, b.reopenedAt = nil, at
  b.verified, b.verifiedBy, b.evidence = nil, nil, nil
  -- A replacement hunter must not inherit payment for the previous claim.
  b.paid,b.got,b.forgiven=nil,nil,nil
end

BT.Comms.On("BR", function(sender, dist, gk, id, at)
  if not guildOnly(dist) then return end
  local b = db()[id]
  if not b or not b.target or not mayChange(sender, b) then return end
  at = tonumber(at) or 0
  if at~=math.floor(at) or at <= (b.reopenedAt or 0) or at < (b.slainAt or 0) or at > BT.Now() + 300 then return end
  resetClaim(b,at)
  changed()
end)

function B.Reopen(id)
  local b = db()[id]
  if not b or not B.CanManage(b) then return false end
  local at = BT.Now()
  resetClaim(b,at)
  out(b, "BR", b.id, at)
  changed()
  return true
end

function B.ConfirmClaim(id)
  local b = db()[id]
  if not b or not b.claim or not B.CanManage(b) or BT.IsMe(b.claim.by) or sameActor(BT.me,b.claim.by) then return false end
  local c = b.claim
  b.claim = nil
  return B.Claim(b, c.by, c.zone, true)
end

function B.RejectClaim(id)
  local b = db()[id]
  if not b or not b.claim or not B.CanManage(b) then return false end
  b.claim = nil
  changed()
  return true
end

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

-- Guild-only sync requests (login); one member answers, everybody merges.
BT.Comms.On("BQ", function(sender, dist, gk)
  if dist ~= "GUILD" or not BT.roster[sender] then return end
  if not Sec.Allow("bounty_sync", (BT.GuildName() or "") .. ":" .. sender, 30) then return end
  if type(BT.BountyPay) == "table" and not BT.IsMe(BT.Short(sender)) and Sec.Allow("bounty_pay_say", BT.Short(sender), 120) then
    BT.After(4 + math.random() * 10, BT.BountyPay.SayMine)          -- (my shares, payments and receipts)
  end
  if #syncPayload() == 0 or syncPending then return end
  syncToken = syncToken + 1
  local token, guild = syncToken, BT.GuildName()
  syncPending = true
  -- Officers answer first, members remain a fallback if none are online.
  local delay = BT.RealOfficerSelf() and (0.5 + math.random() * 2) or (6 + math.random() * 8)
  BT.After(delay, function()
    if not syncPending or token ~= syncToken then return end
    syncPending = false
    if BT.GuildName() ~= guild or not BT.roster[sender] then return end
    BT.Comms.Broadcast("BZ")
    for _, b in ipairs(syncPayload()) do sendAll(b) end
  end)
end)

BT.Comms.On("BZ", function(sender, dist)
  if dist == "GUILD" and BT.roster[sender] then syncPending = false end
end)
BT.Comms.On("BZC", function() end) -- retired community sync; keep wire kind reserved

-- Ask the allied guilds for their board (login, new alliance). Max once a minute.
local lastCommunitySync = 0
function B.RequestCommunitySync(force)
  if not force and GetTime() - lastCommunitySync < 60 then return end
  lastCommunitySync = GetTime()
  BT.Comms.Community("BQ")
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
  if B.OnNear then pcall(B.OnNear, b) end                         -- (the minimap glows red a while)
  if BT.db.bountyWarn and now - (lastWarn[b.id] or 0) >= (cfg().warnEvery or 300) then
    lastWarn[b.id] = now
    BT.Print(BT.Lf("bounty_nearby", b.target, B.Money(b.reward)))
    BT.PlaySound("bounty_new")
  end
end

-- ---------------------------------------------------------------------------
--  A wanted player dies in front of me: the picture (Settings). I saw it when
--  the game showed it: the honor-kill line, the player seen alive and then
--  dead (target / mouseover / nameplate), or the combat log where the client
--  allows it. Seeing a death proves nothing to anyone else: a kill is
--  confirmed by hand (B.ConfirmKill).
-- ---------------------------------------------------------------------------
local DEATH_WINDOW = 4
local deathSeen = {}     -- wanted target -> server time I saw it die
local lastAlive = {}     -- wanted target -> GUID and time of the last live sighting
local pendingShot,blockedUntil,loading=nil,0,false
local function resetSight()
  lastAlive,pendingShot,blockedUntil={},nil,GetTime()+3
end
BT.On("PLAYER_LEAVING_WORLD",function() loading=true; resetSight() end)
BT.On("PLAYER_ENTERING_WORLD",function() loading=false; resetSight() end)
BT.On("PLAYER_ALIVE",resetSight)
BT.On("PLAYER_UNGHOST",resetSight)
BT.On("PLAYER_DEAD",resetSight)
local function canShoot()
  return B.Enabled() and BT.db and BT.db.bountyShot~=false and Screenshot
    and not loading and GetTime()>=blockedUntil and BT.U(UnitIsDeadOrGhost,"player")==false
end
BT.On("SCREENSHOT_FAILED",function() pendingShot=nil end)
BT.On("SCREENSHOT_SUCCEEDED",function()
  local shot=pendingShot
  if not shot or not shot.sent then return end
  pendingShot=nil
  if GetTime()-shot.started>5 then return end
  local b=shot.b
  local mine=BT.IsMe(b.slainBy) and B.Large(b) and not b.verified
  BT.Print(BT.Lf("bounty_shot_taken",shot.name)..(mine and ("  "..L.bounty_shot_officer) or ""))
end)

-- bounty on that player: active, or claimed in the last 5 minutes
local function recentFor(name)
  local b = B.ForTarget(name)
  if b then return b end
  local now = BT.Now()
  for _, x in pairs(db()) do
    if x.target == name and x.status == "slain" and now - (x.slainAt or 0) <= 300 then return x end
  end
  return nil
end

-- Retired: a witness's vouch (see "Mixed versions" above the B3 handler).
-- Older clients still send it; the wire kind stays reserved and does nothing.
BT.Comms.On("BV", function() end)

-- one death = one time: the first moment I saw it
local function noteDeath(name)
  if not B.Enabled() then return end
  if not name or name == "?" then return end
  local b = recentFor(name)
  if not b then return end
  local now, old = BT.Now(), deathSeen[b.target]
  if not canShoot() or (b.status=="slain" and math.abs(now-(b.slainAt or 0))>DEATH_WINDOW) or (old and now-old<=120) or pendingShot then return end
  local shot={b=b,name=b.target,started=GetTime(),rev=b.r1}
  pendingShot=shot
  BT.After(.15,function()
    if pendingShot~=shot then return end
    if not canShoot() or GetTime()-shot.started>1 or recentFor(name)~=b
       or (b.status=="slain" and math.abs(BT.Now()-(b.slainAt or 0))>DEATH_WINDOW)
       or b.r1~=shot.rev or b.target~=shot.name then pendingShot=nil; return end
    shot.sent=true
    if not pcall(Screenshot) then pendingShot=nil; return end
    deathSeen[shot.name]=now
  end)
  BT.After(5,function() if pendingShot==shot then pendingShot=nil end end)
end

local function watching()
  return (B.wantedCount or 0) > 0 or (B.lastSlainAt and GetTime() - B.lastSlainAt < 300)
end

-- cheap pre-check on the plain unit name (runs on health events)
local function maybeWanted(short)
  if type(short) ~= "string" or (issecretvalue and issecretvalue(short)) then return false end
  if wanted[short] or (B.byFirst and B.byFirst[short]) then return true end
  local first = short:match("^(%S+)")
  if first and B.byFirst and B.byFirst[first] then return true end
  if B.lastSlainAt and GetTime() - B.lastSlainAt < 300 then
    for _, x in pairs(db()) do
      if x.target and x.target:find(short, 1, true) and (x.status == "slain" or x.claim) then return true end
    end
  end
  return false
end

-- a corpse found later is not a death I saw: I must have seen it alive just before
local function deadUnit(unit)
  if not unit or not BT.U(UnitExists, unit) or not BT.U(UnitIsPlayer, unit) or BT.U(UnitIsUnit, unit, "player") then return end
  if not maybeWanted(BT.U(UnitName, unit)) then return end
  local name = unitName(unit)
  if not name then return end
  local dead=BT.U(UnitIsDeadOrGhost,unit)
  if dead==nil or not canShoot() then return end
  if dead then
    local b = recentFor(name)
    local seen=b and lastAlive[b.target]
    if seen and seen.id==b.id and seen.rev==b.r1 and seen.guid==BT.U(UnitGUID,unit) and GetTime()-seen.at<=DEATH_WINDOW then
      lastAlive[b.target]=nil
      noteDeath(name)
    end
  else
    local b = B.ForTarget(name)
    local guid=BT.U(UnitGUID,unit)
    if b and guid then lastAlive[b.target]={guid=guid,at=GetTime(),id=b.id,rev=b.r1} end
  end
end

-- Rigging can switch the whole Bounty Board off: no tracking, no detection,
-- no banners (the shared data keeps arriving, so it's up to date when on again)
function B.Enabled() return not BT.db or BT.db.bountyBoard ~= false end

BT.On("UNIT_HEALTH", function(_, unit)
  if not B.Enabled() then return end
  if type(unit) ~= "string" or not watching() then return end
  if unit == "target" or unit == "mouseover" or unit:find("^nameplate") then deadUnit(unit) end
end)

local function rememberUnit(unit)
  if not unit or not BT.U(UnitExists, unit) or not BT.U(UnitIsPlayer, unit) or BT.U(UnitIsUnit, unit, "player") then return end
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

BT.On("PLAYER_TARGET_CHANGED", function() if B.Enabled() then rememberUnit("target") end end)
BT.On("UPDATE_MOUSEOVER_UNIT", function() if B.Enabled() then rememberUnit("mouseover") end end)
BT.On("NAME_PLATE_UNIT_ADDED", function(_, unit) if B.Enabled() then rememberUnit(unit) end end)

-- ---------------------------------------------------------------------------
--  Combat log: kills, deaths, sightings
-- ---------------------------------------------------------------------------
local band = bit and bit.band
local TYPE_PLAYER = COMBATLOG_OBJECT_TYPE_PLAYER or 0x400
local HOSTILE = COMBATLOG_OBJECT_REACTION_HOSTILE or 0x40
local myGUID, lastAttacker

local function isPlayer(flags) return band and type(flags) == "number" and band(flags, TYPE_PLAYER) > 0 end
local function isHostilePlayer(flags) return isPlayer(flags) and band(flags, HOSTILE) > 0 end

local function outsideBoard(b)
  return not BT.InGuild() or (b and b.boardGuild and b.boardGuild~=BT.Identity())
end

local function onMyKill(name, guid)
  if not B.Enabled() then return end
  local b = B.ForTarget(name)
  if b then noteDeath(name) end
  if outsideBoard(b) then
    if b and BT.AltClaims then BT.AltClaims.Record(b,zoneText()) end
    return
  end
  if b then B.Claim(b, BT.me, zoneText(), false, true);return end
  -- The honor chat line can precede PARTY_KILL for the same death.
  b=recentFor(name)
  if b and b.slainBy==BT.me and not b.verified and not b.evidence
    and math.abs(BT.Now()-b.slainAt)<=3 then
    b.evidence="D"
    if selfConfirms(b) then b.verified, b.verifiedBy = true, b.slainBy end
    send3(b)
    changed()
  end
end
-- (Rivals.lua reads the game's own PARTY_KILL / UNIT_DIED events on WoW: Forever)
B.KillDetected = onMyKill
B.NoteDeath = noteDeath

local function onCombatLog()
  if not CombatLogGetCurrentEventInfo then return end
  local _, sub, _, sGUID, sName, sFlags, _, dGUID, dName, dFlags = CombatLogGetCurrentEventInfo()
  if type(sub) ~= "string" or (issecretvalue and issecretvalue(sub)) then return end
  myGUID = myGUID or UnitGUID("player")

  -- any player death I can see (the picture)
  if sub == "UNIT_DIED" and type(dName) == "string" and isPlayer(dFlags) then
    noteDeath(BT.Short(dName))
    return
  end
  if sub == "PARTY_KILL" then
    if ((type(BT.Rivals) == "table" and BT.Rivals.IsOwnKiller and BT.Rivals.IsOwnKiller(sGUID)) or (sGUID and (sGUID == myGUID or sGUID == UnitGUID("pet")))) and type(dName) == "string" and isPlayer(dFlags) then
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
if B.combatLog then BT.On("COMBAT_LOG_EVENT_UNFILTERED", function(...) if B.Enabled() then onCombatLog(...) end end) end

-- Without the combat log --------------------------------------------------
-- Kills: the honor-kill line ("Name dies, honorable kill...") for a wanted player.
-- Everyone in the group gets that line and it does not say who landed the
-- blow, so in a group the claim waits a moment: if a groupmate's claim
-- arrives first, the bounty is theirs and this client claims nothing
-- (credit: CyberM00).
-- The victim is read from the line with the game's own text (COMBATLOG_HONORGAIN)
-- and compared as a whole name, so a bounty on "Al" is not claimed by a kill on
-- "Alara". The first %s of that text is the victim.
local honorPattern
local function honorVictim(msg)
  if honorPattern == nil then
    honorPattern = false
    local fmt = _G.COMBATLOG_HONORGAIN
    if type(fmt) == "string" then
      local pat, pos, first = "^", 1, true
      while true do
        local s, e = fmt:find("%%%d*%$?[sd]", pos)
        pat = pat .. (fmt:sub(pos, (s or #fmt + 1) - 1):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
        if not s then break end
        pat = pat .. (first and "(.-)" or ".-")
        first = false
        pos = e + 1
      end
      honorPattern = pat .. "$"
    end
  end
  return honorPattern and msg:match(honorPattern) or nil
end

-- `name` appears in `msg` as a whole word (no letter or number right before or after it)
local function hasWholeName(msg, name)
  local from = 1
  while true do
    local s, e = msg:find(name, from, true)
    if not s then return false end
    local before, after = msg:sub(s - 1, s - 1), msg:sub(e + 1, e + 1)
    local function inside(c) return c ~= "" and (c:match("[%w\128-\255]") ~= nil) end
    if not inside(before) and not inside(after) then return true end
    from = s + 1
  end
end

local function honorName(msg)
  local victim = honorVictim(msg)
  victim = victim and BT.Short(victim)
  local now = BT.Now()
  local function recentlyClosed(b)
    return b.target and (b.status == "slain" or b.claim) and now - (b.slainAt or (b.claim and b.claim.at) or 0) <= 300
  end
  if victim then
    for name in pairs(wanted) do
      if name == victim then return name end
    end
    for _, b in pairs(db()) do
      if recentlyClosed(b) and b.target == victim then return b.target end
    end
    return nil
  end
  -- the game's line could not be read: whole-name match instead of a plain search
  for name in pairs(wanted) do
    if hasWholeName(msg, name) then return name end
  end
  for _, b in pairs(db()) do
    if recentlyClosed(b) and hasWholeName(msg, b.target) then return b.target end
  end
  return nil
end

BT.On("CHAT_MSG_COMBAT_HONOR_GAIN", function(_, msg)
  if not B.Enabled() then return end
  if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
  local name = honorName(msg)
  if not name then return end
  noteDeath(name)                      -- (the picture)
  if B.combatLog or outsideBoard(B.ForTarget(name)) then return end -- honor alone cannot identify an external killer
  local grouped = (IsInGroup and IsInGroup()) or (GetNumGroupMembers and GetNumGroupMembers() > 0)
  local function claim()
    local b = B.ForTarget(name)
    if b and not outsideBoard(b) then B.Claim(b, BT.me, zoneText()) end
  end
  if grouped then BT.After(0.5 + math.random() * 2, claim) else claim() end
end)

-- Deaths: the last hostile player who had you targeted.
local function watchUnit(unit)
  if not unit or not BT.U(UnitExists, unit) or not BT.U(UnitIsPlayer, unit) then return end
  if not BT.U(UnitCanAttack, unit, "player") then return end
  if BT.U(UnitIsUnit, unit .. "target", "player") then
    local n = BT.UnitFullName(unit)
    if n then lastAttacker = { name = n, guid = BT.U(UnitGUID, unit), t = GetTime() } end
  end
end
B.WatchUnit = watchUnit

BT.On("UNIT_TARGET", function(_, unit)
  if not B.Enabled() then return end
  if B.combatLog or type(unit) ~= "string" then return end
  if unit == "target" or unit == "mouseover" or unit:find("^nameplate") then watchUnit(unit) end
end)

-- Auto bounty: N PvP deaths (Settings) in the same zone within a short while
-- (Config.bounty.autoWindow), whoever the killers: the death window
-- (HelpCall.lua) offers a WANTED poster on the one who killed me most there.
local function autoBountyInfo(name, deaths, byThem)
  local info = B.Lookup(name) or {}
  return {
    target = name, race = info.race, class = info.class, level = info.level, sex = info.sex,
    guild = info.guild, rank = info.rank, seen = zoneText(),
    reason = BT.Lf("autobounty_reason_zone", deaths, math.floor((cfg().autoWindow or 900) / 60), byThem),
  }
end

-- my PvP deaths of the last while: { t, z = zone, n = killer }; returns the
-- poster info when this zone reached the limit (and forgets that zone's streak)
function B.CountDeath(name, zone, now)
  local window, limit = cfg().autoWindow or 900, tonumber(BT.db.autoBounty) or 0
  local list = {}
  for _, e in ipairs(type(BT.db.pvpDeaths) == "table" and BT.db.pvpDeaths or {}) do
    if type(e) == "table" and now - (tonumber(e.t) or 0) <= window then list[#list + 1] = e end
  end
  list[#list + 1] = { t = now, z = zone, n = name }
  BT.db.pvpDeaths = list
  if limit <= 0 then return nil end
  local byName, count = {}, 0
  for _, e in ipairs(list) do
    if e.z == zone then count = count + 1; byName[e.n] = (byName[e.n] or 0) + 1 end
  end
  if count < limit then return nil end
  -- who killed me most here (a tie: the latest)
  local best, most = name, byName[name]
  for n, k in pairs(byName) do if k > most then best, most = n, k end end
  if B.ForTarget(best) then return nil end           -- (already wanted)
  local keep = {}
  for _, e in ipairs(list) do if e.z ~= zone then keep[#keep + 1] = e end end
  BT.db.pvpDeaths = keep                             -- (asked once per streak)
  return autoBountyInfo(best, count, most)
end

-- Call for help (HelpCall.lua): my PvP deaths within the window
-- (Config.bounty.helpWindow), whoever the killers (a group counts too).
function B.HelpStreak(now)
  local s = type(BT.db.helpStreak) == "table" and BT.db.helpStreak or nil
  if s and s.owner ~= BT.me then s = nil end
  local window, ts = cfg().helpWindow or 300, {}
  for _, t in ipairs(s and type(s.ts) == "table" and s.ts or {}) do
    if type(t) == "number" and now - t >= 0 and now - t <= window then ts[#ts + 1] = t end
  end
  ts[#ts + 1] = now
  BT.db.helpStreak = { owner = BT.me, ts = ts }
  return #ts
end

local function afterDeath(guess)
  -- the game's death recap says who really killed me (Rivals.lua); else the guess
  local rk = BT.Rivals and BT.Rivals.LastKiller and BT.Rivals.LastKiller()
  local a = rk and { name = rk.name, guid = rk.guid, t = GetTime() } or guess
  if not a or GetTime() - a.t > (cfg().attackerWindow or 15) + 3 then return end
  if BT.roster[a.name] then return end
  rememberGUID(a.name, a.guid)
  local d = BT.db.deathsBy[a.name] or { n = 0, total = 0 }
  d.n, d.total, d.last = (d.n or 0) + 1, (d.total or 0) + 1, BT.Now()
  d.zone = zoneText()
  d.times = nil                                    -- (before 1.3.13: the per-killer streak)
  BT.db.deathsBy[a.name] = d
  local zone = (GetRealZoneText and GetRealZoneText()) or ""
  local offer = B.CountDeath(a.name, zone, BT.Now())
  -- (open world only: a battleground's deaths never count toward the call)
  local streak = (IsInInstance and IsInInstance()) and 0 or B.HelpStreak(BT.Now())
  -- a chat line suggests calling for help after several PvP deaths in a few
  -- minutes; the death window offers the poster when the zone's streak is reached
  if BT.HelpCall and BT.HelpCall.OnDeath then
    BT.HelpCall.OnDeath({ killer = a.name, guid = a.guid, zone = zoneText(), bounty = offer,
      help = streak >= (tonumber(cfg().helpAfter) or 3), streak = streak })
  end
end

BT.On("PLAYER_DEAD", function()
  if not B.Enabled() then return end
  if not B.combatLog and not lastAttacker then
    watchUnit("target")
    for i = 1, 40 do watchUnit("nameplate" .. i) end
  end
  local guess = lastAttacker
  lastAttacker = nil
  BT.After(2, function() afterDeath(guess) end)   -- (after the death recap: Rivals.lua reads it at 1.5 s)
end)

-- Used by the "Test" entry of the board (shows both banners locally).
function B.TestBanners()
  local fake = { target = "Grimgor", by = BT.me or "?", reward = 500000, payer = B.GUILDBANK, slainBy = BT.me or "?" }
  BT.Alerts.testing = BT.Alerts.testing + 1               -- (capped test banners, see Alerts.lua A.Push)
  local ok, err = pcall(function()
    bannerNew(fake)
    bannerClaimed(fake, true)
  end)
  BT.Alerts.testing = BT.Alerts.testing - 1
  if not ok then BT.Err("bounty", err) end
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
  raceFile = B.RaceKey(raceFile, raceID)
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

-- /bt bounty probe (a test, on your current target): which of the game's
-- functions could give a better offline portrait. Run it on a guildmate, a
-- player of your faction and an enemy, and compare. Prints only; saves nothing.
function B.LookProbe()
  local u = "target"
  if not UnitExists(u) or not UnitIsPlayer(u) then BT.Print("probe: target a player first.") return end
  local function say(k, v) BT.Print("  " .. k .. ": " .. tostring(v)) end
  BT.Print("|cffe3d8c4Likeness probe|r - " .. (UnitName(u) or "?"))
  local _, raceFile, raceID = UnitRace(u)
  say("race / sex", tostring(raceFile) .. " (" .. tostring(raceID) .. ") / " .. tostring(UnitSex(u)))
  say("enemy", BT.U(UnitIsEnemy, "player", u))
  local okI, can = pcall(CanInspect or function() return nil end, u)
  say("CanInspect", okI and can)
  local m = CreateFrame("DressUpModel", nil, UIParent)
  m:SetSize(64, 64)
  m:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -200, 200)
  local okU = pcall(m.SetUnit, m, u)
  say("model SetUnit", okU)
  say("GetDisplayInfo", m.GetDisplayInfo and select(2, pcall(m.GetDisplayInfo, m)) or "no such function")
  if m.GetItemTransmogInfoList then
    local okL, list = pcall(m.GetItemTransmogInfoList, m)
    local n, sample = 0, {}
    if okL and type(list) == "table" then
      for slot, info in pairs(list) do
        if type(info) == "table" and (info.appearanceID or 0) > 0 then
          n = n + 1
          if #sample < 4 then sample[#sample + 1] = slot .. "=" .. info.appearanceID end
        end
      end
    end
    say("GetItemTransmogInfoList", okL and (n .. " appearances  " .. table.concat(sample, " ")) or ("error " .. tostring(list)))
  else
    say("GetItemTransmogInfoList", "no such function")
  end
  say("SetPortraitTextureFromCreatureDisplayID", SetPortraitTextureFromCreatureDisplayID ~= nil)
  say("SetKeepModelOnHide", m.SetKeepModelOnHide ~= nil)
  m:Hide()
  BT.Print("  (gear by inspect: only when CanInspect is true; the board then saves it on its own)")
end

BT.Comms.On("B5", function(sender, dist, gk, id, t, race, sex, items, by)
  if not guildOnly(dist) then return end
  local b = db()[clean(id, 40)]
  if not b or not b.target then return end              -- only for bounties we know (B1)
  t = tonumber(t) or 0
  if t > BT.Now() + 300 then return end                 -- no dates from the future
  if b.look and (b.look.t or 0) >= t then return end
  items = tostring(items or "")
  if not items:match("^[%d:,]*$") then items = "" end
  b.look = { t = t, race = tonumber(race) or 0, sex = tonumber(sex) or 0, items = items, by = BT.Short(clean(by, 40)) }
  changed()
end)

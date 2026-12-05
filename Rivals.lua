local ADDON, BT = ...

-- ============================================================================
--  Rivals: which enemy guilds kill the Fleet, and which the Fleet kills.
--  (Idea from Grudgekeeper's "Killed us" and "Versus", by vebjorn - MIT;
--  the way kills and deaths are read on WoW: Forever too.)
--
--  Forever keeps the combat log from addons, but in the open world it hands
--  us three things (never in instances or battlegrounds: nothing counts there):
--    PARTY_KILL   who landed a killing blow (me, my pet, my group) and on whom, by GUID
--    UNIT_DIED    a player died (a witness for someone's bounty claim)
--    the game's death recap (the "You died" line links it): who killed me
--  The enemy's GUILD comes from having seen them (Bounty.lua keeps players
--  seen on target, mouseover and nameplates, with their guild).
--
--  Each member tells only their OWN kills and deaths - on the guild channel
--  and on the Fleet channel - and nobody else's. A member who logs in asks
--  (RQ); guildmates online answer with their own since then, by whisper.
--  Officers mark one guild as THE rival (RT), shown first, with a "versus".
--    RK  t enemy guild class level zone race   I killed an enemy player
--    RD  t enemy guild class level zone race   an enemy player killed me
--    RQ  since                                  (GUILD) "what did I miss?"
--    RT  rev guild                              (GUILD, an officer) our marked rival ("" = none)
--  Only counts: a tampered client can at worst add made-up numbers under its
--  own name (limits per sender) - no gold, rank or permission depends on it.
-- ============================================================================
local R = {}
BT.Rivals = R
local L = BT.L
local Sec = BT.Security

local KEEP = 90 * 86400          -- events older than this are dropped
local MAX_EVENTS = 4000
local PAST, FUTURE = 30 * 86400, 300
local CLASSES = { WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, PRIEST = true, SHAMAN = true,
                  MAGE = true, WARLOCK = true, DRUID = true }
R.PERIODS = { 7, 30, 0 }          -- days (0 = all kept)

local function db()
  BT.db.rivals = BT.db.rivals or { ev = {} }
  BT.db.rivals.ev = BT.db.rivals.ev or {}
  return BT.db.rivals
end

local function secret(v) return issecretvalue and issecretvalue(v) end
local function whole(n)
  n = tonumber(n)
  if not n or n ~= n or n == math.huge or n == -math.huge or n ~= math.floor(n) then return nil end
  return n
end

-- a guild's name as sent: letters, spaces, ' and - only ("" = none / unknown)
local function cleanGuild(g)
  g = Sec.CleanText(g, 40)
  if g == "" or not g:match("^[%a\128-\255' %-]+$") then return "" end
  return g
end

local listeners = {}
function R.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed()
  for _, fn in ipairs(listeners) do pcall(fn) end
  if R.Refresh then R.Refresh() end
end

-- ---------------------------------------------------------------------------
--  Storing events: { t, k = "K"|"D", m = our member, s = their ship (guild),
--                    e = enemy, g = enemy guild, c = class, l = level, z = zone, r = race }
-- ---------------------------------------------------------------------------
local function trim()
  local ev, now = db().ev, BT.Now()
  local list = {}
  for key, e in pairs(ev) do
    if type(e) ~= "table" or now - (e.t or 0) > KEEP then ev[key] = nil else list[#list + 1] = { key = key, t = e.t } end
  end
  if #list <= MAX_EVENTS then return end
  table.sort(list, function(a, b) return a.t < b.t end)
  for i = 1, #list - MAX_EVENTS do ev[list[i].key] = nil end
end

local function store(e)
  local key = (e.m or "?"):lower() .. "|" .. e.k .. "|" .. e.t .. "|" .. e.e:lower()
  local ev = db().ev
  if ev[key] then return false end
  ev[key] = e
  local n = (db().n or 0) + 1
  db().n = n
  if n % 100 == 0 then trim() end
  return true
end
R.Store = store                   -- (tests)

-- ---------------------------------------------------------------------------
--  What we know of an enemy (Bounty.lua's players seen), freshened from a live unit
-- ---------------------------------------------------------------------------
local function known(name, guid)
  local info = {}
  local seen = BT.db.seen and BT.db.seen[name]
  if seen then for k, v in pairs(seen) do info[k] = v end end
  local unit = BT.Bounty and BT.Bounty.FindUnit and BT.Bounty.FindUnit(name)
  if unit then
    local g = GetGuildInfo and GetGuildInfo(unit)
    if type(g) == "string" and not secret(g) then info.guild = g end
    local l = UnitLevel(unit)
    if type(l) == "number" and not secret(l) and l > 0 then info.level = l end
    local _, c = UnitClass(unit)
    if type(c) == "string" and not secret(c) then info.class = c end
  end
  if guid and GetPlayerInfoByGUID and (not info.class or not info.race) then
    local ok, _, c, _, race = pcall(GetPlayerInfoByGUID, guid)
    if ok then
      if type(c) == "string" and not secret(c) and not info.class then info.class = c end
      if type(race) == "string" and not secret(race) and not info.race then info.race = race end
    end
  end
  return info
end

local function inWorld()
  if not IsInInstance then return true end
  local inside = IsInInstance()
  return not inside
end
R.InWorld = inWorld

local function zone()
  return (BT.Bounty and BT.Bounty.ZoneText and BT.Bounty.ZoneText()) or (GetZoneText and GetZoneText()) or ""
end

-- ---------------------------------------------------------------------------
--  Telling the Fleet
-- ---------------------------------------------------------------------------
local function fields(e) return e.t, e.e, e.g or "", e.c or "", e.l or 0, e.z or "", e.r or "" end

local function tell(e)
  local kind = e.k == "K" and "RK" or "RD"
  BT.Comms.Broadcast(kind, fields(e))
  if BT.HasSisterGuild() and BT.Comms.Fleet then BT.Comms.Fleet(kind, fields(e)) end
end

-- one of mine (k: "K" a kill, "D" a death)
local function mine(k, enemy, guid)
  if not BT.db or not enemy or enemy == "" or BT.roster[enemy] or not inWorld() then return nil end
  local info = known(enemy, guid)
  local e = {
    t = BT.Now(), k = k, m = BT.me, s = BT.GuildName() or "", e = enemy,
    g = cleanGuild(info.guild or ""), c = CLASSES[info.class or ""] and info.class or "",
    l = math.max(0, math.min(tonumber(info.level) or 0, 100)), z = Sec.CleanText(zone(), 40),
    r = Sec.CleanText(info.race or "", 20),
  }
  if store(e) then
    tell(e)
    changed()
  end
  return e
end
R.RecordKill = function(enemy, guid) return mine("K", enemy, guid) end
R.RecordDeath = function(enemy, guid) return mine("D", enemy, guid) end

-- ---------------------------------------------------------------------------
--  Reading kills and deaths (the open world only)
-- ---------------------------------------------------------------------------
local function playerName(guid)
  if type(guid) ~= "string" or secret(guid) or not guid:find("^Player%-") or not GetPlayerInfoByGUID then return nil end
  local ok, _, _, _, _, _, name = pcall(GetPlayerInfoByGUID, guid)
  if not ok or type(name) ~= "string" or secret(name) or name == "" then return nil end
  return BT.Short(name)
end

local function isMine(guid)
  if type(guid) ~= "string" then return false end
  if guid == UnitGUID("player") then return true end
  return UnitExists("pet") and guid == UnitGUID("pet") or false
end

-- PARTY_KILL: my (or my pet's) killing blow - a kill, and a bounty claimed
function R.OnPartyKill(attacker, victim)
  if secret(attacker) or secret(victim) or not inWorld() then return end
  local name = playerName(victim)
  if not name then return end
  if isMine(attacker) then
    R.RecordKill(name, victim)
    if BT.Bounty and BT.Bounty.KillDetected then BT.Bounty.KillDetected(name) end
  elseif BT.Bounty and BT.Bounty.NoteDeath then
    BT.Bounty.NoteDeath(name)                     -- (a groupmate's: I am a witness)
  end
end

-- UNIT_DIED: a player died in front of me - a witness for someone's claim
function R.OnUnitDied(guid)
  if secret(guid) or not inWorld() then return end
  local name = playerName(guid)
  if name and BT.Bounty and BT.Bounty.NoteDeath then BT.Bounty.NoteDeath(name) end
end

-- my death: who landed the blow, by the game's death recap (the "You died"
-- line links its id). Only an enemy PLAYER counts: a Player- GUID, or a name
-- of a player we saw - a mob's name is never one.
local recapId, lastKiller, deathPending = nil, nil, false
local function fromRecap(id)
  if not (C_DeathRecap and C_DeathRecap.GetRecapEvents) then return nil end
  local ok, events = pcall(C_DeathRecap.GetRecapEvents, id)
  if not ok or type(events) ~= "table" or secret(events) or #events == 0 then return nil end
  local blow = events[1]
  for _, e in ipairs(events) do                   -- (the blow that killed overkilled)
    if type(e) == "table" and type(e.overkill) == "number" and not secret(e.overkill) and e.overkill > 0 then blow = e break end
  end
  if type(blow) ~= "table" or type(blow.sourceName) ~= "string" or secret(blow.sourceName) then return nil end
  local guid = blow.sourceGUID
  if type(guid) ~= "string" or secret(guid) or guid == "" then guid = nil end
  return BT.Short(blow.sourceName), guid
end

function R.ResolveDeath()
  deathPending = false
  local id = recapId
  recapId = nil
  if not inWorld() then return end
  local name, guid = fromRecap(id)
  if not name and id then name, guid = fromRecap(nil) end
  if not name then return end
  if guid and not guid:find("^Player%-") then return end                 -- (a mob, a guard, a pet)
  if not guid and not (BT.db.seen and BT.db.seen[name]) then return end  -- (a name we never saw as a player)
  local s = BT.db.seen and BT.db.seen[name]
  if s and s.enemy == false then return end                              -- (someone of my side)
  lastKiller = { name = name, guid = guid, t = GetTime() }
  R.RecordDeath(name, guid)
end

-- who killed me just now, by the recap (Bounty.lua's auto bounty asks)
function R.LastKiller()
  if lastKiller and GetTime() - lastKiller.t <= 10 then return lastKiller end
  return nil
end

BT.On("PARTY_KILL", function(_, attacker, victim) R.OnPartyKill(attacker, victim) end)
BT.On("UNIT_DIED", function(_, guid) R.OnUnitDied(guid) end)
BT.On("CHAT_MSG_SYSTEM", function(_, text)
  if type(text) ~= "string" or secret(text) then return end
  local id = text:match("|Hdeath:(%d+)|h")
  if id then recapId = tonumber(id) end
end)
BT.On("PLAYER_DEAD", function()
  if deathPending then return end
  deathPending = true
  BT.After(1.5, R.ResolveDeath)                   -- (the recap and its line come just after)
end)

-- ---------------------------------------------------------------------------
--  Hearing the Fleet
-- ---------------------------------------------------------------------------
local askedAt = -1e9
local function heard(kind, sender, dist, t, enemy, guild, class, level, zoneName, race)
  local ship
  if dist == "GUILD" then
    if not BT.roster[sender] or BT.IsMe(sender) then return end
    ship = BT.GuildName()
  elseif dist == "CHANNEL" then
    if BT.Comms.fromChannel ~= "fleet" or not BT.Comms.fromVerified or BT.Comms.fromOwn then return end
    if not BT.IsSisterGuild(BT.Comms.fromGuild) then return end
    ship = BT.Comms.fromGuild
  elseif dist == "WHISPER" then
    -- (answers to my RQ: guildmates only, while I am waiting for them)
    if not BT.roster[sender] or GetTime() - askedAt > 120 then return end
    ship = BT.GuildName()
  else
    return
  end
  if not Sec.Budget("rivals:" .. sender, 40, 600) then return end
  t = whole(t)
  local now = BT.Now()
  if not t or t < now - PAST or t > now + FUTURE then return end
  enemy = BT.Short(Sec.CleanName(enemy or "", 40))
  if enemy == "" or enemy == "?" or BT.roster[enemy] then return end
  local e = {
    t = t, k = kind == "RK" and "K" or "D", m = BT.Short(sender), s = ship or "", e = enemy,
    g = cleanGuild(guild), c = CLASSES[class or ""] and class or "",
    l = math.max(0, math.min(whole(level) or 0, 100)), z = Sec.CleanText(zoneName, 40),
    r = Sec.CleanText(race, 20),
  }
  if store(e) then changed() end
end
BT.Comms.On("RK", function(sender, dist, gk, ...) heard("RK", sender, dist, ...) end)
BT.Comms.On("RD", function(sender, dist, gk, ...) heard("RD", sender, dist, ...) end)

-- a guildmate logged in: my own kills and deaths since then, by whisper
BT.Comms.On("RQ", function(sender, dist, gk, since)
  if dist ~= "GUILD" or not BT.roster[sender] or BT.IsMe(sender) then return end
  since = whole(since) or 0
  since = math.max(since, BT.Now() - 7 * 86400)
  if R.Tracked() and BT.RealOfficerSelf() and Sec.Allow("rivals_rt", "me", 300) then
    BT.After(1 + math.random() * 4, R.SendTrack)
  end
  if not Sec.Allow("rivals_rq", sender, 300) then return end
  local list = {}
  for _, e in pairs(db().ev) do
    if e.m and BT.IsMe(e.m) and e.t > since then list[#list + 1] = e end
  end
  if #list == 0 then return end
  table.sort(list, function(a, b) return a.t > b.t end)
  BT.After(2 + math.random() * 8, function()
    for i = 1, math.min(#list, 20) do
      local e = list[i]
      BT.Comms.Whisper(BT.WhisperTarget(sender), e.k == "K" and "RK" or "RD", fields(e))
    end
  end)
end)

function R.Ask()
  if not BT.db or not BT.InGuild() then return end
  askedAt = GetTime()
  local last = BT.db.rivalsLast or 0
  BT.Comms.Broadcast("RQ", last)
end

-- ---------------------------------------------------------------------------
--  The marked rival (officers)
-- ---------------------------------------------------------------------------
local function trackData()
  local g = BT.GuildName()
  if not g then return nil end
  BT.db.rivalTrack = BT.db.rivalTrack or {}
  return BT.db.rivalTrack, g:lower()
end

function R.Tracked()
  local t, k = trackData()
  local d = t and t[k]
  return d and d.g ~= "" and d.g or nil
end

function R.SendTrack()
  local t, k = trackData()
  local d = t and t[k]
  if d then BT.Comms.Broadcast("RT", d.rev or 0, d.g or "") end
end

function R.Track(g)
  if not BT.RealOfficerSelf() then BT.Print(L.rivals_officers_only) return false end
  local t, k = trackData()
  if not t then return false end
  local old = t[k]
  t[k] = { g = cleanGuild(g or ""), rev = math.max(BT.Now(), ((old and old.rev) or 0) + 1), by = BT.me }
  R.SendTrack()
  changed()
  return true
end

BT.Comms.On("RT", function(sender, dist, gk, rev, g)
  if dist ~= "GUILD" or not BT.IsOfficerName(sender) then return end
  rev = whole(rev)
  local t, k = trackData()
  if not t or not rev or rev <= 0 or rev > BT.Now() + FUTURE then return end
  if rev <= ((t[k] and t[k].rev) or 0) then return end
  t[k] = { g = cleanGuild(g or ""), rev = rev, by = BT.Short(sender) }
  changed()
end)

-- ---------------------------------------------------------------------------
--  Counting
-- ---------------------------------------------------------------------------
local function since(days) return (days and days > 0) and (BT.Now() - days * 86400) or 0 end

-- every enemy guild: { g, killedUs, weKilled, last, worst = {name, n}, players }
function R.Guilds(days)
  local from = since(days)
  local by, perEnemy = {}, {}
  for _, e in pairs(db().ev) do
    if e.t >= from then
      local key = e.g ~= "" and e.g:lower() or ""
      local row = by[key]
      if not row then row = { g = e.g, killedUs = 0, weKilled = 0, last = 0, players = 0 }; by[key] = row end
      if e.k == "D" then row.killedUs = row.killedUs + 1 else row.weKilled = row.weKilled + 1 end
      if e.t > row.last then row.last = e.t end
      perEnemy[key] = perEnemy[key] or {}
      local p = perEnemy[key][e.e:lower()]
      if not p then p = { name = e.e, n = 0 }; perEnemy[key][e.e:lower()] = p; row.players = row.players + 1 end
      if e.k == "D" then p.n = p.n + 1 end
    end
  end
  local tracked = R.Tracked()
  local out = {}
  for key, row in pairs(by) do
    for _, p in pairs(perEnemy[key]) do
      if p.n > 0 and (not row.worst or p.n > row.worst.n) then row.worst = p end
    end
    row.tracked = tracked ~= nil and key == tracked:lower()
    out[#out + 1] = row
  end
  table.sort(out, function(a, b)
    if a.tracked ~= b.tracked then return a.tracked end
    if (a.g == "") ~= (b.g == "") then return b.g == "" end           -- (unknown guild last)
    if a.killedUs ~= b.killedUs then return a.killedUs > b.killedUs end
    if a.weKilled ~= b.weKilled then return a.weKilled > b.weKilled end
    return a.g < b.g
  end)
  return out
end

-- one guild: totals, its players, our best, the latest fights
function R.Versus(g, days)
  local from = since(days)
  local key = (g or ""):lower()
  local v = { g = g, killedUs = 0, weKilled = 0, players = {}, fights = {} }
  local players, ours = {}, {}
  for _, e in pairs(db().ev) do
    if e.t >= from and e.g:lower() == key then
      local p = players[e.e:lower()]
      if not p then p = { name = e.e, class = e.c, level = e.l, killedUs = 0, weKilled = 0, last = 0 }; players[e.e:lower()] = p end
      if e.c ~= "" then p.class = e.c end
      if (e.l or 0) > (p.level or 0) then p.level = e.l end
      if e.t > p.last then p.last = e.t end
      if e.k == "D" then
        p.killedUs, v.killedUs = p.killedUs + 1, v.killedUs + 1
      else
        p.weKilled, v.weKilled = p.weKilled + 1, v.weKilled + 1
        ours[e.m:lower()] = ours[e.m:lower()] or { name = e.m, n = 0 }
        ours[e.m:lower()].n = ours[e.m:lower()].n + 1
      end
      v.fights[#v.fights + 1] = e
    end
  end
  for _, p in pairs(players) do
    v.players[#v.players + 1] = p
    if p.killedUs > 0 and (not v.worst or p.killedUs > v.worst.killedUs) then v.worst = p end
  end
  for _, o in pairs(ours) do if not v.best or o.n > v.best.n then v.best = o end end
  table.sort(v.players, function(a, b)
    local fa, fb = a.killedUs + a.weKilled, b.killedUs + b.weKilled
    if fa ~= fb then return fa > fb end
    return a.name < b.name
  end)
  table.sort(v.fights, function(a, b) return a.t > b.t end)
  return v
end

-- a bounty on one of them, the form filled in (Roleplay.lua's)
function R.OfferBounty(p, g, n)
  if not BT.Roleplay or not BT.Roleplay.OfferAutoBounty then return end
  local info = BT.Bounty and BT.Bounty.Lookup and BT.Bounty.Lookup(p.name) or {}
  BT.Roleplay.OfferAutoBounty({
    target = p.name, race = info.race, class = info.class or p.class, level = info.level or p.level, sex = info.sex,
    guild = info.guild or g, rank = info.rank, seen = info.zone,
    reason = BT.Lf("rivals_bounty_reason", n or p.killedUs or 0),
  })
end

-- ---------------------------------------------------------------------------
--  Lifecycle
-- ---------------------------------------------------------------------------
BT.On("PLAYER_LOGIN", function()
  BT.After(40, R.Ask)
  BT.After(60, function() if R.Tracked() and BT.RealOfficerSelf() and Sec.Allow("rivals_rt", "me", 300) then R.SendTrack() end end)
end)
BT.On("PLAYER_LOGOUT", function() if BT.db then BT.db.rivalsLast = BT.Now() end end)

-- ============================================================================
--  The window: every rival guild, or one guild "versus" the Fleet
-- ============================================================================
local UI = BT.UI
local C = UI.colors
local win, list, pList, period, current = nil, nil, nil, 2, nil     -- (current: the guild shown, nil = all)
local perBtn, backBtn, markBtn, bountyBtn

local function ago(t) return (BT.Bounty and BT.Bounty.Ago and BT.Bounty.Ago(t)) or "" end
local function guildName(g) return (g and g ~= "") and g or L.rivals_no_guild end
local function days() return R.PERIODS[period] end
local function periodText()
  local d = days()
  return d > 0 and BT.Lf("bank_days", d) or L.bank_all_time
end
local function classed(name, class)
  return (class and class ~= "" and BT.ClassHex and BT.ClassHex(class) or "|cffffffff") .. name .. "|r"
end

function R.Refresh()
  if not win or not win:IsShown() then return end
  perBtn:SetLabel(periodText())
  local officer = BT.RealOfficerSelf()
  if not current then
    win.title:SetText(L.rivals_title)
    local rows = R.Guilds(days())
    list:SetData(rows, true)
    list.frame:Show()
    pList.frame:Hide()
    win.headG:Show()
    win.headP:Hide()
    backBtn:Hide()
    markBtn:Hide()
    bountyBtn:Hide()
    local tr = R.Tracked()
    win.note:SetText(tr and BT.Lf("rivals_marked", tr) or L.rivals_note)
    win.empty:SetShown(#rows == 0)
    return
  end
  local v = R.Versus(current, days())
  win.title:SetText(BT.Lf("rivals_versus_title", guildName(current)))
  pList:SetData(v.players, true)
  list.frame:Hide()
  pList.frame:Show()
  win.headG:Hide()
  win.headP:Show()
  backBtn:Show()
  local isMarked = R.Tracked() and current ~= "" and R.Tracked():lower() == current:lower()
  markBtn:SetShown(officer and current ~= "")
  markBtn:SetLabel(isMarked and L.rivals_unmark or L.rivals_mark)
  bountyBtn:SetShown(v.worst ~= nil)
  bountyBtn.player = v.worst
  -- the score: the Fleet - them; who leads; their worst and our best
  local lead = v.weKilled > v.killedUs and L.rivals_we_lead or (v.weKilled < v.killedUs and L.rivals_they_lead or L.rivals_even)
  local parts = { BT.Lf("rivals_score", v.weKilled, v.killedUs, guildName(current)) .. "  |cffbbbbbb" .. lead .. "|r" }
  if v.worst then parts[#parts + 1] = BT.Lf("rivals_worst", classed(v.worst.name, v.worst.class), v.worst.killedUs) end
  if v.best then parts[#parts + 1] = BT.Lf("rivals_best", v.best.name, v.best.n) end
  win.note:SetText(table.concat(parts, "     "))
  win.empty:SetShown(#v.players == 0)
end

local function cycle(dir)
  period = (period - 1 + (dir or 1)) % #R.PERIODS + 1
  R.Refresh()
end

local function showGuild(g)
  current = g
  R.Refresh()
end

function R.Open(g)
  if not win then
    win = UI.Window("BlacktideRivalsFrame", 720, 560, nil, { plaqueW = 340 })
    win.hintFn = function() return L.hint_rivals end
    local c = win.content
    perBtn = UI.Button(c, 130, 24, nil, function(_, btn) cycle(btn == "RightButton" and -1 or 1) end)
    perBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    perBtn:SetPoint("TOPRIGHT", 0, 0)
    perBtn:SetPadKey("PAD4")
    backBtn = UI.Button(c, 140, 24, "rivals_all", function() showGuild(nil) end)
    backBtn:SetPoint("TOPLEFT", 0, 0)
    markBtn = UI.Button(c, 160, 24, nil, function()
      local tr = R.Tracked()
      if tr and current and tr:lower() == current:lower() then R.Track("") else R.Track(current) end
    end)
    markBtn:SetPoint("LEFT", backBtn, "RIGHT", 6, 0)
    bountyBtn = UI.Button(c, 190, 24, "rivals_bounty", function()
      if bountyBtn.player then R.OfferBounty(bountyBtn.player, current, bountyBtn.player.killedUs) end
    end)
    bountyBtn:SetPoint("RIGHT", perBtn, "LEFT", -6, 0)
    win.note = UI.Text(c, "GameFontHighlightSmall")
    win.note:SetPoint("TOPLEFT", 0, -32)
    win.note:SetPoint("RIGHT", 0, 0)
    win.note:SetJustifyH("LEFT")

    local function heads(list2)
      local f = CreateFrame("Frame", nil, c)
      f:SetAllPoints()
      for _, h in ipairs(list2) do
        local fs = UI.Text(f, "GameFontNormalSmall", h[1])
        fs:SetPoint("TOPLEFT", h[2], -56)
        if h[3] then fs:SetWidth(h[3]); fs:SetJustifyH("RIGHT") end
        fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
      end
      return f
    end
    win.headG = heads({ { "rivals_col_guild", 8 }, { "rivals_col_killed_us", 230, 100 }, { "rivals_col_we_killed", 340, 100 },
                        { "rivals_col_worst", 460 }, { "rivals_col_last", 600 } })
    win.headP = heads({ { "rivals_col_player", 8 }, { "rivals_col_killed_us", 260, 100 }, { "rivals_col_we_killed", 370, 100 },
                        { "rivals_col_last", 500 } })

    list = UI.VList(c, {
      rows = 15, rowH = 26, width = 680,
      cols = { { x = 8, w = 218 }, { x = 230, w = 100, justify = "RIGHT" }, { x = 340, w = 100, justify = "RIGHT" },
               { x = 460, w = 136 }, { x = 600, w = 76 } },
    })
    list.frame:SetPoint("TOPLEFT", 0, -72)
    list.render = function(row, r)
      row.cols[1]:SetText((r.tracked and "|cffff5544>|r " or "") .. (r.g ~= "" and ("|cffffd100" .. r.g .. "|r") or ("|cff999999" .. L.rivals_no_guild .. "|r")))
      row.cols[2]:SetText(r.killedUs > 0 and ("|cffff7766" .. r.killedUs .. "|r") or "0")
      row.cols[3]:SetText(r.weKilled > 0 and ("|cff66dd66" .. r.weKilled .. "|r") or "0")
      row.cols[4]:SetText(r.worst and (r.worst.name .. " |cffbbbbbb(" .. r.worst.n .. ")|r") or "")
      row.cols[5]:SetText("|cffbbbbbb" .. ago(r.last) .. "|r")
    end
    list.onActivate = function(r) showGuild(r.g) end
    list.onClick = function(r, _, button) if button == "LeftButton" then showGuild(r.g) end end
    list.onEnter = function(row, r)
      GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
      GameTooltip:SetText(guildName(r.g), 1, 0.82, 0)
      GameTooltip:AddLine(BT.Lf("rivals_tip_guild", r.killedUs, r.weKilled, r.players), 0.9, 0.9, 0.9, true)
      if r.tracked then GameTooltip:AddLine(L.rivals_tip_marked, 1, 0.4, 0.33, true) end
      GameTooltip:AddLine(L.rivals_tip_open, 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end
    list.onLeave = function() GameTooltip:Hide() end

    pList = UI.VList(c, {
      rows = 15, rowH = 26, width = 680,
      cols = { { x = 8, w = 248 }, { x = 260, w = 100, justify = "RIGHT" }, { x = 370, w = 100, justify = "RIGHT" }, { x = 500, w = 170 } },
    })
    pList.frame:SetPoint("TOPLEFT", 0, -72)
    pList.render = function(row, p)
      row.cols[1]:SetText(classed(p.name, p.class) .. ((p.level or 0) > 0 and (" |cffbbbbbb(" .. p.level .. ")|r") or ""))
      row.cols[2]:SetText(p.killedUs > 0 and ("|cffff7766" .. p.killedUs .. "|r") or "0")
      row.cols[3]:SetText(p.weKilled > 0 and ("|cff66dd66" .. p.weKilled .. "|r") or "0")
      row.cols[4]:SetText("|cffbbbbbb" .. ago(p.last) .. "|r")
    end
    local function playerMenu(p)
      local items = {}
      if BT.Bounty and BT.Bounty.ForTarget and BT.Bounty.ForTarget(p.name) then
        items[#items + 1] = { text = L.rivals_has_bounty }
      else
        items[#items + 1] = { text = L.rivals_bounty_on, onClick = function() R.OfferBounty(p, current, p.killedUs) end }
      end
      items[#items + 1] = { text = L.cancel }
      UI.Menu(p.name, items)
    end
    pList.onActivate = playerMenu
    pList.onClick = function(p, _, button) if button == "LeftButton" then playerMenu(p) end end
    pList.onEnter = function(row, p)
      GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
      GameTooltip:SetText(classed(p.name, p.class), 1, 1, 1)
      GameTooltip:AddLine(BT.Lf("rivals_tip_player", p.killedUs, p.weKilled), 0.9, 0.9, 0.9, true)
      local b = BT.Bounty and BT.Bounty.ForTarget and BT.Bounty.ForTarget(p.name)
      if b then GameTooltip:AddLine(L.rivals_has_bounty, 1, 0.82, 0, true) end
      GameTooltip:Show()
    end
    pList.onLeave = function() GameTooltip:Hide() end
    pList.frame:Hide()

    win.empty = UI.Text(c, "GameFontDisable")
    win.empty:SetPoint("TOP", 0, -170)
    win.empty:SetWidth(600)
    win.empty:SetText(L.rivals_empty)
    win.ctx.onAction = function(action)
      if action == "BACK" then
        if current then showGuild(nil) else win:Hide() end
        return
      end
      if action == "LEFT" then cycle(-1) return end
      if action == "RIGHT" then cycle(1) return end
      if current then pList:HandleAction(action) else list:HandleAction(action) end
    end
  end
  current = g
  win:Show()
  win:Raise()
  R.Refresh()
end

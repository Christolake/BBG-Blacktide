local ADDON, BT = ...

-- ============================================================================
--  Rivals: which enemy guilds kill the Fleet, and which the Fleet kills.
--  (Idea from Grudgekeeper's "Killed us" and "Versus", by vebjorn - MIT;
--  the way kills and deaths are read on WoW: Forever too.)
--
--  Forever keeps the combat log from addons, but in the open world it hands
--  us (never in instances or battlegrounds: nothing counts there):
--    PARTY_KILL   who landed a killing blow (me, my pet, ANYONE IN MY GROUP), on whom, by GUID
--    UNIT_DIED    a player died in front of me
--    the game's death recap (the "You died" line links it): who killed me
--  The enemy's GUILD comes from having seen them (Bounty.lua keeps players
--  seen on target, mouseover and nameplates, with their guild).
--
--  Trust (an addon runs on each player's PC: a modified one can say anything
--  under its own name - so nothing here rests on one player's word alone):
--    * each member tells only their OWN kills and deaths, from a sender the
--      game vouches for (guild roster / verified Fleet member); nobody passes
--      on anyone else's; the same event twice counts once;
--    * limits: 12 own events per 10 minutes; live ones only from the last 10
--      minutes, a login's catch-up only from the last 7 days; at most 3 a day
--      against the same enemy count, per member (no farming a friendly enemy);
--    * WITNESSES: a groupmate's own game shows them the kill (PARTY_KILL names
--      the killer) and a guildmate nearby sees one of us die (UNIT_DIED): they
--      vouch for it (RW). A witness who is the same player (a linked alt)
--      doesn't count. An event with a witness is VERIFIED; solo ones count,
--      unverified;
--    * bounties use VERIFIED deaths only ("their worst", the reason given);
--    * officers can void a member's events for a time (RX), and see an audit
--      of every member (bursts, farming, few witnesses, always the same one).
--
--    RK  t enemy guild class level zone race victimGUID   I killed an enemy player
--    RDE t enemy guild class level zone race              an enemy player killed me
--    RW  member t kind enemy                              I witnessed that (K or D)
--    RQ  since                                            (GUILD) "what did I miss?"
--    RT  rev guild                                        (GUILD, an officer) our marked rival
--    RX  rev member from to                               (an officer) void a member's events
--                                                         between from and to (0 0: restore)
-- ============================================================================
local R = {}
BT.Rivals = R
local L = BT.L
local Sec = BT.Security

local KEEP = 90 * 86400          -- events older than this are dropped
local MAX_EVENTS = 4000
local LIVE, CATCHUP, FUTURE = 600, 7 * 86400, 300
local OWN_LIMIT, WITNESS_LIMIT, PER_DAY = 12, 30, 3
local SEEN_FOR = 120             -- a witness's observation waits this long for the event (seconds)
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

local function eventKey(member, kind, t, enemy)
  return (member or "?"):lower() .. "|" .. kind .. "|" .. tostring(t) .. "|" .. (enemy or "?"):lower()
end
R.EventKey = eventKey

-- two names, one player? (themselves, or characters linked to each other)
local function samePlayer(a, b)
  if not a or not b then return false end
  if BT.Short(a):lower() == BT.Short(b):lower() then return true end
  local group = type(BT.Links) == "table" and BT.Links.Group and BT.Links.Group(a)
  for _, m in ipairs(group or {}) do
    if BT.Short(m):lower() == BT.Short(b):lower() then return true end
  end
  return false
end
R.SamePlayer = samePlayer

local listeners = {}
function R.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed()
  for _, fn in ipairs(listeners) do pcall(fn) end
  if R.Refresh then R.Refresh() end
end

-- ---------------------------------------------------------------------------
--  Storing events: { t, k = "K"|"D", m = our member, s = their ship (guild),
--    e = enemy, g = enemy guild, c = class, l = level, z = zone, r = race,
--    vg = the victim's GUID (kills), w = { witness = true } }
-- ---------------------------------------------------------------------------
local pendingW = {}               -- event key -> { witness = GetTime() } (the witness came first)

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

local function addWitness(e, who)
  if samePlayer(e.m, who) then return false end
  e.w = e.w or {}
  if e.w[who] then return false end
  local n = 0
  for _ in pairs(e.w) do n = n + 1 end
  if n >= 5 then return false end
  e.w[who] = true
  return true
end

local function store(e)
  local key = eventKey(e.m, e.k, e.t, e.e)
  local ev = db().ev
  if ev[key] then return false end
  ev[key] = e
  for who, at in pairs(pendingW[key] or {}) do
    if GetTime() - at <= SEEN_FOR * 5 then addWitness(e, who) end
  end
  pendingW[key] = nil
  local n = (db().n or 0) + 1
  db().n = n
  if n % 100 == 0 then trim() end
  return true
end
R.Store = store                   -- (tests)

function R.Verified(e)
  return e and e.w ~= nil and next(e.w) ~= nil or false
end

-- ---------------------------------------------------------------------------
--  Voids (officers): a member's events between two times don't count
-- ---------------------------------------------------------------------------
local function voids()
  BT.db.rivalVoid = BT.db.rivalVoid or {}
  return BT.db.rivalVoid
end

function R.Voided(e)
  local v = voids()[(e.m or ""):lower()]
  return v ~= nil and (v.from or 0) > 0 and e.t >= v.from and e.t <= (v.to or 0)
end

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
local function fields(e)
  if e.k == "K" then return e.t, e.e, e.g or "", e.c or "", e.l or 0, e.z or "", e.r or "", e.vg or "" end
  return e.t, e.e, e.g or "", e.c or "", e.l or 0, e.z or "", e.r or ""
end

local function send(kind, ...)
  BT.Comms.Broadcast(kind, ...)
  if BT.HasSisterGuild() and BT.Comms.Fleet then BT.Comms.Fleet(kind, ...) end
end

local function tell(e) send(e.k == "K" and "RK" or "RDE", fields(e)) end

-- one of mine (k: "K" a kill, "D" a death)
local function mine(k, enemy, guid)
  if not BT.db or not enemy or enemy == "" or BT.roster[enemy] or not inWorld() then return nil end
  local info = known(enemy, guid)
  local e = {
    t = BT.Now(), k = k, m = BT.me, s = BT.GuildName() or "", e = enemy,
    g = cleanGuild(info.guild or ""), c = CLASSES[info.class or ""] and info.class or "",
    l = math.max(0, math.min(tonumber(info.level) or 0, 100)), z = Sec.CleanText(zone(), 40),
    r = Sec.CleanText(info.race or "", 20), vg = (k == "K" and type(guid) == "string") and guid or nil,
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
--  Witnessing: what MY game showed me about someone else's kill or death
-- ---------------------------------------------------------------------------
local sawKill = {}       -- victim GUID -> { killer = name, at = GetTime() }   (a groupmate's PARTY_KILL)
local sawDeath = {}      -- our member's name (lower) -> GetTime()             (UNIT_DIED of one of us)
local heardKill = {}     -- victim GUID -> { e = event, at }                    (an RK waiting for my observation)
local heardDeath = {}    -- member (lower) -> { e = event, at }                 (an RDE waiting for my observation)

local function prune(tbl, field)
  local now = GetTime()
  for k, v in pairs(tbl) do
    local at = type(v) == "table" and v[field or "at"] or v
    if now - at > SEEN_FOR then tbl[k] = nil end
  end
end

local function vouch(e)
  if not e or samePlayer(e.m, BT.me) then return end
  if not Sec.Allow("rivals_rw:" .. eventKey(e.m, e.k, e.t, e.e), "me", 3600) then return end
  addWitness(e, BT.me)
  send("RW", e.m, e.t, e.k, e.e)
  changed()
end

-- the name of a groupmate (or the owner of a groupmate's pet) by GUID
local function groupmateOf(guid)
  if type(guid) ~= "string" or secret(guid) then return nil end
  local units = {}
  if IsInRaid and IsInRaid() then
    for i = 1, 40 do units[#units + 1] = { "raid" .. i, "raidpet" .. i } end
  else
    for i = 1, 4 do units[#units + 1] = { "party" .. i, "partypet" .. i } end
  end
  for _, u in ipairs(units) do
    if BT.U(UnitExists, u[1]) and (BT.U(UnitGUID, u[1]) == guid or (BT.U(UnitExists, u[2]) and BT.U(UnitGUID, u[2]) == guid)) then
      return BT.UnitFullName and BT.UnitFullName(u[1]) or BT.Short(UnitName(u[1]))
    end
  end
  return nil
end

-- is this one of the Fleet (my roster, or the other ship's by Fleet.Vouch)?
local function ofFleet(name)
  if BT.roster[name] then return true end
  local g, verified = type(BT.Fleet) == "table" and BT.Fleet.Vouch and BT.Fleet.Vouch(name)
  return g ~= nil and verified == true
end

local function sawGroupKill(killer, victimGUID)
  prune(sawKill)
  sawKill[victimGUID] = { killer = killer, at = GetTime() }
  local h = heardKill[victimGUID]
  if h and GetTime() - h.at <= SEEN_FOR and samePlayer(h.e.m, killer) then
    heardKill[victimGUID] = nil
    vouch(h.e)
  end
end

local function sawMemberDie(name)
  prune(sawDeath, nil)
  sawDeath[name:lower()] = GetTime()
  local h = heardDeath[name:lower()]
  if h and GetTime() - h.at <= SEEN_FOR then
    heardDeath[name:lower()] = nil
    vouch(h.e)
  end
end

-- an event heard live: did I see it?
local function maybeVouch(e)
  if e.k == "K" and e.vg then
    local s = sawKill[e.vg]
    if s and GetTime() - s.at <= SEEN_FOR and samePlayer(e.m, s.killer) then vouch(e) return end
    prune(heardKill)
    heardKill[e.vg] = { e = e, at = GetTime() }
  elseif e.k == "D" then
    local at = sawDeath[e.m:lower()]
    if at and GetTime() - at <= SEEN_FOR then vouch(e) return end
    prune(heardDeath)
    heardDeath[e.m:lower()] = { e = e, at = GetTime() }
  end
end

-- ---------------------------------------------------------------------------
--  Reading kills and deaths (the open world only)
-- ---------------------------------------------------------------------------
local function playerName(guid)
  if type(guid) ~= "string" or secret(guid) or not guid:find("^Player%-") or not GetPlayerInfoByGUID then return nil end
  local ok, _, _, _, _, _, name = pcall(GetPlayerInfoByGUID, guid)
  if not ok or type(name) ~= "string" or secret(name) or name == "" then return nil end
  return BT.Short(name)
end

-- A pet may die, despawn or be swapped just before PARTY_KILL arrives.
-- Keep only the previous GUID from the local player's actual pet unit for five
-- seconds after it disappears. No inference from damage, honor or other pets.
local activePet, previousPet, previousPetUntil
local function observePet()
  local guid = BT.U(UnitGUID, "pet")
  if type(guid) ~= "string" or secret(guid) or guid == "" then guid = nil end
  if guid ~= activePet then
    if activePet then previousPet, previousPetUntil = activePet, GetTime() + 5 end
    activePet = guid
  end
  if previousPetUntil and GetTime() > previousPetUntil then previousPet, previousPetUntil = nil, nil end
end
BT.On("UNIT_PET", function(_, unit)
  if unit == "player" then observePet() end
end)
BT.On("PLAYER_ENTERING_WORLD", function()
  activePet, previousPet, previousPetUntil = nil, nil, nil
  observePet()
end)
local function isMine(guid)
  if type(guid) ~= "string" or secret(guid) then return false end
  if guid == BT.U(UnitGUID, "player") then return true end
  observePet()
  return guid == activePet or (previousPetUntil ~= nil and guid == previousPet)
end
R.IsOwnKiller = isMine


-- PARTY_KILL: mine (or my pet's) - a kill, and a bounty claimed; a groupmate's - I witness it
function R.OnPartyKill(attacker, victim)
  if secret(attacker) or secret(victim) or not inWorld() then return end
  local name = playerName(victim)
  if not name then return end
  if isMine(attacker) then
    R.RecordKill(name, victim)
    if BT.Bounty and BT.Bounty.KillDetected then BT.Bounty.KillDetected(name) end
    if type(BT.GrudgeLink) == "table" and BT.GrudgeLink.OnMyKill then BT.GrudgeLink.OnMyKill(name, victim) end
    return
  end
  if BT.Bounty and BT.Bounty.NoteDeath then BT.Bounty.NoteDeath(name) end
  local killer = groupmateOf(attacker)
  if killer and ofFleet(killer) then sawGroupKill(killer, victim) end
end

-- UNIT_DIED: a player died in front of me - a witness for a bounty claim, or
-- for one of us who died
function R.OnUnitDied(guid)
  if secret(guid) or not inWorld() then return end
  local name = playerName(guid)
  if not name then return end
  if BT.Bounty and BT.Bounty.NoteDeath then BT.Bounty.NoteDeath(name) end
  if not BT.IsMe(name) and ofFleet(name) then sawMemberDie(name) end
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

-- who is speaking, and from which ship (nil: not believed)
local function speaker(sender, dist, catchup)
  if dist == "GUILD" then
    if not BT.roster[sender] or BT.IsMe(sender) then return nil end
    return BT.GuildName()
  elseif dist == "CHANNEL" then
    if BT.Comms.fromChannel ~= "fleet" or not BT.Comms.fromVerified or BT.Comms.fromOwn then return nil end
    if not BT.IsSisterGuild(BT.Comms.fromGuild) then return nil end
    return BT.Comms.fromGuild
  elseif dist == "WHISPER" and catchup then
    -- (answers to my RQ: guildmates only, while I am waiting for them)
    if not BT.roster[sender] or GetTime() - askedAt > 120 then return nil end
    return BT.GuildName()
  end
  return nil
end

local function heard(kind, sender, dist, t, enemy, guild, class, level, zoneName, race, vg)
  local ship = speaker(sender, dist, true)
  if not ship then return end
  if not Sec.Budget("rivals:" .. sender, OWN_LIMIT, 600) then return end
  t = whole(t)
  local now = BT.Now()
  local oldest = dist == "WHISPER" and (now - CATCHUP) or (now - LIVE)       -- (live: just happened)
  if not t or t < oldest or t > now + FUTURE then return end
  enemy = BT.Short(Sec.CleanName(enemy or "", 40))
  if enemy == "" or enemy == "?" or BT.roster[enemy] then return end
  vg = (type(vg) == "string" and vg:match("^Player%-[%w%-]+$") and #vg <= 40) and vg or nil
  local enemyGuild = cleanGuild(guild)
  if enemyGuild ~= "" and ((BT.SameGuild and BT.SameGuild(enemyGuild, BT.GuildName())) or (BT.IsSisterGuild and BT.IsSisterGuild(enemyGuild))) then return end
  if type(BT.Fleet) == "table" and BT.Fleet.Member and BT.IsSisterGuild then
    for _, cfg in pairs(BT.Config.guilds or {}) do
      if BT.IsSisterGuild(cfg.displayName) and BT.Fleet.Member(cfg.displayName, enemy) == true then return end
    end
  end
  local e = {
    t = t, k = kind == "RK" and "K" or "D", m = BT.Short(sender), s = ship or "", e = enemy,
    g = enemyGuild, c = CLASSES[class or ""] and class or "",
    l = math.max(0, math.min(whole(level) or 0, 100)), z = Sec.CleanText(zoneName, 40),
    r = Sec.CleanText(race, 20), vg = (kind == "RK") and vg or nil,
  }
  if store(e) then
    if dist ~= "WHISPER" then maybeVouch(e) end
    changed()
  end
end
BT.Comms.On("RK", function(sender, dist, gk, ...) heard("RK", sender, dist, ...) end)
BT.Comms.On("RDE", function(sender, dist, gk, ...) heard("RDE", sender, dist, ...) end)

-- someone vouches for a member's event
BT.Comms.On("RW", function(sender, dist, gk, member, t, kind, enemy)
  if not speaker(sender, dist, false) then return end
  if not Sec.Budget("rivals_w:" .. sender, WITNESS_LIMIT, 600) then return end
  t = whole(t)
  if not t or t < BT.Now() - LIVE or t > BT.Now() + FUTURE or (kind ~= "K" and kind ~= "D") or type(member) ~= "string" or type(enemy) ~= "string" then return end
  member, enemy = BT.Short(Sec.CleanName(member, 40)), BT.Short(Sec.CleanName(enemy, 40))
  if samePlayer(member, sender) then return end                -- (nobody witnesses for themselves or their alts)
  local key = eventKey(member, kind, t, enemy)
  local e = db().ev[key]
  if e then
    if addWitness(e, BT.Short(sender)) then changed() end
  else
    pendingW[key] = pendingW[key] or {}
    pendingW[key][BT.Short(sender)] = GetTime()
  end
end)

-- a guildmate logged in: my own kills and deaths since then, by whisper
BT.Comms.On("RQ", function(sender, dist, gk, since)
  if dist ~= "GUILD" or not BT.roster[sender] or BT.IsMe(sender) then return end
  since = whole(since) or 0
  since = math.max(since, BT.Now() - CATCHUP)
  if R.Tracked() and BT.RealOfficerSelf() and Sec.Allow("rivals_rt", "me", 300) then
    BT.After(1 + math.random() * 4, R.SendTrack)
  end
  if BT.RealOfficerSelf() and next(voids()) and Sec.Allow("rivals_rx", "me", 300) then
    BT.After(2 + math.random() * 4, R.SendVoids)
  end
  if not Sec.Allow("rivals_rq", sender, 300) then return end
  local list = {}
  for _, e in pairs(db().ev) do
    if e.m and BT.IsMe(e.m) and e.t > since then list[#list + 1] = e end
  end
  if #list == 0 then return end
  table.sort(list, function(a, b) return a.t > b.t end)
  BT.After(2 + math.random() * 8, function()
    for i = 1, math.min(#list, OWN_LIMIT) do
      local e = list[i]
      BT.Comms.Whisper(BT.WhisperTarget(sender), e.k == "K" and "RK" or "RDE", fields(e))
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
--  Voids (officers of the Fleet: mine by the roster, the other ship's by the signed list)
-- ---------------------------------------------------------------------------
function R.SendVoids()
  for m, v in pairs(voids()) do send("RX", v.rev or 0, v.name or m, v.from or 0, v.to or 0) end
end

-- hours: how far back (0 = everything kept); restore: undo
function R.Void(member, hours, restore)
  if not BT.RealOfficerSelf() then BT.Print(L.rivals_officers_only) return false end
  member = BT.Short(member or "")
  if member == "" or member == "?" then return false end
  local old = voids()[member:lower()]
  local now = BT.Now()
  local v = { name = member, rev = math.max(now, ((old and old.rev) or 0) + 1), by = BT.me }
  if restore then v.from, v.to = 0, 0
  else v.from, v.to = (hours and hours > 0) and (now - hours * 3600) or 1, now end
  voids()[member:lower()] = v
  send("RX", v.rev, member, v.from, v.to)
  changed()
  return true
end

BT.Comms.On("RX", function(sender, dist, gk, rev, member, from, to)
  if dist == "GUILD" then
    if not BT.IsOfficerName(sender) then return end
  elseif dist == "CHANNEL" then
    if BT.Comms.fromChannel ~= "fleet" or not BT.Comms.fromVerified then return end
    local g = BT.Officers and BT.Officers.CompanyOfficerGuild and BT.Officers.CompanyOfficerGuild(sender)
    if not g or not BT.IsSisterGuild(g) then return end
  else
    return
  end
  if not Sec.Budget("rivals_rx:" .. sender, 20, 600) then return end
  rev, from, to = whole(rev), whole(from), whole(to)
  if not rev or not from or not to or rev <= 0 or rev > BT.Now() + FUTURE or from < 0 or to < from then return end
  member = BT.Short(Sec.CleanName(member or "", 40))
  if member == "" or member == "?" then return end
  local old = voids()[member:lower()]
  if old and (old.rev or 0) >= rev then return end
  voids()[member:lower()] = { name = member, rev = rev, from = from, to = to, by = BT.Short(sender) }
  changed()
end)

-- ---------------------------------------------------------------------------
--  Counting. An event counts unless voided, and at most PER_DAY a day of
--  one member against one enemy (of each kind). verifiedOnly: witnessed ones.
-- ---------------------------------------------------------------------------
local function since(days) return (days and days > 0) and (BT.Now() - days * 86400) or 0 end

local function counted(days, verifiedOnly)
  local from = since(days)
  local list = {}
  for _, e in pairs(db().ev) do
    if e.t >= from and not R.Voided(e) and (not verifiedOnly or R.Verified(e)) then list[#list + 1] = e end
  end
  table.sort(list, function(a, b) return a.t < b.t end)
  local perDay, out = {}, {}
  for _, e in ipairs(list) do
    local k = e.m:lower() .. "|" .. e.k .. "|" .. e.e:lower() .. "|" .. math.floor(e.t / 86400)
    perDay[k] = (perDay[k] or 0) + 1
    if perDay[k] <= PER_DAY then out[#out + 1] = e end
  end
  return out
end
R.Counted = counted

-- every enemy guild: { g, killedUs, weKilled, killedUsV, weKilledV, last, worst = {name, n (verified)}, players }
function R.Guilds(days, verifiedOnly)
  local by, perEnemy = {}, {}
  for _, e in ipairs(counted(days, verifiedOnly)) do
    local key = e.g ~= "" and e.g:lower() or ""
    local row = by[key]
    if not row then row = { g = e.g, killedUs = 0, weKilled = 0, killedUsV = 0, weKilledV = 0, last = 0, players = 0 }; by[key] = row end
    local v = R.Verified(e)
    if e.k == "D" then
      row.killedUs = row.killedUs + 1
      if v then row.killedUsV = row.killedUsV + 1 end
    else
      row.weKilled = row.weKilled + 1
      if v then row.weKilledV = row.weKilledV + 1 end
    end
    if e.t > row.last then row.last = e.t end
    perEnemy[key] = perEnemy[key] or {}
    local p = perEnemy[key][e.e:lower()]
    if not p then p = { name = e.e, n = 0 }; perEnemy[key][e.e:lower()] = p; row.players = row.players + 1 end
    if e.k == "D" and v then p.n = p.n + 1 end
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

-- one guild: totals, its players, our best, the latest fights. worst: by VERIFIED deaths only.
function R.Versus(g, days, verifiedOnly)
  local key = (g or ""):lower()
  local v = { g = g, killedUs = 0, weKilled = 0, killedUsV = 0, weKilledV = 0, players = {}, fights = {} }
  local players, ours = {}, {}
  for _, e in ipairs(counted(days, verifiedOnly)) do
    if e.g:lower() == key then
      local p = players[e.e:lower()]
      if not p then p = { name = e.e, class = e.c, level = e.l, killedUs = 0, weKilled = 0, killedUsV = 0, weKilledV = 0, last = 0 }; players[e.e:lower()] = p end
      if e.c ~= "" then p.class = e.c end
      if (e.l or 0) > (p.level or 0) then p.level = e.l end
      if e.t > p.last then p.last = e.t end
      local ver = R.Verified(e)
      if e.k == "D" then
        p.killedUs, v.killedUs = p.killedUs + 1, v.killedUs + 1
        if ver then p.killedUsV, v.killedUsV = p.killedUsV + 1, v.killedUsV + 1 end
      else
        p.weKilled, v.weKilled = p.weKilled + 1, v.weKilled + 1
        if ver then p.weKilledV, v.weKilledV = p.weKilledV + 1, v.weKilledV + 1 end
        ours[e.m:lower()] = ours[e.m:lower()] or { name = e.m, n = 0 }
        ours[e.m:lower()].n = ours[e.m:lower()].n + 1
      end
      v.fights[#v.fights + 1] = e
    end
  end
  for _, p in pairs(players) do
    v.players[#v.players + 1] = p
    if p.killedUsV > 0 and (not v.worst or p.killedUsV > v.worst.killedUsV) then v.worst = p end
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

-- ---------------------------------------------------------------------------
--  Audit (officers): each member's events and what looks odd. A flag is a
--  reason to look, never proof.
--    burst     more than 8 events within 10 minutes
--    farm      more than 3 kills of one enemy in a day (the extra ones don't count)
--    unwitnessed  10+ events, under 20 % witnessed
--    onewitness   10+ witnessed, 80 %+ by the same witness
-- ---------------------------------------------------------------------------
function R.Audit(days)
  local from = since(days)
  local by = {}
  for _, e in pairs(db().ev) do
    if e.t >= from then
      local k = e.m:lower()
      local a = by[k]
      if not a then a = { name = e.m, ship = e.s, kills = 0, deaths = 0, verified = 0, times = {}, perDay = {}, witnesses = {}, flags = {} }; by[k] = a end
      if e.k == "K" then a.kills = a.kills + 1 else a.deaths = a.deaths + 1 end
      if R.Verified(e) then
        a.verified = a.verified + 1
        for w in pairs(e.w) do a.witnesses[w] = (a.witnesses[w] or 0) + 1 end
      end
      a.times[#a.times + 1] = e.t
      if e.k == "K" then
        local d = e.e:lower() .. "|" .. math.floor(e.t / 86400)
        a.perDay[d] = (a.perDay[d] or 0) + 1
      end
    end
  end
  local out = {}
  for k, a in pairs(by) do
    local n = a.kills + a.deaths
    table.sort(a.times)
    local j = 1
    for i = 1, #a.times do
      while a.times[i] - a.times[j] > 600 do j = j + 1 end
      if i - j + 1 > 8 then a.flags.burst = true break end
    end
    for _, c in pairs(a.perDay) do if c > PER_DAY then a.flags.farm = true end end
    if n >= 10 and a.verified / n < 0.2 then a.flags.unwitnessed = true end
    if a.verified >= 10 then
      for _, c in pairs(a.witnesses) do if c / a.verified >= 0.8 then a.flags.onewitness = true end end
    end
    local v = voids()[k]
    a.voided = v ~= nil and (v.from or 0) > 0
    a.pct = n > 0 and math.floor(a.verified * 100 / n + 0.5) or 0
    a.times, a.perDay, a.witnesses = nil, nil, nil
    a.flagged = next(a.flags) ~= nil
    out[#out + 1] = a
  end
  table.sort(out, function(a, b)
    if a.flagged ~= b.flagged then return a.flagged end
    if (a.kills + a.deaths) ~= (b.kills + b.deaths) then return (a.kills + a.deaths) > (b.kills + b.deaths) end
    return a.name < b.name
  end)
  return out
end

-- ---------------------------------------------------------------------------
--  Hunters: the Fleet's leaderboard. Points only for what can't be made up
--  alone: a WITNESSED kill 3, a bounty collected with a verified kill 5 (and
--  the gold of it). Unwitnessed kills are listed, never scored. Farming is
--  out already (3 a day per enemy), voided events too.
--  row = { name, ship, kills, killsV, deaths, bounties, gold, points, streak, nemesis = {name, n}, last }
-- ---------------------------------------------------------------------------
R.POINTS = { kill = 3, bounty = 5 }
function R.Leaderboard(days)
  local by = {}
  local function row(name, ship)
    local k = name:lower()
    by[k] = by[k] or { name = name, ship = ship, kills = 0, killsV = 0, deaths = 0, bounties = 0, gold = 0, points = 0,
                       streak = 0, best = 0, foes = {}, last = 0 }
    return by[k]
  end
  for _, e in ipairs(counted(days, false)) do                -- (oldest first: the streaks read in order)
    local r = row(e.m, e.s)
    if e.t > r.last then r.last = e.t end
    if e.k == "K" then
      r.kills = r.kills + 1
      if R.Verified(e) then r.killsV = r.killsV + 1; r.points = r.points + R.POINTS.kill end
      r.streak = r.streak + 1
      if r.streak > r.best then r.best = r.streak end
    else
      r.deaths = r.deaths + 1
      r.streak = 0
      r.foes[e.e] = (r.foes[e.e] or 0) + 1
    end
  end
  -- bounties collected: a verified kill on one of the guild's bounties
  local from = since(days)
  local Pay = type(BT.BountyPay) == "table" and BT.BountyPay or nil
  for _, b in pairs(BT.db and BT.db.bounties or {}) do
    if type(b) == "table" and not b.from and b.status == "slain" and b.verified and b.slainBy and (b.slainAt or 0) >= from then
      local r = row(BT.Short(b.slainBy), BT.GuildName())
      r.bounties = r.bounties + 1
      r.gold = r.gold + ((Pay and Pay.Total(b)) or b.reward or 0)
      r.points = r.points + R.POINTS.bounty
    end
  end
  local out = {}
  for _, r in pairs(by) do
    for foe, n in pairs(r.foes) do if not r.nemesis or n > r.nemesis.n then r.nemesis = { name = foe, n = n } end end
    r.foes = nil
    out[#out + 1] = r
  end
  table.sort(out, function(a, b)
    if a.points ~= b.points then return a.points > b.points end
    if a.killsV ~= b.killsV then return a.killsV > b.killsV end
    return a.name < b.name
  end)
  for i, r in ipairs(out) do r.rank = i end
  return out
end

-- a bounty on one of them, the form filled in (Roleplay.lua's): the reason
-- says only what was VERIFIED
function R.OfferBounty(p, g)
  if not BT.Roleplay or not BT.Roleplay.OfferAutoBounty then return end
  local info = BT.Bounty and BT.Bounty.Lookup and BT.Bounty.Lookup(p.name) or {}
  local n = p.killedUsV or 0
  BT.Roleplay.OfferAutoBounty({
    target = p.name, race = info.race, class = info.class or p.class, level = info.level or p.level, sex = info.sex,
    guild = info.guild or g, rank = info.rank, seen = info.zone,
    reason = n > 0 and BT.Lf("rivals_bounty_reason", n) or L.rivals_bounty_reason_none,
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
BT.On("PLAYER_LOGIN", function() if BT.BountyPay then BT.BountyPay.OnChange(function() if R.Refresh then R.Refresh() end end) end end)

-- ============================================================================
--  The window: every rival guild, one guild "versus" the Fleet, or (officers)
--  the audit of our members
-- ============================================================================
local UI = BT.UI
local C = UI.colors
local win, list, pList, aList, hList, uList, period, current, mode, onlyVerified = nil, nil, nil, nil, nil, nil, 2, nil, "guilds", false
local perBtn, backBtn, markBtn, bountyBtn, verBtn, auditBtn, huntersBtn, unpaidBtn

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
-- "12 (8)": all, and how many were witnessed
local function nv(all, ver, color)
  if all == 0 then return "0" end
  return "|cff" .. color .. all .. "|r |cff6fae8f(" .. ver .. ")|r"
end

local function showOnly(which)
  list.frame:SetShown(which == "guilds")
  pList.frame:SetShown(which == "versus")
  aList.frame:SetShown(which == "audit")
  hList.frame:SetShown(which == "hunters")
  uList.frame:SetShown(which == "unpaid")
  win.headG:SetShown(which == "guilds")
  win.headP:SetShown(which == "versus")
  win.headA:SetShown(which == "audit")
  win.headH:SetShown(which == "hunters")
  win.headU:SetShown(which == "unpaid")
  backBtn:SetShown(which ~= "guilds")
  huntersBtn:SetShown(which == "guilds")
  unpaidBtn:SetShown(which == "guilds")
end

function R.Refresh()
  if not win or not win:IsShown() then return end
  perBtn:SetLabel(periodText())
  verBtn:SetLabel(onlyVerified and L.rivals_show_verified or L.rivals_show_all)
  local officer = BT.RealOfficerSelf()
  auditBtn:SetShown(officer and mode == "guilds")
  markBtn:Hide()
  bountyBtn:Hide()
  if mode == "hunters" then
    showOnly("hunters")
    win.title:SetText(L.hunters_title)
    local rows = R.Leaderboard(days())
    hList:SetData(rows, true)
    win.note:SetText(BT.Lf("hunters_note", R.POINTS.kill, R.POINTS.bounty))
    win.empty:SetShown(#rows == 0)
    return
  end
  if mode == "unpaid" then
    showOnly("unpaid")
    win.title:SetText(L.unpaid_title)
    local rows = BT.BountyPay and BT.BountyPay.Unpaid() or {}
    uList:SetData(rows, true)
    win.note:SetText(L.unpaid_note)
    win.empty:SetShown(#rows == 0)
    return
  end
  if mode == "audit" then
    showOnly("audit")
    win.title:SetText(L.rivals_audit_title)
    local rows = R.Audit(days())
    aList:SetData(rows, true)
    win.note:SetText(L.rivals_audit_note)
    win.empty:SetShown(#rows == 0)
    return
  end
  if mode == "guilds" then
    showOnly("guilds")
    win.title:SetText(L.rivals_title)
    local rows = R.Guilds(days(), onlyVerified)
    list:SetData(rows, true)
    local tr = R.Tracked()
    win.note:SetText(tr and BT.Lf("rivals_marked", tr) or L.rivals_note)
    win.empty:SetShown(#rows == 0)
    return
  end
  showOnly("versus")
  local v = R.Versus(current, days(), onlyVerified)
  win.title:SetText(BT.Lf("rivals_versus_title", guildName(current)))
  pList:SetData(v.players, true)
  local isMarked = R.Tracked() and current ~= "" and R.Tracked():lower() == current:lower()
  markBtn:SetShown(officer and current ~= "")
  markBtn:SetLabel(isMarked and L.rivals_unmark or L.rivals_mark)
  bountyBtn:SetShown(v.worst ~= nil)
  bountyBtn.player = v.worst
  local lead = v.weKilled > v.killedUs and L.rivals_we_lead or (v.weKilled < v.killedUs and L.rivals_they_lead or L.rivals_even)
  local parts = { BT.Lf("rivals_score", v.weKilled, v.killedUs, guildName(current)) .. "  |cffddd6cc" .. lead .. "|r" }
  if v.worst then parts[#parts + 1] = BT.Lf("rivals_worst", classed(v.worst.name, v.worst.class), v.worst.killedUsV) end
  if v.best then parts[#parts + 1] = BT.Lf("rivals_best", v.best.name, v.best.n) end
  win.note:SetText(table.concat(parts, "     "))
  win.empty:SetShown(#v.players == 0)
end

local function cycle(dir)
  period = (period - 1 + (dir or 1)) % #R.PERIODS + 1
  R.Refresh()
end

local function show(m, g)
  mode, current = m, g
  R.Refresh()
end

local function auditMenu(a)
  local items = {}
  if a.voided then
    items[#items + 1] = { text = L.rivals_restore, onClick = function() R.Void(a.name, nil, true) end }
  else
    local function confirmVoid(hours)
      UI.Menu(L.rivals_void_confirm_q, {
        { text = L.yes, onClick = function() R.Void(a.name, hours) end },
        { text = L.no },
      })
    end
    items[#items + 1] = { text = L.rivals_void_day, onClick = function() confirmVoid(24) end }
    items[#items + 1] = { text = L.rivals_void_week, onClick = function() confirmVoid(24 * 7) end }
    items[#items + 1] = { text = L.rivals_void_all, onClick = function() confirmVoid(0) end }
  end
  items[#items + 1] = { text = L.cancel }
  UI.Menu(BT.Lf("rivals_void_q", a.name), items)
end

local function flagText(a)
  local out = {}
  for _, f in ipairs({ "burst", "farm", "unwitnessed", "onewitness" }) do
    if a.flags[f] then out[#out + 1] = L["rivals_flag_" .. f] end
  end
  return table.concat(out, ", ")
end

function R.Open(g)
  if not win then
    win = UI.Window("BlacktideRivalsFrame", 760, 560, nil, { plaqueW = 340 })
    win.hintFn = function() return L.hint_rivals end
    local c = win.content
    perBtn = UI.Button(c, 120, 24, nil, function(_, btn) cycle(btn == "RightButton" and -1 or 1) end)
    perBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    perBtn:SetPoint("TOPRIGHT", 0, 0)
    perBtn:SetPadKey("PAD4")
    verBtn = UI.Button(c, 150, 24, nil, function() onlyVerified = not onlyVerified; R.Refresh() end)
    verBtn:SetPoint("RIGHT", perBtn, "LEFT", -6, 0)
    backBtn = UI.Button(c, 150, 24, "rivals_all", function() show("guilds", nil) end)
    backBtn:SetPoint("TOPLEFT", 0, 0)
    huntersBtn = UI.Button(c, 120, 24, "hunters_button", function() show("hunters", nil) end)
    huntersBtn:SetPoint("TOPLEFT", 0, 0)
    unpaidBtn = UI.Button(c, 110, 24, "unpaid_button", function() show("unpaid", nil) end)
    unpaidBtn:SetPoint("LEFT", huntersBtn, "RIGHT", 6, 0)
    auditBtn = UI.Button(c, 110, 24, "rivals_audit", function() show("audit", nil) end)
    auditBtn:SetPoint("LEFT", unpaidBtn, "RIGHT", 6, 0)
    markBtn = UI.Button(c, 150, 24, nil, function()
      local tr = R.Tracked()
      if tr and current and tr:lower() == current:lower() then R.Track("") else R.Track(current) end
    end)
    markBtn:SetPoint("LEFT", backBtn, "RIGHT", 6, 0)
    bountyBtn = UI.Button(c, 170, 24, "rivals_bounty", function()
      if bountyBtn.player then R.OfferBounty(bountyBtn.player, current) end
    end)
    bountyBtn:SetPoint("LEFT", markBtn, "RIGHT", 6, 0)
    win.note = UI.Text(c, BT.Font("GameFontHighlightSmall"))
    win.note:SetPoint("TOPLEFT", 0, -32)
    win.note:SetPoint("RIGHT", 0, 0)
    win.note:SetJustifyH("LEFT")

    local function heads(list2)
      local f = CreateFrame("Frame", nil, c)
      f:SetAllPoints()
      for _, h in ipairs(list2) do
        local fs = UI.Text(f, BT.Font("GameFontNormalSmall"), h[1])
        fs:SetPoint("TOPLEFT", h[2], -56)
        if h[3] then fs:SetWidth(h[3]); fs:SetJustifyH("RIGHT") end
        fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
      end
      return f
    end
    win.headG = heads({ { "rivals_col_guild", 8 }, { "rivals_col_killed_us", 210, 120 }, { "rivals_col_we_killed", 340, 120 },
                        { "rivals_col_worst", 480 }, { "rivals_col_last", 640 } })
    win.headP = heads({ { "rivals_col_player", 8 }, { "rivals_col_killed_us", 260, 120 }, { "rivals_col_we_killed", 390, 120 },
                        { "rivals_col_last", 540 } })
    win.headA = heads({ { "rivals_col_member", 8 }, { "rivals_col_kills", 200, 70 }, { "rivals_col_deaths", 280, 70 },
                        { "rivals_col_witnessed", 360, 90 }, { "rivals_col_flags", 470 } })

    list = UI.VList(c, {
      rows = 15, rowH = 26, width = 720,
      cols = { { x = 8, w = 198 }, { x = 210, w = 120, justify = "RIGHT" }, { x = 340, w = 120, justify = "RIGHT" },
               { x = 480, w = 156 }, { x = 640, w = 76 } },
    })
    list.frame:SetPoint("TOPLEFT", 0, -72)
    list.render = function(row, r)
      row.cols[1]:SetText((r.tracked and "|cffd8423f>|r " or "") .. (r.g ~= "" and ("|cffe3d8c4" .. r.g .. "|r") or ("|cff978f9a" .. L.rivals_no_guild .. "|r")))
      row.cols[2]:SetText(nv(r.killedUs, r.killedUsV, "ff7766"))
      row.cols[3]:SetText(nv(r.weKilled, r.weKilledV, "66dd66"))
      row.cols[4]:SetText(r.worst and (r.worst.name .. " |cffddd6cc(" .. r.worst.n .. ")|r") or "")
      row.cols[5]:SetText("|cffddd6cc" .. ago(r.last) .. "|r")
    end
    list.onActivate = function(r) show("versus", r.g) end
    list.onClick = function(r, _, button) if button == "LeftButton" then show("versus", r.g) end end
    list.onEnter = function(row, r)
      GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
      GameTooltip:SetText(guildName(r.g), 1, 0.82, 0)
      GameTooltip:AddLine(BT.Lf("rivals_tip_guild", r.killedUs, r.weKilled, r.players), 0.9, 0.9, 0.9, true)
      GameTooltip:AddLine(L.rivals_tip_verified, 0.53, 0.8, 0.53, true)
      if r.tracked then GameTooltip:AddLine(L.rivals_tip_marked, 1, 0.4, 0.33, true) end
      GameTooltip:AddLine(L.rivals_tip_open, 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end
    list.onLeave = function() GameTooltip:Hide() end

    pList = UI.VList(c, {
      rows = 15, rowH = 26, width = 720,
      cols = { { x = 8, w = 248 }, { x = 260, w = 120, justify = "RIGHT" }, { x = 390, w = 120, justify = "RIGHT" }, { x = 540, w = 170 } },
    })
    pList.frame:SetPoint("TOPLEFT", 0, -72)
    pList.render = function(row, p)
      row.cols[1]:SetText(classed(p.name, p.class) .. ((p.level or 0) > 0 and (" |cffddd6cc(" .. p.level .. ")|r") or ""))
      row.cols[2]:SetText(nv(p.killedUs, p.killedUsV, "ff7766"))
      row.cols[3]:SetText(nv(p.weKilled, p.weKilledV, "66dd66"))
      row.cols[4]:SetText("|cffddd6cc" .. ago(p.last) .. "|r")
    end
    local function playerMenu(p)
      local items = {}
      if BT.Bounty and BT.Bounty.ForTarget and BT.Bounty.ForTarget(p.name) then
        items[#items + 1] = { text = L.rivals_has_bounty }
      else
        items[#items + 1] = { text = L.rivals_bounty_on, onClick = function() R.OfferBounty(p, current) end }
      end
      items[#items + 1] = { text = L.cancel }
      UI.Menu(p.name, items)
    end
    pList.onActivate = playerMenu
    pList.onClick = function(p, _, button) if button == "LeftButton" then playerMenu(p) end end
    pList.onEnter = function(row, p)
      GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
      GameTooltip:SetText(classed(p.name, p.class), 1, 1, 1)
      GameTooltip:AddLine(BT.Lf("rivals_tip_player", p.killedUs, p.killedUsV, p.weKilled, p.weKilledV), 0.9, 0.9, 0.9, true)
      local b = BT.Bounty and BT.Bounty.ForTarget and BT.Bounty.ForTarget(p.name)
      if b then GameTooltip:AddLine(L.rivals_has_bounty, 1, 0.82, 0, true) end
      GameTooltip:Show()
    end
    pList.onLeave = function() GameTooltip:Hide() end

    aList = UI.VList(c, {
      rows = 15, rowH = 26, width = 720,
      cols = { { x = 8, w = 188 }, { x = 200, w = 70, justify = "RIGHT" }, { x = 280, w = 70, justify = "RIGHT" },
               { x = 360, w = 90, justify = "RIGHT" }, { x = 470, w = 246 } },
    })
    aList.frame:SetPoint("TOPLEFT", 0, -72)
    aList.render = function(row, a)
      row.cols[1]:SetText((a.voided and "|cff978f9a" or "|cffffffff") .. a.name .. "|r" .. (a.ship and a.ship ~= BT.GuildName() and (" |cffddd6cc(" .. a.ship .. ")|r") or ""))
      row.cols[2]:SetText(tostring(a.kills))
      row.cols[3]:SetText(tostring(a.deaths))
      row.cols[4]:SetText(a.pct .. "%")
      row.cols[5]:SetText(a.voided and ("|cff978f9a" .. L.rivals_voided .. "|r") or (a.flagged and ("|cffb89a62" .. flagText(a) .. "|r") or ""))
    end
    aList.onActivate = auditMenu
    aList.onClick = function(a, _, button) if button == "LeftButton" then auditMenu(a) end end
    aList.onEnter = function(row, a)
      GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
      GameTooltip:SetText(a.name, 1, 1, 1)
      if a.flagged then GameTooltip:AddLine(flagText(a), 1, 0.6, 0.2, true) end
      GameTooltip:AddLine(L.rivals_audit_tip, 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end
    aList.onLeave = function() GameTooltip:Hide() end

    -- Hunters: the leaderboard
    win.headH = heads({ { "hunters_col_rank", 8 }, { "rivals_col_member", 40 }, { "hunters_col_kills", 260, 100 }, { "rivals_col_deaths", 370, 70 },
                        { "hunters_col_bounties", 450, 90 }, { "hunters_col_points", 560, 80 } })
    hList = UI.VList(c, {
      rows = 15, rowH = 26, width = 720,
      cols = { { x = 8, w = 30 }, { x = 40, w = 216 }, { x = 260, w = 100, justify = "RIGHT" }, { x = 370, w = 70, justify = "RIGHT" },
               { x = 450, w = 90, justify = "RIGHT" }, { x = 560, w = 80, justify = "RIGHT" } },
    })
    hList.frame:SetPoint("TOPLEFT", 0, -72)
    hList.render = function(row, r)
      local medal = r.rank == 1 and "|cffffd100" or r.rank == 2 and "|cffd8d8d8" or r.rank == 3 and "|cffe0904a" or "|cffbbbbbb"
      row.cols[1]:SetText(medal .. r.rank .. ".|r")
      row.cols[2]:SetText((BT.IsMe(r.name) and "|cff6fae8f" or "|cffffffff") .. r.name .. "|r" .. (r.ship and r.ship ~= BT.GuildName() and (" |cffddd6cc(" .. r.ship .. ")|r") or ""))
      row.cols[3]:SetText(r.kills .. " |cff6fae8f(" .. r.killsV .. ")|r")
      row.cols[4]:SetText(tostring(r.deaths))
      row.cols[5]:SetText(tostring(r.bounties))
      row.cols[6]:SetText("|cffe3d8c4" .. r.points .. "|r")
    end
    hList.onEnter = function(row, r)                        -- the profile card
      GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
      GameTooltip:SetText(BT.Lf("hunters_profile", r.rank, r.name), 1, 0.82, 0)
      GameTooltip:AddLine(BT.Lf("hunters_tip_kills", r.kills, r.killsV, r.deaths), 0.9, 0.9, 0.9, true)
      GameTooltip:AddLine(BT.Lf("hunters_tip_bounties", r.bounties, BT.Bounty and BT.Bounty.Money and BT.Bounty.Money(r.gold) or tostring(r.gold)), 0.9, 0.9, 0.9, true)
      GameTooltip:AddLine(BT.Lf("hunters_tip_streak", r.best), 0.9, 0.9, 0.9, true)
      if r.nemesis then GameTooltip:AddLine(BT.Lf("hunters_tip_nemesis", r.nemesis.name, r.nemesis.n), 1, 0.45, 0.4, true) end
      GameTooltip:AddLine(BT.Lf("hunters_tip_last", ago(r.last)), 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end
    hList.onLeave = function() GameTooltip:Hide() end

    -- Unpaid: bounty gold owed for more than 3 days (BountyPay.lua)
    win.headU = heads({ { "rivals_col_member", 8 }, { "unpaid_col_amount", 250, 120 }, { "unpaid_col_count", 390, 90 } })
    uList = UI.VList(c, {
      rows = 15, rowH = 26, width = 720,
      cols = { { x = 8, w = 238 }, { x = 250, w = 120, justify = "RIGHT" }, { x = 390, w = 90, justify = "RIGHT" } },
    })
    uList.frame:SetPoint("TOPLEFT", 0, -72)
    uList.render = function(row, r)
      row.cols[1]:SetText("|cffd8423f" .. r.name .. "|r")
      row.cols[2]:SetText(BT.Bounty.Money(r.amount))
      row.cols[3]:SetText(tostring(#r.debts))
    end
    local function unpaidMenu(r)
      local items = {}
      for _, d in ipairs(r.debts) do
        items[#items + 1] = { text = BT.Lf("unpaid_debt_line", BT.Bounty.Money(d.amount), d.to, BT.Bounty.Display(d.b)) }
        if BT.IsOfficerSelf() then
          items[#items + 1] = { text = "  " .. BT.Lf("pay_forgive", d.payer), onClick = function() BT.BountyPay.Forgive(d.b.id, d.payer); R.Refresh() end }
        end
      end
      items[#items + 1] = { text = L.cancel }
      UI.Menu(r.name, items)
    end
    uList.onActivate = unpaidMenu
    uList.onClick = function(r, _, button) if button == "LeftButton" then unpaidMenu(r) end end
    hList.frame:Hide()
    uList.frame:Hide()

    win.empty = UI.Text(c, BT.Font("GameFontDisable"))
    win.empty:SetPoint("TOP", 0, -170)
    win.empty:SetWidth(640)
    win.empty:SetText(L.rivals_empty)
    win.ctx.onAction = function(action)
      if action == "BACK" then
        if mode ~= "guilds" then show("guilds", nil) else win:Hide() end
        return
      end
      if action == "LEFT" then cycle(-1) return end
      if action == "RIGHT" then cycle(1) return end
      if action == "ALT2" then onlyVerified = not onlyVerified; R.Refresh() return end
      local l = (mode == "versus" and pList) or (mode == "audit" and aList) or (mode == "hunters" and hList) or (mode == "unpaid" and uList) or list
      l:HandleAction(action)
    end
  end
  if g == "hunters" or g == "unpaid" then mode, current = g, nil
  elseif g then mode, current = "versus", g else mode, current = "guilds", nil end
  win:Show()
  win:Raise()
  R.Refresh()
end

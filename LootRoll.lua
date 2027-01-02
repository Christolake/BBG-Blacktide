local ADDON, BT = ...

-- ============================================================================
--  Loot Roll: the game's master loot, with the rolls made in Blacktide
--
--  * The master looter (the game says who: BT.MasterLooterUnit) opens a roll on an
--    item of the loot window. Every group member with Blacktide gets a window:
--    Need (main spec), Greed (off spec) or Pass.
--  * When the master looter starts the rolling, Need / Greed players get a
--    Roll button: a real game roll (RandomRoll 1-100). The number is ONLY taken
--    from the game's own system line ("Name rolls 57 (1-100)"), parsed with the
--    client's localized RANDOM_ROLL_RESULT - never from an addon message.
--  * The master looter sees a live ranking: Need before Greed, then the
--    highest roll. A tie is re-rolled between the tied players only. One click
--    gives the item through the game's master loot (GiveMasterLoot).
--  * Players without the addon can still /roll: counted as Need, marked.
--  * Raid points (DKP): when an officer runs a Spoils of War session
--    (RaidPointsSession), the round is adjudicated THERE: choices become its
--    tiers, its signed balances and rules pick the winner, and the delivery
--    goes into its unsigned draft for the GM to sign. Without a session the
--    roll is plain Need / Greed and no points move. This file never writes a
--    balance and never accepts a number or a winner from another player.
--
--  Wire (group addon channel, RAID or PARTY - see Comms.lua GROUP_KINDS):
--    MLO  id itemString phase [P]           master looter: roll open (choose)
--    MLR  id tied                 master looter: roll now (tied = names of a
--                                 tie re-roll joined by ";", or "")
--    MLC  id choice               member: need / greed / pass
--    MLD  spec active             member: Main Spec and Dad KP activation for
--                                 the raid (a quick raid; it stands once declared)
--    MLA  name phase team spec state active   master looter: "ask" (the raider's
--                                 declaration window) or "ok" (what stands)
--    MLQ  phase team              master looter: the raid's Dad KP started
--    MLW  id winner choice roll   master looter: result ("" winner = cancelled)
--  The game guarantees RAID / PARTY senders are in my group; the master looter
--  kinds are also checked against the game's master looter.
-- ============================================================================
local L = BT.L
local LR = {}
BT.LootRoll = LR

local TIER = { need = 1, greed = 2 }
local CHOICES = { need = true, greed = true, pass = true }
local OFFER_TTL = 1800           -- an offer with no word from the master looter for 30 minutes is stale

local function safe(v) return not (issecretvalue and issecretvalue(v)) end
local function call(f, ...)
  if type(f) ~= "function" then return nil end
  local ok, a, b, c, d = pcall(f, ...)
  if ok and safe(a) and safe(b) and safe(c) and safe(d) then return a, b, c, d end
  return nil
end

-- ---------------------------------------------------------------------------
--  Who is who in my group (the same keys Comms gives a sender)
-- ---------------------------------------------------------------------------
local function myRealm()
  local r = call(GetNormalizedRealmName)
  if (type(r) ~= "string" or r == "") and GetRealmName then r = (call(GetRealmName) or ""):gsub("[%s%-]", "") end
  return type(r) == "string" and r or ""
end

-- Keys a group unit can be known by: Comms' sender key ("Name", or
-- "Name-Realm" for another realm, or the roster key of a guildmate on a
-- connected realm) and, for my realm, the full two-part character name.
local function unitKeys(unit)
  local name, realm = call(UnitName, unit)
  if type(name) ~= "string" or name == "" or not safe(name) or not safe(realm) then return nil end
  realm = type(realm) == "string" and realm:gsub("[%s%-]", "") or ""
  -- (WoW: Forever gives the surname in the realm field. A
  -- "realm" the full name ends with is a surname, of my own realm)
  local full0 = BT.UnitFullName and call(BT.UnitFullName, unit)
  local surname = realm ~= "" and type(full0) == "string" and #full0 > #realm and full0:sub(-(#realm + 1)):lower() == (" " .. realm):lower()
  if surname then
    local keys = { name, full0, BT.SenderKey(name, realm) }
    return keys
  end
  if realm ~= "" and realm:lower() ~= myRealm():lower() then
    local keys = { BT.SenderKey(name, realm) }
    local mate = BT.rosterFull and BT.rosterFull[(name .. "-" .. realm):lower()]
    if mate then keys[#keys + 1] = mate end
    return keys
  end
  local keys = { name }
  local full = BT.UnitFullName and call(BT.UnitFullName, unit)
  if type(full) == "string" and full ~= "" and full ~= name then keys[#keys + 1] = full end
  return keys
end
local function keyOf(unit)
  local k = unitKeys(unit)
  return k and k[1]:lower() or nil
end

local function groupUnits()
  local out = {}
  if call(IsInRaid) then
    local n = tonumber(call(GetNumGroupMembers)) or 0
    for i = 1, math.min(n, 40) do out[#out + 1] = "raid" .. i end
  elseif call(IsInGroup) then
    out[1] = "player"
    for i = 1, 4 do
      if call(UnitExists, "party" .. i) then out[#out + 1] = "party" .. i end
    end
  end
  return out
end

-- the unit token of the group member known as `who`, or nil
local function unitOf(who)
  if type(who) ~= "string" or who == "" or not safe(who) then return nil end
  local lw = who:lower()
  for _, u in ipairs(groupUnits()) do
    for _, k in ipairs(unitKeys(u) or {}) do
      if k:lower() == lw then return u end
    end
  end
  return nil
end
LR.UnitOf = unitOf

local function displayName(unit)
  local n = call(UnitName, unit)
  return BT.SafeName(type(n) == "string" and safe(n) and n or "?", 40)
end

local function sameUnit(a, b)
  return a ~= nil and b ~= nil and (a == b or call(UnitIsUnit, a, b) == true)
end

-- The master looter as the game reports it (nil = not master loot): see
-- BT.MasterLooterUnit (Core.lua) for the old and new loot method APIs.
function LR.MasterLooterUnit()
  return BT.MasterLooterUnit and BT.MasterLooterUnit() or nil
end
function LR.IAmMasterLooter() return sameUnit(LR.MasterLooterUnit(), "player") end
local function isMasterLooter(who) return sameUnit(unitOf(who), LR.MasterLooterUnit()) end
LR.IsMasterLooter = isMasterLooter

-- ---------------------------------------------------------------------------
--  Items: only an item string travels; names and links come from game data
-- ---------------------------------------------------------------------------
local function itemString(s)
  if type(s) ~= "string" or #s > 300 or not safe(s) then return nil end
  local str = s:match("^item:[%-%d:]+$") or s:match("|H(item:[%-%d:]+)|h")
  if not str or #str > 120 then return nil end
  local id = tonumber(str:match("^item:(%d+)"))
  if not id or id < 1 or id > 99999999 then return nil end
  return str, id
end
LR.ItemString = itemString

function LR.ItemLink(str)
  local _, link = call(GetItemInfo, str)
  if type(link) == "string" and safe(link) and link:find("|Hitem:", 1, true) then return link end
  return nil
end

-- ---------------------------------------------------------------------------
--  Game rolls: the localized system line only (same parser as Spoils of War)
-- ---------------------------------------------------------------------------
local parser, parserFmt
local function parseRoll(msg)
  local fmt = RANDOM_ROLL_RESULT
  if fmt ~= parserFmt then
    parserFmt = fmt
    local S = BT.RaidPointsSession
    parser = S and S.RollParser and S.RollParser(fmt) or nil
  end
  if not parser then return nil end
  return parser(msg)
end
LR.ParseRoll = parseRoll

-- a name from a roll line ("Name" or "Name-Realm") as a group key
local function rollerKey(name)
  local base, realm = name:match("^(.-)%-([^%-]+)$")
  if base and base ~= "" and realm:lower() == myRealm():lower() then return base end
  if base and base ~= "" then return BT.SenderKey(base, realm) end
  return name
end

-- ---------------------------------------------------------------------------
--  State
-- ---------------------------------------------------------------------------
local round           -- master looter side: the open roll (one at a time)
local offer           -- member side: the latest roll from the master looter
local seq = 0
local listeners = {}
function LR.OnChange(fn) listeners[#listeners + 1] = fn end
-- Local observation of our own game roll. Never used for accounting or sent
-- to a peer. Keep the last 200 per guild and character, apart from signed rolls.
local function personalLog(create)
  local guid=call(UnitGUID,"player")
  if not BT.db or not guid or not BT.Identity or not BT.GuildName or not BT.GuildName() then return end
  local scope=BT.Identity().."|"..guid
  if create then
    BT.db.personalLootRolls=BT.db.personalLootRolls or {}
    BT.db.personalLootRolls[scope]=BT.db.personalLootRolls[scope] or {}
  end
  return BT.db.personalLootRolls and BT.db.personalLootRolls[scope]
end
function LR.MyRolls()
  local out={}
  for i,e in ipairs(personalLog(false) or {}) do
    out[i]={at=e.at,item=e.item,roll=e.roll,choice=e.choice,tie=e.tie}
  end
  return out
end
-- Bind confirmation to this character, guild and the last roll shown.
function LR.PrepareClearMyRolls()
  local log=personalLog(false)
  if not log or #log==0 then return end
  local last=log[#log]
  return function()
    if personalLog(false)~=log or log[#log]~=last then return false end
    for i=#log,1,-1 do log[i]=nil end
    return true
  end
end
local function changed()
  for _, fn in ipairs(listeners) do
    local ok, err = pcall(fn)
    if not ok and BT.Err then BT.Err("loot roll", err) end
  end
end

local function groupChannel()
  if call(IsInRaid) then return "RAID" end
  if call(IsInGroup) then return "PARTY" end
  return nil
end

-- chat line for players without the addon (and a record for everyone)
local function announce(text)
  if not BT.db or BT.db.lootRollAnnounce ~= true or not SendChatMessage then return end
  local G = BT.RaidLedger
  if G and G.Practicing and G.Practicing() then text = L.raid_practice_tag .. " " .. text end
  local ch = groupChannel()
  if ch then pcall(SendChatMessage, text, ch) end
end

-- ---------------------------------------------------------------------------
--  Spoils of War (raid points): the round is decided there when one runs
-- ---------------------------------------------------------------------------
local function session()
  local S = BT.RaidPointsSession
  if not S or not S.View then return nil end
  local ok, v = pcall(S.View)
  if ok and type(v) == "table" and v.stage == "running" then return v, S end
  return nil
end

-- the Spoils of War person of a group unit (journal names are character names)
local function sessionPerson(v, unit)
  local guid = call(UnitGUID, unit)
  if type(guid) == "string" and guid ~= "" then
    for _, p in ipairs(v.people) do if p.guid == guid then return p end end
  end
  local keys = {}
  for _, k in ipairs(unitKeys(unit) or {}) do
    keys[k:lower()] = true
    keys[(k:match("^([^%-]+)") or k):lower()] = true
    keys[k:gsub("%-", " "):lower()] = true                       -- ("First-Surname": "First Surname")
  end
  for _, p in ipairs(v.people) do
    if type(p.name) == "string" and keys[p.name:lower()] then return p end
  end
  return nil
end

local function sessionClassify(r, unit, choice)
  local v, S = session()
  if not v then return false end
  local p = sessionPerson(v, unit)
  if not p then return end
  if not p.present then return false end
  local tier
  if choice == "pass" then tier = "pass"
  elseif p.wish then tier = (choice == "need") and "wish" or nil   -- a wishlisted Greed: the officer decides
  else tier = (choice == "need") and "main" or "off" end
  local ok, done = false, false
  if tier and v.round and v.round.state == "classify" then ok, done = pcall(S.Classify, p.id, tier)
  elseif tier == "pass" and v.round and v.round.state == "rolling" then ok, done = pcall(S.Pass, p.id) end
  r.unsettled = r.unsettled or {}
  r.unsettled[keyOf(unit) or "?"] = not (ok and done) or nil
  return ok and done
end

-- ---------------------------------------------------------------------------
--  Member side
-- ---------------------------------------------------------------------------
local function startOffer(restricted)
  local o = offer
  if not o then return end
  o.opened=GetTime()
  o.observed=nil
  o.myRoll, o.myTotal = nil, nil
  o.phase, o.rolled = "roll", nil
  if restricted and restricted ~= "" then
    local me = (displayName("player") or ""):lower()
    o.mayRoll, o.tie = false, true
    for n in restricted:gmatch("[^;]+") do
      if n:lower() == me then o.mayRoll = true end
    end
  else
    o.mayRoll, o.tie = (o.mine == "need" or o.mine == "greed"), nil
  end
end

local function recordChoice(unit, choice)
  local r = round
  local k = keyOf(unit)
  if not r or not k or r.rolls[k] then return false end          -- after a roll, the choice stands
  if r.phase ~= "choose" and not ((r.phase == "roll" or r.phase == "tie") and choice == "pass") then return false end
  if r.restricted and choice == "pass" then return false end      -- a tie re-roll is settled by rolling
  if r.session and sessionClassify(r, unit, choice) == false then
    changed()
    return false
  end
  r.choices[k], r.names[k] = choice, displayName(unit)
  if r.manual then r.manual[k] = nil end

  changed()
  return true
end

function LR.Offer() return offer end

-- my answer to the open roll
function LR.Choose(choice)
  local o = offer
  if not o or not CHOICES[choice] then return false end
  if o.phase ~= "choose" and not (o.phase == "roll" and choice == "pass" and not o.rolled and not o.tie) then return false end
  if round and round.id == o.id then
    if not recordChoice("player", choice) then return false, "session" end
  else BT.Comms.Group("MLC", o.id, choice) end
  o.mine = choice
  if choice == "pass" then o.mayRoll = false end
  changed()
  return true
end

-- my game roll (the master looter reads it from the game's system line)
function LR.Roll()
  local o = offer
  if not o or o.phase ~= "roll" or not o.mayRoll or o.rolled or GetTime()-o.opened>OFFER_TTL then return false end
  if o.ml=="player" then
    if not LR.IAmMasterLooter() then return false end
  elseif not isMasterLooter(o.ml) then return false end
  if not RandomRoll then return false end
  o.rolled = true
  if not pcall(RandomRoll, 1, 100) then o.rolled=nil;return false end
  changed()
  return true
end

local function freshOffer(sender, id)
  local o = offer
  return o and o.id == id and o.ml == sender and GetTime() - o.opened <= OFFER_TTL
end

local function validId(id) return type(id) == "string" and #id >= 2 and #id <= 12 and id:match("^%x+$") ~= nil end
local function groupDist(dist) return dist == "RAID" or dist == "PARTY" end

-- A retry uses a non-hex prefix so older clients ignore the duplicate
-- instead of resetting a choice or enabling another roll.
local seenOffers = {}
local function rememberOffer(sender, id)
  local now = GetTime()
  for key, at in pairs(seenOffers) do
    if now - at > OFFER_TTL then seenOffers[key] = nil end
  end
  seenOffers[sender .. ":" .. id] = now
end

BT.Comms.On("MLO", function(sender, dist, gk, id, str, dkp, mode)
  if type(id) == "string" and id:sub(1,1) == "~" then id = id:sub(2) end
  if not groupDist(dist) or not validId(id) or not isMasterLooter(sender) then return end
  local s, item = itemString(str)
  if not s or seenOffers[sender .. ":" .. id] or not BT.Security.Budget("mlo:" .. sender, 20, 60) then return end
  rememberOffer(sender, id)
  dkp = (dkp == "1" or dkp == "2") and tonumber(dkp) or nil
  offer = { id = id, practice = mode=="P", ml = sender, mlName = displayName(unitOf(sender)), str = s, item = item, phase = "choose", opened = GetTime(), dkp = dkp }
  if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, item) end
  changed()
  if LR.ShowOffer then LR.ShowOffer() end
  if dkp and not LR.Declared() and (not LR.raid or LR.raid.ml ~= sender or not LR.raid.id) then
    LR.RequestDeclaration()
  end
end)

BT.Comms.On("MLR", function(sender, dist, gk, id, tied, scores)
  if type(id) == "string" and id:sub(1,1) == "~" then id = id:sub(2) end
  if not groupDist(dist) or not freshOffer(sender, id) or not isMasterLooter(sender) then return end
  if type(tied) ~= "string" or #tied > 255 or not safe(tied) then tied = "" end
  if offer.phase == "done" or (tied == "" and offer.phase ~= "choose") then return end
  offer.opened = GetTime()                       -- the master looter is still at it
  offer.scores = scores == "1" and tied == ""
  startOffer(tied)
  changed()
  if LR.ShowOffer then LR.ShowOffer() end
end)

BT.Comms.On("MLW", function(sender, dist, gk, id, winner, choice, roll)
  if not groupDist(dist) or not freshOffer(sender, id) or not isMasterLooter(sender) then return end
  local o = offer
  o.phase = "done"
  o.winner = BT.SafeName(winner, 40)
  if o.winner == "" then o.winner = nil end
  o.choice = (choice == "need" or choice == "greed") and choice or nil
  roll = tonumber(roll)
  o.roll = (roll and roll >= 1 and roll <= 100 and roll == math.floor(roll)) and roll or nil
  o.closed = GetTime()
  changed()
end)

-- the Dad KP raid I'm in: who runs it ("player": me) and its phase, or nil
function LR.DkpRaid()
  local o = offer
  if o and o.dkp then return o.ml, o.dkp end
  local r = LR.raid
  if r and GetTime() - r.at < 6 * 3600 and IsInGroup and IsInGroup() then return r.ml, r.phase end
  local v = session()
  if v and v.quick then return "player", v.phase end
  return nil
end
-- my Main Spec and Dad KP for this raid (a quick raid; until my first roll)
function LR.Declare(spec, active)
  local ml, phase = LR.DkpRaid()
  if not ml or (spec ~= "tank" and spec ~= "healer" and spec ~= "dps") then return false end
  active = (phase == 2 and active == true) or false
  if ml == "player" then
    local v, S = session()
    local p = v and sessionPerson(v, "player")
    if not p or not S.QuickDeclare(p.id, spec, active) then return false end
    for _, q in ipairs(S.QuickPeople() or {}) do if q.id == p.id then LR.Confirm(q) end end
  else
    BT.Comms.Group("MLD", spec, active and "1" or "0")
    local tries = 0
    local function again()
      tries = tries + 1
      local i = BT.DeclareUI and BT.DeclareUI.Info and BT.DeclareUI.Info()
      if not i or i.state == "ok" or tries > 2 then return end
      BT.Comms.Group("MLD", spec, active and "1" or "0")
      BT.After(8, again)
    end
    BT.After(8, again)
  end
  LR.declared = { ml = ml, spec = spec, active = active, at = GetTime() }
  changed()
  return true
end
function LR.Declared()
  local d, ml = LR.declared, LR.DkpRaid()
  if d and ml and d.ml == ml and GetTime() - d.at < 12 * 3600 then return d end
  return nil
end
-- the master looter started the raid's Dad KP
BT.Comms.On("MLQ", function(sender, dist, gk, phase, crew)
  if not groupDist(dist) or not isMasterLooter(sender) or not BT.Security.Budget("mlq:" .. sender, 6, 60) then return end
  phase = tonumber(phase)
  LR.raid = { ml = sender, phase = (phase == 2) and 2 or 1, at = GetTime() }
  local raid = LR.raid
  BT.After(7, function()
    if LR.raid == raid and isMasterLooter(sender) then LR.RequestDeclaration() end
  end)
  LR.declared = nil
  changed()
end)
-- my declaration window: asked ("ask") or what stands ("ok")
BT.Comms.On("MLA", function(sender, dist, gk, target, phase, crew, spec, state, active, raidId, guid)
  if not groupDist(dist) or type(target) ~= "string" then return end
  local mine
  if guid and guid ~= "" then
    mine = guid == call(UnitGUID, "player")
  else
    mine = BT.IsMe(target) or (BT.Short and BT.IsMe(BT.Short(target)))
  end
  -- (for /bt spoils why: the last window message for me, and whether it was taken)
  if mine then LR.lastMLA = { sender = sender, state = state, ml = isMasterLooter(sender), at = GetTime() } end
  if not isMasterLooter(sender) then return end
  if not mine then return end
  if not BT.Security.Budget("mla:" .. sender, 20, 60) then return end
  phase = tonumber(phase) == 2 and 2 or 1
  if spec ~= "tank" and spec ~= "healer" and spec ~= "dps" then spec = "dps" end
  if raidId and raidId ~= "" and (not LR.raid or LR.raid.id ~= raidId or LR.raid.ml ~= sender) then
    LR.declared = nil
  end
  LR.raid = { ml = sender, phase = phase, at = GetTime(), id = raidId }
  if state == "ok" then LR.declared = { ml = sender, spec = spec, active = active == "1", at = GetTime() } end
  local d = LR.declared
  if state ~= "ok" and d and d.ml == sender and GetTime() - d.at < 12 * 3600 then
    BT.Comms.Group("MLD", d.spec, d.active and "1" or "0")
    changed()
    return
  end
  if BT.DeclareUI then
    BT.DeclareUI.Ask({ ml = sender, raidId = raidId, phase = phase, crew = BT.SafeName(crew or "", 40), spec = spec,
      state = state == "ok" and "ok" or "ask", active = active == "1" })
  end
  changed()
end)
BT.Comms.On("MLD", function(sender, dist, gk, spec, active)
  if not groupDist(dist) or not LR.IAmMasterLooter() or not BT.Security.Budget("mld:" .. sender, 10, 60) then return end
  local v, S = session()
  if not v or not v.quick then return end
  local unit = unitOf(sender)
  local p = unit and sessionPerson(v, unit)
  LR.lastMLD = { sender = sender, unit = unit, person = p and p.name, at = GetTime() }
  if not p then
    BT.Print(BT.Lf("declare_unknown_sender", BT.SafeName(sender, 40)))
    return
  end
  if S.QuickDeclare(p.id, spec, active == "1") then
    BT.Print(BT.Lf("loot_roll_declared", p.name, L[spec] or spec, active == "1" and v.phase == 2 and L.loot_roll_dkp_on or L.loot_roll_dkp_off))
  end
  -- (declared before: what stands, not what was asked)
  for _, q in ipairs(S.QuickPeople() or {}) do if q.id == p.id then LR.Confirm(q) end end
  changed()
end)

BT.Comms.On("MLC", function(sender, dist, gk, id, choice)
  local r = round
  if not groupDist(dist) or not r or id ~= r.id or not CHOICES[choice] then return end
  if not BT.Security.Budget("mlc:" .. sender, 20, 60) then return end
  local unit = unitOf(sender)
  if unit then recordChoice(unit, choice) end
end)

-- ---------------------------------------------------------------------------
--  Master looter side
-- ---------------------------------------------------------------------------
function LR.Round() return round end

-- loot window slots worth a roll (at or above the group's loot threshold)
function LR.LootItems()
  local out = {}
  local n = tonumber(call(GetNumLootItems)) or 0
  local threshold = tonumber(call(GetLootThreshold)) or 2
  local G = BT.RaidLedger
  if G and G.Practicing and G.Practicing() then threshold = 0 end
  for s = 1, math.min(n, 40) do
    local link = call(GetLootSlotLink, s)
    if itemString(link) then
      local _, _, quality = call(GetItemInfo, link)
      if (tonumber(quality) or 0) >= threshold then out[#out + 1] = { slot = s, link = link } end
    end
  end
  return out
end

-- The raid's Dad KP (a quick raid): started on entering a raid instance as its
-- master looter (or with the first item). The raiders are told to declare
-- their Main Spec and Dad KP (/bt declare); the Company's other guild without
-- a character here is listed for the raid's runner to decide (Raiders menu).
local toldUnknown = {}
local function tellUnknown()
  local S = BT.RaidPointsSession
  if not (S and S.QuickUnknown) then return end
  for _, u in ipairs(S.QuickUnknown()) do
    if not toldUnknown[u.key] then
      toldUnknown[u.key] = true
      BT.Print(BT.Lf("loot_roll_unknown", u.name, u.guild or "?"))
      if BT.DeclareUI and BT.DeclareUI.Board then BT.DeclareUI.Board() end
    end
  end
end
-- why the raid's Dad KP can't start now (a Locale key), or nil
function LR.WhyNot()
  local G = BT.RaidLedger
  if not (call(IsInGroup) or call(IsInRaid)) then return "start_why_group" end
  if not (G and G.CanEdit and G.CanEdit()) then return "start_why_authority" end
  if not (call(IsInRaid) or (G.Practicing and G.Practicing())) then return "start_why_raid" end
  if not LR.MasterLooterUnit() then return "start_why_lootmethod" end
  if not LR.IAmMasterLooter() then return "declare_need_ml" end
  return nil
end
-- One decision per character, guild, team and raid instance. The map and
-- difficulty survive reloads and roster churn. Leaving the group ends the run.
local function decisionScope(token)
  local guid = call(UnitGUID,"player")
  local guild = BT.GuildName()
  if not guid or not guild or not token then return end
  local ok,_,kind,diff,_,_,_,_,map = pcall(GetInstanceInfo)
  if not ok or kind~="raid" or not safe(map) or not safe(diff) or not map then return end
  return guid, table.concat({guild,token,map,diff or 0},"|")
end
local function skipped(guid,key)
  local entry = BT.db.skippedRaids and BT.db.skippedRaids[guid]
  return entry and entry[key] and BT.Now()<entry[key]
end
local function decide(crew,token)
  local guid,key=decisionScope(token)
  if not key then return false end
  if skipped(guid,key) then return false,"skipped" end
  local function choose(start)
    if LR.WhyNot() or session() then return end
    local ok,_,current=BT.RaidPointsSession.QuickCandidate()
    local player,scope=decisionScope(current)
    if not ok or guid~=player or key~=scope then return end
    if start then LR.StartRaid(true);return end
    BT.db.skippedRaids=BT.db.skippedRaids or {}
    local entries=BT.db.skippedRaids[guid] or {}
    BT.db.skippedRaids[guid]=entries
    local now=BT.Now()
    for k,expiry in pairs(entries) do if now>=expiry then entries[k]=nil end end
    entries[key]=now+12*3600
    BT.Print(L.raid_skip_done)
  end
  BT.UI.Menu(BT.Lf("raid_start_question",crew),{
    {text=L.raid_start_now,onClick=function() choose(true) end},
    {text=L.raid_skip_now,onClick=function() choose(false) end},
    {text=L.cancel},
  })
  return false,"decision"
end
BT.On("GROUP_LEFT",function()
  local guid=call(UnitGUID,"player")
  if guid and BT.db and BT.db.skippedRaids then BT.db.skippedRaids[guid]=nil end
end)

function LR.StartRaid(say)
  local QS = BT.RaidPointsSession
  -- (say: tell why it can't start - asked for by hand)
  local why = LR.WhyNot()
  if why then
    if say then BT.Print(L[why]) end
    return false
  end
  if not (QS and QS.QuickStart and BT.RaidPoints and BT.RaidPoints.OfficerMode and BT.RaidPoints.OfficerMode()) then return false end
  if session() then
    if QS.Quick and QS.Quick() then pcall(QS.QuickRefresh); tellUnknown(); LR.AskDeclare(false) end
    return true
  end
  local practice=BT.RaidLedger.Practicing and BT.RaidLedger.Practicing()
  local ok, started, crew, last
  if not say and not practice and QS.QuickCandidate then
    ok,started,crew,last=pcall(QS.QuickCandidate)
    if ok and started then return decide(crew,last) end
  else
    ok,started,crew,last=pcall(QS.QuickStart)
  end
  if ok and started then
    if not practice and BT.db.skippedRaids then
      local guid,key=decisionScope(last)
      if key and BT.db.skippedRaids[guid] then BT.db.skippedRaids[guid][key]=nil end
    end
    BT.Print(BT.Lf("loot_roll_quick_started", tostring(crew)))
    if BT.RaidLedger.Practicing and BT.RaidLedger.Practicing() then BT.Print(L.raid_practice_note) end
    local v = session()
    -- the raiders: time to declare (their own Blacktide shows how)
    BT.Comms.Group("MLQ", v and v.phase or 1, tostring(crew))
    LR.declared = nil
    toldUnknown = {}
    tellUnknown()
    LR.AskDeclare(false)
    if BT.DeclareUI and BT.DeclareUI.Board then BT.DeclareUI.Board() end
    return true
  elseif ok and crew == "team" then
    if say then BT.Print(BT.Lf("loot_roll_err_team", last)) end
    return false, "team", last
  elseif ok and crew == "tonight" and not LR.toldTonight then
    -- one Dad KP raid per team a night: the rest of tonight's loot is a plain roll
    LR.toldTonight = true
    BT.Print(BT.Lf("loot_roll_quick_tonight", date and date("%H:%M", last or 0) or "?"))
  elseif say then
    -- (asked by hand: say why the session refused)
    local map = { group = "start_why_group2", master = "start_why_master", event = "start_why_event", authority = "start_why_authority" }
    local reason = ok and map[crew] or "start_why_other"
    BT.Print(BT.Lf(reason, tostring(crew)))
  end
  return false
end
-- on entering a raid instance (a few seconds after), and when someone joins
local function inRaidInstance()
  local ok, inside, kind = pcall(IsInInstance)
  local G = BT.RaidLedger
  return ok and inside and (kind == "raid" or (kind == "party" and G and G.Practicing and G.Practicing())) or false
end
BT.On("PLAYER_ENTERING_WORLD", function() BT.After(6, function() if inRaidInstance() then LR.StartRaid() end end) end)
BT.On("ZONE_CHANGED_NEW_AREA", function() BT.After(6, function() if inRaidInstance() then LR.StartRaid() end end) end)
local rosterQueued = false
BT.On("GROUP_ROSTER_UPDATE", function()
  if rosterQueued or not session() then return end
  rosterQueued = true
  BT.After(3, function() rosterQueued = false; if session() then LR.StartRaid() end end)
end)
-- Every raider of the team here who hasn't declared gets the window (again:
-- even those asked before, as a ready check does). Returns how many.
local asked = {}
function LR.SayRaid(text)
  local ch = groupChannel()
  local G = BT.RaidLedger
  if ch and SendChatMessage then pcall(SendChatMessage, (G and G.Practicing and G.Practicing() and (L.raid_practice_tag .. " ") or "") .. text, ch) end
end
local function tell(p, state, phase, crew)
  if BT.IsMe and BT.IsMe(p.name) then
    if state == "ok" then
      LR.declared = { ml = "player", spec = p.spec, active = p.active, at = GetTime() }
    end
    -- (I declared already tonight: it stands, no window)
    local d = LR.declared
    local S = BT.RaidPointsSession
    if state ~= "ok" and d and d.ml == "player" and GetTime() - d.at < 12 * 3600 and S and S.QuickDeclare then
      if S.QuickDeclare(p.id, d.spec, d.active) then LR.Confirm(p) end
      return
    end
    if BT.DeclareUI then BT.DeclareUI.Ask({ ml = "player", phase = phase, crew = crew, spec = p.spec, state = state, active = p.active and true or false }) end
    return
  end
  local S = BT.RaidPointsSession
  BT.Comms.Group("MLA", p.name, phase, crew, p.spec or "dps", state, p.active and "1" or "0",
    S and S.QuickId and S.QuickId() or "", p.guid or "")
end
function LR.AskDeclare(again, onlyId)
  local S = BT.RaidPointsSession
  local people, phase
  if S and S.QuickPeople then people, phase = S.QuickPeople() end      -- ("a and f()" would keep only the first value)
  if not people then return 0 end
  local v = session()
  local crew = v and v.crew or ""
  local n = 0
  for _, p in ipairs(people) do
    local key = tostring(S.QuickId and S.QuickId() or "") .. ":" .. tostring(p.id)
    if (not onlyId or onlyId == p.id) and p.guid and not p.declared and (again or not asked[key]) then
      asked[key] = true
      n = n + 1
      tell(p, "ask", phase, crew)
    end
  end
  return n
end
-- what stands for this raider, sent back (their window shows it and closes)
function LR.Confirm(p)
  local S = BT.RaidPointsSession
  local phase
  if S and S.QuickPeople then phase = select(2, S.QuickPeople()) end
  local v = session()
  if p then tell(p, "ok", phase or 1, v and v.crew or "") end
end

-- a raider of the Company's other guild joins the team (the raid's runner says yes)
function LR.Adopt(name)
  local v, S = session()
  local G = BT.RaidLedger
  if not (v and v.quick and G and G.AddRaiders and LR.IAmMasterLooter()) then return false end
  local ok = G.AddRaiders({ { name = name, team = v.crew } })
  if not ok then BT.Print(L.raid_ledger_failed) return false end
  local adopted, id = S.QuickAdopt(name)
  if not adopted or not id then BT.Print(L.raid_ledger_failed) return false end
  local raidId = S.QuickId()
  local function askGuest()
    if S.QuickId() ~= raidId or not LR.IAmMasterLooter() then return end
    S.QuickRefresh()
    LR.AskDeclare(true, id)
  end
  askGuest()
  BT.After(2, askGuest)
  BT.After(5, askGuest)
  BT.After(12, askGuest)
  BT.After(25, askGuest)
  local text = BT.Lf("loot_roll_adopted", name, v.crew or "?")
  BT.Print(text)
  local ch = groupChannel()
  if ch and SendChatMessage then pcall(SendChatMessage, (G.Practicing and G.Practicing() and (L.raid_practice_tag .. " ") or "") .. text, ch) end
  changed()
  return true
end

local function sendPhase(r, kind, ...)
  local phase, fields = r.phase, { ... }
  BT.Comms.Group(kind, r.id, ...)
  BT.After(2, function()
    if round ~= r or r.phase ~= phase or r.restricted or not LR.IAmMasterLooter() then return end
    BT.Comms.Group(kind, "~" .. r.id, unpack(fields))
  end)
end

-- A client joining the group may miss the original ask while its roster
-- is loading. Only the current master can reply, for the sender's own GUID.
function LR.RequestDeclaration(manual)
  if not LR.MasterLooterUnit() or LR.IAmMasterLooter() then return false end
  if not manual and LR.Declared() then return false end
  if manual and BT.DeclareUI and BT.DeclareUI.Info then
    local info = BT.DeclareUI.Info()
    if info and info.state == "ask" and isMasterLooter(info.ml) then BT.DeclareUI.OpenMine() end
  end
  if not BT.Security.Budget("mlh:self", 6, 60) then return false end
  return BT.Comms.Group("MLH", "1")
end
BT.Comms.On("MLH", function(sender, dist)
  if not groupDist(dist) or not LR.IAmMasterLooter() or not BT.Security.Budget("mlh:"..sender,6,60) then return end
  local unit = unitOf(sender)
  local guid = unit and call(UnitGUID, unit)
  local v,S = session()
  if not guid or not v or not v.quick then return end
  local people,phase = S.QuickPeople()
  for _,p in ipairs(people or {}) do
    if p.guid == guid then
      tell(p, p.declared and "ok" or "ask", phase, v.crew)
      return
    end
  end
end)
local checking
local function checkDeclaration()
  if checking then return end
  checking = true
  BT.After(4, function()
    checking = nil
    if LR.MasterLooterUnit() and not LR.IAmMasterLooter() and not LR.raid then LR.RequestDeclaration() end
  end)
end
BT.On("PLAYER_ENTERING_WORLD", checkDeclaration)
BT.On("GROUP_ROSTER_UPDATE", checkDeclaration)

local function lootSource(slot)
  local guid = call(GetLootSourceInfo, slot)
  if type(guid) == "string" and guid ~= "" then return guid end
end

function LR.Open(slot, allowPlain, expectedLink)
  if not LR.IAmMasterLooter() then return false, "master" end
  if round and round.phase ~= "given" and round.phase ~= "done" then return false, "busy" end
  slot = tonumber(slot)
  local link = slot and call(GetLootSlotLink, slot)
  local str, item = itemString(link)
  if not str or (expectedLink and expectedLink ~= link) then return false, "item" end
  -- the officers' journal: the raid's Dad KP starts on entering the raid (or
  -- with the first item), the next ones count whoever of the team joined since
  local _, why, detail = LR.StartRaid()
  if why=="decision" or why=="skipped" then return false,why end
  local G = BT.RaidLedger
  local practice = G and G.Practicing and G.Practicing()
  -- a Spoils of War round still open (rolling, tie, result not recorded):
  -- settle it first, or this roll would silently skip the raid point rules
  local v, S = session()
  if not v and practice then return false, "session" end
  if not v and not allowPlain and G and call(IsInRaid) and BT.RaidPoints and BT.RaidPoints.OfficerMode and BT.RaidPoints.OfficerMode() then
    if why == "team" then return false, why, detail end
    return false, "plain", link
  end
  if v and v.round then return false, "session_round" end
  if v then
    -- Spoils of War records a delivery only for a winner marked present, and
    -- attendance can't be set while a round is open: confirm it first
    local missing = {}
    for _, p in ipairs(v.people) do
      if p.present and p.attendance ~= "present" then missing[#missing + 1] = p.name end
    end
    if #missing > 0 then
      table.sort(missing)
      return false, "session_attendance", table.concat(missing, ", ")
    end
  end
  seq = (seq + 1) % 4096
  local id = string.format("%x%03x", math.floor(BT.Now()) % 1048576, seq)
  round = { id = id, practice = practice, source = lootSource(slot), slot = slot, link = link, str = str, item = item, phase = "choose",
            choices = {}, rolls = {}, names = {}, manual = {}, opened = GetTime() }
  if v then
    -- my Spoils of War session is running: this round is decided there, or
    -- not at all (never a silent plain roll in the middle of a DKP session)
    local ok, opened = pcall(S.OpenRound, item)
    if not (ok and opened) then round = nil return false, "session" end
    round.session = true
  end
  -- a quick raid tells the raiders its phase: they may declare spec and Dad KP
  local dkp = v and v.quick and v.phase or nil
  offer = { id = id, practice = practice, ml = "player", mlName = displayName("player"), str = str, item = item, phase = "choose", opened = GetTime(), dkp = dkp }
  local phase = dkp and tostring(dkp) or ""
  if practice then sendPhase(round, "MLO", str, phase, "P")
  else sendPhase(round, "MLO", str, phase) end
  announce(BT.Lf(round.session and "loot_roll_announce_session" or "loot_roll_announce", link))
  changed()
  if LR.ShowOffer then LR.ShowOffer() end
  return true
end

function LR.StartRolls()
  local r = round
  if not r or r.phase ~= "choose" or not LR.IAmMasterLooter() then return false, "state" end
  if r.lootClosed then return false, "loot" end
  if r.session then
    local v, S = session()
    if not v or not v.round or v.round.state ~= "classify" then return false, "session" end
    -- Spoils of War never changes a priority silently: every present member
    -- must be classified (here or in its window) before the rolls start
    local missing = {}
    for _, p in ipairs(v.people) do
      if p.present and not p.tier then
        missing[#missing + 1] = p.name
      end
    end
    if #missing > 0 then
      table.sort(missing)
      return false, "unclassified", table.concat(missing, ", ")
    end
    for key in pairs(r.unsettled or {}) do
      return false, "unclassified", r.names[key] or key
    end
    local ok, started = pcall(S.BeginRoll)
    if not (ok and started) then return false, "session" end
  end
  r.phase, r.rollStarted, r.restricted = "roll", GetTime(), nil
  r.scores = r.session and offer and offer.dkp == 2 and {} or nil
  if offer then offer.scores = r.scores ~= nil end
  sendPhase(r, "MLR", "", r.scores and "1" or "")
  startOffer("")
  if LR.ShowOffer then LR.ShowOffer() end
  announce(BT.Lf(r.session and "loot_roll_now_session" or "loot_roll_now", r.link))
  changed()
  return true
end

-- A cosmetic result never enters the ledger. Pair it with my own native
-- d100, even when the addon packet arrives first.
local function showScore(o, bonus)
  if o.displayed or not o.base then return end
  o.displayed = true
  o.myRoll, o.myTotal = o.base, o.base + bonus
  if BT.DiceRolls and BT.DiceRolls.PersonalScore then pcall(BT.DiceRolls.PersonalScore, o.base, bonus) end
end
function LR.WaitForScore(n)
  local o = offer
  if not o or not o.scores or o.tie or o.phase ~= "roll" or not o.mayRoll or o.mine ~= "need"
    or o.base or GetTime()-o.opened > 120 then return false end
  local declaration = LR.Declared()
  if not declaration or not declaration.active then return false end
  o.base = n
  if o.scoreRoll == n then showScore(o, o.scoreBonus) end
  BT.After(120, function() if offer == o and not o.tie then showScore(o, 0) end end)
  return true
end
BT.Comms.On("MLT", function(sender, dist, gk, id, guid, base, bonus)
  if not groupDist(dist) or not freshOffer(sender,id) or not isMasterLooter(sender)
    or not offer.scores or offer.tie or offer.phase ~= "roll" or not guid or guid ~= call(UnitGUID,"player") then return end
  base,bonus = tonumber(base),tonumber(bonus)
  if not base or base%1~=0 or base<1 or base>100 or not bonus or bonus%1~=0 or bonus<0 or bonus>60 then return end
  offer.scoreRoll, offer.scoreBonus = base, bonus
  if offer.base == base then showScore(offer, bonus) end
end)
local function scores(r, final)
  if not r.scores or r.restricted then return end
  local v = session()
  if not v or not v.round then return end
  local pendingWishes = 0
  for _,p in ipairs(v.people) do
    if p.tier == "wish" and not p.roll then pendingWishes = pendingWishes + 1 end
  end
  for _,p in ipairs(v.people) do
    if p.roll and p.guid and p.active and (p.tier == "main" or p.tier == "wish") and not r.scores[p.id]
      and (final or p.tier ~= "wish" or not p.active or p.bonus > 0 or pendingWishes == 0) then
      r.scores[p.id] = true
      if p.guid == call(UnitGUID,"player") then
        if offer and offer.id == r.id and offer.base == p.roll then showScore(offer,p.bonus) end
      else
        BT.Comms.Group("MLT",r.id,p.guid,p.roll,p.bonus)
      end
    end
  end
end

-- the game's roll lines (only while my roll is in its rolling phase)
BT.On("CHAT_MSG_SYSTEM", function(_, msg)
  local r,o=round,offer
  local observing=o and o.phase=="roll" and o.mayRoll and not o.observed and GetTime()-o.opened<=120
  local judging=r and r.phase=="roll" and LR.IAmMasterLooter()
  if not (observing or judging) or type(msg)~="string" or not safe(msg) then return end
  local name, roll = parseRoll(msg)
  if not name then return end
  local unit = unitOf(rollerKey(name))
  if observing and sameUnit(unit,"player") and ((o.ml=="player" and judging) or isMasterLooter(o.ml)) then
    o.observed=true
    -- A practice roll still counts for deciding the simulated round.
    local log=not o.practice and personalLog(true)
    if log then
      log[#log+1]={item=o.item,at=BT.Now(),roll=roll,choice=o.mine,tie=o.tie}
      if #log>200 then table.remove(log,1) end
    end
  end
  if not judging or (r.session and GetTime() - r.rollStarted > 120) then return end
  local k = unit and keyOf(unit)
  if not k or r.rolls[k] or r.choices[k] == "pass" then return end
  if r.restricted and not r.restricted[k] then return end
  r.rolls[k], r.names[k] = roll, displayName(unit)
  if r.scores then pcall(scores, r, false) end
  -- a plain /roll without an answer: Greed (answering in Blacktide is never
  -- worse than skipping it); the master looter may change it (LR.SetChoice)
  if not r.choices[k] then r.choices[k], r.manual[k] = "greed", true end
  changed()
end)

-- The master looter sets Need / Greed for a plain /roll (someone without the
-- addon says "need" in raid chat). Only for answers that came from a /roll.
function LR.SetChoice(key, choice, id)
  local r = round
  if id and (not r or r.id ~= id) then return false, "state" end
  if r and r.phase == "result" and not r.restricted and r.manual[key] and r.rolls[key]
    and LR.IAmMasterLooter() and (choice == "need" or choice == "greed") then
    if r.session then
      local v, S = session()
      local unit = unitOf(key)
      local p = v and unit and sessionPerson(v,unit)
      if not p or not S.ReviewChoice(p.id, choice == "need" and "main" or "off", r.item) then return false,"session" end
    end
    r.choices[key], r.winner, r.phase = choice, nil, "roll"
    return LR.Close()
  end
  local latePass = r and r.phase == "roll" and not r.restricted and choice == "pass" and not r.rolls[key]
  if r and r.session and (r.phase == "choose" or latePass) and CHOICES[choice] and LR.IAmMasterLooter() then
    local unit = unitOf(key)
    if not unit or keyOf(unit) ~= key then return false, "gone" end
    if sameUnit(unit, "player") then return LR.Choose(choice) end
    if not recordChoice(unit, choice) then return false, "session" end
    r.manual[key] = true
    changed()
    return true
  end
  if not r or r.session or (choice ~= "need" and choice ~= "greed") or not LR.IAmMasterLooter() then return false, "state" end
  if type(key) ~= "string" or not r.manual[key] or r.phase ~= "roll" or r.restricted then return false, "state" end
  r.choices[key] = choice
  changed()
  return true
end

-- Need before Greed, then the highest roll. `lead` marks the best rolled
-- entry (several = a tie). Passes are listed last.
function LR.Ranking(r)
  r = r or round
  local list = {}
  if not r then return list end
  for k, choice in pairs(r.choices) do
    if not r.restricted or r.restricted[k] then
      list[#list + 1] = { key = k, name = r.names[k] or k, choice = choice, roll = r.rolls[k],
                          manual = r.manual and r.manual[k] or nil, unsettled = r.unsettled and r.unsettled[k] or nil }
    end
  end
  table.sort(list, function(a, b)
    local ta, tb = TIER[a.choice] or 9, TIER[b.choice] or 9
    if ta ~= tb then return ta < tb end
    local ra, rb = a.roll or -1, b.roll or -1
    if ra ~= rb then return ra > rb end
    return a.name:lower() < b.name:lower()
  end)
  -- the best entry that actually rolled: a Need player who never rolls
  -- forfeits once the master looter picks the winner
  local top
  for _, e in ipairs(list) do
    if e.roll and TIER[e.choice] then top = e break end
  end
  if top then
    for _, e in ipairs(list) do e.lead = (e.choice == top.choice and e.roll == top.roll) or nil end
  end
  return list
end

local function winnerFrom(name)
  if type(name)~="string" or name=="" then return nil end
  local found
  for _,u in ipairs(groupUnits()) do
    for _,k in ipairs(unitKeys(u) or {}) do
      if k:lower()==name:lower() or (k:match("^([^%-]+)") or ""):lower()==name:lower() then
        if found and not sameUnit(found,u) then return nil end
        found=u
      end
    end
  end
  return found
end

function LR.Close()
  local r = round
  if not r or r.phase ~= "roll" or not LR.IAmMasterLooter() then return false, "state" end
  if r.session then
    local before, S = session()
    if not S then return false, "session" end
    local ok, closed, why = pcall(S.CloseRoll)
    if ok and closed and r.scores then pcall(scores, r, true) end
    if not (ok and closed) then return false, why == "pending" and "pending" or "session" end
    local v = session()
    local sr = v and v.round
    if not sr and v then
      -- The team passed: guests (other teams, members on an alt) may still
      -- have it, by Need / Greed and their roll, without Dad KP.
      -- A pass entered in the session window may not have reached the
      -- controller. Never include team rolls in the guest-only decision.
      for k in pairs(r.rolls) do
        local unit = unitOf(k)
        if not unit or sessionPerson(before, unit) then r.rolls[k] = nil end
      end
      r.session = false
      if LR.Close() then return true end
      -- nobody else either: no award or delivery
      BT.Comms.Group("MLW", r.id, "", "", 0)
      round,offer=nil,nil
      changed()
      return true
    end
    if not sr then return false, "session" end
    if sr.state == "tie" then
      r.phase, r.tie, r.sessionTie = "tie", {}, true
      for _, n in ipairs(sr.winners) do
        local u = winnerFrom(n)
        if u then r.tie[keyOf(u)] = true end
      end
      changed()
      return true
    end
    local u = sr.winners[1] and winnerFrom(sr.winners[1])
    if not u then return false, "gone" end
    local k = keyOf(u)
    r.phase = "result"
    r.winner = { key = k, guid=call(UnitGUID,u), name = r.names[k] or displayName(u), choice = r.choices[k] or "need", roll = r.rolls[k], score = sr.score }
    changed()
    return true
  end
  local leaders = {}
  for _, e in ipairs(LR.Ranking(r)) do
    if e.lead then leaders[#leaders + 1] = e end
  end
  if #leaders == 0 then return false, "none" end
  if #leaders > 1 then
    r.phase, r.tie = "tie", {}
    for _, e in ipairs(leaders) do r.tie[e.key] = true end
    changed()
    return true
  end
  local winner=winnerFrom(leaders[1].key)
  if not winner then return false,"gone" end
  leaders[1].guid=call(UnitGUID,winner)
  r.phase, r.winner = "result", leaders[1]
  changed()
  return true
end

function LR.Reroll()
  local r = round
  if not r or r.phase ~= "tie" or not r.tie or not LR.IAmMasterLooter() then return false, "state" end
  if r.session then
    local _, S = session()
    local ok, again = false, false
    if S then ok, again = pcall(S.Reroll) end
    if not (ok and again) then return false, "session" end   -- (Spoils of War re-rolls only in phase I)
  end
  r.restricted = r.tie
  local names = {}
  for k in pairs(r.tie) do
    r.rolls[k] = nil
    names[#names + 1] = r.names[k] or k
  end
  table.sort(names)
  r.phase, r.rollStarted, r.tie = "roll", GetTime(), nil
  local list = table.concat(names, ";")
  BT.Comms.Group("MLR", r.id, list)
  startOffer(list)
  if LR.ShowOffer then LR.ShowOffer() end
  announce(BT.Lf("loot_roll_tie", r.link, table.concat(names, ", ")))
  changed()
  return true
end

-- the loot slot still holding the item (it may have moved)
local function findSlot(r)
  local n = tonumber(call(GetNumLootItems)) or 0
  local function matches(slot)
    return call(GetLootSlotLink, slot) == r.link and (not r.source or lootSource(slot) == r.source)
  end
  if r.slot and r.slot <= n and matches(r.slot) then return r.slot end
  for s = 1, math.min(n, 40) do
    if matches(s) then return s end
  end
  return nil
end

-- the game's master loot candidate index of a group unit
local function candidate(slot, unit)
  local keys = {}
  for _, k in ipairs(unitKeys(unit) or {}) do keys[k:lower()] = true end
  local base = (call(UnitName, unit) or ""):lower()
  for i = 1, 40 do
    local n = call(GetMasterLootCandidate, slot, i)
    if type(n) == "string" and safe(n) then
      local ln = n:lower()
      if keys[ln] or ln==base or ln==base.."-"..myRealm():lower() then
        local candidateUnit=winnerFrom(n)
        if candidateUnit and sameUnit(candidateUnit,unit) then return i end
      end
    end
  end
  return nil
end

local function finish(given)
  local r = round
  local w = r.winner
  r.phase = given and "given" or "done"
  BT.Comms.Group("MLW", r.id, w.name, w.choice, w.roll or 0)
  if offer and offer.id == r.id then
    offer.phase, offer.winner, offer.choice, offer.roll, offer.closed = "done", w.name, w.choice, w.roll, GetTime()
  end
  announce(BT.Lf("loot_roll_winner", w.name, r.link, L["loot_roll_" .. w.choice] or w.choice, w.roll or 0))
  changed()
end

-- give the item to the winner through the game's master loot
function LR.Give(confirmedPracticeRound)
  local r = round
  if not r or r.phase ~= "result" or not r.winner or not LR.IAmMasterLooter() then return false, "state" end
  if r.session then
    local v=session()
    local sr=v and v.round
    if not sr or sr.state~="result" or sr.item~=r.item or not sr.winners[1] then return false,"session" end
    local winner=winnerFrom(sr.winners[1])
    if not winner or keyOf(winner)~=r.winner.key then return false,"session" end
  end
  local unit = winnerFrom(r.winner.key)
  if not unit or not r.winner.guid or call(UnitGUID,unit)~=r.winner.guid then return false, "gone" end
  local G = BT.RaidLedger
  local practicing = G and G.Practicing and G.Practicing()
  if confirmedPracticeRound then
    if confirmedPracticeRound ~= r or not r.practice or not practicing then return false, "state" end
  elseif r.practice or practicing then
    finish(false)
    return true
  end
  local slot = findSlot(r)
  if not slot then return false, "loot" end
  local index = candidate(slot, unit)
  if not index or not GiveMasterLoot then return false, "candidate" end
  local ok,given=pcall(GiveMasterLoot, slot, index)
  if not ok or given==false then return false, "give" end
  finish(true)
  return true
end

-- the loot window is gone (or the item was traded): name the winner only
function LR.AnnounceWinner()
  local r = round
  if not r or r.phase ~= "result" or not r.winner or not LR.IAmMasterLooter() then return false, "state" end
  finish(false)
  return true
end

-- Spoils of War: the officer confirms the item reached the winner
function LR.RecordDelivery()
  local r = round
  if not LR.IAmMasterLooter() or not r or not r.session or r.recorded or (r.phase ~= "given" and r.phase ~= "done") then return false, "state" end
  local v, S = session()
  local sr=v and v.round
  local winner=sr and sr.winners and sr.winners[1] and winnerFrom(sr.winners[1])
  if not S or not winner or sr.item~=r.item or sr.state~="result" or not r.winner or keyOf(winner)~=r.winner.key then return false,"session" end
  local result = LR.View()
  local ok, done, why = pcall(S.ConfirmDelivery, true)
  if not (ok and done) then return false, why or "session" end
  result.recorded = true
  r.recorded, r.resultView = true, result
  changed()
  return true
end

-- the end of the raid: its Dad KP into the officers' journal (attendance,
-- deliveries), sent to the guild; the session closes
function LR.QuickRunning()
  local v, S = session()
  return v ~= nil and S.Quick and S.Quick() or false
end
function LR.EndRaid()
  local v, S = session()
  if not v or not S.Quick or not S.Quick() then return false, "state" end
  if v.round or (round and round.phase ~= "given" and round.phase ~= "done") then return false, "session_round" end
  local ok, why = S.SaveQuick()
  if not ok then return false, "save" end
  round = nil
  changed()
  return true, why
end

function LR.ClearPractice()
  if not round or not round.practice then return end
  BT.Comms.Group("MLW", round.id, "", "", 0)
  if offer and offer.id == round.id then offer = nil end
  round = nil
  changed()
end

function LR.Cancel()
  local r = round
  if not r then return false end
  if r.session then
    local v, S = session()
    if v and v.round then
      -- Spoils of War cancels a round only before the rolls; after that the
      -- officer settles it (or aborts the session) in its own window
      if r.phase ~= "choose" or not S then return false, "session_cancel" end
      local ok, cancelled = pcall(S.CancelRound)
      if not (ok and cancelled) then return false, "session_cancel" end
    end
  end
  if r.phase ~= "given" and r.phase ~= "done" then BT.Comms.Group("MLW", r.id, "", "", 0) end
  if offer and offer.id == r.id then offer.phase, offer.winner, offer.closed = "done", nil, GetTime() end
  round = nil
  changed()
  return true
end

-- Everyone in the group with their answer, roll and raid points (when a
-- signed journal is present: display only, the rules apply in Spoils of War).
function LR.View()
  local r = round
  if not r then return nil end
  if r.resultView then return r.resultView end
  local sv = r.session and session()
  local points = {}
  local ok, view = pcall(BT.RaidPoints and BT.RaidPoints.View or function() return nil end)
  if ok and type(view) == "table" then
    for _, m in ipairs(view.members or {}) do points[m.main:lower()] = m.balance end
  end
  -- a member's balance under any of their names (the journal keeps main names)
  local byKey = {}
  for _, u in ipairs(groupUnits()) do
    local k = keyOf(u)
    for _, name in ipairs(k and unitKeys(u) or {}) do
      local b = points[name:lower()]
      if b and byKey[k] == nil then byKey[k] = b end
    end
  end
  local rows, seen = {}, {}
  for _, e in ipairs(LR.Ranking(r)) do
    e.points = byKey[e.key]
    rows[#rows + 1] = e
    seen[e.key] = true
  end
  for _, u in ipairs(groupUnits()) do
    local k = keyOf(u)
    if k and not seen[k] and not (r.restricted and not r.restricted[k]) then
      rows[#rows + 1] = { key = k, name = displayName(u), points = byKey[k] }
    end
  end
  local pending = 0
  if sv and sv.round then
    local priority = { wish = 1, main = 2, off = 3, pass = 6 }
    for _, e in ipairs(rows) do
      local unit = unitOf(e.key)
      local p = unit and sessionPerson(sv, unit)
      e.lead = r.winner and r.winner.key == e.key
      e.points, e.total = nil, e.roll
      e.unsettled = r.unsettled and r.unsettled[e.key]
      if p and p.present then
        e.tier, e.roll, e.total, e.points, e.wish = p.tier, p.roll, p.total, p.bonus, p.wish
        e.choice = p.tier == "off" and "greed" or p.tier == "pass" and "pass" or (p.tier and "need")
        e.waiting = not p.tier or e.unsettled or (r.phase == "roll" and p.tier ~= "pass" and not p.roll)
        if e.waiting then pending = pending + 1 end
        e.priority = priority[p.tier] or 0
      else
        e.priority = e.choice == "need" and 4 or e.choice == "greed" and 5 or 7
      end
    end
    table.sort(rows, function(a,b)
      if a.lead ~= b.lead then return a.lead end
      if a.priority ~= b.priority then return a.priority < b.priority end
      if a.total ~= b.total then return (a.total or -1) > (b.total or -1) end
      return a.name < b.name
    end)
  end
  return { pending = pending, crew = sv and sv.crew, practice = r.practice, restricted = r.restricted ~= nil,
           id = r.id, phase = r.phase, link = LR.ItemLink(r.str) or r.link, item = r.item, session = r.session,
           sessionTie = r.sessionTie, winner = r.winner, recorded = r.recorded, rows = rows }
end

-- master looter: show the panel when the loot window opens with something to roll
local lootQueued = false
local function lootOpened()
  if lootQueued then return end
  lootQueued = true
  -- (a moment later: the loot window's slots are filled)
  BT.After(0.3, function()
    lootQueued = false
    if not BT.db or (tonumber(call(GetNumLootItems)) or 0) == 0 then return end
    if round and round.phase == "choose" and LR.IAmMasterLooter() and
      (not findSlot(round) or (round.lootClosed and not round.source)) then
      LR.Cancel()
    end
    if round and round.phase == "choose" and round.lootClosed and findSlot(round) then
      round.lootClosed = nil
      if LR.ShowOffer and offer and not offer.mine then LR.ShowOffer() end
    end
    if BT.db.lootRollAuto == false then return end
    local G = BT.RaidLedger
    local practice = G and G.Practicing and G.Practicing()
    if not practice and BT.db.skippedRaids and not session() and BT.RaidPointsSession and BT.RaidPointsSession.QuickCandidate then
      local ok,_,token=BT.RaidPointsSession.QuickCandidate()
      if ok and skipped(decisionScope(token)) then return end
    end
    local items = (tonumber(call(GetNumLootItems)) or 0) > 0 and LR.LootItems() or {}
    if LR.IAmMasterLooter() and #items > 0 and LR.ShowMaster then LR.ShowMaster(true) return end
    -- practice: say what the game reports, so the test can go on
    if practice and (tonumber(call(GetNumLootItems)) or 0) > 0 then
      BT.Print(("Practice loot: method=%s threshold=%s items=%s offered=%d master=%s"):format(
        tostring(call(GetLootMethod)), tostring(call(GetLootThreshold)), tostring(call(GetNumLootItems)),
        #items, tostring(LR.MasterLooterUnit())))
    end
  end)
end
BT.On("LOOT_CLOSED", function()
  if round then round.lootClosed = true end
  if LR.HideLootPicker then LR.HideLootPicker() end
end)
BT.On("LOOT_OPENED", lootOpened)
BT.On("LOOT_READY", lootOpened)
-- leaving the group closes everything
BT.On("GROUP_ROSTER_UPDATE", function()
  if not call(IsInGroup) and not call(IsInRaid) then
    round, offer, LR.raid, LR.declared = nil, nil, nil, nil
    changed()
  end
end)

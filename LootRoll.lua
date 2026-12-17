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
--    MLO  id itemString           master looter: roll open (choose)
--    MLR  id tied                 master looter: roll now (tied = names of a
--                                 tie re-roll joined by ";", or "")
--    MLC  id choice               member: need / greed / pass
--    MLD  spec active             member: Main Spec and Dad KP activation for
--                                 the raid (a quick raid; locked at their first roll)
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
  local keys = {}
  for _, k in ipairs(unitKeys(unit) or {}) do
    keys[k:lower()] = true
    keys[(k:match("^([^%-]+)") or k):lower()] = true
  end
  for _, p in ipairs(v.people) do
    if type(p.name) == "string" and keys[p.name:lower()] then return p end
  end
  return nil
end

local function sessionClassify(r, unit, choice)
  local v, S = session()
  if not v then return end
  local p = sessionPerson(v, unit)
  if not p or not p.present then return end
  local tier
  if choice == "pass" then tier = "pass"
  elseif p.wish then tier = (choice == "need") and "wish" or nil   -- a wishlisted Greed: the officer decides
  else tier = (choice == "need") and "main" or "off" end
  local ok, done = false, false
  if tier and v.round and v.round.state == "classify" then ok, done = pcall(S.Classify, p.id, tier)
  elseif tier == "pass" and v.round and v.round.state == "rolling" then ok, done = pcall(S.Pass, p.id) end
  r.unsettled = r.unsettled or {}
  r.unsettled[keyOf(unit) or "?"] = not (ok and done) or nil
end

-- ---------------------------------------------------------------------------
--  Member side
-- ---------------------------------------------------------------------------
local function startOffer(restricted)
  local o = offer
  if not o then return end
  o.opened=GetTime()
  o.observed=nil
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
  r.choices[k], r.names[k] = choice, displayName(unit)
  if r.manual then r.manual[k] = nil end
  if r.session then sessionClassify(r, unit, choice) end
  changed()
  return true
end

function LR.Offer() return offer end

-- my answer to the open roll
function LR.Choose(choice)
  local o = offer
  if not o or not CHOICES[choice] then return false end
  if o.phase ~= "choose" and not (o.phase == "roll" and choice == "pass" and not o.rolled and not o.tie) then return false end
  o.mine = choice
  if choice == "pass" then o.mayRoll = false end
  if round and round.id == o.id then recordChoice("player", choice)   -- I am the master looter
  else BT.Comms.Group("MLC", o.id, choice) end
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

BT.Comms.On("MLO", function(sender, dist, gk, id, str, dkp)
  if not groupDist(dist) or not validId(id) or not isMasterLooter(sender) then return end
  local s, item = itemString(str)
  if not s or not BT.Security.Budget("mlo:" .. sender, 20, 60) then return end
  dkp = (dkp == "1" or dkp == "2") and tonumber(dkp) or nil
  offer = { id = id, ml = sender, mlName = displayName(unitOf(sender)), str = s, item = item, phase = "choose", opened = GetTime(), dkp = dkp }
  changed()
  if LR.ShowOffer then LR.ShowOffer() end
end)

BT.Comms.On("MLR", function(sender, dist, gk, id, tied)
  if not groupDist(dist) or not freshOffer(sender, id) or not isMasterLooter(sender) then return end
  if type(tied) ~= "string" or #tied > 255 or not safe(tied) then tied = "" end
  offer.opened = GetTime()                       -- the master looter is still at it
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

-- my Main Spec and Dad KP for this raid (a quick raid; until my first roll)
function LR.Declare(spec, active)
  local o = offer
  if not o or not o.dkp or (spec ~= "tank" and spec ~= "healer" and spec ~= "dps") then return false end
  active = (o.dkp == 2 and active == true) or false
  if o.ml == "player" then
    local v, S = session()
    local p = v and sessionPerson(v, "player")
    if not p or not S.QuickDeclare(p.id, spec, active) then return false end
  else
    BT.Comms.Group("MLD", spec, active and "1" or "0")
  end
  LR.declared = { ml = o.ml, spec = spec, active = active, at = GetTime() }
  changed()
  return true
end
function LR.Declared()
  local d, o = LR.declared, offer
  if d and o and d.ml == o.ml and GetTime() - d.at < 12 * 3600 then return d end
  return nil
end
BT.Comms.On("MLD", function(sender, dist, gk, spec, active)
  if not groupDist(dist) or not LR.IAmMasterLooter() or not BT.Security.Budget("mld:" .. sender, 10, 60) then return end
  local v, S = session()
  if not v or not v.quick then return end
  local unit = unitOf(sender)
  local p = unit and sessionPerson(v, unit)
  if p and S.QuickDeclare(p.id, spec, active == "1") then
    BT.Print(BT.Lf("loot_roll_declared", p.name, L[spec] or spec, active == "1" and v.phase == 2 and L.loot_roll_dkp_on or L.loot_roll_dkp_off))
    changed()
  end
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
  for s = 1, math.min(n, 40) do
    local link = call(GetLootSlotLink, s)
    if itemString(link) then
      local _, _, quality = call(GetItemInfo, link)
      if (tonumber(quality) or 0) >= threshold then out[#out + 1] = { slot = s, link = link } end
    end
  end
  return out
end

function LR.Open(slot)
  if not LR.IAmMasterLooter() then return false, "master" end
  if round and round.phase ~= "given" and round.phase ~= "done" then return false, "busy" end
  slot = tonumber(slot)
  local link = slot and call(GetLootSlotLink, slot)
  local str, item = itemString(link)
  if not str then return false, "item" end
  -- the officers' journal: the first item starts the raid's Dad KP (a quick
  -- raid), the next ones count whoever of the team joined since
  local QS = BT.RaidPointsSession
  if QS and QS.QuickStart and BT.RaidPoints and BT.RaidPoints.OfficerMode and BT.RaidPoints.OfficerMode()
    and BT.RaidLedger and BT.RaidLedger.CanEdit() then
    if not session() then
      local ok, started, crew, last = pcall(QS.QuickStart)
      if ok and started then
        BT.Print(BT.Lf("loot_roll_quick_started", tostring(crew)))
        if BT.RaidLedger.Practicing and BT.RaidLedger.Practicing() then BT.Print(L.raid_practice_note) end
      elseif ok and crew == "tonight" and not LR.toldTonight then
        -- one Dad KP raid per team a night: the rest of tonight's loot is a plain roll
        LR.toldTonight = true
        BT.Print(BT.Lf("loot_roll_quick_tonight", date and date("%H:%M", last or 0) or "?"))
      end
    elseif QS.Quick and QS.Quick() then pcall(QS.QuickRefresh) end
  end
  -- a Spoils of War round still open (rolling, tie, result not recorded):
  -- settle it first, or this roll would silently skip the raid point rules
  local v, S = session()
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
  round = { id = id, slot = slot, link = link, str = str, item = item, phase = "choose",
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
  offer = { id = id, ml = "player", mlName = displayName("player"), str = str, item = item, phase = "choose", opened = GetTime(), dkp = dkp }
  BT.Comms.Group("MLO", id, str, dkp and tostring(dkp) or "")
  announce(BT.Lf(round.session and "loot_roll_announce_session" or "loot_roll_announce", link))
  changed()
  if LR.ShowOffer then LR.ShowOffer() end
  return true
end

function LR.StartRolls()
  local r = round
  if not r or r.phase ~= "choose" or not LR.IAmMasterLooter() then return false, "state" end
  if r.session then
    local v, S = session()
    if not v or not v.round or v.round.state ~= "classify" then return false, "session" end
    -- Spoils of War never changes a priority silently: every present member
    -- must be classified (here or in its window) before the rolls start
    local missing = {}
    for _, p in ipairs(v.people) do
      if p.present and not p.tier then
        -- a quick raid: whoever didn't answer passes (no waiting on a raider without the addon)
        local passed = S.Quick and S.Quick() and select(2, pcall(S.Classify, p.id, "pass"))
        if not passed then missing[#missing + 1] = p.name end
      end
    end
    if #missing > 0 then
      table.sort(missing)
      return false, "unclassified", table.concat(missing, ", ")
    end
    local ok, started = pcall(S.BeginRoll)
    if not (ok and started) then return false, "session" end
  end
  r.phase, r.rollStarted, r.restricted = "roll", GetTime(), nil
  BT.Comms.Group("MLR", r.id, "")
  startOffer("")
  announce(BT.Lf(r.session and "loot_roll_now_session" or "loot_roll_now", r.link))
  changed()
  return true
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
    local log=personalLog(true)
    if log then
      log[#log+1]={item=o.item,at=BT.Now(),roll=roll,choice=o.mine,tie=o.tie}
      if #log>200 then table.remove(log,1) end
    end
  end
  if not judging then return end
  local k = unit and keyOf(unit)
  if not k or r.rolls[k] or r.choices[k] == "pass" then return end
  if r.restricted and not r.restricted[k] then return end
  r.rolls[k], r.names[k] = roll, displayName(unit)
  -- a plain /roll without an answer: Greed (answering in Blacktide is never
  -- worse than skipping it); the master looter may change it (LR.SetChoice)
  if not r.choices[k] then r.choices[k], r.manual[k] = "greed", true end
  changed()
end)

-- The master looter sets Need / Greed for a plain /roll (someone without the
-- addon says "need" in raid chat). Only for answers that came from a /roll.
function LR.SetChoice(key, choice)
  local r = round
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
    local _, S = session()
    if not S then return false, "session" end
    local ok, closed = pcall(S.CloseRoll)
    if not (ok and closed) then return false, "session" end
    local v = session()
    local sr = v and v.round
    if not sr and v then
      -- The team passed: guests (other teams, members on an alt) may still
      -- have it, by Need / Greed and their roll, without Dad KP.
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
  announce(BT.Lf("loot_roll_tie", r.link, table.concat(names, ", ")))
  changed()
  return true
end

-- the loot slot still holding the item (it may have moved)
local function findSlot(r)
  local n = tonumber(call(GetNumLootItems)) or 0
  if r.slot and r.slot <= n and call(GetLootSlotLink, r.slot) == r.link then return r.slot end
  for s = 1, math.min(n, 40) do
    if call(GetLootSlotLink, s) == r.link then return s end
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
function LR.Give()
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
  local ok, done, why = pcall(S.ConfirmDelivery, true)
  if not (ok and done) then return false, why or "session" end
  r.recorded = true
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
  local draft, why = S.Draft()
  if not draft then return false, why or "session" end
  local ok = BT.RaidLedger and BT.RaidLedger.Commit(draft)
  if not ok then return false, "session" end
  S.Abort()
  round = nil
  changed()
  return true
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
    if r.session then
      local sv = session()
      for _, p in ipairs(sv and sv.people or {}) do
        if p.total and type(p.name) == "string" and (e.name or ""):lower():match("^([^%-]+)") == p.name:lower():match("^([^%-]+)") then
          e.total = p.total
        end
      end
    end
    -- in a Spoils of War round its rules pick the winner, not this order
    if r.session then e.lead = (r.winner and r.winner.key == e.key) or nil end
    rows[#rows + 1] = e
    seen[e.key] = true
  end
  for _, u in ipairs(groupUnits()) do
    local k = keyOf(u)
    if k and not seen[k] and not (r.restricted and not r.restricted[k]) then
      rows[#rows + 1] = { key = k, name = displayName(u), points = byKey[k] }
    end
  end
  return { id = r.id, phase = r.phase, link = LR.ItemLink(r.str) or r.link, item = r.item, session = r.session,
           sessionTie = r.sessionTie, winner = r.winner, recorded = r.recorded, rows = rows }
end

-- master looter: show the panel when the loot window opens with something to roll
BT.On("LOOT_OPENED", function()
  if not BT.db or BT.db.lootRollAuto == false or not LR.IAmMasterLooter() then return end
  if #LR.LootItems() > 0 and LR.ShowMaster then LR.ShowMaster() end
end)
-- leaving the group closes everything
BT.On("GROUP_ROSTER_UPDATE", function()
  if not call(IsInGroup) and not call(IsInRaid) then
    round, offer = nil, nil
    changed()
  end
end)

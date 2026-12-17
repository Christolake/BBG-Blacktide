local ADDON, BT = ...
-- ============================================================================
--  Gear: what each member of the Company wears, for the raid teams in Spoils
--  of War - item level, every slot, and the slots left without an enchant
--  (as Guilds of WoW's website shows a roster).
--
--  The game only lets you inspect someone standing next to you, so each
--  client tells the others its OWN gear: at login, when it changes (a few
--  seconds after), and every 15 minutes if it changed. Item, enchant and
--  random suffix of each slot - nothing else. Kept 30 days.
--
--  Wire (Comms.lua; guild and the Company's channel):
--    GRS at part total level slots race sex   my gear: "slot.item.enchant.suffix,..." in parts
--                                      (race and sex: the raider card's portrait)
--    GRQ                               "send me yours" (login)
-- ============================================================================
local Gear = {}
BT.Gear = Gear
local L = BT.L

local SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }   -- (no shirt, no tabard)
Gear.SLOTS = SLOTS
local SLOT_NAME = { [1] = "HEADSLOT", [2] = "NECKSLOT", [3] = "SHOULDERSLOT", [5] = "CHESTSLOT", [6] = "WAISTSLOT",
  [7] = "LEGSSLOT", [8] = "FEETSLOT", [9] = "WRISTSLOT", [10] = "HANDSSLOT", [11] = "FINGER0SLOT", [12] = "FINGER1SLOT",
  [13] = "TRINKET0SLOT", [14] = "TRINKET1SLOT", [15] = "BACKSLOT", [16] = "MAINHANDSLOT", [17] = "SECONDARYHANDSLOT",
  [18] = "RANGEDSLOT" }
-- the slots an enchanter can always reach; head, legs and shoulders only at
-- 60 (their enchants come from raids and reputations)
local ENCHANT = { [5] = true, [8] = true, [9] = true, [10] = true, [15] = true, [16] = true }
local ENCHANT_AT_60 = { [1] = true, [3] = true, [7] = true }
local OFFHAND_ENCHANT = { INVTYPE_SHIELD = true, INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true }
local PER_PART, KEEP, EVERY = 9, 30 * 86400, 900

local function now() return BT.Now() end
local function db()
  BT.db.gear = BT.db.gear or {}
  return BT.db.gear
end
local function info(id)
  local get = C_Item and C_Item.GetItemInfo or GetItemInfo
  if not get or not id then return nil end
  return get(id)
end

function Gear.SlotName(slot) return _G[SLOT_NAME[slot] or ""] or tostring(slot) end
function Gear.Link(g) return "item:" .. g.item .. ":" .. (g.enchant or 0) .. ":0:0:0:" .. (g.suffix or 0) end

-- ---------------------------------------------------------------------------
--  Reading a set of gear: { [slot] = { item, enchant, suffix } }
-- ---------------------------------------------------------------------------
-- may this slot carry an enchant, at this level?
function Gear.Enchantable(slot, item, level)
  if ENCHANT[slot] then return true end
  if ENCHANT_AT_60[slot] then return (level or 0) >= 60 end
  if slot == 17 and item then
    local equipLoc = select(9, info(item))
    return OFFHAND_ENCHANT[equipLoc or ""] or false
  end
  return false
end
-- average item level over the 17 slots (an empty one counts 0; a two-hander
-- with nothing in the off hand counts twice), and how many items the game
-- could not tell yet (not in its cache)
function Gear.ItemLevel(slots)
  local total, unknown = 0, 0
  for _, s in ipairs(SLOTS) do
    local g = slots[s]
    if g then
      local lvl = select(4, info(g.item))
      if lvl then total = total + lvl else unknown = unknown + 1 end
    elseif s == 17 and slots[16] and select(9, info(slots[16].item)) == "INVTYPE_2HWEAPON" then
      total = total + (select(4, info(slots[16].item)) or 0)
    end
  end
  return total / #SLOTS, unknown
end
function Gear.Missing(slots, level)
  local missing = {}
  for _, s in ipairs(SLOTS) do
    local g = slots[s]
    if g and (g.enchant or 0) == 0 and Gear.Enchantable(s, g.item, level) then missing[#missing + 1] = s end
  end
  return missing
end

-- mine, from the game
function Gear.Mine()
  local slots = {}
  for _, s in ipairs(SLOTS) do
    local link = GetInventoryItemLink and GetInventoryItemLink("player", s)
    if type(link) == "string" and not (issecretvalue and issecretvalue(link)) then
      local item, enchant, rest = link:match("item:(%d+):(%-?%d*):([^|]*)")
      if item then
        local fields = {}
        for f in ((rest or "") .. ":"):gmatch("([^:]*):") do fields[#fields + 1] = f end
        slots[s] = { item = tonumber(item), enchant = tonumber(enchant) or 0, suffix = tonumber(fields[5]) or 0 }
      end
    end
  end
  return slots
end
local function encode(slots)
  local parts = {}
  for _, s in ipairs(SLOTS) do
    local g = slots[s]
    if g then parts[#parts + 1] = s .. "." .. g.item .. "." .. (g.enchant or 0) .. "." .. (g.suffix or 0) end
  end
  return parts
end

-- ---------------------------------------------------------------------------
--  Sharing mine
-- ---------------------------------------------------------------------------
local function shout(kind, ...)
  BT.Comms.Broadcast(kind, ...)
  if BT.HasSisterGuild and BT.HasSisterGuild() and BT.Comms.Fleet then BT.Comms.Fleet(kind, ...) end
end
local lastSent
function Gear.ShareMine(force)
  if not BT.db or not BT.InGuild() then return false end
  local slots = Gear.Mine()
  local list = encode(slots)
  if #list == 0 then return false end
  local key = table.concat(list, ",")
  if key == lastSent and not force then return false end
  lastSent = key
  local at, level = now(), UnitLevel and UnitLevel("player") or 0
  local race = UnitRace and select(2, UnitRace("player")) or nil
  local sex = UnitSex and UnitSex("player") or nil
  local total = math.ceil(#list / PER_PART)
  for part = 1, total do
    local slice = {}
    for i = (part - 1) * PER_PART + 1, math.min(#list, part * PER_PART) do slice[#slice + 1] = list[i] end
    shout("GRS", tostring(at), tostring(part), tostring(total), tostring(level), table.concat(slice, ","), race or "", tostring(sex or 0))
  end
  db()[(BT.me or "?"):lower()] = { name = BT.me, at = at, level = level, slots = slots, race = race, sex = sex }
  return true
end

-- someone's gear, by name (with or without Forever's surname)
function Gear.Of(name)
  if type(name) ~= "string" then return nil end
  local same = BT.GoWShare and BT.GoWShare.SameCharacter
  local short = (BT.Short and BT.Short(name) or name):lower()
  local d = db()
  local e = d[short]
  if not e and same then
    for _, x in pairs(d) do if same(x.name or "", name) then e = x; break end end
  end
  if e and now() - (e.at or 0) <= KEEP then return e end
end

-- ---------------------------------------------------------------------------
--  Receiving
-- ---------------------------------------------------------------------------
local function fromCompany(sender, dist)
  if BT.IsMe(sender) then return false end
  if dist == "GUILD" then return BT.roster[sender] ~= nil end
  if dist ~= "CHANNEL" then return false end
  local C = BT.Comms
  return C.fromChannel == "fleet" and C.fromVerified == true and C.fromOwn == false
    and BT.IsSisterGuild and BT.IsSisterGuild(C.fromGuild) or false
end
local parts = {}
BT.Comms.On("GRS", function(sender, dist, gk, at, part, total, level, data, race, sex)
  if not fromCompany(sender, dist) or not BT.Security.Budget("grs:" .. sender, 12, 300) then return end
  at, part, total, level = tonumber(at), tonumber(part), tonumber(total), tonumber(level)
  if not at or at > now() + 300 or not part or not total or total < 1 or total > 3 or part < 1 or part > total then return end
  local p = parts[sender]
  if not p or p.at ~= at then p = { at = at, got = {}, n = 0 }; parts[sender] = p end
  if p.got[part] then return end
  local got = {}
  for s, item, ench, suffix in (data or ""):gmatch("(%d+)%.(%d+)%.(%d+)%.(%-?%d+)") do
    s, item = tonumber(s), tonumber(item)
    if SLOT_NAME[s] and item >= 1 and item <= 99999999 then
      got[s] = { item = item, enchant = math.min(99999, tonumber(ench) or 0), suffix = math.max(-99999, math.min(99999, tonumber(suffix) or 0)) }
    end
  end
  p.got[part], p.n = got, p.n + 1
  if p.n < total then return end
  parts[sender] = nil
  local slots = {}
  for i = 1, total do for s, g in pairs(p.got[i] or {}) do slots[s] = g end end
  local key = (BT.Short and BT.Short(sender) or sender):lower()
  local old = db()[key]
  if old and (old.at or 0) >= at then return end
  race = type(race) == "string" and race:match("^%a+$") and #race <= 20 and race or nil
  sex = tonumber(sex)
  db()[key] = { name = BT.Short and BT.Short(sender) or sender, at = at, level = math.max(0, math.min(100, level or 0)), slots = slots,
    race = race, sex = (sex == 2 or sex == 3) and sex or nil }
  if Gear.OnChange then pcall(Gear.OnChange) end
end)
BT.Comms.On("GRQ", function(sender, dist)
  if not fromCompany(sender, dist) or not BT.Security.Budget("grq", 2, 300) then return end
  BT.After(2 + math.random() * 12, function() Gear.ShareMine(true) end)
end)

-- when to send mine
local changing
BT.On("PLAYER_EQUIPMENT_CHANGED", function()
  if changing then return end
  changing = true
  BT.After(10, function() changing = nil; pcall(Gear.ShareMine) end)
end)
BT.On("PLAYER_LOGIN", function()
  BT.After(45, function()
    if not BT.db or not BT.InGuild() then return end
    for key, e in pairs(db()) do if now() - (e.at or 0) > KEEP then db()[key] = nil end end
    shout("GRQ")
    Gear.ShareMine(true)
  end)
end)
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(EVERY, function() pcall(Gear.ShareMine) end) end

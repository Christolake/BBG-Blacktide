local ADDON, BT = ...
local A = {}
BT.Attunement = A

-- Raid attunements: each client checks its own character (an item in the bags
-- or bank, or a completed quest) and tells the guild which raids it's attuned
-- to. Shown in Spoils of War's team roster for the raids that ask for one.
-- What a guildmate says about themselves is a claim, for planning only: it
-- never grants or blocks anything. No addon (or no word yet): unknown.
local function list() return BT.Config and BT.Config.attunements or {} end
local function db()
  BT.db.attune = type(BT.db.attune) == "table" and BT.db.attune or {}
  return BT.db.attune
end
local function key(name) return type(name) == "string" and (BT.Short and BT.Short(name) or name):lower() or nil end

local function itemCount(id)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  if not f then return 0 end
  local ok, n = pcall(f, id, true)
  return ok and type(n) == "number" and n or 0
end
local function questDone(id)
  local f = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
  if not f then return false end
  local ok, done = pcall(f, id)
  return ok and done == true
end

-- my standing (1 Hated .. 8 Exalted) with a faction: by its id when the
-- config has one, else by its name in my reputation list
local function factionStanding(f)
  if type(f) ~= "table" then return nil end
  if f.id then
    local CR = C_Reputation
    if CR and CR.GetFactionDataByID then
      local ok, d = pcall(CR.GetFactionDataByID, f.id)
      if ok and type(d) == "table" and type(d.reaction) == "number" then return d.reaction end
    end
    if GetFactionInfoByID then
      local ok, _, _, st = pcall(GetFactionInfoByID, f.id)
      if ok and type(st) == "number" then return st end
    end
  end
  local names = {}
  for _, n in ipairs(f.names or {}) do names[n:lower()] = true end
  local CR = C_Reputation
  local count = (CR and CR.GetNumFactions and CR.GetNumFactions()) or (GetNumFactions and GetNumFactions()) or 0
  for i = 1, math.min(count, 300) do
    local name, st
    if CR and CR.GetFactionDataByIndex then
      local ok, d = pcall(CR.GetFactionDataByIndex, i)
      if ok and type(d) == "table" then name, st = d.name, d.reaction end
    elseif GetFactionInfo then
      local ok, n, _, r = pcall(GetFactionInfo, i)
      if ok then name, st = n, r end
    end
    if type(name) == "string" and names[name:lower()] and type(st) == "number" then return st end
  end
end
A.FactionStanding = factionStanding

-- the raids my character is attuned to, as a set of keys, and my standing
-- with each raid's faction when it has one
function A.Mine()
  local out, rep = {}, {}
  for _, r in ipairs(list()) do
    local yes = false
    for _, id in ipairs(r.items or {}) do if itemCount(id) > 0 then yes = true end end
    for _, n in ipairs(r.itemNames or {}) do if itemCount(n) > 0 then yes = true end end
    for _, id in ipairs(r.quests or {}) do if questDone(id) then yes = true end end
    if r.faction then
      local st = factionStanding(r.faction)
      rep[r.key] = st
      if st and r.faction.need and st >= r.faction.need then yes = true end
    end
    if yes then out[r.key] = true end
  end
  return out, rep
end

-- what I know of a player: { [raid key] = true|false }, and standings; nil when unknown
function A.Of(name)
  if BT.IsMe and BT.IsMe(name) then
    local mine, rep = A.Mine()
    local out = {}
    for _, r in ipairs(list()) do out[r.key] = mine[r.key] == true end
    return out, rep
  end
  local k = key(name)
  local g = BT.GuildName and BT.GuildName()
  local e = k and g and db()[g] and db()[g][k]
  if type(e) ~= "table" or type(e.keys) ~= "table" then return nil end
  local out = {}
  for _, r in ipairs(list()) do out[r.key] = e.keys[r.key] == true end
  return out, type(e.rep) == "table" and e.rep or {}
end

local STANDING = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
local function standingLabel(st) return _G["FACTION_STANDING_LABEL" .. st] or STANDING[st] or "?" end

-- a short cell: each raid's short name, green when attuned, red when not;
-- a raid behind a reputation shows the standing while not there yet
function A.Cell(name)
  local s, rep = A.Of(name)
  if not s then return nil end
  local parts = {}
  for _, r in ipairs(list()) do
    local st = r.faction and rep and rep[r.key]
    if s[r.key] then parts[#parts + 1] = "|cff6fae8f" .. r.short .. "|r"
    elseif st then parts[#parts + 1] = "|cffb89a62" .. r.short .. " " .. standingLabel(st) .. "|r"
    else parts[#parts + 1] = "|cffd8423f" .. r.short .. "|r" end
  end
  return table.concat(parts, " ")
end

-- sharing: on login, when the bags or quests change (once things settle), and on request
local lastSent, pending
local function share(force)
  if not BT.InGuild or not BT.InGuild() or #list() == 0 then return end
  local mine, rep = A.Mine()
  local keys = {}
  for k in pairs(mine) do keys[#keys + 1] = k end
  for k, st in pairs(rep) do keys[#keys + 1] = k .. ":" .. st end
  table.sort(keys)
  local text = table.concat(keys, ",")
  if not force and text == lastSent then return end
  lastSent = text
  BT.Comms.Broadcast("ATN", BT.Now(), text)
end
A.Share = share
local function soon()
  if pending then return end
  pending = true
  BT.After(10, function() pending = nil; share(false) end)
end

BT.Comms.On("ATN", function(sender, dist, gk, at, text)
  if dist ~= "GUILD" or not (BT.roster and BT.roster[sender]) or not BT.Security.Budget("atn:" .. sender, 6, 300) then return end
  at = tonumber(at)
  local g = BT.GuildName and BT.GuildName()
  if not at or not g or at > BT.Now() + 300 or type(text) ~= "string" or #text > 120 then return end
  local known, keys, rep = {}, {}, {}
  for _, r in ipairs(list()) do known[r.key] = r end
  for k in text:gmatch("[^,]+") do
    local rk, st = k:match("^([%w_]+):([1-8])$")
    if rk and known[rk] and known[rk].faction then rep[rk] = tonumber(st)
    elseif known[k] then keys[k] = true end
  end
  local d = db()
  d[g] = type(d[g]) == "table" and d[g] or {}
  local old = d[g][key(sender)]
  if old and (old.at or 0) > at then return end
  d[g][key(sender)] = { keys = keys, rep = rep, at = at }
end)
BT.Comms.On("ATQ", function(sender, dist)
  if dist ~= "GUILD" or not (BT.roster and BT.roster[sender]) or not BT.Security.Budget("atq", 2, 300) then return end
  BT.After(2 + math.random() * 10, function() share(true) end)
end)

BT.On("PLAYER_LOGIN", function()
  BT.After(25, function()
    share(true)
    if BT.InGuild and BT.InGuild() then BT.Comms.Broadcast("ATQ") end
  end)
end)
BT.On("BAG_UPDATE_DELAYED", soon)
BT.On("QUEST_TURNED_IN", soon)
BT.On("UPDATE_FACTION", soon)

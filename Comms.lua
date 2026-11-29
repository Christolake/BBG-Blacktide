local ADDON, BT = ...

-- ============================================================================
--  Comms: all addon-to-addon traffic goes through here.
--
--  Wire format:  KIND ^ GUILDKEY ^ field ^ field ...
--
--  Channels(): the list of places a broadcast is sent to. Today it is only
--  the guild channel. For the future multi-guild link (Alts guild, Latino
--  guild, sister guilds...) add a shared hidden chat channel here and every
--  module will start talking across guilds without further changes.
-- ============================================================================
local Comms = {}
BT.Comms = Comms

local PREFIX = BT.Config.addonPrefix
local SEP = "^"
local handlers = {}
local queue = {}
local ticker

function Comms.On(kind, fn) handlers[kind] = fn end

function Comms.Init()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
  elseif RegisterAddonMessagePrefix then
    RegisterAddonMessagePrefix(PREFIX)
  end
end

function Comms.Channels()
  -- FUTURE: also return { dist = "CHANNEL", target = <shared channel number> }
  return { { dist = "GUILD" } }
end

local function rawSend(dist, target, msg)
  local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
  if not send then return end
  pcall(send, PREFIX, msg, dist, target)
end

local function pump()
  local n = 0
  while #queue > 0 and n < 2 do
    local item = table.remove(queue, 1)
    rawSend(item.dist, item.target, item.msg)
    n = n + 1
  end
  if #queue == 0 and ticker then
    ticker:Cancel()
    ticker = nil
  end
end

local function enqueue(dist, target, msg)
  if #msg > 250 then msg = msg:sub(1, 250) end
  queue[#queue + 1] = { dist = dist, target = target, msg = msg }
  if not ticker then
    ticker = C_Timer.NewTicker(0.25, pump)
  end
end

local function build(kind, ...)
  local cfg = BT.MyGuildCfg()
  local parts = { kind, cfg and cfg.key or "-" }
  local n = select("#", ...)
  for i = 1, n do
    local v = select(i, ...)
    if v == nil then v = "" end
    v = tostring(v):gsub("%" .. SEP, " ")
    parts[#parts + 1] = v
  end
  return table.concat(parts, SEP)
end

function Comms.Broadcast(kind, ...)
  if not BT.InGuild() then return end
  local msg = build(kind, ...)
  for _, ch in ipairs(Comms.Channels()) do
    enqueue(ch.dist, ch.target, msg)
  end
end

function Comms.Whisper(target, kind, ...)
  if not target then return end
  enqueue("WHISPER", target, build(kind, ...))
end

-- ---------------------------------------------------------------------------
--  BBG Community channel (hidden custom channel shared by allied guilds)
--  Wire format:  KIND ^ GUILDKEY ^ GUILDNAME ^ field ...
-- ---------------------------------------------------------------------------
-- Only these kinds are accepted from the channel; everything else is guild-only.
-- registry packets: accepted from anyone (Registry.lua checks who may write)
local REGISTRY_KINDS = { RV = true, RE = true, RA = true }

-- addon messages accepted by whisper (one-to-one answers); everything else
-- must come on the guild channel or the community channel
local WHISPER_KINDS = {
  Q = true, G = true,          -- gear request / answer
  P = true, N = true,          -- professions / note sent to whoever asked (PS)
  X = true, Y = true,          -- recipe materials request / answer
  JA = true,                   -- "your join request was received"
}

local COMMUNITY_KINDS = {
  CH = true, GC = true, AC = true, JR = true, AQ = true, AR = true,   -- hello, chat, announcement, join request, roster
  CM = true,                                               -- "may my guild join?"
  RV = true, RE = true, RA = true,                         -- community registry (Registry.lua)
  B1 = true, B2 = true, B3 = true, B4 = true, B5 = true, BN = true, BK = true, BQ = true,   -- bounties
}

function Comms.CommunityId()
  local cc = BT.Config.community
  if not cc or not GetChannelName then return nil end
  local id = GetChannelName(cc.channel)
  if type(id) == "number" and id > 0 then return id end
  return nil
end

function Comms.Community(kind, ...)
  if not BT.InGuild() or not BT.db then return end
  local id = Comms.CommunityId()
  if not id then return end
  local g = (BT.GuildName() or ""):gsub("%" .. SEP, " ")
  local msg = build(kind, ...)
  local k, rest = msg:match("^([^%^]*%^[^%^]*)(.*)$")
  enqueue("CHANNEL", id, k .. SEP .. g .. rest)
end

-- ---------------------------------------------------------------------------
--  Receiving
-- ---------------------------------------------------------------------------
BT.On("CHAT_MSG_ADDON", function(_, prefix, text, dist, sender)
  if prefix ~= PREFIX or type(text) ~= "string" then return end
  if issecretvalue and (issecretvalue(text) or issecretvalue(sender)) then return end
  local who = BT.Short(sender)
  if BT.IsMe(who) then return end
  local kind, gk, rest = text:match("^([^%^]*)%^([^%^]*)%^?(.*)$")
  if not kind or kind == "" then return end
  local fn = handlers[kind]
  if not fn then return end
  Comms.fromGuild, Comms.fromOwn = nil, true
  if dist == "CHANNEL" then
    -- The community channel is open to anyone who knows its name (it ships in
    -- the addon): every message on it is written by a stranger until proven
    -- otherwise. The game vouches for the SENDER'S NAME only; the guild name
    -- in the message is just what the sender wrote.
    -- non-members only send join requests (the community registry is for
    -- everybody: unguilded players need it too)
    if not BT.InGuild() and not REGISTRY_KINDS[kind] then return end
    if not COMMUNITY_KINDS[kind] then return end
    local gname
    gname, rest = rest:match("^([^%^]*)%^?(.*)$")
    if not gname then return end
    -- clean the claimed guild name once, here (no colors / icons / links)
    gname = BT.Clip(BT.Trim((gname:gsub("|", ""))), 40)
    if gname == "" then return end
    local myGuild = BT.GuildName()
    local own = (myGuild ~= nil and gname:lower() == myGuild:lower())
    -- claiming MY guild is checked against my own guild roster (server data)
    if own and not BT.roster[who] then return end
    if not own and kind ~= "CH" and kind ~= "JR" and kind ~= "CM"
       and not REGISTRY_KINDS[kind] and not (BT.Network and BT.Network.IsAlly(gname)) then return end
    Comms.fromGuild, Comms.fromOwn = gname, own
  elseif dist == "WHISPER" then
    -- whispers can come from anybody: only the few kinds that are real
    -- one-to-one answers are accepted (each handler checks the rest)
    if not WHISPER_KINDS[kind] then return end
  elseif dist ~= "GUILD" then
    return
  end
  local fields = {}
  if rest ~= "" then
    local pos = 1
    while true do
      local s = rest:find(SEP, pos, true)
      if not s then
        fields[#fields + 1] = rest:sub(pos)
        break
      end
      fields[#fields + 1] = rest:sub(pos, s - 1)
      pos = s + 1
    end
  end
  local ok, err = pcall(fn, who, dist, gk, unpack(fields))
  Comms.fromGuild, Comms.fromOwn = nil, true
  if not ok then BT.Err("comm " .. kind, err) end
end)

-- ---------------------------------------------------------------------------
--  Hello / version
-- ---------------------------------------------------------------------------
local function versionNewer(a, b)
  local function parts(v)
    local t = {}
    for n in tostring(v):gmatch("%d+") do t[#t + 1] = tonumber(n) end
    return t
  end
  local pa, pb = parts(a), parts(b)
  for i = 1, math.max(#pa, #pb) do
    local x, y = pa[i] or 0, pb[i] or 0
    if x ~= y then return x > y end
  end
  return false
end

local warned = false
Comms.On("H", function(sender, dist, gk, version)
  BT.db.versions[sender] = version
  if not warned and version and versionNewer(version, BT.Config.version) then
    warned = true
    BT.Print(BT.Lf("update_available", version))
  end
end)

BT.On("PLAYER_LOGIN", function()
  BT.After(12, function()
    Comms.Broadcast("H", BT.Config.version)
  end)
end)

-- Same as Community() but also works for players without a guild (join requests).
function Comms.CommunityAny(kind, ...)
  local id = Comms.CommunityId()
  if not id then return false end
  local g = ((BT.GuildName() or "-"):gsub("%" .. SEP, " "))
  local msg = build(kind, ...)
  local k, rest = msg:match("^([^%^]*%^[^%^]*)(.*)$")
  enqueue("CHANNEL", id, k .. SEP .. g .. rest)
  return true
end

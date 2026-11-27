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
--  Receiving
-- ---------------------------------------------------------------------------
BT.On("CHAT_MSG_ADDON", function(_, prefix, text, dist, sender)
  if prefix ~= PREFIX or type(text) ~= "string" then return end
  if issecretvalue and (issecretvalue(text) or issecretvalue(sender)) then return end
  local who = BT.Short(sender)
  if who == BT.me then return end
  local kind, gk, rest = text:match("^([^%^]*)%^([^%^]*)%^?(.*)$")
  if not kind or not BT.Config.guilds[gk] then return end
  local fn = handlers[kind]
  if not fn then return end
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

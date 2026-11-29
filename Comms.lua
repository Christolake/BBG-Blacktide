local ADDON, BT = ...

-- ============================================================================
--  Comms: all addon-to-addon traffic goes through here.
--
--  Wire format:  KIND ^ GUILDKEY ^ field ^ field ...
--  On the two hidden channels the sender's guild name follows GUILDKEY.
--
--  Trust (see AGENTS.md, "Trust model"):
--    GUILD    only guild members can send (the server enforces it).
--    WHISPER  anyone; the server gives the real sender. Only reply kinds.
--    community channel  private (officer-set password). The claimed guild is
--             checked by Network.Authenticate before any handler runs.
--    lobby    public. Join requests and invitations only; never trusted.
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
--  Hidden channels
-- ---------------------------------------------------------------------------
-- Kinds accepted from each channel; anything else is guild / whisper only.
local COMMUNITY_KINDS = {
  CH = true, GC = true, AC = true, AQ = true, AR = true,     -- hello, chat, announcement, roster
  B1 = true, B2 = true, B3 = true, B4 = true, B5 = true, BN = true, BK = true, BQ = true, BV = true,   -- bounties
}
local LOBBY_KINDS = {
  JR = true,                         -- join request (player -> guild)
  CM = true, CI = true, CJ = true,   -- "is my guild in?" / "you are invited" / "we accepted"
}
-- Kinds a whisper may carry (answers to something we asked, or officer data).
local WHISPER_KINDS = { Q = true, G = true, P = true, N = true, X = true, Y = true, JA = true, CK = true }

local function channelId(name)
  if not name or name == "" or not GetChannelName then return nil end
  local id = GetChannelName(name)
  if type(id) == "number" and id > 0 then return id end
  return nil
end

-- Private community channel (name set by officers, see Network.lua).
function Comms.CommunityId()
  return channelId(BT.Network and BT.Network.ChannelName())
end

-- Public lobby channel (name in Config).
function Comms.LobbyId()
  return channelId(BT.Config.community.lobby)
end

local function sendOn(id, kind, ...)
  local g = BT.SafeName(((BT.GuildName() or "-"):gsub("%" .. SEP, " ")))
  if g == "" then g = "-" end
  local msg = build(kind, ...)
  local k, rest = msg:match("^([^%^]*%^[^%^]*)(.*)$")
  enqueue("CHANNEL", id, k .. SEP .. g .. rest)
end

function Comms.Community(kind, ...)
  if not BT.InGuild() or not BT.db then return false end
  local id = Comms.CommunityId()
  if not id then return false end
  sendOn(id, kind, ...)
  return true
end

-- Works for players without a guild too (join requests).
function Comms.Lobby(kind, ...)
  if not BT.db then return false end
  local id = Comms.LobbyId()
  if not id then return false end
  sendOn(id, kind, ...)
  return true
end

-- Which of our channels a CHANNEL message came from. The client gives the
-- channel number (localID) and/or its name; both are checked.
local function channelKind(localID, chName)
  local cid, lid = Comms.CommunityId(), Comms.LobbyId()
  localID = tonumber(localID)
  if localID and localID > 0 then
    if cid and localID == cid then return "community" end
    if lid and localID == lid then return "lobby" end
  end
  if type(chName) == "string" and chName ~= "" then
    local n = chName:gsub("^%d+%.%s*", ""):lower()
    local cn = BT.Network and BT.Network.ChannelName()
    if cn and n == cn:lower() then return "community" end
    if n == BT.Config.community.lobby:lower() then return "lobby" end
  end
  return nil
end
Comms.ChannelKind = channelKind

-- ---------------------------------------------------------------------------
--  Rate limits (receiving side)
--  Allow(key, max, window): at most `max` hits per `window` seconds per key.
-- ---------------------------------------------------------------------------
local buckets, nBuckets = {}, 0
function Comms.Allow(key, max, window)
  local now = GetTime()
  local b = buckets[key]
  if not b or now - b.s >= window then
    if not b then
      nBuckets = nBuckets + 1
      if nBuckets > 3000 then buckets, nBuckets = {}, 1 end
    end
    b = { s = now, n = 0 }
    buckets[key] = b
  end
  b.n = b.n + 1
  return b.n <= max
end

local LIMITS = {
  lobby = { 10, 60 },        -- per sender
  community = { 300, 60 },   -- per sender (a board sync is a few messages per bounty)
  WHISPER = { 200, 60 },
}

-- ---------------------------------------------------------------------------
--  Receiving
--  Handlers get (sender, dist, gk, fields...). For channel messages:
--    Comms.fromChannel  "community" or "lobby"
--    Comms.fromGuild    the sender's guild (authenticated on the community
--                       channel, only a claim on the lobby)
--    Comms.fromOwn      true only when the sender is in my guild roster
-- ---------------------------------------------------------------------------
local function reset() Comms.fromGuild, Comms.fromOwn, Comms.fromChannel = nil, true, nil end
reset()

local function myRealm()
  local r = GetNormalizedRealmName and GetNormalizedRealmName()
  if (not r or r == "") and GetRealmName then r = (GetRealmName() or ""):gsub("[%s%-]", "") end
  return r
end

-- true when the name carries a realm that is not mine
local function foreignRealm(name)
  local realm = type(name) == "string" and name:match("%-([^%s%-]+)$")
  if not realm then return false end
  local mine = myRealm()
  if not mine or mine == "" then return true end   -- can't tell: treat as foreign
  return realm:lower() ~= mine:lower()
end

BT.On("CHAT_MSG_ADDON", function(_, prefix, text, dist, sender, target, zoneChannelID, localID, chName)
  if prefix ~= PREFIX or type(text) ~= "string" or type(sender) ~= "string" then return end
  if issecretvalue and (issecretvalue(text) or issecretvalue(sender)) then return end
  if not BT.db then return end
  local who = BT.Short(sender)
  if BT.IsMe(who) then return end
  -- A sender from another realm keeps the realm in the name, so "Bob-Other"
  -- can never pass as guildmate / officer "Bob" (the roster is keyed by the
  -- name without realm). GUILD messages always come from real guildmates.
  if dist ~= "GUILD" and foreignRealm(sender) then
    -- a guildmate on a connected realm is listed in the roster with the realm
    local mate = BT.rosterFull and BT.rosterFull[sender:lower()]
    who = mate or BT.SenderKey(sender)
  end
  local kind, gk, rest = text:match("^([^%^]*)%^([^%^]*)%^?(.*)$")
  if not kind or kind == "" then return end
  local fn = handlers[kind]
  if not fn then return end

  local gname, own, which = nil, true, nil
  if dist == "CHANNEL" then
    which = channelKind(localID, chName) or channelKind(nil, target)
    if which == "community" then
      if not COMMUNITY_KINDS[kind] or not BT.InGuild() then return end
    elseif which == "lobby" then
      if not LOBBY_KINDS[kind] then return end
      -- non-members only receive community invitations
      if not BT.InGuild() and kind ~= "CI" then return end
    else
      return
    end
    local lim = LIMITS[which]
    if not Comms.Allow(which .. ":" .. who, lim[1], lim[2]) then return end
    gname, rest = rest:match("^([^%^]*)%^?(.*)$")
    gname = BT.SafeName(gname)
    if gname == "" then return end
    if which == "community" then
      local ok, isOwn = BT.Network.Authenticate(who, gname)
      if not ok then return end
      own = isOwn
    else
      own = BT.SameGuild(gname, BT.GuildName()) and BT.roster[who] ~= nil
    end
  elseif dist == "WHISPER" then
    if not WHISPER_KINDS[kind] then return end
    if not Comms.Allow("w:" .. who, LIMITS.WHISPER[1], LIMITS.WHISPER[2]) then return end
  elseif dist ~= "GUILD" then
    return
  end

  local fields = {}
  if rest ~= "" then
    local pos = 1
    while #fields < 32 do
      local s = rest:find(SEP, pos, true)
      if not s then
        fields[#fields + 1] = rest:sub(pos)
        break
      end
      fields[#fields + 1] = rest:sub(pos, s - 1)
      pos = s + 1
    end
  end
  Comms.fromGuild, Comms.fromOwn, Comms.fromChannel = gname, own, which
  local ok, err = pcall(fn, who, dist, gk, unpack(fields))
  reset()
  if not ok then BT.Err("comm " .. kind, err) end
end)

-- ---------------------------------------------------------------------------
--  Hello / version (guild only)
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
  if dist ~= "GUILD" or not BT.roster[sender] then return end
  version = tostring(version or ""):match("^%d+%.%d+%.?%d*$")
  if not version then return end
  BT.db.versions[sender] = version
  -- the hint never repeats the version text or any link from the message
  if not warned and versionNewer(version, BT.Config.version) then
    warned = true
    BT.Print(BT.L.update_available)
  end
end)

BT.On("PLAYER_LOGIN", function()
  BT.After(12, function()
    Comms.Broadcast("H", BT.Config.version)
  end)
end)

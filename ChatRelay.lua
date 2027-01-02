local _, BT = ...
local R = {}
BT.ChatRelay = R

R.modes = { "off", "online", "hour", "six", "day", "forever" }
local duration = { off = 0, online = 0, hour = 3600, six = 21600, day = 86400, forever = math.huge }
local POLICY_TTL, ROSTER_FRESH = 7 * 86400, 90
local rosterGuild, rosterAt, officerAt
local lastAsk, lastReply = -math.huge, -math.huge
local replyPending = false
local bootstrapIdentity, bootstrapAt
local DEFAULT_REVISION = 1 -- lower priority than every explicitly selected policy

local function guild()
  if not BT.db or not BT.InGuild() or not BT.HasSisterGuild() then return end
  return BT.GuildName()
end

local function policy(knownGuild)
  local name = knownGuild or guild()
  local policies = BT.db and BT.db.companyChatRelay
  return name and policies and policies[BT.Identity(name)]
end

-- Relay administration is narrower than general officer authority.
-- Use the current game's guild and rank, never a claimed or signed remote rank.
local function canManageRank(name, rank)
  if type(name) ~= "string" or type(rank) ~= "number" or rank < 0 or rank ~= math.floor(rank) then return false end
  local key = name:lower()
  local ceiling = key == "blacktide" and 3 or key == "the tide rises" and 2 or nil
  return ceiling ~= nil and rank <= ceiling
end

function R.CanSet()
  if not guild() or not GetGuildInfo then return false end
  local name, _, rank = GetGuildInfo("player")
  if issecretvalue and (issecretvalue(name) or issecretvalue(rank)) then return false end
  return name == BT.GuildName() and canManageRank(name, rank)
end

function R.Mode()
  local p = policy()
  return p and p.mode
end

-- Optional trailing field. Older clients still read the original four fields.
R.options={"strict","fresh","silent"}
local function flags(p) return p and p.options or "000" end
function R.Option(key)
  for i,k in ipairs(R.options) do
    if key==k then return flags(policy()):sub(i,i)=="1" end
  end
  return false
end
local function publish(p)
  BT.Comms.Broadcast("RLP", BT.Identity(), p.revision, p.mode, p.issued, flags(p))
end

function R.SetMode(mode, confirmed)
  if not duration[mode] or not R.CanSet() or (mode == "forever" and confirmed ~= true) then return false end
  local now, old = BT.Now(), policy()
  if old and old.revision >= now + 15 then return false end
  local p = { mode = mode, revision = math.max(now, old and old.revision + 1 or now), issued = now,
    lastOfficer = now, options=flags(old) }
  BT.db.companyChatRelay = BT.db.companyChatRelay or {}
  BT.db.companyChatRelay[BT.Identity()] = p
  publish(p)
  return true
end

function R.Toggle(key)
  if not R.CanSet() then return false end
  local p=policy()
  if not p or BT.Now()-p.issued>=POLICY_TTL then return false end
  for i,k in ipairs(R.options) do
    if k==key then
      local now,s=BT.Now(),flags(p)
      if p.revision>=now+15 then return false end
      p.options=s:sub(1,i-1)..(R.Option(key) and "0" or "1")..s:sub(i+1)
      p.revision,p.issued=math.max(now,p.revision+1),now
      publish(p)
      return true
    end
  end
  return false
end

BT.Comms.On("RLP", function(sender, dist, _, identity, revision, mode, issued, options,...)
  if select("#",...)~=0 or (options~=nil and (type(options)~="string" or not options:match("^[01][01][01]$"))) then return end
  local name = guild()
  local member = BT.roster[sender]
  if not name or dist ~= "GUILD" or identity ~= BT.Identity(name) or rosterGuild ~= identity
    or not rosterAt or BT.Now() - rosterAt > ROSTER_FRESH or not member or not canManageRank(name, member.rankIndex) then return end
  revision, issued = tonumber(revision), tonumber(issued)
  local now = BT.Now()
  if not duration[mode] or not revision or not issued or revision ~= math.floor(revision) or issued ~= math.floor(issued)
    or issued < now - 90 or issued > now + 15 or revision <= 0 or revision > issued + 15 then return end
  local old = policy()
  if revision==DEFAULT_REVISION and options and options~="000" then return end
  if old and revision==old.revision and options and options~=flags(old) then return end
  if revision==DEFAULT_REVISION and mode~="day" then return end
  if old and (revision < old.revision or (old.revision~=DEFAULT_REVISION and issued < old.issued)
    or (revision == old.revision and (mode ~= old.mode or issued == old.issued))) then return end
  BT.db.companyChatRelay = BT.db.companyChatRelay or {}
  BT.db.companyChatRelay[identity] = { mode = mode, revision = revision, issued = issued, options=options or flags(old),
    lastOfficer = math.max(math.min(issued, now), officerAt or 0, old and old.lastOfficer or 0) }
end)

function R.Ask()
  local name = guild()
  local p = policy()
  if not name or (p and p.revision~=DEFAULT_REVISION and BT.Now()-p.issued<POLICY_TTL) or GetTime()-lastAsk<45 then return end
  lastAsk=GetTime()
  BT.Comms.Broadcast("RLQ",BT.Identity(name))
end

BT.Comms.On("RLQ",function(sender,dist,gk,identity,...)
  local name = guild()
  if not name or dist~="GUILD" or select("#",...)~=0 or identity~=BT.Identity(name)
    or rosterGuild~=identity or not rosterAt or BT.Now()-rosterAt>ROSTER_FRESH
    or not BT.roster[sender] or not R.CanSet() or not policy()
    or replyPending or GetTime()-lastReply<30 then return end
  replyPending=true
  BT.After(1+math.random()*3,function()
    replyPending=false
    if BT.Identity()~=identity or not R.CanSet() or not BT.roster[sender] or GetTime()-lastReply<30 then return end
    local p=policy()
    if not p or BT.Now()-p.issued>=POLICY_TTL then return end
    lastReply=GetTime()
    p.issued=BT.Now()
    publish(p)
  end)
end)

-- an officer of either guild online keeps the Company chat going (the other
-- guild's: its signed officers its fresh shared roster shows online)
local function sisterOfficer()
  local F = BT.Fleet
  local ok, list = pcall(function() return F and F.SisterOfficersOnline and F.SisterOfficersOnline() or {} end)
  return ok and type(list) == "table" and #list > 0
end
local function observeRoster()
  local name = guild()
  if not name then return end
  local identity, now = BT.Identity(name), BT.Now()
  if rosterGuild ~= identity then officerAt = nil end
  rosterGuild, rosterAt = identity, now
  for character, row in pairs(BT.roster) do
    if row.online and BT.IsOfficerName(character) then
      officerAt = now
      local p = policy()
      if p then p.lastOfficer = now end
      break
    end
  end
  if sisterOfficer() then
    officerAt = now
    local p = policy()
    if p then p.lastOfficer = now end
  end
end

local function officerOnline(name, now)
  if BT.RealOfficerSelf() then return true end
  if sisterOfficer() then return true end
  if rosterGuild ~= BT.Identity(name) or not rosterAt or now - rosterAt > ROSTER_FRESH then return false end
  for character, row in pairs(BT.roster) do
    if row.online and BT.IsOfficerName(character) then return true end
  end
  return false
end

-- Ask first, then bootstrap only from a real local officer. The low revision
-- cannot replace an explicit policy, including Off, held by another client.
function R.EnsureDefault()
  local name=guild()
  if not name or not R.CanSet() then return false end
  local identity=BT.Identity(name)
  if not identity then return false end
  if policy() then bootstrapIdentity,bootstrapAt=nil,nil;return false end
  if bootstrapIdentity~=identity then
    bootstrapIdentity,bootstrapAt=identity,GetTime()
    R.Ask()
    return false
  end
  if GetTime()-bootstrapAt<90 then return false end
  local now=BT.Now()
  local p={mode="day",revision=DEFAULT_REVISION,issued=now,lastOfficer=now}
  BT.db.companyChatRelay=BT.db.companyChatRelay or {}
  BT.db.companyChatRelay[identity]=p
  publish(p)
  bootstrapIdentity,bootstrapAt=nil,nil
  return true
end
function R.Diagnostics()
  local p=policy()
  local state,remaining=R.State()
  return "relay="..state.." | mode="..(p and p.mode or "none")
    .." | policy age="..(p and tostring(math.max(0,BT.Now()-p.issued)).."s" or "unknown")
    .." | remaining="..(remaining and tostring(math.floor(remaining)).."s" or "n/a")
    .." | default="..(p and p.revision==DEFAULT_REVISION and "yes" or "no")
end

function R.OfficerOnline()
  local name = guild()
  return name ~= nil and officerOnline(name, BT.Now())
end

function R.State()
  local name=guild()
  if not name then return "unavailable" end
  local p=policy(name)
  if not p then return "policy_wait" end
  local now = BT.Now()
  if not duration[p.mode] or now - p.issued >= POLICY_TTL then return "policy_wait" end
  if p.mode == "off" then return "off" end
  if not BT.Fleet.RelayStamp() then return "unavailable" end
  if p.mode == "forever" then return "forever" end
  if officerOnline(name, now) then return "active" end
  if p.mode ~= "online" and p.lastOfficer and p.lastOfficer > 0 and p.lastOfficer <= now then
    local remaining = duration[p.mode] - (now - p.lastOfficer)
    if remaining > 0 then return "active", remaining end
  end
  return "paused"
end

function R.Guard()
  local state = R.State()
  if state ~= "active" and state ~= "forever" then return end
  local identity, stamp, current = BT.Identity(), BT.Fleet.RelayStamp(), policy()
  if not stamp then return end
  return function()
    local mode = R.State()
    local p = policy()
    return (mode == "active" or mode == "forever") and BT.Identity() == identity
      and BT.Fleet.RelayStamp() == stamp and p.revision == current.revision
  end
end

BT.On("GUILD_ROSTER_UPDATE", observeRoster)
BT.On("PLAYER_GUILD_UPDATE", function()
  if rosterGuild ~= BT.Identity(guild()) then rosterGuild, rosterAt, officerAt = nil, nil, nil; lastAsk,lastReply=-math.huge,-math.huge end
  BT.RequestRoster()
end)

BT.On("PLAYER_LOGIN", function()
  if not C_Timer or not C_Timer.NewTicker then return end
  BT.After(20,function() R.Ask();R.EnsureDefault() end)
  C_Timer.NewTicker(45, function()
    if not guild() then return end
    BT.RequestRoster()
    R.Ask()
    R.EnsureDefault()
    local p = policy()
    if R.CanSet() and p and BT.Now() - p.issued >= 120 then
      p.issued = BT.Now()
      publish(p)
    end
  end)
end)

local ADDON, BT = ...

-- ============================================================================
--  Community Registry: the list of guilds that are part of the BBG Community,
--  replicated on every client that has the addon (members of any community
--  guild AND players without a guild) over the hidden community channel.
--
--  Data model (BlacktideDB.registry.entries, account-wide):
--    key = guild name in lower case
--    { name, status = "member" | "removed", t = server time, by = officer, via = their guild }
--  Every entry merges on its own: the newest t wins; on a tie "removed"
--  wins. So every client ends with the same list whatever order messages
--  arrive in. Guilds of Config.guilds are seeded with t = 0 (founding
--  members; any real change overrides them).
--
--  Version check: a digest "count.newest-t.checksum" (order independent).
--  Two clients with the same digest have the same list.
--
--  Wire (community channel, open to everyone, see Comms.lua):
--    RV  digest                   "this is my version"  (login, Community tab,
--                                 join window, after a change, every 10 min)
--    RE  idx total digest list    full list, in chunks: list = entry;entry...
--                                 entry = name~m|r~t~by~via
--    RA  entry                    live change by an officer (approve / remove)
--
--  Anti-entropy: whoever gets an RV with another digest waits 1-6 s (random)
--  and sends its full list, unless somebody with the same list already did
--  (so about one answer per version). After merging a list, a client whose
--  digest still differs (it had entries the sender lacked) sends its own
--  list back. Lists converge in one or two rounds.
--
--  Trust: approvals (RA) are only accepted from members of a community guild.
--  Like the rest of the addon, a modified client could still lie.
-- ============================================================================
local R = {}
BT.Registry = R

local DUMP_EVERY = 15      -- seconds between two full lists from the same client
local CHUNK = 170          -- bytes of entries per RE message

local function store()
  BT.db.registry = BT.db.registry or { entries = {} }
  return BT.db.registry.entries
end

local function key(n) return (tostring(n or "")):lower() end
local function sanitize(n)
  return BT.Clip(BT.Trim((tostring(n or ""):gsub("[|%^;~:]", ""))), 40)
end

-- ---------------------------------------------------------------------------
--  Seed + migration
-- ---------------------------------------------------------------------------
local function seed()
  local e = store()
  for _, cfg in pairs(BT.Config.guilds) do
    local k = key(cfg.displayName)
    if k ~= "" and not e[k] then
      e[k] = { name = cfg.displayName, status = "member", t = 0, by = "config", via = "" }
    end
  end
  -- 0.5.x: guilds seen saying hello were members; guilds that accepted an invite
  for g, s in pairs(BT.db.communitySeen or {}) do
    if s.member and not e[key(g)] then e[key(g)] = { name = g, status = "member", t = 1, by = "", via = "" } end
  end
  for g, d in pairs(BT.db.communityByGuild or {}) do
    if g ~= "-" and d.approved and not e[key(g)] then
      e[key(g)] = { name = g, status = "member", t = 1, by = "", via = "" }
    end
  end
end

-- ---------------------------------------------------------------------------
--  Queries
-- ---------------------------------------------------------------------------
function R.Get(name) return store()[key(name)] end

function R.IsMember(name)
  if not name or name == "" or not BT.db then return false end
  local x = store()[key(name)]
  if x then return x.status == "member" end
  return BT.GuildCfgByName(name) ~= nil      -- founding guild not seeded yet
end

-- Member guild names, sorted (founding guilds first).
function R.Members()
  local out = {}
  for _, x in pairs(store()) do
    if x.status == "member" then out[#out + 1] = x end
  end
  table.sort(out, function(a, b)
    if (a.t == 0) ~= (b.t == 0) then return a.t == 0 end
    return a.name:lower() < b.name:lower()
  end)
  local names = {}
  for i, x in ipairs(out) do names[i] = x.name end
  return names
end

function R.Digest()
  local n, maxT, sum = 0, 0, 0
  for k, x in pairs(store()) do
    n = n + 1
    local t = tonumber(x.t) or 0
    if t > maxT then maxT = t end
    local h = t % 1000003
    for i = 1, #k do h = (h * 31 + k:byte(i)) % 16777213 end
    if x.status == "member" then h = h + 7 end
    sum = (sum + h) % 16777213
  end
  return n .. "." .. maxT .. "." .. sum
end

-- ---------------------------------------------------------------------------
--  Merge
-- ---------------------------------------------------------------------------
local listeners = {}
function R.OnChange(fn) listeners[#listeners + 1] = fn end

local function fire(changed)
  for _, fn in ipairs(listeners) do
    local ok, err = pcall(fn, changed)
    if not ok then BT.Err("registry", err) end
  end
end

-- An entry must have been written by a member guild ("via"), live or relayed
-- inside a full list. Only founding / migrated entries (t <= 1) have no via.
-- own: the entry came from a verified guildmate of mine (or from myself)
local function attested(x, own)
  if (tonumber(x.t) or 0) <= 1 then return true end
  if not x.via or x.via == "" or not R.IsMember(x.via) then return false end
  local mine = BT.GuildName()
  if mine and x.via:lower() == mine:lower() then
    -- written in MY guild's name: it must reach me from a verified guildmate
    -- (never relayed by another guild) and its officer must be on my roster
    -- (server data), so nobody outside can approve guilds "as us"
    return own == true and x.by ~= nil and BT.roster[x.by] ~= nil
  end
  -- written by another guild: no client can verify that (the channel is
  -- open), so it is a choice: Settings > "Accept guilds approved by other guilds"
  return BT.db.trustOtherGuilds ~= false
end

-- true when the entry changed my list
local function merge(x, own)
  if not x or not x.name or x.name == "" then return false end
  if x.status ~= "member" and x.status ~= "removed" then return false end
  if not attested(x, own) then return false end
  local k = key(x.name)
  local cur = store()[k]
  if cur then
    local ct, xt = tonumber(cur.t) or 0, tonumber(x.t) or 0
    if ct > xt then return false end
    if ct == xt and (cur.status == x.status or cur.status == "removed") then return false end
  end
  store()[k] = x
  return true
end

local function pack(x)
  return table.concat({ sanitize(x.name), x.status == "removed" and "r" or "m", tonumber(x.t) or 0,
    sanitize(x.by), sanitize(x.via) }, "~")
end

local function unpack1(s)
  local name, st, t, by, via = (s or ""):match("^([^~]*)~([mr])~(%d+)~([^~]*)~?(.*)$")
  if not name or name == "" then return nil end
  return { name = sanitize(name), status = (st == "r") and "removed" or "member", t = tonumber(t) or 0,
           by = sanitize(by), via = sanitize(via) }
end

-- ---------------------------------------------------------------------------
--  Sending
-- ---------------------------------------------------------------------------
local lastDump, dumpSeen, dumpSeenOwn = 0, {}, {}   -- version -> when a list of it was sent (by anyone / by a guildmate)
local refused, answered = {}, {}   -- versions holding entries I refuse; versions I answered

function R.Announce()
  if not BT.db or not BT.Comms.CommunityId() then return end
  BT.Comms.CommunityAny("RV", R.Digest())
end

local dumpQueued = false
local function dump()
  local wait = DUMP_EVERY - (GetTime() - lastDump)
  if wait > 0 then
    -- sent one a moment ago: send again when allowed (never just drop it)
    if not dumpQueued then
      dumpQueued = true
      BT.After(wait + 0.1, function() dumpQueued = false; dump() end)
    end
    return
  end
  local items = {}
  for _, x in pairs(store()) do items[#items + 1] = pack(x) end
  if #items == 0 then return end
  lastDump = GetTime()
  table.sort(items)
  local chunks, cur, len = {}, {}, 0
  for _, s in ipairs(items) do
    if len + #s + 1 > CHUNK and #cur > 0 then chunks[#chunks + 1] = table.concat(cur, ";"); cur, len = {}, 0 end
    cur[#cur + 1] = s
    len = len + #s + 1
  end
  if #cur > 0 then chunks[#chunks + 1] = table.concat(cur, ";") end
  local d = R.Digest()
  dumpSeen[d] = GetTime()
  dumpSeenOwn[d] = GetTime()
  for i, c in ipairs(chunks) do BT.Comms.CommunityAny("RE", i, #chunks, d, c) end
end

-- send my list in a moment, unless somebody with the same list does it first
-- forOwn: a guildmate asked. Entries in our guild's name are only trusted
-- from guildmates, so a list sent by another guild must not silence us.
local function dumpSoon(theirDigest, forOwn)
  -- a version that holds entries I refuse: answer it once, then let it be
  if refused[theirDigest] and GetTime() - refused[theirDigest] < 600
     and answered[theirDigest] and GetTime() - answered[theirDigest] < 600 then return end
  local asked = GetTime()
  BT.After(1 + math.random() * 5, function()
    local mine = R.Digest()
    if mine == theirDigest then return end                  -- converged meanwhile
    local seen = forOwn and dumpSeenOwn or dumpSeen
    if (seen[mine] or 0) >= asked then return end            -- already answered
    answered[theirDigest] = GetTime()
    dump()
  end)
end

-- live change (officers): approve / remove a guild for the whole community
local function write(name, status)
  name = sanitize(name)
  if name == "" then return nil end
  -- only players of a member guild can change the community list
  if not R.IsMember(BT.GuildName()) then return nil end
  local cur = store()[key(name)]
  local t = BT.Now()
  if cur and (tonumber(cur.t) or 0) >= t then t = (tonumber(cur.t) or 0) + 1 end
  local x = { name = name, status = status, t = t, by = BT.me or "", via = BT.GuildName() or "" }
  if merge(x, true) then
    BT.Comms.CommunityAny("RA", pack(x))
    fire({ x })
  end
  return x
end

function R.Approve(name) return write(name, "member") end
function R.Remove(name) return write(name, "removed") end

-- ---------------------------------------------------------------------------
--  Receiving
-- ---------------------------------------------------------------------------
BT.Comms.On("RV", function(sender, dist, gk, digest)
  if dist ~= "CHANNEL" or type(digest) ~= "string" then return end
  if digest == R.Digest() then return end
  dumpSoon(digest, BT.Comms.fromOwn)
end)

local incoming = {}   -- sender -> { digest, got, total, changed }
BT.Comms.On("RE", function(sender, dist, gk, idx, total, digest, list)
  if dist ~= "CHANNEL" then return end
  idx, total = tonumber(idx) or 1, math.min(tonumber(total) or 1, 60)
  dumpSeen[digest or ""] = GetTime()
  if BT.Comms.fromOwn then dumpSeenOwn[digest or ""] = GetTime() end
  -- chunks may arrive in any order: collect them by number, merge when all are in
  local inc = incoming[sender]
  if not inc or inc.digest ~= digest or inc.total ~= total then
    inc = { digest = digest, total = total, parts = {}, got = 0, entries = {}, own = BT.Comms.fromOwn }
    incoming[sender] = inc
  end
  if inc.parts[idx] then return end
  inc.parts[idx] = true
  inc.got = inc.got + 1
  for s in (list or ""):gmatch("[^;]+") do
    local x = unpack1(s)
    if x then inc.entries[#inc.entries + 1] = x end
  end
  if inc.got >= inc.total then
    incoming[sender] = nil
    -- merge until nothing changes: an entry approved by a guild that comes
    -- later in the same list is accepted on the next pass
    local changed, progress = {}, true
    while progress do
      progress = false
      for i = #inc.entries, 1, -1 do
        local x = inc.entries[i]
        if attested(x, inc.own) then
          table.remove(inc.entries, i)
          if merge(x, inc.own) then changed[#changed + 1] = x; progress = true end
        end
      end
    end
    if #changed > 0 then fire(changed) end
    if #inc.entries > 0 then
      -- that list holds entries I refuse (not trusted): our lists can never
      -- match, so stop answering that version for a while (no endless ping-pong)
      refused[digest] = GetTime()
    end
    -- I had entries the sender lacked: send mine back (once)
    if R.Digest() ~= digest then dumpSoon(digest, inc.own) end
  end
end)

BT.Comms.On("RA", function(sender, dist, gk, packed)
  if dist ~= "CHANNEL" then return end
  -- only members of a community guild may approve / remove guilds
  if not (BT.Comms.fromGuild and R.IsMember(BT.Comms.fromGuild)) then return end
  local x = unpack1(packed)
  -- the entry must be written in the sender's own guild name
  if not x or (x.via or ""):lower() ~= BT.Comms.fromGuild:lower() then return end
  if merge(x, BT.Comms.fromOwn) then fire({ x }) end
end)

-- ---------------------------------------------------------------------------
--  Lifecycle
-- ---------------------------------------------------------------------------
BT.On("PLAYER_LOGIN", function()
  seed()
  -- the channel is joined ~8 s after login (Network.lua); say our version then
  BT.After(14, R.Announce)
  C_Timer.NewTicker(600, function() pcall(R.Announce) end)
end)

function R.Debug()
  BT.Print("Registry " .. R.Digest() .. " | members: " .. table.concat(R.Members(), ", "))
end

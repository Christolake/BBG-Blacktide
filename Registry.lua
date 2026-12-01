local ADDON, BT = ...

-- ============================================================================
--  Community Registry: the list of guilds that are part of the BBG Community.
--
--  Blacktide (Config.authority) rules it. The list is ONE document:
--      version (server time) + guild names + Blacktide's signature
--  Every addon user (members of any guild AND players without a guild) keeps
--  the newest valid document and passes it on. A document is accepted only if
--  its signature checks out with Blacktide's public key (Security.lua) and its
--  version is newer than the one we have. Nobody without Blacktide's private
--  key can make one, so the channel being open does not matter here.
--
--  Until Blacktide publishes its first signed list, the founding guilds of
--  Config.guilds are the community (version 0, local only, never sent).
--
--  Wire (community channel, open to everyone, see Comms.lua):
--    RV  version                    "this is the version I have"
--    RD  idx total version chunk    the signed document, in chunks:
--                                   chunk text = names joined by ";" .. "|" .. signature
-- ============================================================================
local R = {}
BT.Registry = R
local Sec = BT.Security

local CHUNK = 170
local PREFIX = "BBG-REGISTRY-1|"

local function cleanName(n) return Sec.CleanName(n, 40) end

-- the exact text that gets signed
local function canonical(version, names)
  return PREFIX .. tostring(version) .. "|" .. table.concat(names, ";")
end

local function founding()
  local names = {}
  for _, cfg in pairs(BT.Config.guilds) do names[#names + 1] = cfg.displayName end
  table.sort(names, function(a, b) return a:lower() < b:lower() end)
  return { version = 0, names = names }
end

-- a version may be at most this far ahead of the server clock (a leaked key
-- can't publish a list "from the far future" that nothing could replace)
local MAX_AHEAD = 86400

-- the oldest list this release accepts (Config.authority.minVersion)
local function minVersion()
  local a = BT.Config.authority
  return tonumber(a and a.minVersion) or 0
end

-- the saved list counts only if it still checks out with the CURRENT key ring
-- (a key removed from Config.lua stops counting) and its version is sane.
-- Checked once per session per signature.
local checkedSig, checkedOk
local function doc()
  local d = BT.db and BT.db.registryDoc
  if type(d) == "table" and type(d.names) == "table" and d.sig then
    if checkedSig ~= d.sig then
      checkedSig = d.sig
      checkedOk = type(d.version) == "number" and d.version <= BT.Now() + MAX_AHEAD
        and Sec.VerifyAuthority(canonical(d.version, d.names), d.sig) or false
    end
    if checkedOk and d.version >= minVersion() then return d end     -- (and not older than this release allows)
  end
  return founding()
end

-- ---------------------------------------------------------------------------
--  Queries
-- ---------------------------------------------------------------------------
function R.Version() return doc().version or 0 end
function R.Digest() return tostring(R.Version()) end     -- (kept for /bt registry)
function R.IsSigned() return doc().sig ~= nil end

function R.IsMember(name)
  if not name or name == "" or not BT.db then return false end
  if Sec.IsAuthorityGuild(name) then return true end      -- the ruler is always in
  local l = name:lower()
  for _, n in ipairs(doc().names) do
    if n:lower() == l then return true end
  end
  return false
end

-- Member guild names, the authority guild first.
function R.Members()
  local out, auth = {}, Sec.AuthorityGuild()
  if auth then out[1] = auth end
  for _, n in ipairs(doc().names) do
    if not (auth and n:lower() == auth:lower()) then out[#out + 1] = n end
  end
  return out
end

local listeners = {}
function R.OnChange(fn) listeners[#listeners + 1] = fn end
local function fire(added)
  for _, fn in ipairs(listeners) do
    local ok, err = pcall(fn, added)
    if not ok then BT.Err("registry", err) end
  end
end

-- install a verified document; tells listeners which guilds are new
local function install(d)
  local before = {}
  for _, n in ipairs(doc().names) do before[n:lower()] = true end
  BT.db.registryDoc = d
  local added = {}
  for _, n in ipairs(d.names) do
    if not before[n:lower()] then added[#added + 1] = { name = n, status = "member", t = d.version } end
  end
  fire(added)
end

-- ---------------------------------------------------------------------------
--  Sending
-- ---------------------------------------------------------------------------
local lastDump, dumpSeen = 0, {}

function R.Announce()
  if not BT.db or not BT.Comms.LobbyId() then return end
  if Sec.Allow("registry", "announce", 10) then BT.Comms.CommunityAny("RV", R.Version()) end
end

local function dump()
  local d = doc()
  if not d.sig then return end                 -- the founding list is never sent
  if GetTime() - lastDump < 15 then return end
  lastDump = GetTime()
  dumpSeen[d.version] = GetTime()
  local text = table.concat(d.names, ";") .. "|" .. d.sig
  local chunks = {}
  for i = 1, #text, CHUNK do chunks[#chunks + 1] = text:sub(i, i + CHUNK - 1) end
  for i, c in ipairs(chunks) do BT.Comms.CommunityAny("RD", i, #chunks, d.version, c) end
end

-- send my document in a moment, unless somebody sends the same version first
local function dumpSoon()
  local asked = GetTime()
  BT.After(1 + math.random() * 5, function()
    if (dumpSeen[R.Version()] or 0) >= asked then return end
    dump()
  end)
end

-- ---------------------------------------------------------------------------
--  Changing the list (Blacktide leaders with the key only)
-- ---------------------------------------------------------------------------
local busy = false
local function publish(names, done)
  if not Sec.CanRule() then if done then done(false, "not_authority") end return end
  if busy then if done then done(false, "busy") end return end
  busy = true
  table.sort(names, function(a, b) return a:lower() < b:lower() end)
  local version = math.max(BT.Now(), R.Version() + 1)
  local text = canonical(version, names)
  Sec.SignAuthority(text, function(sig, err)
    busy = false
    if not sig or not Sec.VerifyAuthority(text, sig) then
      if done then done(false, err or "sign_failed") end
      return
    end
    install({ version = version, names = names, sig = sig })
    lastDump = 0
    dump()
    if done then done(true) end
  end)
end

function R.Approve(name, done)
  name = cleanName(name)
  if name == "" then if done then done(false) end return end
  local names = {}
  for _, n in ipairs(doc().names) do
    if n:lower() == name:lower() then if done then done(true) end return end
    names[#names + 1] = n
  end
  names[#names + 1] = name
  publish(names, done)
end

function R.Remove(name, done)
  name = cleanName(name)
  if Sec.IsAuthorityGuild(name) then if done then done(false) end return end
  if not Sec.CanRemoveGuild() then if done then done(false, "rank") end return end   -- ranks 0 / 1 only
  local names = {}
  for _, n in ipairs(doc().names) do
    if n:lower() ~= name:lower() then names[#names + 1] = n end
  end
  publish(names, done)
end

-- ---------------------------------------------------------------------------
--  Receiving
-- ---------------------------------------------------------------------------
BT.Comms.On("RV", function(sender, dist, gk, version)
  if dist ~= "CHANNEL" then return end
  version = tonumber(version) or 0
  local mine = R.Version()
  if version < mine and doc().sig then
    dumpSoon()                                   -- they are behind: send ours
  elseif version > mine then
    R.Announce()                                 -- we are behind: ask (throttled)
  end
end)

local incoming = {}   -- sender -> { version, total, parts, got }
BT.Comms.On("RD", function(sender, dist, gk, idx, total, version, chunk)
  if dist ~= "CHANNEL" then return end
  idx, total, version = tonumber(idx) or 1, math.min(tonumber(total) or 1, 30), tonumber(version) or 0
  if version <= R.Version() then
    dumpSeen[version] = GetTime()
    return
  end
  if version > BT.Now() + MAX_AHEAD or version < minVersion() then return end   -- (too new / older than this release allows)
  if not Sec.Allow("registry_rd", sender .. ":" .. idx .. ":" .. version, 2) then return end
  local inc = incoming[sender]
  if not inc or inc.version ~= version or inc.total ~= total then
    inc = { version = version, total = total, parts = {}, got = 0 }
    incoming[sender] = inc
    Sec.Cap(incoming, 20, "version")
  end
  if inc.parts[idx] or idx < 1 or idx > total then return end
  inc.parts[idx] = chunk or ""
  inc.got = inc.got + 1
  if inc.got < inc.total then return end
  incoming[sender] = nil
  local text = table.concat(inc.parts, "", 1, inc.total)
  local list, sig = text:match("^(.*)|(%x+)$")
  if not list then return end
  local names = {}
  for n in list:gmatch("[^;]+") do names[#names + 1] = n end
  -- the only thing that matters: Blacktide's signature (a few checks per
  -- sender per minute: each one costs CPU)
  if not Sec.Budget("registry_verify:" .. sender, 3, 60) then return end
  if not Sec.VerifyAuthority(canonical(version, names), sig) then return end
  for _, n in ipairs(names) do
    if cleanName(n) ~= n then return end        -- (signed lists only hold clean names)
  end
  install({ version = version, names = names, sig = sig })
  dumpSeen[version] = GetTime()
end)

-- ---------------------------------------------------------------------------
--  Lifecycle
-- ---------------------------------------------------------------------------
BT.On("PLAYER_LOGIN", function()
  BT.db.registry = nil                            -- 0.6 / 0.7 unsigned list: no longer trusted
  BT.After(14, R.Announce)
  C_Timer.NewTicker(600, function() pcall(R.Announce) end)
end)

function R.Debug()
  BT.Print(BT.Lf("registry_debug", R.Version(), R.IsSigned() and BT.L.yes or BT.L.no, table.concat(R.Members(), ", ")))
end

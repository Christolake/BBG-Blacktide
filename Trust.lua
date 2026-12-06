local ADDON, BT = ...
local T = {}
BT.Trust = T

-- BST v1: independent verification and roster authorization.
-- Transport only handles signed public documents; live signing is separate.
local DAY = 86400
local MAX_POLICY_AGE = 30 * DAY
local MAX_POLICY_BYTES, MAX_DELEGATES, MAX_PAYLOAD = 24000, 24, 4096
local MAX_RECORD_AGE = 7 * DAY
local EXPONENT = "010001"
local SCOPES = { ["officer-roster"] = true }
local memo

local function cfg() return BT.Config.trust or {} end
local function number(s)
  if type(s) ~= "string" or not s:match("^%d+$") or #s > 12 then return nil end
  local n = tonumber(s)
  if not n or string.format("%.0f", n) ~= s then return nil end
  return n
end
local function integer(n)
  return type(n) == "number" and n >= 0 and n < 1e12 and n == math.floor(n)
end
local function token(s, max)
  return type(s) == "string" and #s > 0 and #s <= max and s:match("^[a-z0-9][a-z0-9%-_]*$") ~= nil
end
local function subject(s)
  return type(s) == "string" and #s > 0 and #s <= 60
    and not s:find("[%c|]") and s == BT.Trim(s) and not s:find("  ",1,true)
end
local function modulus(s)
  return type(s) == "string" and #s == 512
    and s:match("^[89abcdef][0-9a-f]+[13579bdf]$") ~= nil
end
local function verify(message, sig, n)
  -- fixed-width, canonical representatives; never use an unconfigured key.
  return modulus(n) and type(sig) == "string" and #sig == 512
    and sig:match("^[0-9a-f]+$") ~= nil and sig < n
    and BT.Security.Verify(message, sig, n, EXPONENT) == true
end

-- A domain cannot be inferred from names alone or an incomplete game identity.
-- Artissanus, another faction/ruleset or a missing identity has no BST domain.
function T.Domain()
  if not BT.MyGuildCfg() or BT.CompanyOf(BT.GuildName()) ~= "blacktide" then return nil end
  local id = BT.Identity("Blacktide")
  if type(id) ~= "string" or not id:match("^[A-Z][A-Z]:RPPVP:Horde:blacktide$") then return nil end
  return id
end
local function linked(guildKey)
  if not token(guildKey, 40) then return false end
  local c = BT.Config.guilds[guildKey]
  return c ~= nil and c.key == guildKey and c.company == "blacktide"
    and BT.CompanyOf(c.displayName) == "blacktide"
end
local function pin(domain)
  local v = (cfg().policyMinVersion or {})[domain] or 0
  return integer(v) and v or nil
end

-- Strict canonical text, in sorted delegate-id order. A policy is a complete
-- snapshot: omission removes a delegation, rather than extending it.
local function parse(raw, domain)
  if type(raw) ~= "string" or #raw > MAX_POLICY_BYTES or raw:find("\r",1,true)
    or raw:sub(-1) == "\n" or raw:find("\n\n",1,true) then return nil end
  local first, tail = raw:match("^([^\n]+)\n?(.*)$")
  if not first then return nil end
  local actual, version, issued, expires = first:match("^BST1|([^|]+)|(%d+)|(%d+)|(%d+)$")
  version, issued, expires = number(version), number(issued), number(expires)
  if actual ~= domain or not version or version == 0 or not issued or not expires
    or expires <= issued or expires - issued > MAX_POLICY_AGE then return nil end
  -- A newline is required for nonempty tail, and prohibited otherwise.
  if raw ~= first .. (tail ~= "" and ("\n" .. tail) or "") then return nil end
  local doc = { version=version, issued=issued, expires=expires, delegates={} }
  local last, count = "", 0
  for line in tail:gmatch("[^\n]+") do
    local id, scope, guild, who, from, untilAt, n =
      line:match("^([^|]+)|([^|]+)|([^|]+)|([^|]+)|(%d+)|(%d+)|([^|]+)$")
    from, untilAt = number(from), number(untilAt)
    if not token(id, 40) or id <= last or not SCOPES[scope] or not token(guild,40)
      or not subject(who) or not from or not untilAt or from < issued
      or untilAt > expires or untilAt <= from or not modulus(n) then return nil end
    count = count + 1
    if count > MAX_DELEGATES then return nil end
    last = id
    doc.delegates[id] = { scope=scope, guild=guild, subject=who, issued=from, expires=untilAt, n=n }
  end
  return doc
end

local function root(rootId)
  if not token(rootId,40) then return nil end
  local n = (cfg().rootKeys or {})[rootId]
  return modulus(n) and n or nil
end
local function validated(raw, sig, rootId, domain)
  local n = root(rootId)
  local floor = pin(domain)
  if not n or not floor then return nil end
  local doc = parse(raw,domain)
  if not doc or doc.version < floor or doc.issued > BT.Now() + 300 then return nil end
  if not verify(raw,sig,n) then return nil end
  return doc
end
local function stored(domain)
  local policies = BT.db and BT.db.bstPolicies
  return type(policies) == "table" and policies[domain] or nil
end
local function current(domain)
  local old = stored(domain)
  if type(old) ~= "table" then return nil end
  local n = root(old.root)
  if not n then return nil end
  -- Cache only verification of identical immutable text; re-evaluate time and
  -- the configured root/floor every time. Do not expose the cached table.
  if memo and memo.domain == domain and memo.raw == old.raw and memo.sig == old.sig
    and memo.root == old.root and memo.n == n then
    local floor = pin(domain)
    if floor and memo.doc.version >= floor then
      -- Membership can change between builds; the raw policy is parsed anew
      -- after reload. Current linked eligibility is also checked on use.
      return memo.doc
    end
    return nil
  end
  local doc = validated(old.raw,old.sig,old.root,domain)
  if doc then memo = {domain=domain,raw=old.raw,sig=old.sig,root=old.root,n=n,doc=doc} end
  return doc
end

function T.InstallPolicy(raw, sig, rootId)
  local domain = T.Domain()
  if cfg().enabled ~= true or not domain or not BT.db then return false,"inactive" end
  local doc = validated(raw,sig,rootId,domain)
  if not doc then return false,"invalid_policy" end
  for _,d in pairs(doc.delegates) do
    if not linked(d.guild) then return false,"unknown_guild" end
    for _,n in pairs(cfg().rootKeys or {}) do
      if d.n == n then return false,"root_as_delegate" end
    end
  end
  local old = current(domain)
  if old then
    if doc.version < old.version then return false,"older_policy" end
    if doc.version == old.version then
      if stored(domain).raw ~= raw then return false,"conflicting_policy" end
      return true,"unchanged"
    end
  end
  -- Retain a valid expired policy as a revision barrier. Expiry NEVER extends
  -- an authorization. A compiled minimum protects fresh installs.
  if type(BT.db.bstPolicies) ~= "table" then BT.db.bstPolicies = {} end
  BT.db.bstPolicies[domain]={raw=raw,sig=sig,root=rootId}
  memo=nil
  return true
end

function T.Status()
  local domain = T.Domain()
  if cfg().enabled ~= true or not domain then return {active=false,reason="inactive"} end
  local doc = current(domain)
  if not doc then return {active=false,reason="missing_policy"} end
  local now=BT.Now()
  local active=now >= doc.issued and now < doc.expires
  return {active=active,reason=active and "active" or "not_current",version=doc.version,expires=doc.expires}
end

-- Verify authenticity and authorization of a delegated record. Application
-- modules must still validate payload schema, sequence/replay and provenance
-- before using one. This is not a network receiver or an action dispatcher.
local function checkRecord(record, sig, historical, cache)
  if type(record) ~= "table" or cfg().enabled ~= true then return false,"inactive" end
  local domain = T.Domain()
  local doc = domain and current(domain)
  local now = BT.Now()
  if not doc or now < doc.issued or (not historical and now >= doc.expires) then return false,"no_current_policy" end
  if not token(record.delegate,40) then return false,"scope" end
  local d = doc.delegates[record.delegate]
  if not d or record.domain ~= domain or record.policy ~= doc.version
    or record.scope ~= d.scope or record.guild ~= d.guild or record.subject ~= d.subject
    or not linked(d.guild) then return false,"scope" end
  for _,n in pairs(cfg().rootKeys or {}) do
    if d.n == n then return false,"scope" end
  end
  if not integer(record.issued) or not integer(record.expires) or not integer(record.sequence)
    or record.sequence == 0 or record.issued < d.issued or (not historical and record.issued > now)
    or (not historical and record.expires <= now) or record.expires > d.expires
    or record.expires <= record.issued or record.expires-record.issued > MAX_RECORD_AGE
    or type(record.payload) ~= "string" or #record.payload > MAX_PAYLOAD then return false,"freshness" end
  local signed = table.concat({"BST-RECORD-1",domain,string.format("%.0f",doc.version),record.delegate,
    d.scope,d.guild,d.subject,string.format("%.0f",record.issued),string.format("%.0f",record.expires),
    string.format("%.0f",record.sequence),BT.Security.SHA256(record.payload)}, "|")
  if cache and cache.signed == signed and cache.sig == sig and cache.n == d.n then return true end
  if not verify(signed,sig,d.n) then return false,"signature" end
  if cache then cache.signed,cache.sig,cache.n = signed,sig,d.n end
  return true
end

function T.VerifyDelegated(record, sig)
  return checkRecord(record,sig,false)
end

function T.Enabled() return cfg().enabled == true end

-- Roster documents are whole snapshots, with ranks and strictly sorted names.
-- No unsigned or expired roster is usable for authorization.
local function rosterPayload(record)
  if type(record) ~= "table" or record.scope ~= "officer-roster"
    or not linked(record.guild) or type(record.payload) ~= "string"
    or #record.payload > MAX_PAYLOAD then return nil end
  local max = BT.CompanyOfficerMaxRank(BT.Config.guilds[record.guild])
  if max == nil or not BT.Officers then return nil end
  local raw = record.payload
  if raw:sub(1,8) ~= "ROSTER1\n" or raw:sub(-1) == "\n"
    or raw:find("\n\n",1,true) then return nil end
  local names,last,masters = {}, "", 0
  for line in raw:sub(9):gmatch("[^\n]+") do
    local rank,name = line:match("^(%d)|(.+)$")
    rank = tonumber(rank)
    if not rank or rank > max or not subject(name) or BT.Officers.Full(name) ~= name
      or name:lower() <= last or #names >= 40 then return nil end
    last = name:lower()
    names[#names+1] = name
    if rank == 0 then masters = masters+1 end
  end
  if masters ~= 1 then return nil end
  return names
end

local rosterCache = {}
local function rosterStore(domain)
  local all = BT.db and BT.db.bstRosters
  local byDomain = type(all) == "table" and all[domain]
  return type(byDomain) == "table" and byDomain or nil
end
local function cachedRoster(domain,guild)
  if not rosterCache[domain] then rosterCache = {[domain]={}} end
  local c = rosterCache[domain]
  if not c[guild] then c[guild] = {} end
  return c[guild]
end

local function installRoster(record,sig,historical)
  if not T.Enabled() or not BT.db then return false,"inactive" end
  local domain = T.Domain()
  if not domain or not rosterPayload(record) then return false,"invalid_roster" end
  if type(record.issued) ~= "number" or record.issued > BT.Now() then return false,"freshness" end
  local ok,why = checkRecord(record,sig,historical)
  if not ok then return false,why end
  local byGuild = rosterStore(domain)
  local old = byGuild and byGuild[record.guild]
  -- Even an expired signed snapshot retains its high-water mark within a
  -- policy revision. Never allow a prior signed list to restore officers.
  if type(old) == "table" and type(old.record) == "table"
    and old.record.guild == record.guild and old.record.policy == record.policy
    and checkRecord(old.record,old.sig,true,cachedRoster(domain,record.guild)) then
    if record.sequence == old.record.sequence and sig == old.sig then
      return true,"unchanged"
    end
    if record.sequence <= old.record.sequence or record.issued < old.record.issued then
      return false,"older_roster"
    end
  end
  if type(BT.db.bstRosters) ~= "table" then BT.db.bstRosters = {} end
  if not byGuild then byGuild = {}; BT.db.bstRosters[domain] = byGuild end
  local saved = {}
  for _,field in ipairs({"domain","policy","delegate","scope","guild","subject","issued","expires","sequence","payload"}) do
    saved[field] = record[field]
  end
  byGuild[record.guild] = {record=saved,sig=sig}
  return true
end

function T.InstallOfficerRoster(record,sig) return installRoster(record,sig,false) end

function T.RosterNames(guild)
  if not T.Enabled() then return nil end
  local domain = T.Domain()
  local c = domain and BT.GuildCfgByName(guild)
  if not c or not linked(c.key) then return nil end
  local store = rosterStore(domain)
  local old = store and store[c.key]
  if type(old) ~= "table" or type(old.record) ~= "table" or old.record.guild ~= c.key then return nil end
  if not checkRecord(old.record,old.sig,false,cachedRoster(domain,c.key)) then return nil end
  return rosterPayload(old.record)
end

-- Public signed documents only. The transport never touches private keys.
-- Retain expired snapshots for synchronization of revision barriers, never
-- for granting permission. A newer policy invalidates earlier rosters.
local function verifiedSavedRoster(domain,guild)
  local store = rosterStore(domain)
  local x = store and store[guild]
  if type(x) ~= "table" or type(x.record) ~= "table" or x.record.guild ~= guild
    or not rosterPayload(x.record)
    or not checkRecord(x.record,x.sig,true,cachedRoster(domain,guild)) then return nil end
  return x
end

function T.SyncDocuments()
  local domain = T.Enabled() and T.Domain()
  local doc = domain and current(domain)
  local out = {}
  if not doc then return out end
  local old = stored(domain)
  out[1] = {kind="P",guild="-",policy=doc.version,sequence=0,
    raw=table.concat({"P",old.root,old.sig,old.raw},"\n")}
  for guild in pairs(BT.Config.guilds) do
    local x = verifiedSavedRoster(domain,guild)
    if x then
      local r = x.record
      local head = table.concat({r.domain,string.format("%.0f",r.policy),r.delegate,r.scope,r.guild,r.subject,
        string.format("%.0f",r.issued),string.format("%.0f",r.expires),string.format("%.0f",r.sequence),x.sig},"|")
      out[#out+1] = {kind="R",guild=guild,policy=r.policy,sequence=r.sequence,raw="R\n"..head.."\n"..r.payload}
    end
  end
  return out
end

function T.WantsDocument(kind,guild,policy,sequence)
  local domain = T.Enabled() and T.Domain()
  if not domain or not integer(policy) or policy == 0 or not integer(sequence) then return false end
  local doc = current(domain)
  if kind == "P" then
    local floor = pin(domain)
    return guild == "-" and sequence == 0 and floor ~= nil and policy >= floor
      and (not doc or policy > doc.version)
  end
  if kind ~= "R" or not linked(guild) or not doc or policy ~= doc.version or sequence == 0
    or BT.Now() < doc.issued or BT.Now() >= doc.expires then return false end
  local old = verifiedSavedRoster(domain,guild)
  return not old or sequence > old.record.sequence
end

function T.ImportDocument(raw,kind,guild,policy,sequence)
  if type(raw) ~= "string" or #raw > MAX_POLICY_BYTES+1024
    or not T.WantsDocument(kind,guild,policy,sequence) then return false end
  if kind == "P" then
    local rootId,sig,body = raw:match("^P\n([^\n]+)\n([^\n]+)\n(.+)$")
    local domain = T.Domain()
    local doc = body and parse(body,domain)
    if not doc or doc.version ~= policy then return false end
    return T.InstallPolicy(body,sig,rootId)
  elseif kind == "R" and #raw <= MAX_PAYLOAD+1024 then
    local head,payload = raw:match("^R\n([^\n]+)\n(.+)$")
    if not head then return false end
    local domain,p,d,scope,g,subject,issued,expires,seq,sig =
      head:match("^([^|]+)|(%d+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)|(%d+)|(%d+)|(%d+)|([^|]+)$")
    p,issued,expires,seq = number(p),number(issued),number(expires),number(seq)
    if g ~= guild or p ~= policy or seq ~= sequence or domain ~= T.Domain() then return false end
    return installRoster({domain=domain,policy=p,delegate=d,scope=scope,guild=g,subject=subject,
      issued=issued,expires=expires,sequence=seq,payload=payload},sig,true)
  end
  return false
end

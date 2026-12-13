local ADDON, BT = ...
local T = {}
BT.Trust = T

-- BST v1: independent verification and roster authorization.
-- Transport only handles signed public documents; live signing is separate.
local DAY = 86400
local MAX_POLICY_AGE = 365 * DAY
local MAX_POLICY_BYTES, MAX_DELEGATES, MAX_PAYLOAD = 24000, 24, 4096
local MAX_RECORD_AGE = 90 * DAY
local EXPONENT = "010001"
local SCOPES = { ["officer-roster"] = true }
local memo,recoveryMemo
local POLICY_STEP=1000000000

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
  local c=BT.MyGuildCfg()
  if not c or c.company~="blacktide" then return nil end
  local id = BT.Identity("Blacktide")
  if type(id) ~= "string" or not id:match("^[A-Z][A-Z]:RPPVP:Horde:blacktide$") then return nil end
  return id
end
local function linked(guildKey)
  if not token(guildKey, 40) then return false end
  local c = BT.Config.guilds[guildKey]
  return c ~= nil and c.key == guildKey and c.company == "blacktide"
    and c.displayName~=nil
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
  local actual,version,issued,expires,members,masterBT,masterTTR=first:match("^BST3|([^|]+)|(%d+)|(%d+)|(%d+)|([^|]+)|([^|]+)|([^|]+)$")
  local protected=actual~=nil
  if not actual then actual,version,issued,expires,members=first:match("^BST2|([^|]+)|(%d+)|(%d+)|(%d+)|([^|]+)$") end
  if not actual and not cfg().requireMembership then
    actual,version,issued,expires=first:match("^BST1|([^|]+)|(%d+)|(%d+)|(%d+)$")
  end
  version, issued, expires = number(version), number(issued), number(expires)
  if actual ~= domain or not version or version == 0 or not issued or not expires
    or expires <= issued or expires - issued > MAX_POLICY_AGE then return nil end
  -- A newline is required for nonempty tail, and prohibited otherwise.
  if raw ~= first .. (tail ~= "" and ("\n" .. tail) or "") then return nil end
  local doc={version=version,issued=issued,expires=expires,delegates={}}
  if members then
    doc.members={}
    local keys,last={}, ""
    for k in members:gmatch("[^,]+") do
      if not linked(k) or k<=last then return nil end
      keys[#keys+1]=k;doc.members[k]=true;last=k
    end
    if table.concat(keys,",")~=members or not doc.members.blacktide then return nil end
  end
  if protected then
    if members~="blacktide,tiderises" or not subject(masterBT) or not subject(masterTTR) or masterBT==masterTTR then return nil end
    doc.masters={blacktide=masterBT,tiderises=masterTTR}
  end
  local last, count, delegateKeys = "", 0, {}
  for line in tail:gmatch("[^\n]+") do
    local id, scope, guild, who, from, untilAt, n =
      line:match("^([^|]+)|([^|]+)|([^|]+)|([^|]+)|(%d+)|(%d+)|([^|]+)$")
    from, untilAt = number(from), number(untilAt)
    if not token(id, 40) or id=="root-roster" or id <= last or not SCOPES[scope] or not token(guild,40)
      or not subject(who) or not from or not untilAt or from < issued
      or untilAt > expires or untilAt <= from or not modulus(n)
      or (doc.members and not doc.members[guild]) then return nil end
    count = count + 1
    if count > MAX_DELEGATES or (cfg().requireMembership and delegateKeys[n]) then return nil end
    delegateKeys[n]=true
    last = id
    doc.delegates[id] = { scope=scope, guild=guild, subject=who, issued=from, expires=untilAt, n=n }
  end
  if doc.masters then
    for g,name in pairs(doc.masters) do
      local d=doc.delegates["gm-"..g]
      if not d or d.guild~=g or (g~="blacktide" and d.subject~=name) then return nil end
    end
    for id,d in pairs(doc.delegates) do
      local master=doc.masters[d.guild]
      local gm=doc.delegates["gm-"..d.guild]
      if not master or (id~="gm-"..d.guild and (id~="roster-"..d.guild or d.subject==master or d.subject==gm.subject)) then return nil end
    end
  end
  return doc
end

-- Recovery is a distinct, non-expiring trust epoch signed only by the
-- offline recovery authority. Each epoch has a disjoint policy version range.
local function recoveryStore(domain)
  local all=BT.db and BT.db.bstRecovery
  return type(all)=="table" and all[domain] or nil
end
local function parseRecovery(raw,domain)
  if type(raw)~="string" or #raw>700 then return nil end
  local actual,epoch,n=raw:match("^BST%-RECOVERY%-1|([^|]+)|(%d+)|([a-f0-9]+)$")
  epoch=number(epoch)
  if actual~=domain or not epoch or epoch<1 or epoch>999 or not modulus(n)
    or n==cfg().recoveryKey then return nil end
  for _,k in ipairs((BT.Config.authority or {}).keys or {}) do if n==k.n then return nil end end
  for _,k in pairs(cfg().rootKeys or {}) do if n==k then return nil end end
  return {epoch=epoch,n=n}
end
local function recovery(domain)
  local x=recoveryStore(domain)
  if type(x)~="table" then return nil end
  local key=cfg().recoveryKey
  if recoveryMemo and recoveryMemo.domain==domain and recoveryMemo.raw==x.raw and recoveryMemo.sig==x.sig and recoveryMemo.key==key then
    return recoveryMemo.doc
  end
  local d=parseRecovery(x.raw,domain)
  if d and verify(x.raw,x.sig,key) then
    recoveryMemo={domain=domain,raw=x.raw,sig=x.sig,key=key,doc=d}
    return d
  end
end
local function recoveryFloor(domain)
  local n=(cfg().recoveryMinEpoch or {})[domain] or 0
  return integer(n) and n<=999 and n or nil
end
local function epoch(domain)
  local old=recoveryStore(domain)
  local r=recovery(domain)
  if old~=nil and not r then return nil end -- corrupt recovery state must not restore old root
  local n=r and r.epoch or 0
  local floor=recoveryFloor(domain)
  return floor and n>=floor and n or nil
end
local function root(rootId,domain)
  if not token(rootId,40) then return nil end
  local e=epoch(domain)
  if e==nil then return nil end
  local r=recovery(domain)
  if r then return rootId=="gm" and r.n or nil end
  local n=(cfg().rootKeys or {})[rootId]
  return modulus(n) and n or nil
end
local function versionInEpoch(v,domain)
  local e=epoch(domain)
  return e~=nil and v>e*POLICY_STEP and v<(e+1)*POLICY_STEP
end
local function forbiddenDelegate(n,domain)
  if n==cfg().recoveryKey then return true end
  for _,k in pairs(cfg().rootKeys or {}) do if n==k then return true end end
  local r=recovery(domain)
  if r and r.n==n then return true end
  for _,k in ipairs((BT.Config.authority or {}).keys or {}) do if n==k.n then return true end end
  return false
end
function T.InstallRecovery(raw,sig)
  local domain=T.Enabled() and T.Domain()
  if not domain or not BT.db then return false,"inactive" end
  local d=parseRecovery(raw,domain)
  local floor=recoveryFloor(domain)
  if not d or not floor or d.epoch<floor or not verify(raw,sig,cfg().recoveryKey) then return false,"invalid_recovery" end
  local old=recovery(domain)
  if old and d.epoch<=old.epoch then
    if d.epoch==old.epoch and recoveryStore(domain).raw==raw then return true,"unchanged" end
    return false,"older_recovery"
  end
  if type(BT.db.bstRecovery)~="table" then BT.db.bstRecovery={} end
  BT.db.bstRecovery[domain]={raw=raw,sig=sig}
  memo,recoveryMemo=nil,nil
  -- Old signed records and channel generations cannot cross the epoch.
  return true
end

local function validated(raw, sig, rootId, domain)
  local n = root(rootId,domain)
  local floor = pin(domain)
  if not n or not floor then return nil end
  local doc = parse(raw,domain)
  if not doc or not versionInEpoch(doc.version,domain) or doc.version < floor or doc.issued > BT.Now() + 300 then return nil end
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
  local n = root(old.root,domain)
  if not n then return nil end
  -- Cache only verification of identical immutable text; re-evaluate time and
  -- the configured root/floor every time. Do not expose the cached table.
  if memo and memo.domain == domain and memo.raw == old.raw and memo.sig == old.sig
    and memo.root == old.root and memo.n == n then
    local floor = pin(domain)
    if floor and memo.doc.version >= floor and versionInEpoch(memo.doc.version,domain) then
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
    if forbiddenDelegate(d.n,domain) then return false,"root_as_delegate" end
  end
  local old = current(domain)
  if old then
    if old.masters and not doc.masters then return false,"unprotected_policy" end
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

local function admitted(doc,guild)
  return doc and linked(guild) and (not doc.members or doc.members[guild]==true)
end
function T.IsAdmitted(guild)
  local domain=T.Enabled() and T.Domain()
  local doc=domain and current(domain)
  local c=BT.GuildCfgByName(guild)
  return c~=nil and admitted(doc,c.key) and BT.Now()>=doc.issued and BT.Now()<doc.expires
end
function T.RequiresMembership() return cfg().requireMembership==true end
function T.Status()
  local domain = T.Domain()
  if cfg().enabled ~= true or not domain then return {active=false,reason="inactive"} end
  local doc = current(domain)
  if not doc then return {active=false,reason="missing_policy"} end
  local now=BT.Now()
  local member=BT.MyGuildCfg()
  local allowed=member and admitted(doc,member.key)
  local active=allowed and now >= doc.issued and now < doc.expires
  return {active=active,reason=active and "active" or (not allowed and "not_admitted" or "not_current"),version=doc.version,expires=doc.expires}
end

-- Raid accounting is a distinct document type, signed offline by the current
-- GM root only. Officer-roster and legacy shared keys cannot authorize it.
function T.RaidPointsContext()
  local status=T.Status()
  if not status.active then return nil end
  local domain=T.Domain()
  local generation=epoch(domain)
  if generation==nil or not root("gm",domain) then return nil end
  return domain,generation,root("gm",domain)
end

function T.VerifyRaidPoints(raw,sig)
  local domain,generation=T.RaidPointsContext()
  if not domain or type(raw)~="string" or #raw>131072
    or raw:sub(1,#("RAIDPOINTS1|"..domain.."|"..generation.."|"))~=
      "RAIDPOINTS1|"..domain.."|"..generation.."|" then return false end
  return verify(raw,sig,root("gm",domain))==true
end

-- Lorekeeper authorizations are independent of the administrative BST
-- delegate format, so older clients can still accept the current BST policy.
-- The GM signs a grant only; the editorial key cannot sign other BST records.
function T.VerifyLoreGrant(raw,sig,editorialKey,historical)
  local domain,generation=T.RaidPointsContext()
  if not domain or type(raw)~="string" or #raw>1024
    or raw:sub(1,#("LOREGRANT1|"..domain.."|"..generation.."|"))~=
      "LOREGRANT1|"..domain.."|"..generation.."|" then return false end
  if raw:match("|([^|]+)$")~=editorialKey then return false end
  if editorialKey~="-" and (not modulus(editorialKey) or (not historical and forbiddenDelegate(editorialKey,domain))) then return false end
  local doc=current(domain)
  if not historical and editorialKey~="-" and doc then
    for _,d in pairs(doc.delegates) do if d.n==editorialKey then return false end end
  end
  return verify(raw,sig,root("gm",domain))==true
end

-- Version 2 grants are GM-signed, policy-bound role assignments. They do not
-- change the delegate's existing BST scope or enable any other operation.
function T.VerifyLoreGrant2(raw,sig,policy,historical)
  local domain,generation,key=T.RaidPointsContext()
  if not domain or type(raw)~="string" or #raw>2048 then return false end
  local d,e,p=raw:match("^LOREGRANT2|([^|]+)|(%d+)|(%d+)|")
  if d~=domain or tonumber(e)~=generation or tonumber(p)~=policy then return false end
  if not historical and T.Status().version~=policy then return false end
  return verify(raw,sig,key)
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
  local d=doc.delegates[record.delegate]
  if record.delegate=="root-roster" then
    local old=stored(domain)
    local n=old and root(old.root,domain)
    if n then d={scope="officer-roster",guild=record.guild,subject="guild-master",issued=doc.issued,expires=doc.expires,n=n} end
  end
  if not d or record.domain ~= domain or record.policy ~= doc.version
    or record.scope ~= d.scope or record.guild ~= d.guild or record.subject ~= d.subject
    or not admitted(doc,d.guild) or not admitted(doc,BT.MyGuildCfg().key) then return false,"scope" end
  if record.delegate~="root-roster" and forbiddenDelegate(d.n,domain) then return false,"scope" end
  if not integer(record.issued) or not integer(record.expires) or not integer(record.sequence)
    or record.sequence == 0 or record.issued < d.issued or (not historical and record.issued > now)
    or (not historical and record.expires <= now) or record.expires > d.expires
    or record.expires <= record.issued or record.expires-record.issued > MAX_RECORD_AGE
    or type(record.payload) ~= "string" or #record.payload > MAX_PAYLOAD then return false,"freshness" end
  local header = table.concat({"BST-RECORD-1",domain,string.format("%.0f",doc.version),record.delegate,
    d.scope,d.guild,d.subject,string.format("%.0f",record.issued),string.format("%.0f",record.expires),
    string.format("%.0f",record.sequence)}, "|")
  -- Exact immutable bytes, signature and current verification key. Never skip
  -- the authorization/freshness checks above, even on a cache hit.
  if cache and cache.header == header and cache.payload == record.payload and cache.sig == sig and cache.n == d.n then return true end
  local signed = header .. "|" .. BT.Security.SHA256(record.payload)
  if not verify(signed,sig,d.n) then return false,"signature" end
  if cache then
    cache.header,cache.payload,cache.sig,cache.n = header,record.payload,sig,d.n
    cache.parsed = nil
  end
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
  local domain=T.Domain()
  local doc=domain and current(domain)
  local protectedMaster=doc and doc.masters and doc.masters[record.guild]
  local signerPresent=record.delegate=="root-roster"
  local gmSigner=protectedMaster and doc.delegates["gm-"..record.guild]
  local gmPresent=not gmSigner
  for line in raw:sub(9):gmatch("[^\n]+") do
    local rank,name = line:match("^(%d)|(.+)$")
    rank = tonumber(rank)
    if not rank or rank > max or not subject(name) or BT.Officers.Full(name) ~= name
      or name:lower() <= last or #names >= 40 then return nil end
    last = name:lower()
    names[#names+1] = name
    if rank == 0 then
      if protectedMaster and name~=protectedMaster then return nil end
      masters = masters+1
    end
    if gmSigner and name==gmSigner.subject then
      if rank~=0 and not (record.guild=="blacktide" and rank==1) then return nil end
      gmPresent=true
    end
    if name==record.subject then signerPresent=true end
  end
  if masters ~= 1 or not gmPresent or (protectedMaster and not signerPresent) then return nil end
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
  rosterCache[domain] = nil
  return true
end

function T.InstallOfficerRoster(record,sig) return installRoster(record,sig,false) end

local function rosterView(guild)
  if not T.Enabled() then return nil end
  local domain = T.Domain()
  local c = domain and BT.GuildCfgByName(guild)
  if not c or not linked(c.key) then return nil end
  local store = rosterStore(domain)
  local old = store and store[c.key]
  if type(old) ~= "table" or type(old.record) ~= "table" or old.record.guild ~= c.key then return nil end
  local cache = cachedRoster(domain,c.key)
  if not checkRecord(old.record,old.sig,false,cache) then return nil end
  local doc = current(domain)
  local max = BT.CompanyOfficerMaxRank(BT.Config.guilds[c.key])
  local realm = BT.Officers and BT.Officers.CanonicalRealm and BT.Officers.CanonicalRealm()
  local parsed = cache.parsed
  if parsed and parsed.doc == doc and parsed.max == max and parsed.realm == realm
    and parsed.normalizer == BT.Officers.Full then return parsed end
  local names = rosterPayload(old.record)
  if not names then return nil end
  local index = {}
  for _,name in ipairs(names) do index[name:lower()] = true end
  parsed = {doc=doc,max=max,realm=realm,normalizer=BT.Officers.Full,names=names,index=index}
  cache.parsed = parsed
  return parsed
end

function T.RosterNames(guild)
  local p = rosterView(guild)
  if not p then return nil end
  local out = {}
  for i,name in ipairs(p.names) do out[i] = name end
  return out
end

-- Caller passes an already canonical lower-case name. Do not expose mutable
-- cached names or the membership index.
function T.RosterContains(guild, canonicalKey)
  local p = rosterView(guild)
  return p ~= nil and p.index[canonicalKey] == true
end

-- Resolve a grant's role against the CURRENT authenticated primary roster and
-- policy. A grant cannot turn a sister-guild or rank-3 delegate into an editor.
function T.LoreApproverKey(role,id,policy)
  local domain,generation,gm=T.RaidPointsContext()
  if not domain or T.Status().version~=policy then return nil end
  if role=="gm" and id=="root" then return gm end
  if role~="rank1" and role~="historian" then return nil end
  local doc=current(domain)
  local d=doc and doc.delegates[id]
  local now=BT.Now()
  if not d or d.guild~="blacktide" or d.scope~="officer-roster" or d.issued>now or d.expires<=now or forbiddenDelegate(d.n,domain) then return nil end
  local store=rosterStore(domain)
  local old=store and store.blacktide
  if type(old)~="table" or type(old.record)~="table" or old.record.guild~="blacktide" or not rosterPayload(old.record)
    or not checkRecord(old.record,old.sig,false,cachedRoster(domain,"blacktide")) then return nil end
  for line in old.record.payload:sub(9):gmatch("[^\n]+") do
    local rank,name=line:match("^(%d)|(.+)$")
    if name==d.subject and tonumber(rank)==(role=="rank1" and 1 or 2) then return d.n,d.subject end
  end
end

function T.LoreGMName()
  local domain=T.Domain()
  local store=domain and rosterStore(domain)
  local old=store and store.blacktide
  if not T.Status().active or not old or not old.record or old.record.guild~="blacktide" or not rosterPayload(old.record)
    or not checkRecord(old.record,old.sig,false,cachedRoster(domain,"blacktide")) then return nil end
  return old.record.payload:match("\n0|([^\n]+)")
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
  local out={}
  local rec=domain and recovery(domain)
  if rec then
    local x=recoveryStore(domain)
    out[#out+1]={kind="K",guild="-",policy=rec.epoch,sequence=0,raw="K\n"..x.sig.."\n"..x.raw}
  end
  if not doc then return out end
  local old=stored(domain)
  out[#out+1]= {kind="P",guild="-",policy=doc.version,sequence=0,
    raw=table.concat({"P",old.root,old.sig,old.raw},"\n")}
  local guilds={}
  for guild in pairs(BT.Config.guilds) do guilds[#guilds+1]=guild end
  local own=BT.MyGuildCfg()
  table.sort(guilds,function(a,b)
    if own and (a==own.key or b==own.key) then return a==own.key and b~=own.key end
    return a<b
  end)
  for _,guild in ipairs(guilds) do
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
  local doc=current(domain)
  if kind=="K" then
    local old=recovery(domain)
    return modulus(cfg().recoveryKey) and guild=="-" and sequence==0 and policy<=999
      and recoveryFloor(domain)~=nil and policy>=recoveryFloor(domain)
      and (not old or policy>old.epoch)
  end
  if kind=="P" then
    local floor = pin(domain)
    return guild == "-" and sequence == 0 and floor ~= nil and policy >= floor
      and versionInEpoch(policy,domain) and (not doc or policy > doc.version)
  end
  if kind ~= "R" or not admitted(doc,guild) or not admitted(doc,BT.MyGuildCfg().key) or not doc or policy ~= doc.version or sequence == 0
    or BT.Now() < doc.issued or BT.Now() >= doc.expires then return false end
  local old = verifiedSavedRoster(domain,guild)
  return not old or sequence > old.record.sequence
end

function T.ImportDocument(raw,kind,guild,policy,sequence)
  if type(raw) ~= "string" or #raw > MAX_POLICY_BYTES+1024
    or not T.WantsDocument(kind,guild,policy,sequence) then return false end
  if kind=="K" then
    local sig,body=raw:match("^K\n([^\n]+)\n(.+)$")
    local d=body and parseRecovery(body,T.Domain())
    if not d or d.epoch~=policy then return false end
    return T.InstallRecovery(body,sig)
  elseif kind=="P" then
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

-- Local provisioning accepts exactly the same signed public envelopes as sync.
function T.ImportSigned(raw)
  if type(raw)~="string" or #raw>MAX_POLICY_BYTES+1024 then return false end
  if raw:sub(1,2)=="K\n" then
    local _,body=raw:match("^K\n([^\n]+)\n(.+)$")
    local d=body and parseRecovery(body,T.Domain())
    if not d then return false,"invalid_envelope" end
    return T.ImportDocument(raw,"K","-",d.epoch,0)
  elseif raw:sub(1,2)=="P\n" then
    local _,_,body=raw:match("^P\n([^\n]+)\n([^\n]+)\n(.+)$")
    local d=body and parse(body,T.Domain())
    if not d then return false,"invalid_envelope" end
    return T.ImportDocument(raw,"P","-",d.version,0)
  elseif raw:sub(1,2)=="R\n" then
    local head=raw:match("^R\n([^\n]+)\n")
    if not head then return false end
    local _,p,_,_,g,_,_,_,seq=head:match("^([^|]+)|(%d+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)|(%d+)|(%d+)|(%d+)|([^|]+)$")
    return T.ImportDocument(raw,"R",g,number(p),number(seq))
  end
  return false
end

-- Local clipboard input only. Keep the network/signature verifier strict.
-- WoW edit boxes can escape pipes; a single-line hex envelope also survives
-- clients that change multiline clipboard text. Every decoded document still
-- goes through exactly the same signature and policy validation.
function T.ImportPasted(raw, allowRecovery)
  if type(raw)~="string" or #raw>(MAX_POLICY_BYTES+1024)*2+8 then return false,"clipboard_size" end
  raw=raw:gsub("^\239\187\191",""):gsub("\r\n","\n"):gsub("\r","\n"):gsub("\n+$","")
  if raw:sub(1,8)=="BSTHEX1:" then
    local hex=raw:sub(9)
    if #hex==0 or #hex%2~=0 or hex:find("[^0-9a-fA-F]") then return false,"clipboard_encoding" end
    raw=hex:gsub("..",function(pair)return string.char(tonumber(pair,16))end)
  end
  local kind=raw:sub(1,2)
  if kind~="P\n" and kind~="R\n" and not (allowRecovery and kind=="K\n") then return false,"clipboard_type" end
  local ok,reason=T.ImportSigned(raw)
  if not ok and raw:find("||",1,true) then
    raw=raw:gsub("||","|")
    ok,reason=T.ImportSigned(raw)
  end
  return ok,reason
end

-- The roster can be prepared by a real Company officer before activation.
-- It is only unsigned input for offline approval; no policy is installed.
function T.ExportOwnRoster()
  if not T.Domain() or not BT.RealOfficerSelf() or BT.rosterGuild~=BT.GuildName() then return nil end
  local cap=BT.CompanyOfficerMaxRank(BT.MyGuildCfg())
  if cap==nil then return nil end
  local names,seen,masters,count={}, {}, 0,0
  for n,m in pairs(BT.roster or {}) do
    count=count+1
    local rank=m.rankIndex
    if type(rank)~="number" or rank<0 or rank~=math.floor(rank) then return nil end
    if rank<=cap then
      local name=BT.Officers.Full(n)
      if not name or seen[name:lower()] then return nil end
      seen[name:lower()]=true
      names[#names+1]={name=name,rank=rank}
      if rank==0 then masters=masters+1 end
    end
  end
  if count~=BT.rosterCount or masters~=1 or #names>40 then return nil end
  table.sort(names,function(a,b) return a.name:lower()<b.name:lower() end)
  local rows={"ROSTER1"}
  for _,v in ipairs(names) do rows[#rows+1]=tostring(v.rank).."|"..v.name end
  return table.concat(rows,"\n")
end

-- Delegated signing is separate from GM/Backup and never keeps a private
-- exponent in SavedVariables or in a session key. Only real local officers
-- explicitly named by the current GM-signed delegation can use this UI.
local function ownDelegate()
  local domain=T.Enabled() and T.Domain()
  local doc=domain and current(domain)
  local c=domain and BT.MyGuildCfg()
  if not doc or not c or not T.Status().active or not BT.RealOfficerSelf() then return end
  local me=BT.Officers.Full(BT.me)
  if not me then return end
  local now=BT.Now()
  local id,chosen
  for key,d in pairs(doc.delegates) do
    if d.guild==c.key and d.scope=="officer-roster" and d.subject==me
      and d.issued<=now and now<d.expires and not forbiddenDelegate(d.n,domain) then
      if not id or key<id then id,chosen=key,d end
    end
  end
  if not chosen then return end
  return domain,doc,c,id,chosen
end
function T.LocalDelegation()
  local _,doc,c,id,d=ownDelegate()
  if d then return {id=id,guild=c.key,subject=d.subject,expires=d.expires,policy=doc.version} end
end
function T.LocalRosterChange()
  local domain=T.Enabled() and T.Domain()
  local c=domain and BT.MyGuildCfg()
  local payload=c and T.ExportOwnRoster()
  if not payload or not T.Status().active then return nil end
  local old=verifiedSavedRoster(domain,c.key)
  local now=BT.Now()
  if not old or old.record.expires<=now then return "missing",payload end
  if old.record.payload~=payload then
    local present={}
    for name in payload:gmatch("\n%d|([^\n]+)") do present[name]=true end
    for name in old.record.payload:gmatch("\n%d|([^\n]+)") do
      if not present[name] then return "revocation",payload end
    end
    return "changed",payload
  end
  local _,doc=ownDelegate()
  if old.record.expires-now<=15*DAY and (not doc or math.min(now+MAX_RECORD_AGE,doc.expires)>old.record.expires) then return "renewal",payload end
  return "current",payload
end
local signing=false
function T.SignOwnRoster(private,done)
  if type(done)~="function" then return false end
  local domain,doc,c,id,d=ownDelegate()
  if not d or signing then done(false,"unavailable");return false end
  local why,payload=T.LocalRosterChange()
  if not payload or why=="current" then done(false,"unchanged");return false end
  if type(private)~="string" or #private>1024 then done(false,"key");return false end
  private=private:gsub("%s",""):lower()
  if #private<1 or #private>512 or not private:match("^[0-9a-f]+$") then done(false,"key");return false end
  local now=BT.Now()
  local old=verifiedSavedRoster(domain,c.key)
  local seq=old and old.record.sequence+1 or 1
  if not integer(seq) or (old and old.record.issued>now) then done(false,"revision");return false end
  local record={domain=domain,policy=doc.version,delegate=id,scope=d.scope,guild=c.key,subject=d.subject,
    issued=now,expires=math.min(now+MAX_RECORD_AGE,d.expires,doc.expires),sequence=seq,payload=payload}
  local names=rosterPayload(record)
  local present=false
  for _,name in ipairs(names or {}) do if name==d.subject then present=true;break end end
  if not present then done(false,"roster");return false end
  local msg=table.concat({"BST-RECORD-1",domain,string.format("%.0f",record.policy),id,d.scope,c.key,d.subject,
    string.format("%.0f",record.issued),string.format("%.0f",record.expires),string.format("%.0f",seq),BT.Security.SHA256(payload)},"|")
  signing=true
  BT.Security.SignAsync(msg,private,d.n,function(sig)
    signing=false
    local dom,p,cc,key,deleg=ownDelegate()
    if not sig or not deleg or dom~=domain or p.version~=record.policy or cc.key~=record.guild
      or key~=id or deleg.n~=d.n or T.ExportOwnRoster()~=payload then done(false,"stale");return end
    local ok=installRoster(record,sig,false)
    if ok and BT.TrustSync then
      if BT.TrustSync.AnnounceSoon then BT.TrustSync.AnnounceSoon() else BT.TrustSync.Announce() end
    end
    done(ok,ok and "accepted" or "rejected")
  end)
  private=nil
  return true
end

-- Public status, no keys or document contents. Distinguish missing from
-- expired credentials and make the renewal deadline visible to leadership.
function T.RosterStatus(guild)
  local domain=T.Domain()
  local c=domain and BT.GuildCfgByName(guild)
  local store=domain and rosterStore(domain)
  local x=c and store and store[c.key]
  if not x or type(x.record)~="table" then return {active=false,reason="missing"} end
  local names=T.RosterNames(guild)
  return {active=names~=nil,reason=names and "active" or "invalid_or_expired",expires=x.record.expires}
end
-- internal reason code -> plain player text (unknown codes stay as they are)
local REASON_KEYS={
  active="reason_active",not_admitted="reason_not_admitted",
  not_current="reason_expired",invalid_or_expired="reason_expired",
  missing="reason_missing",missing_policy="reason_missing",inactive="reason_inactive",
  not_authority="reason_not_authority",bst_offline_signing="reason_bst_offline_signing",
  sign_failed="reason_sign_failed",empty="reason_empty",busy="reason_busy",
}
function T.ReasonText(code)
  local key=REASON_KEYS[code]
  return key and BT.L[key] or tostring(code)
end
local function validity(state)
  if type(state.expires)~="number" then return T.ReasonText(state.reason) end
  return T.ReasonText(state.reason).." | "..BT.Lf("bst_hours_left",math.max(0,math.floor((state.expires-BT.Now())/3600)))
end
function T.PrintStatus()
  local state=T.Status()
  BT.Print(BT.Lf("bst_status_line",T.Domain() or BT.L.bst_identity_unavailable,validity(state)))
  if not T.Enabled() or not T.Domain() then return end
  for _,c in pairs(BT.Config.guilds) do
    if c.company=="blacktide" and T.IsAdmitted(c.displayName) then
      BT.Print(BT.Lf("bst_status_line",c.displayName,validity(T.RosterStatus(c.displayName))))
    end
  end
end
local lastWarning
function T.CheckRenewal()
  if BT.TrustRenewal then return BT.TrustRenewal.Check() end
  if not T.Enabled() or not T.Domain() or not BT.RealOfficerSelf() then return end
  local state=T.Status()
  local warn=not state.active or state.expires-BT.Now()<72*3600
  if not warn then
    for _,c in pairs(BT.Config.guilds) do
      if c.company=="blacktide" and T.IsAdmitted(c.displayName) then
        local r=T.RosterStatus(c.displayName)
        if not r.active or r.expires-BT.Now()<48*3600 then warn=true;break end
      end
    end
  end
  if warn and (not lastWarning or BT.Now()-lastWarning>=86400) then
    lastWarning=BT.Now()
    BT.Print(BT.L.bst_renewal_warning or "Company approval expiring or invalid. Type /bt bst status.")
    T.PrintStatus()
  end
end

-- Public document importer. Never paste a private key into this window.
local importWindow,importButton,exportButton,importInfo
function T.OpenImport()
  if not T.Domain() then BT.Print(BT.L.bst_unavailable);return end
  if not T.Enabled() and not BT.RealOfficerSelf() then BT.Print(BT.L.bst_inactive);return end
  if not importWindow then
    local w=BT.UI.Window("BlacktideTrustImport",560,340,"bst_title")
    importWindow=w
    local content=w.content
    local info=BT.UI.Text(content,BT.Font("GameFontHighlight"))
    info:SetPoint("TOPLEFT",0,0);info:SetWidth(510);info:SetJustifyH("LEFT")
    importInfo=info
    local entry,viewport=BT.UI.ScrollEditBox(content,510,200)
    viewport:SetPoint("TOPLEFT",0,-36);entry:SetMaxLetters(50056)
    local button=CreateFrame("Button",nil,content,"UIPanelButtonTemplate")
    button:SetPoint("TOPLEFT",0,-245);button:SetSize(140,30);button:SetText(BT.L.bst_import)
    importButton=button
    button:SetScript("OnClick",function()
      if not T.Enabled() or not T.Domain() then return end
      local raw=entry:GetText()
      entry:SetText("");entry:ClearFocus()
      local ok=T.ImportPasted(raw,true)
      BT.Print(ok and BT.L.bst_accepted or BT.L.bst_rejected)
      if ok and BT.TrustSync then BT.TrustSync.Announce() end
    end)
    local capture=CreateFrame("Button",nil,content,"UIPanelButtonTemplate")
    capture:SetPoint("LEFT",button,"RIGHT",10,0);capture:SetSize(165,30);capture:SetText(BT.L.bst_export)
    exportButton=capture
    capture:SetScript("OnClick",function()
      local raw=T.ExportOwnRoster()
      if not raw then BT.Print(BT.L.bst_unavailable);return end
      entry:SetText(raw);entry:SetFocus();entry:HighlightText()
    end)
    w:HookScript("OnHide",function() entry:SetText("") end)
  end
  importButton:SetEnabled(T.Enabled())
  exportButton:SetEnabled(BT.RealOfficerSelf())
  importInfo:SetText((not T.Enabled() and BT.L.bst_inactive.." | " or "")..BT.L.bst_import_info)
  importWindow:Show()
end

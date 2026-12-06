local ADDON, BT = ...
local T, C, S = BT.Trust, BT.Comms, {}
BT.TrustSync = S

-- Request-driven transport for public, signed BST documents. Recovery uses
-- the restricted existing Company officer-discovery channel, never the lobby.
local CHUNK, MAX_BYTES = 120, 25024
local MAX_PARTS = math.ceil(MAX_BYTES*2/CHUNK)
local inbound, outbound = nil, {}
local offers, attempts = {}, {}
local lastAnnounce, verificationWindow, verifications = -1e9, -1e9, 0
local function active() return T.Enabled() and T.Domain() ~= nil and BT.db ~= nil end
local function now() return GetTime() end
local function num(s,max)
  if type(s) ~= "string" or not s:match("^%d+$") or #s > 12 then return nil end
  local n=tonumber(s)
  if not n or n<0 or n>max or string.format("%.0f",n)~=s then return nil end
  return n
end
local function digest(s) return type(s)=="string" and #s==64 and s:match("^[a-f0-9]+$") end
local function hex(s) return (s:gsub(".",function(c) return string.format("%02x",c:byte()) end)) end
local function unhex(s) return (s:gsub("..",function(c) return string.char(tonumber(c,16)) end)) end
local function route(dist)
  if not active() then return nil end
  if dist=="GUILD" then return "GUILD" end
  if dist=="CHANNEL" and C.fromChannel=="fleet" then return "FLEET" end
  if dist=="CHANNEL" and C.fromChannel=="community" and C.fromGuild
    and (BT.SameGuild(C.fromGuild,BT.GuildName()) or BT.IsSisterGuild(C.fromGuild)
      or (type(BT.ConfiguredCompanyOf)=="function" and BT.ConfiguredCompanyOf(C.fromGuild)=="blacktide")) then return "RECOVERY" end
end
local function send(r,kind,...)
  if not active() then return false end
  if r=="GUILD" then C.Broadcast(kind,...); return true end
  if r=="FLEET" then return C.Fleet(kind,...) end
  if r=="RECOVERY" then return C.Community(kind,...) end
end
local function reset()
  inbound,outbound=nil,{}
  offers,attempts={},{}
  lastAnnounce=-1e9
end
local function context()
  return active() and (T.Domain()..":"..BT.GuildName()) or nil
end
local previous
local function ready()
  local c=context()
  if c~=previous then reset();previous=c end
  if not c then return false end
  if inbound and (now()-inbound.last>20 or now()-inbound.started>240) then inbound=nil end
  for k,v in pairs(offers) do if now()-v.at>120 then offers[k]=nil end end
  for k,v in pairs(attempts) do if now()-v>120 then attempts[k]=nil end end
  return true
end
local function count(t) local n=0;for _ in pairs(t) do n=n+1 end;return n end
local function key(sender,r) return r..":"..sender end

function S.Announce()
  if not ready() or now()-lastAnnounce<45 then return end
  lastAnnounce=now()
  offers={}
  for _,d in ipairs(T.SyncDocuments()) do
    if #d.raw<=MAX_BYTES then
      local hash=BT.Security.SHA256(d.raw)
      offers[hash]={at=now(),doc=d}
      send("GUILD","BTA",d.kind,d.guild,d.policy,d.sequence,hash,#d.raw)
      send("FLEET","BTA",d.kind,d.guild,d.policy,d.sequence,hash,#d.raw)
      send("RECOVERY","BTA",d.kind,d.guild,d.policy,d.sequence,hash,#d.raw)
    end
  end
end

-- Locally committed updates get an early offer, still subject to the
-- existing pacing and bounded transfer rules.
local announceDue=false
function S.AnnounceSoon()
  if not ready() or announceDue then return end
  local delay=math.max(0,45-(now()-lastAnnounce))
  if delay==0 then S.Announce();return end
  announceDue=true
  BT.After(delay+0.1,function() announceDue=false;S.Announce() end)
end

C.On("BTA",function(sender,dist,gk,kind,guild,policy,seq,hash,size,...)
  if not ready() or select("#",...)~=0 then return end
  local r=route(dist)
  if not r or inbound or not digest(hash) then return end
  local p,s,n=num(policy,999999999999),num(seq,999999999999),num(size,MAX_BYTES)
  if not p or not s or not n or n==0 or (kind=="R" and n>5120)
    or not T.WantsDocument(kind,guild,p,s) then return end
  local k=key(sender,r)
  if attempts[k] or count(attempts)>=32 then return end
  -- A single solicited transfer at a time, tied to sender, route and digest.
  -- Advertisements are hints only and cannot change persistent state.
  local at=now()
  attempts[k]=at
  inbound={sender=sender,route=r,kind=kind,guild=guild,policy=p,sequence=s,hash=hash,
    size=n,total=math.ceil(n*2/CHUNK),parts={},got=0,started=at,last=at}
  if not send(r,"BTR",sender,hash) then inbound=nil end
end)

local function step(job)
  if not ready() or outbound[job.route]~=job then return end
  if job.index>job.total then outbound[job.route]=nil;return end
  local i=job.index
  local part=job.hex:sub((i-1)*CHUNK+1,i*CHUNK)
  if not send(job.route,"BTD",job.hash:sub(1,16),i,job.total,part) then outbound[job.route]=nil;return end
  job.index=i+1
  -- Keep credential transfers below the ordinary chat rate and queue budget.
  BT.After(0.5,function() step(job) end)
end

local served={}
C.On("BTR",function(sender,dist,gk,target,hash,...)
  if not ready() or select("#",...)~=0 then return end
  local r=route(dist)
  if not r or outbound[r] or type(target)~="string" or not BT.IsMe(target) or not digest(hash) then return end
  local offer=offers[hash]
  if not offer then return end
  for k,v in pairs(served) do if now()-v>120 then served[k]=nil end end
  local k=context()..":"..r..":"..hash
  if served[k] or count(served)>=32 then return end
  -- Re-export current verified documents: do not serve a superseded offer.
  local d
  for _,candidate in ipairs(T.SyncDocuments()) do
    if candidate.raw==offer.doc.raw then d=candidate;break end
  end
  if not d then return end
  served[k]=now()
  local encoded=hex(d.raw)
  outbound[r]={route=r,hash=hash,hex=encoded,index=1,total=math.ceil(#encoded/CHUNK)}
  step(outbound[r])
end)

C.On("BTD",function(sender,dist,gk,id,i,total,part,...)
  if not ready() or select("#",...)~=0 then return end
  local a,r=inbound,route(dist)
  if not a or not r or r~=a.route or sender~=a.sender or id~=a.hash:sub(1,16) then return end
  local idx,n=num(i,MAX_PARTS),num(total,MAX_PARTS)
  if not idx or not n or idx==0 or idx>n or n~=a.total or type(part)~="string"
    or #part~=(idx<n and CHUNK or a.size*2-(n-1)*CHUNK)
    or not part:match("^[a-f0-9]+$") or a.parts[idx] then return end
  a.parts[idx],a.got,a.last=part,a.got+1,now()
  if a.got~=a.total then return end
  inbound=nil
  if now()-verificationWindow>=60 then verificationWindow,verifications=now(),0 end
  if verifications>=6 then return end
  verifications=verifications+1
  local raw=unhex(table.concat(a.parts))
  if #raw~=a.size or BT.Security.SHA256(raw)~=a.hash then return end
  -- Only the trust layer may persist or authorize a credential.
  if T.ImportDocument(raw,a.kind,a.guild,a.policy,a.sequence) then
    -- Allow the next document from this peer immediately after success.
    attempts[key(sender,r)]=nil
  end
end)

BT.On("PLAYER_LOGIN",function()
  BT.After(30+math.random()*10,S.Announce)
  BT.After(90,T.CheckRenewal)
  C_Timer.NewTicker(90,function() S.Announce() end)
  C_Timer.NewTicker(1800,T.CheckRenewal)
end)
BT.On("PLAYER_GUILD_UPDATE",function() ready() end)

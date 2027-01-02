local ADDON, BT = ...
local T, C, S = BT.Trust, BT.Comms, {}
BT.TrustSync = S

-- Request-driven transport for public, signed BST documents. Recovery uses
-- the restricted existing Company officer-discovery channel, never the lobby.
local CHUNK, MAX_BYTES = 120, 25024
local MAX_PARTS = math.ceil(MAX_BYTES*2/CHUNK)
local PACK_CHUNK, PACK_MAX = 176, math.ceil(MAX_BYTES*4/3)+1
local PACK_PARTS = math.ceil(PACK_MAX/PACK_CHUNK)
local inbound, outbound = nil, {}
local offers, attempts = {}, {}
local lastAnnounce, verificationWindow, verifications = -1e9, -1e9, 0
local raidWindow,raidVerifications=-1e9,0
local stats={offers=0,requests=0,served=0,parts=0,accepted=0,rejected=0,timeouts=0}
local lastPull, lastAnswer = -1e9, -1e9
local packedServed = {}
local pendingAnswer
local monitor={rows={},last=-1e9}
local function bump(k) stats[k]=stats[k]+1 end
local function active() return T.Enabled() and T.Domain() ~= nil and BT.db ~= nil end
local function now() return GetTime() end
local function live(option,message)
  if BT.db and BT.db[option]==true and BT.Print then BT.Print("[BST] "..message) end
end
local function label(kind,guild)
  if kind=="P" then return "Company Policy" end
  if kind=="R" then
    local cfg=BT.Config.guilds[guild]
    return (cfg and cfg.displayName or guild).." Officer Roster"
  end
  return "Signed document"
end
function S.ToggleLive()
  if not BT.db then return end
  local on=not (BT.db.bstLiveConfirm and BT.db.bstLiveProgress and BT.db.bstLiveErrors and BT.db.bstLiveRelay)
  for _,k in ipairs({"bstLiveConfirm","bstLiveProgress","bstLiveErrors","bstLiveRelay"}) do BT.db[k]=on end
  if BT.Print then BT.Print("[BST] Live diagnostics: "..(on and "ON" or "OFF")) end
end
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
  lastAnnounce,lastPull,lastAnswer=-1e9,-1e9,-1e9
  pendingAnswer=nil
  packedServed={}
  monitor={rows={},last=-1e9}
end
local function context()
  return active() and (T.Domain()..":"..BT.GuildName()) or nil
end
local previous
local function missingMask(a)
  local t={}
  for i=1,a.total,4 do
    local n=0
    for b=0,3 do if i+b<=a.total and not a.parts[i+b] then n=n+2^b end end
    t[#t+1]=string.format("%x",n)
  end
  return table.concat(t)
end
local function ready()
  local c=context()
  if c~=previous then reset();previous=c end
  if not c then return false end
  if inbound and (now()-inbound.last>20 or now()-inbound.started>(inbound.packed and 300 or 240)) then
    local a=inbound
    if a.packed and now()-a.started<300 and (a.retries or 0)<4 then
      a.retries=(a.retries or 0)+1
      a.last=now()
      stats.retries=(stats.retries or 0)+1
      live("bstLiveErrors",label(a.kind,a.guild)..": requesting "..(a.total-a.got).." missing fragments (retry "..a.retries..").")
      send(a.route,(a.kind=="D" or a.kind=="J") and "RPR2" or "BTR2",a.sender,a.hash,missingMask(a))
    else
      bump("timeouts")
      live("bstLiveErrors",label(a.kind,a.guild).." incomplete ("..a.got.."/"..a.total.."); restarting.")
      local prefix=(a.kind=="D" or a.kind=="J") and "D:" or "T:"
      attempts[prefix..a.kind..":"..a.route..":"..a.sender]=nil
      inbound=nil
    end
  end
  for k,v in pairs(offers) do if now()-v.at>(v.wire and 300 or 120) then offers[k]=nil end end
  for k,v in pairs(attempts) do if now()-v>120 then attempts[k]=nil end end
  return true
end
local function count(t) local n=0;for _ in pairs(t) do n=n+1 end;return n end
local function key(sender,r,raid,kind) return (raid and "D:" or "T:")..kind..":"..r..":"..sender end

local function auxiliary(kind) return kind=="D" or kind=="J" end
local function auxiliaryEnabled(kind)
  local cfg=BT.Config and BT.Config.experimental
  if not cfg then return false end
  if cfg.sync==true then return true end
  -- Independent rollout for signed raid journals. Never enable Lore with it.
  return cfg.raidSync==true and (kind==nil or kind=="D")
end
local function module(kind) return kind=="D" and BT.RaidPoints or kind=="J" and BT.Lore or nil end
local function documents()
  local docs=T.SyncDocuments()
  if not auxiliaryEnabled() then return docs end
  local d=BT.RaidPoints and BT.RaidPoints.SyncDocument()
  if d then docs[#docs+1]=d end
  local j=auxiliaryEnabled("J") and BT.Lore and BT.Lore.SyncDocument()
  if j then docs[#docs+1]=j end
  return docs
end
local function wants(kind,guild,p,s,r,hash)
  if auxiliary(kind) then local m=module(kind);return auxiliaryEnabled(kind) and r~="RECOVERY" and m and m.WantsDocument(guild,p,s,hash) end
  return T.WantsDocument(kind,guild,p,s)
end

local function advertise(d,r)
  if #d.raw>MAX_BYTES then return end
  -- The same immutable payload is advertised over several transports.
  -- Reuse only live offers, never a verification or permission decision.
  local hash
  for id,o in pairs(offers) do
    if o.doc.raw==d.raw then hash=id;break end
  end
  hash=hash or BT.Security.SHA256(d.raw)
  local offer=offers[hash]
  if not offer or offer.doc.raw~=d.raw then
    offer={doc=d,wire=BT.Compression and BT.Compression.Pack(d.raw)}
    offers[hash]=offer
  end
  offer.at=now()
  if offer.wire and #offer.wire<=PACK_MAX then
    send(r,auxiliary(d.kind) and "RPA2" or "BTA2",d.kind,d.guild,d.policy,d.sequence,hash,#d.raw,#offer.wire)
  end
  -- Old receivers still see the original protocol.
  send(r,auxiliary(d.kind) and "RPA" or "BTA",d.kind,d.guild,d.policy,d.sequence,hash,#d.raw)
end

function S.Announce(paced)
  if not ready() or now()-lastAnnounce<45 then return end
  lastAnnounce=now()
  local generation=offers
  local function publish(d)
    if not ready() or generation~=offers then return end
    advertise(d,"GUILD")
    advertise(d,"FLEET")
    if not auxiliary(d.kind) then advertise(d,"RECOVERY") end
  end
  for i,d in ipairs(documents()) do
    if paced==true then
      BT.After(.15*i,function() publish(d) end,"TrustSync.Publish."..d.kind)
    else publish(d) end
  end
end

-- Request only public credentials, even before the receiver has a policy.
-- Prefer the policy first, then one missing roster at a time. No unsigned
-- response can install authority; the normal BTA/BTR/BTD verifier still decides.
function S.Pull()
  if not ready() or inbound or now()-lastPull<30 then return false end
  local state=T.Status()
  local kind,guild="P","-"
  if state.active then
    kind=nil
    for _,c in pairs(BT.Config.guilds) do
      if T.IsAdmitted(c.displayName) and not T.RosterStatus(c.displayName).active then
        kind,guild="R",c.key
        break
      end
    end
  end
  if not kind then return false end
  lastPull=now()
  live("bstLiveProgress","Searching for "..label(kind,guild).."...")
  if BT.Compression then
    local ctx=context()
    send("GUILD","BTQ2",kind,guild)
    BT.After(8,function()
      if ready() and context()==ctx and not inbound then
        local st=T.Status()
        if (kind=="P" and not st.active) or (kind=="R" and not T.RosterStatus(BT.Config.guilds[guild].displayName).active) then
          send("GUILD","BTQ",kind,guild)
        end
      end
    end)
  else send("GUILD","BTQ",kind,guild) end
  return true
end

local function pullRequest(sender,dist,gk,kind,guild,...)
  if not ready() or dist~="GUILD" or select("#",...)~=0
    or not BT.roster[sender] or (kind~="P" and kind~="R")
    or (kind=="P" and guild~="-") or (kind=="R" and not BT.Config.guilds[guild])
    or pendingAnswer or now()-lastAnswer<30 then return end
  local ctx=context()
  local job={kind=kind,guild=guild,ctx=ctx}
  pendingAnswer=job
  BT.After(1+math.random()*4,function()
    if pendingAnswer~=job then return end
    pendingAnswer=nil
    if not ready() or context()~=ctx or now()-lastAnswer<30 then return end
    for _,d in ipairs(documents()) do
      if d.kind==kind and d.guild==guild then
        lastAnswer=now()
        advertise(d,"GUILD")
        return
      end
    end
  end)
end
C.On("BTQ",pullRequest)
C.On("BTQ2",pullRequest)

-- Locally committed updates get an early offer, still subject to the
-- existing pacing and bounded transfer rules.
local announceDue=false
function S.AnnounceSoon()
  if not ready() or announceDue then return end
  local delay=math.max(0,45-(now()-lastAnnounce))
  if delay==0 then S.Announce();return end
  announceDue=true
  BT.After(delay+0.1,function() announceDue=false;S.Announce(true) end,"TrustSync.Announce")
end

local function offer(raid,packed,sender,dist,gk,kind,guild,policy,seq,hash,size,wireSize,...)
  if raid~=auxiliary(kind) or (raid and not auxiliaryEnabled(kind)) or (packed and not BT.Compression) then return end
  if not ready() or select("#",...)~=0 or (not packed and wireSize~=nil) then return end
  local r=route(dist)
  if not r or not digest(hash) then return end
  bump("offers")
  if pendingAnswer and r=="GUILD" and pendingAnswer.kind==kind and pendingAnswer.guild==guild then
    -- An offer from another source is sufficient for the current request.
    -- Do not cancel on a merely advertised document we know is newer.
    local state=T.Status()
    if kind=="P" and state.active and tonumber(policy)==state.version then pendingAnswer=nil end
  end
  if inbound and (raid or not auxiliary(inbound.kind)) then return end
  local p,s,n=num(policy,999999999999),num(seq,999999999999),num(size,MAX_BYTES)
  if not p or not s or not n or n==0 or (kind=="R" and n>5120)
    or not wants(kind,guild,p,s,r,hash) then return end
  local wn=packed and num(wireSize,PACK_MAX) or nil
  if packed and (not wn or wn<2 or wn>math.ceil(n*4/3)+1) then return end
  local k=key(sender,r,raid,kind)
  if attempts[k] then return end
  local attemptsOfKind=0
  for a in pairs(attempts) do if a:sub(1,2)==k:sub(1,2) then attemptsOfKind=attemptsOfKind+1 end end
  if attemptsOfKind>=32 then return end
  -- Critical policy/roster/recovery documents preempt raid traffic.
  if inbound and auxiliary(inbound.kind) then inbound=nil end
  -- A single solicited transfer at a time, tied to sender, route and digest.
  -- Advertisements are hints only and cannot change persistent state.
  local at=now()
  attempts[k]=at
  inbound={sender=sender,route=r,kind=kind,guild=guild,policy=p,sequence=s,hash=hash,
    size=n,total=packed and math.ceil(wn/PACK_CHUNK) or math.ceil(n*2/CHUNK),wireSize=wn,packed=packed,
    parts={},got=0,started=at,last=at}
  bump("requests")
  live("bstLiveProgress","Requesting "..label(kind,guild).." ("..inbound.total.." fragments, "..(packed and "compact" or "legacy hex")..").")
  local sent
  if packed then sent=send(r,raid and "RPR2" or "BTR2",sender,hash,"-")
  else sent=send(r,raid and "RPR" or "BTR",sender,hash) end
  if not sent then inbound=nil end
end
C.On("BTA",function(...)
  if type(BT.Compression)~="table" then return offer(false,false,...) end
  -- Prefer compact advertisements even when the legacy offer arrives first.
  -- Save route context before the Comms dispatcher clears it.
  local args={...}
  local dist=args[2]
  if dist~="GUILD" then return offer(false,false,...) end
  local ctx=context()
  BT.After(2,function() if context()==ctx then offer(false,false,unpack(args)) end end)
end)
C.On("RPA",function(...) offer(true,false,...) end)
C.On("BTA2",function(...) offer(false,true,...) end)
C.On("RPA2",function(...) offer(true,true,...) end)

local function step(job)
  if not ready() or outbound[job.route]~=job then return end
  if auxiliary(job.kind) then
    if not auxiliaryEnabled(job.kind) then outbound[job.route]=nil;return end
    local m=module(job.kind)
    local d=m and m.SyncDocument()
    if not d or d.raw~=job.raw or d.policy~=job.policy then outbound[job.route]=nil;return end
  end
  if job.index>(job.indices and #job.indices or job.total) then outbound[job.route]=nil;return end
  local i=job.indices and job.indices[job.index] or job.index
  local width=job.packed and PACK_CHUNK or CHUNK
  local part=job.hex:sub((i-1)*width+1,i*width)
  if not send(job.route,job.packed and (auxiliary(job.kind) and "RPD2" or "BTD2") or auxiliary(job.kind) and "RPD" or "BTD",job.hash:sub(1,16),i,job.total,part) then outbound[job.route]=nil;return end
  job.index=job.index+1
  stats.sentParts=(stats.sentParts or 0)+1
  if job.index==2 or job.index>(job.indices and #job.indices or job.total) or (job.index-1)%10==0 then
    live("bstLiveProgress","Queued "..(job.index-1).."/"..(job.indices and #job.indices or job.total).." fragments for "..label(job.kind,job.guild or "-")..".")
  end
  -- Pace v2 more conservatively; actual send failures are retried by Comms.
  BT.After(job.packed and 1 or 0.5,function() step(job) end)
end

local served={}
local acknowledged={}
C.On("BTK",function(sender,dist,gk,target,hash,...)
  if not ready() or dist~="GUILD" or select("#",...)~=0 or not BT.roster[sender] or not BT.IsMe(target) or not digest(hash) then return end
  local k="T:"..context()..":GUILD:"..hash
  if not served[k] or now()-served[k]>120 then return end
  local id=context()..":"..sender..":"..hash
  if acknowledged[id] then return end
  acknowledged[id]={at=now()}
  BT.Security.Cap(acknowledged,1000,"at")
  stats.confirmed=(stats.confirmed or 0)+1
  live("bstLiveConfirm",sender.." reports verified installation of a signed document.")
end)
local function request(raid,sender,dist,gk,target,hash,...)
  if raid and not auxiliaryEnabled() then return end
  if not ready() or select("#",...)~=0 then return end
  local r=route(dist)
  if not r or (outbound[r] and (raid or not auxiliary(outbound[r].kind))) or type(target)~="string" or not BT.IsMe(target) or not digest(hash) then return end
  local offer=offers[hash]
  if not offer or (raid and not auxiliaryEnabled(offer.doc.kind)) or raid~=auxiliary(offer.doc.kind) or (raid and r=="RECOVERY") then return end
  for k,v in pairs(served) do if now()-v>120 then served[k]=nil end end
  local k=(raid and "D:" or "T:")..context()..":"..r..":"..hash
  local servedOfKind=0
  for a in pairs(served) do if a:sub(1,2)==k:sub(1,2) then servedOfKind=servedOfKind+1 end end
  if (served[k] and now()-served[k]<45) or (not served[k] and servedOfKind>=32) then return end
  -- Re-export current verified documents: do not serve a superseded offer.
  local d
  for _,candidate in ipairs(documents()) do
    if candidate.raw==offer.doc.raw then d=candidate;break end
  end
  if not d then return end
  served[k]=now()
  bump("served")
  local encoded=hex(d.raw)
  outbound[r]={route=r,hash=hash,hex=encoded,index=1,total=math.ceil(#encoded/CHUNK),kind=d.kind,raw=d.raw,policy=d.policy}
  step(outbound[r])
end
C.On("BTR",function(...) request(false,...) end)
C.On("RPR",function(...) request(true,...) end)

local function packedRequest(raid,sender,dist,gk,target,hash,mask,...)
  if (raid and not auxiliaryEnabled()) or not BT.Compression or not ready() or select("#",...)~=0 or not BT.IsMe(target) or not digest(hash) then return end
  local r=route(dist)
  if not r or (raid and r=="RECOVERY") or (r=="GUILD" and not BT.roster[sender])
    or (outbound[r] and (raid or not auxiliary(outbound[r].kind))) then return end
  local o=offers[hash]
  if not o or not o.wire or (raid and not auxiliaryEnabled(o.doc.kind)) or raid~=auxiliary(o.doc.kind) then return end
  local total=math.ceil(#o.wire/PACK_CHUNK)
  local at=now()
  for k,v in pairs(packedServed) do if at-v.start>300 then packedServed[k]=nil end end
  local k=context()..":"..r..":"..sender..":"..hash
  local previous=packedServed[k]
  local indices
  if mask=="-" then
    if previous and at-previous.last<45 then return end
  else
    if not previous or previous.retries>=4 or at-previous.last<10 or type(mask)~="string"
      or #mask~=math.ceil(total/4) or not mask:match("^[a-f0-9]+$") then return end
    indices={}
    for i=1,#mask do
      local n=tonumber(mask:sub(i,i),16)
      for b=0,3 do
        local idx=(i-1)*4+b+1
        if math.floor(n/2^b)%2==1 then
          if idx>total then return end
          indices[#indices+1]=idx
        end
      end
    end
    if #indices==0 then return end
  end
  if not previous and count(packedServed)>=32 then return end
  local d
  for _,candidate in ipairs(documents()) do if candidate.raw==o.doc.raw then d=candidate;break end end
  if not d then return end
  packedServed[k]={start=previous and previous.start or at,last=at,retries=indices and previous.retries+1 or 0}
  -- Keep the offer alive for the bounded retransmission window.
  o.at=at
  for id,when in pairs(served) do if at-when>120 then served[id]=nil end end
  served[(raid and "D:" or "T:")..context()..":"..r..":"..hash]=at
  bump("served")
  live("bstLiveProgress",sender.." requested "..(indices and #indices or total).." fragments for "..label(d.kind,d.guild)..".")
  outbound[r]={route=r,hash=hash,hex=o.wire,index=1,total=total,indices=indices,packed=true,kind=d.kind,guild=d.guild,raw=d.raw,policy=d.policy}
  step(outbound[r])
end
C.On("BTR2",function(...) packedRequest(false,...) end)
C.On("RPR2",function(...) packedRequest(true,...) end)

local function chunk(raid,packed,sender,dist,gk,id,i,total,part,...)
  if raid and not auxiliaryEnabled() then return end
  if not ready() or select("#",...)~=0 then return end
  local a,r=inbound,route(dist)
  if not a or packed~=a.packed or raid~=auxiliary(a.kind) or not r or r~=a.route or sender~=a.sender or id~=a.hash:sub(1,16) then return end
  if raid and not wants(a.kind,a.guild,a.policy,a.sequence,r,a.hash) then inbound=nil;return end
  local max=packed and PACK_PARTS or MAX_PARTS
  local width=packed and PACK_CHUNK or CHUNK
  local wireSize=packed and a.wireSize or a.size*2
  local idx,n=num(i,max),num(total,max)
  if not idx or not n or idx==0 or idx>n or n~=a.total or type(part)~="string"
    or #part~=(idx<n and width or wireSize-(n-1)*width)
    or not part:match(packed and "^[a-zA-Z0-9()]+$" or "^[a-f0-9]+$") or a.parts[idx] then return end
  a.parts[idx],a.got,a.last=part,a.got+1,now()
  bump("parts")
  if a.got==1 or a.got==a.total or a.got%10==0 then
    live("bstLiveProgress","Receiving "..label(a.kind,a.guild).." ("..a.got.."/"..a.total..").")
  end
  if a.got~=a.total then return end
  inbound=nil
  if raid then
    if now()-raidWindow>=60 then raidWindow,raidVerifications=now(),0 end
    if raidVerifications>=2 then return end
    raidVerifications=raidVerifications+1
  else
    if now()-verificationWindow>=60 then verificationWindow,verifications=now(),0 end
    if verifications>=6 then return end
    verifications=verifications+1
  end
  local wire=table.concat(a.parts)
  local raw
  if packed then raw=BT.Compression.Unpack(wire,a.size) else raw=unhex(wire) end
  if not raw or #raw~=a.size or BT.Security.SHA256(raw)~=a.hash then bump("rejected");live("bstLiveErrors",label(a.kind,a.guild).." failed integrity verification.");return end
  -- Only the trust layer may persist or authorize a credential.
  local accepted
  if auxiliary(a.kind) then
    local m=module(a.kind)
    if r~="RECOVERY" and m then accepted=m.ImportDocument(raw,a.guild,a.policy,a.sequence) end
  else accepted=T.ImportDocument(raw,a.kind,a.guild,a.policy,a.sequence) end
  if accepted then
    -- Allow the next document from this peer immediately after success.
    attempts[key(sender,r,raid,a.kind)]=nil
    bump("accepted")
    live("bstLiveConfirm",label(a.kind,a.guild).." received and verified.")
    if not raid then
      if a.route=="GUILD" then send("GUILD","BTK",a.sender,a.hash) end
      -- Let the current transfer finish before requesting the next document.
      BT.After(3,function()
        S.Pull()
        if BT.Fleet then
          BT.Fleet.Join()
          BT.Fleet.Ask()
          BT.Fleet.Discover()
        end
      end)
    end
  else bump("rejected");live("bstLiveErrors",label(a.kind,a.guild).." rejected by signature or policy validation.") end
end
C.On("BTD",function(...) chunk(false,false,...) end)
C.On("RPD",function(...) chunk(true,false,...) end)
C.On("BTD2",function(...) chunk(false,true,...) end)
C.On("RPD2",function(...) chunk(true,true,...) end)

-- Diagnostic self-reports only: no authority, credentials, or policy changes.
-- Local guild transport also works before policy installation. Remote reports
-- are visible only from the authenticated, already connected Fleet route.
local function snapshot(skipRelay)
  local state=T.Status()
  local b=T.RosterStatus("Blacktide")
  local t=T.RosterStatus("The Tide Rises")
  local joined=BT.Fleet and BT.Fleet.Id() and true or false
  local relay=not skipRelay and type(BT.ChatRelay)=="table" and BT.ChatRelay.State() or "unavailable"
  return state.active and 1 or 0,b.active and 1 or 0,t.active and 1 or 0,joined and 1 or 0,
    (relay=="active" or relay=="forever") and 1 or 0
end

function S.ReportPresence()
  if not ready() or now()-monitor.last<30 then return end
  monitor.last=now()
  local p,b,t,j,r=snapshot()
  send("GUILD","BTM",p,b,t,j,r)
  if j==1 then send("FLEET","BTM",p,b,t,j,r) end
end

C.On("BTM",function(sender,dist,gk,p,b,t,j,r,...)
  if not ready() or select("#",...)~=0 then return end
  local guild
  if dist=="GUILD" and BT.roster[sender] then guild=BT.GuildName()
  elseif dist=="CHANNEL" and C.fromChannel=="fleet" and C.fromVerified==true
    and C.fromGuild and BT.IsSisterGuild(C.fromGuild) then guild=C.fromGuild end
  if not guild or BT.IsMe(sender) then return end
  for _,v in ipairs({p,b,t,j,r}) do if v~="0" and v~="1" then return end end
  if r==nil then return end
  monitor.rows[guild.."|"..sender]={guild=guild,name=sender,p=p=="1",b=b=="1",t=t=="1",j=j=="1",r=r=="1",at=now()}
  BT.Security.Cap(monitor.rows,2000,"at")
end)

function S.Distribution()
  if not ready() then BT.Print("BST distribution: identity unavailable");return end
  local p,b,t,j,r=snapshot()
  local mine=BT.GuildName()
  local rows={}
  for _,v in pairs(monitor.rows) do
    if now()-v.at<=100 then rows[#rows+1]=v end
  end
  rows[#rows+1]={guild=mine,name=BT.me or "You",p=p==1,b=b==1,t=t==1,j=j==1,r=r==1}
  table.sort(rows,function(a,b) if a.guild~=b.guild then return a.guild<b.guild end return a.name<b.name end)
  BT.Print("BST distribution | recent self-reports only (100s); unknown is not missing")
  for _,guild in ipairs({"Blacktide","The Tide Rises"}) do
    local n,complete,joined,relay=0,0,0,0
    for _,v in ipairs(rows) do if BT.SameGuild(v.guild,guild) then
      n=n+1
      if v.p and v.b and v.t then complete=complete+1 end
      if v.j then joined=joined+1 end
      if v.r then relay=relay+1 end
    end end
    BT.Print(string.format("%s | reporting %d | BST complete %d | joined %d | relay policy active %d",guild,n,complete,joined,relay))
    if BT.SameGuild(mine,guild) then
      local unknown=0
      for name,m in pairs(BT.roster or {}) do
        local v=monitor.rows[mine.."|"..name]
        if m.online and not BT.IsMe(name) and (not v or now()-v.at>100) then unknown=unknown+1 end
      end
      BT.Print("Online local guildmates without a recent report: "..unknown)
    end
  end
  local function flag(v) return v and "+" or "-" end
  for i,v in ipairs(rows) do
    if i>60 then BT.Print("Additional reports omitted; totals include all.");break end
    BT.Print(v.guild.." / "..v.name.." | P "..flag(v.p).." BT "..flag(v.b).." TTR "..flag(v.t).." C "..flag(v.j).." R "..flag(v.r))
  end
  S.ReportPresence()
end

function S.Debug()
  T.PrintStatus()
  BT.Print(string.format("BST sync: offers %d | requests %d | served %d | parts %d | accepted %d | rejected %d | timeouts %d",
    stats.offers,stats.requests,stats.served,stats.parts,stats.accepted,stats.rejected,stats.timeouts))
  BT.Print("BST sync: queued fragments "..(stats.sentParts or 0).." | selective retries "..(stats.retries or 0))
  local tx=C.BSTTransportStats
  if tx then BT.Print("BST wire: submitted "..tx.submitted.." | API-confirmed "..tx.confirmed.." | errors "..tx.errors.." | retries "..tx.retries.." | dropped "..tx.dropped) end
  BT.Print("BST sync: confirmed remote installations (self-reports): "..(stats.confirmed or 0))
  if inbound then BT.Print("BST sync: "..inbound.kind.." "..inbound.got.."/"..inbound.total.." parts via "..inbound.route) end
  S.Pull()
  S.AnnounceSoon()
end

function S.LiveState()
  if not ready() then return end
  local timer=BT.PerfStart and BT.PerfStart()
  local p,b,t,j=snapshot(true)
  if timer then BT.PerfEnd("TrustSync.Snapshot",timer);timer=BT.PerfStart() end
  local relay=j==1 and BT.Network and BT.Network.RelayCandidateName and BT.Network.RelayCandidateName() or nil
  if timer then BT.PerfEnd("TrustSync.Relay",timer) end
  local old=monitor.live or {}
  if p==1 and old.p~=1 then live("bstLiveConfirm","Company Policy active; membership authorization available.") end
  if b==1 and old.b~=1 then live("bstLiveConfirm","Blacktide Officer Roster active.") end
  if t==1 and old.t~=1 then live("bstLiveConfirm","The Tide Rises Officer Roster active.") end
  -- Report one change in chat availability. Keep policy details in status.
  if j==1 then
    BT.Fleet.ChatNotice(true)
  elseif old.j==1 and BT.db.bstLiveErrors then
    BT.Fleet.ChatNotice(false)
  end
  if j==1 and old.j==1 and relay~=old.relay and BT.db.bstLiveRelay then
    if relay then
      BT.Print(BT.Lf("fleet_sharing",relay))
    elseif BT.Network.ChatPauseReason and BT.Network.CompanyChatStatus then
      local _,_,outbound,inbound=BT.Network.CompanyChatStatus()
      local reason=BT.Network.ChatPauseReason(outbound,inbound)
      if reason then BT.Print(reason) end
    end
  end
  monitor.live={p=p,b=b,t=t,j=j,relay=relay}
end

BT.On("PLAYER_LOGIN",function()
  BT.After(12+math.random()*5,S.Pull)
  BT.After(18+math.random()*5,S.ReportPresence)
  local function announce() S.Announce(true) end
  BT.After(30+math.random()*10,announce,"TrustSync.Announce")
  BT.After(90,T.CheckRenewal)
  C_Timer.NewTicker(90,function()
    local start=BT.PerfStart and BT.PerfStart()
    announce()
    if start then BT.PerfEnd("TrustSync.Announce",start) end
  end)
  C_Timer.NewTicker(30,function() S.Pull() end)
  C_Timer.NewTicker(45,function() S.ReportPresence() end)
  C_Timer.NewTicker(5,function()
    local start=BT.PerfStart and BT.PerfStart()
    S.LiveState()
    if start then BT.PerfEnd("TrustSync.LiveState",start) end
  end)
  C_Timer.NewTicker(1800,T.CheckRenewal)
end)
BT.On("PLAYER_GUILD_UPDATE",function() ready() end)

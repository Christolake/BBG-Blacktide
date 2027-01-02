local _,BT=...
local P,C=BT.RaidProgress,BT.Comms
-- Account-local display cache only. Never feed public data into RaidExport,
-- attendance, rewards, or the officer log. Only own observations may travel.
local function scope()
  if not BT.db or not BT.InGuild() or not BT.ExperimentalVisible("spoils") then return end
  return BT.Identity()
end
local function records()
  local k=scope()
  if not k then return end
  local db=BT.db
  db.raidHistory=db.raidHistory or {}
  db.raidHistory[k]=db.raidHistory[k] or {}
  return db.raidHistory[k]
end
local function clean(s,n)
  return BT.Security.CleanName(s or "",n):gsub("[,/\t\n]"," ")
end
local function project(key,r,id,b,t)
  local names={}
  for _,m in ipairs(t.people or {}) do
    if not m.guest then names[#names+1]=clean(m.name,64) end
  end
  table.sort(names)
  return {key=key,raid=clean(r.name,96),label=clean(r.label,48),total=r.total or 0,
    id=id,boss=clean(b.name,96),time=t.time,seconds=t.seconds,win=t.win,
    crew=clean(t.crew,64),names=names,low=t.low and math.floor(t.low*10+.5) or -1}
end
local function same(a,b)
  if a.key~=b.key or a.id~=b.id or a.win~=b.win or math.abs(a.time-b.time)>4 then return false end
  local people={}
  for _,n in ipairs(a.names) do people[n]=true end
  for _,n in ipairs(b.names) do if people[n] then return true end end
  return false
end
local function add(rows,d)
  if #d.names<1 then return end
  for i,old in ipairs(rows) do
    if same(old,d) then
      if old.crew=="" and d.crew~="" then old.crew=d.crew end
      if #old.names<#d.names then old.names=d.names end
      if d.total>0 then old.total=d.total end
      return
    end
  end
  local pos=#rows+1
  while pos>1 and rows[pos-1].time<d.time do pos=pos-1 end
  table.insert(rows,pos,d)
  if #rows>300 then
    local drop=#rows
    for i=#rows,1,-1 do if not rows[i].win then drop=i break end end
    table.remove(rows,drop)
  end
end
function P.RecordHistory(key,r,id,b,t)
  local rows=records()
  if rows and not BT.RealOfficerSelf() then add(rows,project(key,r,id,b,t)) end
end
local function own()
  local rows={}
  local prefix=scope()..":"
  for k,raids in pairs(BT.db.raidProgress or {}) do
    if k:sub(1,#prefix)==prefix then
      for key,r in pairs(raids) do
        for id,b in pairs(r.bosses) do
          for _,t in ipairs(b.tries) do add(rows,project(key,r,id,b,t)) end
          for _,t in pairs(b.first) do add(rows,project(key,r,id,b,t)) end
        end
      end
    end
  end
  return rows
end
local cached,revision,domain
function P.PublicData()
  local k=scope()
  if not k then return {} end
  if domain==k and revision==P.revision then return cached end
  local rows=own()
  for _,d in ipairs(records()) do add(rows,d) end
  local raids={}
  for i=#rows,1,-1 do
    local d=rows[i]
    local r=raids[d.key] or {name=d.raid,label=d.label,bosses={}}
    raids[d.key]=r
    if d.total>0 then r.total=d.total end
    local b=r.bosses[d.id] or {name=d.boss,tries={},first={},counts={},best={},fastest={}}
    r.bosses[d.id]=b
    local t={time=d.time,seconds=d.seconds,win=d.win,crew=d.crew~="" and d.crew or nil,
      low=d.low>=0 and d.low/10 or nil,people={}}
    for _,name in ipairs(d.names) do t.people[#t.people+1]={name=name} end
    table.insert(b.tries,1,t)
    if #b.tries>100 then table.remove(b.tries) end
    for _,team in ipairs({"",t.crew}) do
      b.counts[team]=(b.counts[team] or 0)+1
      if t.win then
        b.first[team]=b.first[team] or t
        b.fastest[team]=math.min(t.seconds,b.fastest[team] or t.seconds)
      elseif t.low and (not b.best[team] or t.low<b.best[team].low) then b.best[team]=t end
    end
  end
  for _,r in pairs(raids) do
    local count,last=0,nil
    for id,b in pairs(r.bosses) do
      local first=b.first[""]
      if first then
        count=count+1
        if not last or first.time>last.time then last={time=first.time,id=id} end
      end
    end
    if count==r.total then r.clear=last end
  end
  domain,revision,cached=k,P.revision,raids
  return raids
end

-- Pull on opening Raids. Only verified officers supply history and only
-- verified members may receive it. No inventory, points or guest names.
local function member(who)
  if BT.roster[who] then return true end
  local g,verified=BT.Fleet.Vouch(who)
  return verified and g and BT.IsSisterGuild(g)
end
local function officer(who)
  local g=BT.Officers.CompanyOfficerGuild(who)
  return g and (BT.SameGuild(g,BT.GuildName()) or BT.IsSisterGuild(g))
end
function P.HistoryGuard(target,kind)
  local k=scope()
  local who=BT.Short(target)
  if not BT.roster[who] or BT.WhisperTarget(who)~=target then who=target end
  return function()
    if not k or scope()~=k or BT.WhisperTarget(who)~=target then return false end
    if kind=="RHQ1" then return officer(who) end
    return BT.RealOfficerSelf() and member(who)
  end
end
local function encode(d)
  return table.concat({d.key,d.raid,d.label,d.total,d.id,d.boss,d.time,d.seconds,
    d.win and 1 or 0,d.crew,d.low,table.concat(d.names,",")},"\t")
end
local function number(s,min,max)
  local n=tonumber(s)
  if n and n>=min and n<=max and n==math.floor(n) then return n end
end
local function decode(line)
  local f={}
  for part in (line.."\t"):gmatch("([^\t]*)\t") do f[#f+1]=part end
  if #f~=12 or #f[1]>16 or not f[1]:match("^%d+:%d+$") then return end
  local d={key=f[1],raid=f[2],label=f[3],total=number(f[4],0,100),id=number(f[5],1,10000000),
    boss=f[6],time=number(f[7],1,BT.Now()+5),seconds=number(f[8],0,36000),
    win=f[9]=="1",crew=f[10],low=number(f[11],-1,1000),names={}}
  if not d.total or not d.id or not d.time or not d.seconds or not d.low or (not d.win and f[9]~="0")
    or d.raid=="" or d.boss=="" or clean(d.raid,96)~=d.raid or clean(d.boss,96)~=d.boss
    or clean(d.crew,64)~=d.crew or clean(d.label,48)~=d.label then return end
  for name in f[12]:gmatch("[^,]+") do
    if #d.names>=40 or clean(name,64)~=name then return end
    d.names[#d.names+1]=name
  end
  if #d.names>0 then return d end
end
local request
function P.HistoryStatus()
  local q=request
  if not q or q.key~=scope() then return end
  local parts,total,failed=0,0,false
  local now=GetTime()
  for _,p in pairs(q.peers) do
    -- A valid completed batch is replaced by a receipt before we get here.
    if p.n and p.got==p.n then failed=true
    elseif p.n and now<p.untilTime then parts=parts+p.got;total=total+p.n end
  end
  if total>0 then return "rp_sync_parts",parts,total end
  if failed then return "rp_sync_invalid",0,0 end
  if q.asked==0 then return "rp_sync_none",0,0 end
  if q.empty==q.asked then return "rp_sync_empty",q.empty,q.asked end
  if q.received>0 then return end
  return GetTime()-q.started>=90 and "rp_sync_timeout" or "rp_sync_wait",q.asked-q.empty,q.asked
end
function P.RequestHistory()
  local key=scope()
  if not key then return end
  local now=GetTime()
  if not request or request.key~=key then
    request={key=key,started=now,peers={},asked=0,received=0,empty=0}
  elseif request.scan and now-request.scan<5 then return end
  request.scan=now
  local function ask(who)
    if not who or BT.IsMe(who) or not officer(who) then return end
    local old=request.peers[who]
    if old and (now<old.untilTime or (old.received and now<old.refreshAt)) then return end
    if not old then request.asked=request.asked+1
    elseif old.empty then request.empty=request.empty-1
    elseif old.received then request.received=request.received-1 end
    local p={id=tostring(BT.Now()),untilTime=now+180,deadline=now+300,got=0}
    request.peers[who]=p
    request.started=now
    C.Whisper(BT.WhisperTarget(who),"RHQ1",p.id)
  end
  for who,row in pairs(BT.roster) do if row.online and BT.IsOfficerName(who) then ask(who) end end
  for _,who in ipairs(BT.Fleet.SisterOfficersOnline()) do ask(who) end
end
C.On("RHQ1",function(who,dist,_,id,...)
  if dist~="WHISPER" or not scope() or not BT.RealOfficerSelf() or not member(who)
    or select("#",...)~=0 or not number(id,BT.Now()-120,BT.Now()+10)
    or not BT.Security.Budget("history:"..who,1,60) or not BT.Security.Budget("historyAll",6,60) then return end
  local rows=own()
  local lines,size={},0
  for _,win in ipairs({true,false}) do
    for _,d in ipairs(rows) do
      if d.win==win then
        local line=encode(d)
        if size+#line+1<=20000 then lines[#lines+1]=line;size=size+#line+1 end
      end
    end
  end
  if #lines==0 then
    -- Older receivers reject a zero-sized transfer without touching their cache.
    C.Whisper(BT.WhisperTarget(who),"RHD1",id,0,0,0,"empty")
    return
  end
  local raw=table.concat(lines,"\n")
  local wire=BT.Compression.Pack(raw,true)
  if not wire then return end
  local n=math.ceil(#wire/175)
  -- Keep the newest victories even with unusually long, diverse rosters.
  while n>80 and #lines>1 do
    for i=#lines,math.floor(#lines*.75)+1,-1 do table.remove(lines,i) end
    raw=table.concat(lines,"\n")
    wire=BT.Compression.Pack(raw,true)
    if not wire then return end
    n=math.ceil(#wire/175)
  end
  if n>80 then return end
  for i=1,n do
    if not C.Paced(BT.WhisperTarget(who),3,"RHD1",id,#raw,i,n,wire:sub((i-1)*175+1,i*175)) then return end
  end
end)
C.On("RHD1",function(who,dist,_,id,size,i,n,part,...)
  local q=request
  local p=q and q.peers[who]
  if dist~="WHISPER" or not p or p.received or p.empty or q.key~=scope() or id~=p.id or GetTime()>p.untilTime
    or not officer(who) or select("#",...)~=0 or not part or #part>175 then return end
  if not p.n and size=="0" and i=="0" and n=="0" and part=="empty" then
    p.empty=true
    q.empty=q.empty+1
    return
  end
  size,i,n=number(size,1,20000),number(i,1,80),number(n,1,80)
  if not size or not i or not n or i>n or (p.n and (p.n~=n or p.size~=size)) then return end
  if p[i] then return end
  p.n,p.size,p[i],p.got=n,size,part,p.got+1
  p.untilTime=math.min(p.deadline,math.max(p.untilTime,GetTime()+60))
  for j=1,n do if not p[j] then return end end
  local raw=BT.Compression.Unpack(table.concat(p),size)
  if not raw then return end
  local batch={}
  for line in raw:gmatch("[^\n]+") do
    local d=decode(line)
    if not d or #batch>=300 then return end
    batch[#batch+1]=d
  end
  if #batch==0 then return end
  local rows=records()
  q.peers[who]={received=true,untilTime=p.untilTime,refreshAt=GetTime()+600}
  q.received=q.received+1
  for _,d in ipairs(batch) do add(rows,d) end
  P.revision=P.revision+1
  if BT.Roleplay and BT.Roleplay.RefreshHub then BT.Roleplay.RefreshHub() end
end)

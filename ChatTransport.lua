local ADDON, BT = ...
-- Recent chat repair only. No saved history, no new identity or authority.
-- GP2 stays the mixed-version baseline; GP3 is compact and opt-in for initial
-- delivery, and used automatically for a requested complete repair if smaller.
local C,H=BT.Comms,{}
BT.ChatTransport=H
local cache,pending,done,compact={},{},{},{}
local stamp,guild,joinedAt,lastAdvert
local stats={sent=0,compact=0,saved=0,requested=0,repaired=0,recovered=0,expired=0,rate=0,relay_unverified=0,author_not_member=0,relay_echo=0}
local function live(msg)
  if BT.db and BT.db.bstLiveProgress and BT.Print then BT.Print("[Network] "..msg) end
end
local function context()
  if BT.CompanyChatPaused and BT.CompanyChatPaused() then
    if stamp then cache,pending,done,compact={},{},{},{}; stamp=nil end
    return false
  end
  local s=type(BT.Trust)=="table" and BT.Trust.Enabled() and BT.Fleet and BT.Fleet.TrustStamp()
  local g=s and BT.GuildName()
  if s~=stamp or g~=guild then
    cache,pending,done,compact={},{},{},{}
    stamp,guild,joinedAt,lastAdvert=s,g,BT.Now(),-1e9
  end
  return s and g
end
local function valid(id)
  if type(id)~="string" or #id>36 then return false end
  local at=tonumber(id:match("^(%d+)%-%d%d%d%d%d%d%-%d+$"))
  return at and at>=joinedAt and math.abs(BT.Now()-at)<=95
end
local function remote(dist)
  return context() and dist=="CHANNEL" and C.fromChannel=="fleet" and not C.fromOwn and BT.IsSisterGuild(C.fromGuild)
end
local function key(sender,id) return sender.."|"..id end
local function mask(p)
  local m=0
  for i=1,p.total do if not p.parts[i] then m=m+2^(i-1) end end
  return m
end
local function prune()
  local t=GetTime()
  for k,v in pairs(cache) do if t-v.at>90 then cache[k]=nil end end
  for k,v in pairs(pending) do
    if t-v.at>85 then pending[k]=nil;stats.expired=stats.expired+1 end
  end
  for k,v in pairs(compact) do if t-v.at>90 then compact[k]=nil end end
  for k,v in pairs(done) do if t-v.at>110 then done[k]=nil end end
end
local function allowed(x)
  if BT.ChatAuthorBlocked and BT.ChatAuthorBlocked(BT.GuildName(), x.author) then return false end
  if not x.relayed then return true end
  return x.guard and x.guard() and BT.roster[x.author]~=nil and BT.ChatRelay and BT.ChatRelay.Guard()
end
local function transmit(x,mode,missing)
  if not context() or x.stamp~=stamp or not allowed(x) then return false end
  local send=x.relayed and (C.RelaySender and C.RelaySender(x.author) or C.FleetRelayed) or C.Fleet
  local parts=mode=="C" and x.compact or x.parts
  if not parts then return false end
  for i,p in ipairs(parts) do
    if not missing or math.floor(missing/2^(i-1))%2==1 then
      if mode=="C" then send("GP3",x.id,i,#parts,x.size,p)
      else send("GP2",x.id,i,#parts,p) end
    end
  end
  return true
end
function H.Send(id,parts,relayed,author)
  if not context() then return false end
  prune()
  local body=table.concat(parts)
  local packed=type(BT.Compression)=="table" and BT.Compression.Pack(body,true)
  local cp
  -- Only use compact when the full encoded body saves actual wire bytes.
  if packed and #packed+8<#body then
    cp={}
    for i=1,#packed,160 do cp[#cp+1]=packed:sub(i,i+159) end
  end
  local x={id=id,parts=parts,compact=cp,size=#body,stamp=stamp,at=GetTime(),relayed=relayed,author=author}
  if relayed then x.guard=BT.ChatRelay and BT.ChatRelay.Guard();if not x.guard then return false end end
  cache[id]=x;BT.Security.Cap(cache,64,"at")
  local mode=BT.db and BT.db.chatCompactOnly and cp and "C" or "L"
  if mode=="C" then stats.compact=stats.compact+1;stats.saved=stats.saved+#body-#packed end
  stats.sent=stats.sent+1
  return transmit(x,mode)
end
function H.Observe(sender,id,mode,part,total)
  if not context() or not valid(id) then return end
  local k=key(sender,id)
  if done[k] then return end
  local p=pending[k]
  if not p then
    p={sender=sender,id=id,mode=mode,total=total,parts={},at=GetTime(),next=GetTime()+5,tries=0}
    pending[k]=p;BT.Security.Cap(pending,128,"at")
  elseif p.mode=="A" then p.mode,p.total,p.parts=mode,total,{} end
  if p.mode==mode and p.total==total then p.parts[part]=true end
end
function H.Complete(sender,id)
  if not context() then return end
  local k=key(sender,id)
  local p=pending[k]
  if p and p.tries>0 then stats.recovered=stats.recovered+1;live("Company chat recovered: "..sender) end
  pending[k],compact[k]=nil,nil
  done[k]={at=GetTime()};BT.Security.Cap(done,1024,"at")
end
function H.Drop(reason) if stats[reason] then stats[reason]=stats[reason]+1 end end
function H.Tick()
  if not context() then return end
  prune()
  local t=GetTime()
  local list={}
  for id,x in pairs(cache) do
    if allowed(x) and t-x.at<=35 and (x.advertised or 0)<3 then list[#list+1]=x end
  end
  table.sort(list,function(a,b) return a.at>b.at or (a.at==b.at and a.id>b.id) end)
  if #list>0 and t-lastAdvert>=5 then
    local ids=""
    for _,x in ipairs(list) do
      local nextIds=ids=="" and x.id or ids..","..x.id
      if #nextIds>170 then break end
      ids=nextIds
      x.advertised=(x.advertised or 0)+1
    end
    if ids~="" then C.Fleet("GH3",ids);lastAdvert=t end
  end
  local issued=0
  for _,p in pairs(pending) do
    if issued>=3 then break end
    if p.tries<3 and t>=p.next then
      local m=p.mode=="A" and 0 or mask(p)
      if p.mode=="A" or m>0 then
        p.tries=p.tries+1;p.next=t+9;issued=issued+1
        stats.requested=stats.requested+1
        C.Fleet("GR3",p.sender,p.id,p.mode,m)
        live("Requesting missing Company chat from "..p.sender)
      end
    end
  end
end
C.On("GH3",function(sender,dist,gk,ids,...)
  if not remote(dist) or select("#",...)~=0 or type(ids)~="string" or #ids>170
    or not BT.Security.Budget("chat_manifest:"..sender,18,60) then return end
  local count=0
  for id in ids:gmatch("[^,]+") do
    count=count+1;if count>8 then break end
    local k=key(sender,id)
    if valid(id) and not done[k] and not pending[k] then
      pending[k]={sender=sender,id=id,mode="A",parts={},at=GetTime(),next=GetTime()+1,tries=0}
      BT.Security.Cap(pending,128,"at")
    end
  end
end)
C.On("GR3",function(sender,dist,gk,target,id,mode,missing,...)
  if not remote(dist) or select("#",...)~=0 or not BT.IsMe(target) or not valid(id)
    or not BT.Security.Budget("chat_repair_peer:"..sender,12,60) then return end
  local x=cache[id]
  if not x or GetTime()-x.at>90 or not allowed(x) then return end
  if x.relayed and C.fromVerified~=true then return end
  local m=tonumber(missing)
  if not m or m~=math.floor(m) or m<0 or m>127 then return end
  if mode=="A" and m==0 then mode=x.compact and "C" or "L";m=nil
  elseif mode=="L" or mode=="C" then
    local parts=mode=="C" and x.compact or x.parts
    if not parts or m==0 or m>=2^#parts then return end
  else return end
  if not BT.Security.Budget("chat_repair_global",24,60)
    or not BT.Security.Allow("chat_repair_id",id,3) then return end
  if transmit(x,mode,m) then stats.repaired=stats.repaired+1 end
end)
C.On("GP3",function(sender,dist,gk,id,part,total,size,payload,...)
  if not remote(dist) or select("#",...)~=0 or not valid(id) or type(BT.Compression)~="table" then return end
  part,total,size=tonumber(part),tonumber(total),tonumber(size)
  if not part or not total or not size or part~=math.floor(part) or total~=math.floor(total) or size~=math.floor(size)
    or part<1 or part>total or total>6 or size<1 or size>600 or type(payload)~="string"
    or #payload<1 or #payload>160 or (part<total and #payload~=160) or not payload:match("^[a-zA-Z0-9()]+$") then return end
  local k=key(sender,id)
  if done[k] then return end
  local b=compact[k]
  if not b then b={parts={},total=total,size=size,n=0,at=GetTime(),verified=C.fromVerified==true};compact[k]=b;BT.Security.Cap(compact,32,"at") end
  if b.total~=total or b.size~=size or b.parts[part] then return end
  b.verified=b.verified and C.fromVerified==true
  b.parts[part]=payload;b.n=b.n+1
  H.Observe(sender,id,"C",part,total)
  if b.n~=total then return end
  compact[k]=nil
  if not BT.Security.Budget("chat_inflate:"..sender,40,60) then return end
  local body=BT.Compression.Unpack(table.concat(b.parts),size)
  if not body or body:find("%^") then return end
  local parts={}
  while #body>0 do
    local p=BT.Clip(body,120);if #p==0 then return end
    parts[#parts+1]=p;body=body:sub(#p+1)
  end
  if #parts>6 then return end
  -- Preserve the real sender, route and the weakest verification state.
  local previous=C.fromVerified
  C.fromVerified=b.verified
  for i,p in ipairs(parts) do BT.Network.ReceiveCompanyFrame(sender,dist,gk,id,tostring(i),tostring(#parts),p) end
  C.fromVerified=previous
end)
function H.Status()
  BT.Print(string.format("Company chat | sent %d | compact %d | bytes saved %d | repair requests %d | recovered %d | expired %d",
    stats.sent,stats.compact,stats.saved,stats.requested,stats.recovered,stats.expired))
  BT.Print(string.format("Company chat | repairs served %d | rate drops %d | unverified relay %d | nonmember %d",
    stats.repaired,stats.rate,stats.relay_unverified,stats.author_not_member))
  BT.Print("Company chat | compact initial delivery: "..(BT.db.chatCompactOnly and "ON (updated clients only)" or "OFF (mixed versions)"))
end
H.Stats=stats
BT.On("PLAYER_LOGIN",function()
  context()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(2,H.Tick) end
end)
BT.On("PLAYER_GUILD_UPDATE",function() context() end)

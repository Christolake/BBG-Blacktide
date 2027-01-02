local ADDON,BT=...
local PN,C=BT.PlacedNotes,BT.Comms
local S={}
BT.NoteSync=S
-- Authorship comes from WoW guild transport and the current roster, never
-- from the payload. Only original authors advertise or answer fetches.
local function active()
  return PN.Enabled() and PN.Ready() and BT.InGuild() and PN.CurrentGuild()==BT.GuildName()
end
local function member(who,dist)
  if dist~="GUILD" or not active() or BT.IsMe(who) then return end
  local row=BT.roster and BT.roster[who]
  if row and row.guid and row.guid~="" then return row.guid end
end
local function number(s,max)
  if type(s)=="string" and #s<=12 and s:match("^%d+$") then
    local v=tonumber(s)
    if v>0 and v<=max then return v end
  end
end
local function send(kind,...)
  if active() then C.NoteGuild(BT.Identity(),kind,...) end
end
local function serial(n) return n.id:match(":(%d+)$") end
local function owned(n)
  return n and n.public and n.authorGUID==PN.Actor().guid and PN.Get(n.id)==n
end
local function vote(n,voter)
  n.votes=n.votes or {}
  if not n.votes[voter] then
    n.votes[voter]=true
    BT.Tidecoin.Liked(BT.GuildName(),n.authorGUID)
  end
end
function S.Like(n)
  local guid=PN.Actor().guid
  if not active() or not guid or not n or PN.Get(n.id)~=n or not n.public or n.authorGUID==guid
    or not PN.Live(n,BT.Now()) or PN.Hidden(n,guid) then return end
  PN.RecordRead(n)
  local receipt=n.readers and n.readers[guid]
  if not receipt or receipt.liked then return end
  receipt.liked=true
  send("PNL1",n.id)
  return true
end
C.On("PNL1",function(who,dist,_,id,...)
  local voter=member(who,dist)
  if not voter or not id or select("#",...)~=0 then return end
  local n=PN.Get(id)
  if not owned(n) or voter==n.authorGUID or not PN.Live(n,BT.Now()) then return end
  if not BT.Security.Budget("pnLike:"..voter,25,60) then return end
  vote(n,voter)
  send("PNA1",id,voter)
end)
C.On("PNA1",function(who,dist,_,id,voter)
  local guid=member(who,dist)
  if not guid or voter~=PN.Actor().guid then return end
  local n=PN.Get(id)
  local r=n and n.readers and n.readers[voter]
  if n and n.authorGUID==guid and r and r.liked then r.delivered=true end
end)

local last={}
function S.Send(n)
  if not active() or not n then return end
  if not owned(n) then
    if n.deleted and n.public and BT.RealOfficerSelf() then send("PNM1",n.id,n.edited) end
    return
  end
  local now=BT.Now()
  if not n.deleted and not PN.Live(n,now) then return end
  if last[n.id] and last[n.id].rev==n.edited and now-last[n.id].at<5 then return end
  last[n.id]={rev=n.edited,at=now}
  local seq=serial(n)
  if n.deleted then send("PNX1",seq,n.edited);return end
  local raw=table.concat({n.created,n.mapID,n.x,n.y,n.radius+(n.model==198451 and .01 or n.model==243446 and .02 or 0),n.expires or 0,n.title,n.text},"\t")
  local wire=BT.Compression.Pack(raw,true)
  if not wire or #raw>2800 then return end
  local total=math.ceil(#wire/160)
  for i=1,total do
    send("PND1",seq,n.edited,#raw,i,total,wire:sub((i-1)*160+1,i*160))
  end
end
local function identify(guid,seq,rev)
  if not guid or not number(seq,999999999) or not number(rev,BT.Now()+120) then return end
  local id=guid..":"..seq
  local old=PN.Get(id)
  if old and (old.deleted or not old.public or old.edited>=tonumber(rev)) then return end
  return id
end
C.On("PNX1",function(who,dist,_,seq,rev)
  local guid=member(who,dist)
  local id=identify(guid,seq,rev)
  local old=id and PN.Get(id)
  if old then
    PN.Receive({public=true,id=id,authorGUID=guid,author=who,created=old.created,edited=tonumber(rev),deleted=true})
  end
end)
-- Moderation is a removal only. Officers cannot publish text under another name.
C.On("PNM1",function(who,dist,_,id,rev)
  if not member(who,dist) or not BT.IsOfficerName(who) or not number(rev,BT.Now()+120) then return end
  local old=PN.Get(id)
  if not old or old.deleted or not old.public then return end
  PN.Receive({public=true,id=id,authorGUID=old.authorGUID,author=old.author,created=old.created,
    edited=math.max(old.edited+1,tonumber(rev)),deleted=true})
end)
local parts={}
C.On("PND1",function(who,dist,_,seq,rev,size,i,total,chunk,...)
  local guid=member(who,dist)
  local id=identify(guid,seq,rev)
  size,i,total=number(size,2800),number(i,24),number(total,24)
  if not id or not size or not i or not total or i>total or not chunk or #chunk>160
    or select("#",...)~=0 or not BT.Security.Budget("pnData:"..guid,240,60) then return end
  local now=BT.Now()
  local key=BT.Identity()..":"..id
  local p=parts[key]
  if not p or p.expires<now or p.rev~=rev then
    local count=0
    for k,v in pairs(parts) do if v.expires<now then parts[k]=nil else count=count+1 end end
    if count>=48 then return end
    p={rev=rev,size=size,total=total,got=0,expires=now+90}
    parts[key]=p
  end
  if p.size~=size or p.total~=total or p[i] then return end
  p[i]=chunk;p.got=p.got+1
  if p.got~=total then return end
  parts[key]=nil
  local raw=BT.Compression.Unpack(table.concat(p),size)
  if not raw then return end
  local created,map,x,y,radius,expires,title,text=raw:match("^(%d+)\t(%d+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t(%d+)\t([^\t]+)\t([^\t]+)$")
  created,map,expires=number(created,tonumber(rev)),number(map,1000000),tonumber(expires)
  if not created or not map or not expires or expires>9999999999 then return end
  local r=tonumber(radius)
  if not r then return end
  local variant=math.floor((r%1)*100+.5)
  PN.Receive({model=({[0]=243438,198451,243446})[variant],public=true,id=id,authorGUID=guid,author=who,created=created,edited=tonumber(rev),
    mapID=map,x=tonumber(x),y=tonumber(y),radius=math.floor(r),expires=expires>0 and expires or nil,title=title,text=text})
end)

-- Exchange small revision lists, then request only missing or newer notes.
local advertised=0
local function advertise()
  if not active() or BT.Now()-advertised<10 then return end
  advertised=BT.Now()
  local guid=PN.Actor().guid
  local list={}
  for _,n in pairs(PN.Publications()) do
    if n.public and n.authorGUID==guid and (n.deleted or PN.Live(n,advertised)) then
      list[#list+1]=serial(n)..":"..n.edited..(n.deleted and "x" or "")
      if #list==7 then send("PNI1",table.concat(list,","));list={} end
    end
  end
  if #list>0 then send("PNI1",table.concat(list,",")) end
end
C.On("PNI1",function(who,dist,_,index)
  local guid=member(who,dist)
  if not guid or not index or not BT.Security.Budget("pnIndex:"..guid,24,60) then return end
  local need={}
  for seq,rev,deleted in index:gmatch("(%d+):(%d+)(x?)") do
    local id=identify(guid,seq,rev)
    if id and deleted=="x" then
      local old=PN.Get(id)
      if old then PN.Receive({public=true,id=id,authorGUID=guid,author=who,created=old.created,edited=tonumber(rev),deleted=true}) end
    elseif id and #need<7 then need[#need+1]=seq end
  end
  if #need>0 then send("PNR1",guid,table.concat(need,",")) end
end)
C.On("PNR1",function(who,dist,_,guid,ids)
  if not ids or not member(who,dist) or guid~=PN.Actor().guid or not BT.Security.Budget("pnReq:"..who,8,60) then return end
  local count=0
  for seq in ids:gmatch("%d+") do
    count=count+1
    if count>7 then return end
    S.Send(PN.Get(guid..":"..seq))
  end
end)
C.On("PNQ1",function(who,dist)
  local guid=member(who,dist)
  if not guid or not BT.Security.Budget("pnHello:"..guid,2,60) then return end
  advertise()
  S.RetryLikes(guid)
end)
function S.RetryLikes(guid)
  local me=PN.Actor().guid
  for _,n in pairs(PN.Publications()) do
    if n.public and (not guid or n.authorGUID==guid) and PN.Live(n,BT.Now()) then
      local r=n.readers and n.readers[me]
      if r and r.liked and not r.delivered then send("PNL1",n.id) end
    end
  end
end
local joined
function S.Sync()
  if not active() or not PN.Actor().guid then return end
  if not BT.Security.Budget("notes:sync",2,30) then return end
  joined=BT.Identity()
  S.RetryLikes()
  send("PNQ1","1")
  advertise()
end
local function start()
  if not BT.db or not BT.InGuild() then joined=nil;return end
  if joined==BT.Identity() then return end
  BT.After(12,function() if joined~=BT.Identity() then S.Sync() end end,"Notes.Sync")
end
BT.On("PLAYER_ENTERING_WORLD",start)
BT.On("PLAYER_GUILD_UPDATE",start)

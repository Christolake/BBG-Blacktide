local ADDON,BT=...
local I={}
BT.LoreInbox=I
local C=BT.Comms
local incoming={}
local sentAt=-math.huge
local MAX,CHUNK=6500,120
local function context()
  if not BT.LoreDrafts.CanCreate() or not BT.Trust.Status().active then return nil end
  return BT.Trust.Domain(),BT.Trust.Status().version
end
local function liveRank(name)
  local full=BT.Officers.Full(name)
  if not full then return nil end
  for n,m in pairs(BT.roster or {}) do
    if BT.Officers.Full(n)==full and type(m.rankIndex)=="number" and m.rankIndex>=0 and m.rankIndex<=BT.OfficerMaxRank() then return m.rankIndex end
  end
end
local function reviewer(name)
  local full=BT.Officers.Full(name)
  local rank=full and BT.Lore.Reviewers()[full]
  return rank~=nil and liveRank(full)==rank
end
function I.CanReview()
  local domain=context()
  if not domain then return false end
  local _,_,rank=GetGuildInfo("player")
  local name=BT.Officers.Full(BT.me)
  return name~=nil and BT.Lore.Reviewers()[name]==rank and rank~=nil
end
function I.CanSend(target)
  return context()~=nil and reviewer(target)
end
local function storage()
  if not I.CanReview() then return nil end
  local d,p=context()
  local me=BT.Officers.Full(BT.me)
  if not d or not me then return nil end
  BT.db.loreInbox=type(BT.db.loreInbox)=="table" and BT.db.loreInbox or {}
  local key=d..":"..p..":"..me
  if type(BT.db.loreInbox[key])~="table" then BT.db.loreInbox[key]={} end
  return BT.db.loreInbox[key]
end
local function parse(raw,sender)
  if type(raw)~="string" or #raw>MAX then return nil end
  local author,created,title,story=raw:match("^DEEDS%-DRAFT1|([^|]+)|(%d+)|([^|]+)|([^|]+)$")
  if not author or author~=BT.Officers.Full(sender) or #created>12 or #title>180 or #story>6000 or title:find("[%c|]") or story:find("[%c|]") then return nil end
  created=tonumber(created)
  if not created or created>BT.Now()+300 then return nil end
  return {author=author,created=created,title=title,story=story,raw=raw,state="pending"}
end
local function accept(raw,sender)
  local box=storage()
  local r=box and parse(raw,sender)
  if not r or liveRank(sender)==nil then return false end
  local hash=BT.Security.SHA256(raw)
  for _,v in ipairs(box) do if v.hash==hash then return true end end
  if #box>=50 then return false end
  r.hash=hash;box[#box+1]=r
  return true
end
function I.List()
  local out={}
  for i,r in ipairs(storage() or {}) do out[i]={author=r.author,title=r.title,story=r.story,raw=r.raw,state=r.state} end
  return out
end
function I.Send(raw)
  local d,p=context()
  local me=BT.Officers.Full(BT.me)
  if not d or not parse(raw,me) or GetTime()-sentAt<30 then return false end
  local targets={}
  for name in pairs(BT.Lore.Reviewers()) do
    if name==me and I.CanReview() then accept(raw,me)
    elseif I.CanSend(name) then targets[#targets+1]=name end
  end
  if #targets==0 then return I.CanReview() end
  local encoded=raw:gsub(".",function(c) return string.format("%02x",c:byte()) end)
  local total=math.ceil(#encoded/CHUNK)
  if C.PacedCount()+total*#targets>600 then return false end
  local id=BT.Security.SHA256(raw)
  sentAt=GetTime()
  local ok=true
  for _,target in ipairs(targets) do
    for i=1,total do
      if not C.Paced(target,4,"LDF",p,id,i,total,encoded:sub((i-1)*CHUNK+1,i*CHUNK)) then ok=false end
    end
  end
  return ok
end
C.On("LDF",function(sender,dist,gk,policy,id,part,total,hex)
  if dist~="WHISPER" or gk~="blacktide" or not I.CanReview() or liveRank(sender)==nil then return end
  local d,p=context()
  if not d or tonumber(policy)~=p or type(id)~="string" or #id~=64 or not id:match("^[0-9a-f]+$") then return end
  local i,n=tonumber(part),tonumber(total)
  if not i or not n or i~=math.floor(i) or n~=math.floor(n) or i<1 or n<1 or n>math.ceil(MAX*2/CHUNK) or i>n
    or type(hex)~="string" or #hex<2 or #hex>CHUNK or #hex%2~=0 or not hex:match("^[0-9a-f]+$") or (i<n and #hex~=CHUNK) then return end
  local now=GetTime()
  local count=0
  for k,v in pairs(incoming) do if v.untilAt<now or v.policy~=p then incoming[k]=nil else count=count+1 end end
  local key=sender..":"..id
  local v=incoming[key]
  if not v then
    if i~=1 or count>=8 or not BT.Security.Allow("LDF",sender,60) then return end
    v={policy=p,parts={},total=n,next=1,untilAt=now+300};incoming[key]=v
  end
  if v.total~=n or i~=v.next then return end
  v.parts[i]=hex;v.next=i+1
  if i==n then
    incoming[key]=nil
    local raw=table.concat(v.parts):gsub("..",function(c)return string.char(tonumber(c,16))end)
    if #raw<=MAX and BT.Security.SHA256(raw)==id then accept(raw,sender) end
  end
end)
BT.On("PLAYER_GUILD_UPDATE",function() incoming={} end)

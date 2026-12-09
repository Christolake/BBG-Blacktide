local ADDON,BT=...
local L={}
BT.Lore=L
-- A complete, public editorial snapshot, never Lua received from the web.
-- GM-signed scope grant + dedicated Lorekeeper-signed content. No bank, DKP,
-- policy or rank authority is conferred by this document type.
local MAX=25024
L.MaxBytes=MAX
local function context()
  if not BT.Trust then return nil end
  return BT.Trust.RaidPointsContext()
end
local function num(v,max)
  if type(v)~="string" or #v>12 or not v:match("^%d+$") then return nil end
  local n=tonumber(v)
  if n>max or string.format("%.0f",n)~=v then return nil end
  return n
end
local function hex(s,n)
  return type(s)=="string" and #s==n and s:match("^[0-9a-f]+$")
end
local function plain(s,max)
  return type(s)=="string" and #s>0 and #s<=max and not s:find("[%c|]")
end
local function grant(raw,sig,domain,epoch,historical)
  if raw:sub(1,11)=="LOREGRANT2|" then
    local d,e,p,s,i,x,roles=raw:match("^LOREGRANT2|([^|]+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)|([^|]+)$")
    e,p,s,i,x=num(e,999),num(p,999999999999),num(s,999999),num(i,999999999999),num(x,999999999999)
    if d~=domain or e~=epoch or not p or not s or s==0 or not i or not x or x<=i or x-i>90*86400 or i>BT.Now()+300
      or not hex(sig,512) or not BT.Trust.VerifyLoreGrant2(raw,sig,p,historical) then return nil end
    local rank1,historian
    if roles~="-" then
      rank1,historian=roles:match("^gm:root,rank1:([a-z0-9_%-]+),historian:([a-z0-9_%-]+)$")
      if not rank1 or #rank1>40 or #historian>40 or rank1==historian then return nil end
    end
    return {raw=raw,sig=sig,serial=s,issued=i,expires=x,key=roles,policy=p,roles=roles~="-" and {gm="root",rank1=rank1,historian=historian} or nil,v2=true}
  end
  local d,e,serial,issued,expires,key=raw:match("^LOREGRANT1|([^|]+)|(%d+)|(%d+)|(%d+)|(%d+)|([^|]+)$")
  e,serial,issued,expires=num(e,999),num(serial,999999),num(issued,999999999999),num(expires,999999999999)
  if d~=domain or e~=epoch or not serial or serial==0 or not issued or not expires or expires<=issued
    or expires-issued>90*86400 or not hex(sig,512) or not (key=="-" or hex(key,512))
    or issued>BT.Now()+300 or not BT.Trust.VerifyLoreGrant(raw,sig,key,historical) then return nil end
  return {raw=raw,sig=sig,serial=serial,issued=issued,expires=expires,key=key}
end
function L.Parse(raw,domain,epoch,serial)
  if type(raw)~="string" or #raw>MAX or raw:find("\r",1,true) or raw:sub(-1)=="\n" or raw:find("\n\n",1,true) then return nil end
  local head,body=raw:match("^([^\n]+)\n?(.*)$")
  if not head then return nil end
  local version,d,e,g,rev=head:match("^(DEEDS[12])|([^|]+)|(%d+)|(%d+)|(%d+)$")
  e,g,rev=num(e,999),num(g,999999),num(rev,999999)
  if d~=domain or e~=epoch or g~=serial or not rev or rev==0
    or raw~=head..(body~="" and "\n"..body or "") then return nil end
  local list,seen={},{}
  for row in body:gmatch("[^\n]+") do
    local id,y,m,day,title,story,map,art
    if version=="DEEDS2" then
      id,y,m,day,title,story,map,art=row:match("^([^|]+)|(%d+)|(%d+)|(%d+)|([^|]+)|([^|]+)|(%d+)|([^|]+)$")
      map=num(map,1000000)
      if not map then return nil end
    else
      id,y,m,day,title,story=row:match("^([^|]+)|(%d+)|(%d+)|(%d+)|([^|]+)|([^|]+)$")
    end
    y,m,day=num(y,9999),num(m,12),num(day,31)
    if not id or #id>96 or not id:match("^[a-z0-9][a-z0-9_-]*$") or seen[id]
      or not y or not m or not day or (m==0 and day~=0)
      or not plain(title,180) or not plain(story,6000) or #list>=100 then return nil end
    local limit=({31,29,31,30,31,30,31,31,30,31,30,31})[m]
    if day>0 and (not limit or day>limit) then return nil end
    local objectives={}
    if art and art~="-" then
      local canonical={}
      for item in art:gmatch("[^;]+") do
        local display,label=item:match("^(%d+):([^:;]+)$")
        display=num(display,10000000)
        if not display or display==0 or not plain(label,96) or #objectives>=4 then return nil end
        objectives[#objectives+1]={displayID=display,label=label}
        canonical[#canonical+1]=display..":"..label
      end
      if table.concat(canonical,";")~=art then return nil end
    end
    seen[id]=true;list[#list+1]={id=id,year=y,month=m,day=day,title=title,story=story,mapID=map or 0,objectives=objectives}
  end
  table.sort(list,function(a,b)
    if a.year~=b.year then return a.year>b.year end
    if a.month~=b.month then return a.month>b.month end
    if a.day~=b.day then return a.day>b.day end
    return a.id<b.id
  end)
  return {revision=rev,entries=list}
end
-- Wire envelope: GM signature, grant text, optional editor signature and
-- complete canonical snapshot. Grant-only envelopes carry revocations too.
local function verify(raw,domain,epoch)
  if type(raw)~="string" or #raw>MAX then return nil end
  local sig,g,tail=raw:match("^([0-9a-f]+)\n([^\n]+)\n?(.*)$")
  if not sig then return nil end
  local author=grant(g,sig,domain,epoch)
  if not author or raw~=sig.."\n"..g..(tail~="" and "\n"..tail or "") then return nil end
  local state={grant=author,revision=0,entries={},raw=raw}
  if tail~="" then
    local esig,doc=tail:match("^([0-9a-f]+)\n(.+)$")
    if author.key=="-" then return nil end
    local signed=doc
    local pub=author.key
    if author.v2 then
      -- The signed role prefix binds the approver to this exact edition.
      local role,actual=doc:match("^DEEDS-APPROVAL2|([a-z0-9]+)\n(.+)$")
      local id=role and author.roles and author.roles[role]
      pub=id and BT.Trust.LoreApproverKey(role,id,author.policy)
      if not pub then return nil end
      state.role,state.delegate,state.approverKey=role,id,pub
      doc=actual
    end
    if not hex(esig,512) or esig>=pub then return nil end
    local parsed=L.Parse(doc,domain,epoch,author.serial)
    if not parsed or not BT.Security.Verify(signed,esig,pub,"010001") then return nil end
    state.revision,state.entries=parsed.revision,parsed.entries
  end
  state.sequence=author.serial*1000000+state.revision
  return state
end
local cached
local function saved(domain,epoch)
  local all=BT.db and BT.db.lore
  return type(all)=="table" and all[domain..":"..epoch] or nil
end
local function read(domain,epoch,key)
  local old=saved(domain,epoch)
  if not old then return nil,"missing" end
  if type(old)~="table" or old.conflict then return nil,"conflict" end
  if cached and cached.domain==domain and cached.epoch==epoch and cached.key==key and cached.raw==old.raw then
    -- Current BST delegates can change; verify eligibility on policy renewal.
    if cached.policy==BT.Trust.Status().version then
      local v=cached.state
      if not v.grant.v2 or not v.role or BT.Trust.LoreApproverKey(v.role,v.delegate,v.grant.policy)==v.approverKey then return v end
      return nil,"invalid"
    end
  end
  local v=verify(old.raw,domain,epoch)
  if not v then return nil,"invalid" end
  cached={domain=domain,epoch=epoch,key=key,policy=BT.Trust.Status().version,raw=old.raw,state=v}
  return v
end
local function barrier(old,d,e)
  if type(old)~="table" or type(old.raw)~="string" or #old.raw>MAX then return nil end
  local sig,g=old.raw:match("^([0-9a-f]+)\n([^\n]+)")
  return sig and grant(g,sig,d,e,true)
end
function L.Import(raw,expected)
  local d,e,k=context()
  if not d or not BT.db then return false,"inactive" end
  local v=verify(raw,d,e)
  if not v or (expected and expected~=v.sequence) then return false,"invalid" end
  local old=saved(d,e)
  if old then
    local prior,why=read(d,e,k)
    if not prior then
      local b=barrier(old,d,e)
      if not b or v.grant.serial<=b.serial then return false,why end
      prior={grant=b,revision=0}
    end
    -- A new grant revokes/replaces previous editorial authority. Same-grant
    -- old revisions are normal lag, not evidence of counterfeit addons.
    if v.grant.serial<prior.grant.serial then return false,"older" end
    if v.grant.serial==prior.grant.serial then
      if v.grant.raw~=prior.grant.raw then old.conflict=true;cached=nil;return false,"conflict" end
      if v.revision<prior.revision then return false,"older" end
      if v.revision==prior.revision then
        if raw==prior.raw then return true,"unchanged" end
        old.conflict=true;cached=nil;return false,"conflict"
      end
    end
  end
  BT.db.lore=type(BT.db.lore)=="table" and BT.db.lore or {}
  BT.db.lore[d..":"..e]={raw=raw}
  cached={domain=d,epoch=e,key=k,policy=BT.Trust.Status().version,raw=raw,state=v}
  return true
end
function L.ImportPasted(paste)
  if type(paste)~="string" or #paste>MAX*2+6 then return false,"size" end
  if paste:sub(1,6)=="LORE1:" then
    local h=paste:sub(7)
    if #h%2~=0 or not h:match("^[0-9a-f]+$") then return false,"format" end
    paste=(h:gsub("..",function(c)return string.char(tonumber(c,16))end))
  end
  return L.Import(paste)
end
function L.View()
  local d,e,k=context()
  if not d then return nil,"inactive" end
  local v,why=read(d,e,k)
  if not v then return nil,why end
  if v.grant.key=="-" then return nil,"revoked" end
  if BT.Now()<v.grant.issued or BT.Now()>=v.grant.expires then return nil,"expired" end
  if v.revision==0 then return nil,"missing" end
  local entries={}
  for i,row in ipairs(v.entries) do
    local objectives={}
    for j,obj in ipairs(row.objectives) do objectives[j]={displayID=obj.displayID,label=obj.label} end
    entries[i]={id=row.id,year=row.year,month=row.month,day=row.day,title=row.title,story=row.story,mapID=row.mapID,objectives=objectives}
  end
  return {revision=v.revision,grant=v.grant.serial,entries=entries}
end
function L.Reviewers()
  local d,e,k=context()
  if not d then return {} end
  local v=read(d,e,k)
  if not v or not v.grant.v2 or not v.grant.roles or v.grant.policy~=BT.Trust.Status().version
    or BT.Now()<v.grant.issued or BT.Now()>=v.grant.expires then return {} end
  local out={}
  local gm=BT.Trust.LoreGMName()
  if gm then out[gm]=0 end
  for _,role in ipairs({"rank1","historian"}) do
    local pub,name=BT.Trust.LoreApproverKey(role,v.grant.roles[role],v.grant.policy)
    if pub and name then out[name]=role=="rank1" and 1 or 2 end
  end
  return out
end

function L.SyncDocument()
  local d,e,k=context()
  if not d then return nil end
  local v=read(d,e,k)
  if not v then return nil end
  -- Revocations/expired grants remain transferable replay barriers.
  return {kind="J",guild="-",policy=BT.Trust.Status().version,sequence=v.sequence,raw=v.raw}
end
function L.WantsDocument(guild,policy,sequence,hash)
  local d,e,k=context()
  if not d or guild~="-" or policy~=BT.Trust.Status().version or type(sequence)~="number"
    or sequence<1000000 or sequence>999999999999 or sequence~=math.floor(sequence) then return false end
  if not saved(d,e) then return true end
  local v,why=read(d,e,k)
  if not v then
    local b=barrier(saved(d,e),d,e)
    return b~=nil and math.floor(sequence/1000000)>b.serial
  end
  if not v or sequence<v.sequence then return false end
  if hash and sequence==v.sequence then
    if not cached.wireHash then cached.wireHash=BT.Security.SHA256(v.raw) end
    if hash==cached.wireHash then return false end
  end
  return true
end
function L.ImportDocument(raw,guild,policy,sequence)
  if not L.WantsDocument(guild,policy,sequence) then return false end
  return L.Import(raw,sequence)
end

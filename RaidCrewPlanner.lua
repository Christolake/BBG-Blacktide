local ADDON,BT=...
local P={}
BT.RaidCrewPlanner=P
local plan
local function scope()
  if not BT.RealOfficerSelf or not (BT.RaidOperatorSelf and BT.RaidOperatorSelf() or BT.RealOfficerSelf()) or not BT.ExperimentalVisible("spoils") then return end
  local domain=BT.Identity()
  local guild=BT.GuildName()
  if type(domain)=="string" and domain~="" and type(guild)=="string" and guild~="" then return domain,guild end
end
local function current()
  local d,g=scope()
  if plan and (not d or plan.domain~=d or plan.guild~=g) then plan=nil end
  return plan
end
local function realm()
  local _,r=BT.Voyages.RaidScope()
  return r
end
local function signed()
  return BT.RaidPoints.View()
end
local function key(name,r)
  if type(name)~="string" or #name>141 or name:find("[%c|]") then return nil end
  local n,rr=name:match("^([^%-]+)%-(.+)$")
  if n then return (n.."-"..rr):lower() end
  return r and (name.."-"..r):lower() or name:lower()
end
function P.Sources()
  if not scope() then return {} end
  local out,seen={},{}
  local view=signed()
  for _,m in ipairs(view and view.members or {}) do
    if not seen[m.crew] then seen[m.crew]=true;out[#out+1]={kind="signed",id=m.crew,name=m.crew} end
  end
  local teams,status=BT.GoWBridge.Teams()
  for _,t in ipairs(teams) do out[#out+1]={kind="gow",id=t.id,name=t.name} end
  return out,status
end
function P.New(kind,id)
  local d,g=scope()
  if not d then return false end
  local view=signed()
  local rows,title={},id
  local r=realm()
  local counts,wl=BT.GoWBridge.WishlistCounts()
  local byKey,ambiguous={},{}
  for _,m in ipairs(view and view.members or {}) do
    local k=key(m.main,r)
    if k then
      if byKey[k] then ambiguous[k]=true end
      byKey[k]=m
    end
  end
  if kind=="signed" then
    for _,m in ipairs(view and view.members or {}) do
      if m.crew==id then
        if #rows>=200 then return false end
        rows[#rows+1]={key=m.id,name=m.main,balance=m.balance,crew=m.crew,wishlist=counts[key(m.main,r) or ""],role="unknown",group=0,status="pending"}
      end
    end
  elseif kind=="gow" then
    local members,status,name=BT.GoWBridge.Members(id)
    if not members then return false end
    wl,title=status,name
    for _,m in ipairs(members) do
      local match=not ambiguous[m.key] and byKey[m.key]
      rows[#rows+1]={key=m.key,name=m.name.."-"..m.realm,balance=match and match.balance or nil,
        crew=match and match.crew or nil,wishlist=m.wishlist,role="unknown",group=0,status="pending"}
    end
  else return false end
  if #rows==0 then return false end
  table.sort(rows,function(a,b)return a.name:lower()<b.name:lower() end)
  plan={domain=d,guild=g,kind=kind,id=id,title=title,sequence=view and view.sequence,people=rows,wl=wl,size=40}
  return true
end
local function member(k)
  local p=current()
  if p then for _,m in ipairs(p.people) do if m.key==k then return m,p end end end
end
local roles={unknown=true,tank=true,healer=true,dps=true}
local states={pending=true,confirmed=true,standby=true,declined=true}
function P.SetRole(k,role)
  local m=member(k)
  if not m or not roles[role] then return false end
  m.role=role;return true
end
function P.SetStatus(k,status)
  local m=member(k)
  if not m or not states[status] then return false end
  m.status=status
  if status~="confirmed" then m.group=0 end
  return true
end
function P.SetSize(size)
  local p=current()
  if not p or (size~=10 and size~=20 and size~=40) then return false end
  for _,m in ipairs(p.people) do if m.group>size/5 then return false end end
  p.size=size;return true
end
function P.Assign(k,group)
  local m,p=member(k)
  if not m or type(group)~="number" or group~=math.floor(group) or group<0 or group>p.size/5 then return false end
  if group>0 then
    if m.status~="confirmed" then return false end
    local count=0
    for _,other in ipairs(p.people) do if other~=m and other.group==group then count=count+1 end end
    if count>=5 then return false end
  end
  m.group=group;return true
end
function P.Event(id)
  local p=current()
  if not p then return false end
  for _,e in ipairs(BT.Voyages.RaidEvents()) do
    if e.id==id and e.guild==p.guild and e.t>=BT.Now() then p.event={id=e.id,title=e.title,t=e.t};return true end
  end
  return false
end
function P.View()
  local p=current()
  if not p then return nil end
  local view=signed()
  local v={title=p.title,id=p.id,kind=p.kind,wl=p.wl,size=p.size,sequence=p.sequence,
    stale=p.sequence~=(view and view.sequence),people={},groups={},counts={pending=0,confirmed=0,standby=0,declined=0,tank=0,healer=0,dps=0,unknown=0},assigned=0}
  if p.event then v.event={id=p.event.id,title=p.event.title,t=p.event.t} end
  for i=1,p.size/5 do v.groups[i]=0 end
  for _,m in ipairs(p.people) do
    local row={};for k,x in pairs(m) do row[k]=x end
    if v.stale then row.balance=nil end
    v.people[#v.people+1]=row
    v.counts[m.status]=v.counts[m.status]+1
    if m.status=="confirmed" then v.counts[m.role]=v.counts[m.role]+1 end
    if m.group>0 then v.groups[m.group]=v.groups[m.group]+1;v.assigned=v.assigned+1 end
  end
  return v
end
function P.Export()
  local v=P.View()
  if not v then return nil end
  -- CSV formula injection protection for names/title from external sources.
  local function cell(value)
    local s=tostring(value or "")
    if s:match("^%s*[=+@%-]") then s="'"..s end
    return '"'..s:gsub('"','""')..'"'
  end
  local rows={"Character,Role,Status,Group,Signed crew,Snapshot DKP,Wishlist remaining,Source,Event"}
  for _,m in ipairs(v.people) do
    local values={m.name,m.role,m.status,m.group,m.crew or "",not v.stale and m.balance or "",m.wishlist or "",v.kind,v.event and v.event.title or ""}
    for i=1,#values do values[i]=cell(values[i]) end
    rows[#rows+1]=table.concat(values,",")
  end
  return table.concat(rows,"\n")
end
function P.Reset() plan=nil end

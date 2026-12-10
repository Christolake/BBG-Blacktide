local ADDON,BT=...
local G={}
BT.GoWBridge=G
-- Read-only adapter. GoW's private namespace is not accessible; use only
-- observed methods on its public global. No writes, hooks, or debug toggles.
local function plain(v,max)
  return not (issecretvalue and issecretvalue(v)) and type(v)=="string" and #v>0 and #v<=max and not v:find("[%c|]") and v or nil
end
local function call(obj,method,...)
  if type(obj)~="table" or type(obj[method])~="function" then return nil end
  local ok,v=pcall(obj[method],obj,...)
  if ok and not (issecretvalue and issecretvalue(v)) then return v end
end
local function scope()
  if not BT.Voyages or not BT.Voyages.RaidScope then return nil,"missing" end
  local guild,realm,region=BT.Voyages.RaidScope()
  if not guild then return nil,"missing" end
  local g=rawget(_G,"GuildsOfWow")
  local w=type(g)=="table" and g.Wishlists
  local d=type(w)=="table" and type(w.state)=="table" and w.state.guildWishlistData
  if type(d)~="table" or d.guild~=guild or d.guildRealmNormalized~=realm or d.guildRegionId~=region then return nil,"scope" end
  return w,d,realm
end
local function teamID(v)
  if type(v)=="number" and v>=1 and v<=9007199254740991 and v==math.floor(v) then return string.format("%.0f",v) end
  if plain(v,128) and v:match("^[%w_-]+$") then return v end
end
function G.Teams()
  local w,reason=scope()
  if not w then return {},reason end
  local raw=call(w,"GetGuildTeams")
  if type(raw)~="table" then return {},"unsupported" end
  local rows,seen={},{}
  for k,t in pairs(raw) do
    if type(k)~="number" or k<1 or k>200 or k~=math.floor(k) or type(t)~="table" then return {},"invalid" end
    local id=teamID(t.id)
    if not id or not plain(t.name,120) or seen[id] then return {},"invalid" end
    seen[id]=true;rows[#rows+1]={id=id,name=t.name}
  end
  table.sort(rows,function(a,b) return a.name==b.name and a.id<b.id or a.name<b.name end)
  return rows,#rows==0 and "empty" or "ok"
end
function G.WishlistCounts()
  local w,d,realm=scope()
  if not w then return {},d end
  if call(w,"IsWishlistDataStale")~=false then return {},"stale" end
  if type(d.wishlists)~="table" then return {},"unsupported" end
  local counts,seen={},{}
  for k,c in pairs(d.wishlists) do
    if type(k)~="number" or k<1 or k>1500 or k~=math.floor(k) or type(c)~="table" then return {},"invalid" end
    local n,r=plain(c.name,60),plain(c.realmNameNormalized,80)
    if not n or not r or n:find("-",1,true) or type(c.wishlist)~="table" then return {},"invalid" end
    local key=(n.."-"..r):lower()
    if seen[key] then return {},"invalid" end
    seen[key]=true
    local count=0
    for j,item in pairs(c.wishlist) do
      if type(j)~="number" or j<1 or j>250 or j~=math.floor(j) or type(item)~="table"
        or type(item.itemId)~="number" or item.itemId<1 or item.itemId~=math.floor(item.itemId)
        or (item.isObtained~=nil and type(item.isObtained)~="boolean") then return {},"invalid" end
      if not item.isObtained then count=count+1 end
    end
    counts[key]=count
  end
  -- GoW returns false even when its export timestamp is absent. This is
  -- a reported non-stale state, not independent proof of export freshness.
  return counts,"reported"
end
function G.Members(id)
  local w,d,realm=scope()
  if not w then return nil,d end
  local teams,status=G.Teams()
  if status~="ok" then return nil,status end
  local found
  for _,t in ipairs(teams) do if t.id==id then found=t end end
  if not found then return nil,"unknown" end
  -- Preserve original numeric/string type for GoW's exact equality check.
  local original
  local latest=call(w,"GetGuildTeams")
  if type(latest)~="table" then return nil,"unsupported" end
  local n=0
  for _,t in pairs(latest) do
    n=n+1
    if n>200 or type(t)~="table" then return nil,"invalid" end
    if teamID(t.id)==id then
      if original~=nil then return nil,"invalid" end
      original=t.id
    end
  end
  if original==nil then return nil,"unknown" end
  local raw=call(w,"BuildRosterMemberSet",original)
  if type(raw)~="table" then return nil,"unsupported" end
  local result,seen={},{}
  local counts,wl=G.WishlistCounts()
  for name,value in pairs(raw) do
    if #result>=200 or value~=true or not plain(name,141) then return nil,"invalid" end
    local n,r=name:match("^([^%-]+)%-(.+)$")
    if not plain(n,60) or not plain(r,80) or seen[name:lower()] then return nil,"invalid" end
    seen[name:lower()]=true
    result[#result+1]={name=n,realm=r,key=name:lower(),wishlist=counts[name:lower()]}
  end
  table.sort(result,function(a,b)return a.key<b.key end)
  return result,wl,found.name
end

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
-- GoW's own roster reader (its global GoWRoster) picks the guild's teams the
-- way GoW does - on Forever by ruleset, not the in-game realm - and carries
-- each team's members. Preferred when it has teams.
local function rosterTeams()
  local R=rawget(_G,"GoWRoster")
  local raw=call(R,"GetGuildTeams")
  if type(raw)~="table" or #raw==0 or #raw>200 then return nil end
  return raw
end
G.RosterTeams=rosterTeams
function G.LiveTeams()
  local roster=rosterTeams()
  if roster then
    local rows,seen={},{}
    for _,t in ipairs(roster) do
      local id,name=type(t)=="table" and teamID(t.id),type(t)=="table" and plain(t.name or t.title,120)
      if id and name and not seen[id] then seen[id]=true;rows[#rows+1]={id=id,name=name} end
    end
    table.sort(rows,function(a,b) return a.name==b.name and a.id<b.id or a.name<b.name end)
    if #rows>0 then return rows,"ok" end
  end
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
function G.LiveWishlistCounts()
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
function G.LiveMembers(id)
  local roster=rosterTeams()
  if roster then
    for _,t in ipairs(roster) do
      if type(t)=="table" and teamID(t.id)==id and type(t.members)=="table" then
        local counts,wl=G.LiveWishlistCounts()
        local result,seen={},{}
        for _,m in ipairs(t.members) do
          local n,r=type(m)=="table" and plain(m.name,60),type(m)=="table" and plain(m.realmNormalized,80)
          if n and r and #result<200 and not seen[(n.."-"..r):lower()] then
            local key=(n.."-"..r):lower()
            seen[key]=true
            result[#result+1]={name=n,realm=r,key=key,wishlist=counts[key]}
          end
        end
        table.sort(result,function(a,b) return a.key<b.key end)
        return result,wl,plain(t.name or t.title,120)
      end
    end
  end
  local w,d,realm=scope()
  if not w then return nil,d end
  local teams,status=G.LiveTeams()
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
  local counts,wl=G.LiveWishlistCounts()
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

-- A team's leaders, as its Guilds of WoW description names them ("... led by
-- Tyjin Gravespeaker and Hux Blackhorn."): GoW has no leader field, only that
-- text. Only names of that team's members count (the full name, or a first name
-- no other member shares), at most two: the leader, then the second.
-- Display only: never any authority (that is Config.spoilsTeams' leader).
function G.LeadersFromText(text, members)
  local d = plain(text, 2000)
  if not d or type(members) ~= "table" then return nil end
  local full, first = {}, {}
  for _, m in ipairs(members) do
    local n = type(m) == "table" and plain(m.name, 60) or plain(m, 60)
    if n then
      full[n:lower()] = n
      local f = n:match("^(%S+)"):lower()
      first[f] = first[f] == nil and n or false
    end
  end
  local _, stop = d:lower():find("lea?d by ")
  local rest = stop and d:sub(stop + 1):match("^[^%.;:%(%)!%?\n]+")
  if not rest then return nil end
  rest = (" " .. rest .. " "):gsub(" and ", ","):gsub(" y ", ","):gsub(" et ", ","):gsub(" e ", ","):gsub("&", ",")
  local out, seen = {}, {}
  for part in rest:gmatch("[^,]+") do
    local key = part:gsub("^%s+", ""):gsub("%s+$", ""):lower()
    local n = full[key] or first[key] or nil
    if n and not seen[n] and #out < 2 then seen[n] = true; out[#out + 1] = n end
  end
  return #out > 0 and out or nil
end
-- the leaders of the team of that name, from this client's own GoW (or nil)
function G.Leaders(name)
  if type(name) ~= "string" then return nil end
  for _, t in ipairs(rosterTeams() or {}) do
    if type(t) == "table" and plain(t.name or t.title, 120) == name then
      return G.LeadersFromText(t.description, t.members)
    end
  end
end

-- This client's own GoW first; when it holds nothing, what the Company shared
-- (GoWShare.lua: wishlists from each member, teams from an officer).
local function shared() return BT.GoWShare end
function G.Teams()
  local rows,status=G.LiveTeams()
  if status=="ok" or not shared() then return rows,status end
  local list=shared().Teams()
  if not list then return rows,status end
  local out={}
  for _,t in ipairs(list) do out[#out+1]={id=t.id,name=t.name} end
  return out,"shared"
end
function G.WishlistCounts()
  local counts,status=G.LiveWishlistCounts()
  if (status=="reported" and next(counts)) or not shared() then return counts,status end
  local out={}
  for _,w in ipairs(shared().AllWishes()) do
    if type(w.name)=="string" then
      local n=#(w.items or {})
      local realm=GetNormalizedRealmName and GetNormalizedRealmName()
      out[w.name:lower()]=n
      if type(realm)=="string" and not w.name:find("-",1,true) then out[(w.name.."-"..realm):lower()]=n end
    end
  end
  return out,next(out) and "shared" or status
end
function G.Members(id)
  local members,status,name=G.LiveMembers(id)
  if members or not shared() then return members,status,name end
  for _,t in ipairs(shared().Teams() or {}) do
    if t.id==id then
      local result={}
      for _,full in ipairs(t.members) do
        local n,r=full:match("^([^%-]+)%-(.+)$")
        if n then
          local items=shared().Wishes(n)
          result[#result+1]={name=n,realm=r,key=full:lower(),wishlist=items and #items or nil}
        end
      end
      table.sort(result,function(a,b) return a.key<b.key end)
      return result,"shared",t.name
    end
  end
  return nil,status
end

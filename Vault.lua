local ADDON,BT=...
local V,C,L,UI={},BT.Comms,BT.L,BT.UI
BT.Vault=V
-- Sequential tab reads, variant normalization and word search adapted
-- from Hack Hellfury's Guild Vault contribution (PR #74).
local function number(s,limit)
  if type(s)=="string" and #s<=10 and s:match("^%d+$") then
    local n=tonumber(s)
    if n>=1 and n<=limit then return n end
  end
end
local function safe(fn,...)
  if not fn then return end
  local ok,a,b,c=pcall(fn,...)
  if not ok or (issecretvalue and (issecretvalue(a) or issecretvalue(b) or issecretvalue(c))) then return end
  return a,b,c
end
local function scope()
  local guild,_,rank=safe(GetGuildInfo,"player")
  local guid=safe(UnitGUID,"player")
  if not BT.db or not BT.InGuild() or not guild or not guid or type(rank)~="number" or rank<0 then return end
  return BT.Identity()..":"..guid,rank
end
local function allowed(tab)
  local name,_,visible=safe(GetGuildBankTabInfo,tab)
  if name then return visible==true or visible==1 end
  -- Guild masters can inspect a selected rank in Guild Control. Never
  -- infer the rights of other ranks from that selection.
  local _,rank=scope()
  if rank==0 then return true end
  local own=safe(GetGuildBankTabPermissions,tab)
  return own==true or own==1
end
local function store()
  local key,rank=scope()
  if not key then return end
  local db=BT.db
  db.vaultTabs=db.vaultTabs or {}
  local d=db.vaultTabs[key]
  if not d or d.rank~=rank then
    d={rank=rank,tabs={}}
    db.vaultTabs[key]=d
  end
  return d.tabs
end
local function latest(tab)
  local data=store()
  if not data or not allowed(tab) then return end
  return data[tab]
end
V.Latest=latest
local function save(tab,stamp,by,slots,direct)
  local data=store()
  if not data or not allowed(tab) then return end
  local old=data[tab]
  if old and (old.at>stamp or (not direct and old.at==stamp)) then return end
  -- Only the game can originate an account-portable copy. The destination
  -- identity records both the authorization at capture and the ruleset.
  local other=direct and V.Sister()
  data[tab]={at=stamp,by=by,slots=slots,direct=direct,name=direct and safe(GetGuildBankTabInfo,tab) or nil,
    destination=other and BT.Identity(other.displayName) or nil}
  if V.Refresh then V.Refresh() end
end

-- Only commit a full response for a tab the game has loaded. A missing
-- link for an occupied slot means the item cache is still warming up.
local opened,epoch,reads=nil,0,{}
-- Keep only the item payload, never a player-supplied label or markup.
local function payload(link)
  return link:match("|H(item:[^|]+)|h") or link:match("^(item:[^|]+)$")
end
function V.ItemKey(body)
  local fields={}
  for part in (body:gsub("Player%-%d+%-%x+","")..":"):gmatch("([^:]*):") do
    fields[#fields+1]=part=="0" and "" or part
  end
  if #fields<8 then return (table.concat(fields,":"):gsub(":+$","")) end
  if fields[8]=="" and fields[9] then fields[9]="" end
  for _,i in ipairs({10,11,13}) do if fields[i] then fields[i]="" end end
  return (table.concat(fields,":"):gsub(":+$",""))
end
local function scan(tab)
  local name,_,visible=safe(GetGuildBankTabInfo,tab)
  if not name or not (visible==true or visible==1) then return end
  local out={}
  for i=1,98 do
    local icon,n,locked=GetGuildBankItemInfo(tab,i)
    if locked or (issecretvalue and (issecretvalue(icon) or issecretvalue(n))) then return end
    local link=GetGuildBankItemLink(tab,i)
    if issecretvalue and issecretvalue(link) then return end
    if icon or link or (n and n>0) then
      local body=type(link)=="string" and payload(link)
      local id=body and number(body:match("^item:(%d+)"),99999999)
      if not id or not n or n<1 or n>999999 or n~=math.floor(n) then return end
      out[#out+1]={slot=i,id=id,count=n,link=body}
    end
  end
  return out
end
-- Forever can omit the tab argument. Only one query may await an answer.
local pending
local function changed(_,tab)
  if not opened or not GetGuildBankItemInfo or not GetGuildBankItemLink then return end
  local q=pending
  tab=tab or (q and q.tab) or safe(GetCurrentGuildBankTab)
  if type(tab)~="number" or tab<1 or tab>8 or tab~=math.floor(tab) then return end
  if q and q.tab==tab then q.answered=true else q=nil end
  local ticket,session={},epoch
  reads[tab]=ticket
  local function read(attempt,empty)
    if session~=epoch or not opened or reads[tab]~=ticket or scope()~=opened then return end
    local ok,slots=pcall(scan,tab)
    if ok and slots and (#slots>0 or empty) then
      save(tab,BT.Now(),BT.me,slots,true)
    elseif attempt<3 then
      BT.After(.45,function() read(attempt+1,ok and slots and #slots==0) end)
      return
    end
    if q and pending==q then
      pending=nil
      BT.After(.12,q.advance)
    end
  end
  BT.After(.15,function() read(1) end)
end
local function close()
  opened,reads,epoch,pending=nil,{},epoch+1,nil
end
local function open()
  if opened then return end
  opened=scope()
  local session=epoch
  if not opened then return end
  local queue={}
  local function valid() return session==epoch and opened and scope()==opened end
  local function advance()
    if not valid() then return end
    local tab=table.remove(queue,1)
    if not tab then return end
    if not allowed(tab) then return advance() end
    local q={tab=tab,advance=advance}
    pending=q
    safe(QueryGuildBankTab,tab)
    BT.After(1.5,function()
      if pending==q and not q.answered then pending=nil;advance() end
    end)
  end
  local function begin(attempt)
    if not valid() then return end
    local n=safe(GetNumGuildBankTabs) or 0
    local current=safe(GetCurrentGuildBankTab)
    for tab=1,math.min(8,n) do
      if allowed(tab) then table.insert(queue,tab==current and 1 or #queue+1,tab) end
    end
    if #queue==0 and attempt<3 then BT.After(.45,function() begin(attempt+1) end)
    else advance() end
  end
  BT.After(.35,function() begin(1) end)
end
BT.On("GUILDBANKFRAME_OPENED",open)
BT.On("GUILDBANKFRAME_CLOSED",close)
BT.On("GUILDBANKBAGSLOTS_CHANGED",changed)
BT.On("PLAYER_LEAVING_WORLD",close)
for _,event in ipairs({"PLAYER_INTERACTION_MANAGER_FRAME_SHOW","PLAYER_INTERACTION_MANAGER_FRAME_HIDE"}) do
  local action=event=="PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and open or close
  BT.On(event,function(_,kind)
    if Enum and Enum.PlayerInteractionType and kind==Enum.PlayerInteractionType.GuildBanker then action() end
  end)
end

-- Only the tab request goes to GUILD. Offers and inventory are private,
-- direct whispers between peers of equal rank or raid leaders.
local function peer(who,tab)
  local key,rank=scope()
  local r=BT.roster and BT.roster[who]
  if not key or not r or not r.index or not r.full or not r.online or not allowed(tab) then return end
  local full,title,liveRank=safe(GetGuildRosterInfo,r.index)
  if full~=r.full or BT.Short(full)~=who or not liveRank or r.rankIndex~=liveRank then return end
  if liveRank==rank then return full end
  if V.Sister() and (BT.RaidTeams.IsLeaderRank(title,liveRank) or BT.IsOfficerName(who)) then return full end
end
function V.Guard(dist,target,tab)
  local key,rank=scope()
  tab=number(tab,8)
  return function()
    local current,r=scope()
    return key and key==current and rank==r and tab and allowed(tab) and
      ((dist=="GUILD" and not target) or (dist=="WHISPER" and peer(BT.Short(target),tab)==target))
  end
end
-- Inventory only. Raid leadership need not hold a team assignment.
local function sister()
  local _,name,index=safe(GetGuildInfo,"player")
  if not scope() or not (BT.RealOfficerSelf and BT.RealOfficerSelf()
    or BT.RaidTeams and BT.RaidTeams.IsLeaderRank(name,index)) then return end
  local me=BT.MyGuildCfg()
  local rules=BT.Ruleset()
  if not rules or not me or me.ruleset~=rules then return end
  local other=BT.Config.guilds[me.key=="blacktide" and "tiderises" or "blacktide"]
  if (me.key=="blacktide" or me.key=="tiderises") and other and other.ruleset==rules
    and BT.IsSisterGuild(other.displayName) then return other end
end
V.Sister=sister
-- Iron Lords outside the signed officer list must be vouched for by
-- a recent Crew report from a verified officer. Never match by first name.
local function leaders(cfg)
  if not cfg or not BT.Crew or not BT.Crew.SyncedAt then return end
  local guild=cfg.displayName
  local t,by,via=BT.Crew.SyncedAt(guild)
  if not t or t>BT.Now() or BT.Now()-t>BT.Crew.FRESH then return end
  if via then
    if not BT.IsOfficerName(via) then return end
  elseif not by or not BT.Officers.IsOfficer(guild,by) then return end
  return BT.Fleet.SisterMembers(guild)
end
local function officer(who)
  local cfg=sister()
  local o=BT.Officers
  if not cfg or not o or not who or BT.roster[who] then return end
  local members=leaders(cfg)
  local m=members and members[who]
  if m then
    if BT.RaidTeams.IsLeaderRank(m.rank,m.rankIndex) or
      (o.InTouch(who) and BT.GuildCfgByName(o.CompanyOfficerGuild(who))==cfg) then return who end
    return
  end
  if o.InTouch(who) and BT.GuildCfgByName(o.CompanyOfficerGuild(who))==cfg then return who end
end
local function remoteTabs()
  local cfg=sister()
  local tabs=cfg and store()
  if not tabs then return end
  tabs.company=tabs.company or {}
  return tabs.company
end
-- Look up the original character's slots in account SavedVariables.
-- Never promote a received or relayed snapshot into a new source.
local function carried(tab,cfg,knownMembers)
  cfg=cfg or sister()
  if not cfg then return end
  local prefix=BT.Identity(cfg.displayName)..":"
  local destination=BT.Identity()
  if prefix:find("?",1,true) or prefix==destination..":" then return end
  local best
  local members=knownMembers
  if members==nil then members=leaders(cfg) end
  for key,record in pairs(BT.db.vaultTabs or {}) do
    if key:sub(1,#prefix)==prefix then
      local d=record.tabs[tab]
      if d and d.direct and d.destination==destination and d.at<=BT.Now()
        and (not best or d.at>best.at) then
        local m=members and members[d.by]
        if not members or (m and (BT.RaidTeams.IsLeaderRank(m.rank,m.rankIndex)
          or BT.Officers.IsOfficer(cfg.displayName,d.by))) then best=d end
      end
    end
  end
  return best
end
local function remoteSnapshot(tab,tabs,cfg,members)
  if not tabs then return end
  local own=carried(tab,cfg,members)
  if own and (not tabs[tab] or own.at>=tabs[tab].at) then return own end
  return tabs[tab]
end
function V.Remote(tab)
  return remoteSnapshot(tab,remoteTabs())
end

-- An alt answers a fellow leader in its current guild about the OTHER
-- bank. Check the live guild row rather than the current bank's tab ACL.
local function localLeader(who)
  local row=BT.roster and BT.roster[who]
  if not row or not row.online or not row.index or not row.full or who==BT.me or not sister() then return end
  local full,title,index=safe(GetGuildRosterInfo,row.index)
  if full==row.full and index and index==row.rankIndex and BT.Short(full)==who
    and (BT.RaidTeams.IsLeaderRank(title,index) or BT.IsOfficerName(who)) then return full end
end
function V.AltGuard(target,kind,msg)
  local key,rank=scope()
  local t,rules,source=msg:match("^[^^]+%^[^^]+%^([1-8])%^([A-Z]+)%^([a-z]+)%^")
  local tab=tonumber(t)
  local sending=kind=="YO3" or kind=="YD3"
  local original=sending and tab and carried(tab)
  return function()
    local k,r=scope()
    local cfg=sister()
    if not cfg or not key or k~=key or r~=rank or not tab or not target or cfg.key~=source
      or cfg.ruleset~=rules or localLeader(BT.Short(target))~=target then return false end
    return not sending or (original and carried(tab)==original)
  end
end
function V.CrossGuard(target,kind,msg)
  local key,rank=scope()
  local t,rules=msg:match("^[^^]+%^[^^]+%^([1-8])%^([A-Z]+)%^")
  local tab=tonumber(t)
  local sending=kind=="XO2" or kind=="XD2"
  local original=sending and tab and latest(tab)
  return function()
    local k,r=scope()
    local cfg=sister()
    if not key or key~=k or rank~=r or not tab or not cfg or rules~=cfg.ruleset or not officer(target) then return false end
    return not sending or (original and original.direct and latest(tab)==original)
  end
end
local function contact(who,tab,cross)
  if cross=="alt" then return localLeader(who) end
  if cross then return officer(who) end
  return peer(who,tab)
end
local function listen(kind,fn)
  C.On("V"..kind.."1",function(who,dist,_,...)
    fn(false,who,dist,...)
  end)
  C.On("Y"..kind.."3",function(who,dist,gk,t,rules,source,...)
    local cfg=sister()
    if dist=="WHISPER" and cfg and cfg.key==source and BT.MyGuildCfg().key==gk
      and cfg.ruleset==rules and localLeader(who) then fn("alt",who,dist,t,...) end
  end)
  C.On("X"..kind.."2",function(who,dist,gk,t,rules,...)
    local cfg=sister()
    if dist=="WHISPER" and cfg and cfg.key==gk and cfg.ruleset==rules and officer(who) then
      fn(true,who,dist,t,...)
    end
  end)
end
local function whisper(target,cross,kind,tab,...)
  if cross=="alt" then C.Whisper(target,"Y"..kind.."3",tab,BT.Ruleset(),sister().key,...)
  elseif cross then C.Whisper(target,"X"..kind.."2",tab,BT.Ruleset(),...)
  else C.Whisper(target,"V"..kind.."1",tab,...) end
end
local function offerable(who,tab,cross)
  local to=contact(who,tab,cross)
  if cross=="alt" and to then return to,carried(tab) end
  local data=to and latest(tab)
  if data and data.direct and data.by==BT.me then return to,data end
end
local request,serial,last=nil,0,{}
function V.Request(tab,cross)
  cross=not not cross
  local slot=cross and -tab or tab
  local key=scope()
  if not key or (cross and not sister()) or (not cross and not allowed(tab)) or (last[slot] and GetTime()-last[slot]<8) then return end
  last[slot]=GetTime()
  serial=serial+1
  local req={cross=cross,tab=tab,key=key,id=tostring(serial),untilTime=GetTime()+45,parts={}}
  request=req
  if not cross then C.Broadcast("VQ1",tab,req.id) return end
  for who,row in pairs(BT.roster or {}) do
    if row.online and (BT.RaidTeams.IsLeaderRank(row.rank,row.rankIndex) or BT.IsOfficerName(who)) then
      local to=localLeader(who)
      if to then whisper(to,"alt","Q",tab,req.id) end
    end
  end
  local sent,online={},{}
  for who,m in pairs(leaders(sister()) or {}) do
    if m.online and BT.RaidTeams.IsLeaderRank(m.rank,m.rankIndex) then online[#online+1]=who end
  end
  for _,names in ipairs({BT.Officers.SisterInTouch(),BT.Fleet.SisterOfficersOnline(),online}) do
    for _,who in ipairs(names) do
      if not sent[who] and officer(who) then
        sent[who]=true
        whisper(who,true,"Q",tab,req.id)
      end
    end
  end
end
listen("Q",function(cross,who,dist,t,id,...)
  local tab=number(t,8)
  if dist~=(cross and "WHISPER" or "GUILD") or not tab or not number(id,99999999) or select("#",...)~=0 then return end
  local to,data=offerable(who,tab,cross)
  if to and data and BT.Security.Budget("vaultQ:"..who,10,60) then
    if cross=="alt" then whisper(to,cross,"O",tab,id,data.at,data.by)
    else whisper(to,cross,"O",tab,id,data.at) end
  end
end)
local function expected(cross,who,dist,t,id,stamp)
  local q=request
  if not q or q.cross~=(not not cross) or dist~="WHISPER" or q.id~=id or q.tab~=number(t,8) or q.key~=scope()
    or GetTime()>q.untilTime or not contact(who,q.tab,cross) then return end
  local at=number(stamp,BT.Now())
  local old
  if cross then old=V.Remote(q.tab) else old=latest(q.tab) end
  if at and (not old or at>old.at) then return q,at end
end
listen("O",function(cross,who,dist,t,id,stamp,...)
  local author
  if cross=="alt" then
    author=...
    if select("#",...)~=1 or not author or author=="" or BT.Security.CleanName(author,64)~=author then return end
  elseif select("#",...)~=0 then return end
  local q,at=expected(cross,who,dist,t,id,stamp)
  if not q or (q.at and q.at>=at) then return end
  q.route,q.author=cross,author
  q.by,q.at,q.parts,q.total=who,at,{},nil
  BT.After(.8,function()
    if request~=q or q.at~=at or not expected(cross,who,dist,t,id,stamp) then return end
    whisper(contact(who,q.tab,cross),cross,"R",q.tab,id,at)
  end)
end)
listen("R",function(cross,who,dist,t,id,stamp,...)
  local tab=number(t,8)
  if dist~="WHISPER" or not tab or not number(id,99999999) or select("#",...)~=0 then return end
  local to,data=offerable(who,tab,cross)
  if not to or not data or tostring(data.at)~=stamp or not BT.Security.Budget("vaultR:"..who,8,60)
    or not BT.Security.Budget("vaultTotal",20,60) then return end
  local chunks={""}
  for _,v in ipairs(data.slots) do
    local row=v.slot..":"..v.id..":"..v.count..","
    if #chunks[#chunks]+#row>150 then chunks[#chunks+1]="" end
    chunks[#chunks]=chunks[#chunks]..row
  end
  for i,body in ipairs(chunks) do
    if body=="" then body="-" end
    if cross=="alt" then C.Paced(to,3,"YD3",tab,BT.Ruleset(),sister().key,id,stamp,i,#chunks,body)
    elseif cross then C.Paced(to,3,"XD2",tab,BT.Ruleset(),id,stamp,i,#chunks,body)
    else C.Paced(to,3,"VD1",tab,id,stamp,i,#chunks,body) end
  end
end)
listen("D",function(cross,who,dist,t,id,stamp,i,total,body,...)
  local q,at=expected(cross,who,dist,t,id,stamp)
  i,total=number(i,16),number(total,16)
  if not q or q.route~=cross or who~=q.by or at~=q.at or not i or not total or i>total or (q.total and q.total~=total)
    or not body or #body>150 or select("#",...)~=0 then return end
  q.parts[i],q.total=body,total
  for j=1,total do if not q.parts[j] then return end end
  local raw=table.concat(q.parts)
  local slots,pos,prev={},1,0
  if raw=="-" and total==1 then raw="" end
  while pos<=#raw do
    local a,b,s,item,n=raw:find("(%d+):(%d+):(%d+),",pos)
    s,item,n=number(s,98),number(item,99999999),number(n,999999)
    if a~=pos or not s or s<=prev or not item or not n then return end
    slots[#slots+1]={slot=s,id=item,count=n}
    pos,prev=b+1,s
  end
  request=nil
  if cross then
    local tabs=remoteTabs()
    if tabs then tabs[q.tab]={at=at,by=q.author or who,via=q.author and who or nil,slots=slots} V.Refresh() end
  else save(q.tab,at,who,slots,false) end
end)

function V.Check()
  local missing={}
  for _,name in ipairs({"GetNumGuildBankTabs","GetGuildBankTabInfo","QueryGuildBankTab",
      "GetGuildBankItemInfo","GetGuildBankItemLink","GetCurrentGuildBankTab"}) do
    if type(_G[name])~="function" then missing[#missing+1]=name end
  end
  BT.Print(L.vault_title.." · "..(#missing==0 and "API OK" or BT.Lf("vault_api",table.concat(missing,", "))))
end

-- Cache only local item metadata. Ownership, rank and tab access are
-- checked afresh on every search. Never broadcast searches or item links.
local indexes=setmetatable({},{__mode="k"})
local function index(snapshot)
  local items=indexes[snapshot]
  if items then return items end
  items={}
  local complete=true
  for _,slot in ipairs(snapshot.slots) do
    local key=slot.link and V.ItemKey(slot.link) or "id:"..slot.id
    local row=items[key]
    if not row then
      local name=safe(C_Item and C_Item.GetItemInfo or GetItemInfo,slot.link or slot.id)
      if not name then complete=false end
      row={key=key,id=slot.id,link=slot.link,name=name or tostring(slot.id),count=0}
      items[key]=row
    end
    row.count=row.count+slot.count
  end
  if complete then indexes[snapshot]=items end
  return items
end
-- Class IDs are language independent. Prefer the instant API and retry
-- uncached metadata on the next visible refresh, without querying the bank.
local categories={"all","consumables","quests","enchants","equipment","materials","recipes","other"}
local function classify(id)
  local instant=C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  local class,sub
  if instant then
    local ok,_,_,_,_,_,c,s=pcall(instant,id)
    if ok then class,sub=c,s end
  end
  if type(class)~="number" then
    local info=C_Item and C_Item.GetItemInfo or GetItemInfo
    if info then
      local ok,_,_,_,_,_,_,_,_,_,_,_,c,s=pcall(info,id)
      if ok then class,sub=c,s end
    end
  end
  if type(class)~="number" then return end
  if class==8 or (class==0 and sub==6) or (class==7 and sub==12) or (class==9 and sub==8) then return "enchants" end
  if class==0 then return "consumables" end
  if class==12 then return "quests" end
  if class==2 or class==4 then return "equipment" end
  if class==7 or class==5 or class==3 then return "materials" end
  if class==9 then return "recipes" end
  return "other"
end
function V.Search(query,category)
  local words,rows,groups,totals={},{},{},{}
  for word in query:lower():gmatch("%S+") do words[#words+1]=word end
  local cfg=sister()
  local function collect(snapshot,guild,t)
    if not snapshot then return end
    local location=guild.." · "..BT.Lf("vault_tab",t)..(snapshot.name and " "..snapshot.name or "")
    for key,item in pairs(index(snapshot)) do
      local text=(item.name.." "..location.." "..item.id):lower()
      if category and not item.category then item.category=classify(item.id) end
      local fits=not category or (type(category)=="table" and category[item.category or "other"]) or (item.category or "other")==category
      for _,word in ipairs(words) do if not text:find(word,1,true) then fits=false;break end end
      if fits then
        local row=groups[key]
        if not row then
          row={id=item.id,link=item.link,name=item.name,count=0,sources={},key=key}
          rows[#rows+1]=row
          groups[key]=row
        end
        local totalsForID=totals[item.id] or {}
        totals[item.id]=totalsForID
        totalsForID[guild]=(totalsForID[guild] or 0)+item.count
        row.bankTotals=totalsForID
        row.count=row.count+item.count
        row.sources[#row.sources+1]={location=location,count=item.count,at=snapshot.at,by=snapshot.by}
      end
    end
  end
  local guild=safe(GetGuildInfo,"player")
  if not guild then return rows end
  local tabs=store()
  if not tabs then return rows end
  local members=cfg and leaders(cfg) or false
  for t=1,8 do
    if tabs[t] and allowed(t) then collect(tabs[t],guild,t) end
    if cfg then collect(remoteSnapshot(t,tabs.company or {},cfg,members),cfg.displayName,t) end
  end
  table.sort(rows,function(a,b)
    if a.name==b.name then return a.key<b.key end
    return a.name<b.name
  end)
  return rows
end

local win,title,status,bank,search,category
local resultPage,pageCount=1,1
local cells,tab,cross,focus={},1,false,1
local function inspect(i)
  local cell=cells[i]
  cells[focus].ring:Hide()
  focus=i
  cell.ring:Show()
  GameTooltip:Hide()
  if cell.item then
    GameTooltip:SetOwner(cell,"ANCHOR_RIGHT")
    local item=cell.item
    GameTooltip:SetHyperlink(item.link or "item:"..item.id)
    if item.sources then
      if not item.link then GameTooltip:AddLine(L.vault_id_only,1,.75,.32) end
      for guild,total in pairs(item.bankTotals) do
        GameTooltip:AddDoubleLine(guild.." · ID "..item.id,tostring(total),1,.84,.48,1,1,1)
      end
      for _,source in ipairs(item.sources) do
        GameTooltip:AddDoubleLine(source.location,tostring(source.count),1,.84,.48,1,1,1)
        GameTooltip:AddLine(BT.Lf("vault_from",date("%Y-%m-%d %H:%M",source.at),source.by),.8,.8,.8)
      end
      GameTooltip:Show()
    end
  end
end
local function createSlot(parent,i)
  local cell=CreateFrame("Button",nil,parent)
  cell:SetSize(39,39)
  local col,row=math.floor((i-1)/7),(i-1)%7
  cell:SetPoint("TOPLEFT",6+col*43+math.floor(col/2)*3,-75-row*43)
  local bg=cell:CreateTexture(nil,"BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(.035,.026,.045,.94)
  cell.icon=cell:CreateTexture(nil,"ARTWORK")
  cell.icon:SetPoint("TOPLEFT",1,-1)
  cell.icon:SetPoint("BOTTOMRIGHT",-1,1)
  cell.icon:SetTexCoord(.07,.93,.07,.93)
  cell.border=cell:CreateTexture(nil,"BORDER")
  cell.border:SetAllPoints()
  local shade=cell:CreateTexture(nil,"OVERLAY")
  shade:SetPoint("BOTTOMLEFT",1,1);shade:SetPoint("BOTTOMRIGHT",-1,1)
  shade:SetHeight(2);shade:SetColorTexture(0,0,0,.32)
  -- The rim and icon need separate masks to preserve a one-pixel inset.
  if cell.CreateMaskTexture and cell.icon.AddMaskTexture then
    local path="Interface\\AddOns\\"..ADDON.."\\Media\\vaultSlotMask"
    local function rounded(texture,anchor)
      local mask=cell:CreateMaskTexture()
      if mask and mask:SetTexture(path,"CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")~=false then
        mask:SetAllPoints(anchor)
        texture:AddMaskTexture(mask)
      end
    end
    rounded(bg,cell)
    rounded(cell.border,cell)
    rounded(cell.icon,cell.icon)
    shade:Hide()
  end
  cell.count=UI.Text(cell,"NumberFontNormal")
  cell.count:SetPoint("BOTTOMRIGHT",-3,2)
  cell.count:SetShadowColor(0,0,0,1);cell.count:SetShadowOffset(1,-1)
  cell.ring=cell:CreateTexture(nil,"OVERLAY")
  cell.ring:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
  cell.ring:SetBlendMode("ADD")
  cell.ring:SetPoint("CENTER")
  cell.ring:SetSize(65,65)
  cell.ring:Hide()
  cell:SetScript("OnEnter",function() inspect(i) end)
  cell:SetScript("OnLeave",function() cell.ring:Hide() GameTooltip:Hide() end)
  cells[i]=cell
end
local shown
function V.Refresh(reset)
  if not win or not win:IsShown() then return end
  local cfg=sister()
  if cross and not cfg then cross=false tab=1 reset=true end
  local snapshot,name
  if cross then snapshot=V.Remote(tab)
  else snapshot=latest(tab) name=safe(GetGuildBankTabInfo,tab) end
  bank:SetLabel((cross and cfg.displayName or BT.GuildName() or "-")..(cfg and "  >" or ""))
  local tabLabel=BT.Lf("vault_tab",tab)
  title:SetText(tabLabel..(name and name~="" and name~=tabLabel and "  "..name or ""))
  local caption=cross and L.vault_wait or (scope() and allowed(tab) and L.vault_missing or L.vault_locked)
  if snapshot then
    caption=BT.Lf("vault_from",date("%Y-%m-%d %H:%M",snapshot.at),snapshot.by)
    if snapshot.via then caption=caption.."  ("..BT.Lf("vault_via",snapshot.via)..")" end
    if #snapshot.slots==0 then caption=caption.."   "..L.vault_empty end
  end
  status:SetText(caption)
  local query=search:GetText()
  local results=(category or query:find("%S")) and V.Search(query,category)
  if results then
    pageCount=math.max(1,math.ceil(#results/98))
    resultPage=math.min(resultPage,pageCount)
    title:SetText(resultPage.." / "..pageCount)
    local names={}
    for _,key in ipairs(categories) do
      if category and category[key] then names[#names+1]=L["vault_"..key] end
    end
    status:SetText(BT.Lf("vault_results",#results)..(#names>0 and "  -  "..table.concat(names,", ") or ""))
    bank:SetLabel(L.clear)
  end
  if reset or (not results and shown~=snapshot) then
    if GameTooltip:IsOwned(cells[focus]) then GameTooltip:Hide() end
    cells[focus].ring:Hide()
    focus,shown=1,snapshot
  end
  local slots={}
  if results then
    for i=1,98 do slots[i]=results[(resultPage-1)*98+i] end
  elseif snapshot then
    for _,item in ipairs(snapshot.slots) do slots[item.slot]=item end
  end
  for i,cell in ipairs(cells) do
    local item=slots[i]
    cell.item=item
    cell.icon:SetShown(item~=nil)
    cell.count:SetText(item and item.count>1 and tostring(item.count) or "")
    local r,g,b=.18,.15,.19
    if item then
      local _,_,quality=safe(C_Item and C_Item.GetItemInfo or GetItemInfo,item.id)
      local color=ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
      if color and quality~=1 then r,g,b=color.r,color.g,color.b else r,g,b=.62,.56,.49 end
      cell.icon:SetTexture(safe(C_Item and C_Item.GetItemIconByID or GetItemIcon,item.id) or 134400)
    end
    cell.border:SetColorTexture(r,g,b,item and .48 or .18)
  end
  if results and GameTooltip:IsOwned(cells[focus]) then inspect(focus) end
end
local function switch(step)
  if category or search:GetText():find("%S") then
    resultPage=(resultPage-1+step)%pageCount+1
    V.Refresh(step~=0)
    return
  end
  local n=not cross and safe(GetNumGuildBankTabs) or 0
  tab=(tab-1+step)%(n>0 and math.min(8,n) or 8)+1
  V.Refresh(step~=0)
  V.Request(tab,cross)
end
local function changeBank()
  if category or search:GetText():find("%S") then
    category=nil;resultPage=1;search:SetText("");search:ClearFocus();V.Refresh(true);return
  end
  if not sister() then return end
  cross,tab=not cross,1
  switch(0)
end
function V.Open()
  BT.Main.OpenTab("vault")
end

-- Build the grid only on the first visit. The main window owns focus and Back.
function V.Build()
  local panel=CreateFrame("Frame")
  panel.hintKey="vault_tab_hint"
  function panel.OnShowTab()
    if win then switch(0);return end
    win=panel
    local c=CreateFrame("Frame",nil,panel)
    c:SetSize(626,416)
    c:SetPoint("TOP",0,-8)
    bank=UI.Button(c,194,26,nil,changeBank)
    bank:SetPoint("TOPLEFT",6,0)
    title=UI.Text(c,BT.Font("GameFontNormal"))
    title:SetPoint("TOPLEFT",246,-6)
    title:SetWidth(198)
    status=UI.Text(c,BT.Font("GameFontHighlightSmall"))
    status:SetPoint("TOPLEFT",6,-38)
    status:SetWidth(614)
    for _,step in ipairs({-1,1,0}) do
      local button=UI.Button(c,step==0 and 130 or 32,26,nil,function() switch(step) end)
      button:SetPoint("TOPLEFT",step==-1 and 210 or step==1 and 448 or 490,0)
      button:SetLabel(step==-1 and "<" or step==1 and ">" or L.vault_refresh)
    end
    for i=1,98 do createSlot(c,i) end
    search=UI.EditBox(c,614,26)
    search:SetPoint("TOPLEFT",6,-384)
    search:SetMaxLetters(80)
    local function toggle(key)
      if not key or key=="all" then
        category=nil
      else
        category=category or {}
        if category[key] then category[key]=nil else category[key]=true end
        local n=0
        for _ in pairs(category) do n=n+1 end
        if n==0 or n==#categories-1 then category=nil end
      end
      resultPage=1
      V.Refresh(true)
    end
    UI.Placeholder(search,"vault_search",function()
      local options={}
      for _,key in ipairs(categories) do
        options[#options+1]={text=L["vault_"..key],keepOpen=true,
          isChecked=function() return (category==nil and key=="all") or (category~=nil and category[key]==true) end,
          onClick=function() toggle(key) end}
      end
      return options
    end,nil,function() toggle(nil) end)
    local generation=0
    search:SetScript("OnTextChanged",function()
      generation=generation+1
      local token=generation
      resultPage=1
      if search:GetText()=="" then V.Refresh(true);return end
      BT.After(.18,function() if token==generation then V.Refresh(true) end end)
    end)
    panel.onAction=function(action)
      if action=="LTRIG" then switch(-1)
      elseif action=="RTRIG" then switch(1)
      elseif action=="ACCEPT" then search:SetFocus()
      elseif action=="ALT" then changeBank()
      elseif action=="ALT2" then switch(0)
      elseif action=="LEFT" then inspect(math.max(1,focus-7))
      elseif action=="RIGHT" then inspect(math.min(98,focus+7))
      elseif action=="UP" then inspect(math.max(1,focus-1))
      elseif action=="DOWN" then inspect(math.min(98,focus+1)) end
    end
    win:HookScript("OnHide",function()
      category=nil;resultPage=1;search:ClearFocus();search:SetText("")
      if GameTooltip:IsOwned(cells[focus]) then GameTooltip:Hide() end
    end)
    local elapsed=0
    win:HookScript("OnUpdate",function(_,dt)
      elapsed=elapsed+dt
      if elapsed>=2 then elapsed=0 V.Refresh() end
    end)
    switch(0)
  end
  return panel
end

local _,BT=...
-- Local memories only. Never use Company transport, roster or chat as a source.
local J={revision=0}
BT.Journal=J
local function book()
  local id=BT.U(UnitGUID,"player")
  if not BT.db or type(id)~="string" or id=="" then return end
  BT.db.travelDiaries=BT.db.travelDiaries or {}
  local books=BT.db.travelDiaries
  books[id]=books[id] or {days={}}
  return books[id]
end
local function plain(s)
  if type(s)=="string" and s~="" and #s<=220 and not s:find("[%c|]") then return s end
end
local function place()
  return plain(BT.U(GetSubZoneText)) or plain(BT.U(GetRealZoneText)) or plain(BT.U(GetZoneText))
end
-- Negative keys are instance IDs, never client UiMapIDs. Preserve the
-- instance even when no optional map provider is loaded this session.
local function instance()
  local name,kind,_,_,_,_,_,id=GetInstanceInfo()
  if issecretvalue and (issecretvalue(kind) or issecretvalue(id)) then return end
  if (kind=="party" or kind=="raid") and type(id)=="number" and id>0 then return -id end
end
local function position()
  if GetInstanceInfo then
    local id=BT.U(instance)
    if id then
      local art=BT.LoreArt
      if art and art.InstancePosition then
        local ok,x,y=pcall(art.InstancePosition,-id)
        if ok and x and y then return id,x,y end
      end
      return id
    end
  end
  local api=BT.PlacedNotes and BT.PlacedNotes.api
  if api and api.PlayerMapPosition then
    local ok,id,x,y=pcall(api.PlayerMapPosition)
    if ok and type(id)=="number" and type(x)=="number" and type(y)=="number"
      and x>=0 and x<=1 and y>=0 and y<=1 then return id,x,y end
  end
  return BT.U(C_Map and C_Map.GetBestMapForUnit,"player")
end

-- A bounded, character-local trail. Negative coordinates start a new stroke.
local lastPoint
local function sample(d,id,x,y,now)
  if not id or not x then lastPoint=nil;return end
  local prev=lastPoint
  local stroke=prev and prev.day==d and prev.id==id and now-prev.at<=12
    and math.abs(x-prev.x)+math.abs(y-prev.y)<.085
  if stroke and (x-prev.x)^2+(y-prev.y)^2<.000009 then
    prev.at=now
    return
  end
  d.trail=d.trail or {}
  if #d.trail>=1200 then return end
  local code=1+math.floor(x*10000+.5)*10001+math.floor(y*10000+.5)
  d.trail[#d.trail+1]=stroke and code or -code
  if not stroke then
    d.maps=d.maps or {}
    d.maps[#d.trail]=id
  end
  lastPoint={day=d,id=id,x=x,y=y,at=now}
end
local function record(kind,value,extra)
  local b=book()
  if not b or b.paused then return end
  local where=place()
  if kind=="place" and not where then return end
  local day=date("%Y-%m-%d")
  local first=b.days[1]
  if not first or first.id~=day then
    first={id=day,events={}}
    table.insert(b.days,1,first)
    if #b.days>90 then table.remove(b.days) end
  end
  local events=first.events
  local now=BT.Now()
  local map,x,y=position()
  sample(first,map,x,y,now)
  for i=#events,1,-1 do
    local e=events[i]
    if kind=="foe" and e.kind=="loot" and e.source and e.source==extra.npc then break end
    if e.kind==kind and e.value==value and e.place==where and e.mapID==map then
      if kind=="foe" and now-(e.last or e.at)<300 then
        e.count=(e.count or 1)+1;e.last=now;e.npc=e.npc or extra.npc
        J.revision=J.revision+1
        return
      end
      if kind=="place" or now-e.at<10 then return end
    end
  end
  if #events>=100 then return end
  local e=extra or {}
  e.kind,e.value,e.place,e.at,e.time=kind,value,where,now,date("%H:%M")
  if type(map)=="number" and map~=0 then
    e.mapID=map
    if map<0 then e.instance=plain(BT.U(GetInstanceInfo)) end
    if x then
      e.x=math.floor(x*10000+.5)/10000
      e.y=math.floor(y*10000+.5)/10000
      if first.trail and #first.trail<1200 then e.point=#first.trail end
    end
  end
  events[#events+1]=e
  J.revision=J.revision+1
  return e
end
local function arrival() record("place") end
BT.On("PLAYER_ENTERING_WORLD",function() lastPoint=nil;arrival() end)
for _,event in ipairs({"ZONE_CHANGED","ZONE_CHANGED_INDOORS","ZONE_CHANGED_NEW_AREA"}) do
  BT.On(event,arrival)
end
BT.On("PLAYER_LOGIN",function()
  if not C_Timer or not C_Timer.NewTicker then return end
  local function tick()
    local b=book()
    if not b or b.paused then return end
    local d=b.days[1]
    if not d then return end
    if d.id~=date("%Y-%m-%d") then arrival();return end
    local id,x,y=position()
    if id then
      d.seconds=d.seconds or {}
      d.seconds[id]=(d.seconds[id] or 0)+3
    end
    sample(d,id,x,y,BT.Now())
  end
  C_Timer.NewTicker(3,function()
    local start=BT.PerfStart and BT.PerfStart()
    tick()
    if start then BT.PerfEnd("Journal",start) end
  end)
end)
local target
local function creature(guid)
  return type(guid)=="string" and tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
end
BT.On("PLAYER_TARGET_CHANGED",function()
  local guid=BT.U(UnitGUID,"target")
  if type(guid)=="string" and guid:match("^Creature%-") then
    local id=creature(guid)
    target={npc=id,name=plain(BT.U(UnitName,"target"))}
  end
end)
-- A loot window proves the source, not that an item was received. Wait for
-- the game's personal loot line before adding any memory.
local drops={}
local function inspectLoot()
  drops={}
  local b=book()
  if not b or b.paused then return end
  for slot=1,math.min(40,BT.U(GetNumLootItems) or 0) do
    local link=BT.U(GetLootSlotLink,slot)
    local id=link and tonumber(link:match("item:(%d+)"))
    if id then
      local npc=creature(BT.U(GetLootSourceInfo,slot))
      if drops[id] and drops[id].npc~=npc then npc=nil end
      drops[id]={npc=npc,at=BT.Now()}
    end
  end
end
BT.On("LOOT_READY",inspectLoot)
BT.On("LOOT_OPENED",inspectLoot)
local function itemInfo(id)
  local info=C_Item and C_Item.GetItemInfo or GetItemInfo
  if info then
    local name,_,quality,_,_,_,_,_,_,icon,_,class=info(id)
    return name,quality,icon,class
  end
end
function J.Loot(id,msg)
  local b=book()
  if not b or b.paused then return end
  local ok,name,quality,icon,class=pcall(itemInfo,id)
  if not ok or (issecretvalue and (issecretvalue(quality) or issecretvalue(name))) then return end
  local d=b.days[1]
  local drop=drops[id]
  if drop and BT.Now()-drop.at>60 then drop=nil end
  drops[id]=nil
  local foe,kills=nil,0
  if drop and drop.npc and d and d.id==date("%Y-%m-%d") then
    for _,e in ipairs(d.events) do
      if e.kind=="foe" and e.npc==drop.npc then foe=e.value;kills=kills+(e.count or 1) end
      if e.kind=="loot" and e.value==id and e.source==drop.npc then kills=0 end
    end
  end
  if not quality then
    local hex=msg:match("|cff(%x%x%x%x%x%x)|Hitem:")
    quality=hex and ({["1eff00"]=2,["0070dd"]=3,a335ee=4,ff8000=5})[hex:lower()]
  end
  if not quality or (quality<2 and class~=12 and kills<5) then return end
  name=plain(name) or plain(msg:match("|h%[(.-)%]|h"))
  if not name then return end
  b.firstLoot=b.firstLoot or {}
  local first=quality>=2 and quality<=5 and not b.firstLoot[quality]
  local e=record("loot",id,{item=name,quality=quality,icon=type(icon)=="number" and icon or nil,
    first=first or nil,source=drop and drop.npc or nil,foe=kills>0 and foe or nil,kills=kills})
  if first and e then b.firstLoot[quality]=true end
end
-- Match the localized client prefix up to the XP amount, including numbered placeholders.
BT.On("CHAT_MSG_COMBAT_XP_GAIN",function(_,msg)
  if (issecretvalue and issecretvalue(msg)) or type(msg)~="string" then return end
  local fmt=(COMBATLOG_XPGAIN_FIRSTPERSON or ""):gsub("%%(%d+)%$","%%")
  local lead,sep=fmt:match("^(.-)%%s(.-)%%d")
  if not lead or sep=="" or msg:sub(1,#lead)~=lead then return end
  local at=msg:find(sep,#lead+1,true)
  local name=at and plain(msg:sub(#lead+1,at-1))
  if name then record("foe",name,{npc=target and name==target.name and target.npc or nil}) end
end)
BT.On("PLAYER_LEVEL_UP",function(_,level)
  if not (issecretvalue and issecretvalue(level)) and type(level)=="number" then record("level",level) end
end)
BT.On("PLAYER_DEAD",function() record("death") end)
BT.On("QUEST_TURNED_IN",function(_,id,xp,money)
  if not (issecretvalue and issecretvalue(id)) and type(id)=="number" and id>0 then
    local reward=not (issecretvalue and issecretvalue(money)) and type(money)=="number" and money or nil
    record("quest",id,{title=plain(BT.U(C_QuestLog and C_QuestLog.GetTitleForQuestID,id)),
      npcName=plain(BT.U(UnitName,"npc")),money=reward})
  end
end)
BT.On("BOSS_KILL",function(_,_,name)
  if not (issecretvalue and issecretvalue(name)) and plain(name) then record("boss",name) end
end)

function J.Toggle()
  local b=book()
  if not b then return end
  lastPoint=nil
  drops={}
  b.paused=not b.paused
  J.revision=J.revision+1
  if not b.paused then arrival() end
end
-- A line the player writes by hand. It is kept even while recording is paused
-- and always shows in quotes, apart from what the diary noted on its own.
J.MAX_WORDS=200
function J.Write(text)
  local b=book()
  if not b or type(text)~="string" then return end
  text=text:gsub("[%c|]"," "):gsub("^%s+",""):gsub("%s+$","")
  if text=="" then return end
  if #text>J.MAX_WORDS then text=text:sub(1,J.MAX_WORDS):gsub("[\192-\255][\128-\191]*$","") end
  local paused=b.paused
  b.paused=nil
  local e=record("words",text)
  b.paused=paused
  return e
end
function J.Clear()
  local b=book()
  lastPoint=nil
  drops={}
  if b then b.days={};b.firstLoot=nil;J.revision=J.revision+1 end
end
local function title(id)
  local year,month,day=id:match("^(%d+)%-(%d+)%-(%d+)$")
  local m=month and BT.L and BT.L["lore_month_"..tonumber(month)]
  if not m then return id end
  if BT.DayMonth and BT.L.lore_day_month=="month-first" and not (BT.db and BT.db.loreDates=="moon") then return BT.DayMonth(day,m,month)..", "..year end
  return (BT.DayMonth and BT.DayMonth(day,m,month) or (tonumber(day).." "..m))..(BT.db and BT.db.loreDates=="moon" and ", " or " ")..year
end
function J.View()
  local b=book()
  local entries={}
  for _,d in ipairs(b and b.days or {}) do
    local last=d.events[#d.events]
    entries[#entries+1]={id=d.id,title=title(d.id),subtitle=last and last.place or "",events=d.events,day=d}
  end
  return {entries=entries,paused=b and b.paused}
end
function J.Line(e)
  local value=e.value
  if e.kind=="words" then return e.time.."  \""..tostring(value).."\"" end
  if e.kind=="loot" then
    local text=BT.Lf(e.first and "journal_first_loot" or "journal_loot",e.item)
    if e.foe then text=text.."\n"..e.foe.." ×"..e.kills end
    return text
  end
  if e.kind=="quest" then
    value=e.title or plain(BT.U(C_QuestLog and C_QuestLog.GetTitleForQuestID,value)) or
      plain(BT.U(QuestUtils_GetQuestName,value)) or ("#"..value)
  end
  local text=BT.Lf("journal_"..e.kind,value or e.place,e.count or 1)
  if e.npcName then text=text.." "..BT.Lf("journal_contact",e.npcName) end
  if e.money and e.money>0 and GetCoinTextureString then text=text.."  "..GetCoinTextureString(e.money) end
  return e.time.."  "..text
end

function J.Summary(r)
  local quests,kills,deaths=0,0,0
  local zones,seen={},{}
  for _,e in ipairs(r.events) do
    if e.kind=="foe" then kills=kills+(e.count or 1)
    elseif e.kind=="quest" then quests=quests+1
    elseif e.kind=="death" then deaths=deaths+1 end
    if e.mapID and not seen[e.mapID] then
      seen[e.mapID]=true
      local info=e.mapID>0 and BT.U(C_Map and C_Map.GetMapInfo,e.mapID)
      local zone=e.instance or (info and info.name) or e.place
      if zone then
        local seconds=r.day and r.day.seconds and r.day.seconds[e.mapID]
        zones[#zones+1]=zone..(seconds and ("   ·   %d min"):format(math.ceil(seconds/60)) or "")
      end
    end
  end
  return BT.Lf("journal_totals",quests,kills,deaths).."\n\n"..table.concat(zones,"\n")
end

-- Each passage shares one map. Fit two short passages or one full-height journey.
function J.Pages(r,measure)
  local groups,pages={},{}
  local group
  for _,e in ipairs(r.events) do
    if not group or group.mapID~=e.mapID or e.at-group.last>1800 then
      group={mapID=e.mapID,notes={}}
      groups[#groups+1]=group
    end
    group.last=e.at
    local notes=group.notes
    local prev=notes[#notes]
    if e.kind=="loot" and prev and prev.kind=="loot" and #prev.events==1
      and e.at-prev.events[1].at<=10 and e.place==prev.events[1].place then
      local first=prev.events[1]
      prev.events[2]=e
      local names=BT.Lf("journal_pair",first.item,e.item)
      prev.text=BT.Lf((first.first or e.first) and "journal_first_loot" or "journal_loot",names)
      for _,drop in ipairs(prev.events) do
        if drop.foe then prev.text=prev.text.."\n"..drop.foe.." x"..drop.kills end
      end
    elseif e.kind=="place" and prev and prev.kind=="place" and #prev.events<4 then
      prev.events[#prev.events+1]=e
      local stops={}
      for i=2,#prev.events do stops[#stops+1]=prev.events[i].place end
      prev.text=BT.Lf("journal_route",prev.events[1].time,prev.events[1].place,table.concat(stops,", "))
    else
      notes[#notes+1]={kind=e.kind,text=J.Line(e),events={e},npc=e.npc}
    end
  end
  local panels={}
  for _,g in ipairs(groups) do
    local p
    for _,note in ipairs(g.notes) do
      local single=note.kind=="loot" and #note.events==1 and (note.events[1].kills or 0)<=1
      note.inset=note.npc and 54 or single and 34 or 0
      local top=note.kind=="loot" and not single and 32 or 0
      note.height=math.max(note.npc and 65 or single and 49 or 42,measure(note.text,g.mapID,note.inset)+16+top)
      if not p or p.height+note.height+8>365 then
        p={mapID=g.mapID,notes={},height=0,events={},day=r.day}
        panels[#panels+1]=p
      end
      p.notes[#p.notes+1]=note
      p.height=p.height+note.height+8
      for _,e in ipairs(note.events) do p.events[#p.events+1]=e end
    end
  end
  local i=1
  while i<=#panels do
    local a,b=panels[i],panels[i+1]
    local leaf={panels={a}}
    if b and a.height<=178 and b.height<=178 then leaf.panels[2]=b;i=i+1 end
    pages[#pages+1]=leaf;i=i+1
  end
  return pages
end

function J.Points(panel,whole)
  local d=panel.day or {}
  local points,marks={},{}
  local first,last
  for _,e in ipairs(panel.events) do
    if e.point then first=first or e.point;last=e.point end
  end
  local id
  for i,n in ipairs(d.trail or {}) do
    if n<0 then id=d.maps[i] end
    if id==panel.mapID and (whole or (first and i>=first-15 and i<=last+15)) then
      local v=math.abs(n)-1
      points[#points+1]={x=math.floor(v/10001)/10000,y=(v%10001)/10000,move=n<0}
    end
  end
  -- Older pages have only event pins. Sketch consecutive visits on that
  -- map without crossing gaps or reconnecting recorded stroke breaks.
  local legacy=not d.trail and panel.mapID>0
  local prev
  for _,e in ipairs(whole and d.events or panel.events) do
    if e.mapID==panel.mapID and e.x and e.y then
      marks[#marks+1]=e
      if legacy then
        points[#points+1]={x=e.x,y=e.y,move=not prev or e.at-prev.at>1800}
        prev=e
      end
    else prev=nil end
  end
  return points,marks
end

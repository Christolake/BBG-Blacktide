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
local function record(kind,value)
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
  for i=#events,1,-1 do
    local e=events[i]
    if e.kind==kind and e.value==value and e.place==where and
       (kind=="place" or now-e.at<10) then return end
  end
  if #events>=100 then return end
  local map=BT.U(C_Map and C_Map.GetBestMapForUnit,"player")
  local e={kind=kind,value=value,place=where,at=now,time=date("%H:%M")}
  if type(map)=="number" and map>0 then
    e.mapID=map
    -- One coarse position per memory, no movement sampling.
    local api=BT.PlacedNotes and BT.PlacedNotes.api
    if api and api.PlayerMapPosition then
      local ok,id,x,y=pcall(api.PlayerMapPosition)
      if ok and id==map and x>=0 and x<=1 and y>=0 and y<=1 then
        e.x=math.floor(x*100+.5)/100
        e.y=math.floor(y*100+.5)/100
      end
    end
  end
  events[#events+1]=e
  J.revision=J.revision+1
end
local function arrival() record("place") end
for _,event in ipairs({"PLAYER_ENTERING_WORLD","ZONE_CHANGED","ZONE_CHANGED_INDOORS","ZONE_CHANGED_NEW_AREA"}) do
  BT.On(event,arrival)
end
BT.On("PLAYER_LEVEL_UP",function(_,level)
  if not (issecretvalue and issecretvalue(level)) and type(level)=="number" then record("level",level) end
end)
BT.On("PLAYER_DEAD",function() record("death") end)
BT.On("QUEST_TURNED_IN",function(_,id)
  if not (issecretvalue and issecretvalue(id)) and type(id)=="number" and id>0 then record("quest",id) end
end)
BT.On("BOSS_KILL",function(_,_,name)
  if not (issecretvalue and issecretvalue(name)) and plain(name) then record("boss",name) end
end)

function J.Toggle()
  local b=book()
  if not b then return end
  b.paused=not b.paused
  J.revision=J.revision+1
  if not b.paused then arrival() end
end
function J.Clear()
  local b=book()
  if b then b.days={};J.revision=J.revision+1 end
end
function J.View()
  local b=book()
  local entries={}
  for _,d in ipairs(b and b.days or {}) do
    local last=d.events[#d.events]
    entries[#entries+1]={id=d.id,title=d.id,subtitle=last and last.place or "",events=d.events}
  end
  return {entries=entries,paused=b and b.paused}
end
function J.Line(e)
  local value=e.value
  if e.kind=="quest" then
    value=plain(BT.U(C_QuestLog and C_QuestLog.GetTitleForQuestID,value)) or
      plain(BT.U(QuestUtils_GetQuestName,value)) or ("#"..value)
  end
  local text=BT.Lf("journal_"..e.kind,value or e.place)
  if e.place and e.kind~="place" then text=text.." · "..e.place end
  return e.time.."  "..text
end

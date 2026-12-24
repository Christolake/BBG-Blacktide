local ADDON,BT=...
local V,L={},BT.L
BT.Voice=V

-- Stable IDs only. A group packet cannot supply a URL, channel name or title.
local channels={"Bonfire-VC","Questing and leveling","Leveling 2","PvP 1","PvP 2",
  "Dungeon 1","Dungeon 2","Dungeon 3","Dungeon 4","Dungeon 5","Dungeon 6","Dungeon 7","Event VC","Event #2"}
local pending,asked,known,last,lastSend,scheduled,received
local function size() return GetNumGroupMembers and GetNumGroupMembers() or 0 end
local function route() return IsInRaid and IsInRaid() and "RAID" or "PARTY" end
local function leader(unit) return unit and UnitIsGroupLeader and UnitIsGroupLeader(unit) end
local function combat() return InCombatLockdown and InCombatLockdown() end
local function enabled()
  return BT.db and BT.db.voiceReminders~=false and BT.db.voiceMode~=3
end
function V.CanSend(dist)
  return size()>=5 and dist==route() and leader("player") and not combat()
end
local function banner(title,text)
  BT.Alerts.Push({title=title,text=text,icon="Interface\\AddOns\\"..ADDON.."\\Media\\Discord",
    color={.45,.50,1},sound="join"})
end
local function context()
  if GetInstanceInfo then
    local name,kind=GetInstanceInfo()
    if (kind=="party" or kind=="raid") and name and name~="" then return name end
  end
  return L.vc_group
end
local function receive(sender,dist,id,rp)
  if not enabled() or size()<5 or route()~=dist or BT.IsMe(sender) then return end
  local unit=BT.LootRoll.UnitOf(sender)
  if not leader(unit) then return end
  local key=sender..":"..id..rp
  if last==key then return end
  if combat() then pending={sender,dist,id,rp}; return end
  if not BT.Security.Budget("voice:group",3,300) then return end
  last=key
  received={sender=sender,id=id,rp=rp}
  banner(context(),BT.Lf("vc_join",channels[id],rp))
end
BT.Comms.On("VCH",function(sender,dist,_,id,rp,extra)
  id=tonumber(id)
  if extra or not channels[id] or (rp~="IC" and rp~="OOC") then return end
  receive(sender,dist,id,rp)
end)

local function roster()
  local members={}
  local raid=route()=="RAID"
  for i=1,raid and math.min(size(),40) or 4 do
    local guid=UnitGUID((raid and "raid" or "party")..i)
    if guid and not (issecretvalue and issecretvalue(guid)) then members[guid]=true end
  end
  return members
end
local function send(choice)
  if not V.CanSend(route()) then return false end
  if lastSend and GetTime()-lastSend<10 then return false end
  V.choice=choice
  BT.Comms.Group("VCH",choice.id,choice.rp)
  lastSend,known,asked=GetTime(),roster(),true
  return true
end
local function update()
  if size()<2 then
    pending,asked,known,last,V.choice,received=nil,nil,nil,nil,nil,nil
    return
  end
  if received and not leader(BT.LootRoll.UnitOf(received.sender)) then received,last=nil,nil end
  if not leader("player") then asked,known,V.choice=nil,nil,nil end
  if combat() or size()<5 then return end
  if pending then
    local p=pending
    pending=nil
    receive(unpack(p))
  end
  if not leader("player") then return end
  if V.choice then
    if not known then
      if not send(V.choice) and not scheduled then
        scheduled=true
        BT.After(10,function() scheduled=nil; update() end)
      end
      return
    end
    for guid in pairs(roster()) do
      if not known[guid] then
        if not send(V.choice) and not scheduled then
          scheduled=true
          BT.After(10,function() scheduled=nil; update() end)
        end
        break
      end
    end
  elseif not asked and enabled() then
    asked=true
    local at=BT.db.voicePromptAt
    if not at or BT.Now()-at>=300 then
      BT.db.voicePromptAt=BT.Now()
      banner(context(),L.vc_prompt)
    end
  end
end
BT.On("GROUP_ROSTER_UPDATE",update)
BT.On("PLAYER_REGEN_ENABLED",update)
BT.On("PLAYER_ENTERING_WORLD",function() BT.After(3,update) end)
BT.On("GROUP_LEFT",function() pending,asked,known,last,V.choice,received=nil,nil,nil,nil,nil,nil end)

local function pick(id)
  local items={}
  local action=size()<5 and L.vc_prepare or L.vc_invite
  for _,rp in ipairs({"OOC","IC"}) do
    items[#items+1]={text=action.." · "..rp,onClick=function()
      if size()>=2 and size()<5 and leader("player") then
        V.choice,known={id=id,rp=rp},nil
        BT.Print(L.vc_prepare.." - "..channels[id].." ("..rp..")")
        return
      end
      if not send({id=id,rp=rp}) then BT.Print(L.vc_wait); return end
      BT.Print(BT.Lf("vc_join",channels[id],rp))
    end}
  end
  BT.UI.Menu(channels[id],items)
end
function V.Open()
  local items={}
  for i,key in ipairs({"vc_talk","vc_listen","vc_text","vc_none"}) do
    items[#items+1]={text=L[key],isChecked=function() return (BT.db.voiceMode or 4)==i end,
      onClick=function()
        BT.db.voiceMode=i
        if i==3 then pending=nil end
        BT.Warband.VoiceChanged()
      end}
  end
  if V.choice then
    items[#items+1]={text=L.vc_stop,onClick=function() V.choice=nil end}
  end
  if leader("player") and size()>=2 then
    for i,name in ipairs(channels) do
      items[#items+1]={text=name,onClick=function() pick(i) end}
    end
  end
  local title=size()>=2 and leader("player") and L.vc_lead or L.vc_title
  local current=V.choice or received
  if current then title=title.." - "..channels[current.id].." ("..current.rp..")" end
  BT.UI.Menu(title,items)
end

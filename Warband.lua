local ADDON,BT = ...
local W,UI,L = {},BT.UI,BT.L
BT.Warband=W

-- WBG activity seconds level roles voice. A zero duration means this session.
-- Only the sender can announce their own status. Never save presence.
local activities={"wb_any","wb_dungeon","wb_quest","wb_pvp"}
local roles={"T","H","D","Y"}
local roleKeys={T="tank",H="healer",D="dps",Y="hybrid"}
local peers,mine={},nil
local win,list
local activity,role=0,0
local voiceOnly=false
local voiceLabels={"vc_talk","vc_listen","vc_text","vc_none"}
local function refresh()
  if win and win:IsShown() then W.Refresh() end
end
local function valid(p)
  if not BT.InGuild() or BT.GuildName()~=p.home or GetTime()>=p.untilTime then return false end
  if p.remote then return BT.IsSisterGuild(p.guild) end
  if p==mine then return true end
  local m=BT.roster[p.name]
  return m and m.online
end

local function publish()
  local p=mine
  if not p then return end
  if not BT.InGuild() or BT.GuildName()~=p.home then mine=nil; return end
  local left=p.session and 0 or math.ceil(p.untilTime-GetTime())
  local kind=p.kind
  if left<0 or not valid(p) or kind==0 then kind,left,mine=0,0,nil end
  p.roles=(BT.db.roles and BT.db.roles[BT.me]) or ""
  p.level=UnitLevel("player")
  p.voice=BT.db.voiceMode or 4
  local codes=p.roles~="" and p.roles or "-"
  BT.Comms.Broadcast("WBG",kind,left,p.level,codes,p.voice)
  if BT.HasSisterGuild() then BT.Comms.Fleet("WBG",kind,left,p.level,codes,p.voice) end
end

function W.VoiceChanged()
  publish()
  refresh()
end
local function heartbeat(p)
  BT.After(60,function()
    if mine~=p then return end
    publish()
    if mine==p then heartbeat(p) end
    refresh()
  end)
end
function W.Set(kind,minutes)
  if kind==0 then
    if mine then mine.kind=0; publish() end
  else
    if not activities[kind] or not BT.InGuild() or not BT.GuildName() then return end
    if minutes~=0 and minutes~=30 and minutes~=60 and minutes~=120 then return end
    local home=BT.GuildName()
    mine={name=BT.me,home=home,guild=home,kind=kind,session=minutes==0,
      untilTime=minutes==0 and math.huge or GetTime()+minutes*60}
    publish()
    if mine then heartbeat(mine) end
  end
  refresh()
end
BT.On("PLAYER_LOGOUT",function() W.Set(0) end)
BT.On("PLAYER_GUILD_UPDATE",function()
  if mine and not valid(mine) then mine=nil end
  refresh()
end)

BT.Comms.On("WBG",function(sender,dist,_,kind,left,level,codes,voice,extra)
  if extra or not BT.InGuild() or BT.IsMe(sender) then return end
  local home,C=BT.GuildName(),BT.Comms
  if not home then return end
  local guild=home
  if dist=="GUILD" then
    if not BT.roster[sender] then return end
  elseif dist=="CHANNEL" then
    if C.fromChannel~="fleet" or C.fromOwn~=false or C.fromVerified~=true
      or not BT.IsSisterGuild(C.fromGuild) then return end
    local cfg=BT.GuildCfgByName(C.fromGuild)
    if not cfg or not cfg.displayName then return end
    guild=cfg.displayName
  else return end
  kind,left,level=tonumber(kind),tonumber(left),tonumber(level)
  if kind==0 then
    if peers[sender] and peers[sender].guild==guild then peers[sender]=nil; refresh() end
    return
  end
  if not activities[kind] or not left or left<0 or left>7200 or left%1~=0
    or not level or level<1 or level>100 or level%1~=0 then return end
  voice=tonumber(voice or 4)
  if not voiceLabels[voice] then return end
  if codes=="-" then codes="" end
  if type(codes)~="string" or #codes>4 or codes:find("[^THDY]") then return end
  if not BT.Security.Budget("wbg:"..sender,10,60) then return end
  if not peers[sender] then BT.Security.Cap(peers,999,"stale") end
  peers[sender]={name=sender,home=home,guild=guild,remote=dist=="CHANNEL",kind=kind,
    level=level,roles=codes,voice=voice,session=left==0,untilTime=GetTime()+(left==0 and 135 or left),
    stale=GetTime()+135}
  refresh()
end)

function W.List(filter,code,vc)
  local rows={}
  local function include(p)
    if vc and p.voice~=1 and p.voice~=2 then return end
    if (filter==0 or p.kind==filter or p.kind==1) and (not code or p.roles:find(code,1,true)) then
      rows[#rows+1]=p
    end
  end
  if mine and valid(mine) then
    mine.roles=(BT.db.roles and BT.db.roles[BT.me]) or ""
    include(mine)
  end
  for name,p in pairs(peers) do
    if valid(p) and GetTime()<p.stale then include(p) else peers[name]=nil end
  end
  table.sort(rows,function(a,b) return a.name<b.name end)
  return rows
end

local function duration(p)
  return p.session and L.wb_session or BT.Lf("wb_minutes",math.max(1,math.ceil((p.untilTime-GetTime())/60)))
end
local function chooseTime(kind)
  local items={}
  for _,m in ipairs({30,60,120,0}) do
    items[#items+1]={text=m==0 and L.wb_session or BT.Lf("wb_minutes",m),onClick=function() W.Set(kind,m) end}
  end
  UI.Menu(L[activities[kind]].." · "..L.wb_share,items)
end
local function status()
  local items={}
  if mine then items[1]={text=L.wb_stop,onClick=function() W.Set(0) end} end
  for i,key in ipairs(activities) do
    items[#items+1]={text=L[key],onClick=function() chooseTime(i) end}
  end
  UI.Menu(L.wb_status,items)
end
local function actions(p)
  if p==mine then status(); return end
  local function act(fn)
    local current=peers[p.name]
    if current and current.guild==p.guild and valid(current) and GetTime()<current.stale then fn(p.name)
    else refresh() end
  end
  UI.Menu(BT.FullName(p.name).." · "..p.guild,{
    {text=L.act_whisper,onClick=function() act(BT.Players.Whisper) end},
    {text=L.act_invite,onClick=function() act(BT.Players.Invite) end},
    {text=L.cancel},
  })
end
local function filterActivity()
  local items={{text=L.all,onClick=function() activity=0; W.Refresh(true) end}}
  for i=2,#activities do
    items[#items+1]={text=L[activities[i]],onClick=function() activity=i; W.Refresh(true) end}
  end
  UI.Menu(L.wb_activity,items)
end
local function filterRole()
  local items={{text=L.all,onClick=function() role=0; W.Refresh(true) end}}
  for i,code in ipairs(roles) do
    items[#items+1]={text=L[roleKeys[code]],onClick=function() role=i; W.Refresh(true) end}
  end
  items[#items+1]={text=L.vc_filter,isChecked=function() return voiceOnly end,onClick=function() voiceOnly=not voiceOnly; W.Refresh(true) end}
  UI.Menu(L.col_role,items)
end
function W.Refresh(reset)
  local rows=W.List(activity,roles[role],voiceOnly)
  win.state:SetText(mine and valid(mine) and (L[activities[mine.kind]].." · "..duration(mine)) or L.wb_off)
  win.activity:SetLabel(L.wb_activity.." · "..(activity==0 and L.all or L[activities[activity]]))
  win.role:SetLabel((voiceOnly and "VC + " or "")..L.col_role.." · "..(role==0 and L.all or L[roleKeys[roles[role]]]))
  win.empty:SetShown(#rows==0)
  list:SetData(rows,not reset)
end
function W.Open()
  if not win then
    win=UI.Window(ADDON.."Warband",740,416,"wb_title")
    local c=win.content
    local function button(x,width,key,fn)
      local b=UI.Button(c,width,24,key,fn)
      b:SetPoint("TOPLEFT",x,0)
      return b
    end
    button(0,180,"wb_status",status)
    win.activity=button(186,196,nil,filterActivity)
    win.role=button(388,176,nil,filterRole)
    button(570,110,"vc_title",function() BT.Voice.Open() end)
    win.state=UI.Text(c,BT.Font("GameFontHighlight"))
    win.state:SetPoint("TOPLEFT",4,-32)
    local cols={{x=5,w=116},{x=124,w=38},{x=165,w=70},{x=239,w=101},{x=343,w=114},{x=460,w=105},{x=569,w=106}}
    for i,key in ipairs({"col_player","col_level","col_role","wb_activity","wb_guild","wb_left","vc_title"}) do
      UI.Text(c,BT.Font("GameFontNormalSmall"),key):SetPoint("TOPLEFT",cols[i].x,-58)
    end
    list=UI.VList(c,{rows=10,rowH=25,width=680,cols=cols})
    list.frame:SetPoint("TOPLEFT",0,-78)
    list.render=function(row,p)
      local icons={}
      for code in p.roles:gmatch(".") do icons[#icons+1]="|T"..BT.RoleTexture(code)..":16|t" end
      local values={BT.FullName(p.name),tostring(p.level),#icons>0 and table.concat(icons) or "-",L[activities[p.kind]],p.guild,duration(p),L[voiceLabels[p.voice]]}
      for i,v in ipairs(values) do row.cols[i]:SetText(v) end
    end
    list.onClick,list.onActivate=actions,actions
    win.empty=UI.Text(c,BT.Font("GameFontDisable"),"wb_empty")
    win.empty:SetPoint("TOP",list.frame,"TOP",0,-40)
    win.ctx.onAction=function(a)
      if a=="BACK" then win:Hide()
      elseif a=="ALT" then status()
      elseif a=="ALT2" then BT.Voice.Open()
      elseif a=="LEFT" then filterActivity()
      elseif a=="RIGHT" then filterRole()
      else list:HandleAction(a) end
    end
    win.hintFn=function() return L.wb_hint end
    local elapsed=0
    win:HookScript("OnUpdate",function(_,dt)
      elapsed=elapsed+dt
      if elapsed>=5 then elapsed=0; refresh() end
    end)
  end
  win:Show()
  W.Refresh(true)
end

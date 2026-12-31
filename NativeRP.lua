local ADDON,BT=...
local UI,L,C=BT.UI,BT.L,BT.Comms
local R={}
BT.NativeRP=R

-- Presentation only. Never use aliases for chat routing, guild identity or
-- officer permissions. External copies are private and separate from published drafts.
local fields={
  {"NA","native_alias",60},{"NT","native_title",80},{"HH","rp_home",80},
  {"MO","rp_motto",120},{"CU","rp_currently",150},
  {"DE","rp_description",600,76},{"HI","rp_history",1200,110},
}
local function clean(value,field)
  local s=type(value)=="string" and value or ""
  s=s:gsub("\r\n","\n"):gsub("|","/"):gsub("[%z\1-\9\11-\31\127]"," ")
  if not field[4] then s=s:gsub("\n"," ") end
  return BT.Trim(BT.Clip(BT.Trim(s),field[3]))
end
local function owner()
  return BT.db and BT.U(UnitGUID,"player")
end
-- A blank addon template (game name, race, class, inherited house) is not
-- evidence of an authored profile. Save only the local character by GUID.
local extras={"RA","RC","AE","eyeHex","AG","AH","AW","HB","PE","PS","PN","NI","NH","hex"}
local function authored(f)
  if f.NA and f.NA~=BT.me and f.NA~=BT.Short(BT.me) then return true end
  for _,key in ipairs({"NT","HH","MO","CU","DE","HI","PE","PS","AG","AH","AW","HB","AE","NI","PN"}) do
    if type(f[key])=="string" and BT.Trim(f[key])~="" then return true end
  end
  return false
end
function R.Import()
  local guid=owner()
  if not guid or not BT.me or not BT.RPFields then return end
  local f=BT.RPFields(BT.me)
  if not authored(f) then return end
  local copy={}
  for _,field in ipairs(fields) do
    local key=field[1]
    local s=field[4] and BT.Clip(f[key] or "",12000) or clean(f[key],field)
    if s~="" then copy[key]=s end
  end
  for _,key in ipairs(extras) do
    if type(f[key])=="string" then copy[key]=BT.Clip(f[key],key=="PS" and 12000 or 512) end
  end
  BT.db.nativeImports=BT.db.nativeImports or {}
  BT.db.nativeImports[guid]=copy
  return true
end
if BT.On then
  BT.On("PLAYER_LOGIN",function() BT.After(2,R.Import) end)
  BT.On("PLAYER_LOGOUT",R.Import)
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(60,R.Import) end
end
local function mine()
  local guid=owner()
  if R.Import() then return end
  return guid and BT.db.nativeProfiles and BT.db.nativeProfiles[guid]
end
local function save(guid,values,share)
  if not guid or owner()~=guid then return end
  local d={shared=share==true and BT.InGuild() and BT.Identity() or false}
  for _,f in ipairs(fields) do
    local v=clean(values[f[1]],f)
    if v~="" then d[f[1]]=v end
  end
  BT.db.nativeProfiles=BT.db.nativeProfiles or {}
  BT.db.nativeProfiles[guid]=d
  return true
end

-- One open reader, no saved remote profiles. Recheck the live guild row
-- at request, delivery and each queued send, including after opt-out.
local pending,serial,hover=nil,0,nil
local function peer(name)
  local row=BT.roster and BT.roster[name]
  if not owner() or not BT.InGuild() or not row or not row.index or not row.online
    or not row.full or BT.IsMe(name) then return end
  local full=BT.U(GetGuildRosterInfo,row.index)
  if full==row.full and BT.Short(full)==name then return full end
end
function R.Guard(target,kind)
  local guid,key,q=owner(),BT.Identity(),pending
  local d=(kind=="NPD1" or kind=="NGD1") and mine()
  local h=hover
  return function()
    if not target or not guid or guid~=owner() or key~=BT.Identity() or peer(BT.Short(target))~=target then return false end
    if kind=="NGQ1" then return h and h==hover and h.target==target and GetTime()<=h.expires end
    if kind=="NPQ1" then return q and pending==q and GetTime()<=q.expires end
    return d and d.shared==key and mine()==d
  end
end
function R.Close() pending=nil end
function R.Request(name,refresh)
  pending=nil
  local target=peer(name)
  if not target then return end
  serial=serial+1
  pending={name=name,full=target,key=BT.Identity(),owner=owner(),refresh=refresh,
    expires=GetTime()+20,id=tostring(serial),parts={}}
  C.Whisper(target,"NPQ1",pending.id)
end
function R.Read(name)
  if BT.IsMe(name) then return mine() end
  local q=pending
  if q and name==q.name and owner()==q.owner and q.key==BT.Identity() and peer(name)==q.full then return q.data end
end
C.On("NPQ1",function(who,dist,_,id,...)
  if dist~="WHISPER" or select("#",...)~=0 or not id or #id>10 or not id:match("^%d+$") then return end
  local d=mine()
  local to=d and d.shared==BT.Identity() and peer(who)
  if not to or not BT.Security.Budget("nativeRP:"..who,3,60) or not BT.Security.Budget("nativeRP",20,60) then return end
  local values={}
  for i,f in ipairs(fields) do values[i]=clean(d[f[1]],f) end
  local raw=table.concat(values,"\t")
  local wire=BT.Compression.Pack(raw,true)
  if not wire then return end
  local n=math.ceil(#wire/170)
  for i=1,n do
    if not C.Paced(to,3,"NPD1",id,#raw,i,n,wire:sub(170*(i-1)+1,i*170)) then return end
  end
end)
local function integer(s,max)
  local v=tonumber(s)
  if v and v>=1 and v<=max and v==math.floor(v) then return v end
end
C.On("NPD1",function(who,dist,_,id,size,i,n,part,...)
  local q=pending
  if dist~="WHISPER" or not q or q.data or q.id~=id or who~=q.name or GetTime()>q.expires
    or owner()~=q.owner or q.key~=BT.Identity() or peer(who)~=q.full or not part or #part>170
    or select("#",...)~=0 then return end
  size,i,n=integer(size,2400),integer(i,20),integer(n,20)
  if not size or not i or not n or i>n or (q.n and (q.size~=size or q.n~=n)) or q.parts[i] then return end
  q.size,q.n,q.parts[i]=size,n,part
  for j=1,n do if not q.parts[j] then return end end
  local raw=BT.Compression.Unpack(table.concat(q.parts),size)
  if not raw then return end
  local d,count={},0
  for value in (raw.."\t"):gmatch("([^\t]*)\t") do
    count=count+1
    local f=fields[count]
    if not f or clean(value,f)~=value then return end
    if value~="" then d[f[1]]=value end
  end
  if count~=#fields then return end
  q.data,q.parts=d,nil
  q.refresh()
end)

local win,inputs,toggle,guid,share,selected
local function privacy()
  toggle:SetLabel(share and L.native_guild or L.native_private)
end
local function change() share=not share;privacy() end
local function focus(i)
  selected=(i-1)%#fields+1
  inputs[selected]:SetFocus()
end
local function commit()
  local data={}
  for i,f in ipairs(fields) do data[f[1]]=inputs[i]:GetText() end
  if R.Import() then R.Open();return end
  if save(guid,data,share) then
    win:Hide()
    BT.Players.ShowProfile(BT.me,true)
  end
end
function R.Open()
  if not owner() then return end
  if R.Import() then
    if win and win:IsShown() then win:Hide() end
    BT.Print(L.native_imported)
    BT.Players.ShowProfile(BT.me)
    return
  end
  if not win then
    win=UI.Window(ADDON.."NativeRP",620,572,"native_edit")
    local c=win.content
    local help=UI.Text(c,BT.Font("GameFontHighlightSmall"))
    win.help=help
    help:SetPoint("TOPLEFT",8,-2)
    help:SetWidth(560)
    help:SetJustifyH("LEFT")
    inputs={}
    local top=58
    for i,f in ipairs(fields) do
      local label=UI.Text(c,BT.Font("GameFontNormal"),f[2])
      label:SetPoint("TOPLEFT",8,-top-5)
      label:SetWidth(136)
      label:SetJustifyH("LEFT")
      local box,anchor
      if f[4] then box,anchor=UI.ScrollEditBox(c,414,f[4])
      else box=UI.EditBox(c,414,27);anchor=box end
      anchor:SetPoint("TOPLEFT",152,-top)
      if box.SetMaxBytes then box:SetMaxBytes(f[3]) else box:SetMaxLetters(f[3]) end
      box:HookScript("OnEditFocusGained",function() selected=i end)
      box:SetScript("OnTabPressed",function() focus(i+1) end)
      inputs[i]=box
      top=top+(f[4] or 27)+9
    end
    toggle=UI.Button(c,270,30,nil,change)
    toggle:SetPoint("BOTTOMLEFT",8,10);toggle:SetPadKey("PAD3")
    local button=UI.Button(c,272,30,"native_save",commit)
    button:SetPoint("BOTTOMRIGHT",-14,10);button:SetPadKey("PAD1")
    win:HookScript("OnHide",function()
      for _,box in ipairs(inputs) do box:ClearFocus() end
      guid=nil
    end)
    win.ctx.onAction=function(a)
      if a=="BACK" then win:Hide()
      elseif a=="ACCEPT" then commit()
      elseif a=="ALT" then change()
      elseif a=="PREV" or a=="UP" then focus(selected-1)
      elseif a=="NEXT" or a=="DOWN" then focus(selected+1) end
    end
    win.hintFn=function() return L.native_hint end
  end
  if win:IsShown() then win:Raise();return end
  guid,selected=owner(),0
  if BT.RPBase then
    local base=BT.RPBase(BT.me,"player")
    local info={base.NA or BT.me}
    if base.RA then info[#info+1]=base.RA end
    if base.RC then info[#info+1]=base.RC end
    win.help:SetText(table.concat(info," · ").."\n"..L.native_help)
  end
  -- When the other addon is absent the backup is an unsaved, private
  -- draft only. Never replace a profile the player already wrote here.
  local d=mine() or (BT.db.nativeImports and BT.db.nativeImports[guid]) or {}
  share=BT.InGuild() and d.shared==BT.Identity()
  privacy()
  for i,f in ipairs(fields) do
    inputs[i]:SetText(clean(d[f[1]],f))
    inputs[i]:SetCursorPosition(0)
  end
  win:Show()
  win:Raise()
end

-- Short public preview only. A hover never requests a Blacktide biography.
local draw
local function short(s,n)
  return BT.Security.CleanText(s,n):gsub("%^"," "):gsub("%s+"," ")
end
local function summary(d)
  local name=short(d.NA or "",48)
  local title=short(d.NT or "",42)
  local body=short(d.PE or d.CU or d.DE or d.MO or "",108)
  return name,title,body
end
C.On("NGQ1",function(who,dist,_,id,...)
  if dist~="WHISPER" or select("#",...)~=0 or not id or #id>10 or not id:match("^%d+$") then return end
  local d=mine()
  local to=d and d.shared==BT.Identity() and peer(who)
  if not to or not BT.Security.Budget("glance:"..who,3,60) or not BT.Security.Budget("glanceTotal",30,60) then return end
  local name,title,body=summary(d)
  if name..title..body~="" then C.Whisper(to,"NGD1",id,name,title,body,"1") end
end)
C.On("NGD1",function(who,dist,_,id,name,title,body,last,...)
  local h=hover
  if dist~="WHISPER" or not h or h.done or h.name~=who or id~=h.id or last~="1" or select("#",...)~=0
    or h.key~=BT.Identity() or h.owner~=owner() or peer(who)~=h.target or GetTime()>h.expires
    or short(name,48)~=name or short(title,42)~=title or short(body,108)~=body then return end
  h.done=true
  if h.tip:IsShown() and BT.U(UnitGUID,h.unit)==h.guid then draw(h,name,title,body) end
end)
draw=function(h,alias,title,body)
  if h.drawn or (body=="" and title=="" and (alias=="" or alias==h.name)) then return end
  h.drawn=true
  local heading=alias~="" and alias~=h.name and alias or L.native_glance
  if title~="" then heading=heading.." · "..title end
  h.tip:AddLine(heading,1,.82,.48,true)
  if body~="" then h.tip:AddLine(body,.91,.88,.82,true) end
  h.tip:Show()
end

local function onTooltip(tip)
  if tip~=GameTooltip or not owner() or not tip.GetUnit then return end
  local _,unit=tip:GetUnit()
  if not unit or (issecretvalue and issecretvalue(unit)) or not BT.U(UnitIsPlayer,unit) then return end
  local guid=BT.U(UnitGUID,unit)
  if not guid or (hover and hover.guid==guid) then return end
  local name=BT.UnitFullName(unit)
  if not name then return end
  local h={tip=tip,unit=unit,guid=guid,name=name,owner=owner(),key=BT.Identity()}
  hover=h
  local f=BT.RPFields(name)
  local alias,title,body=summary(f)
  if BT.IsMe(name) and R.Import() then return end
  if alias..title..body~="" then draw(h,alias,title,body);return end
  local row=BT.roster and BT.roster[name]
  if not BT.IsMe(name) and (not row or row.guid~=guid) then return end
  local native=R.Read(name)
  if native then draw(h,summary(native));return end
  h.target=peer(name)
  if not h.target then return end
  BT.After(.35,function()
    if hover~=h or not tip:IsShown() or BT.U(UnitGUID,unit)~=guid or h.owner~=owner() or h.key~=BT.Identity()
      or not BT.Security.Budget("glanceOut",15,60) or not BT.Security.Budget("glanceOut:"..name,3,60) then return end
    serial=serial+1
    h.id,h.expires=tostring(serial),GetTime()+8
    C.Whisper(h.target,"NGQ1",h.id)
  end)
end
if GameTooltip and GameTooltip.HookScript then
  local function reset(tip) if hover and hover.tip==tip then hover=nil end end
  GameTooltip:HookScript("OnHide",reset)
  pcall(GameTooltip.HookScript,GameTooltip,"OnTooltipCleared",reset)
  local function attach(tip) pcall(onTooltip,tip) end
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    pcall(TooltipDataProcessor.AddTooltipPostCall,Enum.TooltipDataType.Unit,attach)
  else
    pcall(GameTooltip.HookScript,GameTooltip,"OnTooltipSetUnit",attach)
  end
end

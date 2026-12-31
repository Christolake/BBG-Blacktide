local ADDON, BT = ...

-- Aggregate online-character observations only. No names, locations, bank
-- data or officer privileges on the wire. 96 quarter-hour slots per UTC day.
-- Missing slots are never zero. Local observations win over received ones;
-- an officer report wins over a member report. Not an authoritative attendance
-- or merit ledger: a modified addon can misreport an aggregate.
local I, UI, L = {}, BT.UI, BT.L
BT.CompanyIntelligence = I
BT.Intelligence = I
local STEP, DAY, DAYS = 900, 86400, 90
local alphabet = "0123456789abcdefghijklmnopqrstuvwxyz"
local MAX = 1000
local view, debugWindow
local lastRequest, pending, rosterGuild, rosterAt = nil, nil, nil, nil
local sentSlot, heardSlot = nil, nil
local lastBackground
local prunedDay = {}
local heardPeers, requestRound = {}, 0

local function own() return BT.InGuild() and BT.GuildName() or nil end
local function same(a,b) return BT.SameGuild(a,b) end
local function allowed(g) return own() and (same(g, own()) or BT.IsSisterGuild(g)) end
local function key(g) return BT.Identity(g) end
local function nowSlot() return math.floor(BT.Now()/STEP) end
local function int(v, lo, hi)
  v = tonumber(v)
  return v and v == math.floor(v) and v >= lo and v <= hi and v or nil
end
local function db(g, create)
  if not BT.db or not allowed(g) then return nil end
  BT.db.fleetIntelligence = BT.db.fleetIntelligence or {}
  local k = key(g)
  if create and not BT.db.fleetIntelligence[k] then BT.db.fleetIntelligence[k] = {} end
  return BT.db.fleetIntelligence[k]
end
local function prune(d)
  local first, last = nowSlot()-DAYS*96+1, nowSlot()
  for s in pairs(d) do if not int(s, first, last) or type(s) ~= "number" then d[s] = nil end end
end

-- officers, and view-only ranks (BT.ObserverSelf): it is only counts of who was
-- online; a view-only rank sees what its own client gathered and was told
function I.CanView() return own() ~= nil and (BT.RealOfficerSelf() or (BT.ObserverSelf and BT.ObserverSelf()) or false) end

local function save(g, slot, count, trust)
  local d = db(g, true)
  if not d then return false end
  local id, day = key(g), math.floor(nowSlot()/96)
  if prunedDay[id] ~= day then prune(d); prunedDay[id] = day end
  local old = d[slot]
  if old and old.trust >= trust then return false end
  d[slot] = { n = count, trust = trust }
  return true
end

-- Two base36 digits per count; "--" means no observation. Fixed length
-- keeps a full day below the 250-byte addon-message limit.
local function encode(n)
  if n == nil then return "--" end
  return alphabet:sub(math.floor(n/36)+1, math.floor(n/36)+1) .. alphabet:sub(n%36+1,n%36+1)
end
local function decode(s)
  if s == "--" then return nil, true end
  local a,b = alphabet:find(s:sub(1,1),1,true), alphabet:find(s:sub(2,2),1,true)
  local n = a and b and (a-1)*36+b-1
  return n, n ~= nil and n <= MAX
end
local function packet(g, day)
  local d = db(g)
  if not d then return nil end
  local parts, any = {}, false
  for i=0,95 do
    local r = d[day*96+i]
    local n = r and int(r.n,0,MAX)
    parts[#parts+1] = encode(n)
    if n ~= nil then any = true end
  end
  return any and table.concat(parts) or nil
end
local function merge(g, day, payload, trust)
  if not allowed(g) or type(payload) ~= "string" or #payload ~= 192 then return false end
  local cur = nowSlot()
  day = int(day, math.floor((cur-DAYS*96+1)/96), math.floor(cur/96))
  if not day then return false end
  local rows = {}
  for i=0,95 do
    local n, ok = decode(payload:sub(i*2+1,i*2+2))
    local slot = day*96+i
    if not ok or (n ~= nil and slot > cur) then return false end
    if n ~= nil and slot >= cur-DAYS*96+1 then rows[slot] = n end
  end
  local changed = false
  for slot,n in pairs(rows) do
    if save(g,slot,n,trust) then changed = true end
    if same(g,own()) and slot == cur then heardSlot = cur end
  end
  return changed
end

-- Guild key is not an assertion of authority. Resolve to a configured sister
-- or my actual guild, then check the distribution and sender separately.
local function resolve(k)
  local g = own()
  if g and k == "self" then return g end
  for _, cfg in pairs(BT.Config.guilds) do
    if cfg.key == k and allowed(cfg.displayName) then return cfg.displayName end
  end
end
local function wireKey(g)
  local cfg = BT.GuildCfgByName(g)
  return cfg and cfg.key or "self"
end
local function sendDay(g, day, send)
  local p = packet(g,day)
  if p then send("FIA",wireKey(g),day,p) end
end

-- Ordinary members share their own guild observations, not another guild's.
-- Sister observations come only from a signed officer of the originating
-- guild, or a roster-verified officer of my guild relaying cached aggregates.
BT.Comms.On("FIA", function(sender, dist, _, k, day, payload)
  local g = resolve(k)
  if not g then return end
  local localMember = BT.roster[sender] ~= nil
  local officer = BT.Officers.CompanyOfficerGuild(sender)
  local trust
  if dist == "GUILD" or dist == "WHISPER" then
    if localMember then
      if not same(g,own()) and not BT.IsOfficerName(sender) then return end
      trust = BT.IsOfficerName(sender) and 2 or 1
    elseif dist == "WHISPER" and officer and same(officer,g) and BT.IsSisterGuild(g) then
      trust = 3
    end
  elseif dist == "CHANNEL" and BT.Comms.fromChannel == "fleet" and BT.Comms.fromVerified
      and officer and same(officer,g) and BT.IsSisterGuild(g) then
    trust = 3
  end
  if not trust then return end
  if localMember then heardPeers[sender] = true end
  -- First accepted observation at each trust level is retained: do not
  -- repeatedly overwrite historical counts on arrival of duplicate packets.
  if merge(g,day,payload,trust) then I.Refresh() end
end)

-- History is requested from a specific online guildmate, in the guild
-- channel. On Fleet, only a real officer of the requested sister may answer
-- a verified member. Replies are low-priority, paced, direct whispers.
local function reply(sender, g, days)
  if not BT.Security.Allow("fi-reply", "all", 45) then return end
  local target = BT.WhisperTarget(sender)
  local current = math.floor(nowSlot()/96)
  for d=current,current-days+1,-1 do
    sendDay(g,d,function(kind,...)
      BT.Comms.Paced(target,4,kind,...)
    end)
  end
end
BT.Comms.On("FIQ", function(sender, dist, _, k, target, days)
  local g = resolve(k)
  days = int(days,1,DAYS)
  if not g or not days or not BT.IsMe(target) then return end
  if dist == "GUILD" then
    if not BT.IsOfficerName(sender) then return end
    if not same(g,own()) and not BT.RealOfficerSelf() then return end
  elseif dist == "CHANNEL" then
    if BT.Comms.fromChannel ~= "fleet" or not BT.Comms.fromVerified
      or not BT.IsSisterGuild(BT.Comms.fromGuild) or not BT.RealOfficerSelf()
      or not BT.Officers.CompanyOfficerGuild(sender)
      or not same(g,own()) then return end
  else return end
  reply(sender,g,days)
end)

function I.RequestHistory(historyDays)
  historyDays = int(historyDays,1,DAYS) or DAYS
  if not I.CanView() or not BT.RealOfficerSelf() then return end   -- (asking other clients: officers)
  local now = BT.Now()
  if historyDays == DAYS then
    if lastRequest and now-lastRequest < 300 then return end
    lastRequest = now
  else
    if lastBackground and now-lastBackground < 1800 then return end
    lastBackground = now
  end
  local g = own()
  local peers = {}
  for name,m in pairs(BT.roster) do
    if m.online and not BT.IsMe(name) and BT.HasAddon(name) then
      peers[#peers+1] = { name=name, officer=BT.IsOfficerName(name), known=heardPeers[name] == true }
    end
  end
  table.sort(peers,function(a,b)
    if a.officer ~= b.officer then return a.officer end
    if a.known ~= b.known then return a.known end
    return a.name < b.name
  end)
  if peers[1] then
    BT.Comms.Broadcast("FIQ",wireKey(g),peers[1].name,historyDays)
    -- A second source fills intervals when the first one wasn't online.
    if #peers > 1 then
      requestRound = requestRound+1
      local other=peers[2+(requestRound-1)%(#peers-1)]
      BT.Comms.Broadcast("FIQ",wireKey(g),other.name,historyDays)
    end
  end
  for _, cfg in pairs(BT.Config.guilds) do
    local sister = cfg.displayName
    if BT.IsSisterGuild(sister) then
      if peers[1] and peers[1].officer then
        local recipient = peers[1].name
        BT.After(50,function()
          if same(g,own()) then BT.Comms.Broadcast("FIQ",wireKey(sister),recipient,historyDays) end
        end)
      end
      -- Signed names only; recent Fleet contact is a better candidate.
      local names = BT.Officers.NamesOf(sister) or {}
      local pick
      for _,name in ipairs(BT.Officers.SisterInTouch(900) or {}) do
        if same(BT.Officers.CompanyOfficerGuild(name),sister) then pick=name; break end
      end
      pick=pick or names[1]
      if pick then BT.Comms.Fleet("FIQ",wireKey(sister),BT.Short(pick),historyDays) end
    end
  end
end

local function capture()
  local g = own()
  if not g or not same(rosterGuild,g) or not rosterAt or BT.Now()-rosterAt > 40 then return end
  local slot = nowSlot()
  local count, total, selfOnline = 0,0,false
  for name,m in pairs(BT.roster) do
    total=total+1
    if m.online then count=count+1; if BT.IsMe(name) then selfOnline=true end end
  end
  -- An incomplete/empty roster is not evidence of an offline guild.
  if not selfOnline or total < 1 or count > MAX or (BT.rosterCount and BT.rosterCount ~= total) then return end
  save(g,slot,count,3)
  if sentSlot ~= slot then
    sentSlot = slot
    local delay = 2 + math.random()*8
    BT.After(delay,function()
      if not same(g,own()) or nowSlot() ~= slot then return end
      if heardSlot ~= slot then sendDay(g,math.floor(slot/96),BT.Comms.Broadcast) end
      if BT.RealOfficerSelf() and BT.HasSisterGuild() then
        sendDay(g,math.floor(slot/96),BT.Comms.Fleet)
      end
    end)
  end
  I.Refresh()
end

-- Wait for the server roster update instead of sampling a stale cache.
local function request()
  if not own() then return end
  if InCombatLockdown and InCombatLockdown() then return end
  if sentSlot == nowSlot() and same(rosterGuild,own()) then return end
  pending = { guild=own(), slot=nowSlot(), at=BT.Now() }
  BT.RequestRoster(true)
end
BT.On("GUILD_ROSTER_UPDATE",function()
  rosterGuild,rosterAt = own(),BT.Now()
  if pending and same(pending.guild,rosterGuild) and pending.slot == nowSlot() and BT.Now()-pending.at <= 40 then
    pending = nil
    capture()
  end
end)
BT.On("PLAYER_LOGIN",function()
  BT.After(20,request)
  C_Timer.NewTicker(30,request)
  -- Officers fill gaps from peers even if the screen is never opened.
  BT.After(90,function() if BT.RealOfficerSelf() then I.RequestHistory(7) end end)
  C_Timer.NewTicker(7200,function() if BT.RealOfficerSelf() then I.RequestHistory(7) end end)
end)
BT.On("PLAYER_GUILD_UPDATE",function()
  pending,rosterGuild,rosterAt,sentSlot,heardSlot,lastRequest,lastBackground = nil,nil,nil,nil,nil,nil,nil
  heardPeers, requestRound = {}, 0
  BT.After(5,request)
  if debugWindow and not I.CanView() then debugWindow:Hide() end
  I.Refresh()
end)

-- Public read model: aligned observations for the combined view; a missing
-- sister interval is NOT counted as zero. Counts are characters, not accounts.
function I.Summary(scope, days, linkedGuild)
  local g = own()
  local guilds = {}
  if g and (scope == "company" or scope == "own") then guilds[#guilds+1]=g end
  if g and (scope == "company" or scope == "sister") then
    for _,cfg in pairs(BT.Config.guilds) do
      if BT.IsSisterGuild(cfg.displayName)
        and (scope == "company" or not linkedGuild or same(linkedGuild,cfg.displayName)) then
        guilds[#guilds+1]=cfg.displayName
      end
    end
  end
  local result = { cells={}, observed=0, possible=days*96, peak=0, sum=0 }
  for i=1,168 do result.cells[i]={ n=0,sum=0 } end
  local data = {}
  for _,name in ipairs(guilds) do data[#data+1]=db(name) or {} end
  local cur = nowSlot()
  for slot=cur-days*96+1,cur do
    local count, valid = 0,#data>0
    for _,d in ipairs(data) do
      local r=d[slot]
      if not r or not int(r.n,0,MAX) then valid=false; break end
      count=count+r.n
    end
    if valid then
      -- Unix day 0 was Thursday. Monday = 0; UTC hour = slot/4 modulo 24.
      local day=(math.floor(slot/96)+3)%7
      local hour=math.floor(slot/4)%24
      local c=result.cells[day*24+hour+1]
      c.n,c.sum=c.n+1,c.sum+count
      result.observed,result.sum=result.observed+1,result.sum+count
      result.peak=math.max(result.peak,count)
    end
  end
  for _,c in ipairs(result.cells) do if c.n>0 then c.avg=c.sum/c.n end end
  result.average=result.observed>0 and result.sum/result.observed or nil
  return result
end

-- UI: native Quarterdeck tool, also available as an isolated test window.
local function build(parent)
  local f=CreateFrame("Frame",nil,parent)
  f:SetAllPoints()
  local scope,days="own",30
  local linkedGuild
  local function scopes()
    local out={{scope="company",label=L.fi_company},{scope="own",label=own()}}
    local linked={}
    for _,cfg in pairs(BT.Config.guilds) do
      if BT.IsSisterGuild(cfg.displayName) then linked[#linked+1]=cfg.displayName end
    end
    table.sort(linked)
    for _,g in ipairs(linked) do out[#out+1]={scope="sister",label=g,guild=g} end
    return out
  end
  local periods={7,30,90}
  local selectedScope,selectedPeriod=2,2
  local function label(x,y,font)
    local t=UI.Text(f,font or BT.Font("GameFontHighlightSmall"))
    t:SetPoint("TOPLEFT",x,y)
    return t
  end
  local scopeBtn=UI.Button(f,250,26,nil,function()
    local choices=scopes()
    selectedScope=selectedScope%#choices+1
    if not BT.HasSisterGuild() then selectedScope=2 end
    f:Refresh()
  end)
  scopeBtn:SetPoint("TOPLEFT",8,-4)
  local periodBtn=UI.Button(f,135,26,nil,function()
    selectedPeriod=selectedPeriod%#periods+1; days=periods[selectedPeriod]; f:Refresh()
  end)
  periodBtn:SetPoint("LEFT",scopeBtn,"RIGHT",8,0)
  periodBtn:SetPadKey("PAD3")
  local sync=UI.OfficerAction(UI.Button(f,130,26,"fi_sync",function() I.RequestHistory(); f:Refresh() end))
  sync:SetPoint("LEFT",periodBtn,"RIGHT",8,0)
  sync:SetPadKey("PAD4")
  local stats=label(8,-43,BT.Font("GameFontNormal"))
  local coverage=label(8,-67)
  local hint=label(8,-88)
  local cells, hourLabels = {}, {}
  for h=0,23 do
    if h%3==0 then
      hourLabels[h]=label(85+h*26,-116)
      hourLabels[h]:SetText(string.format("%02d",h))
    end
  end
  local dayLabels={}
  for d=0,6 do
    dayLabels[d+1]=label(8,-137-d*29)
    for h=0,23 do
      local cell=CreateFrame("Button",nil,f)
      cell:SetSize(24,25)
      cell:SetPoint("TOPLEFT",80+h*26,-132-d*29)
      cell.day,cell.hour=d+1,h
      cell.tex=cell:CreateTexture(nil,"ARTWORK")
      cell.tex:SetAllPoints()
      cell:SetScript("OnEnter",function(s)
        GameTooltip:SetOwner(s,"ANCHOR_RIGHT")
        GameTooltip:SetText(L["fi_day"..s.day].." "..string.format("%02d:00 UTC",s.hour))
        local c=s.data
        if c and c.avg then GameTooltip:AddLine(BT.Lf("fi_cell",c.avg,c.n),1,1,1)
        else GameTooltip:AddLine(L.fi_no_data,1,1,1) end
        GameTooltip:Show()
      end)
      cell:SetScript("OnLeave",function() GameTooltip:Hide() end)
      cells[d*24+h+1]=cell
    end
  end
  local best=label(8,-349,BT.Font("GameFontNormal"))
  local detail=label(8,-375)
  local note=label(8,-399)
  note:SetJustifyH("LEFT"); note:SetWordWrap(true)
  local controls={scopeBtn,periodBtn,sync}
  local active, control, day, hour = false, 1, 0, 0
  local focus=CreateFrame("Frame",nil,f,"BackdropTemplate")
  focus:SetBackdrop({edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=2})
  focus:SetBackdropBorderColor(unpack(UI.colors.focus))
  focus:SetFrameLevel(f:GetFrameLevel()+4)
  focus:EnableMouse(false)
  focus:Hide()
  local function updateFocus()
    local target=day==0 and controls[control] or cells[(day-1)*24+hour+1]
    local on=active and f:IsVisible() and BT.GamePad and BT.GamePad.UIActive()
    focus:SetShown(not not on)
    if on then
      focus:ClearAllPoints()
      focus:SetPoint("TOPLEFT",target,"TOPLEFT",-1,1)
      focus:SetPoint("BOTTOMRIGHT",target,"BOTTOMRIGHT",1,-1)
      UI.PadPoint(target)
    end
    if active and day>0 then
      local c=target.data
      local value=c and c.avg and BT.Lf("fi_cell",c.avg,c.n) or L.fi_no_data
      detail:SetText(L["fi_day"..day].." "..string.format("%02d:00 UTC",hour).."  —  "..value)
    else detail:SetText("") end
  end
  function f:SetPadActive(on)
    active=not not on
    updateFocus()
  end
  -- The same view lives inside the narrower split council as well as the
  -- illustrated full-width council and the standalone debug window.
  local function layout()
    local width=f:GetWidth()
    if not width or width<240 then width=720 end
    local available=width-32
    scopeBtn:SetWidth(math.floor(available*.44))
    periodBtn:SetWidth(math.floor(available*.28))
    sync:SetWidth(math.floor(available*.28))
    local start=58
    local step=(width-start-10)/24
    for h,t in pairs(hourLabels) do
      t:ClearAllPoints(); t:SetPoint("TOPLEFT",start+h*step,-116)
    end
    for _,cell in ipairs(cells) do
      cell:ClearAllPoints()
      cell:SetSize(math.max(4,step-2),25)
      cell:SetPoint("TOPLEFT",start+cell.hour*step,-132-(cell.day-1)*29)
    end
    for _,t in ipairs({stats,coverage,hint,best,detail,note}) do t:SetWidth(width-16) end
  end
  f:SetScript("OnSizeChanged",layout)
  UI.padWatchers[#UI.padWatchers+1]=updateFocus
  -- the website's greys rising to bone; no data is nearly the ground, and the
  -- single busiest hour is marked in the accent (blood red)
  local palette=BT.Skins.Current().heatmap
  function f:Refresh()
    if not I.CanView() then return end
    local choices=scopes()
    if not BT.HasSisterGuild() or not choices[selectedScope] then selectedScope=2 end
    local choice=choices[selectedScope]
    scope,linkedGuild=choice.scope,choice.guild
    scopeBtn:SetLabel(choice.label or "-")
    periodBtn:SetLabel(BT.Lf("fi_period",days))
    local r=I.Summary(scope,days,linkedGuild)
    stats:SetText(r.average and BT.Lf("fi_stats",r.average,r.peak) or L.fi_no_data)
    coverage:SetText(BT.Lf("fi_coverage",100*r.observed/r.possible,r.observed,r.possible))
    hint:SetText(L[BT.Skins.Current().heatmapLegend])
    local max,bestIndex=0,nil
    for i,c in ipairs(r.cells) do if c.avg and (not bestIndex or c.avg>max) then max,bestIndex=c.avg,i end end
    for i,c in ipairs(r.cells) do
      local tier=c.avg and (2+math.min(4,math.floor(c.avg/math.max(1,max)*4))) or 1
      local color=(i==bestIndex and BT.Skins.Current().colorMode=="accent") and UI.colors.blood or palette[tier]
      cells[i].tex:SetColorTexture(color[1],color[2],color[3],1)
      cells[i].data=c
    end
    for d=1,7 do dayLabels[d]:SetText(L["fi_day"..d]) end
    best:SetText(bestIndex and BT.Lf("fi_best",L["fi_day"..(math.floor((bestIndex-1)/24)+1)],(bestIndex-1)%24,max) or L.fi_no_data)
    note:SetText(L.fi_note)
    updateFocus()
  end
  f.onAction=function(a)
    if a=="LEFT" or a=="RIGHT" then
      if a=="LEFT" and (day==0 and control==1 or day~=0 and hour==0) then return false end
      local delta=a=="LEFT" and -1 or 1
      if day==0 then control=math.max(1,math.min(3,control+delta))
      else hour=math.max(0,math.min(23,hour+delta)) end
    elseif a=="DOWN" then
      if day==0 then hour=({3,14,21})[control] end
      day=math.min(7,day+1)
    elseif a=="UP" then
      if day==1 then control=hour<10 and 1 or (hour<17 and 2 or 3) end
      day=math.max(0,day-1)
    elseif a=="ACCEPT" then
      if day==0 then controls[control]:Click() end
    elseif a=="ALT" then periodBtn:Click()
    elseif a=="ALT2" then sync:Click()
    else return false end
    updateFocus()
    return true
  end
  f:SetScript("OnShow",function() layout(); f:Refresh() end)
  f:SetScript("OnHide",function() focus:Hide() end)
  layout()
  return f
end
function I.Build(parent) view=build(parent); return view end
function I.Refresh()
  if view and view:IsVisible() then view:Refresh() end
  if debugWindow and debugWindow:IsShown() then debugWindow.intel:Refresh() end
end
function I.OpenDebug()
  if not I.CanView() then BT.Print(L.fi_denied); return end
  if not debugWindow then
    debugWindow=UI.Window("BlacktideIntelligenceDebug",780,490,"qd_intel")
    debugWindow.intel=build(debugWindow.content)
    debugWindow.ctx.onAction=function(a)
      if a=="BACK" then debugWindow:Hide() else debugWindow.intel.onAction(a) end
    end
    debugWindow.hintFn=function() return L.hint_qd_intel end
  end
  debugWindow:Show()
  debugWindow.intel:SetPadActive(true)
  debugWindow.intel:Refresh()
  I.RequestHistory()
end
UI.OnRefresh(I.Refresh)

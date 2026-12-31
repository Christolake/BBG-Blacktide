local ADDON, BT = ...

-- ============================================================================
--  Quarterdeck tab (officers): split navigation in Blacktide, illustrated
--  hub in Horde. Mouse and controller (A enters, B returns to navigation).
--    Announcements   send a banner to the guild or the whole Armada
--    Crew & ranks    roster with filters, bulk ranks, the rank queue (Ranks.lua)
--    Rank rules      rules that say who should have which rank
--    Guild stats     the guild in numbers
--    The guild       message of the day, guild color, officer ranks, join requests
--    Guild bank      what the bank holds, leaderboard, log
--    BBG Armada      the Armada channel, how to link guilds
--  The announcement / guild / bank / Armada screens are the old Quarterdeck
--  list (Settings.lua), one section each.
--  War Council: original 256px transparent illustrations under Media/quarterdeck/warCouncil.
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local Q = {}
BT.Quarterdeck = Q

local ICON = "Interface\\AddOns\\Blacktide\\Media\\quarterdeck\\warCouncil\\"
local ITEMS = {
  { key = "announce", icon = ICON .. "warHorn", title = "qd_announce", sub = function() return L.qd_announce_sub end },
  { key = "crew",     icon = ICON .. "rankRoster", title = "qd_crew",     sub = function() return BT.Ranks.CrewSummary() end },
  { key = "rules",    icon = ICON .. "rankRegulations", title = "qd_rules",    sub = function() return BT.Ranks.RulesSummary() end },
  { key = "stats",    icon = ICON .. "guildLedger", title = "qd_stats",    sub = function()
      local users, total = BT.AddonUsers()
      local online = 0
      for _, m in pairs(BT.roster) do if m.online then online = online + 1 end end
      return BT.Lf("qd_stats_sub", total, online, users)
    end },
  { key = "guild",    icon = ICON .. "warchiefsTent", heraldry = "warchiefsTent", title = "qd_guild",    sub = function() return L.qd_guild_sub end },
  { key = "bank",     icon = ICON .. "coffers", title = "qd_bank",     sub = function() return BT.Bank.Summary() end },
  { key = "intel", icon = ICON .. "companyIntelligence", title = "qd_intel", sub = function() return L.fi_hub end },
  -- the Officer's Handbook: how to do things, and what needs doing now (badge)
  { key = "handbook", icon = ICON .. "officersHandbook", heraldry = "officersHandbook", title = "qd_handbook", sub = function(n)
      return n > 0 and BT.Lf("qd_handbook_sub", n) or L.hb_all_good
    end, alert = function() return BT.Handbook.PendingCount() end },
}
local HINTS = { handbook = "hint_handbook", hub = "hint_qd_hub", crew = "hint_rk_crew", rules = "hint_rk_rules", stats = "hint_rk_stats", intel = "hint_qd_intel" }

local panel, hub, hubList, ann, views = nil, nil, nil, nil, {}
local body
local view = "hub"
local split, contentFocus = false, false

-- Acknowledgement is local to character/guild and never changes pending data.
-- Prune resolved items, so a later recurrence raises a new notification.
local function pendingKeys(section)
  local set={}
  if section=="handbook" then
    for _,p in ipairs(BT.Handbook.Pending(true)) do
      set[p.entry.."\031"..p.text]=true
    end
  end
  return set
end
local function dismissed(section)
  BT.db.councilDismissed=BT.db.councilDismissed or {}
  local scope=tostring(BT.me or "").."\031"..tostring(BT.GuildName() or "")
  local all=BT.db.councilDismissed
  all[scope]=all[scope] or {}
  all[scope][section]=all[scope][section] or {}
  return all[scope][section]
end
function Q.NoticeCount(section)
  if not BT.db or not BT.IsOfficerSelf() then return 0 end
  if section~="handbook" then return 0 end
  local current,ack=pendingKeys(section),dismissed(section)
  local n=0
  for k in pairs(ack) do if not current[k] then ack[k]=nil end end
  for k in pairs(current) do if not ack[k] then n=n+1 end end
  local pref="councilBookNotices"
  return BT.db[pref]~=false and n or 0
end
function Q.DismissNotice(section)
  if not BT.db or not BT.IsOfficerSelf() then return end
  if section~="handbook" then return end
  local ack=dismissed(section)
  for k in pairs(pendingKeys(section)) do ack[k]=true end
  Q.UpdateAlert()
  if BT.Handbook.Refresh then BT.Handbook.Refresh() end
end

-- the cards, with their live lines
local function hubData()
  local out = {}
  for _, it in ipairs(ITEMS) do
    local count=it.alert and it.alert() or 0
    local notice=it.alert and Q.NoticeCount(it.key) or 0
    local ok, s = pcall(it.sub,count)
    out[#out + 1] = { key = it.key, icon = it.icon, iconFill = it.icon .. "Fill", heraldry = it.heraldry, title = L[it.title], desc = L[it.title .. "_desc"], sub = ok and s or "",
                      alert = notice }
  end
  return out
end

local function refreshHub()
  if hubList and hub:IsVisible() then
    local data=hubData()
    if split then hubList.showSel=not contentFocus end
    hubList:SetData(data,split)
    if split then
      for i,it in ipairs(data) do if it.key==view then hubList.sel=i; break end end
      hubList:Refresh()
    end
  end
end

-- Both join requests and Handbook tasks remain pending until resolved.
-- Do not require the council window to have been built or opened.
local lastJoin,lastBook
function Q.UpdateAlert()
  local joins,book=0,0
  if BT.db and BT.IsOfficerSelf() then
    book=BT.Handbook.PendingCount()
  end
  if BT.Main and BT.Main.SetCouncilAlerts then
    BT.Main.SetCouncilAlerts(Q.NoticeCount("guild"),Q.NoticeCount("handbook"))
  end
  local changed=joins~=lastJoin or book~=lastBook
  lastJoin,lastBook=joins,book
  refreshHub()
  if changed and BT.Handbook.Refresh then BT.Handbook.Refresh() end
end

local queued=false
local function queueAlert()
  if queued then return end
  queued=true
  BT.After(1,function() queued=false; Q.UpdateAlert() end)
end
local function pollAlert()
  BT.After(30,pollAlert) -- time-based expiry and changes with no dedicated event
  Q.UpdateAlert()
end

-- X on the controller is the secure "Apply next" button while the crew is shown
local function padSecure()
  if BT.Main and BT.Main.SetSecure then
    BT.Main.SetSecure((view == "crew" and panel:IsVisible() and (not split or contentFocus)) and BT.Ranks.SecureMap() or nil)
  end
end

local function setView(v)
  if v == "intel" and not BT.Intelligence.CanView() then v = "hub" end
  if split and v == "hub" then v="announce" end
  view = v
  if split then UI.SetPadScope(panel, contentFocus and body or hub) end
  hub:SetShown(split or v == "hub")
  local section = (v == "announce" or v == "guild" or v == "bank" or v == "armada") and v or nil
  ann:SetShown(section ~= nil)
  if section then BT.Settings.ShowSection(section) end
  for k, f in pairs(views) do f:SetShown(k == v) end
  if v == "handbook" and views.handbook and views.handbook.Refresh then views.handbook.Refresh() end
  if v == "hub" then
    panel.titleKey = "tab_announce"
    panel.hintKey = "hint_qd_hub"
    refreshHub()
  else
    panel.titleKey = "qd_" .. v
    panel.hintKey = HINTS[v] or ann.hintKey
  end
  if v == "crew" then BT.RequestRoster(true); BT.Ranks.ResetCrewZone(); BT.Ranks.RefreshCrew() end
  panel.hintKey = (v == "crew" and BT.Ranks.CrewZone() == "bar") and "hint_rk_bar" or panel.hintKey
  if v == "rules" then BT.Ranks.RefreshRules() end
  if v == "stats" then BT.Ranks.RefreshStats() end
  if views.intel.SetPadActive then
    views.intel:SetPadActive(v == "intel" and (not split or contentFocus))
  end
  if v == "intel" then BT.Intelligence.RequestHistory() end
  if split then
    if not contentFocus then panel.hintKey="hint_qd_hub" end
    refreshHub()
    UI.EnsurePadScope(panel, contentFocus and body or hub)
  end
  padSecure()
  if BT.Main then
    BT.Main.UpdateTitle()
    BT.Main.UpdateHint()
  end
end
BT.Ranks.OpenView = function(v, focusContent)
  if not (BT.CanSeeWarCouncil and BT.CanSeeWarCouncil() or BT.IsOfficerSelf()) then return end
  if BT.Main then BT.Main.OpenTab("announce") end
  if panel then
    if focusContent then contentFocus = true end
    setView(v)
  end
end

function Q.Open(v) BT.Ranks.OpenView(v or "hub") end

-- (from the start, window open or not: the minimap button glows too)
BT.On("GUILD_ROSTER_UPDATE",queueAlert)
BT.On("PLAYER_GUILD_UPDATE",queueAlert)
BT.On("PLAYER_LOGIN",function() BT.After(3,pollAlert) end)
if BT.Links and BT.Links.OnChange then BT.Links.OnChange(queueAlert) end
if BT.Voyages and BT.Voyages.OnChange then BT.Voyages.OnChange(queueAlert) end

local STATUS_HEIGHT = 34
local STATUS_COLORS = {
  green = { 0.38, 0.84, 0.51 },
  yellow = { 1, 0.78, 0.30 },
  red = { 0.95, 0.39, 0.36 },
}
local working = { joined=true, verified=true, self=true, peer=true, idle=true, active=true, forever=true }
local uncertain = { unknown=true, unverified=true, joining=true, waiting=true, policy_wait=true }

-- Shared read-only connection status for both members and officers.
function Q.BuildChatStatus(parent, details)
  local status = CreateFrame("Frame", nil, parent)
  status:SetPoint("TOPLEFT", 0, 0)
  status:SetPoint("TOPRIGHT", 0, 0)
  status:SetHeight(STATUS_HEIGHT)
  local reason, note
  if details then
    note=UI.Text(status,BT.Font("GameFontHighlightSmall"))
    note:SetPoint("TOPLEFT",8,-17)
    note:SetPoint("TOPRIGHT",-8,-17)
    note:SetHeight(15)
    note:SetJustifyH("LEFT")
    note:SetTextColor(1,.79,.42)
    note:SetWordWrap(false)
  end
  local outline = status:CreateTexture(nil, "BACKGROUND")
  outline:SetPoint("TOPLEFT", 0, -1)
  outline:SetPoint("BOTTOMRIGHT", 0, 7)
  outline:SetColorTexture(unpack(C.border))
  local background = status:CreateTexture(nil, "BACKGROUND", nil, 1)
  background:SetPoint("TOPLEFT", outline, "TOPLEFT", 1, -1)
  background:SetPoint("BOTTOMRIGHT", outline, "BOTTOMRIGHT", -1, 1)
  background:SetColorTexture(.075, .065, .09, .94)
  local fields = { "channel", "remote", "relay", "bridge", "window" }
  local labels, values, dots = {}, {}, {}
  for i, key in ipairs(fields) do
    labels[i] = UI.Text(status, BT.Font("GameFontHighlightSmall"), "company_status_short_" .. key)
    values[i] = UI.Text(status, BT.Font("GameFontHighlightSmall"))
    dots[i] = UI.Text(status, BT.Font("GameFontHighlightSmall"))
    dots[i]:SetText("•")
    for _, text in ipairs({ labels[i], dots[i], values[i] }) do
      local file = BT.FontFile and BT.FontFile("body", STANDARD_TEXT_FONT)
      if file then text:SetFont(file, 10) end
      text:SetHeight(16)
      text:SetWordWrap(false)
    end
    labels[i]:SetTextColor(unpack(C.dim))
    labels[i]:SetJustifyH("LEFT")
    values[i]:SetJustifyH("LEFT")
  end
  local function refreshStatus()
    if not BT.Network or not BT.Network.CompanyChatStatus then return end
    local states = { BT.Network.CompanyChatStatus() }
    reason=BT.Network.ChatPauseReason and BT.Network.ChatPauseReason(states[3],states[4])
    local y = note and reason and -1 or -6
    if note then
      note:SetText(reason or "")
      outline:SetPoint("BOTTOMRIGHT",0,reason and 0 or 7)
    end
    local width = math.max(1, status:GetWidth() - 12) / #fields
    local window, remaining, officer
    if type(BT.ChatRelay) == "table" then
      window, remaining = BT.ChatRelay.State()
      officer = BT.ChatRelay.OfficerOnline and BT.ChatRelay.OfficerOnline()
    end
    states[5] = window or "unknown"
    -- Relay and Bridge: the character doing it, by name, in place of
    -- "This client" / "Local guildmate".
    local names = {}
    if BT.Network.CompanyChatRoles then names[3], names[4] = BT.Network.CompanyChatRoles() end
    for i, state in ipairs(states) do
      local offset = (i - 1) * width + 8
      local labelWidth = math.min(width * .42, (labels[i].GetStringWidth and labels[i]:GetStringWidth() or 40) + 4)
      labels[i]:SetPoint("TOPLEFT", offset, y)
      labels[i]:SetWidth(math.max(1, labelWidth))
      dots[i]:SetPoint("TOPLEFT", offset + labelWidth, y)
      values[i]:SetPoint("TOPLEFT", offset + labelWidth + 9, y)
      values[i]:SetWidth(math.max(1, width - labelWidth - 15))
      values[i]:SetText(i == 5 and remaining and BT.Lf("company_status_minutes", math.ceil(remaining / 60))
        or ((state == "self" or state == "peer") and names[i] and BT.Short(names[i]))
        or L["company_status_" .. state])
      local color = "red"
      if states[1] == "joined" or (i == 1 and uncertain[state]) then
        if working[state] then color = officer and "green" or "yellow"
        elseif uncertain[state] then color = "yellow" end
      end
      dots[i]:SetTextColor(unpack(STATUS_COLORS[color]))
    end
  end
  status:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    for i, key in ipairs(fields) do
      GameTooltip:AddDoubleLine(L["company_status_" .. key], values[i]:GetText() or "")
    end
    if reason then GameTooltip:AddLine(reason,1,.79,.42,true) end
    GameTooltip:Show()
  end)
  status:SetScript("OnLeave", function() GameTooltip:Hide() end)
  status:EnableMouse(true)
  local elapsed = 0
  status:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 2 then return end
    elapsed = 0
    refreshStatus()
  end)
  return status, refreshStatus
end

function Q.Build()
  panel = CreateFrame("Frame")
  split=BT.Skins.Current().councilLayout=="list"
  local status, refreshStatus = Q.BuildChatStatus(panel, true)
  local statusHeight = status:GetHeight()
  -- a view-only rank: say so at the top
  local observer = UI.Text(panel, BT.Font("GameFontHighlightSmall"), "observer_banner")
  observer:SetPoint("BOTTOMRIGHT", -8, 6)
  observer:SetJustifyH("RIGHT")
  observer:SetTextColor(.85, .26, .25)
  local function refreshObserver() observer:SetShown(BT.CouncilObserver and BT.CouncilObserver() or false) end
  refreshObserver()
  BT.On("GUILD_ROSTER_UPDATE", refreshObserver)
  BT.On("PLAYER_GUILD_UPDATE", refreshObserver)
  local actionY=-statusHeight
  if type(BT.TrustSetup)=="table" and type(BT.TrustSetup.Role)=="function" and type(BT.TrustSetup.Open)=="function" then
    local setup=UI.Button(panel,270,24,"hb_a_bst_setup",function() BT.TrustSetup.Open() end)
    setup:SetPoint("TOPLEFT",0,actionY)
    panel.bstSetupButton=setup
    local function refreshSetup() setup:SetShown(BT.TrustSetup.Role()~=nil) end
    refreshSetup()
    BT.On("GUILD_ROSTER_UPDATE",refreshSetup)
    BT.On("PLAYER_GUILD_UPDATE",refreshSetup)
    statusHeight=statusHeight+28
  end
  if BT.Welcome and BT.Welcome.Role then
    local guide=UI.Button(panel,270,24,nil,BT.Welcome.Officer)
    guide:SetPoint("TOPRIGHT",0,actionY)
    local function refreshGuide()
      local role=BT.Welcome.Role()
      guide:SetShown(role~=nil)
      if role then guide:SetLabel(L["setup_"..role]) end
    end
    refreshGuide()
    BT.On("GUILD_ROSTER_UPDATE",refreshGuide)
    BT.On("PLAYER_GUILD_UPDATE",refreshGuide)
  end
  if BT.ModuleLabels then
    local names=UI.Button(panel,206,24,"module_names",function() BT.ModuleLabels.Open() end)
    names:SetPoint("TOP",0,actionY)
    local function refreshNames() names:SetShown(BT.ModuleLabels.Allowed()) end
    refreshNames()
    BT.On("GUILD_ROSTER_UPDATE",refreshNames)
    BT.On("PLAYER_GUILD_UPDATE",refreshNames)
  end
  -- (Spoils of War's Administration lives in Spoils of War, for officers and Iron Lords)
  contentFocus=false
  body=CreateFrame("Frame",nil,panel)
  body:SetPoint("TOPLEFT",split and 236 or 0,-statusHeight)
  body:SetPoint("BOTTOMRIGHT",0,0)
  hub=CreateFrame("Frame",nil,panel)
  if split then
    hub:SetPoint("TOPLEFT",0,-statusHeight)
    hub:SetSize(228,464)
    local rule=hub:CreateTexture(nil,"BORDER")
    rule:SetPoint("TOPRIGHT",0,0)
    rule:SetPoint("BOTTOMRIGHT",0,0)
    rule:SetWidth(1)
    rule:SetColorTexture(unpack(C.border))
    hubList=UI.VList(hub,{rows=8,rowH=58,width=224,persistentSelection=true,sidebarSelection=true,cols={{x=45,w=167,font=BT.Font("GameFontNormal")},{x=45,w=167,font=BT.Font("GameFontHighlightSmall")}},
      buildRow=function(row)
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", 9, 0)
        row.icon:SetSize(24, 24)
        for i,fs in ipairs(row.cols) do
          fs:ClearAllPoints()
          fs:SetPoint("TOPLEFT",45,i==1 and -7 or -26)
          fs:SetHeight(i==1 and 18 or 26)
          fs:SetJustifyV("TOP")
          fs:SetWordWrap(i==2)
        end
      end})
    hubList.frame:SetPoint("TOPLEFT",0,0)
    hubList.render=function(row,it)
      local active=it.key==view
      local marked=active or it.alert>0
      row.icon:SetTexture(ICON .. "minimal\\" .. it.key)
      row.icon:SetVertexColor(unpack(marked and C.bloodText or C.dim))
      row.icon:Show()
      row.cols[1]:SetText(it.title .. (it.alert>0 and (" |cffd8423f"..it.alert.."|r") or ""))
      row.cols[1]:SetTextColor(unpack(marked and C.bloodText or C.dim))
      row.cols[2]:SetText(it.desc or "")
      row.cols[2]:SetTextColor(unpack(C.dim))
    end
    hubList.canSelect=function(it) return it.key~="intel" or BT.Intelligence.CanView() end
    hubList.onSelect=function(it) if it then setView(it.key) end end
    hubList.onActivate=function(it)
      if not it then return end
      contentFocus=true
      setView(it.key)
    end
    hubList.onClick=function(it)
      if not it then return end
      contentFocus=false
      setView(it.key)
    end
    panel.councilMenu=hubList
  else
    hub:SetAllPoints()
    hubList=UI.Grid(hub,{cols=4,cardW=174,cardH=189,gap=12,gapY=36,max=8,artOverhang=30,iconSize=108,layeredArt=true,alertSwirl=BT.Skins.Current().id~="blacktide"})
    hubList.frame:SetPoint("TOP",0,-(statusHeight + 32))
    hubList.onActivate=function(it)
      if not it then return end
      if it.key=="handbook" then BT.Handbook.Open(true) return end
      setView(it.key)
    end
  end

  -- the old list, one section at a time
  ann = BT.Settings.BuildAnnounce()
  ann:SetParent(body)
  ann:SetAllPoints(body)
  ann:Hide()

  -- crew tools
  views.crew = BT.Ranks.BuildCrew(body)
  views.rules = BT.Ranks.BuildRules(body)
  views.stats = BT.Ranks.BuildStats(body)
  views.intel = BT.Intelligence.Build(body)
  views.intel:Hide()
  if split then views.handbook=BT.Handbook.BuildOfficer(body) end

  panel.onAction = function(action)
    if split and not contentFocus then
      hubList:HandleAction(action == "RIGHT" and "ACCEPT" or action)
    elseif split and action == "LEFT" then
      if view == "crew" and BT.Ranks.CrewAction(action) then return end
      if view == "intel" and views.intel.onAction(action) then return end
      panel.onBack()
    elseif view == "hub" then hubList:HandleAction(action)
    elseif view == "crew" then BT.Ranks.CrewAction(action)
    elseif view == "rules" then BT.Ranks.RulesAction(action)
    elseif view == "stats" then BT.Ranks.StatsAction(action)
    elseif view == "intel" then views.intel.onAction(action)
    elseif view == "handbook" then views.handbook.onAction(action)
    elseif ann.onAction then ann.onAction(action) end
  end
  panel.ResetView = function() view = "hub"; contentFocus=false end              -- (the window opens at the hub)
  panel.canBack = function() return (split and contentFocus) or (not split and view ~= "hub") end         -- (the Back button shows)
  panel.onBack = function()
    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if focus then focus:ClearFocus() return true end
    if split then
      if contentFocus then contentFocus=false; setView(view); return true end
      return false
    end
    if view ~= "hub" then setView("hub") return true end
    return false
  end
  panel.OnShowTab = function()
    refreshStatus()
    Q.UpdateAlert()
    BT.RequestRoster()
    if ann.OnShowTab and ann:IsShown() then ann.OnShowTab() end
    setView(view)
  end
  panel:SetScript("OnHide", function() if BT.Main and BT.Main.SetSecure then BT.Main.SetSecure(nil) end end)
  panel.titleKey = "tab_announce"
  panel.hintKey = "hint_qd_hub"
  BT.Ranks.OnChange(refreshHub)
  BT.Ranks.OnZone = function()
    padSecure()
    if split and not contentFocus then return end
    panel.hintKey = BT.Ranks.CrewZone() == "bar" and "hint_rk_bar" or "hint_rk_crew"
    if BT.Main then BT.Main.UpdateHint() end
  end
  BT.After(0, Q.UpdateAlert)
  BT.On("GUILD_ROSTER_UPDATE", refreshHub)
  UI.OnRefresh(function() if panel:IsVisible() then refreshHub(); refreshStatus() end end)
  return panel
end

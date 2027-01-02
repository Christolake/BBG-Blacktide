local ADDON, BT = ...

-- ============================================================================
--  Main window (skin-specific navigation and header),
--  minimap button, slash commands and key binding entry points
-- ============================================================================
local UI = BT.UI
local L = BT.L
local M = {}
BT.Main = M

local win
local MAIN_WIDTH = 892 -- midpoint of the old 780 and 1004 layouts
local tabs = {}
local tabAlerts = {}
local current = 1
local layoutTabs, updatePadTabs

-- War Council (officers) is first: hidden from everyone else, who
-- start on the next tab. Keep stable indices for commands and controller navigation.
local function notOfficer() return not (BT.CanSeeWarCouncil and BT.CanSeeWarCouncil() or BT.IsOfficerSelf()) end   -- (officers, and view-only ranks)
-- Tab icons: our own set (Media/tabs).
local TAB_DEFS = {
  { key = "announce",    build = function() return BT.Quarterdeck.Build() end, icon = "Interface\\AddOns\\Blacktide\\Media\\tabs\\warCouncil", locked = notOfficer },
  { key = "players",     build = function() return BT.Players.Build() end,        icon = "Interface\\AddOns\\Blacktide\\Media\\tabs\\roster" },
  { key = "vault", build = function() return BT.Vault.Build() end, icon = "Interface\\AddOns\\Blacktide\\Media\\quarterdeck\\warCouncil\\coffers" },
  { key = "roleplay",    build = function() return BT.Roleplay.Build() end,       icon = "Interface\\AddOns\\Blacktide\\Media\\tabs\\campfire" },
  { key = "professions", build = function() return BT.Professions.Build() end,    icon = "Interface\\AddOns\\Blacktide\\Media\\tabs\\workshop" },
  { key = "spoils",      build = function() return BT.RaidPoints.Build() end, icon = "Interface\\AddOns\\Blacktide\\Media\\tabs\\spoilsOfWar", locked = function() return not BT.ExperimentalVisible("spoils") end },
  { key = "settings",    build = function() return BT.Settings.BuildSettings() end, icon = "Interface\\AddOns\\Blacktide\\Media\\tabs\\settings" },
}

-- ---------------------------------------------------------------------------
--  Window
-- ---------------------------------------------------------------------------
local function isLocked(i)
  local d = TAB_DEFS[i]
  return d and d.locked and d.locked() or false
end

local function adjacentTab(dir)
  for idx = current + dir, dir < 0 and 1 or #tabs, dir do
    if not isLocked(idx) then return idx end
  end
end

-- ---------------------------------------------------------------------------
--  Child windows (issue #20): a window opened while the main window is open
--  (a player's profile, a crafter's recipes, the join requests...) belongs to
--  the tab it was opened from. It closes with the main window, and when you
--  leave that tab. Windows opened by a /bt command stay open on their own.
-- ---------------------------------------------------------------------------
local children = {}
function M.ChildShown(w)
  if not win or w == win or not win:IsShown() or M.fromSlash then return end
  local d = TAB_DEFS[current]
  w.btOwnerTab = d and d.key
  children[w] = true
end
function M.ChildHidden(w)
  children[w] = nil
  w.btOwnerTab = nil
end
-- close them all, or (keepTab) all but those of that tab
local function closeChildren(keepTab)
  for w in pairs(children) do
    if not keepTab or w.btOwnerTab ~= keepTab then
      children[w] = nil
      w.btOwnerTab = nil
      if w:IsShown() then w:Hide() end
    end
  end
end

local function selectTab(idx)
  while idx <= #tabs and isLocked(idx) do idx = idx + 1 end
  if not tabs[idx] then return end
  current = idx
  if BT.Skins.Current().councilLayout == "list" then
    local width=MAIN_WIDTH
    local desired=BT.GamePad.UIActive() and 1.1 or 1
    local screen=UIParent and UIParent:GetWidth()
    if type(screen)=="number" and screen>24 then desired=math.min(desired,(screen-24)/width) end
    local height=UIParent and UIParent:GetHeight()
    if type(height)=="number" and height>24 then desired=math.min(desired,(height-24)/600) end
    win:SetScale(desired)
  end
  closeChildren(TAB_DEFS[idx] and TAB_DEFS[idx].key)      -- (the windows of the tab being left)
  layoutTabs()
  for i, t in ipairs(tabs) do
    t.panel:SetShown(i == idx)
    t.button:SetActive(i == idx)
  end
  local t = tabs[idx]
  if t.panel.OnShowTab then t.panel.OnShowTab() end
  updatePadTabs()
  M.UpdateTitle()
  M.UpdateHint()
end

-- A tab can rename the window (panel.titleKey), e.g. the Bounty Board.
-- The title on the window's plaque: my guild's name on the Crew Manifest
-- (every guild sees its own), the tab's name on the others; a tab can show
-- its own (panel.titleKey, e.g. the Bounty Board).
-- The Back button (top bar, the game's red button style; (B) on the
-- controller): shown while the tab is inside one of its sections.
local function updateBack()
  if not win or not win.backBtn then return end
  local t = tabs[current]
  local can = t and t.panel.canBack and t.panel.canBack() or false
  if win.backBtn:IsShown() ~= can then
    win.backBtn:SetShown(can)
    win:UpdateHint()                                 -- (the legend drops / gets back its [B])
  end
end
M.UpdateBack = updateBack

function M.RefreshModuleLabels()
  if not win or not BT.ModuleLabels then return end
  for i,t in ipairs(tabs) do
    local key="tab_"..TAB_DEFS[i].key
    if rawget(t.button,"label") then
      local compact=key=="tab_vault" and BT.Skins.Current().navigation=="horizontal"
      t.button.label:SetText(BT.ModuleLabels.Get(key) or (compact and L.vault_short or L[key]))
    end
  end
  M.UpdateTitle()
end

function M.UpdateTitle()
  if not win then return end
  updateBack()
  local t = tabs[current]
  local d = TAB_DEFS[current]
  local key = (t and t.panel.titleKey) or (d and d.key ~= "players" and ("tab_" .. d.key)) or nil
  if win.sectionTitle then
    win.title.labelKey = nil
    win.title:SetText(BT.GuildName() or L.title)
    if win.crest then win.crest:SetTexture(BT.Config.icon) end
    local nested = t and t.panel.titleKey
    win.sectionTitle:SetText(nested and nested ~= ("tab_" .. d.key) and L[nested] or "")
  elseif BT.ModuleLabels and BT.ModuleLabels.Get("tab_"..d.key) and (not key or key=="tab_"..d.key) then
    win.title.labelKey=nil
    win.title:SetText(BT.ModuleLabels.Get("tab_"..d.key))
  elseif key then
    win.title.labelKey = key
    win.title:SetText(L[key])
  else
    win.title.labelKey = nil                   -- (not a fixed text: the guild's name)
    win.title:SetText(BT.GuildName() or L.title)
  end
end

-- A view may send a controller button straight to a SECURE button of its own
-- (the Quarterdeck's "Apply next" rank change): map = { ALT = "ButtonName" } or nil.
function M.SetSecure(map)
  if not win then return end
  win.ctx.secure = map
  if BT.GamePad.Reapply then BT.GamePad.Reapply() end
end

-- ---------------------------------------------------------------------------
--  Notifications belong to the Blacktide button, even when a minimap
--  collector reparents it. Never decorate the collector or the minimap.
-- ---------------------------------------------------------------------------
local swirl
local noticePreviewUntil = 0
local noticeMedia = "Interface\\AddOns\\Blacktide\\Media\\"

function M.PreviewNotice()
  noticePreviewUntil = GetTime() + 5
end

local function krakenArm(parent)
  local arm=CreateFrame("Frame",nil,parent)
  arm:EnableMouse(false)
  arm.skin=arm:CreateTexture(nil,"ARTWORK")
  arm.skin:SetTexture(noticeMedia.."alerts\\krakenArm")
  arm.skin:SetAllPoints()
  -- Two recessed suckers with a warm lip and a dark centre.
  local disc="Interface\\CharacterFrame\\TempPortraitAlphaMask"
  arm.cups={}
  for i=1,2 do
    local rim=arm:CreateTexture(nil,"ARTWORK",nil,1)
    rim:SetTexture(disc)
    rim:SetVertexColor(.95,.52,.25)
    local hole=arm:CreateTexture(nil,"ARTWORK",nil,2)
    hole:SetTexture(disc)
    hole:SetVertexColor(.09,.025,.018)
    hole:SetPoint("CENTER",rim,"CENTER")
    arm.cups[i]={rim=rim,hole=hole}
  end
  arm.tip=arm:CreateTexture(nil,"ARTWORK",nil,3)
  arm.tip:SetTexture("Interface\\Cooldown\\star4")
  arm.tip:SetBlendMode("ADD")
  arm.tip:SetVertexColor(1,.39,.13)
  return arm
end

-- Rotate the details around the same pivot as the square arm texture.
local function armPoint(tex,arm,size,s,c,x,y)
  tex:ClearAllPoints()
  tex:SetPoint("CENTER",arm,"CENTER",size*(x*c+y*s),size*(y*c-x*s))
end

local function moveArm(arm,frame,time,i,reach)
  local beat=time*(3.7+i*.32)+i*2.4
  local angle=time*1.45+(i-1)*math.pi/2+.26*math.sin(beat)+.12*math.sin(beat*2.37)
  local radius=frame:GetWidth()*reach*(.255+.022*math.sin(beat*1.63))
  local size=radius*2.26
  arm:ClearAllPoints()
  arm:SetPoint("CENTER",frame,"CENTER",math.sin(angle)*radius,math.cos(angle)*radius)
  arm:SetSize(size,size)
  arm:SetAlpha(reach)
  local bend=angle+.33*math.sin(beat*1.17)+.12*math.sin(beat*2.9)
  local s,c=math.sin(bend),math.cos(bend)
  arm.skin:SetRotation(-bend)
  for j,cup in ipairs(arm.cups) do
    local width=size*(j==1 and .118 or .092)
    cup.rim:SetSize(width,width)
    cup.hole:SetSize(width*.68,width*.68)
    armPoint(cup.rim,arm,size,s,c,j==1 and .065 or .145,j==1 and .01 or .145)
  end
  armPoint(arm.tip,arm,size,s,c,.16,.432)
  arm.tip:SetSize(size*.50,size*.50)
  arm.tip:SetAlpha(.74+.26*math.sin(beat*2))
end

local function buildSwirl(parent)
  local swirl = CreateFrame("Frame", nil, parent)
  swirl.previewEffect = false
  swirl.elapsed=0
  swirl:EnableMouse(false)
  swirl.tex = swirl:CreateTexture(nil, "BACKGROUND")
  swirl.tex:SetTexture("Interface\\AddOns\\Blacktide\\Media\\swirl")
  swirl.tex:SetBlendMode("ADD")
  swirl.tex:SetAllPoints()
  swirl.tex2 = swirl:CreateTexture(nil, "BACKGROUND")       -- (a second one, turning the other way)
  swirl.tex2:SetTexture("Interface\\AddOns\\Blacktide\\Media\\swirl")
  swirl.tex2:SetBlendMode("ADD")
  swirl.tex2:SetVertexColor(BT.UI.colors.bloodText[1], BT.UI.colors.bloodText[2], BT.UI.colors.bloodText[3], 0.7)   -- the accent
  swirl.tex2:SetAllPoints()
  for i, t in ipairs({ swirl.tex, swirl.tex2 }) do
    local ag = t:CreateAnimationGroup()
    ag:SetLooping("REPEAT")
    local r = ag:CreateAnimation("Rotation")
    r:SetDegrees(i == 1 and -360 or 360)
    r:SetDuration(i == 1 and 3 or 5)
    ag:Play()
    t.ag = ag
  end
  local pulse = swirl:CreateAnimationGroup()
  pulse:SetLooping("BOUNCE")
  local a = pulse:CreateAnimation("Alpha")
  a:SetFromAlpha(1)
  a:SetToAlpha(0.45)
  a:SetDuration(0.6)
  pulse:Play()
  swirl.arms = {}
  for i = 1, 4 do
    swirl.arms[i] = krakenArm(swirl)
  end
  local shieldGlow = swirl:CreateTexture(nil, "ARTWORK", nil, 1)
  shieldGlow:SetTexture(noticeMedia .. "alerts\\shieldGlow")
  shieldGlow:SetBlendMode("ADD")
  shieldGlow:SetPoint("CENTER")
  swirl:SetScript("OnUpdate", function(frame, dt)
    frame.elapsed = frame.elapsed + dt
    local time = frame.elapsed
    local effect = frame.previewEffect or BT.db.noticeEffect or "glow"
    local tentacles = effect == "tentacles"
    local glow = effect == "glow"
    local shield = frame.shieldSize
    frame.tex:SetShown(not tentacles and not glow)
    frame.tex2:SetShown(not tentacles and not glow)
    shieldGlow:SetShown(shield ~= nil)
    if shield then
      shieldGlow:SetSize(shield * 4 / 3, shield * 4 / 3)
      shieldGlow:SetAlpha(.66 + .26 * math.cos(time * 5))
    end
    for i, arm in ipairs(frame.arms) do
      local phase = (time - (i - 1) * .34) % (3.1+i*.17)
      local reach = math.max(0, math.min(1, phase / .24, (2.87 - phase) / .38))
      arm:SetShown(tentacles and reach > 0)
      if tentacles and reach > 0 then
        moveArm(arm,frame,time,i,reach)
      end
    end
  end)
  swirl:HookScript("OnHide", function(frame) frame.elapsed = 0 end)
  swirl:Hide()
  return swirl
end

function M.BuildNoticeSample(parent)
  local sample = CreateFrame("Frame", nil, parent)
  sample:SetSize(44, 44)
  local effect = buildSwirl(sample)
  effect:SetAllPoints()
  effect.shieldSize = 20
  effect:Show()
  function sample:SetEffect(value)
    effect.previewEffect = value
    effect:SetShown(value ~= "off")
  end
  local face=CreateFrame("Frame",nil,sample)
  face:SetAllPoints()
  face:SetFrameLevel(effect:GetFrameLevel()+2)
  local shield = face:CreateTexture(nil, "OVERLAY")
  shield:SetSize(20, 20)
  shield:SetPoint("CENTER")
  shield:SetTexture(BT.Config.icon)
  return sample
end

local swirlWatch = CreateFrame("Frame")
local swirlElapsed = 0
swirlWatch:SetScript("OnUpdate", function(_, e)
  swirlElapsed = swirlElapsed + e
  if swirlElapsed < 0.5 then return end
  swirlElapsed = 0
  local on = (M.minimapAlert or 0) > 0 or GetTime() < noticePreviewUntil
  if not on or not BT.db or BT.db.minimap == false or BT.db.noticeEffect == "off" then
    if swirl then swirl:Hide() end
    return
  end
  local t = M.minimapBtn
  if not t or not t:IsVisible() then
    if swirl then swirl:Hide() end
    return
  end
  if not swirl then
    swirl = buildSwirl(UIParent)
    t:HookScript("OnHide",function() swirl:Hide() end)
  end
  -- Keep the pulse behind its own shield, outside any clipped parent.
  local scale = t:GetEffectiveScale() / UIParent:GetEffectiveScale()
  local s = math.max(t:GetWidth() or 30, t:GetHeight() or 30) * 2.2 * scale
  local strata, level = t:GetFrameStrata(), math.max(0, t:GetFrameLevel() - 1)
  swirl.shieldSize = t:GetWidth() * scale
  if swirl.target ~= t or swirl:GetWidth() ~= s or swirl:GetFrameStrata() ~= strata or swirl:GetFrameLevel() ~= level then
    swirl.target = t
    swirl:ClearAllPoints()
    swirl:SetPoint("CENTER", t, "CENTER")
    swirl:SetSize(s, s)
    swirl:SetFrameStrata(strata)
    swirl:SetFrameLevel(level)
    for _,arm in ipairs(swirl.arms) do arm:SetFrameLevel(swirl:GetFrameLevel()) end
  end
  swirl:Show()
end)

-- a tab's "something is waiting" glow and count (0 hides it); the minimap
-- button shows the Quarterdeck's too
-- the minimap button's count: the Quarterdeck's (officers) + unread bounties;
-- red a while when a wanted player is near
M.qdAlert, M.bountyAlert, M.nearUntil = 0, 0, 0
local function paintMinimap()
  M.minimapAlert = (M.qdAlert or 0) + (M.bountyAlert or 0) + (tabAlerts.professions or 0) + (M.pitAlert or 0)
  local red = GetTime() < (M.nearUntil or 0)
  if M.minimapBtn and M.minimapBtn.SetAlert then M.minimapBtn:SetAlert(M.minimapAlert, red) end
  if M.minimapAlert <= 0 and GetTime() >= noticePreviewUntil and swirl then swirl:Hide(); swirl.target = nil end
end
M.PaintMinimap = paintMinimap

function M.UpdateGamePitAlert()
  local n = #BT.GamePit.PendingInvites()
  if n == M.pitAlert then return end
  M.pitAlert = n
  paintMinimap()
end
if type(BT.GamePit) == "table" and BT.GamePit.OnChange then
  BT.GamePit.OnChange(M.UpdateGamePitAlert)
end

function M.UpdateBountyAlert()
  M.bountyAlert = (BT.Bounty and BT.Bounty.Unread and BT.db and BT.db.bountyNotices ~= false) and #BT.Bounty.Unread() or 0
  if not BT.db or BT.db.bountyNotices == false then M.nearUntil=0 end
  paintMinimap()
end

-- a wanted player is near: the button goes red for 30 seconds
function M.BountyNear()
  if not BT.db or BT.db.bountyNotices == false then return end
  M.nearUntil = GetTime() + 30
  M.nearName = nil
  paintMinimap()
  BT.After(31, paintMinimap)
end

function M.SetTabAlert(key, n)
  tabAlerts[key] = n or 0
  if key=="professions" then paintMinimap() end
  if key == "announce" then
    M.qdAlert = n or 0
    paintMinimap()
  end
  if not win then return end
  for i, d in ipairs(TAB_DEFS) do
    if d.key == key and tabs[i] then tabs[i].button:SetAlert(n) end
  end
end

-- Keep categories separate for the tooltip, combine them for the badge.
function M.SetCouncilAlerts(joins,book)
  joins,book=tonumber(joins) or 0,tonumber(book) or 0
  if not BT.IsOfficerSelf() then joins,book=0,0 end
  if M.councilJoins==joins and M.councilBook==book then return end
  M.councilJoins,M.councilBook=joins,book
  M.SetTabAlert("announce",joins+book)
end

function M.IsTabShown(key)
  if not win or not win:IsShown() then return false end
  local d = TAB_DEFS[current]
  return d ~= nil and d.key == key
end

-- Keep Campfire under its reader so closing the book restores the hub and pad focus.
function M.CampBookWidth()
  return BT.Skins.Current().navigation=="horizontal" and MAIN_WIDTH or 780
end
function M.PlaceCampBook(book)
  local scale=book:GetScale()
  if type(scale)=="number" and UIParent then
    book:SetScale(math.min(scale,UIParent:GetWidth()/(book:GetWidth()+20),
      UIParent:GetHeight()/(book:GetHeight()+20)))
  end
  book:ClearAllPoints()
  book:SetPoint("CENTER",M.IsTabShown("roleplay") and win or UIParent,"CENTER")
end

function M.OpenTab(key)
  for i, d in ipairs(TAB_DEFS) do
    if d.key == key then M.Open(i) return end
  end
end

function M.UpdateHint()
  if not win then return end
  win.hintFn = function()
    local t = tabs[current]
    local s = t and (t.panel.hintFn and t.panel.hintFn() or L[t.panel.hintKey or "hint_list"]) or ""
    -- the Back button shows its (B) itself: no "[B] ..." in the legend then
    if win.backBtn and win.backBtn:IsShown() then s = s:gsub("%s*%[B%][^%[]*", "") end
    return s
  end
  win:UpdateHint()
end
UI.OnRefresh(function() M.UpdateTitle(); M.UpdateHint() end)

local function build()
  -- contentTop 84: room under the big crest (the top rows no longer touch it)
  local horizontal = BT.Skins.Current().navigation == "horizontal"
  local width=M.CampBookWidth()
  win = UI.Window("BlacktideMainFrame", width, 600, "title",
    { crest = not horizontal, topTabs = horizontal, contentTop = 84, plaqueW = 300, main = true })
  local tabBar = horizontal and UI.TopTabBar(win)
  local x = 26 -- reserve the ends of the row for the controller shoulder hints
  local available = width - 2 - 52
  local councilWidth=150
  local regularWidth = math.floor((available - councilWidth) / (#TAB_DEFS - 1))

  for i, d in ipairs(TAB_DEFS) do
    local panel = d.build()
    panel:SetParent(win.content)
    if horizontal and (i==1 or d.key=="spoils") then
      -- Keep the sidebar and fixed-width tools together inside the new frame.
      panel:SetScale((width-40)/(1004-40))
      panel:SetAllPoints(win.content)
    elseif not horizontal and d.key=="spoils" then
      panel:SetScale(740/930)
      panel:SetAllPoints(win.content)
    elseif horizontal then
      panel:SetPoint("TOP",win.content,"TOP",0,0)
      panel:SetPoint("BOTTOM",win.content,"BOTTOM",0,0)
      panel:SetWidth(740)
    else
      panel:SetAllPoints(win.content)
    end
    panel:Hide()
    local function click()
      if isLocked(i) then return end
      selectTab(i)
    end
    local b
    if horizontal then
      local width = i == 1 and councilWidth or regularWidth
      b = UI.TopTab(tabBar, x, width, d.key=="vault" and "vault_short" or "tab_" .. d.key, "tab_tip_" .. d.key, d.key=="announce", click, d.topIcon and d.icon)
      x = x + width
    else
      b = UI.SideTab(win, i, d.icon, "tab_" .. d.key, "tab_tip_" .. d.key, click)
    end
    tabs[i] = { button = b, panel = panel }
    b:SetAlert(tabAlerts[d.key] or 0)
  end

  -- controller: LB/RB flank the horizontal row or the original side tabs
  local function padTabIcon(token, label, y)
    local t = UI.Text(tabBar or win, BT.Font("GameFontHighlightSmall"))
    if horizontal then
      t:SetSize(22, 22)
      t:SetPoint(token=="PADLSHOULDER" and "LEFT" or "RIGHT", tabBar,
        token=="PADLSHOULDER" and "LEFT" or "RIGHT", token=="PADLSHOULDER" and 2 or -2, 0)
    else
      t:SetSize(30, 30)
      t:SetPoint("CENTER", win, "TOPRIGHT", 21, y)
    end
    t:SetText(UI.PadIcon(token, horizontal and 18 or 26, label))
    t:SetJustifyH("CENTER")
    t:Hide()
    return t
  end
  local lastY = -54 - (#TAB_DEFS - 1) * 52 - 48
  win.padLB = padTabIcon("PADLSHOULDER", "LB", -36)
  win.padRB = padTabIcon("PADRSHOULDER", "RB", lastY - 18)
  -- Reflow both navigation styles when the officer permission changes. Keep
  -- the full tab array so commands and shoulder navigation retain stable indices.
  local lastOfficer
  layoutTabs = function()
    local officer = not isLocked(1)
    local count, mask = 0, ""
    for i = 1, #TAB_DEFS do
      local show = not isLocked(i)
      mask = mask .. (show and "1" or "0")
      if show then count = count + 1 end
    end
    if lastOfficer == mask then return end
    lastOfficer = mask
    local normalWidth = math.floor((available - (officer and councilWidth or 0)) / (count - (officer and 1 or 0)))
    local position, left = 0, 26
    for i, t in ipairs(tabs) do
      local b, show = t.button, not isLocked(i)
      b:SetLocked(not show)
      b:SetShown(show)
      if show then
        position = position + 1
        if horizontal then
          local width = i == 1 and councilWidth or normalWidth
          b:SetLayout(left, width)
          if TAB_DEFS[i].key=="vault" then
            b.label:SetText(BT.ModuleLabels and BT.ModuleLabels.Get("tab_vault") or L.vault_short)
          end
          left = left + width
        else
          b.baseY = -54 - (position - 1) * 52
          b:SetActive(b.active)
        end
      end
    end
    if horizontal then
      -- The selected tab may have moved or resized even if its key is unchanged.
      tabBar.selectedTab = false
      if not isLocked(current) and tabs[current].button.active then
        tabBar:SelectTab(tabs[current].button)
      end
    else
      win.padRB:ClearAllPoints()
      win.padRB:SetPoint("CENTER", win, "TOPRIGHT", 21, -54 - (count - 1) * 52 - 48 - 18)
    end
  end
  layoutTabs()
  UI.OnRefresh(M.RefreshModuleLabels)
  M.RefreshModuleLabels()

  updatePadTabs = function()
    local on = BT.GamePad.UIActive() and BT.GamePad.HasFocus(win)
    local function update(hint, dir)
      local available = adjacentTab(dir) ~= nil
      hint:SetAlpha(available and 1 or 0.5)
      local shade = available and 1 or 0.72
      hint:SetTextColor(shade, shade, shade)
      hint:SetShown(on)
    end
    update(win.padLB, -1)
    update(win.padRB, 1)
  end
  UI.padWatchers[#UI.padWatchers + 1] = updatePadTabs
  win:HookScript("OnShow", updatePadTabs)

  win.ctx.onAction = function(action)
    if action == "PREV" or action == "NEXT" then
      local idx = adjacentTab(action == "PREV" and -1 or 1)
      if idx then selectTab(idx) end
      return
    end
    local t = tabs[current]
    if action == "BACK" then
      if t.panel.onBack and t.panel.onBack() then return end
      win:Hide()
      return
    end
    if t.panel.onAction then t.panel.onAction(action) end
  end

  -- Opening the window starts from the beginning (first tab, each tab at its
  -- start) unless Rigging says "Reopen where I left"; a window opened on a
  -- given tab (a command, a link) goes there.
  win.OnWindowShow = function()
    if not BT.db.reopenLast and not M.explicitOpen then
      current = 1
      for _, t in ipairs(tabs) do if t.panel.ResetView then pcall(t.panel.ResetView) end end
    end
    M.explicitOpen = nil
    selectTab(current)
  end
  -- Back: our own button, bottom right of the window (every section's), (B)
  win.backBtn = UI.Button(win.content, 100, 24, "back", function()
    local t = tabs[current]
    if t and t.panel.onBack then t.panel.onBack() end
    updateBack()
  end)
  win.backBtn:SetPoint("BOTTOMRIGHT", win.content, "BOTTOMRIGHT", 0, 0)
  win.backBtn:SetFrameLevel(win.content:GetFrameLevel() + 20)
  win.backBtn:SetPadKey("PAD2")
  win.backBtn:Hide()
  win:HookScript("OnHide", function() closeChildren(nil) end)   -- (closing the main window closes its children)
  -- rank changes (promoted / demoted): hide/reveal and reflow immediately
  local function refreshLocks()
    if win:IsShown() and isLocked(current) then selectTab(2) end
    layoutTabs()
    updatePadTabs()
  end
  BT.On("GUILD_ROSTER_UPDATE", refreshLocks)
  M.RefreshLocks = refreshLocks
end

-- Non-members are directed to Discord; no in-game recruitment workflow.
local function gate()
  if BT.InGuild() then return true end
  if BT.GuildLoading() then
    BT.Print(BT.L.guild_loading)
    BT.RequestRoster(true)
    return false
  end
  if win and win:IsShown() then win:Hide() end
  BT.Print(BT.L.not_in_guild)
  return false
end

function M.Open(tabIndex)
  if not BT.db or not gate() then return end
  if tabIndex and isLocked(tabIndex) then return end
  if not win then build() end
  if tabIndex then current = tabIndex; M.explicitOpen = true end
  if win:IsShown() then
    selectTab(current)
  else
    win:Show()
  end
end

function M.Toggle()
  if not BT.db or not gate() then return end
  if not win then build() end
  if win:IsShown() then win:Hide() else win:Show() end
end

function _G.BlacktideToggle() M.Toggle() end
-- Legacy numeric shortcuts predate the move of Company Vault.
function _G.BlacktideDiscoverNote()
  BT.Modules.Call("deeds","Engine","Notes","compass")
end

function _G.BlacktideOpenTab(i)
  if type(i)=="string" then M.OpenTab(i) else M.Open(({[3]=4,[4]=5,[5]=6,[6]=7,[7]=3})[i] or i) end
end

-- ---------------------------------------------------------------------------
--  Minimap button
-- ---------------------------------------------------------------------------
local btn
local atan2 = math.atan2 or math.atan

function M.MinimapOffset(angle, width, height, shape)
  local x, y = math.cos(angle), math.sin(angle)
  local rx = (width and width > 0 and width or 140) / 2 + 5
  if shape == "SQUARE" then
    local ry = height and height > 0 and height / 2 + 5 or rx
    local r = 1 / math.max(math.abs(x) / rx, math.abs(y) / ry)
    return x * r, y * r
  end
  return x * rx, y * rx
end

function M.UpdateMinimap()
  if not btn then return end
  if BT.db.minimap then btn:Show() else btn:Hide() end
  local a = math.rad(BT.db.minimapAngle or 215)
  btn:ClearAllPoints()
  -- sit on the minimap's rim: radius follows the real minimap size (it differs on Forever)
  local shape = GetMinimapShape and GetMinimapShape()
  local x, y = M.MinimapOffset(a, Minimap:GetWidth(), Minimap:GetHeight(), shape)
  btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
  if btn:GetParent() == Minimap then
    local strata = Minimap:GetFrameStrata()
    btn:SetFrameStrata((strata == "LOW" or strata == "BACKGROUND") and "MEDIUM" or strata)
    btn:SetFrameLevel(math.max(8, Minimap:GetFrameLevel() + 2))
  end
end

local function buildMinimap()
  btn = CreateFrame("Button", "BlacktideMinimapButton", Minimap)
  btn:SetSize(30, 30)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(8)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:RegisterForDrag("LeftButton")

  -- the Blacktide shield on its own (no round border), lit up on hover
  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(BT.Config.icon)
  icon:SetAllPoints()
  -- Pending council tasks / join requests and unread bounties.
  UI.AddAlert(btn, icon, 10, true)
  btn:SetAlert(M.minimapAlert or 0)
  M.minimapBtn = btn
  Minimap:HookScript("OnSizeChanged", function()
    if btn:GetParent() == Minimap then M.UpdateMinimap() end
  end)
  local glow = btn:CreateTexture(nil, "HIGHLIGHT")
  glow:SetTexture(BT.Config.icon)
  glow:SetAllPoints()
  glow:SetBlendMode("ADD")
  glow:SetAlpha(0.35)
  btn:SetScript("OnMouseDown", function() icon:SetPoint("TOPLEFT", 1, -1); icon:SetPoint("BOTTOMRIGHT", 1, -1) end)
  btn:SetScript("OnMouseUp", function() icon:SetAllPoints() end)

  btn:SetScript("OnClick", function(_, button)
    if button == "RightButton" then M.OpenTab("settings") return end
    -- unread bounties: Shift-click marks them all read; a click opens the newest
    local unread = (M.bountyAlert or 0) > 0 and BT.Bounty.Unread() or {}
    if IsShiftKeyDown and IsShiftKeyDown() and #unread > 0 then BT.Bounty.MarkAllRead() return end
    if (M.pitAlert or 0) > 0 then BT.GamePit.OpenInvites() return end
    if #unread > 0 and BT.Roleplay and BT.Roleplay.ShowBounty then
      BT.Roleplay.ShowBounty(unread[1].b.id)
      BT.Bounty.MarkRead(unread[1].b.id)
      return
    end
    if (M.qdAlert or 0)>0 and BT.IsOfficerSelf() and not M.IsTabShown("announce") then
      M.OpenTab("announce")
      return
    end
    if (tabAlerts.professions or 0)>0 then
      M.OpenTab("professions")
      if M.IsTabShown("professions") then BT.Professions.Orders.Open() end
      return
    end
    M.Toggle()
  end)
  btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Blacktide", 0.98, 0.86, 0.6)
    GameTooltip:AddLine("/bt", 1, 1, 1)
    if (M.pitAlert or 0) > 0 then
      GameTooltip:AddLine(L.gp_title .. " · " .. L.gp_inbox .. " (" .. M.pitAlert .. ")", 1, .82, 0)
    end
    if (tabAlerts.professions or 0)>0 then GameTooltip:AddLine(L.order_title.." · "..tabAlerts.professions,1,.82,0) end
    if BT.IsOfficerSelf() and (M.qdAlert or 0)>0 then
      GameTooltip:AddLine(L.tab_announce, 1, 0.82, 0)
      if (M.councilJoins or 0)>0 then GameTooltip:AddLine(BT.Lf("qd_guild_sub",M.councilJoins),1,1,1) end
      if (M.councilBook or 0)>0 then GameTooltip:AddLine(BT.Lf("qd_handbook_sub",M.councilBook),1,1,1) end
    end
    local unread = (M.bountyAlert or 0) > 0 and BT.Bounty.Unread() or {}
    if #unread > 0 then
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(BT.Lf("bounty_notice_head", #unread), 1, 0.82, 0)
      for i, u in ipairs(unread) do
        if i > 6 then break end
        local b = u.b
        -- (a kill I may confirm says so: nothing verifies it but an officer)
        local slain = BT.Bounty.CanConfirmKill(b) and "bounty_notice_confirm" or "bounty_notice_claimed"
        GameTooltip:AddLine((u.kind == "claimed" and BT.Lf(slain, BT.Bounty.Display(b), b.slainBy or "?")
          or BT.Lf("bounty_notice_new", BT.Bounty.Display(b), BT.Bounty.Money(b.reward), b.by or "?")), 0.9, 0.9, 0.9)
      end
      GameTooltip:AddLine(L.bounty_notice_hint, 0.6, 0.6, 0.6, true)
    end
    if GetTime() < (M.nearUntil or 0) then GameTooltip:AddLine(L.bounty_notice_near, 1, 0.3, 0.25, true) end
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  btn:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local px, py = GetCursorPosition()
      local s = Minimap:GetEffectiveScale()
      BT.db.minimapAngle = math.deg(atan2(py / s - my, px / s - mx))
      M.UpdateMinimap()
    end)
  end)
  btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  M.UpdateMinimap()
end

BT.On("PLAYER_LOGIN", function()
  BT.After(0.5, function()
    if not btn then buildMinimap() end
    -- unread bounties and "wanted player near" on the minimap button (Bounty.lua)
    if BT.Bounty then
      BT.Bounty.OnNotice = M.UpdateBountyAlert
      BT.Bounty.OnNear = function() M.BountyNear() end
    end
    M.UpdateBountyAlert()
    if BT.Quarterdeck and BT.Quarterdeck.UpdateAlert then BT.Quarterdeck.UpdateAlert() end
  end)
end)

-- ---------------------------------------------------------------------------
--  Slash commands
-- ---------------------------------------------------------------------------
local function has(path)
  local t = _G
  for part in path:gmatch("[^%.]+") do
    if type(t) ~= "table" then return false end
    t = t[part]
    if t == nil then return false end
  end
  return true
end

local function debug()
  BT.Print("Blacktide v" .. BT.Config.version .. " / interface " .. tostring(select(4, GetBuildInfo())))
  BT.Print("Guild: " .. tostring(BT.GuildName()) .. "  | roster: " .. tostring(BT.rosterCount) ..
           "  | officer: " .. tostring(BT.IsOfficerSelf()) .. (BT.DevOfficer() and " (test mode)" or "") .. "  | gamepad UI: " .. tostring(BT.GamePad.UIActive()))
  local checks = {
    "C_ChatInfo.SendAddonMessage", "C_ChatInfo.RegisterAddonMessagePrefix", "ChatFrame_AddMessageEventFilter",
    "C_ChatBubbles.GetAllChatBubbles", "C_TradeSkillUI.GetBaseProfessionInfo", "C_TradeSkillUI.GetAllRecipeIDs",
    "C_TradeSkillUI.GetRecipeInfo", "C_TradeSkillUI.GetRecipeSchematic", "C_Spell.GetSpellName",
    "C_Spell.GetSpellTexture", "C_SpellBook.IsSpellKnown", "C_Item.GetItemInfo", "C_Item.GetItemIconByID",
    "C_GuildInfo.GuildRoster", "C_PartyInfo.InviteUnit", "C_GamePad.IsEnabled",
    "SetOverrideBindingClick", "RegisterStateDriver", "CLASS_ICON_TCOORDS",
    "CombatLogGetCurrentEventInfo", "GetPlayerInfoByGUID", "GetServerTime", "RACE_ICON_TCOORDS",
    "GetCoinTextureString", "C_NamePlate.GetNamePlates",
  }
  local missing = {}
  for _, c in ipairs(checks) do
    if not has(c) then missing[#missing + 1] = c end
  end
  if #missing == 0 then
    BT.Print("All APIs present.")
  else
    BT.Print("|cffd8423fMissing:|r " .. table.concat(missing, ", "))
  end
  if BT.Alerts and BT.Alerts.RidingDebug then BT.Alerts.RidingDebug() end
end

local FLIP_LABELS = {
  minimap = "opt_minimap", alerts = "opt_alerts", emblemChat = "opt_emblem_chat", alertSound = "opt_alert_sound",
}
local function flip(key)
  BT.db[key] = not BT.db[key]
  BT.Print(L[FLIP_LABELS[key]] .. ": " .. (BT.db[key] and L.on or L.off))
end

SLASH_BLACKTIDE1 = "/blacktide"
SLASH_BLACKTIDE2 = "/bt"
SlashCmdList["BLACKTIDE"] = function(input)
  if not BT.db then return end
  local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  if cmd == "" then
    M.Toggle()
  elseif cmd == "perf" then
    BT.Perf()
  elseif cmd == "invites" then
    BT.Crew.Invitations()
  elseif cmd == "raidstart" then
    BT.LootRoll.StartRaid(true)
  elseif cmd == "declare" then
    -- who runs the raid's Dad KP: the board (like a ready check); a raider: my window
    local S = BT.RaidPointsSession
    -- (the master looter who may run it: starts the raid's Dad KP if it hasn't yet)
    -- a raider asked by a master looter: my window; else try to start it here, saying why not
    if S and S.Quick and S.Quick() and BT.DeclareUI then BT.DeclareUI.Board()
    elseif BT.LootRoll and BT.LootRoll.RequestDeclaration and BT.LootRoll.RequestDeclaration(true) then
    elseif BT.DeclareUI and BT.DeclareUI.OpenMine() then
    elseif BT.LootRoll and BT.LootRoll.StartRaid and BT.LootRoll.StartRaid(true) and BT.DeclareUI then BT.DeclareUI.Board() end
  elseif cmd == "standby" then
    if BT.RaidPointsSession and BT.RaidPointsSession.AskStandby then BT.RaidPointsSession.AskStandby() end
  elseif cmd == "truco" or cmd == "games" or cmd == "pit" then
    BT.GamePit.OpenWindow()                     -- (Truco is hidden for now)
  elseif cmd == "screenshot" then
    -- for pictures: no BETA badges, and Deeds shown; on this screen only, until /reload
    BT.ScreenshotMode = not BT.ScreenshotMode
    BT.UI.SetBetaBadges(not BT.ScreenshotMode)
    -- (the example, rebuilt: you are Lakertman in it now, or yourself again)
    local D = BT.RaidPointsDemo
    if D and D.Previewing() then D.Preview(true, BT.me); if BT.RaidPoints.RefreshOpen then BT.RaidPoints.RefreshOpen() end end
    if M.RefreshLocks then pcall(M.RefreshLocks) end
    if BT.Roleplay and BT.Roleplay.RefreshHub then pcall(BT.Roleplay.RefreshHub) end
    BT.Print(BT.ScreenshotMode and L.screenshot_on or L.screenshot_off)
  elseif cmd == "layer" then
    if BT.GuildMap and BT.GuildMap.Diagnose then BT.GuildMap.Diagnose() end
  elseif cmd == "mention" then
    BT.Mentions.Preview(rest:lower()=="rank")
  elseif cmd == "deeds" then
    local sub,args=rest:match("^(%S*)%s*(.*)$")
    sub=sub:lower()
    if sub=="drafts" then BT.Modules.Call("deeds","Engine","Drafts")
    elseif sub=="inbox" then BT.Modules.Call("deeds","Engine","Inbox")
    elseif sub=="notes" or sub=="note" then BT.Modules.Call("deeds","Engine","Notes",args)
    else BT.Modules.Call("deeds","Reader","Book") end
  elseif cmd == "minimap" then
    flip("minimap")
    M.UpdateMinimap()
  elseif cmd == "alert" or cmd == "alerts" then
    flip("alerts")
  elseif cmd == "logo" then
    flip("emblemChat")
  elseif cmd == "sound" then
    flip("alertSound")
  elseif cmd=="coin" or cmd=="tidecoin" then BT.Tidecoin.Open()
  elseif cmd == "raidtest" then
    BT.BossKills.Trial(rest)
  elseif cmd == "test" then
    BT.Previews.Open(rest)
  elseif cmd == "lang" then
    local v = rest:lower()
    if v == "auto" or v == "en" or v == "es" or v == "fr" or v == "pt" then
      BT.db.lang = v
      BT.SetLanguage(v)
      BT.Print(L.opt_lang .. ": " .. L["lang_" .. v])
    else
      BT.Print(L.help_lang)
    end
  elseif cmd == "news" then BT.News.Open()
  elseif cmd == "setup" then
    if rest:lower()=="officer" then BT.Modules.Call("administration","Engine","OfficerGuide") else BT.Welcome.Open() end
  elseif cmd == "skin" then
    local skin = rest:lower()
    if skin == "blacktide" or skin == "horde" then
      BT.db.skin = skin
      BT.db.hordeSkinOptIn = skin == "horde" or nil
      BT.Print(L.opt_skin .. ": " .. BT.Skins.Name(skin))
      if skin ~= BT.Skins.Current().id then BT.Print(L.skin_reload) end
    else
      BT.Print(SLASH_BLACKTIDE2 .. " skin blacktide|horde")
    end
  elseif cmd == "gamepad" then
    local v = rest:lower()
    if v == "auto" or v == "on" or v == "off" then
      BT.db.gamepad = v
      BT.GamePad.Reapply()
      M.UpdateHint()
      BT.Print(L.opt_gamepad .. ": " .. L[v])
    elseif v == "status" then
      BT.Print(BT.GamePad.Status())
    elseif v == "glow" then               -- the game's focus glow / our own drawn one
      BT.db.padGlow = (BT.db.padGlow == "native") and "own" or "native"
      UI.UpdateGlows()
      BT.Print("gamepad glow: " .. (BT.db.padGlow == "native" and "game (native)" or "Blacktide"))
    elseif v == "debug" then              -- (temporary) what the right stick does
      BT.GamePad.debug = not BT.GamePad.debug
      BT.Print("gamepad debug: " .. tostring(BT.GamePad.debug))
    else
      BT.Print(L.help_gamepad)
    end
  elseif cmd == "rp" or cmd == "profile" then
    if rest:lower()=="view" then BT.Players.ShowProfile(BT.me,true) else BT.NativeRP.Open() end
  elseif cmd=="vault" then
    if rest:lower()=="check" then BT.Vault.Check() else BT.Modules.Call("administration","Reader","Vault") end
  elseif cmd == "bank" then
    local v = rest:lower()
    if v == "check" then BT.Bank.Check()
    elseif v == "vault" or v == "items" then BT.Modules.Call("administration","Reader","Vault")
    elseif v == "log" then BT.Bank.OpenLog()
    else BT.Bank.OpenBoard() end
  elseif cmd == "join" then
    BT.Print(BT.L.not_in_guild)
  elseif cmd == "guild" or cmd == "gm" then
    BT.Guild.Open()
  elseif cmd == "requests" then
    BT.Print(BT.L.recruitment_discord)
  elseif cmd == "ctest" then
    BT.Network.TestChat(nil, rest)
  elseif cmd == "claims" then
    BT.AltClaims.Open()
  elseif cmd == "bounty" or cmd == "bounties" then
    local sub = rest:lower()
    if sub == "clear" then
      local items = {}
      if BT.IsOfficerSelf() then items[#items + 1] = { text = L.bounty_clear_guild, onClick = function() BT.Bounty.Wipe(true) end } end
      items[#items + 1] = { text = L.bounty_clear_me, onClick = function() BT.Bounty.Wipe(false) end }
      items[#items + 1] = { text = L.cancel }
      BT.UI.Menu(L.bounty_clear_q, items)
    elseif sub == "debug" then
      BT.Bounty.Debug()
    elseif sub == "probe" then
      BT.Bounty.LookProbe()          -- (test) what the game lets us save of the target's looks
    else
      BT.Roleplay.OpenBoard()
    end
  elseif cmd == "raidpoints" or cmd == "spoils" then
    if rest:lower()=="demo" then BT.RaidPointsDemo.Open()
    elseif rest:lower()=="example" then
      BT.Print(BT.RaidPointsDemo.Preview(not BT.RaidPointsDemo.Previewing(),BT.me) and BT.L.raid_preview_note or BT.L.raid_preview_off)
      M.OpenTab("spoils")
    elseif rest:lower()=="screens" then BT.RaidPoints.LoadScreens()
    elseif rest:lower():match("^band") then BT.RaidPoints.Band(rest:match("^%S+%s*(.*)$"))
    elseif rest:lower()=="crew" or rest:lower()=="planner" then BT.RaidCrewPlanner.Open()
    elseif rest:lower()=="export" then BT.RaidExport.Menu()
    elseif rest:lower()=="why" then BT.RaidPointsSession.Debug()
    elseif rest:lower():match("^pra") then          -- (practice; a typo like "practie" too)
      -- /bt spoils practice [2 | off]: a quick raid that saves and sends nothing
      local arg=rest:lower():match("^%a+%s*(%S*)")
      if arg=="off" then BT.RaidLedger.StopPractice() else BT.RaidLedger.StartPractice(arg=="2" and 2 or 1) end
    elseif rest:lower()=="admin" then
      if BT.RaidPointsAdministration.Allowed() then M.OpenTab("spoils");BT.RaidPointsAdministration.Open() end
    else M.OpenTab("spoils") end
  elseif cmd == "loot" or cmd == "roll" then
    BT.LootRollUI.Slash()
  elseif cmd == "musters" or cmd == "muster" then
    BT.Voyages.Slash((rest or ""):lower())
  elseif cmd == "emblem" then
    BT.Print(BT.Emblem.Process(rest))
  elseif cmd == "vc" then
    BT.Voice.Open()
  elseif cmd == "warband" or cmd == "lfg" then
    BT.Warband.Open()
  elseif cmd == "sos" then
    BT.HelpCall.Send()                 -- call the guild and the Company after a PvP death (HelpCall.lua)
  elseif cmd == "records" or cmd == "record" or cmd == "fish" or cmd == "fishing" then
    BT.RecordsUI.Open()                -- guild totals and biggest catches (Records.lua)
  elseif cmd == "bug" or cmd == "report" then
    BT.BugReport.Open()
  elseif cmd=="discover" or cmd=="discovery" or cmd=="compass" then
    BT.Modules.Call("deeds","Engine","Notes","compass")
  elseif cmd == "note" or cmd == "notes" then
    BT.Modules.Call("deeds","Engine","Notes",rest or "")
  elseif cmd == "channel" then
    local sub, a1, a2 = rest:match("^(%S*)%s*(%S*)%s*(%S*)")
    sub = (sub or ""):lower()
    if sub == "new" then BT.Network.NewChannel()
    elseif sub == "set" then BT.Network.SetChannel(a1, a2)
    elseif sub == "show" then BT.Network.ShowChannel()
    elseif sub == "clear" then BT.Network.ClearChannel()
    else BT.Print(L.help_channel) end
  elseif cmd == "bst" then
    if rest:lower():match("^%s*status%s*$") then BT.Trust.PrintStatus()
    elseif rest:lower():match("^%s*sync%s*$") then BT.TrustSync.Debug()
    elseif rest:lower():match("^%s*distribution%s*$") then BT.TrustSync.Distribution()
    elseif rest:lower():match("^%s*live%s*$") then BT.TrustSync.ToggleLive()
    elseif rest:lower():match("^%s*setup%s*$") then BT.TrustSetup.Open()
    elseif rest:lower():match("^%s*renew%s*$") then BT.TrustRenewal.Open()
    else BT.Trust.OpenImport() end
  elseif cmd == "authority" then
    if BT.Trust.Enabled() then BT.Trust.OpenImport() else BT.Security.OpenKeyWindow() end
  elseif cmd == "chat" or cmd == "company" then
    local sub = rest:lower():match("^%s*(%S*)")
    if sub == "status" then BT.Print(BT.Network.ChatDiagnostics())
    elseif sub == "secure" then
      if rest:lower():match("^%s*secure%s+confirm%s*$") then BT.Fleet.New(true)
      else BT.Print(L.fleet_private_confirm) end
    elseif sub == "reconnect" then BT.Company.Reconnect()
    elseif sub == "new" then BT.Company.New() else BT.Company.Show() end      -- the Fleet's own channel (officers: details; members: state, ask again)
  elseif cmd == "guide" or cmd == "handbook" then
    BT.Handbook.Open(true)                      -- officers: the Officer's Handbook; everyone else: the Crew Guide
  elseif cmd == "gow" then
    BT.GoWShare.Diagnose()                      -- what Guilds of WoW gave, under which name
  elseif cmd == "grudges" or cmd == "grudgekeeper" then
    local sub = rest:lower():match("^%s*(%S*)")
    if sub == "wanted" then BT.GrudgeLink.ShowWanted()       -- enemies who killed guildmates
    elseif sub == "adopt" then BT.GrudgeLink.AskAdopt()     -- my own orders as my Blacktide bounties
    else BT.GrudgeLink.Show() end               -- Grudgekeeper's kill orders, read only
  elseif cmd == "network" then
    if rest:lower():match("^%s*compact%s*$") then
      BT.db.chatCompactOnly=not BT.db.chatCompactOnly
      BT.Print("Compact Company chat: "..(BT.db.chatCompactOnly and "ON - older clients cannot read compact messages." or "OFF - mixed-version compatibility."))
    end
    BT.Comms.TransportStatus()
    BT.ChatTransport.Status()
  elseif cmd == "bridge" then
    BT.Network.BridgeStatus()                   -- why the other ship's chat does (not) reach guildmates without the addon
  elseif cmd == "hunters" or cmd == "slayers" or cmd == "leaderboard" then
    BT.Rivals.Open("hunters")                   -- the Fleet's leaderboard
  elseif cmd == "unpaid" then
    BT.Rivals.Open("unpaid")                    -- bounty gold owed for more than 3 days
  elseif cmd == "rivals" or cmd == "rival" then
    BT.Rivals.Open()                            -- enemy guilds against the Fleet (kills / deaths)
  elseif cmd == "members" then
    BT.Crew.Open()                              -- the company crew: both guilds, alts under their main
  elseif cmd == "main" then
    if rest:lower():match("^%s*debug") then BT.Links.Debug() else BT.Links.OpenMine() end   -- my characters, pick my main
  elseif cmd == "alt" then
    -- a character of another game account: /bt alt add Name, /bt alt remove Name
    local verb, who = (rest or ""):match("^%s*(%S*)%s*(.-)%s*$")
    verb = (verb or ""):lower()
    if verb == "add" then BT.Links.RequestLink(who)
    elseif verb == "remove" then if not BT.Links.Unlink(who) then BT.Print(BT.L.links_other_usage) end
    else BT.Links.PromptLinkOther() end
  elseif cmd == "alts" then
    BT.Links.OpenUnlinked()                     -- officers: characters with no confirmed main
  elseif cmd == "officers" then
    -- the signed company officers list (Officers.lua): see it, sign it
    if rest:lower():match("^%s*publish") then BT.Officers.Publish() else BT.Officers.Status() end
  elseif cmd == "registry" then
    BT.Registry.Debug()
    BT.Registry.Announce()
  elseif cmd == "intelligence" or cmd == "intel" then
    BT.Intelligence.OpenDebug() -- read-only; Lakhae or actual officers
  elseif cmd == "guildlog" then
    BT.GuildLog.Open()                 -- who promoted / demoted / invited whom (officers)
  elseif cmd == "dice" then
    -- /bt dice [n]: the die of that result (1-160), or one of each from 61 up
    local n = tonumber(rest:match("^%s*(%d+)"))
    if n then BT.DiceRolls.Preview(math.max(1, math.min(160, n)), math.max(1, math.min(160, n)))
    else for _, v in ipairs({ 70, 90, 110, 130, 155 }) do BT.DiceRolls.Preview(v, v) end end
  elseif cmd == "streak" then
    BT.KillStreak.Test()               -- what a kill streak looks like (nothing is sent)
  elseif cmd == "blacklist" then
    BT.Blacklist.Open()                -- quick exits and blacklisted ex-members (officers, both guilds)
  elseif cmd == "debug" then
    debug()
  elseif cmd=="dev" and BT.ToggleDevOfficer() then
    if M.RefreshLocks then M.RefreshLocks() end
    if BT.Settings and BT.Settings.RefreshAnnounce then BT.Settings.RefreshAnnounce() end
  else
    BT.Print(L.help_title)
    for _, k in ipairs({ "help_toggle", "help_minimap", "help_alert", "help_logo", "help_sound",
                         "help_lang", "help_gamepad", "help_bounty", "help_loot", "help_musters", "help_guild", "help_guildlog", "help_channel", "help_bank", "help_authority", "help_bst", "help_officers", "help_guide", "help_chat", "help_members", "help_main", "help_alts", "help_sos", "help_claims", "help_warband", "help_vc", "help_records", "help_bug", "help_note", "help_ctest", "help_raidtest", "help_test", "help_news", "help_setup", "help_emblem", "help_debug" }) do
      DEFAULT_CHAT_FRAME:AddMessage("  " .. L[k])
      if k=="help_bst" then
        DEFAULT_CHAT_FRAME:AddMessage("  "..BT.TrustSetup.Help())
        if BT.TrustRenewal then DEFAULT_CHAT_FRAME:AddMessage("  /bt bst renew - "..BT.TrustRenewal.Label()) end
      end
    end
  end
end

-- (a window opened by a /bt command is not a child of the main window)
do
  local run = SlashCmdList["BLACKTIDE"]
  SlashCmdList["BLACKTIDE"] = function(input)
    M.fromSlash = true
    local ok, err = pcall(run, input)
    M.fromSlash = false
    if not ok then BT.Err("slash", err) end
  end
end

local ADDON, BT = ...

-- ============================================================================
--  Main window (red frame, big crest, block tabs on the RIGHT side),
--  minimap button, slash commands and key binding entry points
-- ============================================================================
local UI = BT.UI
local L = BT.L
local M = {}
BT.Main = M

local win
local tabs = {}
local current = 1

-- Quarterdeck (officers) is first: locked and greyed for everyone else, who
-- start on the next tab.
local function notOfficer() return not BT.IsOfficerSelf() end
-- Tab icons: our own set (Media/tabs).
local TAB_DEFS = {
  { key = "announce",    build = function() return BT.Settings.BuildAnnounce() end, icon = "Interface\\AddOns\\Blacktide\\Media\\tabs\\quarterdeck", locked = notOfficer },
  { key = "players",     build = function() return BT.Players.Build() end,        icon = "Interface\\AddOns\\Blacktide\\Media\\tabs\\crewManifest" },
  { key = "professions", build = function() return BT.Professions.Build() end,    icon = "Interface\\AddOns\\Blacktide\\Media\\tabs\\workshop" },
  { key = "network",     build = function() return BT.Network.BuildNetwork() end, icon = "Interface\\AddOns\\Blacktide\\Media\\tabs\\bbgArmada" },
  { key = "roleplay",    build = function() return BT.Roleplay.Build() end,       icon = "Interface\\AddOns\\Blacktide\\Media\\tabs\\tavern" },
  { key = "settings",    build = function() return BT.Settings.BuildSettings() end, icon = "Interface\\AddOns\\Blacktide\\Media\\tabs\\rigging" },
}

-- ---------------------------------------------------------------------------
--  Window
-- ---------------------------------------------------------------------------
local function isLocked(i)
  local d = TAB_DEFS[i]
  return d and d.locked and d.locked() or false
end

-- dir: which way to skip a locked tab (+1 next, -1 previous)
local function selectTab(idx, dir)
  dir = dir or 1
  for _ = 1, #tabs do
    if idx < 1 then idx = #tabs end
    if idx > #tabs then idx = 1 end
    if not isLocked(idx) then break end
    idx = idx + dir
  end
  if idx < 1 then idx = #tabs end
  if idx > #tabs then idx = 1 end
  current = idx
  for i, t in ipairs(tabs) do t.button:SetLocked(isLocked(i)) end
  for i, t in ipairs(tabs) do
    t.panel:SetShown(i == idx)
    t.button:SetActive(i == idx)
  end
  local t = tabs[idx]
  if t.panel.OnShowTab then t.panel.OnShowTab() end
  M.UpdateTitle()
  M.UpdateHint()
end

-- A tab can rename the window (panel.titleKey), e.g. the Bounty Board.
-- The title on the window's plaque: my guild's name on the Crew Manifest
-- (every guild sees its own), the tab's name on the others; a tab can show
-- its own (panel.titleKey, e.g. the Bounty Board).
function M.UpdateTitle()
  if not win then return end
  local t = tabs[current]
  local d = TAB_DEFS[current]
  local key = (t and t.panel.titleKey) or (d and d.key ~= "players" and ("tab_" .. d.key)) or nil
  if key then
    win.title.labelKey = key
    win.title:SetText(L[key])
  else
    win.title.labelKey = nil                   -- (not a fixed text: the guild's name)
    win.title:SetText(BT.GuildName() or L.title)
  end
end

function M.IsTabShown(key)
  if not win or not win:IsShown() then return false end
  local d = TAB_DEFS[current]
  return d ~= nil and d.key == key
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
    return t and L[t.panel.hintKey or "hint_list"] or ""
  end
  win:UpdateHint()
end
UI.OnRefresh(function() M.UpdateHint() end)

local function build()
  -- contentTop 84: room under the big crest (the top rows no longer touch it)
  win = UI.Window("BlacktideMainFrame", 780, 600, "title", { crest = true, contentTop = 84, plaqueW = 300 })

  for i, d in ipairs(TAB_DEFS) do
    local panel = d.build()
    panel:SetParent(win.content)
    panel:SetAllPoints(win.content)
    panel:Hide()
    local b = UI.SideTab(win, i, d.icon, "tab_" .. d.key, "tab_tip_" .. d.key, function()
      if isLocked(i) then return end                 -- (greyed: officers only)
      selectTab(i)
    end)
    tabs[i] = { button = b, panel = panel }
  end

  -- controller: LB above the tabs, RB below them (like the game's windows)
  local function padTabIcon(token, y)
    local t = win:CreateTexture(nil, "OVERLAY")
    t:SetSize(30, 30)
    t:SetPoint("CENTER", win, "TOPRIGHT", 21, y)
    t:Hide()
    return t
  end
  local lastY = -54 - (#TAB_DEFS - 1) * 52 - 48
  win.padLB, win.padRB = padTabIcon("PADLSHOULDER", -36), padTabIcon("PADRSHOULDER", lastY - 18)
  local function updatePadTabs()
    local on = BT.GamePad.UIActive() and BT.GamePad.HasFocus(win)
    for tex, token in pairs({ [win.padLB] = "PADLSHOULDER", [win.padRB] = "PADRSHOULDER" }) do
      local a = on and UI.PadAtlas(token)
      if a then tex:SetAtlas(a); tex:Show() else tex:Hide() end
    end
  end
  UI.padWatchers[#UI.padWatchers + 1] = updatePadTabs
  win:HookScript("OnShow", updatePadTabs)

  win.ctx.onAction = function(action)
    if action == "PREV" then selectTab(current - 1, -1) return end
    if action == "NEXT" then selectTab(current + 1, 1) return end
    local t = tabs[current]
    if action == "BACK" then
      if t.panel.onBack and t.panel.onBack() then return end
      win:Hide()
      return
    end
    if t.panel.onAction then t.panel.onAction(action) end
  end

  win.OnWindowShow = function() selectTab(current) end
  -- rank changes (promoted / demoted): the lock follows
  local function refreshLocks()
    if win:IsShown() and isLocked(current) then selectTab(current + 1) end
    for i, t in ipairs(tabs) do t.button:SetLocked(isLocked(i)) end
  end
  BT.On("GUILD_ROSTER_UPDATE", refreshLocks)
  M.RefreshLocks = refreshLocks
end

-- Not a member of Blacktide or an allied guild: only the join window.
local function gate()
  if BT.InGuild() then return true end
  if BT.GuildLoading() then
    BT.Print(BT.L.guild_loading)
    BT.RequestRoster(true)
    return false
  end
  if win and win:IsShown() then win:Hide() end
  if BT.GuildName() then
    BT.Network.AskMembership(true)   -- (re)apply and pull the newest guild list
    BT.Print(BT.Lf("community_not_member", BT.GuildName()))
  end
  BT.Recruit.OpenAsk()
  return false
end

function M.Open(tabIndex)
  if not BT.db or not gate() then return end
  if not win then build() end
  if tabIndex then current = tabIndex end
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
function _G.BlacktideOpenTab(i) if type(i) == "string" then M.OpenTab(i) else M.Open(i) end end

-- ---------------------------------------------------------------------------
--  Minimap button
-- ---------------------------------------------------------------------------
local btn
local atan2 = math.atan2 or math.atan

function M.UpdateMinimap()
  if not btn then return end
  if BT.db.minimap then btn:Show() else btn:Hide() end
  local a = math.rad(BT.db.minimapAngle or 215)
  btn:ClearAllPoints()
  -- sit on the minimap's rim: radius follows the real minimap size (it differs on Forever)
  local w = Minimap:GetWidth()
  local r = ((w and w > 0) and w or 140) / 2 + 5
  btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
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
  local glow = btn:CreateTexture(nil, "HIGHLIGHT")
  glow:SetTexture(BT.Config.icon)
  glow:SetAllPoints()
  glow:SetBlendMode("ADD")
  glow:SetAlpha(0.35)
  btn:SetScript("OnMouseDown", function() icon:SetPoint("TOPLEFT", 1, -1); icon:SetPoint("BOTTOMRIGHT", 1, -1) end)
  btn:SetScript("OnMouseUp", function() icon:SetAllPoints() end)

  btn:SetScript("OnClick", function(_, button)
    if button == "RightButton" then M.Open(#TAB_DEFS) else M.Toggle() end
  end)
  btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Blacktide", 0.98, 0.86, 0.6)
    GameTooltip:AddLine("/bt", 1, 1, 1)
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
    "SetOverrideBindingClick", "RegisterStateDriver", "GetGuildRosterMOTD", "CLASS_ICON_TCOORDS",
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
    BT.Print("|cffff8844Missing:|r " .. table.concat(missing, ", "))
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
  elseif cmd == "minimap" then
    flip("minimap")
    M.UpdateMinimap()
  elseif cmd == "alert" or cmd == "alerts" then
    flip("alerts")
  elseif cmd == "chat" then
    flip("emblemChat")
  elseif cmd == "sound" then
    flip("alertSound")
  elseif cmd == "test" then
    BT.Alerts.Test()
  elseif cmd == "lang" then
    local v = rest:lower()
    if v == "auto" or v == "en" or v == "es" or v == "fr" or v == "pt" then
      BT.db.lang = v
      BT.SetLanguage(v)
      BT.Print(L.opt_lang .. ": " .. L["lang_" .. v])
    else
      BT.Print(L.help_lang)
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
    else
      BT.Print(L.help_gamepad)
    end
  elseif cmd == "bank" then
    local v = rest:lower()
    if v == "check" then BT.Bank.Check()
    elseif v == "log" then BT.Bank.OpenLog()
    else BT.Bank.OpenBoard() end
  elseif cmd == "join" then
    BT.Recruit.OpenAsk()
  elseif cmd == "guild" or cmd == "gm" then
    BT.Guild.Open()
  elseif cmd == "requests" then
    BT.Recruit.OpenRequests()
  elseif cmd == "ctest" then
    BT.Network.TestChat(nil, rest)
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
    else
      BT.Roleplay.OpenBoard()
    end
  elseif cmd == "voyages" or cmd == "voyage" then
    BT.Voyages.Slash((rest or ""):lower())
  elseif cmd == "emblem" then
    BT.Print(BT.Emblem.Process(rest))
  elseif cmd == "bug" or cmd == "report" then
    BT.BugReport.Open()
  elseif cmd == "channel" then
    local sub, a1, a2 = rest:match("^(%S*)%s*(%S*)%s*(%S*)")
    sub = (sub or ""):lower()
    if sub == "new" then BT.Network.NewChannel()
    elseif sub == "set" then BT.Network.SetChannel(a1, a2)
    elseif sub == "show" then BT.Network.ShowChannel()
    elseif sub == "clear" then BT.Network.ClearChannel()
    else BT.Print(L.help_channel) end
  elseif cmd == "authority" then
    BT.Security.OpenKeyWindow()
  elseif cmd == "registry" then
    BT.Registry.Debug()
    BT.Registry.Announce()
  elseif cmd == "debug" then
    debug()
  elseif cmd == "dev" and BT.db and BT.db.devMode == true then
    -- developer test mode (see BT.DevOfficer in Core.lua); not in /bt help on purpose
    BT.devOfficer = not BT.devOfficer
    BT.Print(BT.devOfficer and "|cffff4040[TEST MODE]|r officer tools unlocked on THIS client only. Other players are not affected. A /reload turns it off."
      or "|cffff4040[TEST MODE]|r off.")
    if M.RefreshLocks then M.RefreshLocks() end
    if BT.Settings and BT.Settings.RefreshAnnounce then BT.Settings.RefreshAnnounce() end
  else
    BT.Print(L.help_title)
    for _, k in ipairs({ "help_toggle", "help_minimap", "help_alert", "help_chat", "help_sound",
                         "help_lang", "help_gamepad", "help_bounty", "help_voyages", "help_join", "help_requests", "help_guild", "help_channel", "help_bank", "help_authority", "help_bug", "help_ctest", "help_test", "help_emblem", "help_debug" }) do
      DEFAULT_CHAT_FRAME:AddMessage("  " .. L[k])
    end
  end
end

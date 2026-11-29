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

local TAB_DEFS = {
  { key = "players",     build = function() return BT.Players.Build() end,        icon = "Interface\\Icons\\INV_Misc_GroupLooking" },
  { key = "professions", build = function() return BT.Professions.Build() end,    icon = "Interface\\Icons\\Trade_BlackSmithing" },
  { key = "network",     build = function() return BT.Network.BuildNetwork() end, icon = "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend" },
  { key = "roleplay",    build = function() return BT.Roleplay.Build() end,       icon = "Interface\\Icons\\INV_Misc_Book_09" },
  { key = "announce",    build = function() return BT.Settings.BuildAnnounce() end, icon = "Interface\\Icons\\INV_Misc_Bell_01" },
  { key = "settings",    build = function() return BT.Settings.BuildSettings() end, icon = "Interface\\Icons\\INV_Misc_Gear_01" },
}

-- ---------------------------------------------------------------------------
--  Window
-- ---------------------------------------------------------------------------
local function selectTab(idx)
  if idx < 1 then idx = #tabs end
  if idx > #tabs then idx = 1 end
  current = idx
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
function M.UpdateTitle()
  if not win then return end
  local t = tabs[current]
  local key = (t and t.panel.titleKey) or "title"
  win.title.labelKey = key
  win.title:SetText(L[key])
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
  win = UI.Window("BlacktideMainFrame", 780, 580, "title", { crest = true, contentTop = 64, plaqueW = 300 })

  for i, d in ipairs(TAB_DEFS) do
    local panel = d.build()
    panel:SetParent(win.content)
    panel:SetAllPoints(win.content)
    panel:Hide()
    local b = UI.SideTab(win, i, d.icon, "tab_" .. d.key, "tab_tip_" .. d.key, function() selectTab(i) end)
    tabs[i] = { button = b, panel = panel }
  end

  win.ctx.onAction = function(action)
    if action == "PREV" then selectTab(current - 1) return end
    if action == "NEXT" then selectTab(current + 1) return end
    local t = tabs[current]
    if action == "BACK" then
      if t.panel.onBack and t.panel.onBack() then return end
      win:Hide()
      return
    end
    if t.panel.onAction then t.panel.onAction(action) end
  end

  win.OnWindowShow = function() selectTab(current) end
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
  if BT.Network.HasInvite() then
    BT.Network.ShowInvite()          -- my guild is invited to the BBG Community
    return false
  end
  if BT.GuildName() then
    BT.Network.AskMembership(true)   -- maybe nobody answered yet: ask again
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
function _G.BlacktideOpenTab(i) M.Open(i) end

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
  btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
end

local function buildMinimap()
  btn = CreateFrame("Button", "BlacktideMinimapButton", Minimap)
  btn:SetSize(32, 32)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(8)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:RegisterForDrag("LeftButton")

  local ring = btn:CreateTexture(nil, "OVERLAY")
  ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  ring:SetSize(54, 54)
  ring:SetPoint("TOPLEFT")
  local bg = btn:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  bg:SetSize(22, 22)
  bg:SetPoint("CENTER", 0, 1)
  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(BT.Config.logo)
  icon:SetSize(24, 24)
  icon:SetPoint("CENTER", 0, 1)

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

local function debug(arg)
  if arg == "officer" then
    -- testing bypass for this client only (Config.officerExceptions, "Name-Realm")
    if not (BT.Config.officerExceptions or {})[BT.SelfId()] then
      BT.Print(BT.Lf("debug_officer_unlisted", BT.SelfId()))
      return
    end
    BT.db.debugOfficer = not BT.db.debugOfficer
    BT.Print("debug officer: " .. (BT.db.debugOfficer and L.on or L.off))
    return
  end
  BT.Print("Blacktide v" .. BT.Config.version .. " / interface " .. tostring(select(4, GetBuildInfo())))
  BT.Print("Guild: " .. tostring(BT.GuildName()) .. "  | roster: " .. tostring(BT.rosterCount) ..
           "  | officer: " .. tostring(BT.IsOfficerSelf()) .. "  | gamepad UI: " .. tostring(BT.GamePad.UIActive()))
  BT.Print("Id: " .. BT.SelfId() .. "  | community channel: " .. (BT.Network.ChannelName() and "set" or "not set") ..
           (BT.Comms.CommunityId() and " (joined)" or "") .. "  | lobby: " .. (BT.Comms.LobbyId() and "joined" or "no"))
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
    if v == "auto" or v == "en" or v == "es" then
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
    else
      BT.Print(L.help_gamepad)
    end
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
  elseif cmd == "emblem" then
    BT.Print(BT.Emblem.Process(rest))
  elseif cmd == "channel" then
    -- officers: community channel name + password (never in the source)
    local sub, a, b = rest:match("^(%S*)%s*(%S*)%s*(%S*)")
    sub = (sub or ""):lower()
    if sub == "set" then
      BT.Network.SetChannel(a, b)
    elseif sub == "new" then
      BT.Network.NewChannel()
    elseif sub == "show" then
      BT.Network.ShowChannel()
    elseif sub == "clear" then
      BT.Network.ClearChannel()
    else
      BT.Print(L.help_channel)
    end
  elseif cmd == "debug" then
    debug(rest:lower())
  else
    BT.Print(L.help_title)
    for _, k in ipairs({ "help_toggle", "help_minimap", "help_alert", "help_chat", "help_sound",
                         "help_lang", "help_gamepad", "help_bounty", "help_join", "help_requests", "help_guild", "help_channel", "help_ctest", "help_test", "help_emblem", "help_debug" }) do
      DEFAULT_CHAT_FRAME:AddMessage("  " .. L[k])
    end
  end
end

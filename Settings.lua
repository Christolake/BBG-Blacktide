local ADDON, BT = ...

-- ============================================================================
--  Settings tab + Announce tab (officers)
--  Both are plain lists: every option can be changed with A (or Left/Right)
--  on a gamepad, no sliders or dropdowns needed.
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local S = {}
BT.Settings = S

-- ---------------------------------------------------------------------------
--  Options
-- ---------------------------------------------------------------------------
local function toggle(key, labelKey, after)
  return {
    label = function() return L[labelKey] end,
    value = function() return BT.db[key] and L.on or L.off end,
    change = function()
      BT.db[key] = not BT.db[key]
      if after then after() end
    end,
  }
end

local function cycle(key, labelKey, values, labelOf, after)
  return {
    label = function() return L[labelKey] end,
    value = function() return labelOf(BT.db[key]) end,
    change = function(dir)
      local idx = 1
      for i, v in ipairs(values) do if v == BT.db[key] then idx = i end end
      idx = idx + (dir or 1)
      if idx > #values then idx = 1 end
      if idx < 1 then idx = #values end
      BT.db[key] = values[idx]
      if after then after() end
    end,
  }
end

local function action(labelKey, fn)
  return { label = function() return L[labelKey] end, value = function() return "" end, change = function() fn() end, isAction = true }
end

local options

local function buildOptions()
  options = {
    toggle("emblemChat", "opt_emblem_chat"),
    toggle("emblemBubbles", "opt_emblem_bubbles"),
    cycle("emblemSize", "opt_emblem_size", { 1, 2, 3 }, function(v) return L["esize_" .. v] end),
    toggle("alerts", "opt_alerts"),
    toggle("alertChat", "opt_alert_chat"),
    toggle("alertSound", "opt_alert_sound"),
    toggle("alertSilent", "opt_alert_silent"),
    toggle("alertHideCombat", "opt_alert_combat"),
    cycle("alertSize", "opt_alert_size", { 1, 2, 3 }, function(v) return L["size_" .. v] end),
    cycle("alertPos", "opt_alert_pos", { 1, 2, 3 }, function(v) return L["pos_" .. v] end, function() BT.Alerts.ResetPosition() end),
    cycle("alertDuration", "opt_alert_duration", { 4, 6, 8, 10 }, function(v) return v .. "s" end),
    cycle("lang", "opt_lang", { "auto", "en", "es" }, function(v) return L["lang_" .. v] end, function()
      BT.SetLanguage(BT.db.lang)
    end),
    cycle("gamepad", "opt_gamepad", { "auto", "on", "off" }, function(v) return L[v] end, function()
      BT.GamePad.Reapply()
      if BT.Main then BT.Main.UpdateHint() end
    end),
    toggle("minimap", "opt_minimap", function() if BT.Main then BT.Main.UpdateMinimap() end end),
    cycle("themeMode", "opt_theme", { "tabard", "guild" }, function(v) return L["theme_" .. v] end, function()
      UI.RefreshTheme()
      BT.Print(L.theme_reload)
    end),
    toggle("communityChat", "opt_community_chat"),
    toggle("shareGuildChat", "opt_share_chat"),
    toggle("plateTags", "opt_plate_tags", function() if BT.Plates then BT.Plates.RefreshAll() end end),
    toggle("bountyAlerts", "opt_bounty_alerts"),
    toggle("bountyWarn", "opt_bounty_warn"),
    cycle("autoBounty", "opt_auto_bounty", { 0, 2, 3, 4, 5 }, function(v)
      return (v or 0) == 0 and L.off or BT.Lf("n_deaths", v)
    end),
    action("opt_test", function() BT.Alerts.Test() end),
    action("opt_test_announce", function() BT.Alerts.TestAnnouncements() end),
    action("opt_test_bounty", function() BT.Bounty.TestBanners() end),
    action("opt_bounty_clear", function() SlashCmdList["BLACKTIDE"]("bounty clear") end),
    action("opt_bug", function() BT.BugReport.Open() end),
    action("opt_move", function() BT.Alerts.SetUnlocked(not BT.Alerts.unlocked) end),
    action("opt_bindings", function() BT.Print(L.gamepad_hint_bindings) end),
  }
end

local settingsPanel, settingsList

local function refreshSettings()
  if not settingsPanel or not settingsPanel:IsVisible() then return end
  settingsList:SetData(options, true)
end

function S.BuildSettings()
  buildOptions()
  settingsPanel = CreateFrame("Frame")
  settingsList = UI.VList(settingsPanel, {
    rows = 16, rowH = 26, width = 730,
    cols = { { x = 8, w = 520 }, { x = 530, w = 180, justify = "RIGHT" } },
  })
  settingsList.frame:SetPoint("TOPLEFT", 0, 0)
  settingsList.render = function(row, o)
    row.cols[1]:SetText(o.label())
    row.cols[2]:SetText(o.value())
    if o.isAction then row.cols[1]:SetTextColor(C.accent[1], C.accent[2], C.accent[3]) end
    row.cols[2]:SetTextColor(1, 0.82, 0)
  end
  local function change(o, dir)
    o.change(dir)
    settingsList:Refresh()
  end
  settingsList.onActivate = function(o) change(o, 1) end
  settingsList.onClick = function(o, idx, btn) change(o, btn == "RightButton" and -1 or 1) end
  settingsList.onLeft = function(o) if o and not o.isAction then change(o, -1) end end
  settingsList.onRight = function(o) if o and not o.isAction then change(o, 1) end end
  settingsPanel.OnShowTab = refreshSettings
  settingsPanel.onAction = function(a) settingsList:HandleAction(a) end
  settingsPanel.hintKey = "hint_settings"
  UI.OnRefresh(refreshSettings)
  return settingsPanel
end

-- ---------------------------------------------------------------------------
--  Announce (officers)
-- ---------------------------------------------------------------------------
local annPanel, annList, annBox, annNote

local annCommunity = false   -- chosen at send time: guild only / whole BBG Community

local function annItems()
  local items = {}
  items[#items + 1] = { kind = "target" }
  for _, text in ipairs(L.presets) do
    items[#items + 1] = { text = text, kind = "preset" }
  end
  items[#items + 1] = { text = L.announce_custom, kind = "custom" }
  items[#items + 1] = { kind = "requests" }
  items[#items + 1] = { kind = "guild", text = L.gm_item }
  return items
end

local function confirmSend(text)
  if not text or text:gsub("%s", "") == "" then return end
  UI.Menu(L.announce_confirm, {
    { text = L.yes, onClick = function()
        if BT.Alerts.SendAnnouncement(text, annCommunity) then BT.Print(L.announce_sent) end
      end },
    { text = L.no },
  })
end

local function refreshAnnounce()
  if not annPanel or not annPanel:IsVisible() then return end
  local officer = BT.IsOfficerSelf()
  annNote:SetText(officer and "" or L.announce_officers_only)
  annList.frame:SetShown(officer)
  annBox:SetShown(officer)
  if officer then annList:SetData(annItems(), true) end
end

function S.BuildAnnounce()
  annPanel = CreateFrame("Frame")

  annNote = UI.Text(annPanel, "GameFontNormal")
  annNote:SetPoint("TOPLEFT", 8, -10)
  annNote:SetPoint("RIGHT", -8, 0)
  annNote:SetJustifyH("LEFT")

  annBox = UI.EditBox(annPanel, 730, 28)
  annBox:SetPoint("TOPLEFT", 0, 0)
  annBox:SetMaxLetters(180)

  annList = UI.VList(annPanel, {
    rows = 10, rowH = 30, width = 730,
    cols = { { x = 8, w = 690 } },
  })
  annList.frame:SetPoint("TOPLEFT", 0, -40)
  annList.render = function(row, it)
    if it.kind == "requests" then
      row.cols[1]:SetText(BT.Lf("join_requests_item", BT.Recruit.Count()))
    elseif it.kind == "target" then
      row.cols[1]:SetText(L.announce_target .. "  |cffffd100< " .. (annCommunity and L.announce_to_community or L.announce_to_guild) .. " >|r")
    else
      row.cols[1]:SetText(it.text)
    end
    if it.kind ~= "preset" then row.cols[1]:SetTextColor(C.accent[1], C.accent[2], C.accent[3]) end
  end
  local function pick(it)
    if it.kind == "preset" then confirmSend(it.text)
    elseif it.kind == "custom" then confirmSend(annBox:GetText())
    elseif it.kind == "requests" then BT.Recruit.OpenRequests()
    elseif it.kind == "guild" then BT.Guild.Open()
    elseif it.kind == "target" then
      annCommunity = not annCommunity
      annList:Refresh()
    end
  end
  annList.onActivate = pick
  annList.onLeft = function(it) if it and it.kind == "target" then pick(it) end end
  annList.onRight = annList.onLeft
  annList.onClick = function(it) pick(it) end

  annPanel.OnShowTab = function()
    BT.RequestRoster()
    refreshAnnounce()
  end
  annPanel.onAction = function(a) annList:HandleAction(a) end
  annPanel.hintKey = "hint_announce"
  UI.OnRefresh(refreshAnnounce)
  return annPanel
end

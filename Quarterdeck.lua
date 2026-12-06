local ADDON, BT = ...

-- ============================================================================
--  Quarterdeck tab (officers): a hub, like the Tavern, opening one tool at a
--  time. Mouse and controller (A opens, B goes back to the hub).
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
  { key = "guild",    icon = ICON .. "warchiefsTent", heraldry = "warchiefsTent", title = "qd_guild",    sub = function() return BT.Lf("qd_guild_sub", BT.Recruit.Count()) end,
    alert = function() return BT.Recruit.Count() end },              -- join requests waiting: the card badge
  { key = "bank",     icon = ICON .. "coffers", title = "qd_bank",     sub = function() return BT.Bank.Summary() end },
  { key = "intel", icon = ICON .. "companyIntelligence", title = "qd_intel", sub = function() return L.fi_hub end },
  -- the Officer's Handbook: how to do things, and what needs doing now (badge)
  { key = "handbook", icon = ICON .. "officersHandbook", heraldry = "officersHandbook", title = "qd_handbook", sub = function()
      local n = BT.Handbook.PendingCount()
      return n > 0 and BT.Lf("qd_handbook_sub", n) or L.hb_all_good
    end, alert = function() return BT.Handbook.PendingCount() end },
}
local HINTS = { hub = "hint_qd_hub", crew = "hint_rk_crew", rules = "hint_rk_rules", stats = "hint_rk_stats", intel = "hint_qd_intel" }

local panel, hub, hubList, ann, views = nil, nil, nil, nil, {}
local view = "hub"

-- the cards, with their live lines
local function hubData()
  local out = {}
  for _, it in ipairs(ITEMS) do
    local ok, s = pcall(it.sub)
    out[#out + 1] = { key = it.key, icon = it.icon, iconFill = it.icon .. "Fill", heraldry = it.heraldry, title = L[it.title], desc = L[it.title .. "_desc"], sub = ok and s or "",
                      alert = it.alert and it.alert() or 0 }
  end
  return out
end

local function refreshHub()
  if hubList and hub:IsVisible() then hubList:SetData(hubData()) end
end

-- join requests waiting: the Quarterdeck's tab glows (officers)
function Q.UpdateAlert()
  if BT.Main and BT.Main.SetTabAlert then
    BT.Main.SetTabAlert("announce", BT.IsOfficerSelf() and BT.Recruit.Count() or 0)
  end
  refreshHub()
end

-- X on the controller is the secure "Apply next" button while the crew is shown
local function padSecure()
  if BT.Main and BT.Main.SetSecure then
    BT.Main.SetSecure((view == "crew" and panel:IsVisible()) and BT.Ranks.SecureMap() or nil)
  end
end

local function setView(v)
  if v == "intel" and not BT.Intelligence.CanView() then v = "hub" end
  view = v
  hub:SetShown(v == "hub")
  local section = (v == "announce" or v == "guild" or v == "bank" or v == "armada") and v or nil
  ann:SetShown(section ~= nil)
  if section then BT.Settings.ShowSection(section) end
  for k, f in pairs(views) do f:SetShown(k == v) end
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
  if v == "intel" then BT.Intelligence.RequestHistory() end
  padSecure()
  if BT.Main then
    BT.Main.UpdateTitle()
    BT.Main.UpdateHint()
  end
end
BT.Ranks.OpenView = function(v)
  if BT.Main then BT.Main.OpenTab("announce") end
  if panel then setView(v) end
end

function Q.Open(v) BT.Ranks.OpenView(v or "hub") end

-- (from the start, window open or not: the minimap button glows too)
BT.Recruit.OnChange(function() Q.UpdateAlert() end)
BT.On("GUILD_ROSTER_UPDATE", function() Q.UpdateAlert() end)   -- (officer or not: rank changes)

function Q.Build()
  panel = CreateFrame("Frame")

  -- hub
  hub = CreateFrame("Frame", nil, panel)
  hub:SetAllPoints()
  -- the hub: a grid of cards (4 x 2)
  -- Main content is 740 x 482 at its reference size; reserve space above
  -- both rows for the floating art, and below for the window hints.
  hubList = UI.Grid(hub, { cols = 4, cardW = 174, cardH = 202,
    gap = 12, gapY = 32, max = 8, artOverhang = 30, iconSize = 108, layeredArt = true })
  hubList.frame:SetPoint("TOP", 0, -35)
  hubList.onActivate = function(it)
    if not it then return end
    if it.key == "handbook" then BT.Handbook.Open(true) return end      -- (its own window)
    setView(it.key)
  end

  -- the old list, one section at a time
  ann = BT.Settings.BuildAnnounce()
  ann:SetParent(panel)
  ann:SetAllPoints(panel)
  ann:Hide()

  -- crew tools
  views.crew = BT.Ranks.BuildCrew(panel)
  views.rules = BT.Ranks.BuildRules(panel)
  views.stats = BT.Ranks.BuildStats(panel)
  views.intel = BT.Intelligence.Build(panel)
  views.intel:Hide()

  panel.onAction = function(action)
    if view == "hub" then hubList:HandleAction(action)
    elseif view == "crew" then BT.Ranks.CrewAction(action)
    elseif view == "rules" then BT.Ranks.RulesAction(action)
    elseif view == "stats" then BT.Ranks.StatsAction(action)
    elseif view == "intel" then views.intel.onAction(action)
    elseif ann.onAction then ann.onAction(action) end
  end
  panel.ResetView = function() view = "hub" end              -- (the window opens at the hub)
  panel.canBack = function() return view ~= "hub" end         -- (the Back button shows)
  panel.onBack = function()
    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if focus then focus:ClearFocus() return true end
    if view ~= "hub" then setView("hub") return true end
    return false
  end
  panel.OnShowTab = function()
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
    panel.hintKey = BT.Ranks.CrewZone() == "bar" and "hint_rk_bar" or "hint_rk_crew"
    if BT.Main then BT.Main.UpdateHint() end
  end
  BT.After(0, Q.UpdateAlert)
  BT.On("GUILD_ROSTER_UPDATE", refreshHub)
  UI.OnRefresh(function() if panel:IsVisible() then refreshHub() end end)
  return panel
end

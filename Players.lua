local ADDON, BT = ...

-- ============================================================================
--  Players: guild roster with role / class / level / rank filters, sorting,
--  member actions
--  and a remote gear viewer (needs the other player to run the addon too).
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local P = {}
BT.Players = P

local ROLE_CODES = { "T", "H", "D", "Y" }
local ROLE_KEY = { T = "tank", H = "healer", D = "dps", Y = "hybrid" }
local ROLE_ICON = {
  T = "Interface\\Icons\\Ability_Defend",
  H = "Interface\\Icons\\Spell_Holy_FlashHeal",
  D = "Interface\\Icons\\Ability_MeleeDamage",
  Y = "Interface\\Icons\\Ability_DualWield",   -- Hybrid: Shockadin, Enhancement tank...
}
local CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local LEVEL_PRESETS = {
  { nil, nil, "all" }, { 60, 60, "60" }, { 50, 60, "50+" }, { 40, 60, "40+" }, { 30, 60, "30+" }, { 1, 29, "1-29" },
}

local F = { roles = {}, classes = {}, online = true, search = "", lmin = nil, lmax = nil, preset = 1, rank = nil }
-- the order: nil = online first, then level, then name; or by name / level /
-- rank (online still first), reversed with rev
local SORT = { key = nil, rev = false }

local panel, list, countText
local myChecks, roleToggles, classToggles = {}, {}, {}
local onlineCheck, minBox, maxBox, searchBox, rankBtn
local sortArrows = {}

local function roleLabel(code) return L[ROLE_KEY[code]] end

local function className(class)
  return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
end

local function setClassTexture(tex, class) return BT.SetClassIcon(tex, class) end

-- ---------------------------------------------------------------------------
--  My roles (several allowed) + sharing
-- ---------------------------------------------------------------------------
local function myRoles()
  return BT.db.roles[BT.me] or ""
end

function P.SetMyRoles(roles)
  if roles==myRoles() then return end
  BT.db.roles[BT.me]=roles
  BT.Comms.Broadcast("R",roles)
  P.Refresh()
end

local function setMyRole(code, on)
  local cur = myRoles():gsub(code, "")
  if on then cur = cur .. code end
  P.SetMyRoles(cur)
end

local function toggleMyRole(code)
  setMyRole(code, not myRoles():find(code, 1, true))
end

BT.Comms.On("R", function(sender, dist, gk, roles)
  if dist ~= "GUILD" then return end
  roles = (roles or ""):gsub("[^THDY]", "")
  BT.db.roles[sender] = roles
  P.Refresh()
end)

BT.On("PLAYER_LOGIN", function()
  BT.After(14, function()
    local r = BT.db.roles[BT.me]
    if r and r ~= "" then BT.Comms.Broadcast("R", r) end
  end)
end)

-- ---------------------------------------------------------------------------
--  Data
-- ---------------------------------------------------------------------------
local function rankMatch(m)
  if not F.rank then return true end
  local r = type(m.rank) == "string" and m.rank:lower() or ""
  return r == F.rank or (F.rank == "warchief" and m.rankIndex == 0)
end

local function passes(m)
  if F.online and not m.online then return false end
  if not rankMatch(m) then return false end
  if next(F.classes) and not F.classes[m.class] then return false end
  if m.level < (F.lmin or 0) or m.level > (F.lmax or 999) then return false end
  if next(F.roles) then
    local r = BT.db.roles[m.name] or ""
    local ok = false
    for code in pairs(F.roles) do
      if r:find(code, 1, true) then ok = true break end
    end
    if not ok then return false end
  end
  if F.search ~= "" then
    local hay = (m.name .. " " .. BT.FullName(m.name) .. " " .. (m.zone or "") .. " " .. (m.rank or "")):lower()
    if not hay:find(F.search, 1, true) then return false end
  end
  return true
end

local function buildData()
  local out = {}
  for _, m in pairs(BT.roster) do
    if passes(m) then out[#out + 1] = m end
  end
  local key, rev = SORT.key, SORT.rev
  local function rankOf(m) return type(m.rankIndex) == "number" and m.rankIndex or 99 end
  table.sort(out, function(a, b)
    if a.online ~= b.online then return a.online end
    if key then
      -- the natural order (name A-Z, level high-low, rank high-low), or reversed
      local x, y
      if key == "name" then x, y = a.name:lower(), b.name:lower()
      elseif key == "level" then x, y = b.level, a.level
      else x, y = rankOf(a), rankOf(b) end
      if x ~= y then
        if rev then return x > y end
        return x < y
      end
    elseif a.level ~= b.level then return a.level > b.level end
    return a.name < b.name
  end)
  return out
end

-- the ranks of my guild, highest first; the GM goes with the Warchief (one choice)
local function rankChoices()
  local seen, out, warchief = {}, {}, false
  for _, m in pairs(BT.roster) do
    if type(m.rank) == "string" and m.rank ~= "" and type(m.rankIndex) == "number" then
      local k = m.rank:lower()
      if not seen[k] then seen[k] = true; out[#out + 1] = { rank = m.rank, index = m.rankIndex } end
      if k == "warchief" then warchief = true end
    end
  end
  if warchief then
    for i = #out, 1, -1 do if out[i].index == 0 then table.remove(out, i) end end
  end
  table.sort(out, function(a, b) return a.index < b.index end)
  return out
end
P.RankChoices = rankChoices

local function rankButtonText()
  if not F.rank then return L.rank_any end
  return UI.RankInline(F.rankName, F.rankIndex) .. " " .. UI.RankLabel(F.rankName, F.rankIndex)
end

local function syncWidgets()
  if not panel then return end
  for _, code in ipairs(ROLE_CODES) do
    myChecks[code]:SetChecked(myRoles():find(code, 1, true) ~= nil)
    roleToggles[code]:SetOn(F.roles[code])
  end
  for _, class in ipairs(CLASS_ORDER) do classToggles[class]:SetOn(F.classes[class]) end
  if rankBtn then rankBtn:SetLabel(rankButtonText()) end
  for key, arrow in pairs(sortArrows) do
    arrow:SetShown(SORT.key == key)
    if SORT.rev then arrow:SetTexCoord(0, 0.5625, 1, 0) else arrow:SetTexCoord(0, 0.5625, 0, 1) end
  end
  onlineCheck:SetChecked(F.online)
  minBox:SetText(F.lmin and tostring(F.lmin) or "")
  maxBox:SetText(F.lmax and tostring(F.lmax) or "")
end

function P.Refresh()
  if not panel or not panel:IsVisible() then return end
  local online, withRole = 0, 0
  for name, m in pairs(BT.roster) do
    if m.online then online = online + 1 end
    local r = BT.db.roles[name]
    if r and r ~= "" then withRole = withRole + 1 end
  end
  local data = buildData()
  countText:SetText(BT.Lf("count_line", #data, online, withRole, BT.rosterCount or 0))
  for _, code in ipairs(ROLE_CODES) do
    myChecks[code]:SetChecked(myRoles():find(code, 1, true) ~= nil)
  end
  list:SetData(data, true)
end

BT.On("GUILD_ROSTER_UPDATE", function() P.Refresh() end)
UI.OnRefresh(function() P.Refresh() end)

local function clearFilters()
  F.roles, F.classes, F.rank, F.rankName, F.rankIndex = {}, {}, nil, nil, nil
  F.online, F.search, F.lmin, F.lmax, F.preset = true, "", nil, nil, 1
  if searchBox then searchBox:SetText("") end
  syncWidgets()
  P.Refresh()
end

-- ---------------------------------------------------------------------------
--  Member actions
-- ---------------------------------------------------------------------------
local function whisper(name)
  if ChatFrame_SendTell then
    ChatFrame_SendTell(name)
  elseif ChatFrame_OpenChat then
    ChatFrame_OpenChat("/w " .. name .. " ")
  end
end

P.Whisper=whisper

local function invite(name)
  if C_PartyInfo and C_PartyInfo.InviteUnit then
    C_PartyInfo.InviteUnit(name)
  elseif InviteUnit then
    InviteUnit(name)
  end
end

P.Invite=invite

function P.OpenMenu(name)
  local m = BT.roster[name]
  local items = {}
  items[#items + 1] = { text = L.act_whisper, onClick = function() whisper(name) end }
  items[#items + 1] = { text = L.rp_profile, onClick = function() P.ShowProfile(name) end }
  if TRP3_API and TRP3_API.slash and TRP3_API.slash.openProfile then
    items[#items+1]={text=L.rp_profile.." · Total RP 3",onClick=function() BT.OpenTRPProfile(name) end}
  end
  if KinshipRP and KinshipRP.ViewProfile then
    items[#items+1]={text=L.rp_profile.." · Kinship RP",onClick=function()
      if BT.IsMe(name) then KinshipRP:ViewProfile() else KinshipRP:ViewProfile(name) end
    end}
  end
  if name ~= BT.me and m and m.online then
    items[#items + 1] = { text = L.act_invite, onClick = function() invite(name) end }
    items[#items + 1] = { text = L.act_gear, onClick = function() P.RequestGear(name) end }
  end
  items[#items + 1] = { text = L.cancel }
  UI.Menu(BT.FullName(name), items)
end

-- the rank filter: one rank at a time, with its icon (the Warchief includes the GM)
local function setRank(r)
  if r then F.rank, F.rankName, F.rankIndex = r.rank:lower(), r.rank, r.index
  else F.rank, F.rankName, F.rankIndex = nil, nil, nil end
  syncWidgets()
  P.Refresh()
end
local function openRankMenu()
  local items = { { text = L.rank_all, onClick = function() setRank(nil) end } }
  for _, r in ipairs(rankChoices()) do
    local text = UI.RankInline(r.rank, r.index) .. "  " .. UI.RankLabel(r.rank, r.index)
    if r.rank:lower() == "warchief" then text = text .. L.rank_with_gm end
    items[#items + 1] = { text = text, onClick = function() setRank(r) end }
  end
  items[#items + 1] = { text = L.cancel }
  UI.Menu(L.col_rank, items)
end

-- the order: a column header (again: reversed; a third time: back to the default)
local function saveSort()
  if BT.db then BT.db.rosterSort = SORT.key and { key = SORT.key, rev = SORT.rev } or nil end
end
local function sortBy(key)
  if SORT.key ~= key then SORT.key, SORT.rev = key, false
  elseif not SORT.rev then SORT.rev = true
  else SORT.key, SORT.rev = nil, false end
  saveSort()
  syncWidgets()
  P.Refresh()
end
P.SortBy = sortBy
P.Sort = function() return SORT.key, SORT.rev end
-- the controller's way (Y): the same orders in a menu
local function openSortMenu()
  local function set(key, rev) return function() SORT.key, SORT.rev = key, rev; saveSort(); syncWidgets(); P.Refresh() end end
  UI.Menu(L.sort_title, {
    { text = L.sort_default, onClick = set(nil, false) },
    { text = L.sort_name, onClick = set("name", false) }, { text = L.sort_name_rev, onClick = set("name", true) },
    { text = L.sort_level, onClick = set("level", false) }, { text = L.sort_level_rev, onClick = set("level", true) },
    { text = L.sort_rank, onClick = set("rank", false) }, { text = L.sort_rank_rev, onClick = set("rank", true) },
    { text = L.cancel },
  })
end

-- ---------------------------------------------------------------------------
--  Panel
-- ---------------------------------------------------------------------------
local function label(parent, key, x, y)
  local fs = UI.Text(parent, BT.Font("GameFontNormal"), key)
  fs:SetPoint("TOPLEFT", x, y)
  fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  return fs
end

function P.Build()
  panel = CreateFrame("Frame")

  -- row 1: my role (several allowed, Hybrid included)
  label(panel, "my_role_label", 0, -6)
  for i, code in ipairs(ROLE_CODES) do
    local chk = UI.Check(panel, ROLE_KEY[code], ROLE_ICON[code], function(on) setMyRole(code, on) end, 100)
    if chk.icon then BT.SetRoleIcon(chk.icon, code) end
    chk:SetPoint("TOPLEFT", 80 + (i - 1) * 104, -3)
    myChecks[code] = chk
  end

  -- the company crew (both guilds, one row per player): Crew.lua
  if BT.HasSisterGuild() then
    local crewBtn = UI.Button(panel, 190, 24, "crew_open", function() BT.Crew.Open() end)
    crewBtn:SetPoint("TOPRIGHT", 0, -3)
    crewBtn:SetPadKey("PADRSTICK")
  end

  -- row 2: search / online / level range
  label(panel, "search_label", 0, -42)
  searchBox = UI.EditBox(panel, 190, 24)
  searchBox:SetPoint("TOPLEFT", 64, -38)
  UI.Placeholder(searchBox, "search_players_ph")
  searchBox:SetScript("OnTextChanged", function(s)
    F.search = (s:GetText() or ""):lower()
    P.Refresh()
  end)
  onlineCheck = UI.Check(panel, "online_only", nil, function(on) F.online = on; P.Refresh() end)
  onlineCheck:SetPoint("TOPLEFT", 270, -40)
  label(panel, "level_label", 430, -42)
  minBox = UI.EditBox(panel, 46, 24)
  minBox:SetPoint("TOPLEFT", 490, -38)
  minBox:SetNumeric(true)
  minBox:SetMaxLetters(3)
  minBox:SetJustifyH("CENTER")
  local dash = UI.Text(panel, BT.Font("GameFontNormal"))
  dash:SetPoint("TOPLEFT", 542, -42)
  dash:SetText("-")
  maxBox = UI.EditBox(panel, 46, 24)
  maxBox:SetPoint("TOPLEFT", 556, -38)
  maxBox:SetNumeric(true)
  maxBox:SetMaxLetters(3)
  maxBox:SetJustifyH("CENTER")
  local function levelChanged()
    F.lmin = tonumber(minBox:GetText())
    F.lmax = tonumber(maxBox:GetText())
    P.Refresh()
  end
  minBox:SetScript("OnTextChanged", function(s, user) if user then levelChanged() end end)
  maxBox:SetScript("OnTextChanged", function(s, user) if user then levelChanged() end end)
  -- the search row, for the controller
  local group = UI.Button(panel, 116, 24, "wb_title", function() BT.Warband.Open() end)
  group:SetPoint("TOPRIGHT", 0, -38)
  local searchItems = { searchBox, onlineCheck, minBox, maxBox, group }
  for _, item in ipairs(searchItems) do
    if not item.SetFocused then UI.AddFocus(item, 2) end
  end
  -- a level box being changed with the controller (A starts / ends)
  local editingLevel
  local function stepLevel(box, d)
    local isMin = (box == minBox)
    local v = tonumber(box:GetText()) or (isMin and 1 or 60)
    v = math.max(1, math.min(60, v + d))
    box:SetText(tostring(v))
    levelChanged()
  end

  -- row 3: role / class icon filters + clear
  label(panel, "role_label", 0, -78)
  for i, code in ipairs(ROLE_CODES) do
    local t = UI.IconToggle(panel, 26, ROLE_ICON[code], function(b)
      F.roles[code] = (not F.roles[code]) or nil
      b:SetOn(F.roles[code])
      P.Refresh()
    end, function() return roleLabel(code) end)
    BT.SetRoleIcon(t.icon, code)
    t:SetPoint("TOPLEFT", 50 + (i - 1) * 30, -73)
    roleToggles[code] = t
  end
  label(panel, "class_label", 190, -78)
  for i, class in ipairs(CLASS_ORDER) do
    local t = UI.IconToggle(panel, 26, nil, function(b)
      F.classes[class] = (not F.classes[class]) or nil
      b:SetOn(F.classes[class])
      P.Refresh()
    end, function() return className(class) end)
    setClassTexture(t.icon, class)
    t:SetPoint("TOPLEFT", 244 + (i - 1) * 30, -73)
    classToggles[class] = t
  end
  -- the rank: a list (there are many), each with its icon
  rankBtn = UI.Button(panel, 128, 24, nil, openRankMenu)
  rankBtn:SetPoint("TOPLEFT", 518, -73)
  rankBtn:SetLabel(rankButtonText())
  local clear = UI.Button(panel, 80, 24, "clear", clearFilters)
  clear:SetPoint("TOPRIGHT", 0, -73)
  -- the filter row, in order, for the controller (role icons, class icons, rank, Clear)
  local filterBtns = {}
  for _, code in ipairs(ROLE_CODES) do if roleToggles[code] then filterBtns[#filterBtns + 1] = roleToggles[code] end end
  for _, class in ipairs(CLASS_ORDER) do if classToggles[class] then filterBtns[#filterBtns + 1] = classToggles[class] end end
  filterBtns[#filterBtns + 1] = rankBtn
  filterBtns[#filterBtns + 1] = clear
  for _, b in ipairs(filterBtns) do UI.AddFocus(b, 2) end

  -- headers
  local heads = { { "col_player", 46 }, { "col_level", 226 }, { "col_role", 290 },
    { "col_rank", 372 }, { "col_zone", 516 } }
  -- Player, Level and Rank sort the list (click; again reverses it)
  local SORTABLE = { col_player = { "name", 150 }, col_level = { "level", 58 }, col_rank = { "rank", 120 } }
  local saved = BT.db and BT.db.rosterSort
  if type(saved) == "table" and (saved.key == "name" or saved.key == "level" or saved.key == "rank") then
    SORT.key, SORT.rev = saved.key, saved.rev == true
  end
  for _, h in ipairs(heads) do
    local fs = UI.Text(panel, BT.Font("GameFontNormalSmall"), h[1])
    fs:SetPoint("TOPLEFT", h[2], -108)
    fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
    local sortable = SORTABLE[h[1]]
    if sortable then
      local b = CreateFrame("Button", nil, panel)
      b:SetPoint("TOPLEFT", fs, "TOPLEFT", -2, 3)
      b:SetSize(sortable[2], 18)
      b:SetScript("OnClick", function() sortBy(sortable[1]) end)
      b:SetScript("OnEnter", function(s)
        fs:SetTextColor(1, 1, 1)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText(L.sort_click, 1, 1, 1, 1, true)
        GameTooltip:Show()
      end)
      b:SetScript("OnLeave", function() fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3]); GameTooltip:Hide() end)
      local arrow = panel:CreateTexture(nil, "OVERLAY")
      arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
      arrow:SetSize(9, 8)
      arrow:SetPoint("LEFT", fs, "RIGHT", 3, 0)
      arrow:Hide()
      sortArrows[sortable[1]] = arrow
    end
  end

  list = UI.VList(panel, {
    rows = 13, rowH = 24, width = 730,
    cols = { { x = 46, w = 176 }, { x = 224, w = 44, justify = "CENTER" },
      { x = 392, w = 120 }, { x = 516, w = 194 } },
    buildRow = function(r)
      r.dot = r:CreateTexture(nil, "ARTWORK")
      r.dot:SetSize(8, 8)
      r.dot:SetPoint("LEFT", 6, 0)
      r.cIcon = r:CreateTexture(nil, "ARTWORK")
      r.cIcon:SetSize(18, 18)
      r.cIcon:SetPoint("LEFT", 22, 0)
      r.rankIcon = UI.RankIconFrame(r, 12)               -- the rank's icon, before its name
      r.rankIcon:SetPoint("LEFT", 374, 0)
      r.rIcons = {}
      for i = 1, 4 do
        local t = r:CreateTexture(nil, "ARTWORK")
        t:SetSize(16, 16)
        t:SetPoint("LEFT", 284 + (i - 1) * 20, 0)
        r.rIcons[i] = t
      end
    end,
  })
  list.frame:SetPoint("TOPLEFT", 0, -126)
  list.render = function(row, m)
    row.dot:SetColorTexture(m.online and 0.2 or 0.4, m.online and 0.9 or 0.4, m.online and 0.25 or 0.4, 1)
    if setClassTexture(row.cIcon, m.class) then row.cIcon:Show() else row.cIcon:Hide() end
    row.cols[1]:SetText(BT.FullName(m.name,BT.ClassHex(m.class)))
    row.cols[2]:SetText(m.level)
    row.cols[3]:SetText(UI.RankLabel(m.rank,m.rankIndex))
    UI.SetRankIcon(row.rankIcon, m.rank, m.rankIndex)
    row.rankIcon:SetAlpha(m.online and 1 or 0.45)
    row.cols[4]:SetText(m.zone or "")
    local roles = BT.db.roles[m.name] or ""
    local n = 0
    for _, code in ipairs(ROLE_CODES) do
      if roles:find(code, 1, true) then
        n = n + 1
        BT.SetRoleIcon(row.rIcons[n], code)
        row.rIcons[n]:Show()
      end
    end
    for i = n + 1, 4 do row.rIcons[i]:Hide() end
    local a = m.online and 1 or 0.45
    for _, fs in ipairs(row.cols) do fs:SetAlpha(a) end
    row.cIcon:SetAlpha(a)
  end
  list.onActivate = function(m) P.OpenMenu(m.name) end
  list.onEnter = function(row, m)
    local rp = BT.RPFields(m.name)
    local invite = BT.GuildLog and BT.GuildLog.InvitedLine and BT.GuildLog.InvitedLine(m.name)
    if not invite and not rp.NT and not rp.CU and not rp.NA and not m.rank and not m.zone then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(BT.FullName(m.name,BT.ClassHex(m.class)), 1, 0.82, 0)
    if rp.NA and rp.NA~=m.name then GameTooltip:AddLine(m.name,.7,.7,.7) end
    if m.rank and m.rank~="" then GameTooltip:AddLine(UI.RankLabel(m.rank,m.rankIndex),1,1,1,true) end
    if invite then GameTooltip:AddLine(invite,.8,.8,.8,true) end
    if m.zone and m.zone~="" then GameTooltip:AddLine(m.zone,.8,.8,.8,true) end
    if rp.NT then GameTooltip:AddLine(rp.NT, 0.9, 0.8, 0.7, true) end
    if rp.CU then GameTooltip:AddLine(L.rp_currently .. " " .. rp.CU, 0.7, 0.9, 0.7, true) end
    GameTooltip:AddLine(L.rp_tooltip_hint, 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end
  list.onLeave = function() GameTooltip:Hide() end
  list.onClick = function(m) P.OpenMenu(m.name) end
  list.onAlt = function(m) whisper(m.name) end
  list.onAlt2 = function() openSortMenu() end

  countText = UI.Text(panel, BT.Font("GameFontHighlightSmall"))
  countText:SetPoint("BOTTOMLEFT", 0, 22)
  countText:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  local help = UI.Text(panel, BT.Font("GameFontHighlightSmall"), "players_help")
  help:SetPoint("BOTTOMLEFT", 0, 4)
  help:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  -- Gamepad: three zones, top to bottom: "roles" (My role), "filters" (the
  -- role / class filter icons and Clear) and "list" (the members). Up on the
  -- first member goes to the filters, Up again to My role; Down comes back.
  local zone, roleIdx, filterIdx, searchIdx = "list", 1, 1, 1
  local function setZone(z)
    zone = z
    for i, code in ipairs(ROLE_CODES) do
      myChecks[code]:SetFocused(z == "roles" and i == roleIdx)
    end
    for i, b in ipairs(searchItems) do b:SetFocused(z == "search" and i == searchIdx) end
    for i, b in ipairs(filterBtns) do b:SetFocused(z == "filters" and i == filterIdx) end
    list.showSel = (z == "list")
    list:Refresh()
    panel.hintKey = (z == "roles") and "hint_players_roles" or (z == "filters") and "hint_players_filters"
      or (z == "search") and (editingLevel and "hint_players_level" or "hint_players_search") or "hint_players"
    if BT.Main then BT.Main.UpdateHint() end
  end
  panel.onAction = function(action)
    if action == "MENU" and BT.HasSisterGuild() then BT.Crew.Open() return end   -- R3: the company crew
    if zone == "roles" then
      if action == "LEFT" then
        roleIdx = (roleIdx - 2) % #ROLE_CODES + 1
        setZone("roles")
      elseif action == "RIGHT" then
        roleIdx = roleIdx % #ROLE_CODES + 1
        setZone("roles")
      elseif action == "ACCEPT" then
        local code = ROLE_CODES[roleIdx]
        toggleMyRole(code)
        P.Refresh()
      elseif action == "DOWN" then
        setZone("search")
      elseif action == "ALT2" then
        openSortMenu()
      end
      return
    end
    if zone == "search" then
      local item = searchItems[searchIdx]
      if editingLevel then                       -- changing a level box
        if action == "LEFT" then stepLevel(editingLevel, -1)
        elseif action == "RIGHT" then stepLevel(editingLevel, 1)
        elseif action == "UP" then stepLevel(editingLevel, 10)
        elseif action == "DOWN" then stepLevel(editingLevel, -10)
        elseif action == "ACCEPT" or action == "BACK" then editingLevel = nil; setZone("search") end
        return
      end
      if action == "LEFT" then
        searchIdx = math.max(1, searchIdx - 1); setZone("search")
      elseif action == "RIGHT" then
        searchIdx = math.min(#searchItems, searchIdx + 1); setZone("search")
      elseif action == "ACCEPT" then
        if item == searchBox then searchBox:SetFocus()          -- (an on-screen keyboard addon can type in it)
        elseif item == onlineCheck or item == group then item:Click()
        else editingLevel = item; setZone("search") end
      elseif action == "UP" then
        setZone("roles")
      elseif action == "DOWN" then
        setZone("filters")
      elseif action == "ALT2" then
        openSortMenu()
      end
      return
    end
    if zone == "filters" then
      if action == "LEFT" then
        filterIdx = math.max(1, filterIdx - 1); setZone("filters")
      elseif action == "RIGHT" then
        filterIdx = math.min(#filterBtns, filterIdx + 1); setZone("filters")
      elseif action == "ACCEPT" then
        filterBtns[filterIdx]:Click()
        setZone("filters")
      elseif action == "UP" then
        setZone("search")
      elseif action == "DOWN" then
        setZone("list")
      elseif action == "ALT2" then
        openSortMenu()
      end
      return
    end
    if action == "UP" and list.sel <= 1 then
      setZone("filters")
      return
    end
    list:HandleAction(action)
  end
  panel.onBack = function()
    if searchBox:HasFocus() then searchBox:ClearFocus() return true end
    if editingLevel then editingLevel = nil; setZone("search") return true end
    if zone == "roles" or zone == "filters" or zone == "search" then setZone("list") return true end
  end

  panel.OnShowTab = function()
    BT.RequestRoster()
    syncWidgets()
    P.Refresh()
    setZone(zone)
  end
  panel.hintKey = "hint_players"
  return panel
end

-- ============================================================================
--  Remote gear viewer
-- ============================================================================
local SLOT_NAMES = {
  [1] = "HEADSLOT", [2] = "NECKSLOT", [3] = "SHOULDERSLOT", [4] = "SHIRTSLOT", [5] = "CHESTSLOT",
  [6] = "WAISTSLOT", [7] = "LEGSSLOT", [8] = "FEETSLOT", [9] = "WRISTSLOT", [10] = "HANDSSLOT",
  [11] = "FINGER0SLOT", [12] = "FINGER1SLOT", [13] = "TRINKET0SLOT", [14] = "TRINKET1SLOT",
  [15] = "BACKSLOT", [16] = "MAINHANDSLOT", [17] = "SECONDARYHANDSLOT", [18] = "RANGEDSLOT", [19] = "TABARDSLOT",
}
local SLOT_ORDER = { 1, 2, 3, 15, 5, 4, 19, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }

BT.gear = BT.gear or {}
local gearWin, gearList, gearName

local function itemInfo(itemString)
  local id = tonumber(itemString:match("item:(%d+)"))
  local name, link, quality, icon
  if C_Item and C_Item.GetItemInfo and id then
    name, link, quality = C_Item.GetItemInfo(itemString)
    if not name and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
  end
  if id and C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(id) end
  return id, name, link, quality, icon
end

local function gearData()
  local out = {}
  local data = BT.gear[gearName] or {}
  for _, slot in ipairs(SLOT_ORDER) do
    out[#out + 1] = { slot = slot, item = data[slot] }
  end
  return out
end

local function refreshGear()
  if gearWin and gearWin:IsShown() then gearList:SetData(gearData(), true) end
end

local function buildGearWindow()
  gearWin = UI.Window("BlacktideGearFrame", 470, 500, nil, { plaqueW = 300 })
  gearWin.title:SetText("")
  gearWin.hintFn = function() return L.hint_list end
  gearWin.status = UI.Text(gearWin.content, BT.Font("GameFontHighlightSmall"))
  gearWin.status:SetPoint("TOPLEFT", 0, 0)
  gearWin.status:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  gearList = UI.VList(gearWin.content, {
    rows = 13, rowH = 28, width = 430,
    cols = { { x = 34, w = 110, font = BT.Font("GameFontNormalSmall") }, { x = 148, w = 270 } },
  })
  gearList.frame:SetPoint("TOPLEFT", 0, -22)
  gearList.render = function(row, e)
    row.cols[1]:SetText(_G[SLOT_NAMES[e.slot]] or ("#" .. e.slot))
    if e.item then
      local id, name, link, quality, icon = itemInfo(e.item)
      row.icon:SetTexture(icon)
      row.icon:Show()
      local hex = "|cffffffff"
      if quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] then
        hex = ITEM_QUALITY_COLORS[quality].hex or hex
      end
      row.cols[2]:SetText(hex .. (name or "...") .. "|r")
    else
      row.cols[2]:SetText("|cff978f9a" .. L.gear_empty .. "|r")
    end
  end
  gearList.onEnter = function(row, e)
    if e.item then
      GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
      pcall(GameTooltip.SetHyperlink, GameTooltip, e.item)
      GameTooltip:Show()
    end
  end
  gearList.onLeave = function() GameTooltip:Hide() end
  local function linkIt(e)
    if e.item then
      local _, _, link = itemInfo(e.item)
      if link then BT.LinkToChat(link) end
    end
  end
  gearList.onActivate = linkIt
  gearList.onAlt = linkIt
  gearList.onClick = function(e) linkIt(e) end
  gearWin.ctx.onAction = function(action)
    if action == "BACK" then gearWin:Hide() return end
    gearList:HandleAction(action)
  end
end

BT.On("GET_ITEM_INFO_RECEIVED", function() refreshGear() end)

function P.RequestGear(name)
  if not gearWin then buildGearWindow() end
  gearName = name
  BT.gear[name] = {}
  gearWin.title:SetText(BT.Lf("gear_title", name))
  gearWin.status:SetText(BT.Lf("gear_waiting", name))
  gearList:SetData(gearData())
  gearWin:Show()
  BT.Comms.Whisper(name, "Q")
  BT.After(8, function()
    if gearWin:IsShown() and gearName == name and not next(BT.gear[name] or {}) then
      gearWin.status:SetText(BT.Lf("gear_offline", name))
    end
  end)
end

BT.Comms.On("Q", function(sender, dist, gk)
  if not BT.roster[sender] then return end   -- only guild members may ask
  if not BT.Security.Allow("gear_ask", sender, 20) then return end     -- (20 whispers per ask)
  for slot = 1, 19 do
    local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
    if link then
      local itemString = link:match("(item:[%-%d:]+)")
      if itemString then BT.Comms.Whisper(sender, "G", slot, itemString) end
    end
  end
  BT.Comms.Whisper(sender, "G", 0, "")   -- end marker
end)

BT.Comms.On("G", function(sender, dist, gk, slot, itemString)
  slot = tonumber(slot)
  if not slot or not gearName or sender ~= gearName then return end
  if slot == 0 then
    if gearWin and gearWin:IsShown() then gearWin.status:SetText("") end
    return
  end
  if slot < 1 or slot > 19 or not itemString or not itemString:match("^item:[%-%d:]+$") then return end
  BT.gear[sender] = BT.gear[sender] or {}
  BT.gear[sender][slot] = itemString
  if gearWin and gearWin:IsShown() then
    gearWin.status:SetText("")
    refreshGear()
  end
end)

-- ============================================================================
--  Shared profile viewer. Character actions always use the roster identity.
-- ============================================================================
local rpWin, rpName, preferNative
local RP_LINES = {
  { "AG", "rp_age" }, { "RA", "rp_race" }, { "RC", "rp_class" }, { "AH", "rp_height" }, { "AW", "rp_weight" },
  { "AE", "rp_eyes" }, { "HH", "rp_home" }, { "HB", "rp_birth" }, { "NI", "rp_nick" }, { "MO", "rp_motto" },
  { "PN", "rp_pronouns" }, { "NH", "rp_house" },
}

-- Match the roster GUID, never an RP alias or a partial first name.
local function profileUnit(member)
  if BT.IsMe(rpName) then return "player" end
  if not member or not member.guid or not BT.U then return end
  local function matches(unit)
    return BT.U(UnitGUID,unit)==member.guid and (not UnitIsVisible or BT.U(UnitIsVisible,unit))
  end
  if matches("target") then return "target" end
  if matches("focus") then return "focus" end
  local prefix=BT.U(IsInRaid) and "raid" or "party"
  for i=1,math.min(BT.U(GetNumGroupMembers) or 0,40) do
    if matches(prefix..i) then return prefix..i end
  end
end

local function clearPortrait()
  local p=rpWin.identity
  p.unit=nil
  if p.model then
    p.model:Hide()
    pcall(p.model.ClearModel,p.model)
  end
  p.icon:Show()
end

local function turnPortrait(step)
  local p=rpWin.identity
  if not p.unit then return end
  p.angle=(p.angle+step*.35)%(2*math.pi)
  pcall(p.model.SetFacing,p.model,p.angle)
end

local function refreshPortrait()
  if not rpWin:IsShown() or not rpName then return end
  local p=rpWin.identity
  local m=BT.roster[rpName]
  local unit=profileUnit(m)
  if p.unit==unit and p.bound==rpName and p.member==m then return end
  clearPortrait()
  p.bound,p.member,p.angle=rpName,m,0
  local guild=(m or BT.IsMe(rpName)) and BT.GuildName()
  p.crest:SetTexture(BT.GuildEmblem(guild))
  p.crest:SetShown(guild~=nil)
  p.guild:SetText(guild or "")
  p.rank:SetText(m and UI.RankLabel(m.rank,m.rankIndex,guild) or "")
  local class=m and m.classLoc or ""
  if m and m.level and m.level>0 then class=m.level.."  "..class end
  p.class:SetText(BT.ClassHex(m and m.class)..class.."|r")

  local race,sex
  if BT.ChatProfile then
    local ok,_,_,r,s=pcall(BT.ChatProfile,rpName)
    if ok then race,sex=r,s end
  end
  local atlas=BT.RaceAtlas and BT.RaceAtlas(race,sex)
  p.icon:SetTexCoord(0,1,0,1)
  if not (atlas and p.icon.SetAtlas and pcall(p.icon.SetAtlas,p.icon,atlas))
    and not BT.SetClassIcon(p.icon,m and m.class) then
    p.icon:SetTexture(BT.GuildEmblem(guild))
    p.crest:Hide()
  end
  if not unit or not p.model then return end
  p.model:Show()
  local ok,result=pcall(p.model.SetUnit,p.model,unit)
  if not ok or result==false then clearPortrait();return end
  p.unit=unit
  p.icon:Hide()
  p.crest:SetShown(guild~=nil)
  pcall(p.model.SetPortraitZoom,p.model,.55)
  turnPortrait(0)
end

local function buildIdentity(c)
  local p={}
  rpWin.identity=p
  local box=CreateFrame("Frame",nil,c)
  box:SetPoint("TOPLEFT",0,0)
  box:SetSize(212,250)
  if box.SetClipsChildren then box:SetClipsChildren(true) end
  local bg=box:CreateTexture(nil,"BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(.04,.03,.055,.7)
  local trim=box:CreateTexture(nil,"BORDER")
  trim:SetPoint("BOTTOMLEFT")
  trim:SetSize(212,2)
  trim:SetColorTexture(UI.ArtAccent())
  p.icon=box:CreateTexture(nil,"ARTWORK")
  p.icon:SetPoint("CENTER")
  p.icon:SetSize(120,120)
  local ok,model=pcall(CreateFrame,"PlayerModel",nil,box)
  if ok and model then
    p.model=model
    model:SetPoint("TOPLEFT",2,-2)
    model:SetPoint("BOTTOMRIGHT",-2,3)
    model:EnableMouseWheel(true)
    model:SetScript("OnMouseWheel",function(_,delta) turnPortrait(delta) end)
    model:Hide()
  end
  p.crest=c:CreateTexture(nil,"ARTWORK")
  p.crest:SetPoint("TOPLEFT",80,-261)
  p.crest:SetSize(52,52)
  local function caption(y,font)
    local text=UI.Text(c,BT.Font(font))
    text:SetPoint("TOPLEFT",0,-y)
    text:SetWidth(212)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(false)
    return text
  end
  p.guild=caption(319,"GameFontNormalLarge")
  p.rank=caption(344,"GameFontHighlight")
  p.class=caption(371,"GameFontHighlight")
  for _,event in ipairs({"PLAYER_TARGET_CHANGED","PLAYER_FOCUS_CHANGED","GROUP_ROSTER_UPDATE",
      "GUILD_ROSTER_UPDATE","UNIT_MODEL_CHANGED"}) do
    pcall(box.RegisterEvent,box,event)
  end
  box:SetScript("OnEvent",function(_,event,unit)
    if not rpWin:IsShown() then return end
    if event=="UNIT_MODEL_CHANGED" then
      if not unit or unit~=p.unit then return end
      p.bound=nil
    end
    refreshPortrait()
  end)
  rpWin:HookScript("OnHide",function()
    clearPortrait()
    p.bound,p.member=nil,nil
    if BT.NativeRP then BT.NativeRP.Close() end
  end)
end

local function renderProfile()
  if not rpWin or not rpWin:IsShown() then return end
  local f = BT.RPFields(rpName)
  local member=BT.roster[rpName]
  local native=BT.NativeRP and BT.NativeRP.Read(rpName)
  local external=f.NA or f.NT or f.DE or f.HI or f.CU or f.PS or f.PE or f.eyeHex
  for _,line in ipairs(RP_LINES) do external=external or f[line[1]] end
  local useNative=native and (preferNative or not external)
  if BT.NativeRP and rpWin.mode then
    rpWin.mode:SetShown(native~=nil and not not external)
    rpWin.mode:SetLabel(useNative and L.native_external or "Blacktide")
  end
  local base=BT.RPBase and BT.RPBase(rpName,profileUnit(member)) or {}
  if useNative then
    -- Never write display defaults or imported fields into SavedVariables.
    f=setmetatable({RA=f.RA,RC=f.RC,AE=f.AE,eyeHex=f.eyeHex},{__index=native})
  end
  f.RA=f.RA or base.RA
  f.RC=f.RC or base.RC
  rpWin.name:SetText(useNative and (f.NA or rpName) or BT.FullName(rpName,BT.ClassHex(member and member.class)))
  rpWin.titleLine:SetText(f.NA and f.NA~=rpName and rpName or "")
  local lines = {}
  if f.NT then lines[#lines+1]="|cffe3d8c4"..f.NT.."|r" end
  for _, l in ipairs(RP_LINES) do
    local value=f[l[1]]
    if l[1]=="AE" and f.eyeHex then value="|cff"..f.eyeHex.."●|r "..(value or "#"..f.eyeHex) end
    if value then lines[#lines + 1] = "|cffe3d8c4" .. L[l[2]] .. ":|r " .. value end
  end
  if f.PE then lines[#lines+1]="\n|cffe3d8c4"..L.native_glance.."|r\n"..f.PE end
  if f.CU then lines[#lines + 1] = "\n|cffe3d8c4" .. L.rp_currently .. "|r " .. f.CU end
  for _,section in ipairs({{"DE","rp_description"},{"PS","rp_personality"},{"HI","rp_history"}}) do
    local text=f[section[1]]
    if text then lines[#lines+1]="\n|cffe3d8c4"..L[section[2]].."|r\n"..text end
  end
  if #lines == 0 and not f.NA then lines[1] = "|cff978f9a" .. L.native_empty .. "|r" end
  rpWin.body:SetText(table.concat(lines, "\n"))
  rpWin.bodyFrame:SetHeight(math.max(10,rpWin.body:GetStringHeight()+8))
  rpWin.scroll:UpdateScrollChildRect()
  rpWin.scroll:SetVerticalScroll(math.min(rpWin.scroll:GetVerticalScroll(),rpWin.scroll:GetVerticalScrollRange()))
end

function P.ShowProfile(name,nativeFirst)
  if not rpWin then
    rpWin = UI.Window("BlacktideRPProfileFrame", 720, 510, "rp_profile", { plaqueW = 260 })
    rpWin.hintFn = function() return L.native_view_hint end
    local c = rpWin.content
    buildIdentity(c)
    rpWin.name = UI.Text(c, BT.Font("GameFontNormalLarge"))
    rpWin.name:SetPoint("TOPLEFT", 230, -4)
    rpWin.name:SetWidth(440)
    rpWin.name:SetJustifyH("LEFT")
    rpWin.name:SetWordWrap(true)
    rpWin.name:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
    rpWin.titleLine = UI.Text(c, BT.Font("GameFontHighlight"))
    rpWin.titleLine:SetPoint("TOPLEFT", rpWin.name, "BOTTOMLEFT", 0, -4)
    rpWin.titleLine:SetWidth(440)
    rpWin.titleLine:SetJustifyH("LEFT")
    rpWin.titleLine:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    local sf = CreateFrame("ScrollFrame", nil, c)
    sf:SetPoint("TOPLEFT", rpWin.titleLine, "BOTTOMLEFT", 0, -10)
    sf:SetPoint("BOTTOMRIGHT", 0, BT.NativeRP and 38 or 0)
    if BT.NativeRP then
      rpWin.mode=UI.Button(c,200,26,nil,function()
        preferNative=not preferNative
        rpWin.scroll:SetVerticalScroll(0)
        renderProfile()
      end)
      rpWin.mode:SetPoint("BOTTOMLEFT",230,0)
      rpWin.mode:SetPadKey("PAD3")
      rpWin.edit=UI.Button(c,208,26,"native_edit",function() rpWin:Hide();BT.NativeRP.Open() end)
      rpWin.edit:SetPoint("BOTTOMRIGHT",0,0)
      rpWin.edit:SetPadKey("PAD4")
    end
    local child = CreateFrame("Frame", nil, sf)
    rpWin.bodyFrame=child
    child:SetSize(430, 10)
    sf:SetScrollChild(child)
    rpWin.body = child:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlight"))
    rpWin.body:SetPoint("TOPLEFT", 0, 0)
    rpWin.body:SetWidth(430)
    rpWin.body:SetWordWrap(true)
    if rpWin.body.SetNonSpaceWrap then rpWin.body:SetNonSpaceWrap(true) end
    rpWin.body:SetJustifyH("LEFT")
    rpWin.body:SetJustifyV("TOP")
    rpWin.body:SetSpacing(2)
    sf:EnableMouseWheel(true)
    local function scroll(d)
      local max = math.max(0, rpWin.body:GetStringHeight() - sf:GetHeight())
      sf:SetVerticalScroll(math.max(0, math.min(max, sf:GetVerticalScroll() + d)))
    end
    sf:SetScript("OnMouseWheel", function(_, d) scroll(-d * 40) end)
    UI.RegisterScroller(sf, function(rows) scroll(rows * 20) end)   -- (the right stick)
    rpWin.scroll = sf
    rpWin.ctx.onAction = function(action)
      if action == "BACK" then rpWin:Hide()
      elseif action=="LEFT" then turnPortrait(-1)
      elseif action=="RIGHT" then turnPortrait(1)
      elseif action=="ALT" and BT.NativeRP and rpWin.mode:IsShown() then rpWin.mode:Click()
      elseif action=="ALT2" and BT.NativeRP and rpWin.edit:IsShown() then rpWin.edit:Click()
      elseif action == "UP" or action == "PAGEUP" then scroll(-60)
      elseif action == "DOWN" or action == "PAGEDOWN" then scroll(60) end
    end
  end
  rpName,preferNative=name,nativeFirst==true
  if BT.NativeRP then
    rpWin.edit:SetShown(BT.IsMe(name) and not BT.NativeRP.Import())
    BT.NativeRP.Request(name,renderProfile)
  end
  rpWin.scroll:SetVerticalScroll(0)
  rpWin:Show()
  refreshPortrait()
  renderProfile()
  BT.RequestRP(name)
  BT.After(2, renderProfile)
  BT.After(5, renderProfile)
end

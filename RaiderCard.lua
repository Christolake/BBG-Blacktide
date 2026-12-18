local ADDON, BT = ...

-- ============================================================================
--  Raider card: a teammate's sheet, like an armory page, inside Spoils of War
--  (a teammate > Wishlist; Back or B returns to the list). Across the top:
--  portrait, name, level and class, team, the rank's large icon, item level,
--  Dad KP, spec and roles, attunements. Below: the gear they wear (as their
--  own Blacktide shared it: BT.Gear; Guilds of WoW has only the item level)
--  and their wishlist. Read only; nothing is asked of anyone.
--
--  The portrait: their face when the game can draw them (in my group, my
--  target); else their race's portrait (their Blacktide shares race and sex
--  with their gear); else their class in its circle.
-- ============================================================================
local UI, L = BT.UI, BT.L
local Card = {}
BT.RaiderCard = Card

local CLASS_BY_ID = { [1] = "WARRIOR", [2] = "PALADIN", [3] = "HUNTER", [4] = "ROGUE", [5] = "PRIEST",
  [7] = "SHAMAN", [8] = "MAGE", [9] = "WARLOCK", [11] = "DRUID" }
local RACES = { Human = true, Orc = true, Dwarf = true, NightElf = true, Scourge = true, Tauren = true, Gnome = true, Troll = true }

local function same(a, b)
  local f = BT.GoWShare and BT.GoWShare.SameCharacter
  if type(a) ~= "string" or type(b) ~= "string" then return false end
  if a:lower() == b:lower() then return true end
  return f and f(a, b) == true or false
end

-- what Guilds of WoW knows of this member (its teams' rosters): item level, spec, team
function Card.GoWMember(name)
  local B = BT.GoWBridge
  local ok, teams = pcall(function() return B and B.RosterTeams and B.RosterTeams() end)
  for _, t in ipairs(ok and type(teams) == "table" and teams or {}) do
    for _, m in ipairs(type(t) == "table" and type(t.members) == "table" and t.members or {}) do
      if type(m) == "table" and same(m.name, name) then return m, t end
    end
  end
end

local function unitOf(name)
  local units = { "target", "mouseover", "focus" }
  local n = (GetNumGroupMembers and GetNumGroupMembers()) or 0
  local raid = IsInRaid and IsInRaid()
  for i = 1, math.min(n, 40) do units[#units + 1] = raid and ("raid" .. i) or ("party" .. i) end
  for _, u in ipairs(units) do
    local ok, un = pcall(UnitName, u)
    if ok and type(un) == "string" and not (issecretvalue and issecretvalue(un)) and same(un, name)
      and UnitIsPlayer and UnitIsPlayer(u) then return u end
  end
end

local function itemText(id, link)
  local get = C_Item and C_Item.GetItemInfo or GetItemInfo
  local nameText, _, quality, _, _, _, _, _, _, icon = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
  if get then nameText, _, quality, _, _, _, _, _, _, icon = get(link or id) end
  local hex = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] and ITEM_QUALITY_COLORS[quality].hex
  icon = icon or (GetItemIcon and GetItemIcon(id))
  return (icon and ("|T" .. icon .. ":18:18|t  ") or "") .. (hex or "") .. (nameText or ("#" .. tostring(id))) .. (hex and "|r" or "")
end

local frame, gearList, wishList, current, focus, back
local W = {}

local function rows(name)
  local Gear = BT.Gear
  local worn = Gear and Gear.Of and Gear.Of(name)
  local gear = {}
  if worn then
    for _, slot in ipairs(Gear.SLOTS or {}) do
      local g = worn.slots and worn.slots[slot]
      gear[#gear + 1] = { slot = slot, label = Gear.SlotName(slot),
        text = g and itemText(g.item, Gear.Link(g)) or "|cff978f9a—|r", link = g and Gear.Link(g) }
    end
  end
  local okW, wishes = pcall(BT.RaidPoints and BT.RaidPoints.MemberWishlist or function() return {} end, name)
  return gear, okW and wishes or {}, worn
end

-- dress a model as this character: race and sex, then each piece of gear
local RACE_ID = { Human = 1, Orc = 2, Dwarf = 3, NightElf = 4, Scourge = 5, Tauren = 6, Gnome = 7, Troll = 8 }
local function dress(model, race, sex, worn, unit)
  if not model or not model.SetUnit then return false end
  local ok = pcall(function()
    if unit then
      model:SetUnit(unit)
    else
      if not (race and RACE_ID[race] and model.SetCustomRace) then error("no race") end
      model:SetUnit("player")
      model:SetCustomRace(RACE_ID[race], tonumber(sex) == 3 and 1 or 0)
      if model.Undress then model:Undress() end
      for _, g in pairs(worn and worn.slots or {}) do
        if g.item then model:TryOn("item:" .. g.item .. ":" .. (g.enchant or 0)) end
      end
    end
  end)
  return ok
end
Card.Dress = dress

local function portrait(name, class, worn)
  local unit = unitOf(name)
  local race, sex = worn and worn.race, worn and worn.sex
  if not race and BT.ChatProfile then
    local okP, _, _, r, s = pcall(BT.ChatProfile, name)
    if okP then race, sex = r, s end
  end
  W.race, W.sex, W.worn, W.unit = race, sex, worn, unit
  -- the 3D face when the client can draw it (their race wearing their gear)
  if dress(W.face, race, sex, worn, unit) then
    pcall(W.face.SetPortraitZoom, W.face, 1)
    W.face:Show()
    W.portrait:Hide()
    return
  end
  W.face:Hide()
  W.portrait:Show()
  if unit and SetPortraitTexture then
    SetPortraitTexture(W.portrait, unit)
    W.portrait:SetTexCoord(0, 1, 0, 1)
    return
  end
  W.portrait:Show()
  if type(race) == "string" and RACES[race] then
    W.portrait:SetTexture("Interface\\CharacterFrame\\TemporaryPortrait-" .. (tonumber(sex) == 3 and "Female" or "Male") .. "-" .. race)
    W.portrait:SetTexCoord(0, 1, 0, 1)
  elseif class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class] then
    W.portrait:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
    W.portrait:SetTexCoord(unpack(CLASS_ICON_TCOORDS[class]))
  else
    W.portrait:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    W.portrait:SetTexCoord(0, 1, 0, 1)
  end
end

local function fill()
  if not frame or not current then return end
  local name = current
  local r = BT.roster and BT.roster[name] or {}
  local gm, team = Card.GoWMember(name)
  local class = r.class or (gm and CLASS_BY_ID[tonumber(gm.classId) or 0])
  local gear, wishes, worn = rows(name)
  portrait(name, class, worn)
  W.name:SetText(BT.PlayerTag(name, { noLevel = true, class = class }))
  local level = tonumber(r.level) or (gm and tonumber(gm.level)) or (worn and tonumber(worn.level))
  local className = class and ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class) or ""
  W.level:SetText(level and BT.Lf("card_level", level, className) or className)
  local teamName = team and (team.name or team.title)
  local T = BT.RaidTeams
  W.team:SetText(teamName and ((T and T.Hex(teamName) or "") .. teamName .. "|r") or "")
  -- the rank: its large icon, its name under it
  local hasRank = type(r.rank) == "string" and r.rank ~= ""
  W.rankLabel:SetText(hasRank and UI.RankLabel(r.rank, r.rankIndex) or "")
  if not (hasRank and UI.SetRankIcon(W.rank, r.rank, r.rankIndex)) then W.rank:Hide() end
  -- item level: Guilds of WoW's (equipped), else the gear shared here
  local ilvl = gm and tonumber(gm.itemLevelEquipped) or nil
  if not ilvl and worn and BT.Gear.ItemLevel then ilvl = BT.Gear.ItemLevel(worn.slots or {}) end
  W.ilvl:SetText(ilvl and tostring(math.floor(ilvl + .5)) or "—")
  -- Dad KP
  local balance
  local okV, view = pcall(BT.RaidPoints and BT.RaidPoints.View or function() return nil end)
  for _, m in ipairs(okV and view and view.members or {}) do
    if same(m.main, name) then balance = m.balance end
  end
  local cap = (view and view.phase == 2) and 60 or 40
  W.dkp:SetValue(balance or 0, cap, BT.Lf("card_dkp_of", cap))
  -- spec and roles; attunements
  local spec = gm and type(gm.spec) == "string" and gm.spec ~= "" and gm.spec or nil
  local main, off
  if T and T.Roles then main, off = T.Roles(name, class) end
  local function icon(code) return code and ("|T" .. BT.RoleTexture(code) .. ":20:20|t") or "—" end
  W.spec:SetText(spec or "")
  W.roleMain:SetText(L.team_role_main .. "  " .. icon(main))
  W.roleOff:SetText(L.team_role_off .. "  " .. icon(off))
  W.attune:SetText(BT.Attunement and BT.Attunement.Cell and BT.Attunement.Cell(name) or "")
  -- the gear and the wishlist
  gearList:SetData(gear, true)
  W.gearNote:SetText(worn and BT.Lf("card_gear_age", date("%d/%m %H:%M", worn.at or 0)) or BT.Lf("card_no_gear", BT.Short and BT.Short(name) or name))
  wishList:SetData(wishes, true)
  W.wishNote:SetText(#wishes == 0 and BT.Lf("spoils_wishlist_none", BT.Short and BT.Short(name) or name) or "")
end

local function setFocus(which)
  focus = which
  gearList.showSel = (which == "gear")
  wishList.showSel = (which == "wish")
  gearList:Refresh()
  wishList:Refresh()
end

local function tip(owner, link)
  if not link or not GameTooltip then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  pcall(GameTooltip.SetHyperlink, GameTooltip, link)
  GameTooltip:Show()
end

-- the card, inside a window's content (x, the width and height it may use);
-- backButton: relabelled "Back" while the card shows
local spot
function Card.Embed(parent, x, width, height, backButton)
  -- (built the first time a card is shown)
  spot = { parent = parent, x = x, width = width, height = height }
  back = backButton
end
local function build()
  local parent, x, width, height = spot.parent, spot.x, spot.width, spot.height
  frame = CreateFrame("Frame", nil, parent)
  frame:SetPoint("TOPLEFT", x, 0)
  frame:SetSize(width, height)
  frame:SetFrameLevel(parent:GetFrameLevel() + 20)
  frame:EnableMouse(true)
  local bg = frame:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(unpack(UI.colors.bg))
  local function text(font, x0, y, w, justify)
    local fs = UI.Text(frame, BT.Font(font))
    fs:SetPoint("TOPLEFT", x0, -y)
    fs:SetWidth(w)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
  end
  -- across the top: who
  local strip = frame:CreateTexture(nil, "BORDER")
  strip:SetPoint("TOPLEFT"); strip:SetSize(width, 112); strip:SetColorTexture(unpack(UI.colors.field))
  local edge = frame:CreateTexture(nil, "ARTWORK")
  edge:SetPoint("TOPLEFT", 0, -111); edge:SetSize(width, 1); edge:SetColorTexture(.61, .42, .24, .75)
  W.portrait = frame:CreateTexture(nil, "ARTWORK")
  W.portrait:SetSize(92, 92)
  W.portrait:SetPoint("TOPLEFT", 10, -10)
  -- their race in 3D wearing their gear, as a portrait (face) and, with X or a
  -- click, full height over the gear list (drag or the stick turns it)
  W.face = CreateFrame("DressUpModel", nil, frame)
  W.face:SetSize(92, 92)
  W.face:SetPoint("TOPLEFT", 10, -10)
  W.face:Hide()
  W.body = CreateFrame("DressUpModel", nil, frame)
  W.body:SetPoint("TOPLEFT", 0, -122)
  W.body:SetSize(math.floor((width - 16) / 2), height - 122)
  W.body:SetFrameLevel(frame:GetFrameLevel() + 10)
  local bodyBg = W.body:CreateTexture(nil, "BACKGROUND")
  bodyBg:SetAllPoints(); bodyBg:SetColorTexture(unpack(UI.colors.bg))
  W.body:Hide()
  W.body:EnableMouse(true)
  local turning
  W.body:SetScript("OnMouseDown", function(self) turning = GetCursorPosition() end)
  W.body:SetScript("OnMouseUp", function() turning = nil end)
  W.body:SetScript("OnUpdate", function(self)
    if not turning or not self.SetFacing then return end
    local x = GetCursorPosition()
    self.facing = (self.facing or 0) + (x - turning) / 80
    turning = x
    pcall(self.SetFacing, self, self.facing)
  end)
  local hit = CreateFrame("Button", nil, frame)
  hit:SetAllPoints(W.portrait)
  hit:SetScript("OnClick", function() Card.ToggleBody() end)
  W.name = text("GameFontNormalLarge", 112, 14, 196)
  W.level = text("GameFontHighlight", 112, 42, 196)
  W.team = text("GameFontHighlightSmall", 112, 66, 196)
  W.spec = text("GameFontHighlightSmall", 112, 86, 196)
  -- the rank: the kit's large icon
  W.rank = UI.RankIconFrame(frame, 64)
  W.rank:SetPoint("TOPLEFT", 318, -10)
  W.rankLabel = text("GameFontHighlightSmall", 296, 80, 108, "CENTER")
  -- item level and Dad KP: big numbers, a caption under each
  local function stat(x0, caption)
    local v = text("GameFontNormalHuge", x0, 22, 90, "CENTER")
    local c = text("GameFontHighlightSmall", x0, 64, 90, "CENTER")
    c:SetText(caption)
    c:SetTextColor(.59, .56, .6)
    return v
  end
  W.ilvl = stat(414, L.card_ilvl_caption)
  W.dkp = UI.Donut(frame, 80, 7)
  W.dkp:SetPoint("TOPLEFT", 512, -10)
  W.roleMain = text("GameFontHighlight", 604, 20, width - 610)
  W.roleOff = text("GameFontHighlight", 604, 46, width - 610)
  W.attune = text("GameFontHighlightSmall", 604, 76, width - 610)
  for _, x0 in ipairs({ 106, 290, 410, 502, 598 }) do
    local sep = frame:CreateTexture(nil, "ARTWORK")
    sep:SetPoint("TOPLEFT", x0, -16); sep:SetSize(1, 80); sep:SetColorTexture(.82, .70, .54, .24)
  end
  -- below: the gear (left) and the wishlist (right)
  local half = math.floor((width - 16) / 2)
  local gh = text("GameFontNormal", 4, 124, half)
  gh:SetText(L.card_gear)
  W.gearNote = text("GameFontHighlightSmall", 4, 144, half)
  gearList = UI.VList(frame, { rows = 12, rowH = 24, width = half, cols = { { x = 4, w = 96 }, { x = 102, w = half - 106 } } })
  gearList.frame:SetPoint("TOPLEFT", 0, -162)
  gearList.render = function(row, e)
    row.cols[1]:SetText("|cff978f9a" .. e.label .. "|r")
    row.cols[2]:SetText(e.text)
  end
  gearList.onEnter = function(row, e) tip(row, e and e.link) end
  gearList.onLeave = function() if GameTooltip then GameTooltip:Hide() end end
  local wx = half + 16
  local wh = text("GameFontNormal", wx + 4, 124, half)
  wh:SetText(L.card_wishes)
  W.wishNote = text("GameFontHighlightSmall", wx + 4, 144, half)
  wishList = UI.VList(frame, { rows = 12, rowH = 24, width = half, cols = { { x = 4, w = half - 8 } } })
  wishList.frame:SetPoint("TOPLEFT", wx, -162)
  wishList.render = function(row, e)
    local tag = type(e.balance) == "string" and e.balance ~= "" and e.balance ~= "—" and ("  " .. e.balance) or ""
    row.cols[1]:SetText((e.main or "") .. tag)
  end
  wishList.onEnter = function(row, e) tip(row, e and e.item and ("item:" .. e.item)) end
  wishList.onLeave = function() if GameTooltip then GameTooltip:Hide() end end
  frame:SetScript("OnHide", function() if GameTooltip then GameTooltip:Hide() end end)
  -- items still loading: shown once they arrive
  BT.On("GET_ITEM_INFO_RECEIVED", function() if frame:IsVisible() then fill() end end)
  frame:Hide()
  return frame
end

function Card.Show(name)
  if type(name) ~= "string" or name == "" or not (frame or spot) then return false end
  if not frame then build() end
  current = name
  frame:Show()
  fill()
  setFocus("gear")
  if back then back:SetLabel(L.back) end
  return true
end
function Card.Hide()
  if frame and frame:IsShown() then frame:Hide() end
  if W.body then W.body:Hide() end
  current = nil
end
-- the whole body, over the gear list (X / a click on the portrait)
function Card.ToggleBody()
  if not W.body then return false end
  if W.body:IsShown() then W.body:Hide() return true end
  if not dress(W.body, W.race, W.sex, W.worn, W.unit) then
    BT.Print(L.card_no_model)
    return false
  end
  pcall(W.body.SetPortraitZoom, W.body, 0)
  W.body.facing = 0
  W.body:Show()
  return true
end
function Card.Shown() return frame ~= nil and frame:IsShown() end
-- the controller: Up / Down move (with the item's tooltip), Right switches
-- between the gear and the wishlist (Left goes back to the column, as always)
function Card.Action(action)
  if action == "ALT" then Card.ToggleBody() return true end
  -- the body showing: the stick turns it
  if W.body and W.body:IsShown() and (action == "UP" or action == "DOWN") then
    W.body.facing = (W.body.facing or 0) + (action == "UP" and .4 or -.4)
    pcall(W.body.SetFacing, W.body, W.body.facing)
    return true
  end
  if action == "RIGHT" then setFocus(focus == "gear" and "wish" or "gear") return true end
  if action == "UP" or action == "DOWN" then
    local list = focus == "wish" and wishList or gearList
    list:HandleAction(action)
    local e = list.data and list.data[list.sel]
    if e and (e.link or e.item) then tip(list.frame, e.link or ("item:" .. e.item)) end
    return true
  end
  return false
end
function Card.Window() return frame end

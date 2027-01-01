local ADDON, BT = ...

-- ============================================================================
--  Roleplay tab
--    hub    -> list of roleplay tools (Bounty Board, more later)
--    board  -> the whole tab turns into a cork board of "WANTED" scrolls
--    detail -> one bounty as a big scroll: 3D model when the player is near
--              (target / mouseover / nameplate), race portrait otherwise
--  plus the window to post / edit a bounty.
--  Every screen works with mouse and gamepad.
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local WHITE = UI.WHITE
local R = {}
BT.Roleplay = R

local PARCH = { 0.87, 0.78, 0.58 }
local PARCH_DARK = { 0.60, 0.46, 0.28 }
local INK = { 0.20, 0.11, 0.05 }
local INK_RED = { 0.58, 0.07, 0.04 }
local WOOD = { 0.07, 0.05, 0.05, 1 }        -- (the board's frame: near black, as Blacktide's)
local RACE_SHEET = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Races"
local MORPHEUS = "Fonts\\MORPHEUS.TTF"

local COLS, ROWS = 4, 2
local PER_PAGE = COLS * ROWS
local FILTERS = { "active", "closed", "all" }

local panel, hub, board, detail, voy
local shell, area, rivalsHost                -- the Bounty Board's sections (sidebar + the chosen one)
local sideBtns, SECTIONS = {}, nil
local campBar, campBtns, BAR_H = nil, {}, 34     -- the Campfire's sections, along the top
local sideFocus = false                      -- (controller: the Bounty Board's sidebar has it)
local section = "board"                      -- "board", or a Rivals page: "guilds", "hunters", "unpaid", "audit"
local boardList, listPreview, gridWood, listWood, boardInfo, listModeBtn, gridModeBtn
local refreshListPreview
local view = "hub"
-- Built on first use. Campfire owns the controller context and Back button.
local embedHosts = {}

-- ---------------------------------------------------------------------------
--  Drawing helpers
-- ---------------------------------------------------------------------------
-- The guild website's wooden board is bundled locally (no runtime download).
-- Repeat square tiles at a constant size; crop only the partial edge tiles.
-- Explicit tiles work on clients without texture-wrap APIs.
local function makeWood(parent, top)
  local wood = UI.Box(parent, WOOD, { 0.35, 0.20, 0.10, 1 })
  wood:SetPoint("TOPLEFT", 0, top)
  wood:SetPoint("BOTTOMRIGHT", 0, 28)
  local tileSize, tiles = 320, {}
  local function size(_, w, h)
    w, h = w - 2, h - 2
    if w <= 0 or h <= 0 then return end
    local n = 0
    for y=0, math.ceil(h/tileSize)-1 do
      for x=0, math.ceil(w/tileSize)-1 do
        n=n+1
        local t=tiles[n]
        if not t then
          t=wood:CreateTexture(nil,"BACKGROUND",nil,1)
          t:SetTexture("Interface\\AddOns\\Blacktide\\Media\\bountyBoardDark")
          tiles[n]=t
        end
        local tw,th=math.min(tileSize,w-x*tileSize),math.min(tileSize,h-y*tileSize)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT",1+x*tileSize,-1-y*tileSize)
        t:SetSize(tw,th)
        t:SetTexCoord(0,tw/tileSize,0,th/tileSize)
        t:Show()
      end
    end
    for i=n+1,#tiles do tiles[i]:Hide() end
  end
  wood:SetScript("OnSizeChanged", size)
  size(wood, wood:GetWidth(), wood:GetHeight())
  return wood
end

local function font(fs, path, size, flags)
  if not fs:SetFont(path, size, flags or "") then fs:SetFont(STANDARD_TEXT_FONT, size, flags or "") end
end

local function ink(fs, red)
  local c = red and INK_RED or INK
  fs:SetTextColor(c[1], c[2], c[3])
  fs:SetShadowColor(0, 0, 0, 0)
end

local function text(parent, size, path, red, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  font(fs, path or STANDARD_TEXT_FONT, size)
  ink(fs, red)
  fs:SetJustifyH(justify or "CENTER")
  fs:SetWordWrap(true)
  return fs
end

-- A wanted poster: torn, burnt parchment (Media/scrollPaper) held by a steel pin
-- at the top centre (Media/scrollPin). Same look as the guild website's scrolls.
local PAPER = "Interface\\AddOns\\Blacktide\\Media\\scrollPaper"
local PIN = "Interface\\AddOns\\Blacktide\\Media\\scrollPin"

local function makeScroll(parent, big)
  local f = CreateFrame("Frame", nil, parent)
  local paper = f:CreateTexture(nil, "BACKGROUND")
  paper:SetTexture(PAPER)
  paper:SetPoint("TOPLEFT", f, "TOPLEFT", -6, 6)         -- the burnt edge hangs a little outside
  paper:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 6, -6)
  f.paper = paper
  local pin = f:CreateTexture(nil, "OVERLAY", nil, 7)
  pin:SetTexture(PIN)
  local size = (big and big > 10) and 28 or 18
  pin:SetSize(size, size)
  pin:SetPoint("CENTER", f, "TOP", 0, 2)
  f.pin = pin
  return f
end

-- Open warrant: fixed parchment and crimson bookmark, never guild-tinted.
-- Nine slices keep the roller ends and bookmark intact as the sheet widens.
local WARRANT = "Interface\\AddOns\\Blacktide\\Media\\bountyOpenScroll"
local function makeWarrant(parent)
  local f = CreateFrame("Frame", nil, parent)
  local u, v = {0, .075, .88, 1}, {0, .13, .86, 1}
  local left, right, top, bottom = 28, 44, 36, 46
  f.warrantSlices = {}
  for row = 1, 3 do
    for col = 1, 3 do
      local t = f:CreateTexture(nil, "BACKGROUND")
      t:SetTexture(WARRANT)
      t:SetTexCoord(u[col], u[col+1], v[row], v[row+1])
      -- Each region has two opposite anchors; adjacent edges meet exactly.
      local x1 = col == 1 and 0 or left
      local x2 = col == 3 and 0 or -right
      local y1 = row == 1 and 0 or -top
      local y2 = row == 3 and 0 or bottom
      local a = col == 3 and "TOPRIGHT" or "TOPLEFT"
      local b = col == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT"
      if row == 3 then a = col == 3 and "BOTTOMRIGHT" or "BOTTOMLEFT"; y1 = bottom end
      if row == 1 then b = col == 1 and "TOPLEFT" or "TOPRIGHT"; y2 = -top end
      if col == 3 then x1 = -right end
      if col == 1 then x2 = left end
      t:SetPoint("TOPLEFT", f, a, x1, y1)
      t:SetPoint("BOTTOMRIGHT", f, b, x2, y2)
      f.warrantSlices[#f.warrantSlices+1] = t
    end
  end
  return f
end

-- Race / gender of a bounty: from the saved likeness, else from the form.
local RACE_FILE = {}
for file, id in pairs(BT.Bounty.RACE_ID) do RACE_FILE[id] = file end

local function raceOf(b)
  local race = b.race
  if (not race or race == "") and b.look then race = RACE_FILE[b.look.race] end
  local sex = (b.look and b.look.sex and b.look.sex > 0) and b.look.sex or b.sex
  return race, sex
end

-- modern race portrait atlas ("raceicon128-orc-male"), when the client has it
local function setRaceAtlas(tex, race, sex)
  if not race or race == "" or not tex.SetAtlas then return false end
  local name = BT.RaceAtlas(race, sex)                -- (Core.lua: Skyborne too)
  if not name then return false end
  tex:SetTexCoord(0, 1, 0, 1)
  tex:SetAtlas(name)
  return true
end

-- Rebuild the 3D model from the saved likeness (race, gender, gear).
-- Needs a client whose models accept a custom race; false otherwise.
local function renderLook(model, look)
  if not look or (look.race or 0) == 0 or not model.SetCustomRace then return false end
  local ok = pcall(function()
    model:ClearModel()
    model:SetUnit("player")
    model:SetCustomRace(look.race, (look.sex == 3) and 1 or 0)
    if model.Undress then model:Undress() end
    for id in (look.items or ""):gmatch("%d+:(%d+)") do
      model:TryOn("item:" .. id)
    end
  end)
  return ok
end

-- Portrait for a bounty: live face if the player is near, else race / class icon.
local function setPortrait(tex, b)
  local unit = BT.Bounty.FindUnit(b.target)
  if unit and SetPortraitTexture then
    tex:SetTexCoord(0, 1, 0, 1)
    if pcall(SetPortraitTexture, tex, unit) then return unit end
  end
  local race, sex = raceOf(b)
  if setRaceAtlas(tex, race, sex) then return nil end
  local key = (race and race ~= "") and (race:upper() .. "_" .. ((sex == 3) and "FEMALE" or "MALE"))
  local tc = key and RACE_ICON_TCOORDS and RACE_ICON_TCOORDS[key]
  if tc then
    tex:SetTexture(RACE_SHEET)
    tex:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
    return nil
  end
  if b.class and BT.SetClassIcon(tex, b.class) then return nil end
  tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
  tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  return nil
end

local function bountyLevel(b)
  local n = BT.Bounty.DisplayLevel and BT.Bounty.DisplayLevel(b) or tonumber(b.level)
  return n and n > 0 and n or nil
end

local function levelColor(level)
  if not level then return 0.9, 0.9, 0.9 end
  local own = BT.U and UnitLevel and BT.U(UnitLevel, "player")
  if type(own) == "number" and level == own then return 1, 1, 1 end
  local difficulty = GetQuestDifficultyColor or GetCreatureDifficultyColor
  if difficulty then
    local ok, c = pcall(difficulty, level)
    if ok and type(c) == "table" and type(c.r) == "number" and type(c.g) == "number" and type(c.b) == "number" then
      return c.r, c.g, c.b
    end
  end
  if type(own) == "number" and own > 0 then
    if level >= own + 5 then return 1, 0.12, 0.12 end
    if level >= own + 3 then return 1, 0.5, 0.25 end
    if level >= own - 2 then return 1, 0.82, 0 end
    if level >= own - 5 then return 0.25, 0.75, 0.25 end
    return 0.65, 0.65, 0.65
  end
  return 0.9, 0.9, 0.9
end
local function showLevel(fs, b)
  local n = bountyLevel(b)
  fs:SetText(n and tostring(n) or "?")
  fs:SetTextColor(levelColor(n))
end

local function whoLine(b, omitLevel)
  local parts = {}
  local n = not omitLevel and bountyLevel(b)
  if n then
    local r,g,bl=levelColor(n)
    parts[#parts + 1] = string.format("|cff%02x%02x%02x", math.floor(r*255+.5), math.floor(g*255+.5), math.floor(bl*255+.5)) .. BT.Lf("level_n", n) .. "|r"
  end
  if b.race and b.race ~= "" then parts[#parts + 1] = BT.Bounty.RaceName(b.race, b.sex) end
  if b.class and b.class ~= "" then parts[#parts + 1] = BT.Bounty.ClassName(b.class) end
  if b.full and b.full ~= "" and b.full ~= b.target then table.insert(parts, 1, "(" .. b.target .. ")") end
  if #parts == 0 then return L.unknown end
  return table.concat(parts, " ")
end

local function guildLine(b)
  if not b.guild or b.guild == "" then return L.bounty_no_guild end
  local g = "<" .. b.guild .. ">"
  if b.rank and b.rank ~= "" then g = g .. "  " .. UI.RankLabel(b.rank,nil,b.guild) end
  return g
end

local function stampText(b)
  local st = BT.Bounty.State(b)
  if st == "slain" then return L.stamp_slain, true end
  if st == "expired" then return L.stamp_expired, false end
  return nil
end

-- Controller zones: on the board, the scrolls or the top bar (Back / Filter /
-- Post); on a bounty, the bounty itself or the buttons under it.
local barBtns, barIdx, boardZone = {}, 1, "cards"
local detailBtns, detailIdx, detailZone = {}, 1, "bounty"

local function shownOnly(list)
  local out = {}
  for _, b in ipairs(list) do if b:IsShown() then out[#out + 1] = b end end
  return out
end

local function isListMode() return BT.db.bountyBoardView ~= "grid" end

local function updateZones()
  for i, b in ipairs(barBtns) do b:SetFocused(view == "board" and boardZone == "bar" and i == barIdx) end
  local shown = shownOnly(detailBtns)
  if detailIdx > #shown then detailIdx = math.max(1, #shown) end
  for _, b in ipairs(detailBtns) do b:SetFocused(false) end
  if view == "detail" and detailZone == "buttons" and shown[detailIdx] then shown[detailIdx]:SetFocused(true) end
  local inShell = view == "board" or view == "rivals"
  if not inShell then sideFocus = false end
  for _, sb in ipairs(sideBtns) do sb:SetFocused(sideFocus and sb.section == section) end
  if rivalsHost and rivalsHost.SetPadActive then rivalsHost.SetPadActive(not sideFocus) end
  if panel then
    if sideFocus and inShell then panel.hintKey = "hint_side"
    elseif view == "board" and boardZone == "bar" then panel.hintKey = "hint_board_bar"
    elseif view == "board" then panel.hintKey = "hint_board"
    elseif view == "rivals" then panel.hintKey = "hint_rivals"
    elseif view == "detail" and detailZone == "buttons" then panel.hintKey = "hint_bounty_buttons" end
    if BT.Main then BT.Main.UpdateHint() end
  end
end

local function setView(v)
  view = v
  boardZone, detailZone = "cards", "bounty"
  hub:SetShown(v == "hub")
  board:SetShown(v == "board")
  detail:SetShown(v == "detail")
  voy:SetShown(v == "voyages")
  if shell then shell:SetShown(v == "board" or v == "detail" or v == "rivals") end
  if campBar then
    campBar:SetShown(v ~= "hub")
    local at = (v == "voyages" or embedHosts[v]) and v or "bounty"
    for _, cb in ipairs(campBtns) do cb:SetActive(cb.key == at) end
  end
  if rivalsHost then rivalsHost:SetShown(v == "rivals") end
  for key, host in pairs(embedHosts) do host:SetShown(v == key) end
  local embedded = embedHosts[v]
  panel.hintFn = embedded and embedded.hintFn
  if embedded then embedded.refresh() end
  if v ~= "rivals" then section = "board" end
  for _, sb in ipairs(sideBtns) do sb:SetActive(sb.section == section) end
  panel.titleKey = (embedded and embedded.titleKey) or (v == "hub") and "tab_roleplay" or (v == "voyages" and "voy_title" or "bounty_board")
  panel.hintKey = (v == "hub") and "hint_roleplay"
    or (v == "voyages" and "hint_voyages" or (v == "board" and "hint_board" or (v == "rivals" and "hint_rivals" or "hint_bounty")))
  if BT.Main then
    BT.Main.UpdateTitle()
    BT.Main.UpdateHint()
  end
  if v == "hub" then R.RefreshHub() end
  if v == "board" then R.RefreshBoard() end
  if v == "detail" then R.RefreshDetail() end
  if v == "voyages" then BT.Voyages.Refresh() end
  updateZones()
end

-- ============================================================================
--  Hub
-- ============================================================================
local hubList

local CAMPFIRE_ICON = "Interface\\AddOns\\Blacktide\\Media\\campfire\\"

local function hubCard(key, art, title, desc, sub, dim)
  local icon = CAMPFIRE_ICON .. art
  return { key = key, icon = icon, iconFill = icon .. "Fill", title = title,
           desc = desc, sub = sub, dim = dim }
end

local function hubItems()
  local n = #BT.Bounty.List("active")
  local bountyOn = BT.Bounty.Enabled()
  local voyOff = BT.db and BT.db.voyagesOn == false
  local voyOn = not voyOff and BT.Voyages.On()
  local items={
    hubCard(bountyOn and "bounty" or "off", "bountyBoard", L.bounty_board,
      L.campfire_bounty_desc, bountyOn and BT.Lf("bounty_hub_sub", n) or L.module_off, not bountyOn),
    hubCard(voyOn and "voyages" or (voyOff and "off" or "voyages_soon"), "musters", L.voy_title,
      L.campfire_musters_desc, voyOn and BT.Lf("voy_hub_sub", BT.Voyages.UpcomingCount())
        or (voyOff and L.module_off or L.voy_soon), not voyOn),
    -- Names and totals published by officers; visible to every member.
    hubCard("donors", "topDonors", L.bank_board_card, L.bank_board_card_sub, ""),
  }
  if BT.RaidProgress and BT.ExperimentalVisible("spoils") then
    local latest=BT.RaidProgress.Firsts()[1]
    items[3].title=L.rp_board
    items[3].desc=L.bank_board_card.." · "..L.rp_firsts
    items[3].sub=latest and latest.name or ""
    items[3].hasFirsts=latest~=nil
  end
  if BT.LoreUI and BT.ExperimentalVisible("deeds") then
    items[#items+1]=hubCard("deeds","companyChronicles",L.lore_title,L.lore_card,"")
  end
  -- (Truco is hidden for now: the Game Pit is the guild's table games)
  items[#items+1]=hubCard("games","gamePit",L.tr_games,L.gp_card,L.gp_card_sub)
  items[#items].beta=true                                   -- (the Game Pit is in beta)
  return items
end

-- A private notebook. This data never enters the roster, RP lookup or Company transport.
local notebook
function R.Personal()
  local guid=UnitGUID("player")
  if not guid or not BT.db then return end
  if not notebook then
    local w=UI.Window(ADDON.."PersonalJournal",930,620,"camp_journal")
    notebook=w
    local function heading(key,y)
      local t=UI.Text(w.content,BT.Font("GameFontHighlight"),key)
      t:SetPoint("TOPLEFT",12,y);t:SetWidth(854);t:SetJustifyH("LEFT")
    end
    heading("camp_private",-6)
    heading("camp_identity",-48)
    local identity=UI.EditBox(w.content,840,30)
    identity:SetPoint("TOPLEFT",12,-75);identity:SetMaxLetters(140)
    heading("camp_goal",-120)
    local goal=UI.EditBox(w.content,840,30)
    goal:SetPoint("TOPLEFT",12,-147);goal:SetMaxLetters(140)
    heading("camp_memory",-194)
    local entry,scroll=UI.ScrollEditBox(w.content,840,170)
    scroll:SetPoint("TOPLEFT",12,-222);entry:SetMaxLetters(1200)
    local stamp=UI.Text(w.content,BT.Font("GameFontHighlight"))
    stamp:SetPoint("TOP",0,-405)
    local record,index,owner,staged
    local function leave()
      identity:ClearFocus();goal:ClearFocus();entry:ClearFocus()
    end
    local function loadPage(n)
      index=n
      local leaf=staged[n] or record.pages[n]
      entry:SetText(leaf and leaf.text or "")
      scroll:SetVerticalScroll(0)
      stamp:SetText((leaf and leaf.day or L.camp_new).."    "..BT.Lf("lore_page",n,#record.pages+1))
    end
    local function move(delta)
      leave()
      local leaf=record.pages[index]
      staged[index]={day=leaf and leaf.day or date("%Y-%m-%d"),text=entry:GetText()}
      loadPage(math.max(1,math.min(#record.pages+1,index+delta)))
    end
    local function save()
      if not owner or owner~=UnitGUID("player") then return end
      move(0)
      local pages={}
      for i=1,#record.pages+1 do
        local p=staged[i] or record.pages[i]
        if p and p.text:find("%S") then pages[#pages+1]=p end
      end
      if #pages>100 then BT.Print(L.camp_full);return end
      BT.db.personalJournal=BT.db.personalJournal or {}
      BT.db.personalJournal[owner]={identity=identity:GetText(),goal=goal:GetText(),pages=pages}
      w:Hide()
    end
    local prev=UI.Button(w.content,175,28,"deed_prev",function()move(-1)end)
    prev:SetPoint("TOPLEFT",12,-446)
    local commit=UI.Button(w.content,200,28,"rk_save",save)
    commit:SetPoint("TOP",0,-446)
    local following=UI.Button(w.content,175,28,"deed_next",function()move(1)end)
    following:SetPoint("TOPRIGHT",-20,-446)
    w.ctx.onAction=function(a)
      if a=="BACK" then w:Hide()
      elseif a=="PREV" then move(-1)
      elseif a=="NEXT" then move(1)
      elseif a=="ACCEPT" then save()
      elseif a=="ALT" then identity:SetFocus()
      elseif a=="ALT2" then goal:SetFocus()
      elseif a=="MENU" then entry:SetFocus() end
    end
    w.hintFn=function()return L.camp_keys end
    w.openBook=function(id)
      owner=id
      record=BT.db.personalJournal and BT.db.personalJournal[id] or {pages={}}
      staged={}
      identity:SetText(record.identity or "");goal:SetText(record.goal or "")
      loadPage(math.max(1,#record.pages))
      w:Show()
      if BT.Main and BT.Main.PlaceCampBook then BT.Main.PlaceCampBook(w) end
    end
    w:HookScript("OnHide",function()
      leave()
      if not UI.InFight() then owner=nil;record=nil;staged=nil end
    end)
  end
  if not notebook:IsShown() then notebook.openBook(guid) end
  return notebook
end

function R.OpenJournal()
  if BT.Journal then BT.LoreUI.Open("journal") else R.Personal() end
end

local function buildHub()
  hub = CreateFrame("Frame", nil, panel)
  hub:SetAllPoints()

  local crest = hub:CreateTexture(nil, "ARTWORK")
  crest:SetSize(110, 110)
  crest:SetPoint("TOP", 0, -6)
  crest:SetTexture(BT.GuildEmblem(BT.GuildName()))
  crest:SetAlpha(0.35)

  local personal=UI.Button(hub,200,28,"camp_journal",function() R.OpenJournal() end)
  personal:SetPoint("TOPRIGHT",-12,-24)
  if BT.Tidecoin and BT.Tidecoin.Attach then BT.Tidecoin.Attach(hub,personal) end
  if BT.NativeRP then
    local profile=UI.Button(hub,200,28,"native_edit",BT.NativeRP.Open)
    profile:SetPoint("TOPLEFT",12,-24)
    profile:SetPadKey("PAD4")
    personal:SetPadKey("PAD3")
  end
  local blurb = UI.Text(hub, BT.Font("GameFontHighlight"), "roleplay_blurb")
  blurb:SetPoint("TOP", crest, "BOTTOM", 0, -6)
  blurb:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  -- Implemented Campfire tools share War Council's floating art and live
  -- guild tint. Deeds reuses the approved chronicle artwork.
  hubList = UI.Grid(hub, { cols = 5, cardW = 136, cardH = 218, gap = 10,
    max = 5, artOverhang = 30, iconSize = 96, layeredArt = true })
  hubList.frame:SetPoint("TOP", 0, -184)
  -- Keep the four public cards centred when the officer card is hidden.
  local setData=hubList.SetData
  function hubList:SetData(items,keep)
    self.frame:ClearAllPoints()
    self.frame:SetPoint("TOP", #items==4 and 73 or 0, -184)
    setData(self,items,keep)
  end
  hubList.onActivate = function(it)
    if it.key == "bounty" then setView("board")
    elseif it.key == "voyages" and BT.Voyages.On() then setView("voyages")
    elseif it.key == "donors" then BT.Bank.OpenBoard(it.hasFirsts)
    elseif it.key == "games" then BT.GamePit.OpenWindow()
    elseif it.key=="deeds" and BT.LoreUI and BT.ExperimentalVisible("deeds") then BT.LoreUI.Open() end
  end
end

-- ============================================================================
--  Board (grid of WANTED scrolls)
-- ============================================================================
local cards = {}
local boardData, boardSel, filterIdx = {}, 1, 1
local filterBtns, countText, huntersText, pageText, importBtn = {}, nil, nil, nil
local searchText = ""                          -- the board's search box (lower case)
local function chooseMode(mode)
  BT.db.bountyBoardView = mode
  if mode == "list" and boardList then
    boardList.sel = boardSel
    boardList:EnsureVisible()
  end
  R.RefreshBoard()
end

local function boardPage() return math.floor((boardSel - 1) / PER_PAGE) end

local function renderCard(card, b)
  card.bounty = b
  if not b then card:Hide() return end
  card:Show()
  local live = setPortrait(card.portrait, b)
  card.live:SetShown(live ~= nil)
  card.name:SetText(BT.ClassHex(b.class) .. BT.Bounty.Display(b) .. "|r")
  card.who:SetText(whoLine(b))
  card.guild:SetText(guildLine(b))
  local total = (BT.BountyPay and not b.gk) and BT.BountyPay.Total(b) or (b.reward or 0)
  card.reward:SetText((b.payer == BT.Bounty.DECIDE and total == 0) and L.reward_tbd or BT.Bounty.Money(total))
  local stamp, red = stampText(b)
  if stamp then
    card.stamp:SetText(stamp)
    card.stamp:SetTextColor(red and 0.75 or 0.35, red and 0.08 or 0.32, red and 0.05 or 0.30, 0.9)
    card.stamp:Show()
    card.portrait:SetDesaturated(true)
    card.sub:SetText(BT.Bounty.State(b) == "slain" and BT.Lf("slain_by", b.slainBy or "?") or "")
  else
    card.stamp:Hide()
    card.portrait:SetDesaturated(false)
    card.sub:SetText((b.gk and ("|cffb89a62" .. (b.gkPaid and L.gk_paid_card or L.gk_card) .. "|r  ") or "") .. ((b.expires or 0) > 0 and BT.Lf("until_date", BT.Bounty.Date(b.expires)) or L.until_slain))
  end
end

function R.RefreshBoard()
  if not board or not board:IsVisible() then return end
  local imported=BT.GrudgeLink and BT.GrudgeLink.Imported and BT.GrudgeLink.Imported()
  if importBtn then
    importBtn:SetActive(imported or false)
    importBtn:SetLabel(imported and L.gk_stop or L.gk_import)
  end
  local previous = boardData[boardSel]
  boardData = BT.Bounty.List(FILTERS[filterIdx])
  -- guildmates' Grudgekeeper kill orders, read only (GrudgeLink.lua)
  if FILTERS[filterIdx] ~= "closed" and BT.GrudgeLink and BT.GrudgeLink.BoardItems then
    for _, x in ipairs(BT.GrudgeLink.BoardItems()) do boardData[#boardData + 1] = x end
  end
  -- the search box: a part of the target's name, guild or poster
  if searchText ~= "" then
    local kept = {}
    for _, b in ipairs(boardData) do
      local hay = ((BT.Bounty.Display(b) or "") .. " " .. (b.target or "") .. " " .. (b.guild or "") .. " " .. (b.by or "") .. (b.gk and " Grudgekeeper" or "")):lower()
      if hay:find(searchText, 1, true) then kept[#kept + 1] = b end
    end
    boardData = kept
  end
  if previous then
    for i, b in ipairs(boardData) do if b.id == previous.id then boardSel = i; break end end
  end
  if boardSel > #boardData then boardSel = #boardData end
  if boardSel < 1 then boardSel = 1 end
  local first = boardPage() * PER_PAGE
  for i, card in ipairs(cards) do
    local ok, err = pcall(renderCard, card, boardData[first + i])
    if not ok then card:Hide(); BT.Err("bounty card", err) end
    local focus = boardZone == "cards" and first + i == boardSel and boardData[first + i] ~= nil
    card:SetFocused(focus)
    if focus and not card.wasFocus then R.SwayCard(card) end
    card.wasFocus = focus
  end
  local listMode = isListMode()
  gridWood:SetShown(not listMode)
  listWood:SetShown(listMode)
  boardInfo:SetShown(not listMode)
  boardList.frame:SetShown(listMode)
  listPreview.frame:SetShown(listMode)
  listModeBtn:SetActive(listMode)
  gridModeBtn:SetActive(not listMode)
  if listMode then
    boardList.sel = boardSel
    boardList.showSel = boardZone == "cards"
    boardList:SetData(boardData, true)
    if boardList.sel ~= boardSel then boardList.sel = boardSel end
    refreshListPreview(boardData[boardSel])
  end
  for i, fb in ipairs(filterBtns) do fb:SetActive(i == filterIdx) end
  countText:SetText(BT.Lf("bounty_count", #boardData))
  local pages = math.max(1, math.ceil(#boardData / PER_PAGE))
  pageText:SetText(not listMode and pages > 1 and BT.Lf("page_n", boardPage() + 1, pages) or "")
  board.empty:SetShown(#boardData == 0)
  local h = BT.Bounty.Hunters()
  if #h > 0 then
    local parts = {}
    for i = 1, math.min(3, #h) do parts[#parts + 1] = h[i].name .. " (" .. h[i].n .. ")" end
    huntersText:SetText(L.top_hunters .. " " .. table.concat(parts, ", "))
  else
    huntersText:SetText("")
  end
end

local function moveSel(d)
  if #boardData == 0 then return end
  boardSel = math.max(1, math.min(#boardData, boardSel + d))
  R.RefreshBoard()
end

local function setFilter(i)
  filterIdx = i
  boardData = {}
  boardSel = 1
  if boardList then boardList.offset = 0 end
  R.RefreshBoard()
end
local function cycleFilter() setFilter(filterIdx % #FILTERS + 1) end

local function openSelected()
  if boardData[boardSel] then setView("detail") end
end

-- A short swing of the poster around its pin (left / right only), on mouse-over or
-- when the controller moves the selection onto it. The paper rotates around the pin;
-- the text and portrait can't rotate, so each slides sideways by (distance from the
-- pin x sine of the angle): at a few degrees that looks like the whole poster swinging.
local SWAY = { { 2.6, 0.09 }, { -4.4, 0.11 }, { 1.8, 0.09 } }   -- { degrees (a step), seconds }

local function swayParts(card)
  return { card.title, card.portrait, card.pframe, card.live, card.name, card.who, card.guild, card.reward, card.sub, card.stamp }
end

-- the pin swing is switched off for now (set to true to bring it back)
local SWAY_ENABLED = false

function R.SwayCard(card)
  if not SWAY_ENABLED or card.swayOff or not card:IsVisible() then return end
  local ok = pcall(function()
    if not card.swayRot then
      local g = card.scroll.paper:CreateAnimationGroup()
      for i, st in ipairs(SWAY) do
        local a = g:CreateAnimation("Rotation")
        a:SetDegrees(st[1])
        a:SetDuration(st[2])
        a:SetOrder(i)
        a:SetSmoothing("IN_OUT")
        a:SetOrigin("TOP", 0, -4)          -- the pin: 4px under the paper's top edge
      end
      card.swayRot = g
      card.swayParts = {}
    end
    if card.swayRot:IsPlaying() then return end
    if #card.swayParts == 0 then
      local top = card.scroll:GetTop()
      if not top then return end
      local pinY = top + 2
      for _, r in ipairs(swayParts(card)) do
        local _, cy = r:GetCenter()
        if cy then
          local d = pinY - cy
          local g = r:CreateAnimationGroup()
          local prev, cum = 0, 0
          for i, st in ipairs(SWAY) do
            cum = cum + st[1]
            local t = g:CreateAnimation("Translation")
            t:SetOffset(d * (math.sin(math.rad(cum)) - math.sin(math.rad(prev))), 0)
            t:SetDuration(st[2])
            t:SetOrder(i)
            t:SetSmoothing("IN_OUT")
            prev = cum
          end
          card.swayParts[#card.swayParts + 1] = g
        end
      end
    end
    card.swayRot:Play()
    for _, g in ipairs(card.swayParts) do g:Play() end
  end)
  if not ok then card.swayOff = true end    -- this client can't animate it: stay still
end

local function buildCard(parent, i)
  local card = CreateFrame("Button", nil, parent)
  card:SetSize(166, 158)
  local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
  card:SetPoint("TOPLEFT", 13 + col * 178, -6 - row * 166)
  card.scroll = makeScroll(card, 10)
  card.scroll:SetAllPoints()
  card.scroll:EnableMouse(false)
  local s = card.scroll

  card.title = text(s, 18, MORPHEUS, true)
  card.title:SetPoint("TOP", 0, -5)
  card.title:SetText(L.wanted)

  card.portrait = s:CreateTexture(nil, "ARTWORK")
  card.portrait:SetSize(44, 44)
  card.portrait:SetPoint("TOP", 0, -25)
  local frame = s:CreateTexture(nil, "ARTWORK", nil, -1)
  frame:SetPoint("TOPLEFT", card.portrait, -2, 2)
  frame:SetPoint("BOTTOMRIGHT", card.portrait, 2, -2)
  frame:SetColorTexture(INK[1], INK[2], INK[3], 0.8)
  card.pframe = frame
  card.live = text(s, 9, nil, true)
  card.live:SetPoint("TOP", card.portrait, "BOTTOM", 0, -1)
  card.live:SetText(L.live)

  card.name = text(s, 14, MORPHEUS)
  font(card.name, MORPHEUS, 14, "OUTLINE")
  card.name:SetShadowColor(0, 0, 0, 1)
  card.name:SetShadowOffset(1, -1)
  card.name:SetPoint("TOP", 0, -80)
  card.name:SetWidth(156)
  card.name:SetWordWrap(false)
  card.who = text(s, 10)
  card.who:SetPoint("TOP", card.name, "BOTTOM", 0, -2)
  card.who:SetWidth(156)
  card.who:SetWordWrap(false)
  card.guild = text(s, 10)
  card.guild:SetPoint("TOP", card.who, "BOTTOM", 0, -1)
  card.guild:SetWidth(156)
  card.guild:SetWordWrap(false)
  card.reward = text(s, 11)
  card.reward:SetPoint("TOP", card.guild, "BOTTOM", 0, -3)
  card.sub = text(s, 9, nil, true)
  card.sub:SetPoint("BOTTOM", 0, 6)
  card.sub:SetWidth(156)
  card.sub:SetWordWrap(false)

  card.stamp = text(s, 26, MORPHEUS, true)
  card.stamp:SetPoint("CENTER", card.portrait, "CENTER", 0, -8)
  card.stamp:SetDrawLayer("OVERLAY", 7)

  local hl = s:CreateTexture(nil, "OVERLAY", nil, 6)
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.10)
  hl:Hide()
  card:SetScript("OnEnter", function() hl:Show(); R.SwayCard(card) end)
  card:SetScript("OnLeave", function() hl:Hide() end)
  UI.AddFocus(card, 4)
  card:SetScript("OnClick", function(self)
    if not self.bounty then return end
    boardSel = boardPage() * PER_PAGE + i
    setView("detail")
  end)
  return card
end

local function buildBoard()
  board = CreateFrame("Frame", nil, panel)
  board:SetAllPoints()
  board:Hide()

  -- (Back: the window's own button, bottom right)
  -- Laid out like Grudgekeeper's ledger, in the guild website's buttons:
  -- the filters, the search and the views on top, the sections at the foot.
  local prev
  for i, f in ipairs(FILTERS) do
    local fb = UI.Button(board, 82, 24, "filter_" .. f, function() setFilter(i) end)
    if prev then fb:SetPoint("LEFT", prev, "RIGHT", 4, 0) else fb:SetPoint("TOPLEFT", 0, 0) end
    filterBtns[i], prev = fb, fb
  end
  local search = UI.EditBox(board, 128, 22)
  search:SetPoint("LEFT", prev, "RIGHT", 8, 0)
  UI.Placeholder(search, "bounty_search_ph", function()
    local items={}
    for i,k in ipairs(FILTERS) do
      items[i]={text=L["filter_"..k],onClick=function() setFilter(i) end}
    end
    return items
  end)
  search:SetScript("OnTextChanged", function(s)
    searchText = BT.Trim((s:GetText() or ""):lower())
    boardSel = 1
    if boardList then boardList.offset = 0 end
    R.RefreshBoard()
  end)
  search:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
  board.search = search
  -- Grudgekeeper may close or edit an order while the board is visible.
  local elapsed=0
  board:SetScript("OnUpdate",function(_,dt)
    elapsed=elapsed+dt
    if elapsed<5 then return end
    elapsed=0
    if BT.GrudgeLink and BT.GrudgeLink.Imported and BT.GrudgeLink.Imported() then R.RefreshBoard() end
  end)
  listModeBtn = UI.Button(board, 60, 24, "bounty_view_list", function() chooseMode("list") end)
  listModeBtn:SetPoint("LEFT", search, "RIGHT", 8, 0)
  gridModeBtn = UI.Button(board, 60, 24, "bounty_view_grid", function() chooseMode("grid") end)
  gridModeBtn:SetPoint("LEFT", listModeBtn, "RIGHT", 4, 0)
  local post = UI.Button(board, 150, 24, "bounty_post", function() R.OpenForm() end)
  post:SetPoint("TOPRIGHT", 0, 0)
  countText = UI.Text(board, BT.Font("GameFontHighlightSmall"))
  countText:SetPoint("BOTTOMRIGHT", -112, 8)                 -- (left of Back)
  countText:SetJustifyH("RIGHT")
  countText:SetWordWrap(false)
  countText:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  importBtn=UI.Button(board,210,24,"gk_import",function()
    local G=BT.GrudgeLink
    if not G then return end
    local function toggle()
      if G.ToggleImport() then
        searchText=""
        search:SetText("")
        setFilter(1)
      else
        R.RefreshBoard()
      end
    end
    UI.Menu("Grudgekeeper",{
      {text=G.Imported() and L.gk_import_hide or L.gk_import_show,onClick=toggle},
      {text=BT.Lf("gk_adopt_item",#G.MineToAdopt()),onClick=G.AskAdopt},
      {text=L.gk_wanted_item,onClick=G.ShowWanted},
      {text=L.cancel},
    })
  end)
  importBtn:SetPoint("BOTTOMLEFT",0,1)
  barBtns = { filterBtns[1], filterBtns[2], filterBtns[3], listModeBtn, gridModeBtn, post, importBtn }
  for _, b in ipairs(barBtns) do UI.AddFocus(b, 2) end
  pageText = UI.Text(board, BT.Font("GameFontHighlightSmall"))
  pageText:SetPoint("RIGHT", post, "LEFT", -10, 0)
  pageText:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  -- how bounties work (above the board)
  local info = UI.Box(board, { 0.10, 0.06, 0.03, 0.85 }, { 0.55, 0.40, 0.20, 1 })
  boardInfo = info
  info:SetPoint("TOPLEFT", 0, -30)
  info:SetPoint("TOPRIGHT", 0, -30)
  info:SetHeight(78)
  local infoText = UI.Text(info, BT.Font("GameFontHighlightSmall"), "bounty_how")
  infoText:SetPoint("TOPLEFT", 10, -6)
  infoText:SetPoint("BOTTOMRIGHT", -10, 6)
  infoText:SetJustifyH("LEFT")
  infoText:SetJustifyV("MIDDLE")
  infoText:SetTextColor(PARCH[1], PARCH[2], PARCH[3])

  -- Separate backgrounds because the grid's instructions take up extra height.
  local wood = makeWood(board, -112)
  gridWood = wood
  listWood = makeWood(board, -31)
  listWood:SetFrameLevel(board:GetFrameLevel())
  listWood:Hide()
  wood:EnableMouseWheel(true)
  wood:SetScript("OnMouseWheel", function(_, d) moveSel(-d * PER_PAGE) end)

  for i = 1, PER_PAGE do cards[i] = buildCard(wood, i) end

  board.empty = UI.Text(wood, BT.Font("GameFontNormalLarge"), "bounty_empty")
  board.empty:SetPoint("CENTER")
  board.empty:SetTextColor(PARCH[1], PARCH[2], PARCH[3])
  board.empty:SetShadowColor(0, 0, 0, 1)
  board.empty:SetShadowOffset(1, -1)

  huntersText = UI.Text(board, BT.Font("GameFontHighlightSmall"))
  huntersText:SetPoint("BOTTOMLEFT", 216, 8)
  huntersText:SetPoint("RIGHT", countText, "LEFT", -8, 0)
  huntersText:SetJustifyH("LEFT")
  huntersText:SetWordWrap(false)
  huntersText:SetTextColor(C.accent[1], C.accent[2], C.accent[3])

  -- The rolled scroll is an opaque painted frame with a transparent portrait
  -- aperture. Its level medallion sits ABOVE the dynamic portrait, so no
  -- rectangular race icon can cover the parchment, wrap or medallion.
  boardList = UI.VList(board, {
    rows = 5, rowH = 83, width = 340,
    cols = {},
    buildRow = function(r)
      local paper = r:CreateTexture(nil, "ARTWORK", nil, 1)
      paper:SetPoint("TOPLEFT", 0, -2)
      paper:SetSize(328, 79)
      paper:SetTexture("Interface\\AddOns\\Blacktide\\Media\\bountyRolledScroll")
      r.paper = paper
      r.icon:SetSize(46, 46)
      r.icon:ClearAllPoints()
      r.icon:SetPoint("TOPLEFT", 28, -11)
      local function field(x, y, w, size, align, path, outline)
        local fs = r:CreateFontString(nil, "OVERLAY")
        fs:SetPoint("TOPLEFT", x, -y)
        fs:SetWidth(w)
        fs:SetJustifyH(align or "LEFT")
        fs:SetWordWrap(false)
        font(fs, path or STANDARD_TEXT_FONT, size, outline and "OUTLINE" or "")
        if outline then fs:SetShadowColor(0, 0, 0, 1); fs:SetShadowOffset(1, -1)
        else ink(fs, false) end
        return fs
      end
      r.target = field(103, 11, 147, 13, "LEFT", nil, true)
      r.guild = field(103, 26, 147, 11)
      r.seen = field(103, 41, 150, 10)
      r.ago = field(254, 41, 66, 10, "RIGHT")
      r.reward = field(251, 13, 69, 12, "RIGHT", nil, true)
      -- The physical badge is small, but its text box must not be:
      -- WoW adds an ellipsis when two glyphs + outline exceed its width.
      -- Anchor the wider box by its center, independently of the glyph size.
      r.level = field(52, 44, 34, 10, "CENTER", nil, true)
      r.level:ClearAllPoints()
      r.level:SetPoint("CENTER", r, "TOPLEFT", 69, -51)
      r.poster = field(123, 65, 195, 11, "RIGHT", nil, true)
      r.poster:SetTextColor(1, 0.91, 0.78)
      r.reward:SetTextColor(1, 0.82, 0.24)
      r.selTex:SetDrawLayer("OVERLAY", 2)
      r.selTex:SetColorTexture(0, 0, 0, 0)
      -- Keep the gamepad cursor, without drawing a yellow rectangle on paper.
      UI.AddFocus(r, 0):SetBackdropBorderColor(0, 0, 0, 0)
    end,
  })
  boardList.frame:SetPoint("TOPLEFT", 0, -36)
  local function fits(fs, value, width)
    fs:SetText(value)
    local measured = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()
    if type(measured) ~= "number" and fs.GetStringWidth then measured = fs:GetStringWidth() end
    return type(measured) ~= "number" or measured <= width
  end
  boardList.render = function(row, b)
    setPortrait(row.icon, b)
    row.icon:SetDesaturated(not BT.Bounty.IsActive(b))
    row.icon:Show()
    local display = BT.Bounty.Display(b)
    local class = BT.ClassHex(b.class)
    if not fits(row.target, class .. display .. "|r", 147) then
      row.target:SetText(class .. (b.target or display) .. "|r")
    end
    row.guild:SetText(b.guild and b.guild ~= "" and ("<" .. b.guild .. ">") or L.bounty_no_guild)
    local st = stampText(b)
    local seen = b.seen and b.seen ~= "" and b.seen or L.detail_seen_never
    local ago = b.seen and b.seen ~= "" and BT.Bounty.Ago(b.seenAt) or nil
    row.seen:SetText((b.gkPaid and L.gk_paid_card) or st or (b.gk and L.gk_card) or seen)
    row.ago:SetText(not st and not b.gk and ago or "")
    local total = BT.BountyPay and not b.gk and BT.BountyPay.Total(b) or (b.reward or 0)
    local reward = b.payer == BT.Bounty.DECIDE and total == 0 and L.reward_tbd or BT.Bounty.Money(total)
    font(row.reward, STANDARD_TEXT_FONT, 12, "OUTLINE")
    if not fits(row.reward, reward, 69) then font(row.reward, STANDARD_TEXT_FONT, 9, "OUTLINE") end
    font(row.level, STANDARD_TEXT_FONT, 10, "OUTLINE")
    showLevel(row.level, b)
    -- Measure actual glyphs, not a guessed character count. Keep the number
    -- centered in the medallion; the wider label prevents engine truncation.
    local size=10
    while size>7 and not fits(row.level, row.level:GetText(), 16) do
      size=size-1
      font(row.level, STANDARD_TEXT_FONT, size, "OUTLINE")
    end
    row.paper:SetAlpha(row.dataIndex == boardSel and 1 or 0.85)
    local poster = BT.FullName(b.by) or "?"
    -- Only show an origin we actually know; do not infer a guild from a
    -- character's name or the target's guild.
    local guild = b.from or (b.by and BT.roster and BT.roster[b.by] and BT.GuildName())
    if not guild and b.by and BT.Network and BT.Network.SeenGuildOf then guild = BT.Network.SeenGuildOf(b.by) end
    if not guild or not fits(row.poster, poster .. " • " .. guild, 195) then row.poster:SetText(poster) end
    row:SetFocused(boardZone == "cards" and row.dataIndex == boardSel)
  end
  local function selectBounty(b, i)
    boardSel = i
    boardZone = "cards"
    if not b.gk then BT.Bounty.MarkRead(b.id) end
    boardList:Refresh()
    refreshListPreview(b)
    updateZones()
  end
  boardList.onClick = function(b, i, btn)
    selectBounty(b, i)
    if btn == "RightButton" then openSelected() end
  end
  boardList.onSelect = selectBounty
  boardList.onActivate = function() openSelected() end

  local preview = makeWarrant(board)
  preview:SetPoint("TOPLEFT", 358, -40)
  preview:SetPoint("BOTTOMRIGHT", -6, 63)
  listPreview = { frame = preview }
  local title = text(preview, 20, MORPHEUS, true, "LEFT")
  title:SetPoint("TOPLEFT", 96, -37)
  title:SetPoint("RIGHT", preview, "RIGHT", -65, 0)
  title:SetText(L.wanted)
  local portrait = preview:CreateTexture(nil, "ARTWORK")
  portrait:SetSize(62, 62)
  portrait:SetPoint("TOPLEFT", 25, -40)
  local name = text(preview, 16, nil, false, "LEFT")
  name:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
  name:SetPoint("RIGHT", preview, "RIGHT", -65, 0)
  name:SetWordWrap(true)
  local levelLabel=text(preview,10,nil,false)
  levelLabel:SetPoint("TOPRIGHT",-24,-40); levelLabel:SetText(L.form_level)
  local level=text(preview,22)
  font(level, STANDARD_TEXT_FONT, 22, "OUTLINE")
  level:SetPoint("TOP",levelLabel,"BOTTOM",0,-2)
  local who = text(preview, 12, nil, false, "LEFT")
  who:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -5)
  who:SetPoint("RIGHT", preview, "RIGHT", -65, 0)
  -- Grudgekeeper's row of four: the bounty, how often we killed them, how
  -- often they killed one of us (Rivals), and when they were last seen
  local stats, statKeys = {}, { "bounty_stat_bounty", "bounty_stat_kills", "bounty_stat_deaths", "bounty_stat_seen" }
  local statsBar = CreateFrame("Frame", nil, preview)
  statsBar:SetHeight(36)
  for i, key in ipairs(statKeys) do
    local v = text(statsBar, 15, nil, i == 3, "CENTER")
    font(v, STANDARD_TEXT_FONT, 15, "")
    local lab = text(statsBar, 9, nil, false, "CENTER")
    lab:SetText(L[key])
    v:SetWordWrap(false); lab:SetWordWrap(false)
    stats[i] = { v = v, lab = lab }
  end
  statsBar:SetScript("OnSizeChanged", function(_, w)
    local col = (w or 0) / #stats
    for i, st in ipairs(stats) do
      st.v:ClearAllPoints(); st.v:SetPoint("TOP", statsBar, "TOPLEFT", col * (i - 0.5), 0); st.v:SetWidth(col - 4)
      st.lab:ClearAllPoints(); st.lab:SetPoint("TOP", st.v, "BOTTOM", 0, -2); st.lab:SetWidth(col - 4)
    end
  end)
  local sc = CreateFrame("ScrollFrame", nil, preview)
  sc:SetPoint("TOPLEFT", 25, -119)
  sc:SetPoint("BOTTOMRIGHT", -33, 48)
  local body = CreateFrame("Frame", nil, sc)
  body:SetSize(310, 1)
  sc:SetScrollChild(body)
  if sc.SetClipsChildren then sc:SetClipsChildren(true) end
  local rewardLine = text(body, 14, nil, true, "LEFT")
  rewardLine:SetPoint("TOPLEFT")
  rewardLine:SetPoint("RIGHT", body, "RIGHT", -2, 0)
  local desc = text(body, 12, nil, false, "LEFT")
  desc:SetPoint("TOPLEFT", rewardLine, "BOTTOMLEFT", 0, -8)
  desc:SetPoint("RIGHT", body, "RIGHT", -2, 0)
  desc:SetJustifyV("TOP")
  local posted=text(body,11,nil,false,"LEFT")
  posted:SetPoint("TOPLEFT",desc,"BOTTOMLEFT",0,-10)
  posted:SetPoint("RIGHT",body,"RIGHT",-2,0)
  local function resizeBody()
    body:SetHeight(math.max(1, rewardLine:GetStringHeight() + desc:GetStringHeight() + posted:GetStringHeight() + 29))
  end
  sc:SetScript("OnSizeChanged", function(_, w)
    if w > 0 then body:SetWidth(w); resizeBody() end
  end)
  local function scroll(delta)
    sc:SetVerticalScroll(math.max(0, math.min(sc:GetVerticalScrollRange(), sc:GetVerticalScroll() + delta * 24)))
  end
  sc:EnableMouseWheel(true)
  sc:SetScript("OnMouseWheel", function(_, d) scroll(-d) end)
  UI.RegisterScroller(sc, scroll, function() return listModeBtn:IsShown() and sc:GetVerticalScrollRange() > 0 end)
  local open = UI.Button(preview, 156, 24, "bounty_open_scroll", openSelected)
  open:SetPoint("TOPLEFT", preview, "BOTTOMLEFT", 19, -3)
  local gold = UI.Button(preview, 114, 24, "pay_button", function()
    local b = boardData[boardSel]
    if b and R.MoneyMenu then R.MoneyMenu(b) end
  end)
  gold:SetPoint("TOPRIGHT", preview, "BOTTOMRIGHT", -18, -3)
  -- Gold remains accessible from the full scroll for the gamepad as well.
  local empty = text(preview, 13)
  empty:SetPoint("CENTER")
  empty:SetText(L.bounty_empty)
  local previousId
  refreshListPreview = function(b)
    portrait:SetShown(b ~= nil); name:SetShown(b ~= nil); who:SetShown(b ~= nil)
    title:SetShown(b~=nil);levelLabel:SetShown(b~=nil);level:SetShown(b~=nil);statsBar:SetShown(b~=nil)
    sc:SetShown(b ~= nil); open:SetShown(b ~= nil); empty:SetShown(b == nil)
    gold:SetShown(b ~= nil and BT.BountyPay ~= nil and not b.gk and not b.from)
    if not b then previousId = nil; return end
    setPortrait(portrait, b)
    portrait:SetDesaturated(not BT.Bounty.IsActive(b))
    name:SetText(BT.Bounty.Display(b))
    showLevel(level, b)
    who:SetText(whoLine(b,true) .. "\n" .. guildLine(b))
    -- Let long names and guilds wrap without colliding with the reward.
    local top = math.max(119, 49 + title:GetStringHeight() + name:GetStringHeight() + who:GetStringHeight())
    statsBar:ClearAllPoints()
    statsBar:SetPoint("TOPLEFT", 25, -top)
    statsBar:SetPoint("RIGHT", preview, "RIGHT", -33, 0)
    local score = type(BT.Rivals) == "table" and BT.Rivals.PlayerScore and BT.Rivals.PlayerScore(b.target) or { weKilled = 0, killedUs = 0 }
    local pot = BT.BountyPay and not b.gk and BT.BountyPay.Total(b) or (b.reward or 0)
    stats[1].v:SetText(b.payer == BT.Bounty.DECIDE and pot == 0 and "-" or BT.Bounty.Money(pot))
    stats[2].v:SetText(tostring(score.weKilled or 0))
    stats[3].v:SetText(tostring(score.killedUs or 0))
    stats[4].v:SetText(b.seenAt and b.seenAt > 0 and BT.Bounty.Ago(b.seenAt) or "-")
    sc:ClearAllPoints()
    sc:SetPoint("TOPLEFT", 25, -(top + 42))
    sc:SetPoint("BOTTOMRIGHT", -33, 48)
    local total = BT.BountyPay and not b.gk and BT.BountyPay.Total(b) or (b.reward or 0)
    local reward = b.gkLocal and (L.gk_card.." · "..BT.Bounty.Money(total))
      or (b.payer == BT.Bounty.DECIDE and total == 0 and L.reward_tbd or BT.Lf("detail_reward", BT.Bounty.Money(total), BT.Bounty.PayerText(b)))
    local seen = b.seen and b.seen ~= "" and BT.Lf("detail_seen", b.seen, BT.Bounty.Ago(b.seenAt), b.seenBy or "?") or L.detail_seen_never
    local status = stampText(b)
    if b.gk then status = b.gkLocal and L.gk_local_detail or L.gk_detail
    elseif BT.Bounty.State(b) == "slain" then
      status = BT.Lf("detail_slain", b.slainBy or "?", BT.Bounty.Date(b.slainAt), b.slainZone or "") .. "\n" .. BT.Bounty.ClaimLabel(b)
    elseif b.claim then status = BT.Lf("detail_claim_pending", b.claim.by, b.claim.guild or "?") end
    rewardLine:SetText(reward)
    desc:SetText(L.wanted_for .. "\n" .. (b.reason or "") .. "\n\n" ..
      ((b.expires or 0) > 0 and BT.Lf("detail_until", BT.Bounty.Date(b.expires)) or (L.detail_active .. " " .. L.until_slain)) .. "\n" .. seen .. "\n" .. (status or ""))
    posted:SetText(BT.Lf("detail_posted", BT.FullName(b.by), BT.Bounty.Date(b.posted)))
    resizeBody()
    if previousId ~= b.id then sc:SetVerticalScroll(0); previousId = b.id else scroll(0) end
  end
end

-- ============================================================================
--  Detail (one big scroll)
-- ============================================================================
local D = {}

local function current() return boardData[boardSel] end

function R.RefreshDetail()
  if not detail or not detail:IsVisible() then return end
  local b = current()
  if not b then setView("board") return end
  if not b.gk then BT.Bounty.MarkRead(b.id) end

  local unit = BT.Bounty.FindUnit(b.target)
  if unit then
    D.model:Show()
    D.model:ClearModel()
    pcall(D.model.SetUnit, D.model, unit)
    D.portrait:Hide()
    D.modelNote:SetText(L.model_live)
  else
    -- not around: rebuild them from the saved likeness, else race portrait
    D.model:Show()
    if renderLook(D.model, b.look) then
      D.portrait:Hide()
      D.modelNote:SetText(BT.Lf("model_offline", BT.Bounty.Date(b.look.t), b.look.by or "?"))
    else
      D.model:Hide()
      D.portrait:Show()
      setPortrait(D.portrait, b)
      D.modelNote:SetText(b.look and BT.Lf("model_look_portrait", BT.Bounty.Date(b.look.t), b.look.by or "?") or L.model_none)
    end
  end

  D.name:SetText(BT.Bounty.Display(b))
  showLevel(D.level, b)
  D.who:SetText(whoLine(b,true))
  D.guild:SetText(guildLine(b))
  D.reason:SetText(b.reason or "")
  D.reward:SetText(b.gkLocal and (L.gk_card.." · "..BT.Bounty.Money(b.reward))
    or (b.payer == BT.Bounty.DECIDE and L.reward_tbd or BT.Lf("detail_reward", BT.Bounty.Money(b.reward), BT.Bounty.PayerText(b))))
  local Pay = BT.BountyPay
  if Pay and not b.gk then
    local pot, n = Pay.Pot(b)
    if pot > 0 then
      D.reward:SetText(D.reward:GetText() .. "  |cffe3d8c4" .. BT.Lf("pot_line", BT.Bounty.Money(pot), n, BT.Bounty.Money(Pay.Total(b))) .. "|r")
    end
  end
  D.posted:SetText(BT.Lf("detail_posted", BT.FullName(b.by), BT.Bounty.Date(b.posted)) .. (b.from and (" - " .. BT.Network.ColoredGuild(b.from)) or ""))
  D.active:SetText((b.expires or 0) > 0 and BT.Lf("detail_until", BT.Bounty.Date(b.expires)) or (L.detail_active .. " " .. L.until_slain))
  if b.seen and b.seen ~= "" then
    D.seen:SetText(BT.Lf("detail_seen", b.seen, BT.Bounty.Ago(b.seenAt), b.seenBy or "?"))
  else
    D.seen:SetText(L.detail_seen_never)
  end
  local st = BT.Bounty.State(b)
  local stamp, red = stampText(b)
  if stamp then
    D.stamp:SetText(stamp)
    D.stamp:SetTextColor(red and 0.75 or 0.35, red and 0.08 or 0.32, red and 0.05 or 0.30, 0.85)
    D.stamp:Show()
  else
    D.stamp:Hide()
  end
  if st == "slain" then
    D.status:SetText(BT.Lf("detail_slain", b.slainBy or "?", BT.Bounty.Date(b.slainAt), b.slainZone or "") .. "\n" ..
      BT.Bounty.ClaimLabel(b))
  else
    D.status:SetText(b.claim and BT.Lf("detail_claim_pending", b.claim.by, b.claim.guild or "?") or "")
  end

  local manage = BT.Bounty.CanManage(b) and not b.gk      -- (a Grudgekeeper order: read only)
  if b.gk then D.status:SetText(b.gkLocal and L.gk_local_detail or L.gk_detail) end
  -- Voluntary offers are separate from enforceable debts.
  if Pay and not b.gk then
    local debts = Pay.Debts(b,true)
    if #debts > 0 then
      local parts = {}
      for _, d in ipairs(debts) do
        local col = d.state=="offer" and "ddd6cc" or (d.state == "received" or d.state == "forgiven") and "66dd66" or (d.state == "paid" and "ffd100" or "ff7766")
        parts[#parts + 1] = "|cff" .. col .. d.payer .. " " .. BT.Bounty.Money(d.amount) .. " (" .. L["pay_state_" .. d.state] .. ")|r"
      end
      D.status:SetText((D.status:GetText() or "") .. "\n" .. BT.Lf(b.verified and "pay_owed_to" or "pay_offer_to", debts[1].to) .. " " .. table.concat(parts, ", "))
    end
  end
  D.resizeHeader()
  D.resizeBody()
  if D.previousId ~= b.id then
    D.dataScroller:SetVerticalScroll(0)
    D.previousId = b.id
  else
    D.scrollBy(0)
  end
  D.money:SetShown(Pay ~= nil and not b.gk and not b.from)
  local open = (st == "active")
  D.edit:SetShown(manage and open)
  D.remove:SetShown(manage)
  D.remove:ClearAllPoints()
  if manage and open then D.remove:SetPoint("LEFT", D.edit, "RIGHT", 8, 0)
  else D.remove:SetPoint("BOTTOMLEFT", 0, 6) end
  -- a kill I may confirm (never my own): the only way it becomes verified
  D.confirm:SetShown(not b.gk and st == "slain" and BT.Bounty.CanConfirmKill(b))
  D.confirm:ClearAllPoints()
  if manage then D.confirm:SetPoint("LEFT", D.remove, "RIGHT", 8, 0)
  else D.confirm:SetPoint("BOTTOMLEFT", 0, 6) end
  D.slainBox:SetShown(manage and open)
  D.slainBtn:SetShown(manage and open)
  D.slainLbl:SetShown(manage and open)
  D.scroll:ClearAllPoints()
  D.scroll:SetPoint("TOPLEFT", 14, -12)
  D.scroll:SetPoint("BOTTOMRIGHT", -14, manage and open and 76 or 44)
  if manage and open and not D.slainBox:HasFocus() and D.slainBox.forId ~= b.id then
    D.slainBox.forId = b.id
    D.slainBox:SetText(BT.me or "")
  end
end

local function markSlain(killer)
  local b = current()
  if b and BT.Bounty.MarkSlain(b.id, killer) then R.RefreshDetail() end
end

local function removeCurrent()
  local b = current()
  if not b then return end
  UI.Menu(BT.Lf("bounty_remove_q", b.target), {
    { text = L.yes, onClick = function()
        BT.Bounty.Remove(b.id)
        setView("board")
      end },
    { text = L.no },
  })
end

-- "Confirm the kill by X": asked once more, as in the scroll's own menu
local function confirmKill()
  local b = current()
  if not b or b.gk or not BT.Bounty.CanConfirmKill(b) then return end
  UI.Menu(b.target, {
    { text = BT.Lf("bounty_confirm_kill", b.slainBy or "?"), onClick = function() BT.Bounty.ConfirmKill(b.id); R.RefreshDetail() end },
    { text = L.back },
  })
end

local function whisperTo(name)
  if not name or name == "" then return end
  if ChatFrame_SendTell then ChatFrame_SendTell(name) elseif ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. name .. " ") end
end

local function detailMenu()
  local b = current()
  if not b then return end
  local items = {}
  local manage, open = BT.Bounty.CanManage(b) and not b.gk, BT.Bounty.IsActive(b)   -- (Grudgekeeper: read only)
  if manage and open then
    items[#items + 1] = { text = L.bounty_edit, onClick = function() R.OpenForm(b.id) end }
    items[#items + 1] = { text = L.bounty_slain_me, onClick = function() markSlain(BT.me) end }
    items[#items + 1] = { text = BT.Lf("bounty_slain_name", D.slainBox:GetText() or ""), onClick = function() markSlain(D.slainBox:GetText()) end }
  end
  if manage and b.claim then
    -- a kill reported from outside the guild waits for the poster or an officer
    items[#items + 1] = { text = BT.Lf("bounty_claim_confirm", b.claim.by), onClick = function() BT.Bounty.ConfirmClaim(b.id); R.RefreshDetail() end }
    items[#items + 1] = { text = L.bounty_claim_reject, onClick = function() BT.Bounty.RejectClaim(b.id); R.RefreshDetail() end }
  end
  -- (who may confirm: Bounty.lua's B.CanConfirmKill - never the hunter)
  if not b.gk and BT.Bounty.State(b) == "slain" and BT.Bounty.CanConfirmKill(b) then
    items[#items + 1] = { text = BT.Lf("bounty_confirm_kill", b.slainBy or "?"), onClick = function() BT.Bounty.ConfirmKill(b.id); R.RefreshDetail() end }
  end
  if manage and BT.Bounty.State(b) == "slain" then
    items[#items + 1] = { text = L.bounty_reopen, onClick = function() BT.Bounty.Reopen(b.id); R.RefreshDetail() end }
  end
  if manage then items[#items + 1] = { text = L.bounty_remove, onClick = removeCurrent } end
  if b.by and b.by ~= BT.me then
    items[#items + 1] = { text = BT.Lf("bounty_whisper", b.by), onClick = function() whisperTo(b.by) end }
  end
  items[#items + 1] = { text = L.back }
  UI.Menu(b.target, items)
end

local function line(parent, size, path, red, anchor, dy, w)
  local fs = text(parent, size, path, red, "LEFT")
  fs:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, dy)
  fs:SetWidth(w or 430)
  return fs
end

local function buildDetail()
  detail = CreateFrame("Frame", nil, panel)
  detail:SetAllPoints()
  detail:Hide()

  local s = makeWarrant(detail)
  s:SetPoint("TOPLEFT", 14, -12)
  s:SetPoint("BOTTOMRIGHT", -14, 44)
  D.scroll = s

  local mbox = CreateFrame("Frame", nil, s, "BackdropTemplate")
  mbox:SetSize(94, 94)
  mbox:SetPoint("TOPLEFT", 34, -43)
  mbox:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
  mbox:SetBackdropColor(0.10, 0.07, 0.04, 0.85)
  mbox:SetBackdropBorderColor(INK[1], INK[2], INK[3], 1)
  local wanted = text(s, 27, MORPHEUS, true, "LEFT")
  wanted:SetPoint("TOPLEFT", mbox, "TOPRIGHT", 15, 0)
  wanted:SetPoint("RIGHT",s,"RIGHT",-100,0)
  wanted:SetText(L.wanted)
  D.name=text(s,23,nil,false,"LEFT")
  D.name:SetPoint("TOPLEFT",wanted,"BOTTOMLEFT",0,-4)
  D.name:SetPoint("RIGHT",s,"RIGHT",-100,0)
  D.who=text(s,13,nil,false,"LEFT")
  D.who:SetPoint("TOPLEFT",D.name,"BOTTOMLEFT",0,-3)
  D.who:SetPoint("RIGHT",s,"RIGHT",-100,0)
  D.guild=text(s,13,nil,false,"LEFT")
  D.guild:SetPoint("TOPLEFT",D.who,"BOTTOMLEFT",0,-2)
  D.guild:SetPoint("RIGHT",s,"RIGHT",-100,0)
  local levelLabel=text(s,11)
  levelLabel:SetPoint("TOPRIGHT",-43,-46)
  levelLabel:SetText(L.form_level)
  D.level=text(s,30)
  font(D.level, STANDARD_TEXT_FONT, 30, "OUTLINE")
  D.level:SetPoint("TOP",levelLabel,"BOTTOM",0,-3)

  -- Live likeness remains available, in the compact portrait header.
  D.model = CreateFrame("DressUpModel", nil, mbox)
  D.model:SetPoint("TOPLEFT", 3, -3)
  D.model:SetPoint("BOTTOMRIGHT", -3, 3)
  D.model:EnableMouse(true)
  D.model:SetScript("OnMouseDown", function(m) m.dragX = GetCursorPosition() end)
  D.model:SetScript("OnMouseUp", function(m) m.dragX = nil end)
  D.model:SetScript("OnUpdate", function(m)
    if not m.dragX then return end
    local x = GetCursorPosition()
    m.facing = (m.facing or 0) + (x - m.dragX) * 0.02
    m.dragX = x
    pcall(m.SetFacing, m, m.facing)
  end)
  D.portrait = mbox:CreateTexture(nil, "ARTWORK")
  D.portrait:SetSize(86, 86)
  D.portrait:SetPoint("CENTER")

  D.stamp = text(s, 19, MORPHEUS, true)
  D.stamp:SetPoint("CENTER", mbox, "CENTER", 0, 0)
  D.stamp:SetDrawLayer("OVERLAY", 7)

  -- Text scrolls independently of the artwork, portrait and action bar.
  local sc = CreateFrame("ScrollFrame", nil, s)
  sc:SetPoint("TOPLEFT", 38, -153)
  sc:SetPoint("BOTTOMRIGHT", -45, 49)
  function D.resizeHeader()
    sc:ClearAllPoints()
    sc:SetPoint("TOPLEFT",38,-math.max(153,58+wanted:GetStringHeight()+D.name:GetStringHeight()+D.who:GetStringHeight()+D.guild:GetStringHeight()))
    sc:SetPoint("BOTTOMRIGHT",-45,49)
  end
  local body = CreateFrame("Frame", nil, sc)
  body:SetSize(400, 1)
  sc:SetScrollChild(body)
  if sc.SetClipsChildren then sc:SetClipsChildren(true) end
  D.dataScroller = sc
  local anchor = body:CreateTexture(nil, "ARTWORK")
  anchor:SetSize(1, 1)
  anchor:SetPoint("TOPLEFT")
  D.reward = line(body, 16, nil, true, anchor, 0)
  local forLbl = line(body, 14, MORPHEUS, true, D.reward, -8)
  forLbl:SetText(L.wanted_for)
  D.reason = line(body, 14, nil, false, forLbl, -3)
  D.active = line(body, 12, nil, false, D.reason, -10)
  D.seen = line(body, 12, nil, false, D.active, -3)
  D.status = line(body, 13, nil, true, D.seen, -8)
  D.posted = line(body, 12, nil, false, D.status, -10)
  D.modelNote = line(body, 10, nil, false, D.posted, -3)
  local fields = {D.reward, forLbl, D.reason, D.active, D.seen, D.status, D.posted,D.modelNote}
  function D.resizeBody()
    local h = 62 -- line spacing and breathing room
    for _, fs in ipairs(fields) do h = h + fs:GetStringHeight() end
    body:SetHeight(h)
  end
  local function setBodyWidth(w)
    if w <= 0 then return end
    body:SetWidth(w)
    for _, fs in ipairs(fields) do fs:SetWidth(math.max(1, w - 2)) end
    D.resizeBody()
  end
  setBodyWidth(400)
  sc:SetScript("OnSizeChanged", function(_, w) setBodyWidth(w) end)
  function D.scrollBy(delta)
    sc:SetVerticalScroll(math.max(0, math.min(sc:GetVerticalScrollRange(), sc:GetVerticalScroll() + delta * 24)))
  end
  sc:EnableMouseWheel(true)
  sc:SetScript("OnMouseWheel", function(_, d) D.scrollBy(-d) end)
  UI.RegisterScroller(sc, D.scrollBy, function() return sc:GetVerticalScrollRange() > 0 end)

  -- buttons under the scroll
  -- (Back: the window's own button, bottom right; these go left to right)
  D.edit = UI.Button(detail, 90, 26, "bounty_edit", function() local b = current(); if b then R.OpenForm(b.id) end end)
  D.edit:SetPoint("BOTTOMLEFT", 0, 6)
  D.remove = UI.Button(detail, 90, 26, "bounty_remove", removeCurrent)
  D.remove:SetPoint("LEFT", D.edit, "RIGHT", 8, 0)
  D.confirm = UI.Button(detail, 200, 26, "bounty_confirm_btn", confirmKill)
  D.confirm:SetPoint("LEFT", D.remove, "RIGHT", 8, 0)
  D.slainLbl = UI.Text(detail, BT.Font("GameFontNormal"), "slain_by_lbl")
  D.slainLbl:SetPoint("BOTTOMLEFT", 0, 40)
  D.slainBox = UI.EditBox(detail, 140, 26)
  D.slainBox:SetPoint("LEFT", D.slainLbl, "RIGHT", 6, 0)
  D.slainBox:SetMaxLetters(40)
  D.slainBtn = UI.Button(detail, 120, 26, "bounty_mark_slain", function() markSlain(D.slainBox:GetText()) end)
  D.slainBtn:SetPoint("LEFT", D.slainBox, "RIGHT", 6, 0)
  D.slainLbl:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  -- money matters: add to the bounty, I paid, it came, settle (BountyPay.lua)
  D.money = UI.Button(detail, 150, 26, "pay_button", function()
    local b = current()
    if b and R.MoneyMenu then R.MoneyMenu(b) end
  end)
  D.money:SetPoint("BOTTOMRIGHT", -108, 6)
  detailBtns = { D.edit, D.remove, D.confirm, D.slainBox, D.slainBtn, D.money }
  for _, b in ipairs(detailBtns) do UI.AddFocus(b, 2) end
end

-- the model shows up as soon as the wanted player is targeted / moused over
local function liveRefresh()
  if view == "detail" then R.RefreshDetail() elseif view == "board" then R.RefreshBoard() end
end
BT.On("PLAYER_TARGET_CHANGED", function() if panel and panel:IsVisible() then liveRefresh() end end)
BT.On("PLAYER_LEVEL_UP", function() if panel and panel:IsVisible() then liveRefresh() end end)
BT.On("NAME_PLATE_UNIT_ADDED", function() if panel and panel:IsVisible() and view ~= "hub" then liveRefresh() end end)

-- ============================================================================
--  Panel
-- ============================================================================
-- ============================================================================
--  The Bounty Board's sections, as War Council and Spoils of War: a sidebar on
--  the left (Bounties, Rivals, Slayers, Unpaid; Audit for officers), the chosen
--  section on the right, scaled to its room (the board is laid out at 740
--  wide, the Rivals pages at 724).
-- ============================================================================
local SIDE_W = 150
local function fit(f, w)
  if not (f and area) then return end
  local aw, ah = area:GetWidth() or 0, area:GetHeight() or 0
  if aw <= 0 or ah <= 0 then return end
  local sc = math.min(1, aw / w)
  f:SetScale(sc)
  f:SetSize(w, ah / sc)
end
local function fitAll()
  fit(board, 740); fit(detail, 740); fit(rivalsHost, 724)
end

local function ensureRivals()
  if rivalsHost or not (type(BT.Rivals) == "table" and BT.Rivals.Embed) then return rivalsHost end
  rivalsHost = BT.Rivals.Embed(area)
  rivalsHost:ClearAllPoints()
  rivalsHost:SetPoint("TOPLEFT")
  rivalsHost.onExit = function() setView("board") end
  rivalsHost.onEdge = function() sideFocus = true; updateZones() end
  fitAll()
  return rivalsHost
end

local function goSection(id)
  if id == "board" then section = "board"; setView("board") return end
  if not ensureRivals() then return end
  section = id
  setView("rivals")
  BT.Rivals.Show(id ~= "guilds" and id or nil)
  for _, sb in ipairs(sideBtns) do sb:SetActive(sb.section == section) end
end
local function sectionStep(dir)
  local list = {}
  for _, sb in ipairs(sideBtns) do if sb:IsShown() then list[#list + 1] = sb.section end end
  local at = 1
  for i, id in ipairs(list) do if id == section then at = i end end
  local to = math.max(1, math.min(#list, at + dir))   -- (no going round: the ends stop, as LB / RB)
  if to ~= at then goSection(list[to]) end
end

local function buildShell()
  shell = CreateFrame("Frame", nil, panel)
  shell:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -BAR_H)
  shell:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT")
  shell:Hide()
  local side = CreateFrame("Frame", nil, shell)
  side:SetPoint("TOPLEFT")
  side:SetPoint("BOTTOMLEFT")
  side:SetWidth(SIDE_W)
  area = CreateFrame("Frame", nil, shell)
  area:SetPoint("TOPLEFT", SIDE_W + 10, 0)
  area:SetPoint("BOTTOMRIGHT")
  for _, f in ipairs({ board, detail }) do
    f:SetParent(area)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT")
  end
  area:SetScript("OnSizeChanged", fitAll)
  SECTIONS = {
    { id = "board",   key = "bounty_section" },
    { id = "guilds",  key = "rivals_button" },
    { id = "news",    key = "rivals_news" },
    { id = "grudges", key = "rivals_grudges" },
    { id = "hunters", key = "hunters_button" },
    { id = "you",     key = "rivals_you" },
    { id = "unpaid",  key = "unpaid_button" },
    { id = "audit",   key = "rivals_audit", officer = true },
  }
  for i, d in ipairs(SECTIONS) do
    local sb = UI.Button(side, SIDE_W, 36, d.key, function() sideFocus = false; goSection(d.id) end)
    sb.label:SetWordWrap(true)
    sb:SetPoint("TOPLEFT", 0, -(i - 1) * 42)
    sb.section, sb.officer = d.id, d.officer
    UI.AddFocus(sb, 2)
    sideBtns[i] = sb
  end
end

-- The Campfire's own sections as a bar along the top (Grudgekeeper's tabs):
-- the hub, the Bounty Board, Voyages, the Spoils of War board, the Game Pit,
-- Deeds. The ones that open a window of their own still do.
local function openCamp(key)
  if key == "hub" then setView("hub")
  elseif key == "bounty" then if BT.Bounty.Enabled() then goSection("board") end
  elseif key == "voyages" then if BT.Voyages.On() then setView("voyages") else BT.Print(L.voy_soon_msg) end
  elseif key == "donors" then BT.Bank.OpenBoard(BT.RaidProgress and BT.ExperimentalVisible("spoils") and BT.RaidProgress.Firsts()[1] ~= nil)
  elseif key == "games" then BT.GamePit.OpenWindow()
  elseif key == "deeds" and BT.LoreUI then setView("hub");BT.LoreUI.Open() end
end
local function buildCampBar()
  campBar = CreateFrame("Frame", nil, panel)
  campBar:SetPoint("TOPLEFT")
  campBar:SetPoint("TOPRIGHT")
  campBar:SetHeight(BAR_H - 6)
  campBar:Hide()
  local defs = {
    { "hub", "tab_roleplay" }, { "bounty", "bounty_board" }, { "voyages", "voy_title" },
    { "donors", "bank_board_card" }, { "games", "tr_games" }, { "deeds", "lore_title", true },
  }
  local prev
  for _, d in ipairs(defs) do
    local cb = UI.Button(campBar, 132, BAR_H - 6, d[2], function() openCamp(d[1]) end)
    if prev then cb:SetPoint("LEFT", prev, "RIGHT", 6, 0) else cb:SetPoint("LEFT", 0, 0) end
    cb.key, cb.experimental = d[1], d[3]
    if d[1] == "games" then UI.BetaBadge(cb, "TOPRIGHT", -2, 8, 10) end     -- (the Game Pit is in beta)
    campBtns[#campBtns + 1] = cb
    prev = cb
  end
end
local function campStep(dir)
  local keys, at = {}, 1
  local here = (view == "hub" and "hub") or ((view == "voyages" or embedHosts[view]) and view) or "bounty"
  for _, cb in ipairs(campBtns) do
    -- Keep the current position even if a section was disabled while open.
    local available = (cb.key ~= "bounty" or BT.Bounty.Enabled())
      and (cb.key ~= "voyages" or BT.Voyages.On())
      and (not cb.experimental or (BT.LoreUI and BT.ExperimentalVisible("deeds")))
    if available or cb.key == here then
      keys[#keys + 1] = cb.key
      if cb.key == here then at = #keys end
    end
  end
  local to = math.max(1, math.min(#keys, at + dir))
  if to ~= at then sideFocus = false; openCamp(keys[to]) end
end
local function refreshCampBar(width)
  if not campBar then return end
  local prev
  local deeds = BT.LoreUI and BT.ExperimentalVisible("deeds")
  local count = #campBtns - (deeds and 0 or 1)
  -- Leave extra room for the translated leaderboard title.
  local progress = BT.RaidProgress and BT.ExperimentalVisible("spoils")
  local extra = progress and 48 or 0
  local buttonW = math.floor((width - 6 * (count - 1) - extra) / count)
  for _, cb in ipairs(campBtns) do
    local show = not cb.experimental or not not deeds
    cb:SetWidth(buttonW + (cb.key == "donors" and extra or 0))
    if cb.key == "donors" then cb:SetLabel(progress and L.rp_board or L.bank_board_card) end
    cb:SetShown(show)
    if show then
      cb:ClearAllPoints()
      if prev then cb:SetPoint("LEFT", prev, "RIGHT", 6, 0) else cb:SetPoint("LEFT", 0, 0) end
      prev = cb
    end
  end
end

-- the sections that show: Audit for officers only
local function refreshSide()
  for _, sb in ipairs(sideBtns) do
    sb:SetShown(not sb.officer or BT.RealOfficerSelf() == true)
    sb:SetActive(sb.section == section)
  end
end

-- From anywhere (/bt rivals, the Rivals window's callers): the Campfire tab,
-- the Bounty Board, the Rivals section. false when it can't (no panel yet).
function R.OpenRivals(g)
  if not panel and BT.Main and BT.Main.OpenTab then BT.Main.OpenTab("roleplay") end
  if not panel or not shell then return false end
  if BT.Main and BT.Main.OpenTab and not panel:IsVisible() then BT.Main.OpenTab("roleplay") end
  if not ensureRivals() then return false end
  local pages = { hunters = true, unpaid = true, audit = true, news = true, grudges = true, you = true }
  section = pages[g] and g or "guilds"
  setView("rivals")
  BT.Rivals.Show(g)
  refreshSide()
  return true
end

local function campWidth()
  local parent = panel:GetParent()
  return parent and parent ~= UIParent and parent:GetWidth() or 740
end

-- Slash commands can arrive before the main window has been built.
function R.Section(key, titleKey)
  if not (panel and panel:IsVisible()) and BT.Main then BT.Main.OpenTab("roleplay") end
  if not (panel and panel:IsVisible()) then return end
  if not embedHosts[key] then
    local host = CreateFrame("Frame", nil, panel)
    host:SetPoint("TOPLEFT", campBar, "TOPLEFT", 0, -BAR_H)
    host:SetPoint("BOTTOMRIGHT", panel:GetParent() or panel, "BOTTOMRIGHT", 0, 30)
    host.titleKey = titleKey
    host:Hide()
    embedHosts[key] = host
  end
  return embedHosts[key], campWidth()
end

function R.ShowEmbedded(key)
  sideFocus = false
  setView(key)
end

function R.CloseEmbedded(key)
  if view == key then setView("hub") end
end

function R.Build()
  panel = CreateFrame("Frame")
  buildHub()
  buildBoard()
  buildDetail()
  buildShell()
  buildCampBar()
  voy = BT.Voyages.Build(panel)
  voy:ClearAllPoints()
  voy:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -BAR_H)
  voy:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT")

  panel.onAction = function(action)
    if action == "LTRIG" or action == "RTRIG" then campStep(action == "LTRIG" and -1 or 1) return end
    if embedHosts[view] then embedHosts[view].onAction(action) return end
    -- the sidebar has the controller: up / down the sections, right back in
    if sideFocus and (view == "board" or view == "rivals") then
      if action == "UP" or action == "DOWN" then sectionStep(action == "UP" and -1 or 1); updateZones()
      elseif action == "RIGHT" or action == "ACCEPT" then sideFocus = false; updateZones() end
      return
    end
    -- the Bounty Board's sections: PAGEUP / PAGEDOWN step through the sidebar
    if (view == "rivals" or (view == "board" and (boardZone == "bar" or isListMode()))) and (action == "PAGEUP" or action == "PAGEDOWN") then
      sectionStep(action == "PAGEUP" and -1 or 1)
      return
    end
    if view == "rivals" then
      if rivalsHost and rivalsHost.ctx.onAction then rivalsHost.ctx.onAction(action) end
      return
    end
    if view == "voyages" then
      BT.Voyages.OnAction(action)
    elseif view == "hub" then
      if action=="ALT2" and BT.NativeRP then BT.NativeRP.Open()
      elseif action=="ALT" then R.OpenJournal() else hubList:HandleAction(action) end
    elseif view == "board" and boardZone == "bar" then
      if action == "LEFT" and barIdx == 1 then sideFocus = true; updateZones()
      elseif action == "LEFT" then barIdx = math.max(1, barIdx - 1); updateZones()
      elseif action == "RIGHT" then barIdx = math.min(#barBtns, barIdx + 1); updateZones()
      elseif action == "ACCEPT" then barBtns[barIdx]:Click(); updateZones()
      elseif action == "DOWN" then boardZone = "cards"; setView("board")
      elseif action == "ALT" then R.OpenForm()
      elseif action == "ALT2" then cycleFilter() end
    elseif view == "board" and isListMode() then
      if action == "UP" and boardList.sel == 1 then
        boardZone = "bar"; R.RefreshBoard(); updateZones()
      elseif action == "ALT" then R.OpenForm()
      elseif action == "ALT2" then cycleFilter()
      elseif action == "RIGHT" then openSelected()
      elseif action == "LEFT" then sideFocus = true; updateZones()
      else boardList:HandleAction(action) end
    elseif view == "board" then
      if action == "LEFT" and (#boardData == 0 or (boardSel - 1) % COLS == 0) then sideFocus = true; updateZones()
      elseif action == "LEFT" then moveSel(-1)
      elseif action == "RIGHT" then moveSel(1)
      elseif action == "UP" and (#boardData == 0 or (boardSel - 1) % PER_PAGE < COLS) then
        boardZone = "bar"; R.RefreshBoard(); updateZones()      -- the top row: up to the bar
      elseif action == "UP" then moveSel(-COLS)
      elseif action == "DOWN" then moveSel(COLS)
      elseif action == "PAGEUP" then moveSel(-PER_PAGE)
      elseif action == "PAGEDOWN" then moveSel(PER_PAGE)
      elseif action == "ACCEPT" then openSelected()
      elseif action == "ALT" then R.OpenForm()
      elseif action == "ALT2" then cycleFilter() end
    elseif view == "detail" and detailZone == "buttons" then
      local shown = shownOnly(detailBtns)
      local b = shown[detailIdx]
      if action == "LEFT" then detailIdx = math.max(1, detailIdx - 1); updateZones()
      elseif action == "RIGHT" then detailIdx = math.min(#shown, detailIdx + 1); updateZones()
      elseif action == "ACCEPT" and b then
        if b == D.slainBox then b:SetFocus() else b:Click() end
        updateZones()
      elseif action == "UP" then detailZone = "bounty"; setView("detail") end
    elseif view == "detail" then
      if action == "LEFT" then
        if boardSel > 1 then boardSel = boardSel - 1; R.RefreshDetail() end
      elseif action == "RIGHT" then
        if boardSel < #boardData then boardSel = boardSel + 1; R.RefreshDetail() end
      elseif action == "DOWN" then
        detailZone = "buttons"; detailIdx = 1; updateZones()
      elseif action == "ACCEPT" or action == "ALT2" then detailMenu()
      elseif action == "ALT" then local b = current(); if b and b.by ~= BT.me then whisperTo(b.by) end end
    end
  end
  panel.ResetView = function() view = "hub" end
  panel.canBack = function() return view ~= "hub" end
  panel.onBack = function()
    if sideFocus then sideFocus = false; updateZones() return true end
    if view == "voyages" then setView("hub") return true end
    if embedHosts[view] then embedHosts[view].onAction("BACK") return true end
    if view == "rivals" then
      goSection("board")
      return true
    end
    if D.slainBox and D.slainBox:HasFocus() then D.slainBox:ClearFocus() return true end
    if view == "board" and boardZone == "bar" then setView("board") return true end
    if view == "detail" and detailZone == "buttons" then setView("detail") return true end
    if view == "detail" then setView("board") return true end
    if view == "board" then setView("hub") return true end
    return false
  end
  panel.OnShowTab = function()
    -- the sections use the whole window's width (the Campfire's own panel is narrower)
    local host = panel:GetParent()
    if host and host ~= UIParent and shell:GetParent() == panel then
      shell:ClearAllPoints()
      shell:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -BAR_H)
      shell:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT")
      campBar:ClearAllPoints()
      campBar:SetPoint("TOPLEFT", host, "TOPLEFT")
      campBar:SetPoint("TOPRIGHT", host, "TOPRIGHT")
    end
    refreshSide()
    refreshCampBar(campWidth())
    hubList:SetData(hubItems(), true)
    setView(view)
    fitAll()
  end
  panel.titleKey = "tab_roleplay"
  panel.hintKey = "hint_roleplay"

  BT.Voyages.OnChange(function()
    if panel:IsVisible() and view == "hub" then hubList:SetData(hubItems(), true) end
  end)
  if BT.GrudgeLink and BT.GrudgeLink.OnChange then
    BT.GrudgeLink.OnChange(function() if view=="board" then R.RefreshBoard() end end)
  end
  BT.Bounty.OnChange(function()
    if not panel:IsVisible() then return end
    if view == "hub" then hubList:SetData(hubItems(), true) else liveRefresh() end
  end)
  if BT.BountyPay then
    BT.BountyPay.OnChange(function() if panel:IsVisible() then liveRefresh() end end)
  end
  UI.OnRefresh(function()
    if panel:IsVisible() then panel.OnShowTab() end
  end)
  return panel
end

function R.OpenVoyages()
  if not BT.Voyages.On() then BT.Print(L.voy_soon_msg) return end
  if not panel and BT.Main then BT.Main.OpenTab("roleplay") end
  if not panel then return end
  view = "voyages"
  if BT.Main then BT.Main.OpenTab("roleplay") end
  setView("voyages")
end

function R.RefreshHub()
  if hubList and panel and panel:IsVisible() and view == "hub" then hubList:SetData(hubItems(), true) end
end

-- ---------------------------------------------------------------------------
--  Money matters of a bounty (BountyPay.lua)
-- ---------------------------------------------------------------------------
local potPopupFor
-- Do not reassign Blizzard's global (even to the same table). On Forever,
-- this can taint the Escape handler and its protected casting calls.
local potDialog
potDialog = {
  text = "%s", button1 = ACCEPT or "OK", button2 = CANCEL or "Cancel", hasEditBox = true, maxLetters = 6,
  timeout = 0, whileDead = true, hideOnEscape = true,
  OnAccept = function(self)
    local box = self.editBox or self.EditBox
    local gold = tonumber(box and box:GetText() or "") or 0
    local ok, err = BT.BountyPay.Back(potPopupFor, math.floor(gold) * 10000)
    if not ok then BT.Print(L[err or "pot_err_full"]) end
    R.RefreshDetail()
  end,
  EditBoxOnEnterPressed = function(self) local p = self:GetParent(); potDialog.OnAccept(p); p:Hide() end,
}

function R.MoneyMenu(b)
  local Pay = BT.BountyPay
  if not Pay or not b or b.gk or b.from then return end
  local items, me = {}, BT.Short(BT.me or "")
  if BT.Bounty.IsActive(b) then
    if Pay.CanConsent and Pay.CanConsent(b) then
      local rev, amount = b.r1, b.reward
      items[#items + 1] = { text = BT.Lf("pay_consent_accept", BT.Bounty.Money(amount)), onClick = function()
        UI.Menu(BT.Lf("pay_consent_accept", BT.Bounty.Money(amount)), {
          { text = L.pay_consent_confirm, onClick = function() Pay.Consent(b.id, rev, amount); R.RefreshDetail() end },
          { text = L.cancel },
        })
      end }
    end
    local mine = b.pot and b.pot[me] and b.pot[me].c or 0
    items[#items + 1] = { text = L.pot_add, onClick = function()
      potPopupFor = b.id
      if type(StaticPopupDialogs) == "table" and StaticPopup_Show then
        StaticPopupDialogs.BLACKTIDE_BOUNTY_POT = potDialog
        StaticPopup_Show("BLACKTIDE_BOUNTY_POT", L.pot_ask)
      end
    end }
    if mine > 0 then items[#items + 1] = { text = BT.Lf("pot_take_out", BT.Bounty.Money(mine)), onClick = function() Pay.Back(b.id, 0); R.RefreshDetail() end } end
  end
  for _, d in ipairs(Pay.Debts(b,true)) do
    if d.payer:lower() == me:lower() and (d.state == "owed" or d.state=="offer") then
      items[#items + 1] = { text = BT.Lf("pay_fill_mail", BT.Bounty.Money(d.amount), d.to), onClick = function()
        if MailFrame and MailFrame:IsShown() then Pay.FillMail(d) else BT.Print(L.pay_open_mailbox) end
      end }
      items[#items + 1] = { text = L.pay_i_paid, onClick = function() Pay.SayPaid(b.id); R.RefreshDetail() end }
    end
    if d.to:lower() == me:lower() and (d.state == "owed" or d.state=="offer" or d.state == "paid") then
      items[#items + 1] = { text = BT.Lf("pay_got", d.payer, BT.Bounty.Money(d.amount)), onClick = function() Pay.SayGot(b.id, d.payer, true); R.RefreshDetail() end }
      items[#items + 1] = { text = BT.Lf("pay_not_got", d.payer), onClick = function() Pay.SayGot(b.id, d.payer, false); R.RefreshDetail() end }
    end
    if BT.IsOfficerSelf() and (d.state == "owed" or d.state == "paid") then
      items[#items + 1] = { text = BT.Lf("pay_forgive", d.payer), onClick = function() Pay.Forgive(b.id, d.payer); R.RefreshDetail() end }
    end
  end
  if #items == 0 then BT.Print(L.pay_nothing) return end
  items[#items + 1] = { text = L.cancel }
  UI.Menu(BT.Bounty.Display(b), items)
end

-- one bounty's scroll, whatever the board's filter was (the minimap's notice)
function R.ShowBounty(id)
  R.OpenBoard()
  if not panel or not board then return end
  for i, f in ipairs(FILTERS) do if f == "all" then filterIdx = i end end
  R.RefreshBoard()
  for i, x in ipairs(boardData) do if x.id == id then boardSel = i end end
  if boardData[boardSel] and boardData[boardSel].id == id then
    if isListMode() then
      boardList.sel = boardSel; boardList:EnsureVisible(); R.RefreshBoard(); BT.Bounty.MarkRead(id)
    else setView("detail") end
  end
end

function R.OpenBoard()
  if not BT.Bounty.Enabled() then BT.Print(L.module_off) return end
  if not panel and BT.Main then BT.Main.OpenTab("roleplay") end
  if not panel then return end
  view = "board"
  if BT.Main then BT.Main.OpenTab("roleplay") end
  setView("board")
end

-- ============================================================================
--  Post / edit form (own window, every row reachable with the gamepad)
-- ============================================================================
local form, fRows, fSel = nil, {}, 1
local fState = {}
local PAYERS = { "me", "bank", "other" }

local function cycleList(list, cur, dir)
  local idx = 1
  for i, v in ipairs(list) do if v == cur then idx = i end end
  idx = idx + (dir or 1)
  if idx > #list then idx = 1 end
  if idx < 1 then idx = #list end
  return list[idx]
end

local RACE_OPTS = { "" }
for _, r in ipairs(BT.Bounty.RACES) do RACE_OPTS[#RACE_OPTS + 1] = r end
local CLASS_OPTS = { "" }
for _, c in ipairs(BT.Bounty.CLASSES) do CLASS_OPTS[#CLASS_OPTS + 1] = c end

local function durationText(d)
  if (d or 0) == 0 then return L.until_slain end
  return BT.Lf("n_days", d)
end

local function payerText(p)
  if p == "decide" then return L.payer_decide end
  if p == "bank" then return L.payer_guildbank end
  if p == "other" then return L.payer_other end
  return BT.Lf("payer_me", BT.me or "")
end

local function setFormSel(i)
  fSel = math.max(1, math.min(#fRows, i))
  for j, r in ipairs(fRows) do r.sel:SetShown(j == fSel) end
end

-- Draft text stays local: never broadcast or look up a partially typed name.
-- Escape markup so typed names cannot inject textures into the preview.
local function draftText(field)
  return (field:GetText() or ""):gsub("|", "||")
end

local function updateDraft()
  local f = form
  if not f or not f.draftName or not fState.payer then return end
  local target, full = draftText(f.name), draftText(f.full)
  local display = full ~= "" and full or target
  f.draftName:SetText(display == "" and L.unknown or BT.ClassHex(fState.class) .. display .. "|r")
  local guild = draftText(f.guild)
  local level = tonumber(f.level:GetText()) or 0
  local identity = whoLine({target=target, full=full, level=level, race=fState.race, class=fState.class, sex=fState.sex})
  f.draftWho:SetText(identity .. "\n" .. (guild ~= "" and "<" .. guild .. ">" or L.bounty_no_guild))
  local gold, silver = tonumber(f.gold:GetText()) or 0, tonumber(f.silver:GetText()) or 0
  local amount = math.floor(math.max(0, math.min(gold * 10000 + silver * 100, 99999999)))
  f.draftReward:SetText(fState.payer == "decide" and L.reward_tbd or BT.Bounty.Money(amount))
end

local function updateForm()
  local f = form
  f.race:SetLabel("< " .. BT.Bounty.RaceName(fState.race) .. " >")
  f.class:SetLabel("< " .. (fState.class ~= "" and (BT.ClassHex(fState.class) .. BT.Bounty.ClassName(fState.class) .. "|r") or L.unknown) .. " >")
  f.days:SetLabel("< " .. durationText(fState.days) .. " >")
  f.payer:SetLabel("< " .. payerText(fState.payer) .. " >")
  f.payerOther:SetShown(fState.payer == "other")

  local name = BT.Short(BT.Trim(f.name:GetText()))
  local unit = (name ~= "?" and name ~= "") and BT.Bounty.FindUnit(name) or nil
  if unit then
    f.model:Show()
    pcall(f.model.SetUnit, f.model, unit)
    f.preview:Hide()
    f.modelNote:SetText(L.model_live)
  else
    f.model:Hide()
    f.preview:Show()
    setPortrait(f.preview, { target = name, race = fState.race, class = fState.class, sex = fState.sex })
    f.modelNote:SetText(L.model_form_hint)
  end
  updateDraft()
end

-- fill the form from what we know about the typed name (only empty fields
-- unless overwrite is set)
local function fillFrom(info, overwrite)
  if not info then return false end
  local f = form
  if info.race and (overwrite or fState.race == "") then fState.race = info.race end
  if info.class and (overwrite or fState.class == "") then fState.class = info.class end
  if info.sex then fState.sex = info.sex end
  if info.level and info.level > 0 and (overwrite or f.level:GetText() == "") then f.level:SetText(tostring(info.level)) end
  if info.guild and info.guild ~= "" and (overwrite or f.guild:GetText() == "") then f.guild:SetText(info.guild) end
  if info.rank and info.rank ~= "" and (overwrite or f.rank:GetText() == "") then f.rank:SetText(info.rank) end
  if info.unit and (overwrite or f.seen:GetText() == "") then f.seen:SetText(BT.Bounty.ZoneText()) end
  local rp = BT.RPName(BT.Short(BT.Trim(f.name:GetText())))
  if rp and (overwrite or f.full:GetText() == "") then f.full:SetText(rp) end
  updateForm()
  return true
end

local function lookupTyped()
  local name = BT.Trim(form.name:GetText())
  if name == "" then return end
  if fillFrom(BT.Bounty.Lookup(name), false) then
    form.msg:SetText("|cff6fae8f" .. L.form_filled .. "|r")
  else
    form.msg:SetText(L.form_unknown_player)
  end
end

local function useTarget()
  if not BT.U(UnitExists, "target") or not BT.U(UnitIsPlayer, "target") or BT.U(UnitIsUnit, "target", "player") then
    form.msg:SetText("|cffd8423f" .. L.form_no_target .. "|r")
    return
  end
  local name = BT.UnitFullName("target")
  form.name:SetText(name)
  fillFrom(BT.Bounty.Lookup(name), true)
  form.msg:SetText("|cff6fae8f" .. L.form_filled .. "|r")
end

local function submit()
  local f = form
  local gold = tonumber(f.gold:GetText()) or 0
  local silver = tonumber(f.silver:GetText()) or 0
  local payer = BT.me
  if fState.payer == "bank" then payer = BT.Bounty.GUILDBANK
  elseif fState.payer == "decide" then payer = BT.Bounty.DECIDE
  elseif fState.payer == "other" then payer = BT.Trim(f.payerOther:GetText()) end
  local b, err = BT.Bounty.Save({
    target = f.name:GetText(), race = fState.race, class = fState.class, sex = fState.sex,
    level = f.level:GetText(), guild = f.guild:GetText(), rank = f.rank:GetText(),
    reason = f.reason:GetText(), days = fState.days, reward = gold * 10000 + silver * 100,
    payer = payer, seen = f.seen:GetText(), full = f.full:GetText(), share = false,
  }, fState.editId)
  if not b then
    f.msg:SetText("|cffd8423f" .. L[err or "bounty_err_name"] .. "|r")
    return
  end
  form:Hide()
  R.OpenBoard()
  for i, x in ipairs(boardData) do if x.id == b.id then boardSel = i end end
  R.RefreshBoard()
end

local function buildForm()
  form = UI.Window("BlacktideBountyForm", 780, 710, "bounty_form_title", { plaqueW = 300 })
  form.hintFn = function() return L.hint_bounty_form end
  local c = form.content
  local sheet = makeWarrant(c)
  sheet:SetPoint("TOPLEFT", 0, 0)
  sheet:SetPoint("BOTTOMRIGHT", 0, 55)
  form.sheet = sheet
  local heading = UI.Text(sheet, BT.Font("GameFontNormal"), "wanted")
  font(heading, MORPHEUS, 25)
  ink(heading, true)
  heading:SetPoint("TOP", 0, -5)

  local LBL_W, CTRL_X, ROW_W = 150, 156, 470
  local y = 41

  local function section(key)
    local label = UI.Text(sheet, BT.Font("GameFontNormal"), key)
    font(label, MORPHEUS, 17)
    ink(label, true)
    label:SetPoint("TOPLEFT", 26, -y)
    label:SetWidth(ROW_W)
    label:SetJustifyH("LEFT")
    local rule = sheet:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 26, -y - 20)
    rule:SetSize(ROW_W, 1)
    rule:SetColorTexture(.35, .13, .05, .45)
    y = y + 25
  end

  local function addRow(labelKey, h, build, handlers, footer)
    local r = CreateFrame("Frame", nil, footer and c or sheet)
    if footer then r:SetPoint("BOTTOMRIGHT", -6, 5); r:SetSize(294, h)
    else r:SetPoint("TOPLEFT", 26, -y); r:SetSize(ROW_W, h) end
    r.sel = r:CreateTexture(nil, "BACKGROUND")
    r.sel:SetAllPoints()
    if footer then r.sel:SetColorTexture(unpack(C.sel))
    else r.sel:SetColorTexture(.42, .08, .04, .19) end
    r.sel:Hide()
    if labelKey then
      local lb = UI.Text(r, BT.Font("GameFontNormal"), labelKey)
      font(lb, STANDARD_TEXT_FONT, 12)
      ink(lb, false)
      lb:SetPoint("TOPLEFT", 6, -3)
      lb:SetSize(LBL_W - 8, 24)
      lb:SetJustifyH("LEFT")
      lb:SetJustifyV("MIDDLE")
      lb:SetWordWrap(true)
    end
    build(r)
    for k, v in pairs(handlers or {}) do r[k] = v end
    r:EnableMouse(false)
    fRows[#fRows + 1] = r
    if not footer then y = y + h + 2 end
    return r
  end

  local function edit(r, w, h)
    local e = UI.EditBox(r, w, h or 24)
    e:SetPoint("TOPLEFT", CTRL_X, -3)
    return e
  end

  local function cycler(r, onCycle)
    local b = UI.Button(r, 178, 24, nil, function(_, btn) onCycle(btn == "RightButton" and -1 or 1) end)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetPoint("TOPLEFT", CTRL_X, -3)
    return b
  end

  local function focus(e) return function() e:SetFocus() end end

  section("form_section_target")
  -- name
  addRow("form_name", 30, function(r)
    form.name = edit(r, 160)
    form.name:SetMaxLetters(40)
    form.name:SetScript("OnEnterPressed", function(s) s:ClearFocus(); lookupTyped() end)
    form.name:HookScript("OnEditFocusLost", function() lookupTyped() end)
    local t = UI.Button(r, 146, 24, "form_use_target", useTarget)
    t:SetPoint("LEFT", form.name, "RIGHT", 8, 0)
  end, { activate = function() form.name:SetFocus() end })

  -- full name (roleplay name, optional)
  addRow("form_full", 30, function(r) form.full = edit(r, 220); form.full:SetMaxLetters(40) end,
    { activate = function() form.full:SetFocus() end })

  -- race / class
  local function setRace(dir) fState.race = cycleList(RACE_OPTS, fState.race, dir); updateForm() end
  addRow("form_race", 30, function(r) form.race = cycler(r, setRace) end,
    { activate = function() setRace(1) end, left = function() setRace(-1) end, right = function() setRace(1) end })
  local function setClass(dir) fState.class = cycleList(CLASS_OPTS, fState.class, dir); updateForm() end
  addRow("form_class", 30, function(r) form.class = cycler(r, setClass) end,
    { activate = function() setClass(1) end, left = function() setClass(-1) end, right = function() setClass(1) end })

  -- level
  addRow("form_level", 30, function(r)
    form.level = edit(r, 50)
    form.level:SetNumeric(true)
    form.level:SetMaxLetters(2)
    form.level:SetJustifyH("CENTER")
  end, { activate = function() form.level:SetFocus() end })

  -- guild / rank
  addRow("form_guild", 30, function(r) form.guild = edit(r, 220); form.guild:SetMaxLetters(30) end,
    { activate = function() form.guild:SetFocus() end })
  addRow("form_rank", 30, function(r) form.rank = edit(r, 220); form.rank:SetMaxLetters(40) end,
    { activate = function() form.rank:SetFocus() end })

  -- last seen
  addRow("form_seen", 30, function(r)
    form.seen = edit(r, 220)
    form.seen:SetMaxLetters(60)
    local here = UI.Button(r, 80, 24, "form_here", function() form.seen:SetText(BT.Bounty.ZoneText()) end)
    here:SetPoint("LEFT", form.seen, "RIGHT", 8, 0)
  end, { activate = function() form.seen:SetFocus() end, right = function() form.seen:SetText(BT.Bounty.ZoneText()) end })

  section("form_section_order")
  -- reason (multi line)
  addRow("form_reason", 66, function(r)
    local field, viewport = UI.ScrollEditBox(r, 310, 60)
    viewport:SetPoint("TOPLEFT", CTRL_X, -3)
    form.reason, form.reasonViewport = field, viewport
    form.reason:SetMaxLetters(160)
    form.reason:SetTextInsets(6, 6, 4, 4)
    form.reason:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
  end, { activate = function() form.reason:SetFocus() end })

  -- duration
  local function setDays(dir) fState.days = cycleList(BT.Bounty.DURATIONS, fState.days, dir); updateForm() end
  addRow("form_active", 30, function(r) form.days = cycler(r, setDays) end,
    { activate = function() setDays(1) end, left = function() setDays(-1) end, right = function() setDays(1) end })

  section("form_section_reward")
  -- reward
  local function addGold(d)
    local g = math.max(0, (tonumber(form.gold:GetText()) or 0) + d)
    form.gold:SetText(tostring(g))
  end
  addRow("form_reward", 30, function(r)
    form.gold = edit(r, 70)
    form.gold:SetNumeric(true)
    form.gold:SetMaxLetters(5)
    form.gold:SetJustifyH("RIGHT")
    local g = UI.Text(r, BT.Font("GameFontHighlight"))
    g:SetPoint("LEFT", form.gold, "RIGHT", 4, 0)
    g:SetText("|cffe3d8c4" .. L.gold_s .. "|r")
    form.silver = UI.EditBox(r, 40, 24)
    form.silver:SetPoint("LEFT", g, "RIGHT", 10, 0)
    form.silver:SetNumeric(true)
    form.silver:SetMaxLetters(2)
    form.silver:SetJustifyH("RIGHT")
    local s = UI.Text(r, BT.Font("GameFontHighlight"))
    s:SetPoint("LEFT", form.silver, "RIGHT", 4, 0)
    s:SetText("|cffddd6cc" .. L.silver_s .. "|r")
  end, { activate = function() form.gold:SetFocus() end, left = function() addGold(-1) end, right = function() addGold(1) end,
         up10 = function() addGold(10) end })

  -- payer
  local function setPayer(dir)
    local p = cycleList(PAYERS, fState.payer, dir)
    local canBank
    if type(BT.Bounty.CanUseBank) == "function" then canBank = BT.Bounty.CanUseBank() else canBank = BT.IsOfficerSelf() == true end
    if p == "bank" and not canBank then p = cycleList(PAYERS, p, dir) end   -- (officers with the guild bank only)
    fState.payer = p
    updateForm()
  end
  addRow("form_payer", 30, function(r)
    form.payer = cycler(r, setPayer)
    form.payerOther = UI.EditBox(r, 126, 24)
    form.payerOther:SetPoint("LEFT", form.payer, "RIGHT", 8, 0)
    form.payerOther:SetMaxLetters(40)
  end, { activate = function()
           if fState.payer == "other" then form.payerOther:SetFocus() else setPayer(1) end
         end,
         left = function() setPayer(-1) end, right = function() setPayer(1) end })

  -- Publishing controls and feedback stay off the parchment.
  addRow(nil, 34, function(r)
    form.submit = UI.Button(r, 180, 28, "bounty_post", submit)
    form.submit:SetPoint("TOPLEFT", 3, -3)
    local cancel = UI.Button(r, 100, 28, "cancel", function() form:Hide() end)
    cancel:SetPoint("LEFT", form.submit, "RIGHT", 8, 0)
  end, { activate = submit }, true)

  form.msg = UI.Text(c, BT.Font("GameFontHighlight"))
  form.msg:SetPoint("BOTTOMLEFT", 12, 7)
  form.msg:SetSize(414, 36)
  form.msg:SetJustifyH("LEFT")
  form.msg:SetJustifyV("MIDDLE")
  form.msg:SetWordWrap(true)

  -- Likeness and live draft: no player data is sent until Submit.
  local mbox = CreateFrame("Frame", nil, sheet, "BackdropTemplate")
  mbox:SetSize(186, 180)
  mbox:SetPoint("TOPRIGHT", -28, -47)
  mbox:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
  mbox:SetBackdropColor(.10, .07, .04, .85)
  mbox:SetBackdropBorderColor(INK[1], INK[2], INK[3], 1)
  form.model = CreateFrame("PlayerModel", nil, mbox)
  form.model:SetPoint("TOPLEFT", 2, -2)
  form.model:SetPoint("BOTTOMRIGHT", -2, 2)
  form.preview = mbox:CreateTexture(nil, "ARTWORK")
  form.preview:SetSize(126, 126)
  form.preview:SetPoint("CENTER")
  form.modelNote = text(sheet, 10)
  form.modelNote:SetPoint("TOP", mbox, "BOTTOM", 0, -4)
  form.modelNote:SetSize(186, 30)
  form.draftName = text(sheet, 18, MORPHEUS)
  font(form.draftName, MORPHEUS, 18, "OUTLINE")
  form.draftName:SetPoint("TOP", form.modelNote, "BOTTOM", 0, -3)
  form.draftName:SetSize(186, 46)
  form.draftWho = text(sheet, 11)
  form.draftWho:SetPoint("TOP", form.draftName, "BOTTOM", 0, -2)
  form.draftWho:SetSize(186, 48)
  local rewardLabel = UI.Text(sheet, BT.Font("GameFontNormal"), "form_reward")
  font(rewardLabel, MORPHEUS, 16)
  ink(rewardLabel, true)
  rewardLabel:SetPoint("TOP", form.draftWho, "BOTTOM", 0, -5)
  form.draftReward = text(sheet, 18, nil, true)
  form.draftReward:SetPoint("TOP", rewardLabel, "BOTTOM", 0, -3)
  form.draftReward:SetSize(186, 28)
  local help = UI.Text(sheet, BT.Font("GameFontHighlightSmall"), "form_help")
  font(help, STANDARD_TEXT_FONT, 10)
  ink(help, false)
  help:SetPoint("TOP", form.draftReward, "BOTTOM", 0, -8)
  help:SetPoint("BOTTOMRIGHT", -28, 50)
  help:SetWidth(186)
  help:SetJustifyH("LEFT")
  help:SetJustifyV("TOP")
  help:SetWordWrap(true)
  for _, field in ipairs({form.name, form.full, form.guild, form.level, form.gold, form.silver}) do
    field:HookScript("OnTextChanged", updateDraft)
  end
  UI.OnRefresh(function() if form:IsShown() then updateForm() end end)

  -- gamepad
  form.ctx.onAction = function(action)
    local focused = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if action == "BACK" then
      if focused then focused:ClearFocus() return end
      form:Hide()
      return
    end
    local r = fRows[fSel]
    if action == "UP" then setFormSel(fSel - 1)
    elseif action == "DOWN" then setFormSel(fSel + 1)
    elseif action == "LEFT" then if r.left then r.left() end
    elseif action == "RIGHT" then if r.right then r.right() end
    elseif action == "PAGEUP" then if r.up10 then r.up10() end
    elseif action == "ACCEPT" then if r.activate then r.activate() end
    elseif action == "ALT" then submit()
    elseif action == "ALT2" then useTarget() end
  end
end

-- id: edit that bounty. prefill: values for a new bounty (auto bounty).
function R.OpenForm(id, prefill)
  if not form then buildForm() end
  local f = form
  local b = id and BT.Bounty.Get(id)
  local src = b or prefill or {}
  fState = {
    editId = b and b.id or nil,
    race = src.race or "", class = src.class or "", sex = src.sex or 0,
    days = b and (b.days or 0) or 0,
    payer = "me",
    share = not (b and b.share == false),
  }
  f.name:SetText(src.target or "")
  f.level:SetText((src.level and src.level > 0) and tostring(src.level) or "")
  f.guild:SetText(src.guild or "")
  f.rank:SetText(src.rank or "")
  f.reason:SetText(src.reason or "")
  f.seen:SetText(src.seen or "")
  f.full:SetText(src.full or "")
  f.payerOther:SetText("")
  local reward = (b and b.reward) or (prefill and tonumber(prefill.reward)) or 0
  f.gold:SetText(reward > 0 and tostring(math.floor(reward / 10000)) or "")
  f.silver:SetText((reward % 10000 >= 100) and tostring(math.floor(reward / 100) % 100) or "")
  if b then
    if b.payer == BT.Bounty.GUILDBANK then fState.payer = "bank"
    elseif b.payer and b.payer ~= "" and b.payer ~= b.by then
      fState.payer = "other"
      f.payerOther:SetText(b.payer)
    end
  end
  f.title.labelKey = b and "bounty_form_edit" or "bounty_form_title"
  f.title:SetText(L[f.title.labelKey])
  f.submit:SetLabel(b and L.bounty_save or L.bounty_post)
  f.msg:SetText(BT.InGuild() and "" or L.form_not_in_guild)
  -- nothing typed yet and a player targeted: start from the target
  if not b and not prefill and BT.U(UnitExists, "target") and BT.U(UnitIsPlayer, "target") and not BT.U(UnitIsUnit, "target", "player") then
    local tn = BT.UnitFullName("target")
    if not BT.roster[tn] then
      f.name:SetText(tn)
      fillFrom(BT.Bounty.Lookup(tn), true)
    end
  end
  updateForm()
  setFormSel(1)
  f:Show()
  f:Raise()
end

-- ============================================================================
--  Auto bounty: the same player killed you several times in a short while.
--  A WANTED poster made for you (portrait, name, level, race, class, guild):
--  Post it as it is, edit it first, or let it go.
-- ============================================================================
local ab, abInfo
-- the reward: what I pay (copper)
local AB_REWARDS = { 10000, 50000, 100000, 250000, 500000, 1000000 }
local abReward = 1
local function abRewardText()
  local r = AB_REWARDS[abReward]
  return BT.Lf("autobounty_i_pay", BT.Bounty.Money(r))
end

local function postAuto()
  if not abInfo then return end
  local r = AB_REWARDS[abReward]
  local b, err = BT.Bounty.Save({
    target = abInfo.target, race = abInfo.race, class = abInfo.class, sex = abInfo.sex,
    level = abInfo.level, guild = abInfo.guild, rank = abInfo.rank, reason = abInfo.reason,
    days = 7, reward = r, payer = BT.me,
    seen = abInfo.seen, share = true,
  })
  if not b then
    ab.msg:SetText("|cffd8423f" .. L[err or "bounty_err_name"] .. "|r")
    return
  end
  ab:Hide()
  BT.Print(BT.Lf("autobounty_posted", abInfo.target))
end

local function editAuto()
  if not abInfo then return end
  ab:Hide()
  local r = AB_REWARDS[abReward]
  abInfo.payer = BT.me
  abInfo.reward = r
  R.OpenForm(nil, abInfo)
end

local function buildAuto()
  ab = UI.Window("BlacktideAutoBounty", 380, 440, "autobounty_title", { plaqueW = 220 })
  ab.hintFn = function() return L.hint_autobounty end
  local c = ab.content
  local paper = makeScroll(c, 16)
  paper:SetPoint("TOPLEFT", 20, -4)
  paper:SetPoint("BOTTOMRIGHT", -20, 92)
  ab.wanted = text(paper, 24, MORPHEUS, true)
  ab.wanted:SetPoint("TOP", 0, -10)
  ab.wanted:SetText(L.wanted)
  ab.portrait = paper:CreateTexture(nil, "ARTWORK")
  ab.portrait:SetSize(72, 72)
  ab.portrait:SetPoint("TOP", 0, -42)
  local frame = paper:CreateTexture(nil, "ARTWORK", nil, -1)
  frame:SetPoint("TOPLEFT", ab.portrait, -2, 2)
  frame:SetPoint("BOTTOMRIGHT", ab.portrait, 2, -2)
  frame:SetColorTexture(INK[1], INK[2], INK[3], 0.8)
  ab.name = text(paper, 18, MORPHEUS)
  ab.name:SetPoint("TOP", ab.portrait, "BOTTOM", 0, -8)
  ab.name:SetWidth(280)
  ab.who = text(paper, 11)
  ab.who:SetPoint("TOP", ab.name, "BOTTOM", 0, -3)
  ab.who:SetWidth(280)
  ab.guild = text(paper, 11)
  ab.guild:SetPoint("TOP", ab.who, "BOTTOM", 0, -2)
  ab.guild:SetWidth(280)
  ab.reason = text(paper, 12, nil, true)
  ab.reason:SetPoint("TOP", ab.guild, "BOTTOM", 0, -10)
  ab.reason:SetWidth(270)
  ab.terms = text(paper, 10)
  ab.terms:SetPoint("BOTTOM", 0, 10)
  ab.terms:SetWidth(270)
  ab.terms:SetText(L.autobounty_terms)

  -- the reward (Left / Right, or click)
  ab.reward = UI.Button(c, 300, 26, nil, function(_, btn)
    abReward = (abReward - 1 + (btn == "RightButton" and -1 or 1)) % #AB_REWARDS + 1
    ab.reward:SetLabel("< " .. abRewardText() .. " >")
  end)
  ab.reward:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  ab.reward:SetPoint("BOTTOM", 0, 44)
  local post = UI.Button(c, 120, 28, "autobounty_yes", postAuto)
  post:SetPoint("BOTTOMLEFT", 20, 8)
  local edit = UI.Button(c, 90, 28, "autobounty_edit", editAuto)
  edit:SetPoint("LEFT", post, "RIGHT", 8, 0)
  local no = UI.Button(c, 90, 28, "autobounty_no", function() ab:Hide() end)
  no:SetPoint("LEFT", edit, "RIGHT", 8, 0)
  ab.msg = UI.Text(c, BT.Font("GameFontHighlightSmall"))
  ab.msg:SetPoint("BOTTOM", 0, 74)

  -- controller: the reward row (Left / Right change it), then the buttons
  local btns, idx, onReward = { post, edit, no }, 1, true
  for _, b in ipairs(btns) do UI.AddFocus(b, 2) end
  UI.AddFocus(ab.reward, 2)
  local function stepReward(d)
    abReward = (abReward - 1 + d) % #AB_REWARDS + 1
    ab.reward:SetLabel("< " .. abRewardText() .. " >")
  end
  local function focus()
    ab.reward:SetFocused(onReward)
    for i, b in ipairs(btns) do b:SetFocused(not onReward and i == idx) end
  end
  ab.focus = function() idx, onReward = 1, true; focus() end
  ab.ctx.onAction = function(action)
    if action == "BACK" then ab:Hide()
    elseif action == "UP" then onReward = true; focus()
    elseif action == "DOWN" then onReward = false; focus()
    elseif action == "LEFT" then if onReward then stepReward(-1) else idx = math.max(1, idx - 1); focus() end
    elseif action == "RIGHT" then if onReward then stepReward(1) else idx = math.min(#btns, idx + 1); focus() end
    elseif action == "ACCEPT" then if onReward then onReward = false; focus() else btns[idx]:Click() end
    elseif action == "ALT" then editAuto() end
  end
end

-- info = { target, race, class, level, sex, guild, rank, seen, reason }
function R.OfferAutoBounty(info)
  if not ab then buildAuto() end
  abInfo = info
  setPortrait(ab.portrait, info)
  ab.name:SetText(BT.FullName and BT.FullName(info.target) or info.target)
  ab.who:SetText(whoLine(info))
  ab.guild:SetText(guildLine(info))
  ab.reason:SetText(info.reason or "")
  ab.msg:SetText("")
  abReward = 1                                   -- (the smallest reward until changed)
  ab.reward:SetLabel("< " .. abRewardText() .. " >")
  ab:Show()
  ab:Raise()
  ab.focus()
end

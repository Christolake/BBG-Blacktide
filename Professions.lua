local ADDON, BT = ...

-- ============================================================================
--  Professions: who crafts what in the guild.
--
--  * Open one of your profession windows -> your known recipes are scanned and
--    shared with the guild (compact recipe-ID lists).
--  * The tab shows collapsible professions with their crafters, skill bars and
--    each crafter's note. Click a crafter to see their recipes; click a recipe
--    for materials and every crafter who knows it.
--  * Materials are asked on demand to an online crafter and cached.
--
--  Needs the modern profession API (C_TradeSkillUI). If the client does not
--  provide it, /bt debug tells you exactly which call is missing.
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local P = {}
BT.Professions = P

local panel, list, search, favBtn, countText, noteBox
local view = { search = "", favOnly = false }

local PROF_ICON = {
  [171] = "Interface\\Icons\\Trade_Alchemy", [164] = "Interface\\Icons\\Trade_BlackSmithing",
  [333] = "Interface\\Icons\\Trade_Engraving", [202] = "Interface\\Icons\\Trade_Engineering",
  [165] = "Interface\\Icons\\Trade_LeatherWorking", [197] = "Interface\\Icons\\Trade_Tailoring",
  [185] = "Interface\\Icons\\INV_Misc_Food_15", [129] = "Interface\\Icons\\Spell_Holy_Heal",
  [186] = "Interface\\Icons\\Trade_Mining", [755] = "Interface\\Icons\\INV_Misc_Gem_01",
  [773] = "Interface\\Icons\\INV_Inscription_Tradeskill01",
}
local DEFAULT_PROF_ICON = "Interface\\Icons\\INV_Misc_Note_01"

-- Gathering professions: nothing to ask a crafter for, so they are never
-- scanned, sent, accepted or shown (Mining's smelting included).
local GATHERING = { [186] = true, [182] = true, [393] = true, [356] = true }   -- Mining, Herbalism, Skinning, Fishing
function P.IsGathering(pid) return GATHERING[tonumber(pid) or 0] == true end

-- ---------------------------------------------------------------------------
--  Names / icons
-- ---------------------------------------------------------------------------
local function profName(pid, fallback)
  local key = "prof_" .. tostring(pid)
  local name = L[key]
  if name == key then return fallback or ("#" .. tostring(pid)) end
  return name
end

local cacheRecipe       -- (defined below: what a recipe makes, from the game)
local nameCache = {}
local function recipeName(rid)
  if nameCache[rid] then return nameCache[rid] end
  local n
  if C_Spell and C_Spell.GetSpellName then n = C_Spell.GetSpellName(rid) end
  if not n then
    local rec = BT.db.recipes[rid]
    if rec and rec.out and rec.out > 0 and C_Item and C_Item.GetItemNameByID then
      n = C_Item.GetItemNameByID(rec.out)
    end
  end
  if n then nameCache[rid] = n return n end
  return "#" .. rid
end

-- The icon of the item the recipe makes (the crafting spell's own icon is the
-- same generic swirl for most recipes); the spell's icon for enchants and
-- anything that makes no item.
local function recipeIcon(rid)
  if not BT.db.recipes[rid] and cacheRecipe then pcall(cacheRecipe, rid) end
  local rec = BT.db.recipes[rid]
  if rec and (rec.out or 0) > 0 and C_Item and C_Item.GetItemIconByID then
    local ok, ic = pcall(C_Item.GetItemIconByID, rec.out)
    if ok and ic then return ic end
  end
  if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(rid) end
end

-- the item the recipe makes (its link), else the recipe / spell link. nil
-- while the item is not loaded yet (it is asked for: try again a moment later)
local function recipeLink(rid)
  local rec = BT.db.recipes[rid]
  if rec and rec.out and rec.out > 0 and C_Item and C_Item.GetItemInfo then
    local _, link = C_Item.GetItemInfo(rec.out)
    if link then return link end
    if C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, rec.out) end
  end
  local TS = C_TradeSkillUI
  if TS and TS.GetRecipeLink then
    local ok, link = pcall(TS.GetRecipeLink, rid)
    if ok and type(link) == "string" and link ~= "" then return link end
  end
  if C_Spell and C_Spell.GetSpellLink then
    local ok, link = pcall(C_Spell.GetSpellLink, rid)
    if ok and link then return link end
  end
end

-- ---------------------------------------------------------------------------
--  Scanning my own professions
-- ---------------------------------------------------------------------------
function cacheRecipe(rid)
  if BT.db.recipes[rid] then return end
  local TS = C_TradeSkillUI
  if not TS or not TS.GetRecipeSchematic then return end
  local ok, sch = pcall(TS.GetRecipeSchematic, rid, false)
  if not ok or type(sch) ~= "table" then return end
  local r = {}
  for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
    local rg = slot.reagents and slot.reagents[1]
    if rg and rg.itemID and slot.quantityRequired then
      r[#r + 1] = rg.itemID .. ":" .. slot.quantityRequired
    end
  end
  BT.db.recipes[rid] = { out = sch.outputItemID or 0, r = table.concat(r, ",") }
end

local function sendMine(target)
  local mine = BT.db.prof[BT.me]
  if not mine then return end
  local function send(...)
    if target then BT.Comms.Whisper(target, ...) else BT.Comms.Broadcast(...) end
  end
  for pid, d in pairs(mine) do
    if GATHERING[pid] then mine[pid] = nil else
    local chunk, len, idx = {}, 0, 1
    local function flush()
      if #chunk > 0 then
        send("P", pid, d.rank or 0, d.max or 0, d.name or "", idx, table.concat(chunk, ","))
        idx = idx + 1
        chunk, len = {}, 0
      end
    end
    for _, rid in ipairs(d.ids) do
      local s = tostring(rid)
      if len + #s + 1 > 170 then flush() end
      chunk[#chunk + 1] = s
      len = len + #s + 1
    end
    flush()
    end
  end
end

local function sendNote(target)
  local n = BT.db.notes[BT.me]
  if not n or n == "" then return end
  if target then BT.Comms.Whisper(target, "N", n) else BT.Comms.Broadcast("N", n) end
end

local function scan()
  local TS = C_TradeSkillUI
  if not (TS and TS.GetBaseProfessionInfo and TS.GetAllRecipeIDs and TS.GetRecipeInfo) then
    P.apiMissing = true
    return
  end
  local ok, info = pcall(TS.GetBaseProfessionInfo)
  if not ok or type(info) ~= "table" then return end
  local pid = info.professionID
  if not pid or pid == 0 or GATHERING[pid] then return end
  local ok2, ids = pcall(TS.GetAllRecipeIDs)
  if not ok2 or type(ids) ~= "table" or #ids == 0 then return end
  local known = {}
  for _, rid in ipairs(ids) do
    local ok3, ri = pcall(TS.GetRecipeInfo, rid)
    if ok3 and type(ri) == "table" and ri.learned then
      known[#known + 1] = rid
      cacheRecipe(rid)
    end
  end
  if #known == 0 then return end
  table.sort(known)
  BT.db.prof[BT.me] = BT.db.prof[BT.me] or {}
  local old = BT.db.prof[BT.me][pid]
  if old and (old.rank or 0) < BT.Alerts.PROF_MASTER and (info.skillLevel or 0) >= BT.Alerts.PROF_MASTER then
    BT.Alerts.AnnounceProfession(BT.me, profName(pid, info.professionName), info.skillLevel)
  end
  BT.db.prof[BT.me][pid] = {
    rank = info.skillLevel or 0, max = info.maxSkillLevel or 0,
    name = info.professionName or "", ids = known, t = time(),
  }
  sendMine()
  P.Refresh()
end

local scanTimer
local function queueScan()
  if scanTimer then return end
  scanTimer = true
  BT.After(1.5, function()
    scanTimer = nil
    scan()
  end)
end
BT.On("TRADE_SKILL_SHOW", queueScan)
BT.On("TRADE_SKILL_LIST_UPDATE", queueScan)

BT.On("PLAYER_LOGIN", function()
  BT.After(16, function() sendMine() end)
  BT.After(18, function() sendNote() end)
end)

-- ---------------------------------------------------------------------------
--  Receiving other members' data
-- ---------------------------------------------------------------------------
BT.Comms.On("P", function(sender, dist, gk, pid, rank, max, name, idx, ids)
  if dist ~= "GUILD" and not BT.roster[sender] then return end
  pid, idx = tonumber(pid), tonumber(idx)
  if not pid or not idx or not ids then return end
  -- sane values only (a modified addon could send anything)
  if pid < 1 or pid > 100000 or idx < 1 or idx > 60 then return end
  if GATHERING[pid] then return end                           -- (an older version sending a gathering one)
  name = BT.Security.CleanText(name, 40)
  local t = BT.db.prof[sender]
  if not t then t = {}; BT.db.prof[sender] = t end
  local d = t[pid]
  local oldRank = d and d.rank
  if idx == 1 or not d then
    d = { ids = {} }
    t[pid] = d
  end
  d.rank = math.max(0, math.min(tonumber(rank) or 0, 1000))
  d.max = math.max(0, math.min(tonumber(max) or 0, 1000))
  d.name, d.t = name, time()
  -- reached the skill cap since we last heard: celebrate it
  if oldRank and oldRank < BT.Alerts.PROF_MASTER and d.rank >= BT.Alerts.PROF_MASTER then
    BT.Alerts.AnnounceProfession(sender, profName(pid, name), d.rank)
  end
  for s in ids:gmatch("%d+") do
    if #d.ids >= 1000 then break end             -- (no profession has that many recipes)
    d.ids[#d.ids + 1] = tonumber(s)
  end
  P.Refresh()
end)

BT.Comms.On("N", function(sender, dist, gk, note)
  if dist ~= "GUILD" and not BT.roster[sender] then return end
  BT.db.notes[sender] = BT.Security.CleanText(note, 60)
  P.Refresh()
end)

-- "refresh" request: members answer to the requester only (no guild-wide flood)
BT.Comms.On("PS", function(sender, dist, gk)
  if not BT.roster[sender] then return end
  -- (one refresh per asker every 2 minutes: every member answers it)
  if not BT.Security.Allow("prof_sync", sender, 120) then return end
  BT.After(1 + math.random() * 6, function()
    sendMine(sender)
    sendNote(sender)
  end)
end)

function P.RequestSync()
  BT.RequestRoster(true)
  BT.Comms.Broadcast("PS")
  sendMine()
  sendNote()
end

-- drop data of players that left the guild (only when the roster is loaded)
BT.On("GUILD_ROSTER_UPDATE", function()
  if (BT.rosterCount or 0) < 1 then return end
  for who in pairs(BT.db.prof) do
    if who ~= BT.me and not BT.roster[who] then BT.db.prof[who] = nil end
  end
end)

-- materials on demand (only answers to recipes I asked about are kept)
P.requested = P.requested or {}
BT.Comms.On("X", function(sender, dist, gk, rid)
  rid = tonumber(rid)
  if not rid or not BT.roster[sender] then return end
  if not BT.Security.Budget("recipe_ask:" .. sender, 20, 60) then return end
  local rec = BT.db.recipes[rid]
  if rec then BT.Comms.Whisper(sender, "Y", rid, rec.out or 0, rec.r or "") end
end)

BT.Comms.On("Y", function(sender, dist, gk, rid, out, r)
  if not BT.roster[sender] then return end      -- answers only from guild members
  rid, out = tonumber(rid), tonumber(out)
  if not rid or not out or not r or #r > 400 or not r:match("^[%d:,]*$") then return end
  if not P.requested[rid] then return end        -- nobody asked: ignored
  P.requested[rid] = nil
  BT.db.recipes[rid] = { out = math.max(0, out), r = r }
  P.RefreshDetail()
end)

-- ---------------------------------------------------------------------------
--  Index
-- ---------------------------------------------------------------------------
local function memberKnown(who)
  if who == BT.me then return true end
  if (BT.rosterCount or 0) == 0 then return true end
  return BT.roster[who] ~= nil
end

-- profs[pid].recipes[rid].crafters = { {name, rank}, ... }
function P.BuildIndex()
  local profs = {}
  for who, t in pairs(BT.db.prof) do
    if memberKnown(who) then
      for pid, d in pairs(t) do
        if not GATHERING[pid] then
        local p = profs[pid]
        if not p then
          p = { pid = pid, name = profName(pid, d.name), recipes = {} }
          profs[pid] = p
        end
        for _, rid in ipairs(d.ids) do
          local r = p.recipes[rid]
          if not r then
            r = { rid = rid, pid = pid, crafters = {} }
            p.recipes[rid] = r
          end
          r.crafters[#r.crafters + 1] = { name = who, rank = d.rank }
        end
        end
      end
    end
  end
  return profs
end

local function isFavoriteCrafter(who, d)
  if BT.db.favoriteCrafters[who] then return true end
  for _, rid in ipairs(d.ids) do
    if BT.db.favorites[rid] then return true end
  end
  return false
end

local function crafterMatches(who, d, profMatch, q)
  if q == "" or profMatch then return true end
  if who:lower():find(q, 1, true) then return true end
  local note = BT.db.notes[who]
  if note and note:lower():find(q, 1, true) then return true end
  for _, rid in ipairs(d.ids) do
    if recipeName(rid):lower():find(q, 1, true) then return true end
  end
  return false
end

local function buildRows()
  local byProf = {}
  local uniq, nUniq, nOnline = {}, 0, 0
  for who, t in pairs(BT.db.prof) do
    if memberKnown(who) then
      if not uniq[who] then
        uniq[who] = true
        nUniq = nUniq + 1
        local m = BT.roster[who]
        if m and m.online then nOnline = nOnline + 1 end
      end
      for pid, d in pairs(t) do
        if not GATHERING[pid] then
          byProf[pid] = byProf[pid] or {}
          table.insert(byProf[pid], { who = who, d = d })
        end
      end
    end
  end

  local q = view.search
  local profsSorted = {}
  for pid, crafters in pairs(byProf) do
    profsSorted[#profsSorted + 1] = { pid = pid, name = profName(pid, crafters[1].d.name), crafters = crafters }
  end
  table.sort(profsSorted, function(a, b) return a.name < b.name end)

  local rows = {}
  for _, p in ipairs(profsSorted) do
    local profMatch = q ~= "" and p.name:lower():find(q, 1, true) ~= nil
    local shown = {}
    for _, c in ipairs(p.crafters) do
      if crafterMatches(c.who, c.d, profMatch, q) and (not view.favOnly or isFavoriteCrafter(c.who, c.d)) then
        shown[#shown + 1] = c
      end
    end
    if #shown > 0 then
      table.sort(shown, function(a, b)
        if (a.d.rank or 0) ~= (b.d.rank or 0) then return (a.d.rank or 0) > (b.d.rank or 0) end
        return a.who < b.who
      end)
      local collapsed = BT.db.collapsed[p.pid] and q == "" and not view.favOnly
      rows[#rows + 1] = { kind = "head", pid = p.pid, name = p.name, count = #shown, collapsed = collapsed }
      if not collapsed then
        for _, c in ipairs(shown) do
          rows[#rows + 1] = { kind = "who", who = c.who, pid = p.pid, d = c.d }
        end
      end
    end
  end
  return rows, nUniq, nOnline
end

function P.Refresh()
  if not panel or not panel:IsVisible() then return end
  local rows, nUniq, nOnline = buildRows()
  countText:SetText(BT.Lf("prof_count_line", nUniq, nOnline))
  favBtn:SetActive(view.favOnly)
  list:SetData(rows, true)
end
UI.OnRefresh(function() P.Refresh() end)

-- ---------------------------------------------------------------------------
--  Recipe detail window (materials + crafters of one recipe)
-- ---------------------------------------------------------------------------
local detail, detailList, detailRecipe
local requested = P.requested

local function itemName(id)
  if C_Item and C_Item.GetItemInfo then
    local name, link = C_Item.GetItemInfo(id)
    if name then return name, link end
    if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
  end
  return "Item " .. id, nil
end

local function detailData()
  local out = { { kind = "link" } }        -- (first row: Send link)
  if not detailRecipe then return out end
  local rid = detailRecipe.rid
  out[#out + 1] = { kind = "head", text = L.prof_materials }
  local rec = BT.db.recipes[rid]
  if rec then
    if rec.r == "" then
      out[#out + 1] = { kind = "note", text = L.prof_no_materials }
    else
      for id, qty in rec.r:gmatch("(%d+):(%d+)") do
        out[#out + 1] = { kind = "reagent", id = tonumber(id), qty = tonumber(qty) }
      end
    end
  else
    out[#out + 1] = { kind = "note", text = requested[rid] and L.prof_requesting or L.prof_no_materials }
  end
  out[#out + 1] = { kind = "head", text = L.prof_crafters }
  local cs = {}
  for _, c in ipairs(detailRecipe.crafters) do cs[#cs + 1] = c end
  table.sort(cs, function(a, b)
    local oa = BT.roster[a.name] and BT.roster[a.name].online or false
    local ob = BT.roster[b.name] and BT.roster[b.name].online or false
    if oa ~= ob then return oa end
    return a.name < b.name
  end)
  for _, c in ipairs(cs) do
    out[#out + 1] = { kind = "crafter", name = c.name, rank = c.rank }
  end
  return out
end

function P.RefreshDetail()
  if detail and detail:IsShown() then detailList:SetData(detailData(), true) end
end
BT.On("GET_ITEM_INFO_RECEIVED", function() P.RefreshDetail() end)

local function linkRecipe(rid)
  rid = rid or (detailRecipe and detailRecipe.rid)
  if not rid then return end
  local link = recipeLink(rid)
  if link then BT.LinkToChat(link) return end
  -- the item was not loaded yet: once more in a moment
  BT.After(0.4, function()
    local l = recipeLink(rid)
    if l then BT.LinkToChat(l) end
  end)
end

local function buildDetail()
  detail = UI.Window("BlacktideRecipeFrame", 480, 500, nil, { plaqueW = 300 })
  detail.title:SetText("")
  detail.hintFn = function() return L.hint_list end
  detail.icon = detail.content:CreateTexture(nil, "ARTWORK")
  detail.icon:SetSize(30, 30)
  detail.icon:SetPoint("TOPLEFT", 0, 0)
  detail.name = UI.Text(detail.content, "GameFontNormalLarge")
  detail.name:SetPoint("LEFT", detail.icon, "RIGHT", 8, 0)
  detail.name:SetTextColor(C.accent[1], C.accent[2], C.accent[3])

  detailList = UI.VList(detail.content, {
    rows = 12, rowH = 26, width = 440,
    cols = { { x = 32, w = 270 }, { x = 304, w = 120, justify = "RIGHT" } },
  })
  detailList.frame:SetPoint("TOPLEFT", 0, -42)
  detailList.canSelect = function(e) return e.kind == "reagent" or e.kind == "crafter" or e.kind == "link" end
  detailList.render = function(row, e)
    row.cols[1]:ClearAllPoints()
    if e.kind == "link" then                  -- "Send link" (also X), reachable with the controller
      row.cols[1]:SetPoint("LEFT", 6, 0)
      row.cols[1]:SetWidth(400)
      row.cols[1]:SetText("> " .. L.prof_link)
      row.cols[1]:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
    elseif e.kind == "head" then
      row.cols[1]:SetPoint("LEFT", 6, 0)
      row.cols[1]:SetText(e.text)
      row.cols[1]:SetTextColor(1, 0.82, 0)
    elseif e.kind == "note" then
      row.cols[1]:SetPoint("LEFT", 32, 0)
      row.cols[1]:SetWidth(400)
      row.cols[1]:SetText(e.text)
      row.cols[1]:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    elseif e.kind == "reagent" then
      row.cols[1]:SetPoint("LEFT", 32, 0)
      row.cols[1]:SetWidth(270)
      row.cols[1]:SetText((itemName(e.id)))
      row.cols[2]:SetText("x" .. e.qty)
      if C_Item and C_Item.GetItemIconByID then
        row.icon:SetTexture(C_Item.GetItemIconByID(e.id))
        row.icon:Show()
      end
    elseif e.kind == "crafter" then
      row.cols[1]:SetPoint("LEFT", 32, 0)
      row.cols[1]:SetWidth(270)
      local m = BT.roster[e.name]
      row.cols[1]:SetText(BT.ClassHex(m and m.class) .. BT.FullName(e.name) .. "|r")
      row.cols[2]:SetText((e.rank and e.rank > 0) and tostring(e.rank) or "")
      row.cols[1]:SetAlpha((m and m.online) and 1 or 0.45)
    end
  end
  local function activate(e)
    if e.kind == "link" then
      linkRecipe()
    elseif e.kind == "crafter" then
      BT.Players.OpenMenu(e.name)
    elseif e.kind == "reagent" then
      local _, link = itemName(e.id)
      if link then BT.LinkToChat(link) end
    end
  end
  detailList.onActivate = activate
  detailList.onClick = function(e) activate(e) end
  detailList.onAlt = function() linkRecipe() end
  detail.ctx.onAction = function(action)
    if action == "BACK" then detail:Hide() return end
    detailList:HandleAction(action)
  end

  detail.linkBtn = UI.Button(detail.content, 150, 24, "prof_link", function() linkRecipe() end)
  detail.linkBtn:SetPoint("TOPRIGHT", 0, -3)
end

function P.OpenDetail(entry)
  if not detail then buildDetail() end
  detailRecipe = entry
  detail.name:SetText(entry.name)
  detail.icon:SetTexture(recipeIcon(entry.rid))
  if not BT.db.recipes[entry.rid] then
    for _, c in ipairs(entry.crafters) do
      local m = BT.roster[c.name]
      if c.name ~= BT.me and m and m.online then
        requested[entry.rid] = true
        BT.Comms.Whisper(c.name, "X", entry.rid)
        break
      end
    end
  end
  detailList:SetData(detailData())
  detail:Show()
end

-- ---------------------------------------------------------------------------
--  Recipes of one crafter
-- ---------------------------------------------------------------------------
local rw, rwList, rwSearch
local rwWho, rwPid, rwFilter = nil, nil, ""

local function recipeEntries()
  local out = {}
  local d = BT.db.prof[rwWho] and BT.db.prof[rwWho][rwPid]
  if not d then return out end
  local prof = P.BuildIndex()[rwPid]
  for _, rid in ipairs(d.ids) do
    local name = recipeName(rid)
    if rwFilter == "" or name:lower():find(rwFilter, 1, true) then
      local r = prof and prof.recipes[rid]
      out[#out + 1] = { rid = rid, name = name, crafters = r and r.crafters or { { name = rwWho, rank = d.rank } } }
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

local function refreshRecipes()
  if rw and rw:IsShown() then rwList:SetData(recipeEntries(), true) end
end

local function buildRecipesWindow()
  rw = UI.Window("BlacktideRecipesFrame", 560, 540, nil, { plaqueW = 340 })
  rw.hintFn = function() return L.hint_list end

  rwSearch = UI.EditBox(rw.content, 220, 24)
  rwSearch:SetPoint("TOPRIGHT", 0, 0)
  UI.Placeholder(rwSearch, "prof_search_ph")
  rwSearch:SetScript("OnTextChanged", function(s)
    rwFilter = (s:GetText() or ""):lower()
    refreshRecipes()
  end)

  rwList = UI.VList(rw.content, {
    rows = 15, rowH = 26, width = 520,
    cols = { { x = 32, w = 400 } },
  })
  rwList.frame:SetPoint("TOPLEFT", 0, -34)
  rwList.render = function(row, e)
    local star = BT.db.favorites[e.rid] and "|cffffd100* |r" or ""
    row.cols[1]:SetText(star .. e.name)
    local ic = recipeIcon(e.rid)
    if ic then
      row.icon:SetTexture(ic)
      row.icon:Show()
    end
  end
  local function open(e) P.OpenDetail(e) end
  local function fav(e)
    if BT.db.favorites[e.rid] then BT.db.favorites[e.rid] = nil else BT.db.favorites[e.rid] = true end
    rwList:Refresh()
    P.Refresh()
  end
  rwList.onActivate = open
  rwList.onClick = function(e, idx, btn) if btn == "RightButton" then fav(e) else open(e) end end
  rwList.onAlt = fav
  rwList.onAlt2 = function() if rwWho then BT.Players.OpenMenu(rwWho) end end
  rw.ctx.onAction = function(action)
    if action == "BACK" then rw:Hide() return end
    rwList:HandleAction(action)
  end
end

function P.OpenRecipes(who, pid)
  if not rw then buildRecipesWindow() end
  rwWho, rwPid, rwFilter = who, pid, ""
  rwSearch:SetText("")
  local d = BT.db.prof[who] and BT.db.prof[who][pid]
  rw.title:SetText(BT.Lf("recipes_of", BT.FullName(who) .. " - " .. profName(pid, d and d.name)))
  rwList:SetData(recipeEntries())
  rw:Show()
end

-- ---------------------------------------------------------------------------
--  Panel
-- ---------------------------------------------------------------------------
local function toggleCollapsed(pid)
  BT.db.collapsed[pid] = (not BT.db.collapsed[pid]) or nil
  P.Refresh()
end

local function toggleFavCrafter(who)
  BT.db.favoriteCrafters[who] = (not BT.db.favoriteCrafters[who]) or nil
  P.Refresh()
end

function P.Build()
  panel = CreateFrame("Frame")

  local lbl = UI.Text(panel, "GameFontNormal", "search_label")
  lbl:SetPoint("TOPLEFT", 0, -8)
  lbl:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  search = UI.EditBox(panel, 340, 26)
  search:SetPoint("TOPLEFT", 64, -4)
  UI.Placeholder(search, "prof_search_ph")
  search:SetScript("OnTextChanged", function(s)
    view.search = (s:GetText() or ""):lower()
    P.Refresh()
  end)

  local refresh = UI.Button(panel, 110, 26, "refresh_btn", function() P.RequestSync() end)
  refresh:SetPoint("TOPRIGHT", 0, -4)
  favBtn = UI.Button(panel, 110, 26, "favorites_btn", function()
    view.favOnly = not view.favOnly
    P.Refresh()
  end)
  favBtn:SetPoint("RIGHT", refresh, "LEFT", -8, 0)

  local heads = { { "col_player", 44 }, { "col_skill", 290 }, { "col_makes", 398 } }
  for _, h in ipairs(heads) do
    local fs = UI.Text(panel, "GameFontNormalSmall", h[1])
    fs:SetPoint("TOPLEFT", h[2], -42)
    fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  end

  list = UI.VList(panel, {
    rows = 14, rowH = 24, width = 730,
    cols = { { x = 44, w = 212 }, { x = 262, w = 104, justify = "CENTER" }, { x = 380, w = 330 } },
    buildRow = function(r)
      -- online dot (the game's round green / grey indicators)
      r.dot = r:CreateTexture(nil, "ARTWORK")
      r.dot:SetSize(12, 12)
      r.dot:SetPoint("LEFT", 26, 0)
      -- skill bar: the game's status bar texture in gold, the number on it
      r.barBG = r:CreateTexture(nil, "ARTWORK")
      r.barBG:SetSize(104, 16)
      r.barBG:SetPoint("LEFT", 262, 0)
      r.barBG:SetColorTexture(0.06, 0.04, 0.02, 0.85)
      r.barFill = r:CreateTexture(nil, "ARTWORK", nil, 1)
      r.barFill:SetHeight(14)
      r.barFill:SetPoint("LEFT", r.barBG, "LEFT", 1, 0)
      r.barFill:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
      r.barFill:SetVertexColor(0.86, 0.66, 0.12, 1)
      r.barShine = r:CreateTexture(nil, "ARTWORK", nil, 2)
      r.barShine:SetPoint("TOPLEFT", r.barFill, "TOPLEFT", 0, 0)
      r.barShine:SetPoint("BOTTOMRIGHT", r.barFill, "RIGHT", 0, 0)
      r.barShine:SetColorTexture(1, 0.95, 0.6, 0.18)
      r.cols[2]:SetDrawLayer("OVERLAY", 3)
      r.cols[2]:SetFontObject("GameFontHighlightSmall")
      r.cols[2]:SetShadowOffset(1, -1)
      -- profession header: fold button + the profession's icon
      r.fold = r:CreateTexture(nil, "ARTWORK", nil, 2)
      r.fold:SetSize(14, 14)
      r.fold:SetPoint("LEFT", 4, 0)
    end,
  })
  list.frame:SetPoint("TOPLEFT", 0, -60)
  list.render = function(row, e)
    if e.kind == "head" then
      row.headBg:Show()
      row.headBg:SetColorTexture(0.42, 0.30, 0.08, 0.45)       -- a gold band, as the game's headers
      row.dot:Hide()
      row.barBG:Hide()
      row.barFill:Hide()
      row.barShine:Hide()
      row.fold:SetTexture(e.collapsed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
      row.fold:Show()
      row.icon:SetTexture(PROF_ICON[e.pid] or DEFAULT_PROF_ICON)
      row.icon:ClearAllPoints()
      row.icon:SetPoint("LEFT", 22, 0)
      row.icon:SetSize(18, 18)
      row.icon:Show()
      row.cols[1]:SetText(e.name)
      row.cols[1]:SetTextColor(1, 0.82, 0)
      row.cols[3]:SetJustifyH("RIGHT")
      row.cols[3]:SetText(BT.Lf("prof_crafters_count", e.count))
      row.cols[3]:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    else
      local m = BT.roster[e.who]
      local online = (m and m.online) or (e.who == BT.me)
      row.fold:Hide()
      row.dot:Show()
      row.dot:SetTexture(online and "Interface\\COMMON\\Indicator-Green" or "Interface\\COMMON\\Indicator-Gray")
      row.barBG:Show()
      row.barFill:Show()
      row.barShine:Show()
      local star = BT.db.favoriteCrafters[e.who] and "|cffffd100*|r " or ""
      -- online: class color; offline: grey (as the game's guild list)
      row.cols[1]:SetText(star .. (online and BT.ClassHex(m and m.class) or "|cff8c8c8c") .. BT.FullName(e.who) .. "|r")
      local rank, max = e.d.rank or 0, e.d.max or 0
      row.cols[2]:SetText(rank)
      local frac = (max > 0) and math.min(1, rank / max) or 0
      row.barFill:SetWidth(math.max(1, 102 * frac))
      row.cols[3]:SetJustifyH("LEFT")
      row.cols[3]:SetText(BT.db.notes[e.who] or "")
      row.cols[3]:SetTextColor(C.text[1], C.text[2], C.text[3])
      row.cols[1]:SetAlpha(1)
    end
  end
  local function activate(e)
    if e.kind == "head" then toggleCollapsed(e.pid) else P.OpenRecipes(e.who, e.pid) end
  end
  list.onActivate = activate
  list.onClick = function(e, idx, btn)
    if btn == "RightButton" and e.kind == "who" then BT.Players.OpenMenu(e.who) else activate(e) end
  end
  list.onAlt = function(e)
    if e.kind == "head" then toggleCollapsed(e.pid) else toggleFavCrafter(e.who) end
  end
  list.onAlt2 = function()
    view.favOnly = not view.favOnly
    P.Refresh()
  end

  -- footer: my note + counters + help
  local noteLbl = UI.Text(panel, "GameFontNormal", "my_note")
  noteLbl:SetPoint("BOTTOMLEFT", 0, 50)
  noteLbl:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  local noteHelp = UI.Text(panel, "GameFontHighlightSmall", "my_note_help")
  noteHelp:SetPoint("LEFT", noteLbl, "RIGHT", 8, 0)
  noteHelp:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  countText = UI.Text(panel, "GameFontHighlightSmall")
  countText:SetPoint("BOTTOMRIGHT", 0, 52)
  countText:SetTextColor(C.accent[1], C.accent[2], C.accent[3])

  noteBox = UI.EditBox(panel, 730, 26)
  noteBox:SetPoint("BOTTOMLEFT", 0, 20)
  noteBox:SetMaxLetters(60)
  noteBox:SetScript("OnEnterPressed", function(s)
    s:ClearFocus()
    BT.db.notes[BT.me] = s:GetText() or ""
    BT.Comms.Broadcast("N", BT.db.notes[BT.me])
    P.Refresh()
  end)

  local help = UI.Text(panel, "GameFontHighlightSmall", "prof_help")
  help:SetPoint("BOTTOMLEFT", 0, 2)
  help:SetWidth(730)
  help:SetJustifyH("LEFT")
  help:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  panel.OnShowTab = function()
    BT.RequestRoster()
    noteBox:SetText(BT.db.notes[BT.me] or "")
    P.Refresh()
  end
  panel.onAction = function(action) list:HandleAction(action) end
  panel.hintKey = "hint_professions"
  return panel
end

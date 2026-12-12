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
    BT.Alerts.ProfessionReached(pid,BT.Alerts.PROF_MASTER)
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
--  Whose guild each crafter is in (BT.db.profGuild[name] = guild name).
--  The saved data is shared by all the characters of an account: the list
--  heard on a Blacktide character must survive a login on a character of the
--  Company's other guild (and the other way round), so a crafter is only
--  forgotten when THEIR guild's roster no longer has them.
-- ---------------------------------------------------------------------------
local function owners()
  BT.db.profGuild = BT.db.profGuild or {}
  return BT.db.profGuild
end
P.Owners = owners

-- the Company's other guild a player is in, by the roster its officers shared
-- (Fleet.lua); nil when not known
local function companyGuildOf(name)
  if type(BT.Fleet) ~= "table" or not BT.Fleet.Member or not (BT.HasSisterGuild and BT.HasSisterGuild()) then return nil end
  for _, cfg in pairs((BT.Config and BT.Config.guilds) or {}) do
    local g = cfg.displayName
    if g and BT.IsSisterGuild(g) and BT.Fleet.Member(g, name) == true then return g end
  end
end
P.CompanyGuildOf = companyGuildOf

-- who may tell me their professions: a guildmate; or, answering my own
-- request on the Company channel, a member of the Company's other guild
local askedCompany = -1000
local function sourceGuild(sender, dist)
  if dist == "GUILD" or BT.roster[sender] then return BT.GuildName() end
  if dist == "WHISPER" and GetTime() - askedCompany < 180 then return companyGuildOf(sender) end
end

-- ---------------------------------------------------------------------------
--  Receiving other members' data
-- ---------------------------------------------------------------------------
BT.Comms.On("P", function(sender, dist, gk, pid, rank, max, name, idx, ids)
  local from = sourceGuild(sender, dist)
  if not from then return end
  owners()[sender] = from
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
    BT.Alerts.AnnounceProfession(sender, profName(pid, name), BT.Alerts.PROF_MASTER,pid)
  end
  for s in ids:gmatch("%d+") do
    if #d.ids >= 1000 then break end             -- (no profession has that many recipes)
    d.ids[#d.ids + 1] = tonumber(s)
  end
  P.Refresh()
end)

BT.Comms.On("N", function(sender, dist, gk, note)
  local from = sourceGuild(sender, dist)
  if not from then return end
  owners()[sender] = from
  BT.db.notes[sender] = BT.Security.CleanText(note, 60)
  P.Refresh()
end)

-- "refresh" request: members answer to the requester only (no guild-wide flood).
-- A guildmate asks on the guild channel; a member of the Company's other
-- guild asks on the Company channel (verified there), answered by whisper.
BT.Comms.On("PS", function(sender, dist, gk)
  if dist == "CHANNEL" then
    local C = BT.Comms
    if C.fromChannel ~= "fleet" or C.fromVerified ~= true or C.fromOwn ~= false
      or not BT.IsSisterGuild(C.fromGuild) then return end
  elseif not BT.roster[sender] then return end
  -- (one refresh per asker every 2 minutes: every member answers it)
  if not BT.Security.Allow("prof_sync", sender, 120) then return end
  BT.After(1 + math.random() * 6, function()
    sendMine(sender)
    sendNote(sender)
  end)
end)

-- the Company's other guild: asked when the Workshop opens (at most every
-- 10 minutes) and on Refresh; its members answer me by whisper
local lastCompanyAsk = -1000
local function askCompany(force)
  if not (BT.HasSisterGuild and BT.HasSisterGuild()) then return end
  if not force and GetTime() - lastCompanyAsk < 600 then return end
  lastCompanyAsk = GetTime()
  if BT.Comms.Fleet("PS") then askedCompany = GetTime() end
end
P.AskCompany = askCompany

function P.RequestSync()
  BT.RequestRoster(true)
  BT.Comms.Broadcast("PS")
  askCompany(true)
  sendMine()
  sendNote()
end

-- Forget crafters who left: only those of the guild whose roster I'm reading
-- (members of the Company's other guild when the roster its officers shared
-- no longer has them). Data from before 1.3.12 has no guild: it takes the
-- guild of the first roster that has the player, and is dropped after 60
-- days if none does.
local KEEP_UNKNOWN = 60 * 86400
local function newest(t)
  local n = 0
  for _, d in pairs(t) do if type(d) == "table" and (d.t or 0) > n then n = d.t end end
  return n
end
function P.Prune()
  if (BT.rosterCount or 0) < 1 then return end
  local here, own = BT.GuildName(), owners()
  if not here then return end
  local now = time()
  for who, t in pairs(BT.db.prof) do
    local g = own[who]
    if BT.roster[who] then
      own[who] = here
    elseif who ~= BT.me then
      local gone
      if g == nil then gone = now - newest(t) > KEEP_UNKNOWN
      elseif BT.SameGuild(g, here) then gone = true
      elseif BT.IsSisterGuild(g) and type(BT.Fleet) == "table" and BT.Fleet.Member then gone = BT.Fleet.Member(g, who) == false
      end
      if gone then BT.db.prof[who], own[who] = nil, nil end
    end
  end
  if BT.me then own[BT.me] = here end
end
BT.On("GUILD_ROSTER_UPDATE", function() P.Prune() end)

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
-- shown: me, my guildmates, and crafters of the Company's other guild
local function memberKnown(who)
  if who == BT.me or BT.roster[who] then return true end
  local g = owners()[who]
  if g and BT.IsSisterGuild(g) then return true end
  if (BT.rosterCount or 0) == 0 then return g == nil or BT.SameGuild(g, BT.GuildName()) end
  return false
end
P.Shown = memberKnown

-- a crafter of the Company's other guild: its tag after the name
local function guildTag(who)
  if BT.roster[who] or who == BT.me then return "" end
  local g = owners()[who]
  if not (g and BT.IsSisterGuild(g)) then return "" end
  local hex = BT.Network and BT.Network.AllyColor and BT.Network.AllyColor(g) or "978f9a"
  return " |cff" .. hex .. "[" .. g .. "]|r"
end
P.GuildTag = guildTag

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

local function crafterIdentityMatches(who, profMatch, q)
  if q == "" or profMatch or who:lower():find(q, 1, true) then return true end
  local note = BT.db.notes[who]
  return note ~= nil and note:lower():find(q, 1, true) ~= nil
end

local function crafterMatches(who, d, profMatch, q)
  if crafterIdentityMatches(who, profMatch, q) then return true end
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

-- The Workshop presenter is built below. Its data remains the existing guild
-- index; refreshing does not send messages or change recipe ownership.
local refreshWorkshop
function P.Refresh()
  if not panel or not panel:IsVisible() or not refreshWorkshop then return end
  refreshWorkshop()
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
  detail.name = UI.Text(detail.content, BT.Font("GameFontNormalLarge"))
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
      row.cols[1]:SetTextColor(unpack(UI.colors.accent))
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
      row.cols[1]:SetText(BT.FullName(e.name,BT.ClassHex(m and m.class)) .. guildTag(e.name))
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
    local star = BT.db.favorites[e.rid] and "|cffe3d8c4* |r" or ""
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
  local mode, zone, barIndex = "artisans", 1, 1
  local chosenProf, chosenCrafter, chosenRecipe
  local professions, middle, right, bars = nil, nil, nil, {}
  local titleMid, titleRight, profile, profileNote
  local artisanBtn, recipesBtn
  local function header(x, key)
    local fs = UI.Text(panel, BT.Font("GameFontNormalSmall"), key)
    fs:SetPoint("TOPLEFT", x, -70)
    fs:SetTextColor(unpack(C.accent))
    return fs
  end
  local function selectIndex(vlist, data, field, wanted)
    local idx = 1
    for i, entry in ipairs(data) do if entry[field] == wanted then idx = i; break end end
    local old = vlist.data[vlist.sel]
    local changed = not old or not data[idx] or old[field] ~= data[idx][field]
    vlist.sel = idx
    vlist:SetData(data, true)
    if changed and #data > 0 then vlist:EnsureVisible(); vlist:Refresh() end
    return data[idx]
  end
  local function setZone(n)
    zone = n
    for i, b in ipairs(bars) do b:SetFocused(zone == 0 and barIndex == i) end
    for i, v in ipairs({professions, middle, right}) do
      v.showSel = zone == i
      v:Refresh()
    end
  end
  local function setMode(m)
    mode = m
    chosenCrafter, chosenRecipe = nil, nil
    artisanBtn:SetActive(m == "artisans")
    recipesBtn:SetActive(m == "recipes")
    P.Refresh()
  end
  artisanBtn = UI.Button(panel, 132, 26, "workshop_artisans", function() setMode("artisans") end)
  artisanBtn:SetPoint("TOPLEFT", 0, 0)
  recipesBtn = UI.Button(panel, 132, 26, "workshop_recipes", function() setMode("recipes") end)
  recipesBtn:SetPoint("LEFT", artisanBtn, "RIGHT", 6, 0)
  artisanBtn:SetActive(true)
  local refresh = UI.Button(panel, 110, 26, "refresh_btn", function() P.RequestSync() end)
  refresh:SetPoint("TOPRIGHT", 0, 0)
  favBtn = UI.Button(panel, 110, 26, "favorites_btn", function() view.favOnly = not view.favOnly; P.Refresh() end)
  favBtn:SetPoint("RIGHT", refresh, "LEFT", -6, 0)
  search = UI.EditBox(panel, 430, 26)
  search:SetPoint("TOPLEFT", 0, -34)
  UI.Placeholder(search, "prof_search_ph")
  search:SetScript("OnTextChanged", function(s)
    view.search = (s:GetText() or ""):lower()
    P.Refresh()
  end)
  countText = UI.Text(panel, BT.Font("GameFontHighlightSmall"))
  countText:SetPoint("TOPRIGHT", 0, -42)
  bars = { artisanBtn, recipesBtn, refresh, favBtn, search }
  for _, b in ipairs(bars) do UI.AddFocus(b, 2) end
  header(4, "workshop_professions")
  titleMid = header(177, "workshop_artisans")
  titleRight = header(416, "workshop_recipes")

  local function pane(x, w)
    local f = UI.Box(panel, {0.10,0.064,0.04,0.84}, C.borderDim)
    f:SetPoint("TOPLEFT", x, -88)
    f:SetSize(w, 324)
    return f
  end
  local leftPane, midPane, rightPane = pane(0, 170), pane(174, 236), pane(414, 326)
  professions = UI.VList(leftPane, { rows = 10, rowH = 32, width = 168,
    cols = {{x=35,w=119,font=BT.Font("GameFontHighlightSmall")}} })
  professions.frame:SetPoint("TOPLEFT", 1, -1)
  professions.render = function(row, e)
    row.icon:SetTexture(PROF_ICON[e.pid] or DEFAULT_PROF_ICON)
    row.icon:Show()
    row.cols[1]:SetText(e.name .. " (" .. #e.members .. ")")
    row.cols[1]:SetTextColor(unpack(C.accent))
  end
  local function buildCraftRow(row)
    row.online = row:CreateTexture(nil,"OVERLAY",nil,1)
    row.online:SetSize(10,10)
    row.online:SetPoint("BOTTOMRIGHT",row.icon,"BOTTOMRIGHT",0,0)
    row.skillBg = row:CreateTexture(nil,"ARTWORK",nil,1)
    row.skillBg:SetPoint("TOPLEFT",row.cols[2],"TOPLEFT",-1,2)
    row.skillBg:SetPoint("BOTTOMRIGHT",row.cols[2],"BOTTOMRIGHT",1,-2)
    row.skillBg:SetColorTexture(unpack(UI.colors.field))
    row.skillFill = row:CreateTexture(nil,"ARTWORK",nil,2)
    row.skillFill:SetPoint("TOPLEFT",row.skillBg,"TOPLEFT",1,-1)
    row.skillFill:SetPoint("BOTTOMLEFT",row.skillBg,"BOTTOMLEFT",1,1)
    row.skillFill:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    row.skillFill:SetVertexColor(0.54,0.50,0.44,1)   -- muted bone (the website's --gold-dim)
  end
  middle = UI.VList(midPane, { rows = 10, rowH = 32, width = 234,
    cols = {{x=32,w=138,font=BT.Font("GameFontHighlightSmall")},{x=171,w=47,justify="CENTER",font=BT.Font("GameFontHighlightSmall")}}, buildRow=buildCraftRow })
  middle.frame:SetPoint("TOPLEFT", 1, -1)
  local function crafterText(row, e)
    local m = BT.roster[e.who]
    if not (m and BT.SetClassIcon(row.icon,m.class)) then
      row.icon:SetTexture(PROF_ICON[chosenProf] or DEFAULT_PROF_ICON)
      row.icon:SetTexCoord(0,1,0,1)
    end
    row.icon:Show()
    row.online:SetTexture((m and m.online or e.who == BT.me) and "Interface\\COMMON\\Indicator-Green" or "Interface\\COMMON\\Indicator-Gray")
    row.online:Show()
    row.skillBg:Show(); row.skillFill:Show()
    local max = e.d.max or 0
    row.skillFill:SetWidth(math.max(1,(row.cols[2]:GetWidth()-2)*(max>0 and math.min(1,(e.d.rank or 0)/max) or 0)))
    row.cols[1]:SetText((BT.db.favoriteCrafters[e.who] and "|cffe3d8c4*|r " or "") .. BT.FullName(e.who,BT.ClassHex(m and m.class)) .. guildTag(e.who))
    row.cols[2]:SetText(tostring(e.d.rank or 0))
  end
  local function recipeText(row, e)
    row.online:Hide(); row.skillBg:Hide(); row.skillFill:Hide()
    local ic = recipeIcon(e.rid)
    if ic then row.icon:SetTexCoord(0,1,0,1); row.icon:SetTexture(ic); row.icon:Show() end
    row.cols[1]:SetText((BT.db.favorites[e.rid] and "|cffe3d8c4*|r " or "") .. e.name)
    if row.cols[2] then row.cols[2]:SetText(tostring(#e.crafters)) end
  end
  middle.render = function(row, e) if mode == "artisans" then crafterText(row, e) else recipeText(row, e) end end

  profile = UI.Text(rightPane, BT.Font("GameFontNormal"))
  profile:SetPoint("TOPLEFT", 8, -8)
  profile:SetPoint("RIGHT", -8, 0)
  profile:SetJustifyH("LEFT")
  profileNote = UI.Text(rightPane, BT.Font("GameFontHighlightSmall"))
  profileNote:SetPoint("TOPLEFT", 8, -31)
  profileNote:SetPoint("RIGHT", -8, 0)
  profileNote:SetJustifyH("LEFT")
  profileNote:SetWordWrap(false)
  right = UI.VList(rightPane, { rows = 10, rowH = 26, width = 324,
    cols = {{x=28,w=235,font=BT.Font("GameFontHighlightSmall")},{x=266,w=41,justify="CENTER",font=BT.Font("GameFontHighlightSmall")}}, buildRow=buildCraftRow })
  right.frame:SetPoint("TOPLEFT", 1, -60)
  right.render = function(row, e)
    if mode == "artisans" then recipeText(row, e) else crafterText(row, e) end
  end

  local function pickProfession(e)
    if not e then return end
    if chosenProf ~= e.pid then chosenCrafter, chosenRecipe = nil, nil end
    chosenProf = e.pid
    P.Refresh()
  end
  local function pickMiddle(e)
    if not e then return end
    if mode == "artisans" then chosenCrafter = e.who else chosenRecipe = e.rid end
    P.Refresh()
  end
  local function openMiddle(e)
    pickMiddle(e)
    if mode == "recipes" and e then P.OpenDetail(e) else setZone(3) end
  end
  local function flipRecipe(e)
    if not e then return end
    BT.db.favorites[e.rid] = not BT.db.favorites[e.rid] or nil
    P.Refresh()
  end
  professions.onSelect = pickProfession
  professions.onActivate = function(e) pickProfession(e); setZone(2) end
  professions.onClick = function(e) setZone(1); pickProfession(e) end
  middle.onSelect = pickMiddle
  middle.onActivate = openMiddle
  middle.onClick = function(e, _, btn)
    setZone(2); pickMiddle(e)
    if btn == "RightButton" then
      if mode == "artisans" then BT.Players.OpenMenu(e.who) else P.OpenDetail(e) end
    end
  end
  middle.onAlt = function(e) if mode == "artisans" then toggleFavCrafter(e.who) else flipRecipe(e) end end
  right.onSelect = function(e)
    if mode == "artisans" then chosenRecipe = e.rid else chosenCrafter = e.who end
  end
  right.onActivate = function(e)
    if mode == "artisans" then P.OpenDetail(e) else BT.Players.OpenMenu(e.who) end
  end
  right.onClick = function(e, _, btn)
    right.onSelect(e); setZone(3)
    if btn == "RightButton" and mode == "artisans" then flipRecipe(e) else right.onActivate(e) end
  end
  right.onAlt = function(e) if mode == "artisans" then flipRecipe(e) else toggleFavCrafter(e.who) end end

  refreshWorkshop = function()
    local rows, n, online = buildRows()
    local groups = {}
    -- buildRows honours favorites/search; folded headers are a legacy UI
    -- preference, so use the same matching predicates without collapsing.
    local by = {}
    for who, t in pairs(BT.db.prof) do
      if memberKnown(who) then
        for pid, d in pairs(t) do
          if not GATHERING[pid] then
            local name = profName(pid, d.name)
            local matches = view.search ~= "" and name:lower():find(view.search, 1, true) ~= nil
            if crafterMatches(who, d, matches, view.search) and (not view.favOnly or isFavoriteCrafter(who, d)) then
              local g = by[pid]
              if not g then g = {pid=pid,name=name,members={}}; by[pid]=g; groups[#groups+1]=g end
              g.members[#g.members+1] = {who=who,d=d}
            end
          end
        end
      end
    end
    table.sort(groups, function(a,b) return a.name < b.name end)
    for _,g in ipairs(groups) do
      table.sort(g.members,function(a,b) if a.d.rank ~= b.d.rank then return (a.d.rank or 0) > (b.d.rank or 0) end return a.who < b.who end)
    end
    local g = selectIndex(professions, groups, "pid", chosenProf)
    chosenProf = g and g.pid
    local index = P.BuildIndex()
    local recipeMap = g and index[g.pid] and index[g.pid].recipes or {}
    local recipes, members = {}, g and g.members or {}
    local function addRecipe(rid)
      local r = recipeMap[rid]
      if r then recipes[#recipes+1] = {rid=rid,name=recipeName(rid),crafters=r.crafters} end
    end
    titleMid:SetText(mode == "artisans" and L.workshop_artisans or L.workshop_recipes)
    titleRight:SetText(mode == "artisans" and L.workshop_recipes or L.workshop_artisans)
    if mode == "artisans" then
      local selected = selectIndex(middle, members, "who", chosenCrafter)
      chosenCrafter = selected and selected.who
      if selected then
        profile:SetText(BT.FullName(selected.who,BT.ClassHex(BT.roster[selected.who] and BT.roster[selected.who].class)) .. guildTag(selected.who) .. "  " .. (selected.d.rank or 0) .. "/" .. (selected.d.max or 0))
        profileNote:SetText(BT.db.notes[selected.who] or "")
        local q = view.search
        local profMatch = q ~= "" and g.name:lower():find(q,1,true) ~= nil
        local showAll = crafterIdentityMatches(selected.who, profMatch, q)
        for _,rid in ipairs(selected.d.ids) do
          if showAll or recipeName(rid):lower():find(q,1,true) then addRecipe(rid) end
        end
      else profile:SetText(L.workshop_no_results); profileNote:SetText("") end
      table.sort(recipes,function(a,b) return a.name < b.name end)
      local r = selectIndex(right, recipes, "rid", chosenRecipe)
      chosenRecipe = r and r.rid
    else
      for rid in pairs(recipeMap) do
        local name = recipeName(rid)
        if (view.search == "" or name:lower():find(view.search,1,true) or (g and g.name:lower():find(view.search,1,true))) and (not view.favOnly or BT.db.favorites[rid]) then addRecipe(rid) end
      end
      table.sort(recipes,function(a,b) return a.name < b.name end)
      local selected = selectIndex(middle, recipes, "rid", chosenRecipe)
      chosenRecipe = selected and selected.rid
      local crafters = {}
      if selected then
        profile:SetText(selected.name)
        profileNote:SetText(BT.Lf("prof_crafters_count", #selected.crafters))
        for _,c in ipairs(selected.crafters) do
          local d = BT.db.prof[c.name] and BT.db.prof[c.name][g.pid]
          if d then crafters[#crafters+1] = {who=c.name,d=d} end
        end
        table.sort(crafters,function(a,b) return a.who < b.who end)
      else profile:SetText(L.workshop_no_results); profileNote:SetText("") end
      local r = selectIndex(right,crafters,"who",chosenCrafter)
      chosenCrafter = r and r.who
    end
    countText:SetText(BT.Lf("prof_count_line",n,online))
    favBtn:SetActive(view.favOnly)
    setZone(zone)
  end

  local noteLbl = UI.Text(panel, BT.Font("GameFontNormal"), "my_note")
  noteLbl:SetPoint("BOTTOMLEFT",0,50)
  local noteHelp = UI.Text(panel,BT.Font("GameFontHighlightSmall"),"my_note_help")
  noteHelp:SetPoint("LEFT",noteLbl,"RIGHT",8,0)
  noteBox = UI.EditBox(panel, 740, 26)
  noteBox:SetPoint("BOTTOMLEFT",0,20)
  noteBox:SetMaxLetters(60)
  noteBox:SetScript("OnEnterPressed",function(s)
    s:ClearFocus()
    BT.db.notes[BT.me] = s:GetText() or ""
    BT.Comms.Broadcast("N",BT.db.notes[BT.me])
    P.Refresh()
  end)
  local help = UI.Text(panel,BT.Font("GameFontHighlightSmall"),"workshop_help")
  help:SetPoint("BOTTOMLEFT",0,1)
  help:SetWidth(620)
  help:SetJustifyH("LEFT")
  bars[#bars+1]=noteBox; UI.AddFocus(noteBox,2)
  panel.OnShowTab = function()
    BT.RequestRoster()
    askCompany()                      -- (the Company's other guild, at most every 10 minutes)
    noteBox:SetText(BT.db.notes[BT.me] or "")
    P.Refresh()
  end
  panel.onAction = function(action)
    if action == "ALT2" then view.favOnly = not view.favOnly; P.Refresh(); return end
    if zone == 0 then
      if action == "LEFT" then barIndex = math.max(1,barIndex-1)
      elseif action == "RIGHT" then barIndex = math.min(#bars,barIndex+1)
      elseif action == "DOWN" then setZone(1); return
      elseif action == "ACCEPT" then
        local b=bars[barIndex]
        if b == search or b == noteBox then b:SetFocus() else b:Click() end
      end
      setZone(0); return
    end
    local v=({professions,middle,right})[zone]
    if action == "LEFT" then setZone(math.max(0,zone-1))
    elseif action == "RIGHT" then setZone(math.min(3,zone+1))
    elseif action == "UP" and v.sel == 1 then setZone(0)
    else v:HandleAction(action) end
  end
  panel.hintKey = "hint_workshop"
  return panel
end

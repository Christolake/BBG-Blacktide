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
-- Not listed in the Workshop: the gathering skills (Mining, Herbalism, Skinning,
-- Fishing) and Poisons (a rogue's class skill, not a profession; 40)
local GATHERING = { [186] = true, [182] = true, [393] = true, [356] = true, [40] = true }
function P.IsGathering(pid) return GATHERING[tonumber(pid) or 0] == true end
-- (Poisons by its name too, in case a client gives it another id)
local POISONS = { poisons = true, venenos = true, poisoning = true }
local function hidden(pid, d)
  return GATHERING[pid] or (type(d) == "table" and type(d.name) == "string" and POISONS[d.name:lower()]) or false
end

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

-- The recipe's name in the colour of what it makes (grey, white, green, blue,
-- purple, orange). Enchants and anything that makes no item keep the list's
-- own colour; an item the game hasn't loaded yet is asked for, and the lists
-- redraw when it arrives (GET_ITEM_INFO_RECEIVED).
local function itemQuality(itemID)
  if C_Item and C_Item.GetItemQualityByID then
    local ok, q = pcall(C_Item.GetItemQualityByID, itemID)
    if ok and type(q) == "number" then return q end
  end
  if GetItemInfo then
    local ok, _, _, q = pcall(GetItemInfo, itemID)
    if ok and type(q) == "number" then return q end
  end
  if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
end
local function qualityHex(q)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  if c and type(c.hex) == "string" then return c.hex end
  if C_Item and C_Item.GetItemQualityColor then
    local ok, _, _, _, hex = pcall(C_Item.GetItemQualityColor, q)
    if ok and type(hex) == "string" then return "|c" .. hex end
  end
end
local function coloredName(rid, name)
  name = name or recipeName(rid)
  if not BT.db.recipes[rid] and cacheRecipe then pcall(cacheRecipe, rid) end
  local rec = BT.db.recipes[rid]
  local q = rec and (rec.out or 0) > 0 and itemQuality(rec.out)
  local hex = q and qualityHex(q)
  return hex and (hex .. name .. "|r") or name
end
P.ColoredName = coloredName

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

-- Only reconcile known primary skill lines. Secondary skills and custom
-- professions cannot be inferred from the two primary slots.
local primary = { [164]=true, [165]=true, [171]=true, [182]=true, [186]=true,
  [197]=true, [202]=true, [333]=true, [393]=true, [755]=true, [773]=true }
local sessionRanks = {}
local function primarySlots()
  if not (GetProfessions and GetProfessionInfo) then return end
  local ok, first, second = pcall(GetProfessions)
  if not ok or (not first and not second) then return end
  local slots = {}
  for i=1,2 do
    local slot = select(i, first, second)
    if slot then
      local read, _, _, _, _, _, _, id = pcall(GetProfessionInfo, slot)
      if not read or not primary[id] then return end
      slots[#slots+1] = id
    end
  end
  if slots[1] == slots[2] then return end
  return slots
end

local function reconcile(who, a, b)
  local saved = BT.db.prof[who]
  if not saved then return end
  local changed = false
  for id in pairs(saved) do
    if primary[id] and id ~= a and id ~= b then
      saved[id] = nil
      if who == BT.me then sessionRanks[id] = nil end
      changed = true
    end
  end
  if changed then P.Refresh() end
end

local function sendMine(target)
  local function send(...)
    if target then BT.Comms.Whisper(target, ...) else BT.Comms.Broadcast(...) end
  end
  local slots = primarySlots()
  if slots then
    reconcile(BT.me, slots[1], slots[2])
    -- Older clients reject pid zero. Send even without any cached recipes.
    send("P", 0, 0, 0, "primary1", 1, table.concat(slots, ","))
  end
  local mine = BT.db.prof[BT.me]
  if not mine then return end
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

-- Saved ranks can predate this login. Only compare scans from this session.
local function scan()
  local TS = C_TradeSkillUI
  if not (TS and TS.GetBaseProfessionInfo and TS.GetAllRecipeIDs and TS.GetRecipeInfo) then
    P.apiMissing = true
    return
  end
  for _, key in ipairs({"IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillNPCCrafting"}) do
    if TS[key] then
      local read, foreign = pcall(TS[key])
      if not read or foreign then return end
    end
  end
  local ok, info = pcall(TS.GetBaseProfessionInfo)
  if not ok or type(info) ~= "table" then return end
  local pid = info.professionID
  if not pid or pid == 0 or hidden(pid, { name = info.professionName }) then return end
  local slots = primarySlots()
  if slots and primary[pid] and pid ~= slots[1] and pid ~= slots[2] then return end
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
  local rank=info.skillLevel
  if type(rank)=="number" and rank>0 then
    local previous=sessionRanks[pid]
    sessionRanks[pid]=rank
    if previous and previous<BT.Alerts.PROF_MASTER and rank>=BT.Alerts.PROF_MASTER then
      BT.Alerts.ProfessionReached(pid,BT.Alerts.PROF_MASTER)
    end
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
-- (Company.lua); nil when not known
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
  if pid == 0 and name == "primary1" and idx == 1 then
    if sender == BT.me or type(ids) ~= "string" then return end
    local a, b = ids:match("^(%d%d%d),(%d%d%d)$")
    a, b = tonumber(a or ids:match("^(%d%d%d)$")), tonumber(b)
    if primary[a] and (not b or (primary[b] and b ~= a)) then
      reconcile(sender, a, b)
    end
    return
  end
  -- sane values only (a modified addon could send anything)
  if pid < 1 or pid > 100000 or idx < 1 or idx > 60 then return end
  if GATHERING[pid] then return end                           -- (an older version sending a gathering one)
  name = BT.Security.CleanText(name, 40)
  local t = BT.db.prof[sender]
  if not t then t = {}; BT.db.prof[sender] = t end
  local d = t[pid]
  if idx == 1 or not d then
    d = { ids = {} }
    t[pid] = d
  end
  d.rank = math.max(0, math.min(tonumber(rank) or 0, 1000))
  d.max = math.max(0, math.min(tonumber(max) or 0, 1000))
  d.name, d.t = name, time()
  -- P carries recipes on login and refresh. Only PM reports a live milestone.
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
        if not hidden(pid, d) then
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
        if not hidden(pid, d) then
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

-- Crafting Orders. Only the requester publishes revisions. A claim is
-- provisional until the requester's client echoes the assigned artisan.
local Orders={}
P.Orders=Orders
local ttl=48*3600
local redraw
local function book()
  local db=BT.db
  if not db or not BT.me or not BT.GuildName() then return end
  local scope=BT.Identity()
  db.craftingOrders=db.craftingOrders or {}
  local b=db.craftingOrders[scope] or {}
  db.craftingOrders[scope]=b
  local now=BT.Now()
  for k,o in pairs(b) do
    if now-o.at>=ttl or o.at>now+60 then b[k]=nil end
  end
  return b
end
local function orderKey(owner,at) return owner.."#"..at end
local function total(base,tip,mode)
  return base+(mode=="pct" and math.floor(base*tip/100+.5) or tip)
end
Orders.Total=total
function Orders.Estimate(rid,qty,mats)
  local api=Auctionator and Auctionator.API and Auctionator.API.v1
  local rec=BT.db.recipes and BT.db.recipes[rid]
  if not api or not api.GetAuctionPriceByItemID or not rec then return end
  local function price(id)
    if not id or id<=0 then return end
    local ok,n=pcall(api.GetAuctionPriceByItemID,"Blacktide",id)
    if ok and type(n)=="number" and n>0 then return n end
  end
  local cost=price(rec.out)
  local source="item"
  if not cost and mats=="artisan" and rec.r and rec.r~="" then
    cost=0;source="reagents"
    for id,n in rec.r:gmatch("(%d+):(%d+)") do
      local unit=price(tonumber(id))
      if not unit then return end
      cost=cost+unit*tonumber(n)
    end
  end
  if cost and cost>0 then return math.ceil(cost*qty/100),source end
end
local function money(fee)
  return ("%d|TInterface\\MoneyFrame\\UI-GoldIcon:13|t %02d|TInterface\\MoneyFrame\\UI-SilverIcon:13|t"):format(math.floor(fee/100),fee%100)
end
local function notify(o,who,declined)
  local key=orderKey(o.owner,o.at)
  local unread=Orders.unread or {}
  Orders.unread=unread
  unread[key]=true
  local n=0
  for _ in pairs(unread) do n=n+1 end
  if BT.Main then BT.Main.SetTabAlert("professions",n) end
  local price=("%dg %02ds"):format(math.floor(o.fee/100),o.fee%100)
  local text=who.." · "..recipeName(o.rid).." ×"..o.qty.." · "..L["order_"..o.state].." · "..price
  if o.state=="offered" then
    text=string.format(L.order_proposal,who,recipeName(o.rid),o.qty,price)
  elseif declined then text=who.." · "..recipeName(o.rid).." · "..L.order_rejected end
  if BT.Alerts then BT.Alerts.Push({title=L.order_title,text=text,icon=recipeIcon(o.rid)})
  else BT.Print(text) end
end
local function publish(o)
  if o.mode then
    BT.Comms.Broadcast("WOD2",o.at,o.rev,o.rid,o.qty,o.tip,o.mats,o.state,o.worker or "-",o.mode,o.base)
  else
    BT.Comms.Broadcast("WOD",o.at,o.rev,o.rid,o.qty,o.fee,o.mats,o.state,o.worker or "-")
  end
end
local function changedOrder(o)
  o.rev=o.rev+1
  publish(o)
  if redraw then redraw() end
end
local function countOrders(b,owner)
  local n=0
  for _,o in pairs(b) do if o.owner==owner then n=n+1 end end
  return n
end
local function integer(v,lo,hi)
  local n=tonumber(v)
  if n and n>=lo and n<=hi and n==math.floor(n) then return n end
end
function Orders.Post(rid,qty,fee,mats,mode)
  if mode and mode~="flat" and mode~="pct" then return end
  if mode=="pct" and not integer(fee,0,100) then return end
  local b=book()
  if not b or not integer(rid,1,10000000) or not integer(qty,1,200)
    or not integer(fee,0,9999999) or (mats~="buyer" and mats~="artisan") then return end
  local at=BT.Now()
  local key=orderKey(BT.me,at)
  if b[key] or countOrders(b,BT.me)>=10 then return end
  local o={owner=BT.me,at=at,rev=0,rid=rid,qty=qty,fee=fee,mats=mats,state="open"}
  if mode then o.mode=mode;o.tip=fee;o.base=0;o.fee=total(0,fee,mode) end
  b[key]=o
  changedOrder(o)
  return o
end
local function artisanAction(o,who,action,base)
  if who==o.owner then return end
  if action=="bid" and o.mode and (o.state=="open" or (o.state=="offered" and o.worker==who)) then
    base=integer(base,0,9999999)
    if not base or (o.worker and base==o.base) or (o.lastBid and BT.Now()-o.lastBid<5) then return end
    o.lastBid=BT.Now()
    o.state="offered";o.worker=who;o.base=base;o.fee=total(base,o.tip,o.mode)
  elseif action=="take" and not o.mode and o.state=="open" then o.worker=who;o.state="taken"
  elseif action=="release" and o.worker==who and (o.state=="taken" or o.state=="offered") then
    o.worker=nil;o.state="open"
    if o.mode then o.base=0;o.fee=total(0,o.tip,o.mode) end
  elseif action=="deliver" and o.worker==who and o.state=="taken" then o.state="ready"
  else return end
  changedOrder(o)
  if o.mode then notify(o,who) end
end
function Orders.Action(o,action,base)
  local b=book()
  if not b or b[orderKey(o.owner,o.at)]~=o then BT.Print(L.order_changed);return end
  if o.owner~=BT.me then
    BT.Comms.Broadcast("WOA",o.owner,o.at,o.rev,action,base or "-")
    BT.Print(L.order_waiting)
    return
  end
  if action=="accept" and o.state=="offered" then o.state="taken"
  elseif action=="decline" and o.state=="offered" then
    o.state="open";o.worker=nil;o.base=0;o.fee=total(0,o.tip,o.mode)
  elseif action=="cancel" and o.state~="done" and o.state~="cancelled" then o.state="cancelled"
  elseif action=="confirm" and o.state=="ready" then o.state="done"
  else return end
  changedOrder(o)
end
local function guildSender(who,dist)
  return dist=="GUILD" and who~=BT.me and BT.roster and BT.roster[who]
end
BT.Comms.On("WOA",function(who,dist,_,owner,at,rev,action,base)
  if not guildSender(who,dist) or owner~=BT.me or not integer(at,1,9999999999) then return end
  local b=book()
  local o=b and b[orderKey(owner,tonumber(at))]
  if o and o.rev==tonumber(rev) then artisanAction(o,who,action,base) end
end)
local function receiveOrder(who,dist,_,at,rev,rid,qty,fee,mats,state,worker,mode,base)
  if not guildSender(who,dist) then return end
  at=integer(at,BT.Now()-ttl+1,BT.Now()+60)
  rev=integer(rev,1,1000000)
  rid=integer(rid,1,10000000)
  qty=integer(qty,1,200)
  fee=integer(fee,0,9999999)
  if not (at and rev and rid and qty and fee and worker) or (mats~="buyer" and mats~="artisan") then return end
  if mode then
    base=integer(base,0,9999999)
    if not base or (mode~="pct" and mode~="flat") or (mode=="pct" and fee>100) or (state=="open" and base~=0) then return end
  end
  if worker=="-" then worker=nil
  elseif worker==who or #worker>80 or worker:find("[|%c]") or not BT.roster[worker] then return end
  if state=="open" then if worker then return end
  elseif (mode and state=="offered") or state=="taken" or state=="ready" or state=="done" then if not worker then return end
  elseif state~="cancelled" then return end
  local b=book()
  if not b then return end
  local key=orderKey(who,at)
  local old=b[key]
  if old and (rev<=old.rev or old.rid~=rid or old.qty~=qty or old.mode~=mode or (old.tip or old.fee)~=fee or old.mats~=mats
    or old.state=="done" or old.state=="cancelled") then return end
  if not old and countOrders(b,who)>=10 then return end
  b[key]={owner=who,at=at,rev=rev,rid=rid,qty=qty,fee=fee,mats=mats,state=state,worker=worker}
  local o=b[key]
  if mode then
    o.mode=mode;o.tip=fee;o.base=base;o.fee=total(base,fee,mode)
    if old and old.worker==BT.me and old.state~=state then notify(o,who,state=="open" and old.state=="offered") end
  end
  if redraw then redraw() end
end
BT.Comms.On("WOD",function(a,b,c,d,e,f,g,h,i,j,k) receiveOrder(a,b,c,d,e,f,g,h,i,j,k) end)
BT.Comms.On("WOD2",function(...)
  if select("#",...)==13 then receiveOrder(...) end
end)
local lastReply,lastAsk=0,0
BT.Comms.On("WOQ",function(who,dist)
  if not guildSender(who,dist) or BT.Now()-lastReply<30 then return end
  lastReply=BT.Now()
  for _,o in pairs(book() or {}) do if o.owner==BT.me then publish(o) end end
end)

local function preview(row,e)
  if not GameTooltip or not e then return end
  local rid=e.rid
  if rid and not BT.db.recipes[rid] then pcall(cacheRecipe,rid) end
  local rec=rid and BT.db.recipes[rid]
  local id=e.kind=="reagent" and e.id or rec and tonumber(rec.out)
  GameTooltip:SetOwner(row,"ANCHOR_RIGHT")
  if id and id>0 then GameTooltip:SetHyperlink("item:"..id)
  elseif rid and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(rid)
  else GameTooltip:Hide() end
end
local function hidePreview()
  if GameTooltip then GameTooltip:Hide() end
end
local function hover(list)
  list.onEnter=function(row,e) if e.rid or e.kind=="reagent" then preview(row,e) end end
  list.onLeave=hidePreview
end
local board,editor,newOrder,rw
local returnToRecipes,choosingRecipe=false,false
local renderTip
local function updateBack()
  if BT.Main and BT.Main.UpdateBack then BT.Main.UpdateBack();BT.Main.UpdateHint() end
end
local function inset(name,level)
  local f=CreateFrame("Frame",name,panel,"BackdropTemplate")
  f:SetAllPoints(panel);f:SetFrameLevel((panel:GetFrameLevel() or 1)+level)
  f:EnableMouse(true)
  f:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
  f:SetBackdropColor(C.panel[1],C.panel[2],C.panel[3],1)
  f:SetBackdropBorderColor(unpack(C.border))
  f.content=CreateFrame("Frame",nil,f)
  f.content:SetPoint("TOP",0,-10);f.content:SetWidth(740);f.content:SetPoint("BOTTOM",0,10)
  f.ctx={}
  f:Hide()
  return f
end
local function dismiss(f)
  f:Hide();hidePreview()
  if f==detail and detail.goBack then
    detail.goBack()
  elseif f==detail and returnToRecipes and rw then
    returnToRecipes=false;rw:Show()
  end
  updateBack()
end
local function editorBack()
  local fn=editor.goBack
  dismiss(editor)
  if fn then fn() end
end
local function sheet(title,entries,keep)
  if not editor then
    editor=inset("BlacktideOrderEditor",40)
    local body=editor.content
    local heading=UI.Text(body,BT.Font("GameFontNormal"))
    heading:SetPoint("TOPLEFT",22,-10);heading:SetWidth(635);heading:SetJustifyH("LEFT")
    editor.heading=heading
    UI.Button(body,46,28,"order_close",editorBack):SetPoint("TOPRIGHT",-12,-6)
    local list=UI.VList(body,{rows=9,rowH=31,width=692,cols={{x=14,w=652}}})
    list.frame:SetPoint("TOPLEFT",22,-112)
    for _,row in ipairs(list.rows) do
      local function stepBy(n)
        if row.item and row.item.step then row.item.step(n) end
      end
      row.less=UI.Button(row,40,26,nil,function() stepBy(-1) end)
      row.more=UI.Button(row,40,26,nil,function() stepBy(1) end)
      row.less:SetPoint("RIGHT",-54,0);row.less:SetLabel("−")
      row.more:SetPoint("RIGHT",-8,0);row.more:SetLabel("+")
    end
    list.render=function(row,e)
      row.less:SetShown(e.step~=nil);row.more:SetShown(e.step~=nil)
      row.cols[1]:SetWidth(e.step and 550 or 652)
      row.cols[1]:SetText(e.text)
    end
    list.onLeft=function(e) if e and e.step then e.step(-1) end end
    list.onRight=function(e) if e and e.step then e.step(1) end end
    local function pick(e)
      if not e.keep then dismiss(editor) end
      e.onClick()
    end
    list.onClick=pick;list.onActivate=pick
    editor.list=list
  end
  editor.goBack=nil
  editor.heading:SetText(title)
  editor.list:SetData(entries,keep)
  editor:Show();updateBack()
end
local function tipText(o)
  if not o.mode then return money(o.fee) end
  return o.mode=="pct" and (o.tip.."%") or money(o.tip)
end
local function estimateText(rid,qty,mats)
  local value,source=Orders.Estimate(rid,qty,mats)
  return "Auctionator · "..(value and (L["order_"..source].." ~ "..money(value)) or L.order_unknown)
end
local function adjust(label,value,max,format,steps,done,minimum)
  local function draw(keep)
    local options={{text=L.order_apply.." · "..format(value),onClick=function() done(value) end}}
    for _,step in ipairs(steps) do
      local delta=step
      options[#options+1]={text=(delta>0 and "+ " or "− ")..format(math.abs(delta)),keep=true,
        onClick=function() value=math.max(minimum or 0,math.min(max,value+delta));draw(true) end}
    end
    sheet(label.." · "..format(value),options,keep)
    editor.goBack=function() done(value) end
  end
  draw()
end
local coins={-10000,-1000,-100,-10,-1,1,10,100,1000,10000}
local function quote(o,back)
  local rev=o.rev
  local base=o.worker and o.base or (o.mats=="artisan" and Orders.Estimate(o.rid,o.qty,o.mats) or 0)
  base=math.min(base or 0,9999999)
  local function draw()
    local heading=recipeName(o.rid).." ×"..o.qty.." · "..L["order_"..o.mats].."\n"..estimateText(o.rid,o.qty,o.mats)
      .."\n"..L.order_tip.." "..tipText(o).."   ·   "..L.order_total.." "..money(total(base,o.tip,o.mode))
    local options={{text=L.order_base.." · "..money(base),onClick=function()
      adjust(L.order_base,base,9999999,money,coins,function(n) base=n;draw() end)
    end}}
    for _,pct in ipairs({5,10,20}) do
      local nextBase=math.floor(base*(100-pct)/100)
      options[#options+1]={text=L.order_discount.." "..pct.."%   ·   "..money(nextBase),onClick=function() base=nextBase;draw() end}
    end
    options[#options+1]={text=L.order_bid.." · "..money(total(base,o.tip,o.mode)),onClick=function()
      if o.rev==rev then Orders.Action(o,"bid",base) else BT.Print(L.order_changed) end
    end}
    sheet(heading,options)
    editor.goBack=back
  end
  draw()
end
local function orderMenu(o)
  local function back()
    local b=book()
    local latest=b and b[orderKey(o.owner,o.at)]
    if latest and latest.state~="cancelled" then orderMenu(latest) end
  end
  local entries={}
  local function add(text,fn) entries[#entries+1]={text=text,onClick=fn} end
  local function action(code)
    local rev=o.rev
    add(L["order_"..code],function()
      sheet(L["order_"..code].." · "..recipeName(o.rid).." ×"..o.qty.." · "..money(o.fee),{
        {text=L.yes,onClick=function()
          if o.rev==rev then Orders.Action(o,code) else BT.Print(L.order_changed) end
        end},{text=L.no,onClick=back}})
      editor.goBack=back
    end)
  end
  local finished=o.state=="done" or o.state=="cancelled"
  if not finished then
    if o.owner==BT.me then
      if o.state=="offered" then action("accept");action("decline") end
      if o.state=="ready" then action("confirm") end
      action("cancel")
    elseif o.mode and (o.state=="open" or (o.state=="offered" and o.worker==BT.me)) then
      add(o.worker and L.order_revise or L.order_bid,function() quote(o,back) end)
      if o.worker==BT.me then action("release") end
    elseif o.state=="open" then action("take")
    elseif o.worker==BT.me and o.state=="taken" then action("deliver");action("release") end
  end
  add(L.order_customer.." · "..o.owner,function() BT.Players.OpenMenu(o.owner) end)
  if o.worker then add(L.order_worker.." · "..o.worker,function() BT.Players.OpenMenu(o.worker) end) end
  add(L.workshop_recipes,function() P.OpenDetail({rid=o.rid,name=recipeName(o.rid),crafters={}},back) end)
  local terms=o.mode and (L.order_tip.." "..tipText(o)) or money(o.fee)
  if o.mode and o.worker then terms=L.order_base.." "..money(o.base).." · "..terms.." · "..L.order_total.." "..money(o.fee) end
  sheet(recipeName(o.rid).." ×"..o.qty.." · "..L["order_"..o.mats].."\n"..terms.."\n"..estimateText(o.rid,o.qty,o.mats).." · "..L.order_expires.." "..date("%d/%m %H:%M",o.at+ttl),entries)
end
local function syncOrders()
  if BT.Now()-lastAsk>=30 then lastAsk=BT.Now();BT.Comms.Broadcast("WOQ") end
  redraw()
end
function Orders.Open()
  choosingRecipe=false
  returnToRecipes=false
  if rw then rw:Hide() end
  if not board then
    board=inset("BlacktideCraftingOrders",15)
    UI.Button(board.content,44,28,"order_close",function() dismiss(board) end):SetPoint("TOPRIGHT",-6,0)
    local body=board.content
    local help=UI.Text(body,BT.Font("GameFontHighlightSmall"),"order_help")
    help:SetPoint("TOPLEFT",4,0);help:SetWidth(398);help:SetJustifyH("LEFT")
    local refresh=UI.Button(body,116,28,"order_refresh",syncOrders)
    refresh:SetPoint("TOPRIGHT",-56,0)
    UI.Button(body,154,28,"order_new",function() newOrder() end):SetPoint("RIGHT",refresh,"LEFT",-6,0)
    local cols={{x=37,w=225},{x=267,w=155},{x=427,w=154},{x=585,w=146,justify="RIGHT"}}
    for i,key in ipairs({"workshop_recipes","order_customer","order_worker","order_tip_total"}) do
      local h=UI.Text(body,BT.Font("GameFontNormalSmall"),key)
      h:SetPoint("TOPLEFT",cols[i].x,-52);h:SetWidth(cols[i].w);h:SetJustifyH(cols[i].justify or "LEFT")
    end
    local list=UI.VList(body,{rows=9,rowH=36,width=740,cols=cols})
    list.frame:SetPoint("TOPLEFT",0,-74)
    local empty=UI.Text(body,BT.Font("GameFontHighlight"),"order_empty")
    empty:SetPoint("CENTER")
    list.render=function(row,o)
      row.icon:SetTexture(recipeIcon(o.rid));row.icon:Show()
      row.cols[1]:SetText(o.qty.." × "..coloredName(o.rid,recipeName(o.rid)))
      row.cols[2]:SetText(o.owner)
      row.cols[3]:SetText(L["order_"..o.state]..(o.worker and " · "..o.worker or ""))
      row.cols[4]:SetText(o.worker and money(o.fee) or tipText(o))
    end
    hover(list)
    list.onClick=orderMenu;list.onActivate=orderMenu;list.onAlt=syncOrders
    redraw=function()
      if not board:IsShown() then return end
      local rows={}
      for _,o in pairs(book() or {}) do
        if o.state~="cancelled" and (o.owner==BT.me or BT.roster[o.owner]) then rows[#rows+1]=o end
      end
      table.sort(rows,function(a,b)
        if a.at==b.at then return a.owner<b.owner end
        return a.at>b.at
      end)
      empty:SetShown(#rows==0);list:SetData(rows,true)
    end
    board.ctx.onAction=function(action)
      if action=="BACK" then board:Hide()
      elseif action=="ALT" then syncOrders()
      elseif action=="ALT2" then newOrder()
      else list:HandleAction(action) end
    end
    board:HookScript("OnHide",hidePreview)
  end
  if detail then detail:Hide() end
  if editor then editor:Hide() end
  Orders.unread={}
  if BT.Main then BT.Main.SetTabAlert("professions",0) end
  board:Show();syncOrders();updateBack()
end
local function draftOrder(entry)
  if not entry then return end
  local d=detail.draft
  local function resume()
    detail:Show();renderTip();detailList:Refresh();updateBack()
  end
  local function draw(keep,selected)
    local estimate=Orders.Estimate(entry.rid,d.qty,d.mats)
    local heading=entry.name.." ×"..d.qty.." · "..estimateText(entry.rid,d.qty,d.mats)
    if estimate then heading=heading.."\n"..L.order_example.." · "..money(total(estimate,d[d.mode],d.mode)) end
    local pct=d.mode=="pct"
    local max=pct and 100 or 9999999
    local function quantity(n) d.qty=math.max(1,math.min(200,n));draw(true,1) end
    local function tip(n) d[d.mode]=math.max(0,math.min(max,n));draw(true,4) end
    sheet(heading.."\n"..L.order_terms,{
      {text=L.order_qty.." · "..d.qty,step=function(n) quantity(d.qty+n) end,onClick=function()
        adjust(L.order_qty,d.qty,200,tostring,{-10,-1,1,10,50},quantity,1)
      end},
      {text=L["order_"..d.mats],keep=true,onClick=function()
        d.mats=d.mats=="buyer" and "artisan" or "buyer";draw(true)
      end},
      {text=L.order_tip.." · "..(pct and "%" or L.order_fixed),keep=true,onClick=function()
        d.mode=pct and "flat" or "pct";draw(true)
      end},
      {text=L.order_tip.." · "..tipText({mode=d.mode,tip=d[d.mode]}),step=function(n) tip(d[d.mode]+n) end,onClick=function()
        adjust(L.order_tip,d[d.mode],max,pct and function(n) return n.."%" end or money,
          pct and {-10,-5,-1,1,5,10} or coins,tip)
      end},
      {text=L.order_post,onClick=function()
        if Orders.Post(entry.rid,d.qty,d[d.mode],d.mats,d.mode) then Orders.Open()
        else BT.Print(L.order_limit);draw(true) end
      end}},keep)
    editor.goBack=resume
    if selected then editor.list.sel=selected;editor.list:EnsureVisible();editor.list:Refresh() end
  end
  draw()
end

local function detailData()
  if not detailRecipe then return {} end
  local out={{kind="order"},{kind="link"}}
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
  if detail and detail:IsShown() then
    detailList:SetData(detailData(),true)
    detail.icon:SetTexture(recipeIcon(detailRecipe.rid))
    renderTip()
  end
end
-- an item the game just loaded: its icon, its colour (redrawn once for a burst)
local itemRedraw = false
BT.On("GET_ITEM_INFO_RECEIVED", function()
  if itemRedraw then return end
  itemRedraw = true
  BT.After(0.3, function()
    P.RefreshDetail()
    itemRedraw = false
    if P.Refresh then P.Refresh() end
    if P.RefreshRecipeList then P.RefreshRecipeList() end
  end)
end)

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

function Orders.Fits(right,scale,screen,width)
  return right and (right+(width or 480)+6)*scale<=screen or false
end
local function dock(frame)
  frame=frame or detail
  local main=panel:GetParent() and panel:GetParent():GetParent()
  local fits=main and UIParent and Orders.Fits(main:GetRight(),main:GetEffectiveScale(),UIParent:GetWidth()*UIParent:GetEffectiveScale(),frame:GetWidth()) or false
  if frame.docked==fits then return end
  frame.docked=fits
  frame:ClearAllPoints()
  if fits then frame:SetPoint("TOPLEFT",main,"TOPRIGHT",-1,-6)
  else frame:SetPoint("CENTER",UIParent,"CENTER") end
end
-- Fit the measured tooltip, leaving a small gutter for the list and close button.
local function layoutDetail()
  local tip=detail.tip
  local w,h=tip:GetWidth(),tip:GetHeight()
  if w<=0 or h<=0 then dock();return end
  local main=panel:GetParent() and panel:GetParent():GetParent()
  local right=main and main:GetRight()
  local room=right and UIParent and math.floor(UIParent:GetWidth()*UIParent:GetEffectiveScale()/main:GetEffectiveScale()-right-6)
  local limit=340
  if room and room>=math.max(224,math.min(limit,math.ceil(w*.83)+16)) then limit=math.min(limit,room) end
  local factor=math.min(1,(limit-16)/w,282/h)
  local width=math.max(224,math.ceil(w*factor)+16)
  local y=math.ceil(84+h*factor)
  if detail.factor~=factor then
    tip:SetScale(factor);detail.factor=factor
    tip:ClearAllPoints();tip:SetPoint("TOP",detail.content,"TOP",0,-76/factor)
  end
  if detail:GetWidth()~=width or detail.tipBottom~=y then
    detail.tipBottom=y
    detail:SetSize(width,y+202)
    detail.content:SetSize(width-16,y+182)
    detailList.frame:SetWidth(width-16)
    detailList.frame:ClearAllPoints();detailList.frame:SetPoint("TOPLEFT",0,-y)
    detailList:Refresh()
  end
  dock()
end
renderTip=function()
  if not detailRecipe then return end
  local rid=detailRecipe.rid
  local rec=BT.db.recipes[rid]
  local id=rec and tonumber(rec.out)
  local tip=detail.tip
  tip:SetOwner(detail,"ANCHOR_NONE")
  detail.factor=nil
  tip:ClearLines()
  tip:ClearAllPoints()
  tip:SetPoint("TOP",detail.content,"TOP",0,-76)
  local ok
  if id and id>0 then ok=pcall(tip.SetHyperlink,tip,"item:"..id)
  else ok=pcall(tip.SetSpellByID,tip,rid) end
  if not ok then tip:SetText(detailRecipe.name) end
  tip:Show()
  layoutDetail()
end
local function buildDetail()
  detail=inset("BlacktideRecipeFrame",65)
  detail:ClearAllPoints();detail:SetSize(260,500)
  detail:SetClampedToScreen(true)
  detail.content:ClearAllPoints()
  detail.content:SetPoint("TOP",0,-10);detail.content:SetSize(244,480)
  UI.Button(detail.content,42,28,"order_close",function() dismiss(detail) end):SetPoint("TOPRIGHT")
  detail.icon=detail.content:CreateTexture(nil,"ARTWORK")
  detail.icon:SetSize(68,68);detail.icon:SetPoint("TOP")
  detail.tip=CreateFrame("GameTooltip","BlacktideWorkshopTooltip",detail,"GameTooltipTemplate")
  detail.tip:EnableMouse(false)
  detailList = UI.VList(detail.content, {
    rows = 7, rowH = 26, width = 244,
    cols = { { x = 32, w = 154 }, { x = 188, w = 40, justify = "RIGHT" } },
  })
  detailList.frame:SetPoint("TOPLEFT",0,-350)
  local elapsed=0
  detail:SetScript("OnUpdate",function(_,dt)
    elapsed=elapsed+dt
    if elapsed<.15 then return end
    elapsed=0
    layoutDetail()
  end)
  detailList.canSelect = function(e) return e.kind == "order" or e.kind == "reagent" or e.kind == "crafter" or e.kind == "link" end
  detailList.render = function(row, e)
    local width=detail.content:GetWidth()-16
    row.cols[1]:ClearAllPoints()
    row.cols[1]:SetWidth(width-6)
    row.cols[2]:ClearAllPoints()
    row.cols[2]:SetPoint("RIGHT",-3,0)
    if e.kind == "order" then
      row.cols[1]:SetPoint("LEFT",6,0)
      row.cols[1]:SetText("> "..L.order_new)
      row.cols[1]:SetTextColor(unpack(UI.colors.accent))
    elseif e.kind == "link" then                  -- "Send link" (also X), reachable with the controller
      row.cols[1]:SetPoint("LEFT", 6, 0)
      row.cols[1]:SetText("> " .. L.prof_link)
      row.cols[1]:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
    elseif e.kind == "head" then
      row.cols[1]:SetPoint("LEFT", 6, 0)
      row.cols[1]:SetText(e.text)
      row.cols[1]:SetTextColor(unpack(UI.colors.accent))
    elseif e.kind == "note" then
      row.cols[1]:SetPoint("LEFT", 32, 0)
      row.cols[1]:SetWidth(width-32)
      row.cols[1]:SetText(e.text)
      row.cols[1]:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    elseif e.kind == "reagent" then
      row.cols[1]:SetPoint("LEFT", 32, 0)
      row.cols[1]:SetWidth(width-76)
      row.cols[1]:SetText((itemName(e.id)))
      row.cols[2]:SetText("x" .. e.qty)
      if C_Item and C_Item.GetItemIconByID then
        row.icon:SetTexture(C_Item.GetItemIconByID(e.id))
        row.icon:Show()
      end
    elseif e.kind == "crafter" then
      row.cols[1]:SetPoint("LEFT", 32, 0)
      row.cols[1]:SetWidth(width-76)
      local m = BT.roster[e.name]
      row.cols[1]:SetText(BT.FullName(e.name,BT.ClassHex(m and m.class)) .. guildTag(e.name))
      row.cols[2]:SetText((e.rank and e.rank > 0) and tostring(e.rank) or "")
      row.cols[1]:SetAlpha((m and m.online) and 1 or 0.45)
    end
  end
  local function activate(e)
    if e.kind == "order" then detail:Hide();draftOrder(detailRecipe)
    elseif e.kind == "link" then
      linkRecipe()
    elseif e.kind == "crafter" then
      BT.Players.OpenMenu(e.name)
    elseif e.kind == "reagent" then
      preview(detail,e)
    end
  end
  hover(detailList)
  detail:HookScript("OnHide",function() detail.tip:Hide();hidePreview() end)
  local inspect=CreateFrame("Button",nil,detail.content)
  inspect:SetAllPoints(detail.icon)
  inspect:SetScript("OnClick",renderTip)
  detailList.onActivate = activate
  detailList.onClick = function(e) activate(e) end
  detailList.onAlt = function() linkRecipe() end
  detail.ctx.onAction = function(action)
    if action == "BACK" then detail:Hide() return end
    detailList:HandleAction(action)
  end

end

function P.OpenDetail(entry,back)
  returnToRecipes=rw and rw:IsShown() or false
  if rw then rw:Hide() end
  if search then search:ClearFocus() end
  if not detail then buildDetail() end
  detailRecipe = entry
  detail.goBack=back or false
  detail.draft={qty=1,pct=0,flat=0,mode="pct",mats="buyer"}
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
  hidePreview()
  detail:Show()
  renderTip();updateBack()
end

-- ---------------------------------------------------------------------------
--  Recipes of one crafter
-- ---------------------------------------------------------------------------
local rwList, rwSearch, rwFavorites
local rwWho, rwPid, rwFilter = nil, nil, ""

local function recipeEntries()
  local out = {}
  local d = BT.db.prof[rwWho] and BT.db.prof[rwWho][rwPid]
  if not d then return out end
  local prof = P.BuildIndex()[rwPid]
  for _, rid in ipairs(d.ids) do
    local name = recipeName(rid)
    if (not rwFavorites or BT.db.favorites[rid]) and (rwFilter == "" or name:lower():find(rwFilter, 1, true)) then
      local r = prof and prof.recipes[rid]
      out[#out + 1] = { rid = rid, name = name, crafters = r and r.crafters or { { name = rwWho, rank = d.rank } } }
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

local function refreshRecipes()
  if rw and rw:IsShown() then
    local rows=recipeEntries()
    rwList:SetData(rows,true)
    local d=BT.db.prof[rwWho] and BT.db.prof[rwWho][rwPid]
    rw.subtitle:SetText(profName(rwPid,d and d.name).."   ·   "..L.workshop_recipes.."  "..#rows)
  end
end
P.RefreshRecipeList = refreshRecipes

local function buildRecipesWindow()
  rw=inset("BlacktideRecipesFrame",52)
  rw:ClearAllPoints();rw:SetSize(356,586);rw:SetClampedToScreen(true)
  local body=rw.content
  body:ClearAllPoints();body:SetPoint("TOPLEFT",14,-14);body:SetSize(328,558)
  rw.title=UI.Text(body,BT.Font("GameFontNormalLarge"))
  rw.title:SetPoint("TOPLEFT",2,-3);rw.title:SetWidth(280);rw.title:SetJustifyH("LEFT");rw.title:SetWordWrap(false)
  rw.subtitle=UI.Text(body,BT.Font("GameFontHighlightSmall"))
  rw.subtitle:SetPoint("TOPLEFT",2,-30)
  UI.Button(body,36,26,"order_close",function() dismiss(rw) end):SetPoint("TOPRIGHT")
  local function whisper() if rwWho then BT.Players.Whisper(rwWho) end end
  local tell=UI.Button(body,190,30,"act_whisper",whisper)
  tell:SetPoint("BOTTOM");tell:SetPadKey("PAD4")
  local elapsed=0
  rw:SetScript("OnUpdate",function(_,dt)
    elapsed=elapsed+dt
    if elapsed>=.15 then elapsed=0;dock(rw) end
  end)
  rw:SetScript("OnHide",function() rwSearch:ClearFocus();hidePreview() end)
  rwSearch = UI.EditBox(body,328,26)
  rwSearch:SetPoint("TOPLEFT",0,-58)
  UI.Placeholder(rwSearch,"prof_search_ph",function()
    return {{text=(rwFavorites and "✓ " or "")..L.favorites_btn,onClick=function()
      rwFavorites=not rwFavorites;refreshRecipes()
    end}}
  end)
  rwSearch:SetScript("OnTextChanged", function(s)
    rwFilter = (s:GetText() or ""):lower()
    refreshRecipes()
  end)

  rwList = UI.VList(rw.content, {
    rows = 14, rowH = 30, width = 328,
    cols = { { x = 36, w = 264 } },
  })
  rwList.frame:SetPoint("TOPLEFT", 0, -96)
  rwList.render = function(row, e)
    local star = BT.db.favorites[e.rid] and "|cffe3d8c4* |r" or ""
    row.cols[1]:SetText(star .. coloredName(e.rid, e.name))
    local ic = recipeIcon(e.rid)
    if ic then
      row.icon:SetTexture(ic)
      row.icon:Show()
    end
  end
  local function open(e) P.OpenDetail(e) end
  local function fav(e)
    if BT.db.favorites[e.rid] then BT.db.favorites[e.rid] = nil else BT.db.favorites[e.rid] = true end
    refreshRecipes()
    P.Refresh()
  end
  rwList.onActivate = open
  hover(rwList)
  rwList.onClick = function(e, idx, btn) if btn == "RightButton" then fav(e) else open(e) end end
  rwList.onAlt = fav
  rwList.onAlt2 = whisper
  rw.ctx.onAction = function(action)
    if action == "BACK" then rw:Hide() return end
    rwList:HandleAction(action)
  end
end

function P.OpenRecipes(who, pid)
  if not rw then buildRecipesWindow() end
  if detail then detail:Hide() end
  returnToRecipes=false
  if search then search:ClearFocus() end
  rwWho,rwPid,rwFilter,rwFavorites=who,pid,"",false
  rwSearch:SetText("")
  rw.title:SetText(BT.FullName(who,BT.ClassHex(BT.roster[who] and BT.roster[who].class)))
  rwList:SetData({})
  rw:Show();dock(rw);refreshRecipes();updateBack()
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
  newOrder=function()
    choosingRecipe=true
    dismiss(board)
    setMode("recipes")
    setZone(2)
  end
  local ordersBtn=UI.Button(panel,222,26,"order_title",Orders.Open)
  ordersBtn:SetPoint("LEFT",recipesBtn,"RIGHT",6,0)
  artisanBtn:SetActive(true)
  local refresh = UI.Button(panel, 110, 26, "refresh_btn", function() P.RequestSync() end)
  refresh:SetPoint("TOPRIGHT", 0, 0)
  favBtn = UI.Button(panel, 110, 26, "favorites_btn", function() view.favOnly = not view.favOnly; P.Refresh() end)
  favBtn:SetPoint("RIGHT", refresh, "LEFT", -6, 0)
  search = UI.EditBox(panel, 430, 26)
  search:SetPoint("TOPLEFT", 0, -34)
  UI.Placeholder(search,"prof_search_ph",function()
    return {
      {text=L.workshop_artisans,onClick=function() setMode("artisans") end},
      {text=L.workshop_recipes,onClick=function() setMode("recipes") end},
      {text=(view.favOnly and "✓ " or "")..L.favorites_btn,onClick=function() favBtn:Click() end},
    }
  end,function()
    return not ((rw and rw:IsShown()) or (detail and detail:IsShown()) or (editor and editor:IsShown()) or (board and board:IsShown()))
  end)
  search:SetScript("OnTextChanged", function(s)
    view.search = (s:GetText() or ""):lower()
    P.Refresh()
  end)
  countText = UI.Text(panel, BT.Font("GameFontHighlightSmall"))
  countText:SetPoint("TOPRIGHT", 0, -42)
  bars = { artisanBtn, recipesBtn, ordersBtn, refresh, favBtn, search }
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
    row.icon:SetTexture((BT.ProfessionIcon and BT.ProfessionIcon(e.pid, true)) or PROF_ICON[e.pid] or DEFAULT_PROF_ICON)
    row.icon:SetTexCoord(0,1,0,1)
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
      row.icon:SetTexture((BT.ProfessionIcon and BT.ProfessionIcon(chosenProf, true)) or PROF_ICON[chosenProf] or DEFAULT_PROF_ICON)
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
    row.cols[1]:SetText((BT.db.favorites[e.rid] and "|cffe3d8c4*|r " or "") .. coloredName(e.rid, e.name))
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
    if mode=="recipes" then P.OpenDetail(e) else P.OpenRecipes(e.who,chosenProf) end
  end
  local function flipRecipe(e)
    if not e then return end
    BT.db.favorites[e.rid] = not BT.db.favorites[e.rid] or nil
    P.Refresh()
  end
  professions.onSelect = pickProfession
  professions.onActivate = function(e) pickProfession(e); setZone(2) end
  professions.onClick = function(e) setZone(1); pickProfession(e) end
  hover(middle);hover(right)
  middle.onSelect = pickMiddle
  middle.onActivate = openMiddle
  middle.onClick = function(e, _, btn)
    setZone(2); pickMiddle(e)
    if mode=="recipes" then P.OpenDetail(e)
    elseif btn=="RightButton" then BT.Players.OpenMenu(e.who) else P.OpenRecipes(e.who,chosenProf) end
  end
  middle.onAlt = function(e) if mode == "artisans" then toggleFavCrafter(e.who) else flipRecipe(e) end end
  right.onSelect = function(e)
    if mode == "artisans" then chosenRecipe = e.rid else chosenCrafter = e.who end
  end
  right.onActivate = function(e)
    if mode=="artisans" then P.OpenDetail(e) else P.OpenRecipes(e.who,chosenProf) end
  end
  right.onClick = function(e, _, btn)
    right.onSelect(e); setZone(3)
    if btn == "RightButton" and mode == "artisans" then flipRecipe(e) elseif btn=="RightButton" then BT.Players.OpenMenu(e.who) else right.onActivate(e) end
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
          if not hidden(pid, d) then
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
  panel.canBack=function() return choosingRecipe or (rw and rw:IsShown()) or (detail and detail:IsShown()) or (editor and editor:IsShown()) or (board and board:IsShown()) or false end
  panel.onBack=function()
    if rw and rw:IsShown() then dismiss(rw);return true end
    if detail and detail:IsShown() then dismiss(detail);return true end
    if editor and editor:IsShown() then editorBack();return true end
    if board and board:IsShown() then dismiss(board);return true end
    if choosingRecipe then Orders.Open();return true end
  end
  panel:HookScript("OnHide",function()
    choosingRecipe=false
    if rw then rw:Hide() end
    if editor then editor:Hide() end
    if board then board:Hide() end
    if detail then detail:Hide() end
  end)
  panel.onAction = function(action)
    if action=="BACK" then return panel.onBack() end
    if rw and rw:IsShown() then rw.ctx.onAction(action);return end
    if detail and detail:IsShown() then detail.ctx.onAction(action);return end
    if editor and editor:IsShown() then editor.list:HandleAction(action);return end
    if board and board:IsShown() then board.ctx.onAction(action);return end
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
  panel.hintFn=function()
    if (rw and rw:IsShown()) or (detail and detail:IsShown()) or (editor and editor:IsShown()) then return L.hint_list end
    if board and board:IsShown() then return L.order_new_hint end
    return L.hint_workshop
  end
  panel.hintKey = "hint_workshop"
  return panel
end

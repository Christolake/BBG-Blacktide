local ADDON, BT = ...

-- ============================================================================
--  Guild bank: donations leaderboard and a longer bank log.
--
--  SAFE BY DESIGN: everything comes from the game's own guild bank log
--  (server data), read on THIS PC when the player opens the guild bank.
--  Nothing is received from other players (no addon messages), so nobody can
--  fake a donation or plant log entries. Each PC keeps what it has seen; the
--  game only shows the last entries of each log, so this keeps the history
--  growing over time (the more often an officer opens the bank, the more
--  complete it is).
--
--  The game gives each entry's age ("2 days 3 hours ago"), not a date: the
--  addon turns it into a date (to the hour) and recognises entries it already
--  has by who / what / how much and a date close to the one it saved.
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local K = {}
BT.Bank = K

local HOUR, DAY = 3600, 86400
local MAX_RECORDS = 3000          -- per log (money / items), per guild; oldest go first

local function api(name) return type(_G[name]) == "function" and _G[name] or nil end
local function secret(v) return issecretvalue and issecretvalue(v) end
local function clean(v, max)
  if v == nil or secret(v) then return nil end
  v = tostring(v):gsub("[\r\n]", " ")
  return BT.Clip(v, max or 60)
end

-- which of the game's bank functions this client has (/bt bank check)
local FUNCS = { "GetGuildBankMoney", "GetNumGuildBankTabs", "QueryGuildBankLog",
                "GetNumGuildBankMoneyTransactions", "GetGuildBankMoneyTransaction",
                "GetNumGuildBankTransactions", "GetGuildBankTransaction" }

function K.Available()
  return api("QueryGuildBankLog") and api("GetNumGuildBankMoneyTransactions") and api("GetGuildBankMoneyTransaction") and true or false
end

-- the money log is the "tab" after the last item tab
local function moneyTab() return (tonumber(MAX_GUILDBANK_TABS) or 8) + 1 end

-- ---------------------------------------------------------------------------
--  Saved data (per guild: the account's characters may be in other guilds)
-- ---------------------------------------------------------------------------
local function data()
  local g = BT.GuildName()
  if not g or not BT.db then return nil end
  BT.db.bankLog = BT.db.bankLog or {}
  local d = BT.db.bankLog[g]
  if not d then
    d = { since = BT.Now(), money = {}, items = {} }
    BT.db.bankLog[g] = d
  end
  return d
end

-- date of an entry from its age (to the hour)
local function whenFrom(y, mo, d, h)
  local age = (((tonumber(y) or 0) * 365 + (tonumber(mo) or 0) * 30 + (tonumber(d) or 0)) * 24 + (tonumber(h) or 0)) * HOUR
  return math.floor((BT.Now() - age) / HOUR) * HOUR, age
end

-- Merge one read of a log into the saved records. Each entry read is matched
-- to at most one saved record with the same signature and a close date;
-- the rest are new. (Two equal deposits in the same hour stay two.)
local function merge(list, read)
  local bySig = {}
  for i, r in ipairs(list) do
    local s = r.sig
    bySig[s] = bySig[s] or {}
    table.insert(bySig[s], i)
  end
  local used, added = {}, 0
  for _, e in ipairs(read) do
    local tol = (e.age > 20 * DAY) and 3 * DAY or 3 * HOUR   -- "months" are approximate
    local hit
    for _, i in ipairs(bySig[e.sig] or {}) do
      if not used[i] and math.abs(list[i].t - e.t) <= tol then hit = i break end
    end
    if hit then
      used[hit] = true
    else
      e.age = nil
      list[#list + 1] = e
      added = added + 1
    end
  end
  if #list > MAX_RECORDS then
    table.sort(list, function(a, b) return a.t > b.t end)
    for i = #list, MAX_RECORDS + 1, -1 do list[i] = nil end
  end
  return added
end

local function readMoney()
  local n = api("GetNumGuildBankMoneyTransactions") and GetNumGuildBankMoneyTransactions() or 0
  local read = {}
  for i = 1, (tonumber(n) or 0) do
    local ok, kind, who, amount, y, mo, d, h = pcall(GetGuildBankMoneyTransaction, i)
    kind, who, amount = clean(kind, 20), clean(who, 40) or "?", tonumber(not secret(amount) and amount or 0) or 0
    if ok and kind and not (secret(y) or secret(mo) or secret(d) or secret(h)) then
      local t, age = whenFrom(y, mo, d, h)
      read[#read + 1] = { t = t, age = age, k = kind, who = who, amt = amount,
                          sig = kind .. "|" .. who .. "|" .. amount }
    end
  end
  return read
end

local function readItems(tab)
  local n = api("GetNumGuildBankTransactions") and GetNumGuildBankTransactions(tab) or 0
  local read = {}
  for i = 1, (tonumber(n) or 0) do
    local ok, kind, who, link, count, tab1, tab2, y, mo, d, h = pcall(GetGuildBankTransaction, tab, i)
    kind, who, link = clean(kind, 20), clean(who, 40) or "?", clean(link, 200)
    count = tonumber(not secret(count) and count or 1) or 1
    if ok and kind and link and not (secret(y) or secret(mo) or secret(d) or secret(h)) then
      local t, age = whenFrom(y, mo, d, h)
      local id = link:match("item:(%d+)") or link
      read[#read + 1] = { t = t, age = age, k = kind, who = who, item = link, cnt = count, tab = tab,
                          sig = kind .. "|" .. who .. "|" .. id .. "|" .. count .. "|" .. tab }
    end
  end
  return read
end

-- read every log the game has sent us
function K.Read()
  local d = data()
  if not d or not K.Available() then return 0 end
  local added = merge(d.money, readMoney())
  local tabs = api("GetNumGuildBankTabs") and tonumber(GetNumGuildBankTabs()) or 0
  for tab = 1, tabs do added = added + merge(d.items, readItems(tab)) end
  if api("GetGuildBankMoney") then
    local ok, m = pcall(GetGuildBankMoney)
    if ok and tonumber(m) and not secret(m) then d.gold, d.goldAt = tonumber(m), BT.Now() end
  end
  d.readAt = BT.Now()
  if added > 0 and K.Refresh then K.Refresh() end
  return added
end

-- the bank opened: ask the game for every log (answers: GUILDBANKLOG_UPDATE)
function K.Query()
  if not K.Available() then return end
  pcall(QueryGuildBankLog, moneyTab())
  local tabs = api("GetNumGuildBankTabs") and tonumber(GetNumGuildBankTabs()) or 0
  for tab = 1, tabs do pcall(QueryGuildBankLog, tab) end
end

local function bankOpened()
  BT.After(0.5, K.Query)
  BT.After(2.5, K.Read)
end
BT.On("GUILDBANKFRAME_OPENED", bankOpened)
BT.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(_, kind)
  local E = Enum and Enum.PlayerInteractionType
  if E and E.GuildBanker and kind == E.GuildBanker then bankOpened() end
end)
local readPending = false
BT.On("GUILDBANKLOG_UPDATE", function()
  if readPending then return end
  readPending = true
  BT.After(0.3, function() readPending = false; K.Read() end)
end)

-- ---------------------------------------------------------------------------
--  Queries (for the windows)
-- ---------------------------------------------------------------------------
K.PERIODS = { 7, 30, 0 }          -- days (0 = everything recorded)

function K.Leaderboard(days)
  local d = data()
  if not d then return {} end
  local from = (days and days > 0) and (BT.Now() - days * DAY) or 0
  local by = {}
  local function row(who)
    by[who] = by[who] or { name = who, gold = 0, items = 0, withdrawn = 0 }
    return by[who]
  end
  for _, r in ipairs(d.money) do
    if r.t >= from then
      if r.k == "deposit" then row(r.who).gold = row(r.who).gold + r.amt
      elseif r.k == "withdraw" then row(r.who).withdrawn = row(r.who).withdrawn + r.amt end
    end
  end
  for _, r in ipairs(d.items) do
    if r.t >= from and r.k == "deposit" then row(r.who).items = row(r.who).items + (r.cnt or 1) end
  end
  local out = {}
  for _, v in pairs(by) do
    if v.gold > 0 or v.items > 0 then out[#out + 1] = v end
  end
  table.sort(out, function(a, b)
    if a.gold ~= b.gold then return a.gold > b.gold end
    if a.items ~= b.items then return a.items > b.items end
    return a.name < b.name
  end)
  return out
end

K.FILTERS = { "all", "money", "items" }

function K.Log(filter)
  local d = data()
  if not d then return {} end
  local out = {}
  if filter ~= "items" then for _, r in ipairs(d.money) do out[#out + 1] = r end end
  if filter ~= "money" then for _, r in ipairs(d.items) do out[#out + 1] = r end end
  table.sort(out, function(a, b) return a.t > b.t end)
  return out
end

-- one line for the officer tab
function K.Summary()
  local d = data()
  if not K.Available() then return L.bank_unavailable end
  if not d or not d.readAt then return L.bank_never end
  return BT.Lf("bank_summary", d.gold and BT.Bounty.Money(d.gold) or "?", BT.Bounty.Ago(d.readAt), #d.money + #d.items)
end

function K.Check()
  local have, miss = {}, {}
  for _, f in ipairs(FUNCS) do
    if api(f) then have[#have + 1] = f else miss[#miss + 1] = f end
  end
  BT.Print("bank: money log tab " .. moneyTab() .. " | has: " .. table.concat(have, ", ") ..
    " | missing: " .. (#miss > 0 and table.concat(miss, ", ") or "none"))
  local d = data()
  if d then BT.Print(BT.Lf("bank_check_saved", #d.money, #d.items, d.readAt and BT.Bounty.Ago(d.readAt) or L.bank_never)) end
end

-- ---------------------------------------------------------------------------
--  Windows
-- ---------------------------------------------------------------------------
local function money(c) return BT.Bounty.Money(c) end

local function kindText(r)
  local k = L["bank_k_" .. r.k] or r.k
  if r.item then
    return k .. ": " .. r.item .. (r.cnt and r.cnt > 1 and (" x" .. r.cnt) or "")
  end
  local sign = (r.k == "deposit" or r.k == "depositSummary") and "|cff66dd66+|r " or "|cffff7766-|r "
  return k .. ": " .. sign .. money(r.amt)
end

-- top donors -----------------------------------------------------------------
local bw, bList, bPeriod = nil, nil, 1

local function boardTitle()
  local p = K.PERIODS[bPeriod]
  return BT.Lf("bank_board_title", p > 0 and BT.Lf("bank_days", p) or L.bank_all_time)
end

function K.RefreshBoard()
  if not bw or not bw:IsShown() then return end
  bw.title:SetText(boardTitle())
  local rows = K.Leaderboard(K.PERIODS[bPeriod])
  bList:SetData(rows, true)
  bw.empty:SetShown(#rows == 0)
  bw.note:SetText(K.Summary())
end

local function cyclePeriod(dir)
  bPeriod = (bPeriod - 1 + (dir or 1)) % #K.PERIODS + 1
  K.RefreshBoard()
end

function K.OpenBoard()
  if not bw then
    bw = UI.Window("BlacktideBankBoardFrame", 560, 520, nil, { plaqueW = 320 })
    bw.hintFn = function() return L.hint_bank_board end
    local c = bw.content
    bw.note = UI.Text(c, "GameFontHighlightSmall")
    bw.note:SetPoint("TOPLEFT", 0, -4)
    bw.note:SetPoint("RIGHT", -110, 0)
    bw.note:SetJustifyH("LEFT")
    bw.note:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    local per = UI.Button(c, 100, 24, nil, function() cyclePeriod(1) end)
    per:SetPoint("TOPRIGHT", 0, 0)
    per:SetLabel(L.bank_period)
    bList = UI.VList(c, {
      rows = 15, rowH = 26, width = 520,
      cols = { { x = 8, w = 30, justify = "RIGHT" }, { x = 48, w = 200 }, { x = 250, w = 150, justify = "RIGHT" }, { x = 410, w = 90, justify = "RIGHT" } },
    })
    bList.frame:SetPoint("TOPLEFT", 0, -32)
    bList.render = function(row, r, idx)
      local medal = idx == 1 and "|cffffd100" or idx == 2 and "|cffd8d8d8" or idx == 3 and "|cffe0904a" or "|cffbbbbbb"
      row.cols[1]:SetText(medal .. idx .. ".|r")
      row.cols[2]:SetText(BT.FullName and BT.FullName(r.name) or r.name)
      row.cols[3]:SetText(r.gold > 0 and money(r.gold) or "")
      row.cols[4]:SetText(r.items > 0 and BT.Lf("bank_items_n", r.items) or "")
    end
    bw.empty = UI.Text(c, "GameFontDisable")
    bw.empty:SetPoint("TOP", 0, -120)
    bw.empty:SetWidth(460)
    bw.empty:SetText(L.bank_empty)
    bList.onLeft = function() cyclePeriod(-1) end
    bList.onRight = function() cyclePeriod(1) end
    bw.ctx.onAction = function(action)
      if action == "BACK" then bw:Hide() return end
      if action == "ALT2" then cyclePeriod(1) return end
      if action == "LEFT" then cyclePeriod(-1) return end
      if action == "RIGHT" then cyclePeriod(1) return end
      bList:HandleAction(action)
    end
  end
  bw:Show()
  K.RefreshBoard()
end

-- bank log ---------------------------------------------------------------------
local lw, lList, lFilter = nil, nil, 1

function K.RefreshLog()
  if not lw or not lw:IsShown() then return end
  local f = K.FILTERS[lFilter]
  lw.title:SetText(BT.Lf("bank_log_title", L["bank_f_" .. f]))
  local rows = K.Log(f)
  lList:SetData(rows, true)
  lw.empty:SetShown(#rows == 0)
  lw.note:SetText(K.Summary())
end

local function cycleFilter(dir)
  lFilter = (lFilter - 1 + (dir or 1)) % #K.FILTERS + 1
  K.RefreshLog()
end

function K.OpenLog()
  if not lw then
    lw = UI.Window("BlacktideBankLogFrame", 700, 540, nil, { plaqueW = 320 })
    lw.hintFn = function() return L.hint_bank_log end
    local c = lw.content
    lw.note = UI.Text(c, "GameFontHighlightSmall")
    lw.note:SetPoint("TOPLEFT", 0, -4)
    lw.note:SetPoint("RIGHT", -110, 0)
    lw.note:SetJustifyH("LEFT")
    lw.note:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    local fb = UI.Button(c, 100, 24, nil, function() cycleFilter(1) end)
    fb:SetPoint("TOPRIGHT", 0, 0)
    fb:SetLabel(L.bank_filter)
    lList = UI.VList(c, {
      rows = 16, rowH = 26, width = 660,
      cols = { { x = 8, w = 90 }, { x = 104, w = 170 }, { x = 280, w = 360 } },
    })
    lList.frame:SetPoint("TOPLEFT", 0, -32)
    lList.render = function(row, r)
      row.cols[1]:SetText("|cffbbbbbb" .. BT.Bounty.Ago(r.t) .. "|r")
      row.cols[2]:SetText(BT.FullName and BT.FullName(r.who) or r.who)
      row.cols[3]:SetText(kindText(r))
    end
    lw.empty = UI.Text(c, "GameFontDisable")
    lw.empty:SetPoint("TOP", 0, -120)
    lw.empty:SetWidth(600)
    lw.empty:SetText(L.bank_empty)
    lw.ctx.onAction = function(action)
      if action == "BACK" then lw:Hide() return end
      if action == "ALT2" or action == "RIGHT" then cycleFilter(1) return end
      if action == "LEFT" then cycleFilter(-1) return end
      lList:HandleAction(action)
    end
  end
  lw:Show()
  K.RefreshLog()
end

function K.Refresh()
  K.RefreshBoard()
  K.RefreshLog()
end

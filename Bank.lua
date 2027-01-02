local ADDON, BT = ...

-- ============================================================================
--  Guild bank: donations leaderboard and a longer bank log.
--
--  Everything starts as the game's own guild bank log (server data), read on
--  the PC of whoever opens the guild bank. The game only shows the last
--  entries of each log, so each PC keeps what it has seen and the history
--  grows over time.
--
--  Since 1.3 the OFFICERS' records are one ledger (Ledger.lua): officers pass
--  their entries to each other, one to one (whisper, never a channel), and
--  officers of the company's two guilds see both banks. Entries are accepted
--  only from an officer: of my guild by the game's roster, of the company's
--  other guild by the signed officers list (Officers.lua). Members never get
--  entries: they get Top donors (names and totals) published by officers.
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
-- BT.db.bankLog[guild] = { since, money = {}, items = {}, gold, goldAt, readAt }
-- Records: { t, k, who, amt | item, cnt, tab, sig, by } - "by": the officer
-- who passed it on (Ledger.lua); nil when this PC read it from the game.
local function keyOf(g)
  if not g or not BT.db or not BT.db.bankLog then return nil end
  if BT.db.bankLog[g] then return g end
  local l = g:lower()
  for k in pairs(BT.db.bankLog) do if k:lower() == l then return k end end
end

function K.Data(g, create)
  if not g or not BT.db then return nil end
  BT.db.bankLog = BT.db.bankLog or {}
  local k = keyOf(g)
  local d = k and BT.db.bankLog[k]
  if not d and create then
    d = { since = BT.Now(), money = {}, items = {} }
    BT.db.bankLog[g] = d
  end
  return d
end

-- Runtime-only revision for cooperative ledger snapshots. No saved schema change.
local revisions=setmetatable({}, {__mode="k"})
function K.Revision(g)
  local d=K.Data(g)
  return d, d and (revisions[d] or 0) or 0
end
local function touch(d) revisions[d]=(revisions[d] or 0)+1 end
local function data() return K.Data(BT.GuildName(), true) end

-- The banks of my company (my guild first): Blacktide and The Tide Rises.
-- A guild outside a company: its own bank only.
function K.CompanyBanks()
  local mine = BT.GuildName()
  if not mine then return {} end
  local out = { mine }
  local myCfg = BT.GuildCfgByName(mine)
  local company = BT.CompanyOf(mine)
  if not company then return out end
  for _, cfg in pairs(BT.Config.guilds) do
    if cfg.company == company and cfg ~= myCfg then
      local name
      for k in pairs((BT.db and BT.db.bankLog) or {}) do      -- the name as the game writes it, when known
        local c = BT.GuildCfgByName(k)
        if c and c.key == cfg.key then name = k break end
      end
      out[#out + 1] = name or cfg.displayName
    end
  end
  return out
end

-- a bank this client may keep / pass on: my guild's or my company's other guild's
function K.IsCompanyBank(g)
  return type(g) == "string" and (BT.SameGuild(g, BT.GuildName()) or BT.IsSisterGuild(g))
end

-- the banks this player may look at: officers see every bank of the company
function K.Banks()
  if BT.IsOfficerSelf() then return K.CompanyBanks() end
  local g = BT.GuildName()
  return g and { g } or {}
end

-- date of an entry from its age (to the hour)
local function whenFrom(y, mo, d, h)
  local age = (((tonumber(y) or 0) * 365 + (tonumber(mo) or 0) * 30 + (tonumber(d) or 0)) * 24 + (tonumber(h) or 0)) * HOUR
  return math.floor((BT.Now() - age) / HOUR) * HOUR, age
end

-- Merge one read of a log into the saved records. Each entry read is matched
-- to at most one saved record with the same signature and a close date;
-- the rest are new. (Two equal deposits in the same hour stay two.)
local function trimLog(list)
  -- over the cap: what this PC read from the game itself stays; entries passed
  -- on by other officers go first (oldest first), so a flood can't push the
  -- real history out
  if #list > MAX_RECORDS then
    table.sort(list, function(a, b)
      local am, bm = a.by == nil, b.by == nil
      if am ~= bm then return am end
      return a.t > b.t
    end)
    for i = #list, MAX_RECORDS + 1, -1 do list[i] = nil end
  end
end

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
  trimLog(list)
  return added
end

-- entries passed on by another officer (Ledger.lua): same merge, same rules
function K.Merge(g, log, read)
  if (log ~= "money" and log ~= "items") or not K.IsCompanyBank(g) then return 0 end
  local d = K.Data(g, true)
  if not d then return 0 end
  local added = merge(d[log], read)
  if added>0 then touch(d) end
  if added > 0 and K.Refresh then K.Refresh() end
  return added
end

-- A remote count is a cumulative observation of identical records in the
-- same server-log hour, not an additive delta. Replays and packet boundaries
-- cannot inflate or collapse the observed multiplicity.
function K.MergeCount(g, log, entry, count, quota)
  if (log ~= "money" and log ~= "items") or not K.IsCompanyBank(g)
    or type(count) ~= "number" or count < 1 or count > MAX_RECORDS or count ~= math.floor(count) then return 0 end
  local d = K.Data(g, true)
  if not d then return 0 end
  local existing = 0
  for _, r in ipairs(d[log]) do
    if r.sig == entry.sig and math.floor(r.t/HOUR) == math.floor(entry.t/HOUR) then existing = existing + 1 end
  end
  local added=count-existing
  if added<=0 or (quota and added>quota) then return 0 end
  for i=1,added do
    local row = {}
    for k,v in pairs(entry) do if k~="age" then row[k]=v end end
    d[log][#d[log]+1]=row
  end
  trimLog(d[log])
  touch(d)
  if added>0 and K.Refresh then K.Refresh() end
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
  -- (who read it from the game: kept as it travels to other officers)
  local me = (BT.Links and BT.Links.MyFullName and BT.Links.MyFullName()) or BT.me
  local money = readMoney()
  for _, e in ipairs(money) do e.src = me end
  local added = merge(d.money, money)
  local tabs = api("GetNumGuildBankTabs") and tonumber(GetNumGuildBankTabs()) or 0
  for tab = 1, tabs do
    local items = readItems(tab)
    for _, e in ipairs(items) do e.src = me end
    added = added + merge(d.items, items)
  end
  if api("GetGuildBankMoney") then
    local ok, m = pcall(GetGuildBankMoney)
    if ok and tonumber(m) and not secret(m) then d.gold, d.goldAt = tonumber(m), BT.Now() end
  end
  d.readAt = BT.Now()
  if added > 0 then
    touch(d)
    if K.Refresh then K.Refresh() end
    if BT.Ledger then BT.Ledger.Changed() end        -- (the other officers get it)
  end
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
K.PERIODS = { 7, 30, 0 }               -- Top donors (days; 0 = everything recorded)
K.LOG_PERIODS = { 7, 30, 90, 0 }       -- log and audit
K.FILTERS = { "all", "money", "items", "deposits", "withdrawals", "repairs" }

local DEPOSIT = { deposit = true, depositSummary = true }
local WITHDRAW = { withdraw = true, withdrawForTab = true }

-- marked for the officers: Config.lua (bankLargeGold in gold, bankLargeItems)
local function largeGold() return (tonumber(BT.Config.bankLargeGold) or 1000) * 10000 end
local function largeItems() return tonumber(BT.Config.bankLargeItems) or 100 end
function K.LargeLimits() return largeGold(), largeItems() end

function K.IsLarge(r)
  if not WITHDRAW[r.k] then return false end
  if r.item then return (r.cnt or 1) >= largeItems() end
  return (r.amt or 0) >= largeGold()
end

-- an item passed on by another officer comes as "item:ID": its link once the game knows it
local pendingItems = {}
local function itemText(r)
  local id = type(r.item) == "string" and r.item:match("^item:(%d+)$")
  if id then
    id = tonumber(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, _, link = pcall(get, id)
    if ok and type(link) == "string" then r.item = link; pendingItems[id] = nil; return link end
    if not pendingItems[id] then
      pendingItems[id] = true
      if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
    return "[" .. r.item .. "]"
  end
  return r.item
end

-- an item entry's name, lower case, for the search box: the text between the
-- link's brackets (never its colour or id). "" for gold, and for an item
-- passed on by another officer that the game has not named yet.
local function itemName(r)
  if type(r.item) ~= "string" then return "" end
  local name = itemText(r):match("|h%[(.-)%]|h")
  return name and name:lower() or ""
end

local function passes(r, filter, from, q, who)
  if (r.t or 0) < from then return false end
  if who and not who[(r.who or ""):lower()] then return false end          -- (one player: main and alts)
  if q ~= "" and not ((r.who or ""):lower():find(q, 1, true) or itemName(r):find(q, 1, true)) then return false end
  if filter == "money" then return r.item == nil
  elseif filter == "items" then return r.item ~= nil
  elseif filter == "deposits" then return DEPOSIT[r.k] == true
  elseif filter == "withdrawals" then return WITHDRAW[r.k] == true
  elseif filter == "repairs" then return r.k == "repair" end
  return true
end

-- opt: banks (guild names; default: the ones I may see), filter, days, q
-- (part of a member's or an item's name) -> { { r = record, bank = guild }, ... } newest first
function K.Entries(opt)
  opt = opt or {}
  local from = (opt.days and opt.days > 0) and (BT.Now() - opt.days * DAY) or 0
  local q = (opt.q or ""):lower()
  local out = {}
  for _, g in ipairs(opt.banks or K.Banks()) do
    local d = K.Data(g)
    if d then
      for _, log in ipairs({ "money", "items" }) do
        for _, r in ipairs(d[log] or {}) do
          if passes(r, opt.filter or "all", from, q, opt.who) then out[#out + 1] = { r = r, bank = g } end
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.r.t > b.r.t end)
  return out
end

-- the PLAYER a bank entry belongs to: its main when the link is confirmed
-- (Links.lua), else the character itself -> key, display name
local function playerOf(who)
  local L2 = BT.Links
  local p = L2 and L2.Player(L2.Full(who) or who)
  if p and (p.status == "main" or p.status == "confirmed") and p.main then
    return p.main:lower(), BT.Short(p.main)
  end
  return (who or "?"):lower(), who or "?"
end

-- the mark on a log row: passed on by another officer (and whether any
-- officer's addon says it read it from the game); "" when this PC read it
function K.PassedTag(r)
  if not r or not r.by then return "" end
  if r.src then return "  |cff6f9bd8(" .. L.bank_passed_tag .. ")|r" end
  return "  |cffb89a62(" .. L.bank_unconfirmed_tag .. ")|r"
end

-- Totals per PLAYER over the same choice (main and alts together): gold in /
-- out (withdrawals and repairs) / net, items in / out, large withdrawals.
-- Biggest takers first. m.chars: the characters that made the entries.
function K.ByMember(opt)
  local by = {}
  for _, e in ipairs(K.Entries(opt)) do
    local r = e.r
    local pk, pname = playerOf(r.who)
    local m = by[pk]
    if not m then m = { name = pname, chars = {}, nChars = 0, gIn = 0, gOut = 0, iIn = 0, iOut = 0, large = 0, passed = 0 }; by[pk] = m end
    if r.by then m.passed = m.passed + 1 end                     -- (passed on by another officer, not read here)
    local ck = (r.who or "?"):lower()
    if not m.chars[ck] then m.chars[ck] = r.who or "?"; m.nChars = m.nChars + 1 end
    if r.item then
      if DEPOSIT[r.k] then m.iIn = m.iIn + (r.cnt or 1) elseif WITHDRAW[r.k] then m.iOut = m.iOut + (r.cnt or 1) end
    else
      if DEPOSIT[r.k] then m.gIn = m.gIn + (r.amt or 0)
      elseif WITHDRAW[r.k] or r.k == "repair" then m.gOut = m.gOut + (r.amt or 0) end
    end
    if K.IsLarge(r) then m.large = m.large + 1 end
  end
  local out = {}
  for _, m in pairs(by) do m.net = m.gIn - m.gOut; out[#out + 1] = m end
  table.sort(out, function(a, b)
    if a.gOut ~= b.gOut then return a.gOut > b.gOut end
    if a.iOut ~= b.iOut then return a.iOut > b.iOut end
    return a.name < b.name
  end)
  return out
end

-- Top donors from this PC's records (gold deposited by hand, items deposited),
-- over the given banks (default: the ones I may see)
function K.Leaderboard(days, banks)
  local from = (days and days > 0) and (BT.Now() - days * DAY) or 0
  local by = {}
  local function row(who)
    by[who] = by[who] or { name = who, gold = 0, items = 0 }
    return by[who]
  end
  for _, g in ipairs(banks or K.Banks()) do
    local d = K.Data(g)
    if d then
      for _, r in ipairs(d.money or {}) do
        if r.t >= from and r.k == "deposit" then
          local v = row(r.who)
          v.gold = v.gold + (r.amt or 0)
          if r.by then v.passedGold = (v.passedGold or 0) + (r.amt or 0) end   -- (part passed on by another officer)
        end
      end
      for _, r in ipairs(d.items or {}) do
        if r.t >= from and r.k == "deposit" then
          local v = row(r.who)
          v.items = v.items + (r.cnt or 1)
          if r.by then v.passedItems = (v.passedItems or 0) + (r.cnt or 1) end
        end
      end
    end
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

-- What a player sees in Top donors: officers, their own records of every bank
-- of the company; members, the list the officers published (Ledger.lua).
function K.BoardRows(days)
  if BT.IsOfficerSelf() then return K.Leaderboard(days, K.CompanyBanks()) end
  local b = BT.Ledger and BT.Ledger.Board()
  return (b and b.periods[days]) or {}, b
end

-- one line for the officer tab
function K.Summary()
  if not K.Available() then return L.bank_unavailable end
  local n, read = 0, nil
  for _, g in ipairs(K.Banks()) do
    local d = K.Data(g)
    if d then
      n = n + #(d.money or {}) + #(d.items or {})
      if d.readAt and (not read or d.readAt > read) then read = d.readAt end
    end
  end
  local d = data()
  if not read then return L.bank_never end
  return BT.Lf("bank_summary", d and d.gold and BT.Bounty.Money(d.gold) or "?", BT.Bounty.Ago(read), n)
end

function K.Check()
  local have, miss = {}, {}
  for _, f in ipairs(FUNCS) do
    if api(f) then have[#have + 1] = f else miss[#miss + 1] = f end
  end
  BT.Print("bank: money log tab " .. moneyTab() .. " | has: " .. table.concat(have, ", ") ..
    " | missing: " .. (#miss > 0 and table.concat(miss, ", ") or "none"))
  for _, g in ipairs(K.Banks()) do
    local d = K.Data(g)
    if d then BT.Print(g .. ": " .. BT.Lf("bank_check_saved", #d.money, #d.items, d.readAt and BT.Bounty.Ago(d.readAt) or L.bank_never)) end
  end
  if BT.Ledger then BT.Ledger.Debug() end
end

-- ---------------------------------------------------------------------------
--  Windows
-- ---------------------------------------------------------------------------
local function money(c) return BT.Bounty.Money(c) end

local function kindText(r)
  local k = L["bank_k_" .. r.k] or r.k
  if r.item then
    return k .. ": " .. itemText(r) .. (r.cnt and r.cnt > 1 and (" x" .. r.cnt) or "")
  end
  local sign = DEPOSIT[r.k] and "|cff6fae8f+|r " or "|cffd8423f-|r "
  return k .. ": " .. sign .. money(r.amt or 0)
end

-- top donors -----------------------------------------------------------------
local bw, bList, bPeriod = nil, nil, 1

local firsts=false
local function canSeeFirsts()
  return BT.RaidProgress and BT.ExperimentalVisible("spoils")
end

local function boardTitle()
  local p = K.PERIODS[bPeriod]
  return BT.Lf("bank_board_title", p > 0 and BT.Lf("bank_days", p) or L.bank_all_time)
end

function K.RefreshBoard()
  if not bw or not bw:IsVisible() then return end
  local allowed=canSeeFirsts()
  if not allowed then firsts=false end
  bw.toggle:SetShown(not not allowed)
  if BT.Main then BT.Main.UpdateHint() end
  bw.period:SetShown(not firsts)
  bw.toggle:SetLabel(firsts and L.bank_board_card or L.rp_firsts)
  bw.empty:SetText(firsts and L.rp_none or L.bank_empty)
  if firsts then
    local rows=BT.RaidProgress.Firsts()
    bw.title:SetText(L.rp_firsts)
    bw.note:SetText(L.rp_local)
    bList:SetData(rows,true)
    bw.empty:SetShown(#rows==0)
    return
  end
  bw.title:SetText(boardTitle())
  local rows, pub = K.BoardRows(K.PERIODS[bPeriod])
  bList:SetData(rows, true)
  bw.empty:SetShown(#rows == 0)
  if BT.IsOfficerSelf() then
    bw.note:SetText(K.Summary())
  elseif pub then
    bw.note:SetText(BT.Lf("bank_board_from", BT.FullName(pub.by or "?"), BT.Bounty.Ago(pub.rev or 0)))
  else
    bw.note:SetText(L.bank_board_none)
  end
end

local function cyclePeriod(dir)
  bPeriod = (bPeriod - 1 + (dir or 1)) % #K.PERIODS + 1
  K.RefreshBoard()
end

local function toggleFirsts()
  if not canSeeFirsts() then return end
  firsts=not firsts
  bList:SetData({})
  K.RefreshBoard()
end

function K.OpenBoard(showFirsts)
  local host, width = BT.Roleplay.Section("donors", "rp_board")
  if not host then return end
  firsts=showFirsts==true and canSeeFirsts()
  if not bw then
    bw = host
    bw.refresh = K.RefreshBoard
    local elapsed,revision,scope=0
    bw:HookScript("OnUpdate",function(_,dt)
      elapsed=elapsed+dt
      if elapsed<1 then return end
      elapsed=0
      local key=canSeeFirsts() and BT.Identity() or false
      local rev=BT.RaidProgress and BT.RaidProgress.revision
      if key~=scope or (firsts and revision~=rev) then
        scope,revision=key,rev
        K.RefreshBoard()
      end
    end)
    bw.hintFn = function()
      if firsts then return L.rp_board_hint end
      return L.hint_bank_board..(BT.Vault and "  [A] "..L.vault_title or "")..(canSeeFirsts() and "  [X] "..L.rp_firsts or "")
    end
    local c = bw
    bw.title = UI.Text(c, BT.Font("GameFontNormalLarge"))
    bw.title:SetPoint("TOPLEFT", 6, -3)
    bw.title:SetPoint("RIGHT", -390, 0)
    if BT.Vault then
      local vault=UI.Button(c,170,24,"vault_title",BT.Vault.Open)
      vault:SetPoint("TOPRIGHT",-208,0)
      vault:SetPadKey("PAD1")
    end
    bw.title:SetJustifyH("LEFT")
    bw.note = UI.Text(c, BT.Font("GameFontHighlightSmall"))
    bw.note:SetPoint("TOPLEFT", 6, -33)
    bw.note:SetPoint("RIGHT", -110, 0)
    bw.note:SetJustifyH("LEFT")
    bw.note:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    local per = UI.Button(c, 100, 24, nil, function() cyclePeriod(1) end)
    bw.period=per
    bw.toggle=UI.Button(c,200,24,nil,toggleFirsts)
    bw.toggle:SetPoint("TOPRIGHT",0,0)
    bw.toggle:SetPadKey("PAD3")
    per:SetPoint("TOPRIGHT", 0, -28)
    per:SetLabel(L.bank_period)
    per:SetPadKey("PAD4")
    bList = UI.VList(c, {
      rows = 14, rowH = 25, width = width,
      cols = { { x = 8, w = 36, justify = "RIGHT" }, { x = 56, w = width - 460 },
        { x = width - 396, w = 242, justify = "RIGHT" }, { x = width - 146, w = 120, justify = "RIGHT" } },
    })
    bList.frame:SetPoint("TOPLEFT", 0, -58)
    bList.onClick=function(r)
      if firsts and r.raid and canSeeFirsts() then
        BT.Roleplay.CloseEmbedded("donors")
        BT.RaidPoints.OpenProgress(r)
      end
    end
    bList.onActivate=bList.onClick
    bList.render = function(row, r, idx)
      if r.raid then
        row.cols[1]:SetText(">")
        row.cols[2]:SetText(r.name)
        row.cols[3]:SetText(r.zone)
        row.cols[4]:SetText(r.stamp:sub(1,8))
        return
      end
      local medal = idx == 1 and "|cffffd100" or idx == 2 and "|cffd8d8d8" or idx == 3 and "|cffe0904a" or "|cffbbbbbb"
      row.cols[1]:SetText(medal .. idx .. ".|r")
      local passed = (r.passedGold or 0) > 0 or (r.passedItems or 0) > 0
      row.cols[2]:SetText((BT.FullName and BT.FullName(r.name) or r.name) .. (passed and " |cff6f9bd8*|r" or ""))
      row.cols[3]:SetText(r.gold > 0 and money(r.gold) or "")
      row.cols[4]:SetText(r.items > 0 and BT.Lf("bank_items_n", r.items) or "")
    end
    bList.onEnter = function(row, r)                       -- (officers: what was passed on by another officer)
      if not ((r.passedGold or 0) > 0 or (r.passedItems or 0) > 0) then return end
      GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
      GameTooltip:SetText(BT.FullName and BT.FullName(r.name) or r.name, 1, 1, 1)
      GameTooltip:AddLine(BT.Lf("bank_board_passed", money(r.passedGold or 0), r.passedItems or 0), 0.7, 0.75, 0.85, true)
      GameTooltip:Show()
    end
    bList.onLeave = function() GameTooltip:Hide() end
    bw.empty = UI.Text(c, BT.Font("GameFontDisable"))
    bw.empty:SetPoint("TOP", 0, -120)
    bw.empty:SetWidth(460)
    bw.empty:SetText(L.bank_empty)
    bList.onLeft = function() cyclePeriod(-1) end
    bList.onRight = function() cyclePeriod(1) end
    bw.onAction = function(action)
      if action == "BACK" then BT.Roleplay.CloseEmbedded("donors") return end
      if action=="ACCEPT" and BT.Vault then BT.Vault.Open() return end
      if action=="ALT" then toggleFirsts() return end
      if firsts then
        if action~="LEFT" and action~="RIGHT" then bList:HandleAction(action) end
        return
      end
      if action == "ALT2" then cyclePeriod(1) return end
      if action == "LEFT" then cyclePeriod(-1) return end
      if action == "RIGHT" then cyclePeriod(1) return end
      bList:HandleAction(action)
    end
  end
  bList:SetData({})
  BT.Roleplay.ShowEmbedded("donors")
  if BT.Ledger then BT.Ledger.AskBoard() end
  return bw
end

-- bank log and audit (officers) --------------------------------------------------
-- choices: which bank (0 = every bank I may see), what, how far back, entries
-- or totals per member, part of a member's or an item's name
local lw, lList, mList, search
local lBank, lFilter, lPeriod, lView = 0, 1, 2, "entries"
local lWho, lWhoName = nil, nil              -- one player's characters (from "By member")
local bankBtn, filterBtn, periodBtn, viewBtn

local function banksChosen()
  local all = K.Banks()
  if lBank == 0 or not all[lBank] then return all end
  return { all[lBank] }
end

local function bankLabel()
  local all = K.Banks()
  if lBank == 0 or not all[lBank] then return #all > 1 and L.bank_all_banks or (all[1] or "?") end
  return all[lBank]
end

local function periodLabel(p) return p > 0 and BT.Lf("bank_days", p) or L.bank_all_time end

local function logOpt()
  return { banks = banksChosen(), filter = K.FILTERS[lFilter], days = K.LOG_PERIODS[lPeriod], q = search and search:GetText() or "", who = lWho }
end

function K.RefreshLog()
  if not lw or not lw:IsShown() then return end
  lw.title:SetText(BT.Lf("bank_log_title", bankLabel()))
  bankBtn:SetLabel(BT.Lf("bank_bank_btn", bankLabel()))
  filterBtn:SetLabel(BT.Lf("bank_filter_btn", L["bank_f_" .. K.FILTERS[lFilter]]))
  periodBtn:SetLabel(BT.Lf("bank_period_btn", periodLabel(K.LOG_PERIODS[lPeriod])))
  viewBtn:SetLabel(lView == "entries" and L.bank_view_members or L.bank_view_entries)
  local members = lView == "members"
  lw.headE:SetShown(not members)
  lw.headM:SetShown(members)
  lList.frame:SetShown(not members)
  mList.frame:SetShown(members)
  local rows = members and K.ByMember(logOpt()) or K.Entries(logOpt())
  ;(members and mList or lList):SetData(rows, true)
  lw.empty:SetShown(#rows == 0)
  local g, n = K.LargeLimits()
  lw.note:SetText((lWhoName and ("|cffe3d8c4" .. BT.Lf("bank_player_filter", lWhoName) .. "|r   ") or "") ..
    K.Summary() .. "   |cffd8423f!|r " .. BT.Lf("bank_large_note", money(g), n))
end

local function cycleFilter(dir)
  lFilter = (lFilter - 1 + (dir or 1)) % #K.FILTERS + 1
  K.RefreshLog()
end
local function cycleBank(dir)
  local n = #K.Banks()
  lBank = (lBank + (dir or 1)) % (n + 1)
  K.RefreshLog()
end
local function cyclePeriodLog(dir)
  lPeriod = (lPeriod - 1 + (dir or 1)) % #K.LOG_PERIODS + 1
  K.RefreshLog()
end
local function toggleView()
  lView = (lView == "entries") and "members" or "entries"
  K.RefreshLog()
end

-- R3 / right click: every choice in one menu
local function logMenu()
  local items = {}
  local all = K.Banks()
  if #all > 1 then
    items[#items + 1] = { text = BT.Lf("bank_bank_btn", L.bank_all_banks), onClick = function() lBank = 0; K.RefreshLog() end }
    for i, g in ipairs(all) do
      items[#items + 1] = { text = BT.Lf("bank_bank_btn", g), onClick = function() lBank = i; K.RefreshLog() end }
    end
  end
  for i, p in ipairs(K.LOG_PERIODS) do
    items[#items + 1] = { text = BT.Lf("bank_period_btn", periodLabel(p)), onClick = function() lPeriod = i; K.RefreshLog() end }
  end
  UI.Menu(L.bank_log_menu, items)
end

local function whoText(name)
  return BT.FullName and BT.FullName(name) or name
end

function K.OpenLog()
  if not BT.IsOfficerSelf() then BT.Print(L.bank_officers_only) return end
  if not lw then
    lw = UI.Window("BlacktideBankLogFrame", 760, 580, nil, { plaqueW = 320 })
    lw.hintFn = function() return L.hint_bank_log end
    local c = lw.content
    bankBtn = UI.Button(c, 190, 24, nil, function(_, btn) cycleBank(btn == "RightButton" and -1 or 1) end)
    bankBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    bankBtn:SetPoint("TOPLEFT", 0, 0)
    bankBtn:SetPadKey("PADRSTICK")
    filterBtn = UI.Button(c, 170, 24, nil, function(_, btn) cycleFilter(btn == "RightButton" and -1 or 1) end)
    filterBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    filterBtn:SetPoint("LEFT", bankBtn, "RIGHT", 6, 0)
    filterBtn:SetPadKey("PAD4")
    periodBtn = UI.Button(c, 160, 24, nil, function(_, btn) cyclePeriodLog(btn == "RightButton" and -1 or 1) end)
    periodBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    periodBtn:SetPoint("LEFT", filterBtn, "RIGHT", 6, 0)
    viewBtn = UI.Button(c, 140, 24, nil, function() toggleView() end)
    viewBtn:SetPoint("TOPRIGHT", 0, 0)
    viewBtn:SetPadKey("PAD3")
    search = UI.EditBox(c, 220, 24)
    search:SetPoint("TOPLEFT", 0, -30)
    UI.Placeholder(search, "bank_search", function()
      local items={}
      for i,k in ipairs(K.FILTERS) do
        items[i]={text=L["bank_f_"..k],onClick=function() lFilter=i;K.RefreshLog() end}
      end
      items[#items+1]={text=L.bank_log_menu,onClick=logMenu}
      return items
    end)
    search:SetScript("OnTextChanged", function(_, user) if user then lWho, lWhoName = nil, nil end; K.RefreshLog() end)
    lw.note = UI.Text(c, BT.Font("GameFontHighlightSmall"))
    lw.note:SetPoint("LEFT", search, "RIGHT", 12, 0)
    lw.note:SetPoint("RIGHT", 0, 0)
    lw.note:SetJustifyH("LEFT")
    lw.note:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

    local function heads(list)
      local f = CreateFrame("Frame", nil, c)
      f:SetAllPoints()
      for _, h in ipairs(list) do
        local fs = UI.Text(f, BT.Font("GameFontNormalSmall"), h[1])
        fs:SetPoint("TOPLEFT", h[2], -62)
        if h[3] then fs:SetWidth(h[3]); fs:SetJustifyH("RIGHT") end
        fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
      end
      return f
    end
    lw.headE = heads({ { "bank_col_when", 8 }, { "bank_col_bank", 100 }, { "bank_col_who", 210 }, { "bank_col_what", 370 } })
    lw.headM = heads({ { "bank_col_who", 8 }, { "bank_col_in", 190, 110 }, { "bank_col_out", 305, 110 }, { "bank_col_net", 420, 110 },
                       { "bank_col_items", 540, 100 }, { "bank_col_large", 650, 70 } })

    lList = UI.VList(c, {
      rows = 16, rowH = 26, width = 720,
      cols = { { x = 8, w = 88 }, { x = 100, w = 106 }, { x = 210, w = 156 }, { x = 370, w = 340 } },
    })
    lList.frame:SetPoint("TOPLEFT", 0, -78)
    lList.render = function(row, e)
      local r = e.r
      local large = K.IsLarge(r)
      row.cols[1]:SetText((large and "|cffd8423f!|r " or "") .. "|cffddd6cc" .. BT.Bounty.Ago(r.t) .. "|r")
      row.cols[2]:SetText("|cff" .. BT.Network.AllyColor(e.bank) .. e.bank .. "|r")
      row.cols[3]:SetText(whoText(r.who))
      row.cols[4]:SetText((large and "|cffd8423f" or "") .. kindText(r) .. (large and "|r" or "") .. K.PassedTag(r))
    end
    lList.onEnter = function(row, e)
      local r = e.r
      GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
      GameTooltip:SetText(whoText(r.who) .. " - " .. kindText(r), 1, 1, 1, 1, true)          -- (r, g, b, alpha, wrap: alpha is a number)
      GameTooltip:AddLine(e.bank .. "  |  " .. date("%d/%m/%Y %H:00", r.t), 0.7, 0.7, 0.7)
      if K.IsLarge(r) then GameTooltip:AddLine(L.bank_large_tip, 1, 0.4, 0.33, true) end
      if r.src then GameTooltip:AddLine(BT.Lf("bank_read_by", BT.Short(r.src)), 0.6, 0.6, 0.6) end
      if r.by then GameTooltip:AddLine(BT.Lf("bank_via", r.by), 0.6, 0.6, 0.6) end
      if r.by and not r.src then GameTooltip:AddLine(L.bank_unconfirmed, 1, 0.6, 0.2, true) end
      GameTooltip:Show()
    end
    lList.onLeave = function() GameTooltip:Hide() end

    mList = UI.VList(c, {
      rows = 16, rowH = 26, width = 720,
      cols = { { x = 8, w = 178 }, { x = 190, w = 110, justify = "RIGHT" }, { x = 305, w = 110, justify = "RIGHT" },
               { x = 420, w = 110, justify = "RIGHT" }, { x = 540, w = 100, justify = "RIGHT" }, { x = 650, w = 70, justify = "RIGHT" } },
    })
    mList.frame:SetPoint("TOPLEFT", 0, -78)
    mList.render = function(row, m)
      row.cols[1]:SetText(whoText(m.name) .. ((m.nChars or 1) > 1 and (" |cff978f9a(+" .. (m.nChars - 1) .. ")|r") or "") .. ((m.passed or 0) > 0 and " |cff6f9bd8*|r" or ""))
      row.cols[2]:SetText(m.gIn > 0 and ("|cff6fae8f" .. money(m.gIn) .. "|r") or "")
      row.cols[3]:SetText(m.gOut > 0 and ("|cffd8423f" .. money(m.gOut) .. "|r") or "")
      row.cols[4]:SetText((m.net < 0 and "|cffd8423f-" or "|cff6fae8f") .. money(math.abs(m.net)) .. "|r")
      row.cols[5]:SetText((m.iIn > 0 or m.iOut > 0) and ("+" .. m.iIn .. " / -" .. m.iOut) or "")
      row.cols[6]:SetText(m.large > 0 and ("|cffd8423f" .. m.large .. " !|r") or "")
    end
    mList.onClick = function(m, _, button) if button == "LeftButton" then mList.onActivate(m) end end
    mList.onEnter = function(row, m)                       -- the player's characters
      GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
      GameTooltip:SetText(whoText(m.name), 1, 1, 1)
      for _, c in pairs(m.chars or {}) do GameTooltip:AddLine("  " .. whoText(c), 0.8, 0.8, 0.8) end
      if (m.passed or 0) > 0 then GameTooltip:AddLine(BT.Lf("bank_member_passed", m.passed), 0.7, 0.75, 0.85, true) end
      GameTooltip:Show()
    end
    mList.onLeave = function() GameTooltip:Hide() end
    mList.onActivate = function(m)                         -- a player: the entries of all their characters
      lWho, lWhoName = {}, m.name
      for k in pairs(m.chars or {}) do lWho[k] = true end
      -- Keep the search as well as the bank, period and transaction filters.
      lView = "entries"
      K.RefreshLog()
    end

    lw.empty = UI.Text(c, BT.Font("GameFontDisable"))
    lw.empty:SetPoint("TOP", 0, -160)
    lw.empty:SetWidth(600)
    lw.empty:SetText(L.bank_empty)
    lw.ctx.onAction = function(action)
      local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
      if action == "BACK" then
        if f then f:ClearFocus() else lw:Hide() end
        return
      end
      if action == "ALT2" or action == "RIGHT" then cycleFilter(1) return end
      if action == "LEFT" then cycleFilter(-1) return end
      if action == "ALT" then toggleView() return end
      if action == "MENU" then logMenu() return end
      ;(lView == "members" and mList or lList):HandleAction(action)
    end
  end
  lw:Show()
  lw:Raise()
  K.RefreshLog()
end

function K.Refresh()
  K.RefreshBoard()
  K.RefreshLog()
end

-- An item search can initially miss records received as item IDs. Refresh once
-- the client has loaded their names; batch events from the same load burst.
local itemRefreshPending = false
local function itemLoaded(_, id, success)
  if not pendingItems[id] then return end
  pendingItems[id] = nil
  if not success or itemRefreshPending then return end
  itemRefreshPending = true
  BT.After(0.1, function()
    itemRefreshPending = false
    K.RefreshLog() -- no work when the log is closed
  end)
end
BT.On("GET_ITEM_INFO_RECEIVED", itemLoaded)
BT.On("ITEM_DATA_LOAD_RESULT", itemLoaded)

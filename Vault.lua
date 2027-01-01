local _, BT = ...

-- ============================================================================
--  Guild vault: what was in the guild bank the last time I had it open, to look
--  at from anywhere (/bt vault). A snapshot, never live: it says when it was
--  taken and by which character.
--
--  First step, LOCAL ONLY: each PC keeps what its own characters have seen.
--  Nothing is sent to anyone. (Sharing it with the guild must leave out the
--  tabs that not every member can view: the snapshot of a high rank has them.)
--
--  The game gives a tab's contents only after asking for it, at the bank, and
--  its answer (GUILDBANKBAGSLOTS_CHANGED) does not say which tab it is for. So
--  the tabs are asked for one at a time; a tab that comes back empty is read a
--  second time before it is believed, and one with no answer keeps the snapshot
--  it had. Bank.lua keeps the bank's LOG (who gave and took what).
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local V = {}
BT.Vault = V

local SLOTS = 98                  -- slots in a tab (the game's constant when it has one)
local ANSWER_WAIT = 3             -- seconds for the game to answer for a tab
local SETTLE, AGAIN = 0.3, 1.5    -- seconds before reading an answer / reading it again

local function api(name) return type(_G[name]) == "function" and _G[name] or nil end
local function secret(v) return issecretvalue and issecretvalue(v) or false end
local function number(v) return not secret(v) and tonumber(v) or nil end

local NEEDED = { "GetNumGuildBankTabs", "GetGuildBankTabInfo", "QueryGuildBankTab",
                 "GetGuildBankItemInfo", "GetGuildBankItemLink" }

function V.Available()
  for _, f in ipairs(NEEDED) do if not api(f) then return false end end
  return true
end

-- ---------------------------------------------------------------------------
--  Saved data: BT.db.vault[guild] = { at, by, tabs = { [tab] = { name, icon,
--  at, by, missing, items = { { link, n, icon } } } } }
-- ---------------------------------------------------------------------------
function V.Data(guild, create)
  if not guild or not BT.db then return nil end
  local all = BT.db.vault
  if not all then
    if not create then return nil end
    all = {}
    BT.db.vault = all
  end
  local l = guild:lower()
  for k, d in pairs(all) do if k:lower() == l then return d end end
  if not create then return nil end
  all[guild] = { tabs = {} }
  return all[guild]
end

-- ---------------------------------------------------------------------------
--  Reading the bank
-- ---------------------------------------------------------------------------
local open, visit = false, 0       -- visit: a timer of an earlier visit does nothing
local queue, asked, loaded = {}, nil, {}

local function tabCount()
  local ok, n = pcall(GetNumGuildBankTabs)
  return ok and number(n) or 0
end

-- name, icon - or nil when I may not look into it
local function tabInfo(tab)
  local ok, name, icon, viewable = pcall(GetGuildBankTabInfo, tab)
  if not ok or secret(viewable) or not viewable then return nil end
  if secret(name) or type(name) ~= "string" or name == "" then name = BT.Lf("vault_tab_n", tab) end
  return BT.Clip(name:gsub("[|\r\n]", " "), 40), not secret(icon) and icon or nil
end

-- What makes two links the same item: not the copy's own number (it shapes the
-- stats only with a random suffix), nor the viewer's level and specialization,
-- where it came from, or who made it.
local function sameItem(link)
  local body = link:match("|H(item:[^|]*)|h")
  if not body then return link end
  local f = {}
  for v in (body:gsub("Player%-%d+%-%x+", "") .. ":"):gmatch("([^:]*):") do f[#f + 1] = v == "0" and "" or v end
  if (f[8] or "") == "" then f[9] = "" end
  for i = 10, 11 do f[i] = "" end
  f[13] = ""
  return (table.concat(f, ":"):gsub(":+$", ""))
end

-- the items of a tab (stacks of the same item added up), and how many slots
-- hold something the game has not named yet
local function readTab(tab)
  local items, byLink, missing = {}, {}, 0
  for slot = 1, number(MAX_GUILDBANK_SLOTS_PER_TAB) or SLOTS do
    local ok, icon, n = pcall(GetGuildBankItemInfo, tab, slot)
    if ok and (secret(icon) or icon) then
      local okLink, link = pcall(GetGuildBankItemLink, tab, slot)
      if okLink and not secret(link) and type(link) == "string" and link:find("|Hitem:%d") then
        local key = sameItem(link)
        local it = byLink[key]
        if not it then
          it = { link = link, n = 0, icon = not secret(icon) and icon or nil }
          byLink[key] = it
          items[#items + 1] = it
        end
        it.n = it.n + math.max(1, number(n) or 1)
      else
        missing = missing + 1
      end
    end
  end
  return items, missing
end

local function save(tab, items, missing)
  local name, icon = tabInfo(tab)
  local d = name and V.Data(BT.GuildName(), true)
  if not d then return end
  local count = tabCount()
  if count > 0 then
    for t in pairs(d.tabs) do if t > count then d.tabs[t] = nil end end
  end
  d.at, d.by = BT.Now(), BT.me
  d.tabs[tab] = { name = name, icon = icon, at = d.at, by = d.by, items = items,
                  missing = missing > 0 and missing or nil }
  if V.Refresh then V.Refresh() end
end

-- read a tab the game has sent; an empty or half-named one is read once more
local function capture(tab, answered, done, again)
  local items, missing = readTab(tab)
  if #items == 0 or missing > 0 then
    if not answered and #items == 0 and missing == 0 then
      if done then done() end             -- (no answer: nothing is known about it)
      return
    end
    if not again then
      local v = visit
      BT.After(AGAIN, function() if open and v == visit then capture(tab, true, done, true) end end)
      return
    end
  end
  loaded[tab] = true
  save(tab, items, missing)
  if done then done() end
end

local function nextTab()
  local tab = table.remove(queue, 1)
  if not tab then asked = nil return end
  local mine = { tab = tab }
  local v = visit
  asked = mine
  pcall(QueryGuildBankTab, tab)
  BT.After(ANSWER_WAIT, function()
    if open and v == visit and asked == mine and not mine.answered then
      mine.answered = true
      capture(tab, false, nextTab)
    end
  end)
end

local function start()
  queue, asked = {}, nil
  local current = api("GetCurrentGuildBankTab") and number(select(2, pcall(GetCurrentGuildBankTab))) or nil
  for tab = 1, tabCount() do
    if tabInfo(tab) then table.insert(queue, tab == current and 1 or #queue + 1, tab) end
  end
  nextTab()
end

function V.Opened()
  if open or not V.Available() or not BT.GuildName() then return end   -- (two events say it)
  open, visit, loaded = true, visit + 1, {}
  local v = visit
  BT.After(1, function() if open and v == visit then start() end end)
end

function V.Closed()
  open, queue, asked, loaded = false, {}, nil, {}
end

local rereading = false
function V.SlotsChanged()
  if not open then return end
  local v = visit
  if asked and not asked.answered then
    local mine = asked
    mine.answered = true
    BT.After(SETTLE, function()
      if open and v == visit and asked == mine then capture(mine.tab, true, nextTab) end
    end)
    return
  end
  -- something was put in or taken out while I look
  if rereading then return end
  rereading = true
  BT.After(0.5, function()
    rereading = false
    if not open or v ~= visit then return end
    for tab in pairs(loaded) do capture(tab, true) end
  end)
end

BT.On("GUILDBANKFRAME_OPENED", V.Opened)
BT.On("GUILDBANKFRAME_CLOSED", V.Closed)
BT.On("GUILDBANKBAGSLOTS_CHANGED", V.SlotsChanged)
local function isBanker(kind)
  local E = Enum and Enum.PlayerInteractionType
  return E and E.GuildBanker and kind == E.GuildBanker
end
BT.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(_, kind) if isBanker(kind) then V.Opened() end end)
BT.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind) if isBanker(kind) then V.Closed() end end)

-- ---------------------------------------------------------------------------
--  Queries (for the window)
-- ---------------------------------------------------------------------------
-- the tabs I have a snapshot of, in the bank's order: { { tab, name, icon, at, by } }
function V.Tabs(guild)
  local d, out = V.Data(guild), {}
  for tab, t in pairs(d and d.tabs or {}) do out[#out + 1] = { tab = tab, name = t.name, icon = t.icon, at = t.at, by = t.by } end
  table.sort(out, function(a, b) return a.tab < b.tab end)
  return out
end

local function nameOf(link) return link:match("|h%[(.-)%]|h") or "" end

-- the items, by tab and name. tab: one tab (nil: every one); query: every word
-- in it must be in the item's or the tab's name
function V.Rows(guild, tab, query)
  local d, rows, words = V.Data(guild), {}, {}
  for w in (query or ""):lower():gmatch("%S+") do words[#words + 1] = w end
  for i, t in pairs(d and d.tabs or {}) do
    if not tab or tab == i then
      for _, it in ipairs(t.items) do
        local name = nameOf(it.link)
        local text, fits = (name .. " " .. t.name):lower(), true
        for _, w in ipairs(words) do if not text:find(w, 1, true) then fits = false break end end
        if fits then
          rows[#rows + 1] = { link = it.link, n = it.n, icon = it.icon, name = name, tab = i, tabName = t.name, at = t.at, by = t.by }
        end
      end
    end
  end
  table.sort(rows, function(a, b)
    if a.tab ~= b.tab then return a.tab < b.tab end
    if a.name ~= b.name then return a.name < b.name end
    return a.link < b.link
  end)
  return rows
end

-- when and by whom; one tab's own, or the newest of them all
function V.Summary(guild, tab)
  local d = V.Data(guild)
  local s = d and (tab and d.tabs[tab] or not tab and d) or nil
  if not s or not s.at then return L.vault_never end
  local text = BT.Lf("vault_seen", BT.Bounty.Ago(s.at), BT.FullName(s.by))
  local missing = 0
  for i, t in pairs(d.tabs) do if not tab or tab == i then missing = missing + (t.missing or 0) end end
  if missing > 0 then text = text .. "  " .. BT.Lf("vault_missing", missing) end
  return text
end

-- /bt vault check: does this client let an addon read the bank's contents?
function V.Check()
  local have, miss = {}, {}
  for _, f in ipairs(NEEDED) do
    if api(f) then have[#have + 1] = f else miss[#miss + 1] = f end
  end
  BT.Print("vault: has: " .. (#have > 0 and table.concat(have, ", ") or "none") ..
    " | missing: " .. (#miss > 0 and table.concat(miss, ", ") or "none"))
  local guild = BT.GuildName()
  for _, t in ipairs(V.Tabs(guild)) do
    BT.Print("vault: " .. t.tab .. " " .. t.name .. ": " .. #V.Rows(guild, t.tab) .. " items, " .. BT.Bounty.Ago(t.at))
  end
end

-- ---------------------------------------------------------------------------
--  Window
-- ---------------------------------------------------------------------------
local win, list, search, tabBtn
local shownTab                                -- nil: every tab

local function cycleTab(dir)
  local tabs = V.Tabs(BT.GuildName())
  local at = 0
  for i, t in ipairs(tabs) do if t.tab == shownTab then at = i end end
  local t = tabs[(at + dir) % (#tabs + 1)]
  shownTab = t and t.tab or nil
  V.Refresh(true)
end

local function tooltip(row, it)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  local item = it.link:match("|H(item:[^|]+)|h")
  if not item or not pcall(GameTooltip.SetHyperlink, GameTooltip, item) then GameTooltip:SetText(it.name, 1, 1, 1) end
  GameTooltip:AddLine(it.tabName .. " - " .. BT.Lf("vault_seen", BT.Bounty.Ago(it.at), BT.FullName(it.by)), C.dim[1], C.dim[2], C.dim[3], true)
  GameTooltip:Show()
end

function V.Refresh(top)
  if not win or not win:IsVisible() then return end
  local guild = BT.GuildName()
  local d = V.Data(guild)
  if shownTab and not (d and d.tabs[shownTab]) then shownTab = nil end
  local rows = V.Rows(guild, shownTab, search:GetText())
  tabBtn:SetLabel(BT.Lf("vault_tab_btn", shownTab and d.tabs[shownTab].name or L.vault_all))
  win.note:SetText(V.Summary(guild, shownTab))
  list:SetData(rows, top ~= true)
  local known = d and next(d.tabs) ~= nil
  win.empty:SetText(known and L.vault_no_match or V.Available() and L.vault_never or L.vault_unavailable)
  win.empty:SetShown(#rows == 0)
end

local function build()
  win = UI.Window("BlacktideVaultFrame", 620, 580, "vault_title")
  win.hintFn = function() return L.hint_vault end
  local c = win.content
  search = UI.EditBox(c, 250, 24)
  search:SetPoint("TOPLEFT", 0, 0)
  UI.Placeholder(search, "vault_search")
  search:SetScript("OnTextChanged", function() V.Refresh(true) end)
  tabBtn = UI.Button(c, 230, 24, nil, function(_, btn) cycleTab(btn == "RightButton" and -1 or 1) end)
  tabBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  tabBtn:SetPoint("TOPRIGHT", 0, 0)
  tabBtn:SetPadKey("PAD4")
  win.note = UI.Text(c, BT.Font("GameFontHighlightSmall"))
  win.note:SetPoint("TOPLEFT", 2, -32)
  win.note:SetPoint("RIGHT", 0, 0)
  win.note:SetJustifyH("LEFT")
  win.note:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  list = UI.VList(c, {
    rows = 16, rowH = 26, width = 580,
    cols = { { x = 32, w = 300 }, { x = 336, w = 60, justify = "RIGHT" }, { x = 412, w = 150 } },
  })
  list.frame:SetPoint("TOPLEFT", 0, -54)
  list.render = function(row, it)
    if it.icon then row.icon:SetTexture(it.icon); row.icon:Show() end
    row.cols[1]:SetText(it.link)
    row.cols[2]:SetText(it.n > 1 and ("x" .. it.n) or "")
    row.cols[3]:SetText(it.tabName)
    row.cols[3]:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  end
  list.onEnter = tooltip
  list.onLeave = function() GameTooltip:Hide() end
  list.onActivate = function(it, i)              -- (controller: A shows the item)
    local row = list.rows[i - list.offset]
    if row then tooltip(row, it) end
  end
  list.onSelect = function() GameTooltip:Hide() end
  win.empty = UI.Text(c, BT.Font("GameFontDisable"))
  win.empty:SetPoint("TOP", 0, -150)
  win.empty:SetWidth(480)
  win:HookScript("OnHide", function() GameTooltip:Hide() end)
  win.ctx.onAction = function(action)
    if action == "BACK" then
      local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
      if f then f:ClearFocus() else win:Hide() end
    elseif action == "ALT2" or action == "RIGHT" then cycleTab(1)
    elseif action == "LEFT" then cycleTab(-1)
    else list:HandleAction(action) end
  end
end

function V.Open()
  if not BT.GuildName() then BT.Print(L.vault_no_guild) return end
  if not win then build() end
  win:Show()
  win:Raise()
  V.Refresh()
end

function V.Slash(rest)
  if (rest or ""):lower() == "check" then V.Check() else V.Open() end
end

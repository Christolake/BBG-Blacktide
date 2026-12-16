local ADDON, BT = ...
-- ============================================================================
--  Guild log: who promoted / demoted whom (from which rank to which), who
--  invited, joined, was removed or left - kept longer than the game keeps it.
--
--  SAFE BY DESIGN, like the bank log: everything comes from the game's own
--  guild event log (GetGuildEventInfo: server data), read on THIS PC. Nothing
--  is received from other players, so nobody can plant entries; every officer
--  reads the same events from the game. The game only keeps the latest events,
--  so this PC keeps adding what it reads: the more often it is read, the
--  longer the history.
--
--  The game gives each event's age ("3 days 2 hours ago") and only the NEW
--  rank's name; the date is worked out to the hour, and the rank before is the
--  next one up (demotion) or down (promotion): ranks move one step at a time.
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local G = {}
BT.GuildLog = G

local HOUR, DAY = 3600, 86400
local MAX_RECORDS = 2000            -- per guild; the oldest go first
local KINDS = { promote = true, demote = true, invite = true, join = true, remove = true, quit = true }

local function secret(v) return issecretvalue and issecretvalue(v) end
local function clean(v, max)
  if v == nil or secret(v) then return nil end
  return BT.Clip((tostring(v):gsub("[\r\n|]", " ")), max or 40)
end

function G.Available()
  return type(QueryGuildEventLog) == "function" and type(GetNumGuildEvents) == "function"
    and type(GetGuildEventInfo) == "function"
end

-- ---------------------------------------------------------------------------
--  Saved data, per guild
-- ---------------------------------------------------------------------------
local function data()
  local g = BT.GuildName()
  if not g or not BT.db then return nil end
  BT.db.guildLog = BT.db.guildLog or {}
  local d = BT.db.guildLog[g]
  if not d then d = { since = BT.Now(), list = {} }; BT.db.guildLog[g] = d end
  d.list = d.list or {}
  return d
end

local function whenFrom(y, mo, d, h)
  local age = (((tonumber(y) or 0) * 365 + (tonumber(mo) or 0) * 30 + (tonumber(d) or 0)) * 24 + (tonumber(h) or 0)) * HOUR
  return math.floor((BT.Now() - age) / HOUR) * HOUR, age
end

-- the guild's rank names now: name -> index (0 = Guild Master)
local function rankIndexByName()
  local out = {}
  local n = GuildControlGetNumRanks and GuildControlGetNumRanks() or 0
  for i = 1, n do
    local name = GuildControlGetRankName and GuildControlGetRankName(i)
    if type(name) == "string" and not secret(name) then out[name] = i - 1 end
  end
  return out, n
end

-- Each event read is matched to at most one saved one with the same
-- signature and a close date; the rest are new (as the bank log does).
local function merge(list, read)
  local bySig = {}
  for i, r in ipairs(list) do
    bySig[r.sig] = bySig[r.sig] or {}
    table.insert(bySig[r.sig], i)
  end
  local used, added = {}, 0
  for _, e in ipairs(read) do
    local tol = (e.age > 20 * DAY) and 3 * DAY or 3 * HOUR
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
  table.sort(list, function(a, b) return a.t > b.t end)
  for i = #list, MAX_RECORDS + 1, -1 do list[i] = nil end
  return added
end

local function read()
  local d = data()
  if not d or not G.Available() then return 0 end
  local idx, nRanks = rankIndexByName()
  local n = tonumber(GetNumGuildEvents()) or 0
  local events = {}
  for i = 1, n do
    local ok, kind, who, whom, rank, y, mo, dd, h = pcall(GetGuildEventInfo, i)
    kind = ok and clean(kind, 12)
    if kind and KINDS[kind] and not (secret(y) or secret(mo) or secret(dd) or secret(h)) then
      local t, age = whenFrom(y, mo, dd, h)
      local e = { t = t, age = age, k = kind, a = clean(who) or "?", b = clean(whom), r = clean(rank, 30) }
      -- the rank before: one step from the new one. Both NUMBERS are kept
      -- (1 = Guild Master) as they were when read, so a rank renamed later
      -- still shows which one it was.
      if (kind == "promote" or kind == "demote") and e.r and idx[e.r] then
        e.rn = idx[e.r] + 1
        local before = idx[e.r] + (kind == "promote" and 1 or -1)
        if before >= 0 and before < nRanks then
          e.from = GuildControlGetRankName(before + 1)
          e.fn = before + 1
        end
      end
      e.sig = kind .. "|" .. e.a .. "|" .. (e.b or "") .. "|" .. (e.r or "")
      events[#events + 1] = e
    end
  end
  local added = merge(d.list, events)
  d.read = BT.Now()
  -- quick exits (joined and left within a day) for the officers' blacklist
  if BT.Blacklist then pcall(BT.Blacklist.Scan, d.list) end
  if G.Refresh then G.Refresh() end
  return added
end

-- ask the game for its log (it answers with GUILD_EVENT_LOG_UPDATE)
local lastQuery = 0
function G.Query()
  if not G.Available() or not BT.InGuild() or GetTime() - lastQuery < 10 then return end
  lastQuery = GetTime()
  pcall(QueryGuildEventLog)
end
BT.On("GUILD_EVENT_LOG_UPDATE", function() read() end)
-- officers: read it at login and every 10 minutes (it only keeps the latest events)
BT.On("PLAYER_LOGIN", function()
  BT.After(30, function() if BT.IsOfficerSelf() then G.Query() end end)
end)
C_Timer.NewTicker(600, function() if BT.db and BT.IsOfficerSelf() then G.Query() end end)

function G.Summary()
  local d = data()
  if not G.Available() then return L.glog_unavailable end
  if not d or not d.read then return L.glog_never end
  return BT.Lf("glog_summary", #d.list, BT.Bounty.Ago(d.read))
end

-- ---------------------------------------------------------------------------
--  Window
-- ---------------------------------------------------------------------------
local FILTERS = { "all", "ranks", "joins", "leaves" }
local FILTER_KINDS = {
  ranks = { promote = true, demote = true },
  joins = { invite = true, join = true },
  leaves = { remove = true, quit = true },
}
local win, list, filterBtn, search, status
local filterIdx = 1

local function lineFor(e)
  local a = BT.FullName(e.a)
  local b = e.b and BT.FullName(e.b) or "?"
  if e.k == "promote" or e.k == "demote" then
    local function rank(name, n) return UI.RankLabel(name or "?",n and n-1) .. (n and (" |cff978f9a(" .. n .. ")|r") or "") end
    local change = (e.from and (rank(e.from, e.fn) .. "  ->  ") or "") .. rank(e.r, e.rn)
    return BT.Lf(e.k == "promote" and "glog_promote" or "glog_demote", a, b), change
  elseif e.k == "invite" then return BT.Lf("glog_invite", a, b), ""
  elseif e.k == "join" then return BT.Lf("glog_join", a), ""
  elseif e.k == "remove" then return BT.Lf("glog_remove", a, b), ""
  else return BT.Lf("glog_quit", a), "" end
end

local function rows()
  local d = data()
  local out = {}
  if not d then return out end
  local only = FILTER_KINDS[FILTERS[filterIdx]]
  local q = (search and search:GetText() or ""):lower()
  for _, e in ipairs(d.list) do
    if (not only or only[e.k]) and (q == "" or e.a:lower():find(q, 1, true) or (e.b and e.b:lower():find(q, 1, true))) then
      out[#out + 1] = e
    end
  end
  return out
end

function G.Refresh()
  if not win or not win:IsShown() then return end
  list:SetData(rows(), true)
  filterBtn:SetLabel(BT.Lf("glog_filter", L["glog_f_" .. FILTERS[filterIdx]]))
  status:SetText(G.Summary())
  win.empty:SetShown(#list.data == 0)
end

local function cycle(dir)
  filterIdx = (filterIdx - 1 + dir) % #FILTERS + 1
  G.Refresh()
end

local function build()
  win = UI.Window("BlacktideGuildLogFrame", 720, 520, "glog_title", { plaqueW = 300 })
  win.hintFn = function() return L.hint_glog end
  local c = win.content
  filterBtn = UI.Button(c, 200, 26, nil, function(_, btn) cycle(btn == "RightButton" and -1 or 1) end)
  filterBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  filterBtn:SetPoint("TOPLEFT", 0, 0)
  filterBtn:SetPadKey("PAD4")
  search = UI.EditBox(c, 220, 26)
  search:SetPoint("LEFT", filterBtn, "RIGHT", 8, 0)
  UI.Placeholder(search, "glog_search", function()
    local items={}
    for i,k in ipairs(FILTERS) do
      items[i]={text=L["glog_f_"..k],onClick=function() filterIdx=i;G.Refresh() end}
    end
    return items
  end)
  search:SetScript("OnTextChanged", function() G.Refresh() end)
  local refresh = UI.Button(c, 120, 26, "refresh_btn", function() lastQuery = 0; G.Query() end)
  refresh:SetPoint("TOPRIGHT", 0, 0)
  refresh:SetPadKey("PAD3")

  local heads = { { "glog_col_when", 8 }, { "glog_col_what", 120 }, { "glog_col_rank", 470 } }
  for _, h in ipairs(heads) do
    local fs = UI.Text(c, BT.Font("GameFontNormalSmall"), h[1])
    fs:SetPoint("TOPLEFT", h[2], -36)
    fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  end
  list = UI.VList(c, {
    rows = 14, rowH = 24, width = 680,
    cols = { { x = 8, w = 108 }, { x = 120, w = 346 }, { x = 470, w = 196 } },
  })
  list.frame:SetPoint("TOPLEFT", 0, -52)
  list.render = function(row, e)
    row.cols[1]:SetText(date("%d/%m %H:00", e.t))
    row.cols[1]:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    local what, change = lineFor(e)
    row.cols[2]:SetText(what)
    row.cols[3]:SetText(change)
  end
  list.onEnter = function(row, e)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText((lineFor(e)), 1, 1, 1, 1, true)       -- (only the first of its two texts; r, g, b, alpha, wrap)
    if e.from then
      GameTooltip:AddLine(BT.Lf("glog_tip_change", UI.RankLabel(e.from,e.fn and e.fn-1) .. (e.fn and (" (" .. e.fn .. ")") or ""),
        UI.RankLabel(e.r or "?",e.rn and e.rn-1) .. (e.rn and (" (" .. e.rn .. ")") or "")), 1, 0.82, 0)
    end
    GameTooltip:AddLine(date("%d/%m/%Y %H:00", e.t), 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end
  list.onLeave = function() GameTooltip:Hide() end
  win.empty = UI.Text(c, BT.Font("GameFontHighlight"), "glog_empty")
  win.empty:SetPoint("TOP", 0, -120)
  win.empty:SetWidth(600)
  win.empty:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  status = UI.Text(c, BT.Font("GameFontHighlightSmall"))
  status:SetPoint("BOTTOMLEFT", 0, 4)
  status:SetWidth(680)
  status:SetJustifyH("LEFT")
  status:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  win.ctx.onAction = function(action)
    local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if action == "BACK" then
      if f then f:ClearFocus() else win:Hide() end
      return
    end
    if action == "LEFT" then cycle(-1)
    elseif action == "RIGHT" or action == "ALT2" then cycle(1)
    elseif action == "ALT" then lastQuery = 0; G.Query()
    else list:HandleAction(action) end
  end
end

function G.Open()
  if not BT.db then return end
  if not BT.IsOfficerSelf() then BT.Print(L.glog_officers_only) return end
  if not win then build() end
  win:Show()
  win:Raise()
  G.Query()
  G.Refresh()
end

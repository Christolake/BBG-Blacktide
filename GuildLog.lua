local ADDON, BT = ...
-- ============================================================================
--  Guild log: who promoted / demoted whom (from which rank to which), who
--  invited, joined, was removed or left - kept longer than the game keeps it.
--
--  SAFE BY DESIGN, like the bank log: everything comes from the game's own
--  guild event log (GetGuildEventInfo: server data), read on THIS PC. Shared
--  invitations never enter the server log or blacklist. Each officer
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
local MAX_INVITES = 5000            -- per guild, kept apart from the list above; the oldest go first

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
  -- Legacy guild-name archives belong to the configured guild. A namesake
  -- on a different ruleset must never read or seed that archive.
  local cfg=BT.MyGuildCfg()
  if not cfg or not cfg.ruleset or cfg.ruleset~=BT.Ruleset() then
    g = BT.Identity()
  end
  local d = BT.db.guildLog[g]
  if not d then d = { since = BT.Now(), list = {} }; BT.db.guildLog[g] = d end
  d.list = d.list or {}
  return d
end

-- ---------------------------------------------------------------------------
--  Invitations, kept apart: who invited whom. The list above holds every kind
--  of event, so in a busy guild its oldest invitations give way to rank
--  changes and departures; these stay. Officers only, shared by whisper. An
--  officer can turn it off (Quarterdeck > Warchief's Tent): then nothing new
--  is kept apart and nothing of it is shown; what was kept stays saved.
-- ---------------------------------------------------------------------------
function G.InvitesOn() return BT.db ~= nil and BT.db.inviteRecord ~= false end
local function eligible(title, rank)
  return type(rank)=="number" and rank>=0 and BT.RaidTeams and BT.RaidTeams.IsLeaderRank(title,rank)
end
function G.CanView()
  if not BT.db or not BT.InGuild() then return false end
  local guild,title,rank=GetGuildInfo("player")
  return guild and guild==BT.GuildName() and eligible(title,rank)
end
local function mayUseInvites() return G.InvitesOn() and G.CanView() end
local function nameKey(n) return BT.Short(n):lower() end
local function validInvite(r)
  return type(r) == "table" and type(r.a) == "string" and r.a ~= "" and type(r.b) == "string" and r.b ~= ""
    and type(r.t) == "number"
end
local function inviteSig(r) return nameKey(r.a) .. "|" .. nameKey(r.b) .. "|" .. r.t end
local index                         -- of the kept invitations, by the invited name (see inviteIndex)

-- Adds the list's invitations to the kept ones. A saved event's date never
-- changes, so a kept copy is known by its inviter, invited and date.
local function keepInvites(d, received)
  if not mayUseInvites() then return 0 end
  local kept, seen, shared = {}, {}, {}
  local function add(r)
    local sig=inviteSig(r)
    if not seen[sig] then
      kept[#kept+1]=r
      seen[sig]=r
    elseif not r.via then
      seen[sig].via=nil
    end
  end
  for _, r in ipairs(type(d.invites) == "table" and d.invites or {}) do
    if validInvite(r) then
      if r.via then shared[#shared+1]=r else add(r) end
    end
  end
  local added = 0
  for _, e in ipairs(d.list) do
    if type(e) == "table" and e.k == "invite" and validInvite(e) and e.a ~= "?" then
      if not seen[inviteSig(e)] then added=added+1 end
      add({t=e.t,a=e.a,b=e.b})
    end
  end
  for _,r in ipairs(received or {}) do shared[#shared+1]=r end
  for _,r in ipairs(shared) do
    -- Different clients can date the same hourly event one hour apart.
    local duplicate=false
    for delta=-HOUR,HOUR,HOUR do
      local prior=seen[inviteSig({a=r.a,b=r.b,t=r.t+delta})]
      if prior then duplicate=true; break end
    end
    if not duplicate then add(r) end
  end
  -- Remember departures even after the rolling log loses them. Times are
  -- rounded to hours, so a same-hour exit cannot prove a current inviter.
  local exits = {}
  for _, e in ipairs(d.list) do
    local gone = (e.k == "quit" and e.a) or (e.k == "remove" and e.b)
    if type(gone) == "string" and type(e.t) == "number" then
      local k = nameKey(gone)
      exits[k] = math.max(exits[k] or 0, e.t)
    end
  end
  for _, r in ipairs(kept) do
    local gone = exits[nameKey(r.b)]
    if gone and gone >= r.t then r.departed = true end
  end
  -- A peer cannot evict server observations by filling the archive.
  if #kept>MAX_INVITES then
    table.sort(kept,function(x,y)
      if (x.via==nil)~=(y.via==nil) then return x.via==nil end
      return x.t>y.t
    end)
    for i=#kept,MAX_INVITES+1,-1 do kept[i]=nil end
  end
  table.sort(kept, function(x, y) return x.t > y.t end)
  -- Assign stable local sequence numbers once, newest first on migration.
  for _,r in ipairs(kept) do
    if not r.seq then
      d.serial=(d.serial or 0)+1
      r.seq=d.serial
    end
  end
  d.invites = kept
  index = nil
  return added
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
local function merge(d, read)
  local list = d.list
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
  keepInvites(d)
  for i = #list, MAX_RECORDS + 1, -1 do list[i] = nil end
  return added
end

local function read()
  local d = G.CanView() and data()
  if not d or not G.Available() or not G.CanView() then return 0 end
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
  local added = merge(d, events)
  d.read = BT.Now()
  -- quick exits (joined and left within a day) for the officers' blacklist
  if BT.IsOfficerSelf() and BT.Blacklist then pcall(BT.Blacklist.Scan, d.list) end
  if G.Refresh then G.Refresh() end
  return added
end

-- ask the game for its log (it answers with GUILD_EVENT_LOG_UPDATE)
local lastQuery = 0
function G.Query()
  if not G.CanView() or not G.Available() or GetTime() - lastQuery < 10 then return end
  lastQuery = GetTime()
  pcall(QueryGuildEventLog)
end
BT.On("GUILD_EVENT_LOG_UPDATE", function() read() end)
-- officers: read it at login and every 10 minutes (it only keeps the latest events)
BT.On("PLAYER_LOGIN", function()
  BT.After(30, function() if G.CanView() then G.Query() end end)
end)
C_Timer.NewTicker(600, function() if G.CanView() then G.Query() end end)

function G.Summary()
  local d = data()
  if not G.Available() then return L.glog_unavailable end
  if not d or not d.read then return L.glog_never end
  return BT.Lf("glog_summary", #d.list, BT.Bounty.Ago(d.read))
end

-- The kept invitations of my guild, newest first (officers, while it is on).
function G.Invites()
  local d = mayUseInvites() and data()
  if d and (type(d.invites)~="table" or not d.serial and #d.invites>0) then keepInvites(d) end
  return d and d.invites or {}
end

-- the latest kept invitation of each invited name (built once per change: a
-- tooltip asks for every character of a player)
local function inviteIndex()
  local inv = G.Invites()
  if not index or index.src ~= inv or index.n ~= #inv then
    local by = {}
    for _, r in ipairs(inv) do
      if validInvite(r) then
        local k = nameKey(r.b)
        if not by[k] then
          by[k] = r
        elseif by[k].t == r.t and nameKey(by[k].a) ~= nameKey(r.a) then
          by[k] = {t=r.t, departed=true, a=r.a}
        end
      end
    end
    index = { src = inv, n = #inv, by = by }
  end
  return index.by
end

-- Who invited this member, and when: the latest invitation kept for the name.
-- No answer when the member left after it (the invitation that brought the
-- member back was missed).
function G.InvitedBy(name)
  if type(name) ~= "string" or name == "" then return nil end
  local key = nameKey(name)
  local r = inviteIndex()[key]
  if not r or r.departed then return nil end
  return r.a, r.t, r.via
end

-- the same as one line of text ("Name: invited by Name (date)"), or nil
function G.InvitedLine(name)
  local by, t, via = G.InvitedBy(name)
  if not by then return nil end
  local line=BT.Lf("glog_invited_by", BT.Short(name), BT.Short(by), date("%d/%m/%Y", t))
  return line.." · "..(via and BT.Lf("glog_shared",via) or L.glog_server)
end

-- the setting (Settings.lua): officers turn it on or off. Turned on, what the
-- log still holds is kept at once.
function G.InvitesChanged()
  local d = data()
  if d then keepInvites(d) end
  if G.Refresh then G.Refresh() end
end
function G.ToggleInvites()
  if not G.CanView() then return false end
  BT.db.inviteRecord = BT.db.inviteRecord == false
  G.InvitesChanged()
  return true
end

local FILTERS = { "all", "ranks", "joins", "leaves", "invites" }   -- (the last: the kept invitations, while that is on)
local FILTER_KINDS = {
  ranks = { promote = true, demote = true },
  joins = { invite = true, join = true },
  leaves = { remove = true, quit = true },
}
local win, list, filterBtn, search, status
local filterIdx = 1
local function filterCount() return mayUseInvites() and #FILTERS or #FILTERS - 1 end
local function filterNow()
  if not BT.IsOfficerSelf() then return "invites" end
  if filterIdx > filterCount() then filterIdx = 1 end
  return FILTERS[filterIdx]
end

local function lineFor(e)
  local a = BT.FullName(e.a)
  local b = e.b and BT.FullName(e.b) or "?"
  if e.k == "promote" or e.k == "demote" then
    local function rank(name, n) return UI.RankLabel(name or "?",n and n-1) .. (n and (" |cff978f9a(" .. n .. ")|r") or "") end
    local change = (e.from and (rank(e.from, e.fn) .. "  ->  ") or "") .. rank(e.r, e.rn)
    return BT.Lf(e.k == "promote" and "glog_promote" or "glog_demote", a, b), change
  elseif e.k == "invite" then return BT.Lf("glog_invite", a, b), e.archive and (e.via and BT.Lf("glog_shared",e.via) or L.glog_server) or ""
  elseif e.k == "join" then return BT.Lf("glog_join", a), ""
  elseif e.k == "remove" then return BT.Lf("glog_remove", a, b), ""
  else return BT.Lf("glog_quit", a), "" end
end

local function rows()
  local d = data()
  local out = {}
  if not d or not G.CanView() then return out end
  local filter = filterNow()
  local only = FILTER_KINDS[filter]
  local q = (search and search:GetText() or ""):lower()
  local function matches(e) return q == "" or e.a:lower():find(q, 1, true) or (e.b and e.b:lower():find(q, 1, true)) end
  if filter == "invites" then
    for _, r in ipairs(G.Invites()) do
      if validInvite(r) and matches(r) then out[#out + 1] = { t = r.t, k = "invite", a = r.a, b = r.b, via=r.via, archive=true } end
    end
    return out
  end
  for _, e in ipairs(d.list) do
    if (not only or only[e.k]) and matches(e) then
      out[#out + 1] = e
    end
  end
  return out
end

function G.Refresh()
  if not win or not win:IsShown() then return end
  if not G.CanView() then win:Hide(); return end
  list:SetData(rows(), true)
  local filter = filterNow()
  filterBtn:SetLabel(BT.Lf("glog_filter", L["glog_f_" .. filter]))
  status:SetText(filter == "invites" and BT.Lf("glog_inv_summary", #G.Invites()) or G.Summary())
  win.empty:SetShown(#list.data == 0)
end

local function cycle(dir)
  filterNow()                                       -- (back to the first when the kept invitations went away)
  filterIdx = (filterIdx - 1 + dir) % filterCount() + 1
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
    for i=BT.IsOfficerSelf() and 1 or #FILTERS,filterCount() do
      items[i]={text=L["glog_f_"..FILTERS[i]],onClick=function() filterIdx=i;G.Refresh() end}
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


-- Private, incremental pulls. Only the invitation archive is exchanged.
-- The sender is always the live roster peer, never a name inside the payload.
do
  local C=BT.Comms
  local PAGE=16
  local pending, nextPoll={}, {}
  local function scope()
    if not mayUseInvites() then return end
    local cfg=BT.MyGuildCfg()
    local rules=BT.Ruleset()
    if cfg and cfg.key and rules and cfg.ruleset==rules then
      return cfg.key,rules,BT.Identity()
    end
  end
  local function peer(who)
    local row=BT.roster and BT.roster[who]
    if not row or who==BT.me or not row.online or not row.index or not row.full then return end
    local ok,full,title,rank,_,_,_,_,_,online=pcall(GetGuildRosterInfo,row.index)
    if ok and not secret(full) and not secret(title) and not secret(rank) and not secret(online)
        and online and full==row.full and BT.Short(full)==who and rank==row.rankIndex
        and eligible(title,rank) then return full end
  end
  function G.Guard(target)
    local _,_,id=scope()
    local actor=BT.me
    return function()
      local _,_,now=scope()
      return id~=nil and now==id and actor==BT.me and target~=nil and peer(BT.Short(target))==target
    end
  end
  local function allowed(who,dist,gk,rules)
    local key,rs,id=scope()
    if id and dist=="WHISPER" and key==gk and rs==rules and peer(who) then return id end
  end
  local function name(s)
    return type(s)=="string" and #s<=40 and s:find("%S") and not s:find("[%c|%^%?]")
  end
  local function number(s)
    if type(s)=="string" and #s<=12 and s:match("^%d+$") then return tonumber(s) end
  end
  -- A cursor advances only after the complete page arrives. A new archive
  -- gets a new stream ID so a reset does not strand an old cursor.
  function G.Sync()
    local _,rules,id=scope()
    if not id then return end
    local d=data()
    d.cursors=d.cursors or {}
    local now=GetTime()
    for who,p in pairs(pending) do
      if now>p.untilAt or id~=p.id then pending[who]=nil end
    end
    for who,at in pairs(nextPoll) do
      if now>at+300 then nextPoll[who]=nil end
    end
    local peers={}
    for who,row in pairs(BT.roster) do
      if row.online and eligible(row.rank,row.rankIndex) and (nextPoll[who] or 0)<=now and peer(who) then
        peers[#peers+1]=who
      end
    end
    table.sort(peers,function(a,b) return (nextPoll[a] or 0)<(nextPoll[b] or 0) end)
    for i=1,math.min(3,#peers) do
      local who=peers[i]
      local cursor=d.cursors[who] or {}
      local token=tostring(math.random(100000,999999))
      pending[who]={id=id,token=token,untilAt=now+60,rows={},count=0}
      nextPoll[who]=now+90
      C.Whisper(peer(who),"GIQ1",rules,token,cursor.stream or "0",cursor.seq or 0)
    end
  end
  C.On("GIQ1",function(who,dist,gk,rules,token,stream,after,...)
    if not allowed(who,dist,gk,rules) or select("#",...)>0 or not number(token)
        or not number(stream) or not number(after) or not BT.Security.Budget("gi:"..who,1,12) then return end
    if C.PacedCount and C.PacedCount()>100 then return end
    local d=data()
    d.stream=d.stream or tostring(math.random(10000000,99999999))
    local cursor=stream==d.stream and tonumber(after) or 0
    local page={}
    for _,r in ipairs(G.Invites()) do
      if r.seq and r.seq>cursor and not r.departed and name(r.a) and name(r.b) then page[#page+1]=r end
    end
    table.sort(page,function(a,b) return a.seq<b.seq end)
    local n=math.min(PAGE,#page)
    local target=peer(who)
    for i=1,n do
      local r=page[i]
      C.Paced(target,3,"GID1",rules,token,d.stream,i,n,r.seq,r.t,r.a,r.b)
    end
  end)
  C.On("GID1",function(who,dist,gk,rules,token,stream,i,n,seq,t,a,b,...)
    local p=pending[who]
    if not p or token~=p.token or GetTime()>p.untilAt or select("#",...)>0
        or p.id~=allowed(who,dist,gk,rules) then return end
    i,n,seq,t=number(i),number(n),number(seq),number(t)
    if not number(stream) or not i or not n or i<1 or i>n or n>PAGE or not seq or seq<1
        or not t or t<1 or t>BT.Now() or t%HOUR~=0 or not name(a) or not name(b)
        or p.rows[i] or (p.stream and (p.stream~=stream or p.n~=n)) then return end
    p.rows[i]={t=t,a=a,b=b,via=who}
    p.stream,p.n,p.count,p.last=stream,n,p.count+1,math.max(p.last or 0,seq)
    if p.count<n then return end
    pending[who]=nil
    local d=data()
    keepInvites(d,p.rows)
    d.cursors[who]={stream=stream,seq=p.last,at=BT.Now()}
    BT.Security.Cap(d.cursors,100,"at")
    if n==PAGE then nextPoll[who]=GetTime()+12 end
    G.Refresh()
  end)
  C_Timer.NewTicker(15,G.Sync)
  BT.On("GUILD_ROSTER_UPDATE",function()
    if not G.CanView() then
      pending,nextPoll={},{}
      G.Refresh()
    elseif win and win:IsShown() and not BT.IsOfficerSelf() then
      G.Refresh()
    end
  end)
end

function G.Open()
  if not BT.db then return end
  if not G.CanView() then BT.Print(L.glog_officers_only) return end
  if not win then build() end
  win:Show()
  win:Raise()
  G.Sync()
  G.Query()
  G.Refresh()
end

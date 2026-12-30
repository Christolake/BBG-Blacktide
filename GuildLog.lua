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
--  ONE EXCEPTION, asked for by the guild's officers: the invitations kept
--  apart (below) are shared between my guild's officers, so an invitation one
--  officer's PC read reaches the others. Such an entry says who shared it.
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
  local d = BT.db.guildLog[g]
  if not d then d = { since = BT.Now(), list = {} }; BT.db.guildLog[g] = d end
  d.list = d.list or {}
  return d
end

-- ---------------------------------------------------------------------------
--  Invitations, kept apart: who invited whom. The list above holds every kind
--  of event, so in a busy guild its oldest invitations give way to rank
--  changes and departures; these stay. Officers only, on this PC, and an
--  officer can turn it off (Quarterdeck > Warchief's Tent): then nothing new
--  is kept apart and nothing of it is shown; what was kept stays saved.
-- ---------------------------------------------------------------------------
function G.InvitesOn() return BT.db ~= nil and BT.db.inviteRecord ~= false end
local function mayUseInvites() return G.InvitesOn() and BT.IsOfficerSelf() end
local function nameKey(n) return BT.Short(n):lower() end
local function validInvite(r)
  return type(r) == "table" and type(r.a) == "string" and r.a ~= "" and type(r.b) == "string" and r.b ~= ""
    and type(r.t) == "number"
end
local function inviteSig(r) return nameKey(r.a) .. "|" .. nameKey(r.b) .. "|" .. r.t end
-- of the kept invitations (see inviteIndex); `rev` counts their rebuilds
local index, rev = nil, 0

-- Two officers reading one event do not get the same date: the game gives its
-- age in whole hours (and an old event's in days). The same inviter and
-- invited that close are one invitation: the closest one kept.
local function near(t1, t2)
  local tol = (BT.Now() - math.min(t1, t2) > 20 * DAY) and 3 * DAY or 3 * HOUR
  return math.abs(t1 - t2) <= tol
end
local function pairKey(r) return nameKey(r.a) .. "|" .. nameKey(r.b) end
local function known(byPair, r)
  local best
  for _, o in ipairs(byPair[pairKey(r)] or {}) do
    if near(o.t, r.t) and (not best or math.abs(o.t - r.t) < math.abs(best.t - r.t)) then best = o end
  end
  return best
end
local function remember(byPair, r)
  local k = pairKey(r)
  byPair[k] = byPair[k] or {}
  table.insert(byPair[k], r)
end
-- Each kept invitation has a number (`q`), counted up on this PC as it is
-- kept: another officer asks for "yours after number N" (see the sharing below).
local function nextSeq(d)
  d.inviteSeq = (tonumber(d.inviteSeq) or 0) + 1
  return d.inviteSeq
end
-- Past the limit the oldest go - those another officer shared before any my
-- own game recorded.
local function settle(d, kept)
  table.sort(kept, function(x, y) return x.t > y.t end)
  for i = #kept, 1, -1 do
    if #kept <= MAX_INVITES then break end
    if kept[i].s ~= nil then table.remove(kept, i) end
  end
  for i = #kept, MAX_INVITES + 1, -1 do kept[i] = nil end
  d.invites = kept
  index, rev = nil, rev + 1
end

-- Adds the list's invitations to the kept ones (newest first, so of two that
-- pass for one the later stays). Returns the new ones. One that an officer
-- shared and my own game now shows is mine: it no longer names that officer.
local function keepInvites(d)
  if not mayUseInvites() then return {} end
  local kept, byPair, seen, unnumbered = {}, {}, {}, {}
  for _, r in ipairs(type(d.invites) == "table" and d.invites or {}) do
    if validInvite(r) and not seen[inviteSig(r)] then
      kept[#kept + 1] = r
      seen[inviteSig(r)] = true
      remember(byPair, r)
      if type(r.q) ~= "number" then unnumbered[#unnumbered + 1] = r end
    end
  end
  local added = {}
  for _, e in ipairs(d.list) do
    if type(e) == "table" and e.k == "invite" and validInvite(e) and e.a ~= "?" then
      local mine = known(byPair, e)
      if mine then
        if mine.s ~= nil then mine.s, mine.t = nil, e.t end      -- (with my game's date for it)
      else
        local r = { t = e.t, a = e.a, b = e.b }
        kept[#kept + 1] = r
        remember(byPair, r)
        added[#added + 1] = r
        unnumbered[#unnumbered + 1] = r
      end
    end
  end
  table.sort(unnumbered, function(x, y) return x.t < y.t end)      -- (numbered oldest first)
  for _, r in ipairs(unnumbered) do r.q = nextSeq(d) end
  settle(d, kept)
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
  local fresh = keepInvites(d)
  if G.ShareInvites then G.ShareInvites(fresh) end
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

-- The kept invitations of my guild, newest first (officers, while it is on).
function G.Invites()
  local d = mayUseInvites() and data()
  return d and type(d.invites) == "table" and d.invites or {}
end

-- the latest kept invitation of each invited name (built once per change: a
-- tooltip asks for every character of a player)
local function inviteIndex()
  local inv = G.Invites()
  if not index or index.src ~= inv or index.n ~= #inv or index.rev ~= rev then
    local by = {}
    for _, r in ipairs(inv) do
      if validInvite(r) then
        local k = nameKey(r.b)
        if not by[k] then by[k] = r end
      end
    end
    index = { src = inv, n = #inv, rev = rev, by = by }
  end
  return index.by
end

-- Left or was removed after that date, by the log: whoever is a member now
-- came back by an invitation that was not read.
local function leftSince(key, t)
  local d = data()
  for _, e in ipairs(d and d.list or {}) do                 -- (newest first)
    if type(e) ~= "table" or type(e.t) ~= "number" or e.t <= t then return false end
    local gone = (e.k == "quit" and e.a) or (e.k == "remove" and e.b)
    if type(gone) == "string" and nameKey(gone) == key then return true end
  end
  return false
end

-- Who invited this member, and when: the latest invitation kept for the name
-- (and the officer who shared it, when my own game did not record it).
-- No answer when the member left after it (the invitation that brought the
-- member back was missed).
function G.InvitedBy(name)
  if type(name) ~= "string" or name == "" then return nil end
  local key = nameKey(name)
  local r = inviteIndex()[key]
  if not r or leftSince(key, r.t) then return nil end
  return r.a, r.t, type(r.s) == "string" and r.s or nil
end

-- the same as one line of text ("Name: invited by Name (date)"), or nil
function G.InvitedLine(name)
  local by, t, shared = G.InvitedBy(name)
  if not by then return nil end
  if shared then return BT.Lf("glog_invited_by_shared", BT.Short(name), BT.Short(by), date("%d/%m/%Y", t), shared) end
  return BT.Lf("glog_invited_by", BT.Short(name), BT.Short(by), date("%d/%m/%Y", t))
end

-- the setting (Settings.lua): officers turn it on or off. Turned on, what the
-- log still holds is kept at once.
function G.InvitesChanged()
  local d = data()
  if d then keepInvites(d) end
  if G.Refresh then G.Refresh() end
end
function G.ToggleInvites()
  if not BT.db or not BT.IsOfficerSelf() then return false end
  BT.db.inviteRecord = BT.db.inviteRecord == false
  G.InvitesChanged()
  if G.Hello then G.Hello() end
  return true
end

-- ---------------------------------------------------------------------------
--  Sharing the kept invitations with my guild's other officers
--  By whisper, officer to officer of MY guild (the rank is the roster's, the
--  server's own), and only while it is on at both ends.
--    * GIV: "of yours I have up to number N" (with the name of the store N
--      belongs to: a new one starts again from nothing). The other end sends
--      what it kept after N, and answers once with the same question.
--    * GIE: invitations, "date,inviter,invited;...". A run says which numbers
--      it covers, so the receiver knows how far it has that officer's.
--  So an invitation crosses between two officers once, not at every login.
--  What a read adds goes to the officers online at once. An entry taken from
--  another officer says who shared it (`s`); its date is never changed, and
--  one my own game recorded is never touched.
-- ---------------------------------------------------------------------------
local PER_MESSAGE = 190             -- bytes of invitations in one whisper
local SHARE_AT_ONCE = 20            -- a read that adds more says hello instead
local MAX_RUN = 500                 -- whispers to one officer per question (the rest at the next)
local BUSY = 1000                   -- whispers already waiting (Comms' paced queue): no new run starts
local EARLIEST = 1100000000         -- (2004: no guild is older)
local helloDone = false
local function maySync()
  return mayUseInvites() and BT.RealOfficerSelf() and type(BT.Comms) == "table"
end
function G.CanSend() return maySync() end              -- (Comms.lua asks again as each whisper leaves)
local function officersOnline()
  local out = {}
  for name, m in pairs(BT.roster or {}) do
    if m.online and BT.IsOfficerName(name) and not BT.IsMe(name) then out[#out + 1] = BT.WhisperTarget(name) end
  end
  return out
end
local function wire(n) return (BT.Short(n):gsub("[,;%^]", " ")) end
local function entryText(r) return string.format("%d", r.t) .. "," .. wire(r.a) .. "," .. wire(r.b) end

-- my store's name: made once, so numbers from before a lost save are not mistaken for today's
local function storeId(d)
  if type(d.inviteId) ~= "string" or d.inviteId == "" then
    d.inviteId = string.format("%d%04d", BT.Now(), math.random(0, 9999))
  end
  return d.inviteId
end
-- how far I have that officer's (with `id`: of that store, from nothing when it is a new one)
local function cursor(d, who, id)
  if type(d.invitePeers) ~= "table" then d.invitePeers = {} end
  local k = nameKey(who)
  local c = d.invitePeers[k]
  if type(c) ~= "table" or type(c.id) ~= "string" or type(c.q) ~= "number" then c = nil end
  if id and (not c or c.id ~= id) then
    local n = 0
    for _ in pairs(d.invitePeers) do n = n + 1 end
    if n >= 100 then                                       -- (who is no longer an officer makes room)
      local officers = {}
      for name in pairs(BT.roster or {}) do
        if BT.IsOfficerName(name) then officers[nameKey(name)] = true end
      end
      for name in pairs(d.invitePeers) do
        if not officers[name] then d.invitePeers[name] = nil end
      end
    end
    c = { id = id, q = 0 }
    d.invitePeers[k] = c
  end
  return c
end

-- what I kept after number `start`, oldest first, to one officer
local function sendSince(target, d, start)
  local id = storeId(d)
  if BT.Comms.PacedTo and BT.Comms.PacedTo(target, "GIE", id) > 0 then return end   -- (a run to them is still leaving)
  if BT.Comms.PacedCount and BT.Comms.PacedCount() > BUSY then return end           -- (the officers' other exchanges go first)
  local top = tonumber(d.inviteSeq) or 0
  if start > top then start = 0 end
  local theirs, list = nameKey(target), {}
  for _, r in ipairs(type(d.invites) == "table" and d.invites or {}) do
    -- (not what that officer shared with me - unless they ask from nothing: a lost save gets its own back)
    if validInvite(r) and type(r.q) == "number" and r.q > start
      and not (start > 0 and type(r.s) == "string" and nameKey(r.s) == theirs) then
      list[#list + 1] = r
    end
  end
  table.sort(list, function(x, y) return x.q < y.q end)
  local buf, len, from, sent = {}, 0, start, 0
  local function flush(to)
    if sent >= MAX_RUN then return false end
    if BT.Comms.Paced(target, 4, "GIE", id, tostring(from), tostring(to), table.concat(buf, ";")) == false then return false end
    sent, from, buf, len = sent + 1, to, {}, 0
    return true
  end
  for i, r in ipairs(list) do
    local s = entryText(r)
    if #buf > 0 and len + #s + 1 > PER_MESSAGE and not flush(list[i - 1].q) then return end
    buf[#buf + 1] = s
    len = len + #s + 1
  end
  if #buf > 0 or from < top then flush(top) end
end

function G.Hello()
  local d = maySync() and data()
  if not d then return false end
  local targets = officersOnline()
  for _, t in ipairs(targets) do
    local c = cursor(d, t)
    BT.Comms.Whisper(t, "GIV", c and c.id or "", tostring(c and c.q or 0), "")
  end
  return #targets > 0
end

-- what a read just added: to the officers online (many: a hello, they ask for them)
function G.ShareInvites(list)
  if type(list) ~= "table" or #list == 0 or not maySync() then return end
  if #list > SHARE_AT_ONCE then
    if helloDone then G.Hello() end
    return
  end
  local targets = officersOnline()
  if #targets == 0 then return end
  local buf, len = {}, 0
  local function flush()
    for _, t in ipairs(targets) do BT.Comms.Paced(t, 4, "GIE", "", "", "", table.concat(buf, ";")) end
    buf, len = {}, 0
  end
  for _, r in ipairs(list) do
    local s = entryText(r)
    if #buf > 0 and len + #s + 1 > PER_MESSAGE then flush() end
    buf[#buf + 1] = s
    len = len + #s + 1
  end
  flush()
end

local function fromOfficer(sender, dist)
  return dist == "WHISPER" and maySync() and type(sender) == "string" and not BT.IsMe(sender)
    and BT.IsOfficerName(sender)
end
local function wholeNumber(v)
  v = tonumber(v)
  if not v or v ~= v or v < 0 or v > 2 ^ 40 then return nil end
  return math.floor(v)
end

-- the kept invitations by inviter and invited, for the entries that arrive
local book
local function pairsOf(d)
  if type(d.invites) ~= "table" then d.invites = {} end
  if not book or book.src ~= d.invites or book.rev ~= rev then
    local byPair = {}
    for _, r in ipairs(d.invites) do
      if validInvite(r) then remember(byPair, r) end
    end
    book = { src = d.invites, rev = rev, byPair = byPair }
  end
  return book.byPair
end
local refreshWaiting = false
local function refreshSoon()
  if refreshWaiting then return end
  refreshWaiting = true
  BT.After(1, function() refreshWaiting = false; if G.Refresh then G.Refresh() end end)
end

if type(BT.Comms) == "table" and BT.Comms.On then
  BT.Comms.On("GIV", function(sender, dist, gk, id, q, reply)
    if not fromOfficer(sender, dist) then return end
    if not BT.Security.Budget("glog_v:" .. sender, 6, 600) then return end
    local d = data()
    if not d then return end
    local target = BT.WhisperTarget(sender)
    sendSince(target, d, (id == storeId(d)) and wholeNumber(q) or 0)
    if reply ~= "r" then                                  -- (one answer, no loops)
      local c = cursor(d, sender)
      BT.Comms.Whisper(target, "GIV", c and c.id or "", tostring(c and c.q or 0), "r")
    end
  end)

  BT.Comms.On("GIE", function(sender, dist, gk, id, from, to, payload)
    if not fromOfficer(sender, dist) or type(payload) ~= "string" then return end
    if not BT.Security.Budget("glog_e:" .. sender, 2500, 600) then return end
    local d = data()
    if not d then return end
    local byPair = pairsOf(d)
    local latest, added = BT.Now() + 300, 0
    for s in payload:gmatch("[^;]+") do
      local t, a, b = s:match("^(%d+),([^,]*),([^,]*)$")
      local r = { t = wholeNumber(t), a = clean(a), b = clean(b), s = clean(BT.Short(sender)) }
      if validInvite(r) and r.t >= EARLIEST and r.t <= latest and r.a ~= "?" and not known(byPair, r) then
        r.q = nextSeq(d)
        local at = #d.invites + 1                           -- (kept newest first)
        for i, o in ipairs(d.invites) do
          if type(o) ~= "table" or type(o.t) ~= "number" or o.t < r.t then at = i break end
        end
        table.insert(d.invites, at, r)
        remember(byPair, r)
        added = added + 1
      end
    end
    if added > 0 then
      index = nil
      if #d.invites > MAX_INVITES then settle(d, d.invites) end
      refreshSoon()
    end
    -- this run covered that officer's numbers from..to: I have theirs up to `to`
    from, to = wholeNumber(from), wholeNumber(to)
    if type(id) == "string" and id ~= "" and from and to then
      local c = cursor(d, sender, id)
      if from <= c.q and to > c.q then c.q = to end
    end
  end)
end
BT.On("PLAYER_LOGIN", function()
  BT.After(100, function()
    helloDone = true
    if not G.Hello() then BT.After(200, function() G.Hello() end) end   -- (nobody yet: the roster may still be loading)
  end)
end)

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
  elseif e.k == "invite" then return BT.Lf("glog_invite", a, b), type(e.s) == "string" and BT.Lf("glog_tip_shared", e.s) or ""
  elseif e.k == "join" then return BT.Lf("glog_join", a), ""
  elseif e.k == "remove" then return BT.Lf("glog_remove", a, b), ""
  else return BT.Lf("glog_quit", a), "" end
end

local function rows()
  local d = data()
  local out = {}
  if not d then return out end
  local filter = filterNow()
  local only = FILTER_KINDS[filter]
  local q = (search and search:GetText() or ""):lower()
  local function matches(e) return q == "" or e.a:lower():find(q, 1, true) or (e.b and e.b:lower():find(q, 1, true)) end
  if filter == "invites" then
    for _, r in ipairs(G.Invites()) do
      if validInvite(r) and matches(r) then out[#out + 1] = { t = r.t, k = "invite", a = r.a, b = r.b, s = r.s } end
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
    for i=1,filterCount() do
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

function G.Open()
  if not BT.db then return end
  if not BT.IsOfficerSelf() then BT.Print(L.glog_officers_only) return end
  if not win then build() end
  win:Show()
  win:Raise()
  G.Query()
  G.Refresh()
end

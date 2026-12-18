local ADDON, BT = ...

-- ============================================================================
--  Voyages (Tavern): the guild's sailing dates - raids, PvP nights, RP evenings,
--  meetings. A list of upcoming events, everybody answers Going / Maybe / No.
--
--  * Officers (real rank, checked on the server's roster) create, edit and delete
--    voyages; the whole guild receives them over the guild's addon channel.
--  * Everybody answers for themselves ("VR"): the answer belongs to the sender's
--    character name, which the game vouches for.
--  * Guilds of WoW (GoW): an officer who runs the GoW sync app can pass its events on
--    to the guild (V.ImportGoW) when they are not in the game's calendar.
--  * The game's CALENDAR is read too (V.Cal): Guilds of WoW creates its events
--    there, so they show for everybody; answering one answers in the calendar,
--    which GoW passes on to its website and Discord. Our own voyages stay in the
--    game: the detail pane reminds everybody to answer on Discord too.
--
--  Stored per guild in BT.db.voyagesByGuild[guild] = { events = { [id] = event }, gone = { [id] = rev } }
--  event = { id, rev, t (UTC epoch), kind (1..5), src ("bt" | "gow"), title, desc, by, rsvp = { [name] = 1|2|3 } }
--
--  Wire (guild channel):
--    VE id rev t kind src title desc    (officers) a voyage
--    VD id rev                          (officers) deleted
--    VR id state                        (anyone) my answer: 1 going, 2 maybe, 3 no, 0 cleared
--    VQ                                 (login) "send me the voyages"
--    VU id rev t kind title desc        (any member) a Guilds of WoW event they
--                                       imported: shown "not yet checked by an
--                                       officer" until an officer confirms it (VE)
--                                       or removes it (VD). Never over an officer's
--                                       voyage, never one an officer removed, no
--                                       reminder banner, at most 25 per member /
--                                       30 in all, GoW ids only ("g...").
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local V = {}
BT.Voyages = V

-- false = the Tavern shows it greyed out ("coming soon") and nothing opens it.
V.ENABLED = true
-- (testing it before it opens for everybody: /bt dev mode on this client opens it)
-- (Rigging can switch Voyages off: no calendar reading, no banners, greyed in the Tavern)
function V.On()
  if BT.db and BT.db.voyagesOn == false then return false end
  return V.ENABLED or (BT.db and BT.db.devMode == true) or false
end

local SHOW_DISCORD_NOTE = true        -- remove when answers can reach Discord / GoW
local KINDS = { "raid", "pvp", "rp", "meeting", "other" }     -- wire: 1..5
local STATE_KEYS = { "yes", "maybe", "no" }                   -- wire: 1..3
local STATE_HEX = { "|cff6fae8f", "|cffe3d8c4", "|cffd8423f" }
local KEEP_PAST = 3 * 86400           -- a finished voyage stays listed this long
local MAX_AHEAD = 400 * 86400
local REMIND = 3600                   -- banner this long before the start
local MAX_UNCHECKED, PER_MEMBER = 30, 25   -- members' Guilds of WoW events not checked yet
local TITLE_MAX, DESC_MAX = 36, 90    -- bytes (the wire message must stay under 250)
local MAX_EVENTS = 60              -- stored voyages per guild (nobody can fill the saved data)
local MAX_GONE = 200               -- remembered deletions

-- ---------------------------------------------------------------------------
--  Data
-- ---------------------------------------------------------------------------
local listeners = {}
function V.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed()
  for _, fn in ipairs(listeners) do pcall(fn) end
end

local function store()
  if not BT.db or not BT.GuildName() then return nil end
  BT.db.voyagesByGuild = BT.db.voyagesByGuild or {}
  local g = BT.GuildName()
  local s = BT.db.voyagesByGuild[g]
  if not s then s = { events = {}, gone = {} }; BT.db.voyagesByGuild[g] = s end
  s.events = s.events or {}
  s.gone = s.gone or {}
  return s
end

local function me() return BT.Short(BT.me or "") end

local function prune()
  local s = store()
  if not s then return end
  local now = BT.Now()
  for id, e in pairs(s.events) do
    if e.t < now - KEEP_PAST then s.events[id] = nil end
  end
  local n = 0
  for id, rev in pairs(s.gone) do
    if rev < now - 120 * 86400 then s.gone[id] = nil else n = n + 1 end
  end
  if n > MAX_GONE then s.gone = {} end           -- (only ever a flood): forget them all
end

local function count(s)
  local n = 0
  for _ in pairs(s.events) do n = n + 1 end
  return n
end

function V.Get(id)
  local s = store()
  -- (the game calendar's own event first: a copy someone shared of a calendar
  -- event carries the same id, but only my calendar has its real answers)
  return (V.Cal and V.Cal.byId[id]) or (s and s.events[id]) or nil
end

-- upcoming (and just finished) voyages, soonest first
function V.List()
  local s = store()
  local out = {}
  if not s then return out end
  prune()
  local cal = V.Cal and V.Cal.list or {}
  local calIds = V.Cal and V.Cal.byId or {}
  for _, e in pairs(s.events) do
    local dup = calIds[e.id] ~= nil                    -- (my calendar has this very event)
    -- a Guilds of WoW event passed on to the guild (by an officer, or a member's
    -- not checked yet) that is now in the game calendar: the calendar's one only
    -- (GoW titles it "Name-GoW123456"; its time may differ by some minutes)
    if e.src == "gow" or (type(e.id) == "string" and e.id:sub(1, 1) == "g") then
      for _, c in ipairs(cal) do
        if math.abs(c.t - e.t) <= 3600 and type(e.title) == "string" and e.title ~= ""
          and (c.cal.title:find(e.title, 1, true) or c.title == e.title) then dup = true break end
      end
    end
    if not dup then out[#out + 1] = e end
  end
  for _, c in ipairs(cal) do out[#out + 1] = c end
  table.sort(out, function(a, b)
    if a.t ~= b.t then return a.t < b.t end
    return a.id < b.id
  end)
  -- One event, however many ways it arrived (Guilds of WoW imports by different
  -- people, an officer's copy titled "Name-GoW123456", the calendar): the same
  -- name, within an hour, shows once - the calendar's, else an officer's, else
  -- the oldest. GoW's key never shows in a name.
  -- the copy to keep: the calendar's, else an officer's; between equals the one
  -- with more answers (the GoW import carries the web's), then GoW's own
  local function answers(e)
    local n = 0
    for _ in pairs(e.rsvp or {}) do n = n + 1 end
    local ok, web = pcall(V.WebAnswers, e)
    for _ in pairs(ok and web or {}) do n = n + 1 end
    return n
  end
  local function better(a, b)
    local ra, rb = a.cal and 3 or (not a.unchecked and 2) or 1, b.cal and 3 or (not b.unchecked and 2) or 1
    if ra ~= rb then return ra > rb end
    local na, nb = answers(a), answers(b)
    if na ~= nb then return na > nb end
    local ga, gb = type(a.id) == "string" and a.id:sub(1, 1) == "g", type(b.id) == "string" and b.id:sub(1, 1) == "g"
    return ga and not gb
  end
  local kept, final = {}, {}
  for _, e in ipairs(out) do e.alsoRsvp = nil end           -- (worked out again each time)
  for _, e in ipairs(out) do
    if type(e.title) == "string" and e.title:find("%-GoW%w+$") then e.title = e.title:gsub("%-GoW%w+$", "") end
    local key = type(e.title) == "string" and e.title:lower() or ""
    local twin
    for i, k in ipairs(kept) do
      if key ~= "" and k.key == key and math.abs(k.e.t - e.t) <= 3600 then twin = i break end
    end
    if not twin then
      kept[#kept + 1] = { key = key, e = e, at = #final + 1 }
      final[#final + 1] = e
    else
      local k = kept[twin]
      local win, lose = k.e, e
      if better(e, k.e) then win, lose = e, k.e end
      -- answers given only on the other copy still count, on screen (nothing
      -- saved is changed): one per character, an answer on the shown copy first
      win.alsoRsvp = win.alsoRsvp or {}
      for who, st in pairs(lose.rsvp or {}) do
        if (win.rsvp or {})[who] == nil and win.alsoRsvp[who] == nil then win.alsoRsvp[who] = st end
      end
      for who, st in pairs(lose.alsoRsvp or {}) do
        if (win.rsvp or {})[who] == nil and win.alsoRsvp[who] == nil then win.alsoRsvp[who] = st end
      end
      final[k.at], k.e = win, win
    end
  end
  return final
end

function V.UpcomingCount()
  local n, now = 0, BT.Now()
  for _, e in ipairs(V.List()) do if e.t >= now then n = n + 1 end end
  return n
end

function V.MyState(e)
  if e and e.cal then return e.my or 0 end
  return e and ((e.rsvp and e.rsvp[me()]) or (e.alsoRsvp and e.alsoRsvp[me()])) or 0
end

-- Who answered, one per player: an alt (a confirmed link) is its main for an
-- event. Which answer counts: on the copy shown, then on another copy of the
-- same event (V.List), then on the web / Discord; the main's own before an alt's.
--   { [main lower] = { name = main, as = the alt it answered with or nil, state, web } }
local function mainOf(name)
  local Lk = BT.Links
  if type(Lk) ~= "table" or type(Lk.MainOf) ~= "function" then return nil end
  local ok, main, status = pcall(Lk.MainOf, name)
  if ok and type(main) == "string" and status == "confirmed" then return BT.Short(main) end
  return nil
end
local function titled(name)
  return (tostring(name):gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end))
end
function V.Answers(e)
  local out = {}
  local function add(who, st, rank, web)
    if not (st == 1 or st == 2 or st == 3) or type(who) ~= "string" or who == "" then return end
    if web then who = titled(who) end
    local main = mainOf(who)
    local key = (main or who):lower()
    local r = rank * 2 + (main and 1 or 0)         -- (the main's own first)
    local cur = out[key]
    if cur and cur.rank <= r then return end
    out[key] = { name = main or who, as = main and who or nil, state = st, web = web or nil, rank = r }
  end
  for who, st in pairs(e and e.rsvp or {}) do add(who, st, 1) end
  for who, st in pairs(e and e.alsoRsvp or {}) do add(who, st, 2) end
  for who, st in pairs(e and V.WebAnswers and V.WebAnswers(e) or {}) do add(who, st, 3, true) end
  return out
end
function V.Counts(e)
  local c, web = { 0, 0, 0 }, 0
  for _, a in pairs(V.Answers(e)) do
    c[a.state] = c[a.state] + 1
    if a.web then web = web + 1 end
  end
  return c[1], c[2], c[3], web
end

-- a voyage accepted from the wire / the form: nil when it is not valid
local function valid(id, t, kind, title, desc)
  id = tostring(id or "")
  if id == "" or #id > 16 or id:find("[^%w%-_]") then return nil end
  t, kind = tonumber(t), tonumber(kind)
  local now = BT.Now()
  if not t or t < now - KEEP_PAST or t > now + MAX_AHEAD then return nil end
  if not kind or kind < 1 or kind > #KINDS or kind ~= math.floor(kind) then return nil end
  title = BT.SafeName(title, TITLE_MAX)
  if title == "" then return nil end
  return id, math.floor(t), kind, title, BT.SafeName(desc, DESC_MAX)
end

local function sendEvent(e)
  BT.Comms.Broadcast("VE", e.id, e.rev, e.t, e.kind, e.src or "bt", e.title, e.desc or "")
end

-- officers: create or edit (id given = edit that one)
function V.Save(id, t, kind, title, desc, src)
  if not BT.IsOfficerSelf() then return false, "voy_err_officer" end
  local s = store()
  if not s then return false, "voy_err_guild" end
  local newId = id or (string.format("%x", BT.Now()) .. string.format("%03x", math.random(0, 4095)))
  local vid, vt, vk, vtitle, vdesc = valid(newId, t, kind, title, desc)
  if not vid then return false, "voy_err_invalid" end
  local old = s.events[vid]
  if not old and count(s) >= MAX_EVENTS then return false, "voy_err_full" end
  local e = old or { rsvp = {} }
  e.id, e.t, e.kind, e.title, e.desc = vid, vt, vk, vtitle, vdesc
  e.src = src or e.src or "bt"
  e.unchecked = nil                                   -- (an officer's word: checked)
  e.by = BT.Short(BT.me or "")
  e.rev = math.max(BT.Now(), (old and old.rev or 0) + 1)
  s.events[vid] = e
  s.gone[vid] = nil
  sendEvent(e)
  changed()
  return true, vid
end

-- a member's Guilds of WoW event: kept and sent as "not yet checked by an officer"
local function uncheckedRoom(s, who, id)
  if s.gone[id] then return false end                       -- (an officer removed it: never back)
  local old = s.events[id]
  if old then return old.unchecked == true end             -- (never over an officer's voyage)
  local n, mine = 0, 0
  for _, e in pairs(s.events) do
    if e.unchecked then n = n + 1; if e.by == who then mine = mine + 1 end end
  end
  return n < MAX_UNCHECKED and mine < PER_MEMBER and count(s) < MAX_EVENTS
end

function V.SaveUnchecked(id, t, kind, title, desc)
  local s = store()
  if not s or not BT.InGuild() then return false end
  if type(id) ~= "string" or not id:match("^g%w+$") then return false end
  local vid, vt, vk, vtitle, vdesc = valid(id, t, kind, title, desc)
  if not vid or not uncheckedRoom(s, me(), vid) then return false end
  local old = s.events[vid]
  local e = old or { rsvp = {} }
  e.id, e.t, e.kind, e.title, e.desc = vid, vt, vk, vtitle, vdesc
  e.src, e.by, e.unchecked = "gow", me(), true
  e.rev = math.max(BT.Now(), (old and old.rev or 0) + 1)
  s.events[vid] = e
  BT.Comms.Broadcast("VU", e.id, e.rev, e.t, e.kind, e.title, e.desc or "")
  changed()
  return true
end

function V.Delete(id)
  local s = store()
  if not s or not BT.IsOfficerSelf() or not s.events[id] then return false end
  local rev = math.max(BT.Now(), (s.events[id].rev or 0) + 1)
  s.events[id] = nil
  s.gone[id] = rev
  BT.Comms.Broadcast("VD", id, rev)
  changed()
  return true
end

-- everybody: Going / Maybe / No (state 0 clears)
function V.Respond(id, state)
  local e = V.Get(id)
  if not e or not BT.InGuild() then return end
  state = tonumber(state) or 0
  if e.cal then V.Cal.Respond(e, state) return end           -- the game's calendar answers
  e.rsvp = e.rsvp or {}
  e.rsvp[me()] = (state >= 1 and state <= 3) and state or nil
  BT.Comms.Broadcast("VR", id, state)
  changed()
end

-- ---------------------------------------------------------------------------
--  Receiving
-- ---------------------------------------------------------------------------
local lastVE = 0

BT.Comms.On("VE", function(sender, dist, gk, id, rev, t, kind, src, title, desc)
  if dist ~= "GUILD" or not BT.IsOfficerName(sender) then return end      -- real officers only
  local s = store()
  if not s then return end
  if not BT.Security.Budget("voy_e:" .. BT.Short(sender), 60, 60) then return end
  rev = tonumber(rev) or 0
  local vid, vt, vk, vtitle, vdesc = valid(id, t, kind, title, desc)
  if not vid then return end
  lastVE = GetTime()
  if rev > BT.Now() + 300 then return end
  local old = s.events[vid]
  if (old and rev <= (old.rev or 0)) or (s.gone[vid] and rev <= s.gone[vid]) then return end
  if not old then
    prune()
    if count(s) >= MAX_EVENTS then return end                              -- full: ignore new ones
  end
  local e = old or { rsvp = {} }
  e.id, e.rev, e.t, e.kind, e.title, e.desc = vid, rev, vt, vk, vtitle, vdesc
  e.src = (src == "gow") and "gow" or "bt"
  e.unchecked = nil                                   -- (an officer's word: checked)
  e.by = BT.Short(sender)
  s.events[vid] = e
  s.gone[vid] = nil
  changed()
end)

BT.Comms.On("VU", function(sender, dist, gk, id, rev, t, kind, title, desc)
  if dist ~= "GUILD" then return end
  local who = BT.Short(sender)
  if not BT.roster[who] or BT.IsMe(who) then return end                    -- guild members only
  local s = store()
  if not s then return end
  if not BT.Security.Budget("voy_u:" .. who, 30, 600) then return end
  rev = tonumber(rev) or 0
  if rev > BT.Now() + 300 then return end
  if type(id) ~= "string" or not id:match("^g%w+$") then return end         -- (Guilds of WoW's ids only)
  local vid, vt, vk, vtitle, vdesc = valid(id, t, kind, title, desc)
  if not vid then return end
  local old = s.events[vid]
  if old and old.unchecked and old.by ~= who and rev <= (old.rev or 0) then return end
  if not old then prune() end
  if not uncheckedRoom(s, who, vid) then return end
  local e = old or { rsvp = {} }
  e.id, e.rev, e.t, e.kind, e.title, e.desc = vid, rev, vt, vk, vtitle, vdesc
  e.src, e.by, e.unchecked = "gow", who, true
  s.events[vid] = e
  changed()
end)

BT.Comms.On("VD", function(sender, dist, gk, id, rev)
  if dist ~= "GUILD" or not BT.IsOfficerName(sender) then return end
  local s = store()
  rev = tonumber(rev) or 0
  if not s or rev > BT.Now() + 300 then return end
  if not BT.Security.Budget("voy_d:" .. BT.Short(sender), 30, 60) then return end
  id = tostring(id or "")
  if id == "" or #id > 16 or id:find("[^%w%-_]") then return end
  local old = s.events[id]
  if old and rev < (old.rev or 0) then return end
  s.events[id] = nil
  s.gone[id] = math.max(rev, s.gone[id] or 0)
  changed()
end)

BT.Comms.On("VR", function(sender, dist, gk, id, state)
  if dist ~= "GUILD" then return end
  local who = BT.Short(sender)
  if not BT.roster[who] then return end                                   -- guild members only
  if not BT.Security.Budget("voy_r:" .. who, 20, 60) then return end
  local e = V.Get(tostring(id or ""))
  state = tonumber(state)
  if not e or not state or state < 0 or state > 3 then return end
  e.rsvp = e.rsvp or {}
  e.rsvp[who] = (state >= 1) and state or nil
  changed()
end)

-- login: ask the guild for the voyages; officers answer (one of them is enough)
BT.Comms.On("VQ", function(sender, dist)
  if dist ~= "GUILD" then return end
  if not BT.IsOfficerSelf() then
    -- a member: my own Guilds of WoW events not checked yet, for whoever was away
    if BT.IsMe(BT.Short(sender)) or not BT.Security.Allow("voy_qu", BT.Short(sender), 60) then return end
    local s, now, n = store(), BT.Now(), 0
    for _, e in pairs(s and s.events or {}) do
      if e.unchecked and e.by == me() and e.t >= now and n < PER_MEMBER then
        n = n + 1
        BT.After(3 + 0.5 * n, function() BT.Comms.Broadcast("VU", e.id, e.rev, e.t, e.kind, e.title, e.desc or "") end)
      end
    end
    return
  end
  if not BT.Security.Allow("voy_q", BT.Short(sender), 30) then return end
  local asked = GetTime()
  BT.After(2 + math.random() * 8, function()
    if lastVE > asked then return end                                      -- someone already sent them
    local now, n = BT.Now(), 0
    for _, e in ipairs(V.List()) do
      if e.t >= now and n < 30 then
        n = n + 1
        BT.After(0.4 * n, function() sendEvent(e) end)
      end
    end
  end)
end)

BT.On("PLAYER_LOGIN", function()
  BT.After(18, function()
    if not BT.InGuild() then return end
    BT.Comms.Broadcast("VQ")
  end)
  -- my own answers, so people who were not online when I answered get them
  BT.After(34, function()
    if not BT.InGuild() then return end
    local now, n = BT.Now(), 0
    for _, e in ipairs(V.List()) do
      local st = V.MyState(e)
      if e.t >= now and st > 0 and n < 10 then
        n = n + 1
        BT.After(0.5 * n, function() BT.Comms.Broadcast("VR", e.id, st) end)
      end
    end
  end)
end)

-- ---------------------------------------------------------------------------
--  Texts
-- ---------------------------------------------------------------------------
local function whenText(t)
  local wd = tonumber(date("%w", t)) or 0
  return ((L.voy_days or {})[wd + 1] or "") .. " " .. date("%d/%m  %H:%M", t)
end

local function inText(t)
  local d = t - BT.Now()
  if d <= -3600 then return L.voy_past end
  if d < 0 then return L.voy_now end
  if d < 3600 then return BT.Lf("voy_in_min", math.max(1, math.floor(d / 60))) end
  if d < 86400 then return BT.Lf("voy_in_h", math.floor(d / 3600)) end
  return BT.Lf("voy_in_d", math.floor(d / 86400))
end

local function kindName(k) return L["voy_kind_" .. (KINDS[k] or "other")] end

-- ---------------------------------------------------------------------------
--  Reminder banner (1 hour before; not when I answered "No")
-- ---------------------------------------------------------------------------
local reminded = {}
C_Timer.NewTicker(60, function()
  if not BT.db or not BT.InGuild() or not BT.Alerts or not V.On() then return end
  local now = BT.Now()
  for _, e in ipairs(V.List()) do
    local left = e.t - now
    if left > 0 and left <= REMIND and not reminded[e.id] and V.MyState(e) ~= 3 and not e.unchecked then
      reminded[e.id] = true
      BT.Alerts.Push({
        title = L.voy_alert_title,
        text = BT.Lf("voy_alert_text", e.title, whenText(e.t)),
        chat = BT.Lf("voy_alert_text", e.title, whenText(e.t)),
        sound = "officer",
      })
    end
  end
end)

-- ---------------------------------------------------------------------------
--  The game's calendar, and Guilds of WoW through it
--
--  How Guilds of WoW reaches the game (read in its addon, v2.3.11): its desktop
--  app writes the guild's upcoming events into the GoW addon; an organizer's
--  GoW addon then creates each one in the game's CALENDAR (title = the event's
--  title with its key) and invites the members. When a member answers in the
--  calendar, the organizer's GoW reads the answers and its app uploads them to
--  the website, and from there to Discord.
--
--  So Voyages reads the game's calendar itself: every guild / player event of
--  the next weeks shows here, for EVERY member, with or without GoW installed.
--  Going / Maybe / No on such an event is the game calendar's own answer
--  (C_Calendar), so it reaches GoW (and Discord) the next time an organizer's
--  GoW syncs. Nothing is written to GoW's data.
--
--  Calendar events are local (each client reads its own calendar): they are
--  never sent on the guild channel. Their answers ("who goes") are read from
--  the event's invite list when it is opened (selected in Voyages).
-- ---------------------------------------------------------------------------
local Cal = { list = {}, byId = {}, read = {} }
V.Cal = Cal

local CS = (Enum and Enum.CalendarStatus) or {}
local ST = {
  Invited = CS.Invited or 0, Available = CS.Available or 1, Declined = CS.Declined or 2, Confirmed = CS.Confirmed or 3,
  Out = CS.Out or 4, Standby = CS.Standby or 5, Signedup = CS.Signedup or 6, NotSignedup = CS.NotSignedup or 7,
  Tentative = CS.Tentative or 8,
}
-- calendar answer -> ours (1 going, 2 maybe, 3 no, 0 none)
local function fromStatus(st)
  if st == ST.Available or st == ST.Confirmed or st == ST.Signedup then return 1 end
  if st == ST.Tentative or st == ST.Standby then return 2 end
  if st == ST.Declined or st == ST.Out then return 3 end
  return 0
end

-- the calendar's event types -> our kinds (raid, pvp, rp, meeting, other)
local CT = (Enum and Enum.CalendarEventType) or {}
local function kindOf(t)
  if t == (CT.Raid or 0) or t == (CT.Dungeon or 1) then return 1 end
  if t == (CT.PvP or 2) then return 2 end
  if t == (CT.Meeting or 3) then return 4 end
  return 5
end

local SHOWN_TYPES = { GUILD_EVENT = true, PLAYER = true, GUILD_ANNOUNCEMENT = true, COMMUNITY_EVENT = true }

-- (the game may hand an addon "secret" values: those are skipped)
local function readable(v)
  if type(v) ~= "string" then return false end
  if issecretvalue and issecretvalue(v) then return false end
  if canaccessvalue and not canaccessvalue(v) then return false end
  return true
end

-- the calendar's times are server times: seconds to add to turn them into ours
local function serverOffset()
  local now = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
  if type(now) ~= "table" or not now.year then return 0 end
  local t = time({ year = now.year, month = now.month, day = now.monthDay, hour = now.hour, min = now.minute, sec = 0 })
  return math.floor((BT.Now() - t) / 60 + 0.5) * 60
end

local function hashId(s)
  local h = 5381
  for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
  return string.format("c%04x%04x", math.floor(h / 65536), math.floor(h % 65536))
end

-- ---- Guilds of WoW's own list (only on a client where GoW runs with its app) ----
-- GuildsOfWow (global) .AttendanceManager.upcomingEvents.events[i] =
--   { id, eventKey, title, titleWithKey, description, eventDate (server time),
--     guild, guildRegionId, calendarType, isLocked, ... }
local function gowEvents()
  local g = rawget(_G, "GuildsOfWow")
  local am = type(g) == "table" and g.AttendanceManager
  local up = type(am) == "table" and am.upcomingEvents
  local ev = type(up) == "table" and up.events
  return type(ev) == "table" and ev or nil
end

-- the real Guilds of WoW addon is loaded (not just any addon that made a
-- table with its name)
local function gowLoaded()
  local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  if not f then return false end
  for _, name in ipairs({ "GuildsOfWoW", "GuildsOfWow", "Guilds of WoW" }) do
    local ok, loaded = pcall(f, name)
    if ok and loaded then return true end
  end
  return false
end
function V.HasGoW() return type(rawget(_G, "GuildsOfWow")) == "table" and gowLoaded() end

-- Accounting events are a separate read-only feed: never derive credit
-- identity from the display ID, title substring, calendar RSVP or relay.
local function gowField(v,max)
  return not (issecretvalue and issecretvalue(v)) and type(v)=="string" and #v>0 and #v<=max and not v:find("[%c|]") and v or nil
end
function V.RaidScope()
  if not V.HasGoW() or not GetGuildInfo or not GetCurrentRegion or not GetNormalizedRealmName then return nil end
  local guild,_,_,realm=GetGuildInfo("player")
  realm=realm or GetNormalizedRealmName()
  local region=GetCurrentRegion()
  if not gowField(guild,80) or not gowField(realm,80) or (issecretvalue and issecretvalue(region)) or type(region)~="number" or region<1 then return nil end
  return guild,realm,region
end
function V.RaidEvents()
  local guild,realm,region=V.RaidScope()
  if not guild then return {} end
  local offset=BT.Now()-((C_DateAndTime and C_DateAndTime.GetServerTimeLocal and C_DateAndTime.GetServerTimeLocal()) or BT.Now())
  local out,seen,duplicates={}, {}, {}
  for i,g in ipairs(gowEvents() or {}) do
    if i>200 then break end
    if type(g)=="table" and gowField(g.guild,80)==guild and gowField(g.guildRealmNormalized,80)==realm and not (issecretvalue and issecretvalue(g.guildRegionId)) and g.guildRegionId==region then
      local id=g.id
      if issecretvalue and issecretvalue(id) then id=nil end
      if type(id)=="number" and id>=1 and id<=9007199254740991 and id==math.floor(id) then id=string.format("%.0f",id) end
      if gowField(id,128) and id:match("^[%w_-]+$") and gowField(g.title,180)
        and not (issecretvalue and issecretvalue(g.eventDate)) and type(g.eventDate)=="number" and g.eventDate==math.floor(g.eventDate) then
        local t=g.eventDate+offset
        if t>=BT.Now()-KEEP_PAST and t<=BT.Now()+MAX_AHEAD then
          local scope=table.concat({"gow",guild,realm,tostring(region),id},"|")
          local key=BT.Security.SHA256(scope)
          if seen[key] then duplicates[key]=true
          else
            seen[key]=true
            out[#out+1]={id=key,sourceId=id,guild=guild,realm=realm,region=region,title=g.title,t=t,scheduled=g.eventDate}
          end
        end
      end
    end
  end
  local filtered={}
  for _,e in ipairs(out) do if not duplicates[e.id] then filtered[#filtered+1]=e end end
  table.sort(filtered,function(a,b) return a.t==b.t and a.id<b.id or a.t<b.t end)
  return filtered
end

-- the GoW event a calendar title belongs to (its key is in the title)
local function gowFor(title)
  local ev = gowEvents()
  if not ev then return nil end
  for _, g in ipairs(ev) do
    if type(g) == "table" and type(g.eventKey) == "string" and g.eventKey ~= "" and title:find(g.eventKey, 1, true) then
      return g
    end
  end
end

-- ---- reading the calendar ----
-- a guild event: yes; a player's or community event: only when one of MY
-- guild's officers (by the roster) made it - an outsider's invite never
-- becomes a Voyage banner
local function trusted(e)
  if e.calendarType == "GUILD_EVENT" or e.calendarType == "GUILD_ANNOUNCEMENT" then return true end
  return readable(e.invitedBy) and BT.IsOfficerName(e.invitedBy) or false
end

local loadedOnce = false               -- (the calendar's data arrived since login)
function Cal.Scan()
  if not V.On() then return end                          -- (no calendar banners while Voyages is closed)
  if not (C_Calendar and C_Calendar.GetNumDayEvents and C_Calendar.GetDayEvent and C_Calendar.GetMonthInfo) then return end
  local off, now = serverOffset(), BT.Now()
  local list, byId = {}, {}
  for mo = 0, 2 do                                       -- this month and the next two
    local ok, info = pcall(C_Calendar.GetMonthInfo, mo)
    if ok and type(info) == "table" and info.numDays then
      for day = 1, info.numDays do
        local okN, n = pcall(C_Calendar.GetNumDayEvents, mo, day)
        for i = 1, math.min(tonumber(okN and n) or 0, 20) do
          local okE, e = pcall(C_Calendar.GetDayEvent, mo, day, i)
          local st = okE and type(e) == "table" and e.startTime
          -- (an event of several days shows on each: only its first day counts)
          if st and SHOWN_TYPES[e.calendarType] and trusted(e) and readable(e.title) and st.monthDay == day and st.month == info.month then
            local t = time({ year = st.year, month = st.month, day = st.monthDay, hour = st.hour, min = st.minute, sec = 0 }) + off
            if t >= now - KEEP_PAST and t <= now + MAX_AHEAD and #list < MAX_EVENTS then
              local id = hashId(e.title .. "@" .. st.year .. st.month .. st.monthDay .. st.hour .. st.minute)
              local old = Cal.byId[id]
              local gow = gowFor(e.title)
              local ev = {
                id = id, t = t, kind = kindOf(e.eventType),
                src = gow and "gow" or "cal",
                -- (without GoW's key: "Yule Tidings-GoW717650" reads "Yule Tidings")
                title = BT.SafeName(gow and readable(gow.title) and gow.title or (e.title:gsub("%-GoW%w+$", "")), 60),
                desc = (gow and readable(gow.description) and BT.SafeName(gow.description, 300)) or (old and old.desc) or "",
                by = readable(e.invitedBy) and BT.Short(e.invitedBy) or nil,
                rsvp = old and old.rsvp or {},
                my = fromStatus(e.inviteStatus),
                cal = { year = st.year, month = st.month, day = st.monthDay, hour = st.hour, minute = st.minute,
                        title = e.title, ctype = e.calendarType, status = e.inviteStatus, invType = e.inviteType },
              }
              -- my own answer, as the calendar has it
              ev.rsvp[me()] = ev.my > 0 and ev.my or nil
              list[#list + 1] = ev
              byId[id] = ev
            end
          end
        end
      end
    end
  end
  Cal.list, Cal.byId = list, byId
  if loadedOnce then Cal.loaded = true end
  changed()
end

local scanQueued = false
local function queueScan()
  if scanQueued then return end
  scanQueued = true
  BT.After(1, function() scanQueued = false; Cal.Scan() end)
end
-- Reminders for whoever organizes events in Guilds of WoW (its event managers):
--  * GoW events not in the game calendar yet: their answers stay in Blacktide
--    (a chat line, once a session).
--  * the game calendar not opened this session while its GoW events have
--    answers: GoW reads them (and sends them to the web and Discord) when the
--    calendar window is opened: Musters' "Open the calendar" button does it
--    (a real click, through a secure button). Blacktide never drives GoW.
local remindedGow, remindedOpen, calendarSeen = false, false, false
-- the game's calendar, opened by a macro the player's own click runs (a secure
-- button): loads the calendar if needed, then opens it - only opens (a mouse
-- click may run it twice: on press and on release; a toggle would close it again)
local CALENDAR_MACRO = "/run local L=(C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn if not CalendarFrame and L then pcall(L,\"Blizzard_Calendar\") end if not (CalendarFrame and CalendarFrame:IsShown()) then (Calendar_Toggle or ToggleCalendar)() end"
local function remind(text) BT.Print(text) end        -- (a chat line: never a banner)
function V.GowOrganizer()
  if not V.HasGoW() then return false end
  for i, g in ipairs(gowEvents() or {}) do
    if i > 100 then break end
    if type(g) == "table" and g.isEventManager == true then return true end
  end
  return false
end
-- GoW events in my calendar that I manage, still to come, with answers here
function V.GowAnswersWaiting()
  if not Cal.loaded or not V.HasGoW() then return 0 end
  local ev = gowEvents()
  if not ev then return 0 end
  local n = 0
  for _, c in ipairs(Cal.list or {}) do
    for i, g in ipairs(ev) do
      if i > 100 then break end
      if type(g) == "table" and g.isEventManager == true and type(g.eventKey) == "string" and g.eventKey ~= ""
        and c.t >= BT.Now() and c.cal.title:find(g.eventKey, 1, true) then
        local y, m, no = V.Counts(c)
        if y + m + no > 0 then n = n + 1 end
        break
      end
    end
  end
  return n
end
BT.On("ADDON_LOADED", function(_, name)
  if name == "Blizzard_Calendar" and CalendarFrame and CalendarFrame.HookScript then
    CalendarFrame:HookScript("OnShow", function() calendarSeen = true end)
  end
end)
BT.On("CALENDAR_UPDATE_EVENT_LIST", function()
  loadedOnce, Cal.loaded = true, true
  if remindedGow then return end
  BT.After(15, function()
    if remindedGow then return end
    local n = #V.GowMissing()
    if n > 0 then
      remindedGow = true
      remind(BT.Lf("voy_gowcal_remind", n))
    end
  end)
end)
BT.On("PLAYER_LOGIN", function()
  BT.After(600, function()
    if remindedOpen or calendarSeen or (CalendarFrame and CalendarFrame:IsShown()) then return end
    local n = V.GowAnswersWaiting()
    if n > 0 then
      remindedOpen = true
      remind(BT.Lf("voy_gow_open_calendar", n))
    end
  end)
end)
for _, ev in ipairs({ "CALENDAR_UPDATE_EVENT_LIST", "CALENDAR_UPDATE_GUILD_EVENTS", "CALENDAR_NEW_EVENT",
                      "CALENDAR_UPDATE_EVENT", "CALENDAR_UPDATE_INVITE_LIST" }) do
  BT.On(ev, queueScan)
end
BT.On("PLAYER_LOGIN", function()
  -- load the calendar's data (it opens nothing on screen), as GoW does at login
  BT.After(20, function()
    if not V.On() then return end
    if C_Calendar and C_Calendar.OpenCalendar and not (CalendarFrame and CalendarFrame:IsShown()) then
      pcall(C_Calendar.OpenCalendar)
    end
    queueScan()
  end)
end)

-- ---- opening one event (to read who answers, and to answer) ----
local pending                -- { id, title, action = "read" | 1 | 2 | 3, t }

local function canOpen()
  if InCombatLockdown and InCombatLockdown() then return false end
  if CalendarFrame and CalendarFrame:IsShown() then return false end      -- the player is using the calendar
  if C_Calendar.IsActionPending and C_Calendar.IsActionPending() then return false end
  return C_Calendar.OpenEvent ~= nil
end

-- where that event is now in the calendar (month offset, index)
local function locate(c)
  for mo = -1, 3 do
    local ok, info = pcall(C_Calendar.GetMonthInfo, mo)
    if ok and type(info) == "table" and info.year == c.year and info.month == c.month then
      local okN, n = pcall(C_Calendar.GetNumDayEvents, mo, c.day)
      for i = 1, tonumber(okN and n) or 0 do
        local okE, e = pcall(C_Calendar.GetDayEvent, mo, c.day, i)
        if okE and type(e) == "table" and readable(e.title) and e.title == c.title and e.startTime
          and e.startTime.hour == c.hour and e.startTime.minute == c.minute then
          return mo, i
        end
      end
    end
  end
end

function Cal.Open(e, action)
  if not (e and e.cal) or not canOpen() then return false end
  local mo, i = locate(e.cal)
  if not mo then queueScan() return false end
  pending = { id = e.id, title = e.cal.title, action = action, t = GetTime() }
  local ok, res = pcall(C_Calendar.OpenEvent, mo, e.cal.day, i)
  if not ok or res == false then pending = nil return false end
  return true
end

-- the calendar's own answer buttons
local function answer(c, state)
  local cc = C_Calendar
  local function call(fn) if type(fn) == "function" then return pcall(fn) end return false end
  if state == 1 then
    -- a guild event you sign up to (not invited): Sign Up; an invitation: Accept
    if (c.status == ST.NotSignedup or c.invType == ((Enum and Enum.CalendarInviteType and Enum.CalendarInviteType.Signup) or 1))
      and cc.EventSignUp and call(cc.EventSignUp) then return true end
    return call(cc.EventAvailable)
  elseif state == 2 then
    return call(cc.EventTentative)
  elseif state == 3 then
    return call(cc.EventDecline)
  end
  return false
end

-- who answered what (the event's invite list)
local function readInvites(e)
  if not (C_Calendar.GetNumInvites and C_Calendar.EventGetInvite) then return end
  local n = tonumber(C_Calendar.GetNumInvites()) or 0
  local rsvp = {}
  for i = 1, math.min(n, 500) do
    local ok, inv = pcall(C_Calendar.EventGetInvite, i)
    if ok and type(inv) == "table" and readable(inv.name) then
      local s = fromStatus(inv.inviteStatus)
      if s > 0 then rsvp[BT.Short(inv.name)] = s end
    end
  end
  e.rsvp = rsvp
  e.my = rsvp[me()] or e.my
  Cal.read[e.id] = GetTime()
end

BT.On("CALENDAR_OPEN_EVENT", function()
  local p = pending
  if not p then return end
  if GetTime() - p.t > 10 then pending = nil return end
  local info = C_Calendar.GetEventInfo and C_Calendar.GetEventInfo()
  if type(info) ~= "table" or not readable(info.title) or info.title ~= p.title then return end   -- not the one we opened
  pending = nil
  local e = Cal.byId[p.id]
  if not e then return end
  if readable(info.description) and info.description ~= "" and e.src ~= "gow" then e.desc = BT.SafeName(info.description, 300) end
  if type(p.action) == "number" then
    if answer(e.cal, p.action) then
      e.my = p.action
      e.rsvp[me()] = p.action
      BT.Print(BT.Lf("voy_cal_answered", L["voy_" .. STATE_KEYS[p.action]], e.title))
    else
      BT.Print(L.voy_cal_failed)
    end
  end
  -- read the answers a moment later (the list updates after an answer), then close it
  BT.After(type(p.action) == "number" and 1.5 or 0.3, function()
    local cur = C_Calendar.IsEventOpen and C_Calendar.IsEventOpen() and C_Calendar.GetEventInfo()
    if type(cur) == "table" and readable(cur.title) and cur.title == p.title then
      readInvites(Cal.byId[p.id] or e)                   -- (the list may have been read again meanwhile)
      if not (CalendarFrame and CalendarFrame:IsShown()) and C_Calendar.CloseEvent then pcall(C_Calendar.CloseEvent) end
    end
    changed()
  end)
end)

-- Going / Maybe / No on a calendar event
function Cal.Respond(e, state)
  if state < 1 or state > 3 then return end
  if e.cal.ctype == "GUILD_ANNOUNCEMENT" then BT.Print(L.voy_cal_announcement) return end
  if not Cal.Open(e, state) then BT.Print(L.voy_cal_busy) end
end

-- selecting one reads who goes (at most once a minute per event)
function Cal.Touch(e)
  if not (e and e.cal) then return end
  if Cal.read[e.id] and GetTime() - Cal.read[e.id] < 60 then return end
  Cal.read[e.id] = GetTime()
  Cal.Open(e, "read")
end

-- ---------------------------------------------------------------------------
--  Guilds of WoW events not put in the game calendar yet (for the Officer's
--  Handbook: GoW's own reminder has a "Don't ask again"). Only events GoW says
--  I can add (its event managers), still to come, of my guild; looked for in
--  the calendar the way GoW does it (its event key in a title on that day).
--  Read only: nothing is created here - the officer adds them from /gow.
-- ---------------------------------------------------------------------------
local function inCalendar(g)
  local okD, d = pcall(date, "*t", tonumber(g.eventDate))
  if not okD or type(d) ~= "table" then return true end            -- (can't tell: don't nag)
  for mo = -1, 3 do
    local ok, info = pcall(C_Calendar.GetMonthInfo, mo)
    if ok and type(info) == "table" and info.month == d.month and info.year == d.year then
      local okN, n = pcall(C_Calendar.GetNumDayEvents, mo, d.day)
      for i = 1, math.min(tonumber(okN and n) or 0, 30) do
        local okE, e = pcall(C_Calendar.GetDayEvent, mo, d.day, i)
        if okE and type(e) == "table" and readable(e.title) and e.title:find(g.eventKey, 1, true) then return true end
      end
      return false
    end
  end
  return true                                                       -- (that month isn't loaded: don't nag)
end

function V.GowMissing()
  local out = {}
  if not Cal.loaded or not V.HasGoW() then return out end
  if not (C_Calendar and C_Calendar.GetMonthInfo and C_Calendar.GetNumDayEvents and C_Calendar.GetDayEvent) then return out end
  local ev = gowEvents()
  if not ev then return out end
  local nowLocal = (C_DateAndTime and C_DateAndTime.GetServerTimeLocal and C_DateAndTime.GetServerTimeLocal()) or BT.Now()
  local guild = BT.GuildName()
  for i, g in ipairs(ev) do
    if i > 100 then break end
    if type(g) == "table" and g.isEventManager == true and g.guild == guild and readable(g.title)
       and type(g.eventKey) == "string" and g.eventKey ~= "" and tonumber(g.eventDate) and tonumber(g.eventDate) >= nowLocal
       and not inCalendar(g) then
      out[#out + 1] = { title = BT.SafeName(g.title, TITLE_MAX), at = tonumber(g.eventDate) }
    end
  end
  return out
end

-- Guilds of WoW's window on its Events tab (where an event is added to the calendar)
function V.OpenGoWEvents()
  local g = rawget(_G, "GuildsOfWow")
  local core = V.HasGoW() and type(g) == "table" and type(g.Core) == "table" and g.Core
  if not core then BT.Print(L.voy_gow_none) return end
  if InCombatLockdown and InCombatLockdown() then BT.Print(L.voy_gow_combat) return end
  if type(core.ToggleTabs) == "function" then pcall(core.ToggleTabs, core, "events") end
  if type(core.ToggleWindow) == "function" then pcall(core.ToggleWindow, core) end
end

-- ---------------------------------------------------------------------------
--  Officers: GoW events that are not in my calendar (I'm not invited to them,
--  or GoW hasn't created them yet) passed on to the guild as voyages. Only on
--  a client where GoW runs with its desktop app (its list is filled once the
--  calendar has loaded).
-- ---------------------------------------------------------------------------
function V.ImportGoW(verbose, confirmed)
  local function say(msg) if verbose then BT.Print(msg) end end
  local officer = BT.IsOfficerSelf()
  if not V.HasGoW() then say(L.voy_gow_none) return 0 end
  local ev = gowEvents()
  if not ev then say(L.voy_gow_nolist) return 0 end
  local s, n = store(), 0
  local guild = BT.GuildName()
  local local2real = BT.Now() - ((C_DateAndTime and C_DateAndTime.GetServerTimeLocal and C_DateAndTime.GetServerTimeLocal()) or BT.Now())
  local now = BT.Now()
  for i, g in ipairs(ev) do
    if i > 200 or n >= 25 then break end                 -- a few at a time, never a flood
    if type(g) == "table" and g.guild == guild and readable(g.title) and tonumber(g.eventDate) and g.id ~= nil then
      local t = math.floor(tonumber(g.eventDate) + local2real)
      local inCal = false
      for _, c in ipairs(Cal.list) do
        if math.abs(c.t - t) <= 120 and type(g.eventKey) == "string" and c.cal.title:find(g.eventKey, 1, true) then inCal = true end
      end
      if t >= now and not inCal and s then
        local id = "g" .. tostring(g.id):gsub("[^%w]", ""):sub(1, 14)
        local old = s.events[id]
        local desc = readable(g.description) and g.description or ""
        local same = old and old.t == t and old.title == BT.SafeName(g.title, TITLE_MAX) and (old.desc or "") == BT.SafeName(desc, DESC_MAX)
        if not same then
          if not confirmed then
            -- the officer sees what would go to the whole guild, and says yes first
            n = n + 1
            say(BT.Lf("voy_gow_item", date("%d/%m %H:%M", t), BT.SafeName(g.title, TITLE_MAX)))
          elseif (officer and V.Save(id, t, 5, g.title, desc, "gow")) or (not officer and V.SaveUnchecked(id, t, 5, g.title, desc)) then
            n = n + 1
          end
        end
      end
    end
  end
  if not confirmed then
    if n == 0 then say(BT.Lf("voy_gow_done", 0)) return 0 end
    UI.Menu(BT.Lf(officer and "voy_gow_confirm" or "voy_gow_confirm_member", n), {
      { text = L.yes, onClick = function() V.ImportGoW(verbose, true) end },
      { text = L.no },
    })
    return 0
  end
  say(BT.Lf("voy_gow_done", n))
  return n
end

-- ---------------------------------------------------------------------------
--  Answers given on the Guilds of WoW website / in Discord. Whoever's Guilds of
--  WoW addon has them (its upcoming events carry each member's answer) reads
--  them - read only, nothing of GoW's is written - and an officer or a
--  view-only rank shares a short list with the guild, so Musters counts them
--  for everybody. Only the answers (yes / maybe / no) travel, never more.
--    GA  key gowKey at part total "Name:1,Name:3,..."
-- ---------------------------------------------------------------------------
local function webStore()
  local g = BT.GuildName()
  if not BT.db or not g then return nil end
  BT.db.gowAnswers = type(BT.db.gowAnswers) == "table" and BT.db.gowAnswers or {}
  BT.db.gowAnswers[g] = type(BT.db.gowAnswers[g]) == "table" and BT.db.gowAnswers[g] or {}
  return BT.db.gowAnswers[g]
end
local function webKey(g) return (tostring(g.id or ""):gsub("[^%w]", "")):sub(1, 40) end
-- the answers in my own Guilds of WoW data, per event: key -> { k = eventKey, a = { name = state } }
local function readWeb()
  local out = {}
  local guild = BT.GuildName()
  for i, g in ipairs(gowEvents() or {}) do
    if i > 200 then break end
    if type(g) == "table" and g.guild == guild and type(g.inviteMembers) == "table" and webKey(g) ~= "" then
      local a, n = {}, 0
      for _, m in ipairs(g.inviteMembers) do
        local name = type(m) == "table" and readable(m.name) and m.name
        local st = name and fromStatus(tonumber(m.inviteStatus))
        if st and st > 0 and n < 300 then a[BT.Short(name)] = st; n = n + 1 end
      end
      out[webKey(g)] = { k = readable(g.eventKey) and g.eventKey or "", a = a, n = n }
    end
  end
  return out
end
-- a Musters event's web answers: name (lower case) -> state
function V.WebAnswers(e)
  local s = webStore()
  if not s or not e then return {} end
  local entry
  -- (an imported Musters event is "g" and the first 14 letters of GoW's id)
  if type(e.id) == "string" and e.id:sub(1, 1) == "g" and #e.id > 1 then
    local short = e.id:sub(2)
    entry = s[short]
    if not entry then
      for k, x in pairs(s) do if type(k) == "string" and k:sub(1, #short) == short then entry = x; break end end
    end
  end
  if not entry and e.cal and readable(e.cal.title) then
    for _, x in pairs(s) do
      if type(x) == "table" and type(x.k) == "string" and x.k ~= "" and e.cal.title:find(x.k, 1, true) then entry = x; break end
    end
  end
  local out = {}
  for who, st in pairs(entry and entry.a or {}) do out[tostring(who):lower()] = st end
  return out
end

-- read mine, keep it, and (officers, view-only ranks) tell the guild what changed
local sentSig = {}
function V.ShareWeb()
  if not V.HasGoW() then return end
  local s = webStore()
  if not s then return end
  local mine = readWeb()
  local now = BT.Now()
  local sharer = BT.IsOfficerSelf() or (BT.ObserverSelf and BT.ObserverSelf()) or false
  for key, x in pairs(mine) do
    local list = {}
    for who, st in pairs(x.a) do list[#list + 1] = who .. ":" .. st end
    table.sort(list)
    local sig = table.concat(list, ",")
    s[key] = { k = x.k, a = x.a, at = now }
    if sharer and BT.InGuild() and sentSig[key] ~= sig then
      sentSig[key] = sig
      -- in parts that keep each message short
      local parts, cur = {}, {}
      local size = 0
      for _, item in ipairs(list) do
        if size + #item + 1 > 150 then parts[#parts + 1] = table.concat(cur, ","); cur, size = {}, 0 end
        cur[#cur + 1] = item; size = size + #item + 1
      end
      parts[#parts + 1] = table.concat(cur, ",")
      for i, p in ipairs(parts) do
        if i > 20 then break end
        BT.Comms.Broadcast("GA", key, x.k, now, i, math.min(#parts, 20), p)
      end
    end
  end
  changed()
end

local incomingWeb = {}
BT.Comms.On("GA", function(sender, dist, gk, key, eventKey, at, part, total, items)
  if dist ~= "GUILD" or BT.IsMe(sender) then return end
  if not (BT.IsOfficerName(sender) or (BT.IsObserverName and BT.IsObserverName(sender))) then return end
  if not BT.Security.Budget("ga:" .. sender, 60, 60) then return end
  key = type(key) == "string" and key:match("^%w+$") and key:sub(1, 40)
  at, part, total = tonumber(at), tonumber(part), tonumber(total)
  if not key or not at or at > BT.Now() + 300 or not part or not total or total < 1 or total > 20 or part < 1 or part > total then return end
  local s = webStore()
  if not s or (s[key] and (s[key].at or 0) > at) then return end
  local inc = incomingWeb[key]
  if not inc or inc.at ~= at then inc = { at = at, got = 0, total = total, a = {}, seen = {} }; incomingWeb[key] = inc end
  if inc.seen[part] then return end
  inc.seen[part], inc.got = true, inc.got + 1
  local n = 0
  for who, st in (items or ""):gmatch("([^:,]+):([123])") do
    if n < 300 and readable(who) and #who <= 60 then inc.a[who] = tonumber(st); n = n + 1 end
  end
  if inc.got >= inc.total then
    incomingWeb[key] = nil
    s[key] = { k = readable(eventKey) and BT.SafeName(eventKey, 60) or "", a = inc.a, at = at }
    changed()
  end
end)
-- every few minutes (Guilds of WoW's data changes when its app syncs), and at login
BT.On("PLAYER_LOGIN", function()
  BT.After(45, function() pcall(V.ShareWeb) end)
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(300, function() pcall(V.ShareWeb) end) end
end)

-- /bt voyages [gow | calendar]
function V.Slash(sub)
  if sub == "calendar" or sub == "cal" then
    local miss = V.GowMissing()
    if #miss == 0 then BT.Print(Cal.loaded and L.voy_gowcal_none or L.voy_gowcal_wait) return end
    BT.Print(BT.Lf("voy_gowcal_count", #miss))
    for _, m in ipairs(miss) do BT.Print("  " .. date("%d/%m %H:%M", m.at) .. "  " .. m.title) end
    V.OpenGoWEvents()
    return
  end
  if sub == "gow" then
    -- what Voyages sees: GoW's own list (organizers) and the game's calendar (everybody)
    V.Cal.Scan()
    local ev = gowEvents()
    BT.Print(V.HasGoW() and BT.Lf("voy_gow_found", ev and (#ev .. " events") or "no events loaded") or L.voy_gow_none)
    BT.Print(BT.Lf("voy_cal_count", #V.Cal.list))
    if BT.IsOfficerSelf() then V.ImportGoW(true) end
    return
  end
  if BT.Roleplay and BT.Roleplay.OpenVoyages then BT.Roleplay.OpenVoyages() end
end

-- ---------------------------------------------------------------------------
--  Screen (inside the Tavern tab): the list on the left, the selected voyage on the right
-- ---------------------------------------------------------------------------
local frame, list, D = nil, nil, {}
local sel = nil                        -- id of the selected voyage

local function current() return sel and V.Get(sel) or nil end

-- officers: create / import, from the same menu (A on the controller)
local function officerItems(items)
  if not BT.IsOfficerSelf() then return end
  items[#items + 1] = { text = "|cffe3d8c4" .. L.voy_new .. "|r", onClick = function() V.OpenForm() end }
end
local function gowItem(items)
  if V.HasGoW() then items[#items + 1] = { text = L.voy_gow, onClick = function() V.ImportGoW(true) end } end
end

local function respondMenu()
  local e = current()
  if not e then
    local items = {}
    officerItems(items)
    gowItem(items)
    if #items == 0 then return end
    items[#items + 1] = { text = L.cancel }
    UI.Menu(L.voy_title, items)
    return
  end
  local items = {}
  for i, key in ipairs(STATE_KEYS) do
    items[#items + 1] = { text = STATE_HEX[i] .. L["voy_" .. key] .. "|r", onClick = function() V.Respond(e.id, i) end }
  end
  if not e.cal then items[#items + 1] = { text = L.voy_clear, onClick = function() V.Respond(e.id, 0) end } end
  if BT.IsOfficerSelf() and not e.cal then
    items[#items + 1] = { text = L.voy_edit, onClick = function() V.OpenForm(e.id) end }
    items[#items + 1] = { text = L.voy_delete, onClick = function()
        UI.Menu(L.voy_delete_q, {
          { text = L.yes, onClick = function() V.Delete(e.id) end },
          { text = L.no },
        })
      end }
  end
  -- an officer checks a member's Guilds of WoW event (it becomes an officer's voyage), or removes it
  if e.unchecked and BT.IsOfficerSelf() then
    items[#items + 1] = { text = "|cff6fae8f" .. L.voy_check .. "|r", onClick = function() V.Save(e.id, e.t, e.kind, e.title, e.desc, "gow") end }
    items[#items + 1] = { text = L.voy_remove_unchecked, onClick = function()
        UI.Menu(L.voy_delete_q, {
          { text = L.yes, onClick = function() V.Delete(e.id) end },
          { text = L.no },
        })
      end }
  end
  if BT.RealOfficerSelf() and BT.RaidPointsSessionUI then
    items[#items+1]={text=L.raid_session_title,onClick=function() BT.RaidPointsSessionUI.Open() end}
  end
  officerItems(items)
  gowItem(items)
  items[#items + 1] = { text = L.cancel }
  UI.Menu(e.title, items)
end

local function refreshDetail()
  local e = current()
  D.box:SetShown(e ~= nil)
  D.empty:SetShown(e == nil)
  if not e then return end
  D.title:SetText(e.title)
  D.when:SetText(whenText(e.t) .. "   |cffddd6cc(" .. inText(e.t) .. ")|r")
  local from = (e.src == "gow" and L.voy_from_gow) or (e.src == "cal" and L.voy_from_cal) or nil
  D.kind:SetText(kindName(e.kind) .. (from and ("  |cffddd6cc- " .. from .. "|r") or ""))
  D.by:SetText(e.by and BT.Lf("voy_by", BT.PlayerTag(e.by, { noLevel = true })) or "")
  if e.unchecked then D.by:SetText(BT.Lf("voy_unchecked_by", BT.PlayerTag(e.by or "?", { noLevel = true }))) end
  -- a Guilds of WoW event: GoW doesn't say who created it, so nobody is named
  -- (who imported it, or put it in the calendar, isn't its creator)
  if e.src == "gow" and not e.unchecked then D.by:SetText("") end
  D.desc:SetText((e.desc and e.desc ~= "") and e.desc or L.voy_no_desc)
  local y, m, n, web = V.Counts(e)
  D.counts:SetText(STATE_HEX[1] .. L.voy_yes .. " " .. y .. "|r   " .. STATE_HEX[2] .. L.voy_maybe .. " " .. m .. "|r   " ..
                   STATE_HEX[3] .. L.voy_no .. " " .. n .. "|r" ..
                   ((web or 0) > 0 and ("   |cff978f9a" .. BT.Lf("voy_web_count", web) .. "|r") or ""))
  local mine = V.MyState(e)
  for i, b in ipairs(D.btns) do b:SetActive(mine == i) end
  if e.cal then
    D.note:SetText(e.src == "gow" and L.voy_cal_note_gow or L.voy_cal_note)
    D.note:Show()
    V.Cal.Touch(e)
  else
    D.note:SetText(L.voy_addon_calendar_note .. (SHOW_DISCORD_NOTE and ("\n" .. L.voy_discord_note) or ""))
    D.note:Show()
  end
end

function V.Refresh()
  if not frame then return end
  local data = V.List()
  -- keep the selection; otherwise the first upcoming one
  local found = false
  for _, e in ipairs(data) do if e.id == sel then found = true end end
  if not found then
    sel = nil
    local now = BT.Now()
    for _, e in ipairs(data) do if e.t >= now - 3600 then sel = e.id break end end
    if not sel and data[1] then sel = data[1].id end
  end
  list:SetData(data, true)
  for i, e in ipairs(data) do if e.id == sel then list.sel = i end end
  list:Refresh()
  local officer = BT.IsOfficerSelf()
  D.new:SetShown(officer)
  D.gow:SetShown(V.HasGoW())                     -- (a member's import arrives "not yet checked by an officer")
  refreshDetail()
end

function V.Build(parent)
  frame = CreateFrame("Frame", nil, parent)
  frame:SetAllPoints()
  frame:Hide()

  local head = UI.Text(frame, BT.Font("GameFontNormalLarge"), "voy_title")
  head:SetPoint("TOPLEFT", 8, -4)
  head:SetTextColor(C.accent[1], C.accent[2], C.accent[3])

  D.new = UI.Button(frame, 170, 28, "voy_new", function() V.OpenForm() end)
  D.new:SetPoint("TOPRIGHT", -4, 0)
  D.new:SetPadKey("PAD3")
  D.gow = UI.Button(frame, 190, 28, "voy_gow", function() V.ImportGoW(true) end)
  D.gow:SetPoint("RIGHT", D.new, "LEFT", -6, 0)
  D.gow:SetPadKey("PAD4")
  -- Organizers: open the game calendar, so Guilds of WoW reads the new answers.
  -- A real click on the game's own calendar button (/click GameTimeFrame) from a
  -- secure button: no addon code opens a game window (no blocked actions).
  if UI.SecureButton then
    D.cal = UI.SecureButton(frame, 230, 28, "BlacktideMustersCalendar", function(b)
      b:SetAttribute("type", "macro")
      b:SetAttribute("macrotext", "")
      -- (both: the game runs the macro once, on press or on release as its
      -- "cast on key down" option says; one of them alone may never run)
      b:RegisterForClicks("AnyUp", "AnyDown")
      b:SetScript("PreClick", function(self)
        if InCombatLockdown() then return end
        self:SetAttribute("macrotext", CALENDAR_MACRO)
      end)
      b:HookScript("PostClick", function(self) if not InCombatLockdown() then self:SetAttribute("macrotext", "") end end)
    end)
    D.cal:SetLabel(L.voy_open_calendar)
    D.cal:SetPoint("RIGHT", D.gow, "LEFT", -6, 0)
    D.cal:SetPadKey("PADRSTICK")
    D.cal:SetShown(V.GowOrganizer())
    -- the controller: R3 clicks it (a secure binding while Musters is open)
    local function bind(on)
      local GP = BT.GamePad
      local top = GP and GP.Top and GP.Top()
      if not top then return end
      top.secure = top.secure or {}
      top.secure.MENU = on and D.cal:IsShown() and "BlacktideMustersCalendar" or nil
      if GP.Reapply and not InCombatLockdown() then GP.Reapply() end
    end
    frame:HookScript("OnShow", function() D.cal:SetShown(V.GowOrganizer()); bind(true) end)
    frame:HookScript("OnHide", function() bind(false) end)
  end

  list = UI.VList(frame, {
    rows = 13, rowH = 28, width = 350,
    cols = { { x = 8, w = 112 }, { x = 122, w = 214 } },
  })
  list.frame:SetPoint("TOPLEFT", 0, -34)
  list.render = function(row, e)
    local now = BT.Now()
    local past = e.t < now - 3600
    local st = V.MyState(e)
    row.cols[1]:SetText(whenText(e.t))
    row.cols[1]:SetTextColor(past and C.dim[1] or C.accent[1], past and C.dim[2] or C.accent[2], past and C.dim[3] or C.accent[3])
    row.cols[2]:SetText(e.title .. (e.unchecked and ("  |cff978f9a" .. L.voy_unchecked_tag .. "|r") or ""))
    if st == 1 then row.cols[2]:SetTextColor(0.4, 1, 0.4)
    elseif st == 2 then row.cols[2]:SetTextColor(1, 0.82, 0)
    elseif st == 3 then row.cols[2]:SetTextColor(1, 0.4, 0.4)
    else row.cols[2]:SetTextColor(past and C.dim[1] or 1, past and C.dim[2] or 1, past and C.dim[3] or 1) end
  end
  list.onSelect = function(e) sel = e and e.id or nil; refreshDetail() end
  list.onClick = function(e) if e then sel = e.id; refreshDetail() end end
  list.onActivate = function(e) if e then sel = e.id; respondMenu() end end

  D.empty = UI.Text(frame, BT.Font("GameFontHighlight"), "voy_empty")
  D.empty:SetPoint("TOPLEFT", 372, -44)
  D.empty:SetWidth(360)
  D.empty:SetJustifyH("LEFT")
  D.empty:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  -- detail pane
  local box = CreateFrame("Frame", nil, frame)
  box:SetPoint("TOPLEFT", 372, -34)
  box:SetSize(366, 380)
  D.box = box

  local icon = box:CreateTexture(nil, "ARTWORK")
  icon:SetSize(54, 54)
  icon:SetPoint("TOPLEFT", 0, -2)
  icon:SetTexture("Interface\\AddOns\\Blacktide\\Media\\campfire\\musters")
  local fill=box:CreateTexture(nil,"ARTWORK",nil,1)
  fill:SetAllPoints(icon)
  fill:SetTexture("Interface\\AddOns\\Blacktide\\Media\\campfire\\mustersFill")
  fill:SetVertexColor(UI.ArtAccent())
  UI.OnRefresh(function()fill:SetVertexColor(UI.ArtAccent())end)

  D.title = UI.Text(box, BT.Font("GameFontNormalLarge"))
  D.title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
  D.title:SetWidth(300)
  D.title:SetJustifyH("LEFT")
  D.title:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  D.when = UI.Text(box, BT.Font("GameFontHighlight"))
  D.when:SetPoint("TOPLEFT", D.title, "BOTTOMLEFT", 0, -4)
  D.when:SetJustifyH("LEFT")
  D.kind = UI.Text(box, BT.Font("GameFontHighlightSmall"))
  D.kind:SetPoint("TOPLEFT", D.when, "BOTTOMLEFT", 0, -3)
  D.kind:SetJustifyH("LEFT")

  D.by = UI.Text(box, BT.Font("GameFontHighlightSmall"))
  D.by:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -10)
  D.by:SetJustifyH("LEFT")
  D.by:SetWidth(360)                       -- (as wide as the description: wraps inside the window)
  D.by:SetWordWrap(true)
  D.desc = UI.Text(box, BT.Font("GameFontHighlight"))
  D.desc:SetPoint("TOPLEFT", D.by, "BOTTOMLEFT", 0, -8)
  D.desc:SetWidth(360)
  D.desc:SetJustifyH("LEFT")
  D.desc:SetJustifyV("TOP")
  D.desc:SetHeight(110)

  D.counts = UI.Text(box, BT.Font("GameFontHighlight"))
  D.counts:SetPoint("TOPLEFT", D.desc, "BOTTOMLEFT", 0, -8)
  D.counts:SetWidth(360)
  D.counts:SetJustifyH("LEFT")
  local who = CreateFrame("Frame", nil, box)
  who:SetPoint("TOPLEFT", D.counts, "TOPLEFT", 0, 2)
  who:SetPoint("BOTTOMRIGHT", D.counts, "BOTTOMRIGHT", 0, -2)
  who:EnableMouse(true)
  who:SetScript("OnEnter", function(s)
    local e = current()
    if not e or not GameTooltip then return end
    GameTooltip:SetOwner(s, "ANCHOR_BOTTOMLEFT")
    GameTooltip:SetText(L.voy_who_title, 1, .82, 0)
    local groups = { {}, {}, {} }
    for _, a in pairs(V.Answers(e)) do groups[a.state][#groups[a.state] + 1] = a end
    for st, list in ipairs(groups) do
      if #list > 0 then
        table.sort(list, function(x, y) return x.name < y.name end)
        GameTooltip:AddLine(STATE_HEX[st] .. L[STATE_KEYS[st] and ("voy_" .. STATE_KEYS[st]) or "voy_yes"] .. " (" .. #list .. ")|r")
        for _, a in ipairs(list) do
          GameTooltip:AddLine("  " .. (a.as and (a.as .. "*  |cff978f9a" .. BT.Lf("voy_alt_of", a.name) .. "|r") or a.name)
            .. (a.web and "  |cff978f9a(web)|r" or ""), 1, 1, 1)
        end
      end
    end
    GameTooltip:Show()
  end)
  who:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  D.counts:SetWordWrap(true)

  D.btns = {}
  for i, key in ipairs(STATE_KEYS) do
    local b = UI.Button(box, 112, 28, "voy_" .. key, function() local e = current(); if e then V.Respond(e.id, i) end end)
    b:SetPoint("TOPLEFT", D.counts, "BOTTOMLEFT", (i - 1) * 118, -10)
    D.btns[i] = b
  end

  D.note = UI.Text(box, BT.Font("GameFontHighlight"), "voy_discord_note")
  D.note:SetPoint("TOPLEFT", D.btns[1], "BOTTOMLEFT", 0, -12)
  D.note:SetWidth(350)
  D.note:SetJustifyH("LEFT")
  D.note:SetTextColor(unpack(UI.colors.accent))

  V.OnChange(function() if frame:IsVisible() then V.Refresh() end end)
  C_Timer.NewTicker(30, function() if frame:IsVisible() then V.Refresh() end end)   -- "in 5 min" moves on
  return frame
end

-- gamepad: Up / Down choose a voyage, A answers (or edits / deletes), X creates, Y passes GoW's on,
-- R3 opens the game calendar (organizers; a secure binding set while Musters is open)
function V.OnAction(action)
  if action == "ACCEPT" then respondMenu()
  elseif action == "ALT" then if BT.IsOfficerSelf() then V.OpenForm() end
  elseif action == "ALT2" then if BT.IsOfficerSelf() and V.HasGoW() then V.ImportGoW(true) end
  elseif list then list:HandleAction(action) end
end

-- ---------------------------------------------------------------------------
--  Create / edit window (officers). Every row is reachable with the gamepad.
-- ---------------------------------------------------------------------------
local form, fRows, fSel = nil, {}, 1
local fState = {}

local function dayLabel(offset)
  local t = time({ year = fState.y0, month = fState.m0, day = fState.d0 + offset, hour = 12 })
  return whenText(t):gsub("%s+%d%d:%d%d$", "")
end

local function formTime()
  return time({ year = fState.y0, month = fState.m0, day = fState.d0 + fState.day, hour = fState.hour, min = fState.min, sec = 0 })
end

local function updateForm()
  local f = form
  f.dayBtn:SetLabel("< " .. dayLabel(fState.day) .. " >")
  f.hourBtn:SetLabel("< " .. string.format("%02d", fState.hour) .. " >")
  f.minBtn:SetLabel("< " .. string.format("%02d", fState.min) .. " >")
  f.kindBtn:SetLabel("< " .. kindName(fState.kind) .. " >")
end

local function setFormSel(i)
  fSel = math.max(1, math.min(#fRows, i))
  for j, r in ipairs(fRows) do r.sel:SetShown(j == fSel) end
end

local function submit()
  local ok, res = V.Save(fState.editId, formTime(), fState.kind, form.titleBox:GetText(), form.descBox:GetText())
  if not ok then form.msg:SetText("|cffd8423f" .. (L[res] or tostring(res)) .. "|r") return end
  sel = res
  form:Hide()
  V.Refresh()
end

local function buildForm()
  form = UI.Window("BlacktideVoyageForm", 560, 372, "voy_form_title", { plaqueW = 280 })
  form.hintFn = function() return L.hint_voy_form end
  local c = form.content
  local CTRL_X, y = 130, 0

  local function addRow(labelKey, h, build, handlers)
    local r = CreateFrame("Frame", nil, c)
    r:SetPoint("TOPLEFT", 0, -y)
    r:SetSize(500, h)
    r.sel = r:CreateTexture(nil, "BACKGROUND")
    r.sel:SetAllPoints()
    r.sel:SetColorTexture(unpack(C.sel))
    r.sel:Hide()
    if labelKey then
      local lb = UI.Text(r, BT.Font("GameFontNormal"), labelKey)
      lb:SetPoint("TOPLEFT", 6, -7)
      lb:SetWidth(CTRL_X - 14)
      lb:SetJustifyH("LEFT")
      lb:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
    end
    build(r)
    for k, v in pairs(handlers or {}) do r[k] = v end
    fRows[#fRows + 1] = r
    y = y + h + 4
    return r
  end

  local function cycler(r, onCycle)
    local b = UI.Button(r, 200, 24, nil, function(_, btn) onCycle(btn == "RightButton" and -1 or 1) end)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetPoint("TOPLEFT", CTRL_X, -3)
    return b
  end

  addRow("voy_f_title", 30, function(r)
    form.titleBox = UI.EditBox(r, 340, 24)
    form.titleBox:SetPoint("TOPLEFT", CTRL_X, -3)
    form.titleBox:SetMaxLetters(TITLE_MAX)
  end, { activate = function() form.titleBox:SetFocus() end })

  addRow("voy_f_desc", 30, function(r)
    form.descBox = UI.EditBox(r, 340, 24)
    form.descBox:SetPoint("TOPLEFT", CTRL_X, -3)
    form.descBox:SetMaxLetters(DESC_MAX)
  end, { activate = function() form.descBox:SetFocus() end })

  local function stepDay(d) fState.day = (fState.day + d) % 91; updateForm() end
  addRow("voy_f_day", 30, function(r) form.dayBtn = cycler(r, stepDay) end,
    { activate = function() stepDay(1) end, left = function() stepDay(-1) end, right = function() stepDay(1) end })

  local function stepHour(d) fState.hour = (fState.hour + d) % 24; updateForm() end
  addRow("voy_f_hour", 30, function(r) form.hourBtn = cycler(r, stepHour) end,
    { activate = function() stepHour(1) end, left = function() stepHour(-1) end, right = function() stepHour(1) end })

  local function stepMin(d) fState.min = (fState.min + 15 * d) % 60; updateForm() end
  addRow("voy_f_min", 30, function(r) form.minBtn = cycler(r, stepMin) end,
    { activate = function() stepMin(1) end, left = function() stepMin(-1) end, right = function() stepMin(1) end })

  local function stepKind(d) fState.kind = (fState.kind - 1 + d) % #KINDS + 1; updateForm() end
  addRow("voy_f_kind", 30, function(r) form.kindBtn = cycler(r, stepKind) end,
    { activate = function() stepKind(1) end, left = function() stepKind(-1) end, right = function() stepKind(1) end })

  addRow(nil, 34, function(r)
    form.submit = UI.Button(r, 150, 28, "voy_publish", submit)
    form.submit:SetPoint("TOPLEFT", CTRL_X, -3)
    local cancel = UI.Button(r, 100, 28, "cancel", function() form:Hide() end)
    cancel:SetPoint("LEFT", form.submit, "RIGHT", 10, 0)
  end, { activate = submit })

  form.msg = UI.Text(c, BT.Font("GameFontHighlight"))
  form.msg:SetPoint("TOPLEFT", CTRL_X, -y - 2)
  form.msg:SetWidth(370)
  form.msg:SetJustifyH("LEFT")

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
    elseif action == "ACCEPT" then if r.activate then r.activate() end
    elseif action == "ALT" then submit() end
  end
end

-- id: edit that voyage; none: a new one (tomorrow 21:00 as a start)
function V.OpenForm(id)
  if not BT.IsOfficerSelf() then BT.Print(L.voy_err_officer) return end
  if not form then buildForm() end
  local e = id and V.Get(id)
  local now = date("*t", BT.Now())
  fState = { y0 = now.year, m0 = now.month, d0 = now.day, editId = e and e.id or nil }
  if e then
    local t = date("*t", e.t)
    local days = math.floor((time({ year = t.year, month = t.month, day = t.day, hour = 12 }) -
                             time({ year = now.year, month = now.month, day = now.day, hour = 12 })) / 86400 + 0.5)
    fState.day = math.max(0, math.min(90, days))
    fState.hour, fState.min, fState.kind = t.hour, t.min - t.min % 15, e.kind
    form.titleBox:SetText(e.title)
    form.descBox:SetText(e.desc or "")
  else
    fState.day, fState.hour, fState.min, fState.kind = 1, 21, 0, 1
    form.titleBox:SetText("")
    form.descBox:SetText("")
  end
  form.title:SetText(L.voy_form_title)
  form.msg:SetText("")
  updateForm()
  setFormSel(1)
  form:Show()
  form:Raise()
end

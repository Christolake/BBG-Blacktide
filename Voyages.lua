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
--    to the guild (V.ImportGoW). PLACEHOLDER: the names of GoW's saved data are not
--    known yet (see GOW_GLOBALS / normalizeGoW below); nothing here writes to GoW.
--  * Answers stay inside the game. Until we know how to reach Discord / GoW, the
--    detail pane reminds everybody to answer there too (SHOW_DISCORD_NOTE).
--
--  Stored per guild in BT.db.voyagesByGuild[guild] = { events = { [id] = event }, gone = { [id] = rev } }
--  event = { id, rev, t (UTC epoch), kind (1..5), src ("bt" | "gow"), title, desc, by, rsvp = { [name] = 1|2|3 } }
--
--  Wire (guild channel):
--    VE id rev t kind src title desc    (officers) a voyage
--    VD id rev                          (officers) deleted
--    VR id state                        (anyone) my answer: 1 going, 2 maybe, 3 no, 0 cleared
--    VQ                                 (login) "send me the voyages"
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local V = {}
BT.Voyages = V

-- Switched off for now: the Tavern shows it greyed out ("coming soon") and nothing opens it.
-- Set to true to open it again.
V.ENABLED = false

local SHOW_DISCORD_NOTE = true        -- remove when answers can reach Discord / GoW
local KINDS = { "raid", "pvp", "rp", "meeting", "other" }     -- wire: 1..5
local STATE_KEYS = { "yes", "maybe", "no" }                   -- wire: 1..3
local STATE_HEX = { "|cff66ff66", "|cffffd100", "|cffff6666" }
local KEEP_PAST = 3 * 86400           -- a finished voyage stays listed this long
local MAX_AHEAD = 400 * 86400
local REMIND = 3600                   -- banner this long before the start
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
  return s and s.events[id] or nil
end

-- upcoming (and just finished) voyages, soonest first
function V.List()
  local s = store()
  local out = {}
  if not s then return out end
  prune()
  for _, e in pairs(s.events) do out[#out + 1] = e end
  table.sort(out, function(a, b)
    if a.t ~= b.t then return a.t < b.t end
    return a.id < b.id
  end)
  return out
end

function V.UpcomingCount()
  local n, now = 0, BT.Now()
  for _, e in ipairs(V.List()) do if e.t >= now then n = n + 1 end end
  return n
end

function V.MyState(e)
  return e and e.rsvp and e.rsvp[me()] or 0
end

function V.Counts(e)
  local c = { 0, 0, 0 }
  for _, st in pairs(e.rsvp or {}) do
    if c[st] then c[st] = c[st] + 1 end
  end
  return c[1], c[2], c[3]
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
  e.by = BT.Short(BT.me or "")
  e.rev = math.max(BT.Now(), (old and old.rev or 0) + 1)
  s.events[vid] = e
  s.gone[vid] = nil
  sendEvent(e)
  changed()
  return true, vid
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
  e.by = BT.Short(sender)
  s.events[vid] = e
  s.gone[vid] = nil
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
  if dist ~= "GUILD" or not BT.IsOfficerSelf() then return end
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
  if not BT.db or not BT.InGuild() or not BT.Alerts then return end
  local now = BT.Now()
  for _, e in ipairs(V.List()) do
    local left = e.t - now
    if left > 0 and left <= REMIND and not reminded[e.id] and V.MyState(e) ~= 3 then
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
--  Guilds of WoW (PLACEHOLDER)
--  The GoW desktop app writes its data next to the GoW addon; an addon can read what
--  another addon loaded. We do not know yet how GoW names it, so these are guesses:
--  fix GOW_GLOBALS / GOW_LISTS / the field names in normalizeGoW once the saved
--  variables file of the GoW addon has been looked at (/bt voyages gow lists what it finds).
-- ---------------------------------------------------------------------------
local GOW_GLOBALS = { "GuildsOfWoWDB", "GuildsOfWoW", "GOWDB", "GoWDB", "GuildsOfWoWData" }
local GOW_LISTS = { "events", "upcomingEvents", "Events", "calendar" }

local function gowData()
  for _, name in ipairs(GOW_GLOBALS) do
    local t = _G[name]
    if type(t) == "table" then return t, name end
  end
end

function V.HasGoW() return gowData() ~= nil end

local function first(t, keys)
  for _, k in ipairs(keys) do
    if t[k] ~= nil then return t[k] end
  end
end

-- one GoW event -> { id, t, title, desc } (nil when it does not look like one)
local function normalizeGoW(e, index)
  if type(e) ~= "table" then return nil end
  local t = tonumber(first(e, { "start", "startTime", "startTimestamp", "timestamp", "time", "date" }))
  if t and t > 1e11 then t = t / 1000 end                       -- milliseconds
  local title = first(e, { "title", "name", "eventName" })
  if not t or type(title) ~= "string" then return nil end
  local gid = first(e, { "id", "eventId", "uid" })
  if type(gid) ~= "string" and type(gid) ~= "number" then gid = index end    -- (a table has no stable id)
  if type(gid) ~= "string" and type(gid) ~= "number" then return nil end
  local desc = first(e, { "description", "desc", "notes" })
  if type(desc) ~= "string" then desc = "" end
  return { id = "g" .. tostring(gid):gsub("[^%w]", ""):sub(1, 12), t = t, title = title, desc = desc }
end

-- officers: pass the GoW events on to the guild. verbose: print what happened.
function V.ImportGoW(verbose)
  local function say(msg) if verbose then BT.Print(msg) end end
  if not BT.IsOfficerSelf() then say(L.voy_err_officer) return 0 end
  local data, name = gowData()
  if not data then
    say(L.voy_gow_none)
    return 0
  end
  local list
  for _, k in ipairs(GOW_LISTS) do
    if type(data[k]) == "table" then list = data[k] break end
  end
  if not list then say(BT.Lf("voy_gow_nolist", name)) return 0 end
  local s, n, seen = store(), 0, 0
  for i, raw in pairs(list) do
    seen = seen + 1
    if seen > 200 or n >= 25 then break end                  -- a few at a time, never a flood
    local g = normalizeGoW(raw, i)
    if g and s then
      local old = s.events[g.id]
      local same = old and old.t == math.floor(g.t) and old.title == BT.SafeName(g.title, TITLE_MAX)
        and (old.desc or "") == BT.SafeName(g.desc, DESC_MAX)
      if not same and V.Save(g.id, g.t, 5, g.title, g.desc, "gow") then n = n + 1 end
    end
  end
  say(BT.Lf("voy_gow_done", n))
  return n
end

-- /bt voyages [gow]
function V.Slash(sub)
  if sub == "gow" then
    local data, name = gowData()
    BT.Print(data and BT.Lf("voy_gow_found", name) or L.voy_gow_none)
    V.ImportGoW(true)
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

local function respondMenu()
  local e = current()
  if not e then return end
  local items = {}
  for i, key in ipairs(STATE_KEYS) do
    items[#items + 1] = { text = STATE_HEX[i] .. L["voy_" .. key] .. "|r", onClick = function() V.Respond(e.id, i) end }
  end
  items[#items + 1] = { text = L.voy_clear, onClick = function() V.Respond(e.id, 0) end }
  if BT.IsOfficerSelf() then
    items[#items + 1] = { text = L.voy_edit, onClick = function() V.OpenForm(e.id) end }
    items[#items + 1] = { text = L.voy_delete, onClick = function()
        UI.Menu(L.voy_delete_q, {
          { text = L.yes, onClick = function() V.Delete(e.id) end },
          { text = L.no },
        })
      end }
  end
  items[#items + 1] = { text = L.cancel }
  UI.Menu(e.title, items)
end

local function refreshDetail()
  local e = current()
  D.box:SetShown(e ~= nil)
  D.empty:SetShown(e == nil)
  if not e then return end
  D.title:SetText(e.title)
  D.when:SetText(whenText(e.t) .. "   |cffbbbbbb(" .. inText(e.t) .. ")|r")
  D.kind:SetText(kindName(e.kind) .. (e.src == "gow" and ("  |cffbbbbbb- " .. L.voy_from_gow .. "|r") or ""))
  D.by:SetText(BT.Lf("voy_by", BT.PlayerTag(e.by or "?", { noLevel = true })))
  D.desc:SetText((e.desc and e.desc ~= "") and e.desc or L.voy_no_desc)
  local y, m, n = V.Counts(e)
  D.counts:SetText(STATE_HEX[1] .. L.voy_yes .. " " .. y .. "|r   " .. STATE_HEX[2] .. L.voy_maybe .. " " .. m .. "|r   " ..
                   STATE_HEX[3] .. L.voy_no .. " " .. n .. "|r")
  local mine = V.MyState(e)
  for i, b in ipairs(D.btns) do b:SetActive(mine == i) end
  D.note:SetShown(SHOW_DISCORD_NOTE)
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
  D.gow:SetShown(officer and V.HasGoW())
  refreshDetail()
end

function V.Build(parent)
  frame = CreateFrame("Frame", nil, parent)
  frame:SetAllPoints()
  frame:Hide()

  local head = UI.Text(frame, "GameFontNormalLarge", "voy_title")
  head:SetPoint("TOPLEFT", 8, -4)
  head:SetTextColor(C.accent[1], C.accent[2], C.accent[3])

  D.new = UI.Button(frame, 150, 24, "voy_new", function() V.OpenForm() end)
  D.new:SetPoint("TOPRIGHT", -4, 0)
  D.gow = UI.Button(frame, 150, 24, "voy_gow", function() V.ImportGoW(true) end)
  D.gow:SetPoint("RIGHT", D.new, "LEFT", -6, 0)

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
    row.cols[2]:SetText(e.title)
    if st == 1 then row.cols[2]:SetTextColor(0.4, 1, 0.4)
    elseif st == 2 then row.cols[2]:SetTextColor(1, 0.82, 0)
    elseif st == 3 then row.cols[2]:SetTextColor(1, 0.4, 0.4)
    else row.cols[2]:SetTextColor(past and C.dim[1] or 1, past and C.dim[2] or 1, past and C.dim[3] or 1) end
  end
  list.onSelect = function(e) sel = e and e.id or nil; refreshDetail() end
  list.onClick = function(e) if e then sel = e.id; refreshDetail() end end
  list.onActivate = function(e) if e then sel = e.id; respondMenu() end end

  D.empty = UI.Text(frame, "GameFontHighlight", "voy_empty")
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
  icon:SetTexture("Interface\\AddOns\\Blacktide\\Media\\tabs\\voyages")

  D.title = UI.Text(box, "GameFontNormalLarge")
  D.title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
  D.title:SetWidth(300)
  D.title:SetJustifyH("LEFT")
  D.title:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  D.when = UI.Text(box, "GameFontHighlight")
  D.when:SetPoint("TOPLEFT", D.title, "BOTTOMLEFT", 0, -4)
  D.when:SetJustifyH("LEFT")
  D.kind = UI.Text(box, "GameFontHighlightSmall")
  D.kind:SetPoint("TOPLEFT", D.when, "BOTTOMLEFT", 0, -3)
  D.kind:SetJustifyH("LEFT")

  D.by = UI.Text(box, "GameFontHighlightSmall")
  D.by:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -10)
  D.by:SetJustifyH("LEFT")
  D.desc = UI.Text(box, "GameFontHighlight")
  D.desc:SetPoint("TOPLEFT", D.by, "BOTTOMLEFT", 0, -8)
  D.desc:SetWidth(360)
  D.desc:SetJustifyH("LEFT")
  D.desc:SetJustifyV("TOP")
  D.desc:SetHeight(110)

  D.counts = UI.Text(box, "GameFontHighlight")
  D.counts:SetPoint("TOPLEFT", D.desc, "BOTTOMLEFT", 0, -8)

  D.btns = {}
  for i, key in ipairs(STATE_KEYS) do
    local b = UI.Button(box, 112, 28, "voy_" .. key, function() local e = current(); if e then V.Respond(e.id, i) end end)
    b:SetPoint("TOPLEFT", D.counts, "BOTTOMLEFT", (i - 1) * 118, -10)
    D.btns[i] = b
  end

  D.note = UI.Text(box, "GameFontHighlight", "voy_discord_note")
  D.note:SetPoint("TOPLEFT", D.btns[1], "BOTTOMLEFT", 0, -12)
  D.note:SetWidth(350)
  D.note:SetJustifyH("LEFT")
  D.note:SetTextColor(1, 0.82, 0)

  V.OnChange(function() if frame:IsVisible() then V.Refresh() end end)
  C_Timer.NewTicker(30, function() if frame:IsVisible() then V.Refresh() end end)   -- "in 5 min" moves on
  return frame
end

-- gamepad: Up / Down choose a voyage, A answers (or edits / deletes), X creates, Y passes GoW's on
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
  if not ok then form.msg:SetText("|cffff6666" .. (L[res] or tostring(res)) .. "|r") return end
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
      local lb = UI.Text(r, "GameFontNormal", labelKey)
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

  form.msg = UI.Text(c, "GameFontHighlight")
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

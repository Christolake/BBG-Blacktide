local ADDON, BT = ...

-- ============================================================================
--  Ranks: the Quarterdeck's crew tools (officers)
--    * Crew & ranks: the whole roster with search and filters, select many,
--      pick a rank, queue the changes, apply them one press at a time.
--    * Rank rules: up to 8 rules (level, class, current rank, days in the
--      guild, days offline, note text, has the addon) -> a rank. First match
--      wins. Protected ranks are never touched; demotions only if allowed.
--      "To change" lists who the rules would move; a login reminder says so.
--    * Stats: the guild in numbers (by class, level band, rank); a line opens
--      the roster filtered on it.
--  (Ideas from the Free Guild addon by DecardCain; the code here is ours.)
--
--  Applying a change: the game lets only its own UI (or a real button press)
--  change ranks. "Apply next" is a SECURE button that runs the game's own
--  /gpromote or /gdemote, one rank step per press (mouse, the X button of the
--  controller, or a key binding). The new rank is assumed at once so the next
--  press goes on; the roster confirms it, and a change that didn't go through
--  is queued again once. If this client refuses it ("only available to the
--  Blizzard UI"), the addon switches to the command helper (copy / paste in
--  chat) for this guild, by itself.
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local K = {}
BT.Ranks = K
-- A queued change can also be "expel": the same queue, the same secure button
-- (/gremove instead of /gpromote), the same fallback to the command helper.
local REMOVE = "remove"
K.REMOVE = REMOVE
local REMOVE_BATCH = 240      -- one press runs several /gremove lines, up to this many characters

local MAX_RULES = 8
local LEVEL_MAX = 60
local BANDS = { { 1, 19 }, { 20, 39 }, { 40, 49 }, { 50, 59 }, { 60, 60 } }
local SINCE_STEPS = { 0, 1, 3, 7, 14, 30, 60, 90, 180 }      -- days (0 = any)
local OFF_STEPS = { 0, 3, 7, 14, 30, 60, 90 }                 -- days offline (0 = any)
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

-- ---------------------------------------------------------------------------
--  Per-guild data (this officer's computer)
-- ---------------------------------------------------------------------------
local function gdb()
  local g = BT.GuildName()
  if not g or not BT.db then return nil end
  BT.db.rankRules = BT.db.rankRules or {}
  local d = BT.db.rankRules[g]
  if not d then
    d = { rules = {}, protected = {}, allowDemote = false, remind = true, log = {} }
    -- officer ranks are protected from the start
    for r = 0, (BT.OfficerMaxRank and BT.OfficerMaxRank() or 1) do d.protected[r] = true end
    BT.db.rankRules[g] = d
  end
  d.rules, d.protected, d.log = d.rules or {}, d.protected or {}, d.log or {}
  return d
end
K.Data = gdb

local listeners = {}
function K.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do pcall(fn) end end

local function log(text)
  local d = gdb()
  if not d then return end
  table.insert(d.log, 1, { t = BT.Now(), text = text })
  while #d.log > 100 do table.remove(d.log) end
end

-- ---------------------------------------------------------------------------
--  Ranks of the guild
-- ---------------------------------------------------------------------------
function K.NumRanks()
  local n = GuildControlGetNumRanks and GuildControlGetNumRanks() or 0
  if n == 0 then
    for _, m in pairs(BT.roster) do if m.rankIndex and m.rankIndex + 1 > n then n = m.rankIndex + 1 end end
  end
  return n
end

function K.RankName(idx)
  if idx == nil then return "?" end
  local n = GuildControlGetRankName and GuildControlGetRankName(idx + 1)
  if type(n) == "string" and n ~= "" then return n end
  for _, m in pairs(BT.roster) do if m.rankIndex == idx and m.rank then return m.rank end end
  return "#" .. (idx + 1)
end

local function myRank()
  local m = BT.roster[BT.me or ""]
  if m and m.rankIndex then return m.rankIndex end
  local _, _, r = GetGuildInfo and GetGuildInfo("player")
  return tonumber(r)
end

local function allowed(fn)
  local f = _G[fn]
  if type(f) ~= "function" then return true end
  local ok, v = pcall(f)
  return ok and v and true or false
end

-- can I move this member to that rank? (true, or false and why)
local function readOnlyCouncil()
  return BT.CouncilObserver and BT.CouncilObserver() and not BT.ObserverSelf()
end

function K.CanSet(m, to)
  if readOnlyCouncil() then return false, L.observer_no_rank end
  local mine = myRank()
  if not mine then return false, L.rk_why_norank end
  if not m or m.rankIndex == nil or to == nil then return false, "?" end
  if BT.ObserverSelf and BT.ObserverSelf() and (to ~= REMOVE or not BT.GameCan("remove")) then
    return false, L.rk_why_remove
  end
  if to == REMOVE then
    local d = gdb()
    if m.rankIndex <= mine then return false, L.rk_why_above end
    if d and d.protected[m.rankIndex] then return false, L.rk_why_protected end
    if m.rankIndex <= ((BT.OfficerMaxRank and BT.OfficerMaxRank()) or 2) then return false, L.rk_why_protected end
    if not allowed("CanGuildRemove") then return false, L.rk_why_remove end
    return true
  end
  if to < 0 or to >= K.NumRanks() then return false, "?" end
  if m.rankIndex <= mine then return false, L.rk_why_above end         -- my rank or higher: not mine to move
  if to <= mine then return false, L.rk_why_mine end                  -- nobody up to my own rank
  if to < m.rankIndex and not allowed("CanGuildPromote") then return false, L.rk_why_promote end
  if to > m.rankIndex and not allowed("CanGuildDemote") then return false, L.rk_why_demote end
  return true
end

-- ---------------------------------------------------------------------------
--  Rules
--  rule = { on, rank, min, max, class, fromRank, sinceMin, offDays, note, onote, addon }
--  (a missing field = no condition; every given one must match)
-- ---------------------------------------------------------------------------
local function lower(s) return (s or ""):lower() end

-- RANK BY MAIN: the rank of this alt's main in the main guild (Blacktide), as
-- MY characters last read Blacktide's roster (Links.MainStatus) - never a
-- message. Only a CONFIRMED main that is still in Blacktide counts. Returns
-- the rank of the same NAME in my guild (the two guilds number their ranks
-- differently), and the main's rank name.
function K.MainRankIndex(m)
  if not m or not BT.Links then return nil end
  local me = BT.Links.Full(m.full or m.name) or m.name
  local main, status = BT.Links.MainOf(me)
  if status ~= "confirmed" or not main then return nil end
  local st = BT.Links.MainStatus(main)
  if not st or not st.present or not st.rank or st.rank == "" then return nil end
  for i = 0, K.NumRanks() - 1 do
    if lower(K.RankName(i)) == lower(st.rank) then return i, st.rank, main end
  end
  return nil, st.rank
end

-- Entry, level and raid participation are local to each character.
-- This filter applies only to Handbook reviews, not configured rank rules.
local localRanks = { initiate=true, grunt=true, warsworn=true, warsong=true, warsworne=true }
local function localRank(name)
  return localRanks[lower(name):gsub("%s+", "")]
end

local function mainRankReview(member)
  if not member or type(member.rankIndex) ~= "number" then return end
  local current = K.RankName(member.rankIndex)
  if localRank(current) then return end
  local rank, rankName, main = K.MainRankIndex(member)
  if rank and rank ~= member.rankIndex and not localRank(rankName) then
    return { name = member.name, main = main, current = current, expected = rankName }
  end
end

function K.MainRankReviews()
  local reviews = {}
  if not BT.RealOfficerSelf() or not BT.Links.IsAltGuild(BT.GuildName()) then return reviews end
  for _, member in pairs(BT.roster) do
    local review = mainRankReview(member)
    if review then reviews[#reviews + 1] = review end
  end
  table.sort(reviews, function(a, b) return a.name < b.name end)
  return reviews
end

-- the highest rank a rule may give: never an officer rank (those are set by
-- hand: a wrong or forged link must never make an officer)
local function officerCap() return (BT.OfficerMaxRank and BT.OfficerMaxRank()) or 2 end

function K.Matches(r, m)
  if not r or not r.on or r.rank == nil or not m then return false end
  if r.byMain and not K.MainRankIndex(m) then return false end
  local lv = m.level or 0
  if r.min and lv < r.min then return false end
  if r.max and lv > r.max then return false end
  if r.class and r.class ~= m.class then return false end
  if r.fromRank ~= nil and m.rankIndex ~= r.fromRank then return false end
  if r.sinceMin and r.sinceMin > 0 then
    local days = BT.MemberDays(m.name)
    -- (nil: already in the guild before the addon came: counts as long enough)
    if days and days < r.sinceMin then return false end
  end
  if r.offDays and r.offDays > 0 then
    if m.online or not m.offHours or m.offHours < r.offDays * 24 then return false end
  end
  if r.note and r.note ~= "" and not lower(m.note):find(lower(r.note), 1, true) then return false end
  if r.onote and r.onote ~= "" and not lower(m.onote):find(lower(r.onote), 1, true) then return false end
  if r.addon == true and not BT.HasAddon(m.name) then return false end
  if r.addon == false and BT.HasAddon(m.name) then return false end
  return true
end

local function rankLabel(index)
  if index == REMOVE then return "|cffd8423f" .. L.rk_expel .. "|r" end
  return UI.RankLabel(K.RankName(index),index)
end

local function className(c)
  local t = _G.LOCALIZED_CLASS_NAMES_MALE
  return (t and t[c]) or (c:sub(1, 1) .. c:sub(2):lower())
end

-- "level 15-29, Warrior, 14+ days in the guild"
function K.Conditions(r)
  local t = {}
  if r.min or r.max then t[#t + 1] = BT.Lf("rk_c_level", r.min or 1, r.max or LEVEL_MAX) end
  if r.class then t[#t + 1] = className(r.class) end
  if r.fromRank ~= nil then t[#t + 1] = BT.Lf("rk_c_from", rankLabel(r.fromRank)) end
  if r.sinceMin and r.sinceMin > 0 then t[#t + 1] = BT.Lf("rk_c_since", r.sinceMin) end
  if r.offDays and r.offDays > 0 then t[#t + 1] = BT.Lf("rk_c_off", r.offDays) end
  if r.note and r.note ~= "" then t[#t + 1] = BT.Lf("rk_c_note", r.note) end
  if r.onote and r.onote ~= "" then t[#t + 1] = BT.Lf("rk_c_onote", r.onote) end
  if r.byMain then t[#t + 1] = L.rk_c_bymain end
  if r.addon == true then t[#t + 1] = L.rk_c_addon end
  if r.addon == false then t[#t + 1] = L.rk_c_noaddon end
  if #t == 0 then return L.rk_c_everyone end
  return table.concat(t, ", ")
end

function K.Target(m)
  local d = gdb()
  if not d then return nil end
  for _, r in ipairs(d.rules) do
    if K.Matches(r, m) then
      if r.byMain then return (K.MainRankIndex(m)), r end      -- (the rank of the same name as the main's)
      return r.rank, r
    end
  end
end

-- the change the rules plan for this member, when I can make it: to, why
function K.Planned(m)
  local d = gdb()
  if not d or not m or m.rankIndex == nil or d.protected[m.rankIndex] then return nil end
  local to, rule = K.Target(m)
  if to == nil or to == m.rankIndex or d.protected[to] then return nil end
  if rule and rule.byMain and to <= officerCap() then return nil end     -- (never into an officer rank)
  if to > m.rankIndex and not d.allowDemote then return nil end
  if not K.CanSet(m, to) then return nil end
  return to, K.Conditions(rule)
end

function K.Plan()
  local out = {}
  for _, m in pairs(BT.roster) do
    local to, why = K.Planned(m)
    if to then out[#out + 1] = { m = m, to = to, why = why } end
  end
  table.sort(out, function(a, b) return a.m.name < b.m.name end)
  return out
end

-- ---------------------------------------------------------------------------
--  Queue
-- ---------------------------------------------------------------------------
K.queue = {}          -- { name, to, why, tries }
local expect = {}     -- name -> { rank (expected), t, job }

function K.Queue(name, to, why)
  if readOnlyCouncil() or (BT.ObserverSelf and BT.ObserverSelf() and not K.CanSet(BT.roster[name], to)) then return end
  for _, j in ipairs(K.queue) do
    if j.name == name then j.to, j.why = to, why or j.why; changed() return end
  end
  K.queue[#K.queue + 1] = { name = name, to = to, why = why or L.rk_manual }
  changed()
end

function K.ClearQueue() if not readOnlyCouncil() then wipe(K.queue); changed() end end

function K.QueuePlan()
  if BT.CouncilObserver and BT.CouncilObserver() then return 0 end
  local n = 0
  for _, p in ipairs(K.Plan()) do K.Queue(p.m.name, p.to, p.why); n = n + 1 end
  return n
end

-- the next command to send: "/gpromote Name", member, job (or nil)
local function nextCommand()
  while #K.queue > 0 do
    local j = K.queue[1]
    local m = BT.roster[j.name]
    if not m or m.rankIndex == j.to then
      table.remove(K.queue, 1)
    else
      local ok, why = K.CanSet(m, j.to)
      if ok and j.to == REMOVE then return "/gremove " .. (m.full or m.name), m, j end
      if ok then return ((j.to < m.rankIndex) and "/gpromote " or "/gdemote ") .. (m.full or m.name), m, j end
      BT.Print(BT.Lf("rk_skipped", j.name, tostring(why)))
      log("skipped " .. j.name .. ": " .. tostring(why))
      table.remove(K.queue, 1)
    end
  end
end

-- the roster arrived: confirm what was sent, queue again what didn't go through
local RECON, RECON_HARD = 6, 15
local rosterAt = 0
local function reconcile()
  rosterAt = GetTime()
  local now = GetTime()
  for name, e in pairs(expect) do
    local m = BT.roster[name]
    if not m then
      expect[name] = nil
    elseif e.rank ~= REMOVE and m.rankIndex == e.rank then
      expect[name] = nil                                 -- confirmed
    elseif now - e.t >= RECON then
      expect[name] = nil                                 -- the game didn't do it
      local job = e.job
      job.tries = (job.tries or 0) + 1
      if job.tries < 2 and job.to ~= m.rankIndex then
        table.insert(K.queue, 1, job)
        BT.Print(BT.Lf("rk_retry", name, rankLabel(m.rankIndex)))
      else
        BT.Print(BT.Lf("rk_failed", name, rankLabel(m.rankIndex)))
      end
      log("not confirmed: " .. name .. " is " .. K.RankName(m.rankIndex))
    elseif e.rank ~= REMOVE then
      m.rankIndex, m.rank, m.pending = e.rank, K.RankName(e.rank), true   -- (assumed meanwhile)
    end
  end
  changed()
end
BT.On("GUILD_ROSTER_UPDATE", function() if next(expect) then reconcile() end end)

-- ---------------------------------------------------------------------------
--  This client refuses guild commands from a secure button? Then the command
--  helper (copy / paste) takes over, for this guild.
-- ---------------------------------------------------------------------------
local pressedAt = 0
local function blocked() local d = gdb(); return d and d.secureBlocked end
function K.UsesHelper() return blocked() and true or false end
function K.ResetHelper() local d = gdb(); if d then d.secureBlocked = nil end; changed() end

local function refused(msg)
  if GetTime() - pressedAt > 3 or type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
  if msg:find("Blizzard UI", 1, true) or msg:find("interfaz de Blizzard", 1, true) then
    local d = gdb()
    if d and not d.secureBlocked then
      d.secureBlocked = true
      BT.Print(L.rk_blocked)
      log("this client refuses rank commands from a button: helper mode")
      -- what was just "sent" didn't happen: back in the queue, at the front
      for name, e in pairs(expect) do
        local m = BT.roster[name]
        if m and e.from then m.rankIndex, m.rank, m.pending = e.from, K.RankName(e.from), nil end   -- (undo the assumed rank)
        local found = false
        for _, j in ipairs(K.queue) do if j.name == name then found = true end end
        if not found then table.insert(K.queue, 1, e.job) end
      end
      wipe(expect)
      BT.RequestRoster(true)
      changed()
    end
  end
end
BT.On("CHAT_MSG_SYSTEM", function(_, msg) refused(msg) end)
BT.On("UI_ERROR_MESSAGE", function(_, _, msg) refused(msg) end)
BT.On("ADDON_ACTION_FORBIDDEN", function(_, addon) if addon == ADDON then refused("Blizzard UI") end end)
BT.On("ADDON_ACTION_BLOCKED", function(_, addon) if addon == ADDON then refused("Blizzard UI") end end)

-- helper mode: every queued change as chat commands, one step each
local function runHelper()
  local items = {}
  for _, j in ipairs(K.queue) do
    local m = BT.roster[j.name]
    if m and j.to == REMOVE and K.CanSet(m, REMOVE) then
      items[#items + 1] = { cmd = "/gremove " .. (m.full or m.name), name = m.name }
    elseif m and m.rankIndex and m.rankIndex ~= j.to and K.CanSet(m, j.to) then
      local verb = (j.to < m.rankIndex) and "/gpromote " or "/gdemote "
      for _ = 1, math.abs(j.to - m.rankIndex) do items[#items + 1] = { cmd = verb .. (m.full or m.name), name = m.name } end
    end
  end
  if #items == 0 then BT.Print(L.rk_nothing) return end
  K.ClearQueue()
  BT.Guild.RunCommands(items, function() BT.RequestRoster(true) end)
end

-- ---------------------------------------------------------------------------
--  The secure "Apply next" button (one rank step per press)
-- ---------------------------------------------------------------------------
local function preClick(self, _, down)
  if InCombatLockdown() then return end                  -- (no attribute changes in combat)
  self:SetAttribute("macrotext", "")
  -- one press = one change: act on key down when the game uses key down, else on release
  local useDown = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") or false
  if (down and true or false) ~= useDown then return end
  if blocked() then runHelper() return end
  local cmd, m, j = nextCommand()
  if not cmd then BT.Print(L.rk_nothing); changed() return end
  if j.to == REMOVE then
    -- expel: this one and the next ones in the queue, as many as fit in one press
    local lines, size = {}, 0
    while cmd and j.to == REMOVE and size + #cmd + 1 <= REMOVE_BATCH do
      lines[#lines + 1] = cmd
      size = size + #cmd + 1
      log(string.format("%s: %s", m.name, L.rk_expel))
      expect[m.name] = { rank = REMOVE, t = GetTime(), job = { name = j.name, to = REMOVE, why = j.why, tries = j.tries } }
      table.remove(K.queue, 1)
      cmd, m, j = nextCommand()
    end
    self:SetAttribute("macrotext", table.concat(lines, "\n"))
    pressedAt = GetTime()
    BT.After(0.5, function() BT.RequestRoster(true) end)
    BT.After(RECON + 0.5, function() if next(expect) then BT.RequestRoster(true) end end)
    BT.After(RECON_HARD + 0.5, function() if next(expect) then reconcile() end end)
    return
  end
  local step = (j.to < m.rankIndex) and (m.rankIndex - 1) or (m.rankIndex + 1)   -- one step, never past
  self:SetAttribute("macrotext", cmd)
  pressedAt = GetTime()
  local reason=(j.why or ""):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
  log(string.format("%s: %s -> %s (%s)", m.name, K.RankName(m.rankIndex), K.RankName(step), reason))
  expect[m.name] = { rank = step, from = m.rankIndex, t = GetTime(), job = { name = j.name, to = j.to, why = j.why, tries = j.tries } }
  m.rankIndex, m.rank, m.pending = step, K.RankName(step), true
  if step == j.to then table.remove(K.queue, 1) end
  BT.After(0.5, function() BT.RequestRoster(true) end)
  BT.After(RECON + 0.5, function() if next(expect) then BT.RequestRoster(true) end end)
  BT.After(RECON_HARD + 0.5, function() if next(expect) then reconcile() end end)
end

local function makeApply(parent, w, h, name)
  return UI.SecureButton(parent, w, h, name, function(b, proxy)
    b:SetAttribute("type", "macro")
    b:SetAttribute("macrotext", "")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetScript("PreClick", function(self, button, down)
      if InCombatLockdown() then return end
      if not proxy:IsVisible() then self:SetAttribute("macrotext", ""); return end
      preClick(self, button, down)
    end)
    b:HookScript("PostClick", function(self)
      if not InCombatLockdown() then self:SetAttribute("macrotext", "") end
      changed()
    end)
  end)
end

-- the key binding target (Key Bindings > AddOns > Blacktide)
local keyBtn = makeApply(UIParent, 1, 1, "BlacktideRankApplyKey")
keyBtn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -20, 20)
keyBtn:SetAlpha(0)

-- ---------------------------------------------------------------------------
--  Login reminder: someone should get a new rank
-- ---------------------------------------------------------------------------
BT.On("PLAYER_LOGIN", function()
  BT.After(40, function()
    local d = gdb()
    if not d or not d.remind or #d.rules == 0 or not BT.IsOfficerSelf() then return end
    local n = #K.Plan()
    if n > 0 then BT.Print(BT.Lf("rk_remind", n)) end
  end)
end)

-- ---------------------------------------------------------------------------
--  Little helpers for the views
-- ---------------------------------------------------------------------------
local function agoText(m)
  if m.online then return "|cff6fae8f" .. L.rk_online .. "|r" end
  local h = m.offHours
  if not h then return "?" end
  if h < 24 then return BT.Lf("rk_hours", h) end
  local d = math.floor(h / 24)
  local col = d >= 30 and "|cffd8423f" or (d >= 14 and "|cffb89a62" or "")
  return col .. BT.Lf("rk_days", d) .. (col ~= "" and "|r" or "")
end

local function sinceText(m)
  local d = BT.MemberDays(m.name)
  return d and BT.Lf("rk_days", d) or "|cff978f9a-|r"
end

local function band(lv)
  for i, b in ipairs(BANDS) do if lv >= b[1] and lv <= b[2] then return i end end
  return 1
end
local function bandName(i) local b = BANDS[i]; return b[1] == b[2] and tostring(b[1]) or (b[1] .. "-" .. b[2]) end

-- ============================================================================
--  View: Crew & ranks
-- ============================================================================
local crew = {}          -- widgets
local F = { search = "", rank = -1, band = 0, online = false, change = false, class = nil, departed = false }
local sel = {}           -- name -> true
local target = nil       -- rank chosen for the selected members

local function crewData()
  local out = {}
  local q = lower(F.search)
  for _, m in pairs(BT.roster) do
    local ok = true
    if F.rank >= 0 and m.rankIndex ~= F.rank then ok = false end
    if ok and F.band > 0 and band(m.level or 0) ~= F.band then ok = false end
    if ok and F.online and not m.online then ok = false end
    if ok and F.class and m.class ~= F.class then ok = false end
    if ok and F.change and not K.Planned(m) then ok = false end
    if ok and F.departed and not (BT.Links and BT.Links.Departed(BT.Links.Full(m.full or m.name) or m.name)) then ok = false end
    if ok and q ~= "" then
      ok = lower(m.name):find(q, 1, true) or lower(m.note):find(q, 1, true) or lower(m.onote):find(q, 1, true)
        or lower(m.classLoc):find(q, 1, true)
      ok = ok and true or false
    end
    if ok then out[#out + 1] = m end
  end
  table.sort(out, function(a, b)
    if (a.rankIndex or 99) ~= (b.rankIndex or 99) then return (a.rankIndex or 99) < (b.rankIndex or 99) end
    if a.online ~= b.online then return a.online end
    return a.name < b.name
  end)
  return out
end

local function selectedNames()
  local out = {}
  for name in pairs(sel) do if BT.roster[name] then out[#out + 1] = name else sel[name] = nil end end
  table.sort(out)
  return out
end

local function filterLabel()
  local parts = {}
  parts[#parts + 1] = F.rank >= 0 and rankLabel(F.rank) or L.rk_all_ranks
  parts[#parts + 1] = F.band > 0 and BT.Lf("rk_level_band", bandName(F.band)) or L.rk_all_levels
  if F.class then parts[#parts + 1] = className(F.class) end
  if F.online then parts[#parts + 1] = L.rk_online end
  if F.change then parts[#parts + 1] = L.rk_to_change end
  if F.departed then parts[#parts + 1] = L.rk_departed end
  return table.concat(parts, " - ")
end

function K.RefreshCrew()
  if not crew.frame or not crew.frame:IsVisible() then return end
  crew.list:SetData(crewData(), true)
  crew.filters:SetText(filterLabel())
  local n = #selectedNames()
  local t = target and rankLabel(target) or L.rk_pick_rank
  crew.rankBtn:SetLabel(t .. "  ...")
  crew.queueBtn:SetLabel(BT.Lf("rk_queue_sel_short", n))
  local plan = #K.Plan()
  crew.planBtn:SetLabel(BT.Lf("rk_queue_rules_short", plan))
  crew.apply:SetLabel(K.UsesHelper() and BT.Lf("rk_apply_helper", #K.queue) or BT.Lf("rk_apply_next", #K.queue))
  local nxt = K.queue[1]
  crew.status:SetText(nxt and BT.Lf("rk_next_is", nxt.name, rankLabel(nxt.to), nxt.why or "") or L.rk_queue_empty)
end

local function pickTarget()
  if readOnlyCouncil() then return end
  if BT.ObserverSelf and BT.ObserverSelf() then
    if BT.GameCan("remove") then target = REMOVE; K.RefreshCrew() end
    return
  end
  local items = {}
  for rank = (myRank() or -1) + 1, K.NumRanks() - 1 do
    items[#items + 1] = {
      text = rankLabel(rank),
      onClick = function()
        target = rank
        K.RefreshCrew()
      end,
    }
  end
  -- last, apart from the ranks: expel (officers and protected ranks are refused when queued)
  items[#items + 1] = { text = "|cffd8423f" .. L.rk_expel .. "|r", onClick = function() target = REMOVE; K.RefreshCrew() end }
  UI.Menu(L.rk_pick_rank, items)
end

local function queueSelected()
  if readOnlyCouncil() then return end
  local names = selectedNames()
  if #names == 0 then BT.Print(L.rk_none_selected) return end
  if target == nil then BT.Print(L.rk_pick_rank) return end
  local n = 0
  for _, name in ipairs(names) do
    local m = BT.roster[name]
    local ok, why = K.CanSet(m, target)
    if ok and (target == REMOVE or m.rankIndex ~= target) then K.Queue(name, target, L.rk_manual); n = n + 1
    elseif not ok then BT.Print(BT.Lf("rk_skipped", name, why)) end
  end
  BT.Print(BT.Lf("rk_queued", n))
  sel = {}
  K.RefreshCrew()
end

local function memberTip(row, m)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(BT.ClassHex(m.class) .. m.name .. "|r")
  GameTooltip:AddLine(BT.Lf("rk_tip_rank", rankLabel(m.rankIndex), m.level or 0), 1, 1, 1)
  if m.note ~= "" then GameTooltip:AddLine(BT.Lf("rk_tip_note", m.note), 0.9, 0.9, 0.8, true) end
  if m.onote ~= "" then GameTooltip:AddLine(BT.Lf("rk_tip_onote", m.onote), 0.6, 0.9, 1, true) end
  GameTooltip:AddLine(BT.Lf("rk_tip_since", sinceText(m)), 0.8, 0.8, 0.8)
  if BT.HasAddon(m.name) then GameTooltip:AddLine("Blacktide " .. ((BT.db.versions or {})[m.name] or ""), 0.4, 1, 0.4) end
  local to, why = K.Planned(m)
  if to then GameTooltip:AddLine(BT.Lf("rk_tip_rule", rankLabel(to), why), 1, 0.6, 0.2, true) end
  local gone = BT.Links and BT.Links.Departed(BT.Links.Full(m.full or m.name) or m.name)
  if gone then
    GameTooltip:AddLine(BT.Lf("rk_tip_departed", BT.Short(gone.main), date("%d/%m/%Y", gone.lastSeen or 0)), 1, 0.33, 0.33, true)
    if not gone.confirmed then GameTooltip:AddLine(L.rk_tip_departed_note, 0.7, 0.7, 0.7, true) end
    GameTooltip:AddLine(BT.Lf("rk_tip_departed_read", date("%d/%m/%Y", gone.readAt or 0)), 0.6, 0.6, 0.6, true)
  end
  GameTooltip:Show()
end

-- ---------------------------------------------------------------------------
--  Clean-up assistant: who to expel, by answering three questions (how long
--  offline, what level, what rank). Officers' and protected ranks are never
--  offered. The answer goes to the queue, where each name can still be taken
--  out before "Apply next" expels them.
-- ---------------------------------------------------------------------------
function K.PurgeCandidates(days, maxLevel, rank)
  local out = {}
  for _, m in pairs(BT.roster) do
    local off = not m.online and m.offHours and m.offHours >= (days or 0) * 24
    if (days == 0 or off) and (not maxLevel or (m.level or 0) <= maxLevel)
      and (rank == nil or m.rankIndex == rank) and not BT.IsMe(m.name) and K.CanSet(m, REMOVE) then
      out[#out + 1] = m
    end
  end
  table.sort(out, function(a, b) return (a.offHours or 0) > (b.offHours or 0) end)
  return out
end
function K.PurgeWizard()
  if not BT.IsOfficerSelf() then return end
  local function finish(days, maxLevel, rank)
    local list = K.PurgeCandidates(days, maxLevel, rank)
    if #list == 0 then BT.Print(L.rk_purge_none) return end
    local why = BT.Lf("rk_purge_why", days, maxLevel or LEVEL_MAX, rank and rankLabel(rank) or L.rk_all_ranks)
    UI.Menu(BT.Lf("rk_purge_confirm", #list), {
      { text = L.yes, onClick = function()
          for _, m in ipairs(list) do K.Queue(m.name, REMOVE, why) end
          BT.Print(BT.Lf("rk_queued", #list))
          K.OpenQueue()
        end },
      { text = L.no },
    })
  end
  local function askRank(days, maxLevel)
    local items = { { text = L.rk_all_ranks, onClick = function() finish(days, maxLevel, nil) end } }
    local d = gdb()
    for r = (myRank() or 0) + 1, K.NumRanks() - 1 do
      if not (d and d.protected[r]) and r > ((BT.OfficerMaxRank and BT.OfficerMaxRank()) or 2) then
        items[#items + 1] = { text = (r + 1) .. ". " .. rankLabel(r), onClick = function() finish(days, maxLevel, r) end }
      end
    end
    UI.Menu(L.rk_purge_q_rank, items)
  end
  local function askLevel(days)
    local items = { { text = L.rk_all_levels, onClick = function() askRank(days, nil) end } }
    for _, lv in ipairs({ 10, 20, 30, 40, 50, LEVEL_MAX - 1 }) do
      items[#items + 1] = { text = BT.Lf("rk_purge_level", lv), onClick = function() askRank(days, lv) end }
    end
    UI.Menu(L.rk_purge_q_level, items)
  end
  local items = {}
  for _, d in ipairs({ 14, 30, 60, 90, 180 }) do
    items[#items + 1] = { text = BT.Lf("rk_purge_days", d), onClick = function() askLevel(d) end }
  end
  UI.Menu(L.rk_purge_q_off, items)
end

-- the controller's Y: everything that isn't on a button
function K.CrewMenu()
  local items = {
    { text = "|cffd8423f" .. L.rk_purge .. "|r", onClick = K.PurgeWizard },
    -- the queue first (Y queues the selected ones too)
    { text = "|cffe3d8c4" .. BT.Lf("rk_queue_sel", #selectedNames()) .. "|r", onClick = queueSelected },
    { text = "|cffe3d8c4" .. BT.Lf("rk_queue_rules", #K.Plan()) .. "|r", onClick = function() BT.Print(BT.Lf("rk_queued", K.QueuePlan())); K.RefreshCrew() end },
    { text = "|cffe3d8c4" .. BT.Lf("rk_see_queue", #K.queue) .. "|r", onClick = function() K.OpenQueue() end },
    { text = L.rk_m_search, onClick = function() crew.search:SetFocus() end },
    { text = BT.Lf("rk_m_rank", F.rank >= 0 and rankLabel(F.rank) or L.rk_all_ranks), keepOpen = false, onClick = function()
        local menu = { { text = L.rk_all_ranks, onClick = function() F.rank = -1; K.RefreshCrew() end } }
        for r = 0, K.NumRanks() - 1 do
          menu[#menu + 1] = { text = (r + 1) .. ". " .. rankLabel(r), onClick = function() F.rank = r; K.RefreshCrew() end }
        end
        UI.Menu(L.rk_f_rank, menu)
      end },
    { text = BT.Lf("rk_m_band", F.band > 0 and bandName(F.band) or L.rk_all_levels), onClick = function()
        local menu = { { text = L.rk_all_levels, onClick = function() F.band = 0; K.RefreshCrew() end } }
        for i = 1, #BANDS do menu[#menu + 1] = { text = bandName(i), onClick = function() F.band = i; K.RefreshCrew() end } end
        UI.Menu(L.rk_f_level, menu)
      end },
    { text = (F.online and "[x] " or "[  ] ") .. L.rk_online, onClick = function() F.online = not F.online; K.RefreshCrew() end },
    { text = (F.change and "[x] " or "[  ] ") .. L.rk_to_change, onClick = function() F.change = not F.change; K.RefreshCrew() end },
    -- DEPARTURES: alts whose main is no longer in Blacktide (a flag, never an action)
    { text = (F.departed and "[x] " or "[  ] ") .. L.rk_departed, onClick = function() F.departed = not F.departed; K.RefreshCrew() end },
    { text = L.rk_m_clear_filters, onClick = function() F.search, F.rank, F.band, F.online, F.change, F.class, F.departed = "", -1, 0, false, false, nil, false
        crew.search:SetText(""); K.RefreshCrew() end },
    { text = L.rk_select_shown, onClick = function() for _, m in ipairs(crewData()) do sel[m.name] = true end; K.RefreshCrew() end },
    { text = L.rk_select_none, onClick = function() sel = {}; K.RefreshCrew() end },
    { text = L.rk_clear_queue, onClick = function()
        if #K.queue == 0 then BT.Print(L.rk_queue_empty) return end   -- (nothing to confirm)
        UI.Menu(L.rk_clear_q, {
          { text = L.yes, onClick = function() K.ClearQueue() end },
          { text = L.no },
        })
      end },
    { text = L.rk_show_log, onClick = K.PrintLog },
  }
  if K.UsesHelper() then items[#items + 1] = { text = L.rk_try_direct, onClick = K.ResetHelper } end
  items[#items + 1] = { text = L.cancel }
  UI.Menu(L.rk_crew_title, items)
end

function K.PrintLog()
  local d = gdb()
  BT.Print("|cffe3d8c4" .. L.rk_log_title .. "|r")
  for i = 1, math.min(15, d and #d.log or 0) do
    local text=d.log[i].text
    local name,from,to,reason=text:match("^(.-): (.-) %-> (.-) (%(.*%))$")
    if name then
      text=name..": "..UI.RankLabel(from).." -> "..UI.RankLabel(to).." "..reason
    else
      text=text:gsub("^(not confirmed: .- is )(.+)$",function(prefix,rank) return prefix..UI.RankLabel(rank) end)
    end
    BT.Print(date("%d/%m %H:%M", d.log[i].t) .. "  " .. text)
  end
end

function K.BuildCrew(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetAllPoints()
  f:Hide()
  crew.frame = f

  crew.search = UI.EditBox(f, 200, 24)
  crew.search:SetPoint("TOPLEFT", 0, 0)
  UI.Placeholder(crew.search, "rk_search", K.CrewMenu)
  crew.search:SetScript("OnTextChanged", function(s) F.search = s:GetText() or ""; K.RefreshCrew() end)
  local filt = UI.Button(f, 220, 24, "rk_filters", function() K.CrewMenu() end)
  filt:SetPadKey("PADRSTICK")                            -- R3 (right stick click)
  filt:SetPoint("LEFT", crew.search, "RIGHT", 6, 0)
  crew.filters = UI.Text(f, BT.Font("GameFontHighlightSmall"))
  crew.filters:SetPoint("LEFT", filt, "RIGHT", 8, 0)
  crew.filters:SetWidth(296)
  crew.filters:SetJustifyH("LEFT")
  crew.filters:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  local heads = { { "col_player", 30 }, { "col_rank", 210 }, { "col_level", 352 }, { "rk_col_last", 392 }, { "rk_col_since", 462 }, { "rk_col_note", 522 } }
  for _, h in ipairs(heads) do
    local fs = UI.Text(f, BT.Font("GameFontNormalSmall"), h[1])
    fs:SetPoint("TOPLEFT", h[2], -32)
    fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  end

  crew.list = UI.VList(f, {
    rows = 12, rowH = 24, width = 730,
    cols = { { x = 30, w = 176 }, { x = 210, w = 138 }, { x = 346, w = 36, justify = "CENTER" }, { x = 392, w = 66 },
             { x = 462, w = 56 }, { x = 522, w = 190 } },
    buildRow = function(r)
      r.box = r:CreateTexture(nil, "ARTWORK")
      r.box:SetSize(14, 14)
      r.box:SetPoint("LEFT", 8, 0)
      r.mark = r:CreateTexture(nil, "OVERLAY")
      UI.CheckMark(r.mark)
      r.mark:SetSize(20, 20)
      r.mark:SetPoint("CENTER", r.box, "CENTER")
    end,
  })
  crew.list.frame:SetPoint("TOPLEFT", 0, -46)
  crew.list.render = function(row, m)
    row.box:SetColorTexture(unpack(UI.colors.field))
    UI.CheckMark(row.mark)
    row.mark:SetShown(sel[m.name] == true)
    local planned = K.Planned(m)
    local gone = BT.Links and BT.Links.Departed(BT.Links.Full(m.full or m.name) or m.name)
    row.cols[1]:SetText(BT.ClassHex(m.class) .. m.name .. "|r" .. (planned and " |cffb89a62*|r" or "") ..
      (BT.HasAddon(m.name) and " |cff6fae8f+|r" or "") .. (gone and " |cffd8423f!|r" or ""))
    row.cols[2]:SetText(((m.rankIndex or 0) + 1) .. ". " .. UI.RankLabel(m.rank,m.rankIndex) .. (m.pending and " |cffe3d8c4...|r" or ""))
    row.cols[3]:SetText(m.level)
    row.cols[4]:SetText(agoText(m))
    row.cols[5]:SetText(sinceText(m))
    row.cols[6]:SetText(m.note ~= "" and m.note or (m.onote ~= "" and ("|cff6f9bd8" .. m.onote .. "|r") or ""))
    row.cols[1]:SetAlpha(m.online and 1 or 0.65)
  end
  local function toggle(m) if m then sel[m.name] = (not sel[m.name]) or nil; K.RefreshCrew() end end
  crew.list.onActivate = toggle
  crew.list.onClick = function(m) toggle(m) end
  crew.list.onAlt2 = function() K.CrewMenu() end
  crew.list.onEnter = memberTip
  crew.list.onLeave = function() GameTooltip:Hide() end

  -- bottom: rank for the selection, queue, apply
  -- (bigger buttons; the controller reaches them going Down past the last
  -- row of the list: Left / Right choose, A presses, Up goes back)
  crew.rankBtn = UI.OfficerAction(UI.Button(f, 154, 40, nil, pickTarget), "remove")
  crew.rankBtn:SetPoint("BOTTOMLEFT", 0, 28)
  crew.queueBtn = UI.OfficerAction(UI.Button(f, 180, 40, nil, queueSelected), "remove")
  crew.queueBtn:SetPoint("LEFT", crew.rankBtn, "RIGHT", 6, 0)
  crew.queueBtn:SetPadKey("PAD4")                        -- Y: queue the selected members
  crew.planBtn = UI.OfficerAction(UI.Button(f, 192, 40, nil, function() BT.Print(BT.Lf("rk_queued", K.QueuePlan())); K.RefreshCrew() end))
  crew.planBtn:SetPoint("LEFT", crew.queueBtn, "RIGHT", 6, 0)
  crew.apply = makeApply(f, 180, 40, "BlacktideRankApply")
  crew.apply:SetPoint("LEFT", crew.planBtn, "RIGHT", 12, 0)
  crew.apply:SetActive(true)
  crew.apply:SetPadKey("PAD3")                           -- X (from anywhere)
  crew.bar = { crew.rankBtn, crew.queueBtn, crew.planBtn, crew.apply }

  for _,button in ipairs(crew.bar) do
    button.label:SetWordWrap(true)
    button.label:SetMaxLines(2)
  end

  crew.status = UI.Text(f, BT.Font("GameFontHighlightSmall"))
  crew.status:SetPoint("BOTTOMLEFT", 0, 6)
  crew.status:SetWidth(610)                               -- (room for Back on the right)
  crew.status:SetJustifyH("LEFT")
  crew.status:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  -- (a click on the "Next: ..." line opens the queue)
  local link = CreateFrame("Button", nil, f)
  link:SetPoint("TOPLEFT", crew.status, "TOPLEFT", 0, 2)
  link:SetPoint("BOTTOMRIGHT", crew.status, "BOTTOMRIGHT", 0, -2)
  link:SetScript("OnClick", function() K.OpenQueue() end)
  link:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:SetText(BT.Lf("rk_see_queue", #K.queue), 1, 0.82, 0)
    GameTooltip:Show()
  end)
  link:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return f
end

-- ============================================================================
--  The queue: who is waiting for a rank change. Remove one, clear them all,
--  or apply the next one from here too.
-- ============================================================================
local qwin, qlist, qApply

local function queueRows()
  local out = {}
  for i, j in ipairs(K.queue) do out[#out + 1] = { i = i, job = j } end
  return out
end

function K.RefreshQueue()
  if not qwin or not qwin:IsShown() then return end
  qlist:SetData(queueRows(), true)
  qApply:SetLabel(BT.Lf("rk_apply_next", #K.queue))
  qwin.empty:SetShown(#K.queue == 0)
end

local function removeJob(it)
  for i, j in ipairs(K.queue) do
    if j == it.job then table.remove(K.queue, i) break end
  end
  changed()
end

local function clearAll()
  if #K.queue == 0 then return end
  UI.Menu(L.rk_clear_q, {
    { text = L.yes, onClick = function() K.ClearQueue() end },
    { text = L.no },
  })
end

local function jobMenu(it)
  if readOnlyCouncil() then return end
  if not it then return end
  UI.Menu(it.job.name, {
    { text = L.rk_remove_job, onClick = function() removeJob(it) end },
    { text = L.rk_clear_queue, onClick = clearAll },
    { text = L.cancel },
  })
end

function K.OpenQueue()
  if not qwin then
    qwin = UI.Window("BlacktideRankQueueFrame", 620, 470, "rk_queue_title", { plaqueW = 280 })
    qwin.hintFn = function() return L.hint_rk_queue end
    local c = qwin.content
    local heads = { { "col_player", 8 }, { "rk_col_change", 200 }, { "rk_col_why", 410 } }
    for _, h in ipairs(heads) do
      local fs = UI.Text(c, BT.Font("GameFontNormalSmall"), h[1])
      fs:SetPoint("TOPLEFT", h[2], 0)
      fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
    end
    qlist = UI.VList(c, {
      rows = 12, rowH = 24, width = 580,
      cols = { { x = 8, w = 188 }, { x = 200, w = 206 }, { x = 410, w = 160 } },
    })
    qlist.frame:SetPoint("TOPLEFT", 0, -16)
    qlist.render = function(row, it)
      local j, m = it.job, BT.roster[it.job.name]
      row.cols[1]:SetText(it.i .. ". " .. (m and BT.ClassHex(m.class) or "") .. j.name .. (m and "|r" or ""))
      local now = m and m.rankIndex
      row.cols[2]:SetText((now and (rankLabel(now) .. "  ->  ") or "") .. rankLabel(j.to))
      row.cols[3]:SetText(j.why or "")
      row.cols[3]:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    end
    qlist.onActivate = jobMenu
    qlist.onClick = function(it) jobMenu(it) end
    qwin.empty = UI.Text(c, BT.Font("GameFontHighlight"), "rk_queue_empty")
    qwin.empty:SetPoint("TOP", 0, -80)
    qwin.empty:SetWidth(540)
    qwin.empty:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    -- apply from here too (the same secure button kind: one step per press)
    qApply = makeApply(c, 200, 30, "BlacktideRankApplyQ")
    qApply:SetPoint("BOTTOMLEFT", 0, 4)
    qApply:SetActive(true)
    qApply:SetPadKey("PAD3")
    local clr = UI.OfficerAction(UI.Button(c, 180, 30, "rk_clear_queue", clearAll))
    clr:SetPoint("BOTTOMLEFT", 210, 4)                    -- (only the visual button is anchored inside this window)
    clr:SetPadKey("PAD4")
    qwin.ctx.secure = { ALT = "BlacktideRankApplyQ" }   -- X: apply the next change
    qwin.ctx.onAction = function(action)
      if action == "BACK" then qwin:Hide() return end
      if action == "ALT2" then clearAll() return end
      qlist:HandleAction(action)
    end
  end
  qwin:Show()
  qwin:Raise()
  K.RefreshQueue()
end

-- controller zones: the list, or the buttons under it
local crewZone, barIdx = "list", 1

local function setZone(z, idx)
  crewZone = z
  if idx then barIdx = math.max(1, math.min(#crew.bar, idx)) end
  for i, b in ipairs(crew.bar) do
    if z == "bar" and i == barIdx then b:LockHighlight() else b:UnlockHighlight() end
  end
  crew.list.showSel = (z == "list")
  crew.list:Refresh()
  if z == "bar" then UI.PadPoint(crew.bar[barIdx]) end
  if K.OnZone then K.OnZone() end                         -- (A on "Apply next" = the secure button)
end

-- what the controller's buttons press directly (secure): X always; A too on "Apply next"
function K.SecureMap()
  local m = { ALT = "BlacktideRankApply" }
  if crewZone == "bar" and barIdx == #crew.bar then m.ACCEPT = "BlacktideRankApply" end
  return m
end
function K.CrewZone() return crewZone end

function K.CrewAction(action)
  local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
  if focus == crew.search and action == "BACK" then crew.search:ClearFocus() return true end
  if crewZone == "bar" then
    if action == "LEFT" then
      if barIdx == 1 then return false end
      setZone("bar", barIdx - 1)
    elseif action == "RIGHT" then setZone("bar", barIdx + 1)
    elseif action == "UP" then setZone("list")
    elseif action == "ACCEPT" then
      local b = crew.bar[barIdx]
      if b == crew.rankBtn then pickTarget()
      elseif b == crew.queueBtn then queueSelected()
      elseif b == crew.planBtn then BT.Print(BT.Lf("rk_queued", K.QueuePlan())); K.RefreshCrew() end
    elseif action == "ALT2" then queueSelected()
    elseif action == "MENU" then K.CrewMenu()
    else return false end
    return true
  end
  -- Y: queue the selected members at the chosen rank; R3: filters and the rest
  if action == "ALT2" then queueSelected() return true end
  if action == "MENU" then K.CrewMenu() return true end
  -- Down past the last row (or an empty list): the buttons
  if action == "DOWN" and crew.list.sel >= #crew.list.data then setZone("bar", barIdx) return true end
  return crew.list:HandleAction(action)
end

function K.ResetCrewZone() if crew.bar then setZone("list") end end

-- open the roster filtered (from Stats)
function K.ShowFiltered(f)
  F.search, F.rank, F.band, F.online, F.change, F.class, F.departed = "", -1, 0, false, false, nil, false
  for k, v in pairs(f or {}) do F[k] = v end
  if crew.search then crew.search:SetText("") end
end

function K.OpenMainRankReview(name)
  if not BT.RealOfficerSelf() or not BT.Links.IsAltGuild(BT.GuildName()) or not K.OpenView then return end
  if not mainRankReview(BT.roster[name]) then return end
  K.ShowFiltered()
  sel, target = { [name] = true }, nil
  K.OpenView("crew", true)
  if crew.list and crew.frame:IsVisible() then
    for i, member in ipairs(crew.list.data) do
      if member.name == name then
        crew.list.sel = i
        crew.list:EnsureVisible()
        crew.list:Refresh()
        break
      end
    end
  end
  return true
end

-- ============================================================================
--  View: Rank rules
-- ============================================================================
local rulesList

local function rulesItems()
  local d = gdb()
  local out = {}
  if not d then return out end
  out[#out + 1] = { kind = "head", text = L.rk_rules_head }
  for i, r in ipairs(d.rules) do out[#out + 1] = { kind = "rule", i = i, r = r } end
  if #d.rules < MAX_RULES then out[#out + 1] = { kind = "new" } end
  out[#out + 1] = { kind = "head", text = L.rk_rules_options }
  out[#out + 1] = { kind = "protected" }
  out[#out + 1] = { kind = "demote" }
  out[#out + 1] = { kind = "remind" }
  out[#out + 1] = { kind = "preview" }
  return out
end

function K.RefreshRules()
  if rulesList and rulesList.frame:IsVisible() then rulesList:SetData(rulesItems(), true) end
end

local function protectedText(d)
  local t = {}
  for r = 0, K.NumRanks() - 1 do if d.protected[r] then t[#t + 1] = rankLabel(r) end end
  return #t > 0 and table.concat(t, ", ") or L.rk_none
end

local function protectedMenu()
  local d = gdb()
  local items = {}
  for r = 0, K.NumRanks() - 1 do
    items[#items + 1] = { text = (r + 1) .. ". " .. rankLabel(r), keepOpen = true,
      isChecked = function() return d.protected[r] end,
      onClick = function() d.protected[r] = (not d.protected[r]) or nil; K.RefreshRules() end }
  end
  items[#items + 1] = { text = L.rk_done }
  UI.Menu(L.rk_protected, items)
end

local function moveRule(i, dir)
  local d = gdb()
  local j = i + dir
  if j < 1 or j > #d.rules then return end
  d.rules[i], d.rules[j] = d.rules[j], d.rules[i]
  K.RefreshRules()
end

local function ruleMenu(i)
  local d = gdb()
  local r = d.rules[i]
  UI.Menu(BT.Lf("rk_rule_n", i), {
    { text = L.rk_edit, onClick = function() K.OpenRuleForm(i) end },
    { text = r.on and L.rk_turn_off or L.rk_turn_on, onClick = function() r.on = not r.on; K.RefreshRules() end },
    { text = L.rk_move_up, onClick = function() moveRule(i, -1) end },
    { text = L.rk_move_down, onClick = function() moveRule(i, 1) end },
    { text = L.rk_delete, onClick = function()
        UI.Menu(BT.Lf("rk_delete_q", i), {
          { text = L.yes, onClick = function()
              for idx, rule in ipairs(gdb().rules) do
                if rule == r then table.remove(gdb().rules, idx); break end
              end
              K.RefreshRules()
            end },
          { text = L.no },
        })
      end },
    { text = L.cancel },
  })
end

function K.BuildRules(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetAllPoints()
  f:Hide()
  local help = UI.Text(f, BT.Font("GameFontHighlightSmall"), "rk_rules_help")
  help:SetPoint("TOPLEFT", 4, 0)
  help:SetWidth(720)
  help:SetJustifyH("LEFT")
  help:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  rulesList = UI.VList(f, { rows = 15, rowH = 26, width = 730, cols = { { x = 10, w = 470 }, { x = 484, w = 230, justify = "RIGHT" } } })
  rulesList.frame:SetPoint("TOPLEFT", 0, -34)
  rulesList.canSelect = function(it) return it.kind ~= "head" end
  rulesList.render = function(row, it)
    local a, b = row.cols[1], row.cols[2]
    local d = gdb()
    if it.kind == "head" then a:SetText("|cffe3d8c4" .. it.text .. "|r"); row.headBg:Show()
    elseif it.kind == "rule" then
      local r = it.r
      a:SetText(it.i .. ".  " .. K.Conditions(r))
      a:SetAlpha(r.on and 1 or 0.45)
      b:SetText((r.on and "" or ("|cff978f9a" .. L.rk_off .. "|r  ")) .. "-> " .. rankLabel(r.rank))
    elseif it.kind == "new" then a:SetText("+  " .. L.rk_new_rule); a:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
    elseif it.kind == "protected" then a:SetText(L.rk_protected); b:SetText(protectedText(d))
    elseif it.kind == "demote" then a:SetText(L.rk_allow_demote); b:SetText(d.allowDemote and L.on or L.off)
    elseif it.kind == "remind" then a:SetText(L.rk_remind_opt); b:SetText(d.remind and L.on or L.off)
    elseif it.kind == "preview" then
      a:SetText(L.rk_preview); a:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
      b:SetText(BT.Lf("rk_members", #K.Plan()))
    end
  end
  local function pick(it)
    if not it then return end
    local d = gdb()
    if BT.CouncilObserver and BT.CouncilObserver() and it.kind ~= "preview" then return end
    if it.kind == "rule" then ruleMenu(it.i)
    elseif it.kind == "new" then K.OpenRuleForm(nil)
    elseif it.kind == "protected" then protectedMenu()
    elseif it.kind == "demote" then d.allowDemote = not d.allowDemote; K.RefreshRules()
    elseif it.kind == "remind" then d.remind = not d.remind; K.RefreshRules()
    elseif it.kind == "preview" then
      K.ShowFiltered({ change = true })
      if K.OpenView then K.OpenView("crew") end
    end
  end
  rulesList.onActivate = pick
  rulesList.onClick = function(it) pick(it) end
  return f
end

function K.RulesAction(action) return rulesList:HandleAction(action) end

-- ---- rule form (own window, every row reachable with the controller) ----
local form, fRows, fSel, fr, fIndex = nil, {}, 1, nil, nil

local function stepIn(list, cur, dir)
  local idx = 1
  for i, v in ipairs(list) do if v == cur then idx = i end end
  idx = (idx - 1 + dir) % #list + 1
  return list[idx]
end

local function formRows()
  local any = L.rk_any
  return {
    { key = "rank", label = "rk_f_target", show = function() if fr.byMain then return L.rk_target_bymain end return fr.rank and rankLabel(fr.rank) or "?" end,
      step = function(d) local n = K.NumRanks(); fr.rank = ((fr.rank or 0) + d) % math.max(1, n) end },
    { key = "min", label = "rk_f_min", show = function() return fr.min or any end,
      step = function(d) local v = (fr.min or 0) + d; fr.min = (v >= 1 and v <= LEVEL_MAX) and v or nil end, fast = 5 },
    { key = "max", label = "rk_f_max", show = function() return fr.max or any end,
      step = function(d) local v = (fr.max or (LEVEL_MAX + 1)) + d; fr.max = (v >= 1 and v <= LEVEL_MAX) and v or nil end, fast = 5 },
    { key = "class", label = "rk_f_class", show = function() return fr.class and className(fr.class) or any end,
      step = function(d) local list = { false }; for _, c in ipairs(CLASSES) do list[#list + 1] = c end
        fr.class = stepIn(list, fr.class or false, d) or nil end },
    { key = "from", label = "rk_f_from", show = function() return fr.fromRank and rankLabel(fr.fromRank) or any end,
      step = function(d) local list = { -1 }; for r = 0, K.NumRanks() - 1 do list[#list + 1] = r end
        local v = stepIn(list, fr.fromRank or -1, d); fr.fromRank = v >= 0 and v or nil end },
    { key = "since", label = "rk_f_since", show = function() return (fr.sinceMin or 0) > 0 and BT.Lf("rk_days", fr.sinceMin) or any end,
      step = function(d) fr.sinceMin = stepIn(SINCE_STEPS, fr.sinceMin or 0, d) end },
    { key = "off", label = "rk_f_off", show = function() return (fr.offDays or 0) > 0 and BT.Lf("rk_days", fr.offDays) or any end,
      step = function(d) fr.offDays = stepIn(OFF_STEPS, fr.offDays or 0, d) end },
    { key = "addon", label = "rk_f_addon", show = function() return fr.addon == true and L.yes or (fr.addon == false and L.no or any) end,
      step = function(d) local list = { "any", "yes", "no" }
        local cur = fr.addon == true and "yes" or (fr.addon == false and "no" or "any")
        local v = stepIn(list, cur, d); fr.addon = (v == "yes") and true or ((v == "no") and false or nil) end },
    { key = "bymain", label = "rk_f_bymain", show = function() return fr.byMain and L.yes or L.no end,
      step = function() fr.byMain = (not fr.byMain) or nil end },
    { key = "note", label = "rk_f_note", edit = "note" },
    { key = "onote", label = "rk_f_onote", edit = "onote" },
    { key = "save", label = nil, save = true },
  }
end

local function updateForm()
  for _, r in ipairs(fRows) do
    if r.btn and r.def.show then r.btn:SetLabel("< " .. r.def.show() .. " >") end
  end
  local n = 0
  for _, m in pairs(BT.roster) do if K.Matches(setmetatable({ on = true }, { __index = fr }), m) then n = n + 1 end end
  form.count:SetText(BT.Lf("rk_form_matches", n) ..
    ((fr.note and fr.note ~= "") and ("  |cffb89a62" .. L.rk_note_warn .. "|r") or ""))   -- (members edit their public note)
end

local function setSel(i)
  fSel = math.max(1, math.min(#fRows, i))
  for j, r in ipairs(fRows) do r.sel:SetShown(j == fSel) end
end

local function saveForm()
  fr.note = BT.SafeName(form.note:GetText(), 30)
  fr.onote = BT.SafeName(form.onote:GetText(), 30)
  if fr.note == "" then fr.note = nil end
  if fr.onote == "" then fr.onote = nil end
  if fr.min and fr.max and fr.min > fr.max then fr.min, fr.max = fr.max, fr.min end
  local d = gdb()
  if fIndex then d.rules[fIndex] = fr else d.rules[#d.rules + 1] = fr end
  form:Hide()
  K.RefreshRules()
end

local function buildForm()
  form = UI.Window("BlacktideRankRuleForm", 560, 500, "rk_form_title", { plaqueW = 260 })
  form.hintFn = function() return L.hint_rk_form end
  local c = form.content
  local y = 0
  for _, def in ipairs(formRows()) do
    local r = CreateFrame("Frame", nil, c)
    r:SetPoint("TOPLEFT", 0, -y)
    r:SetSize(510, 30)
    r.sel = r:CreateTexture(nil, "BACKGROUND")
    r.sel:SetAllPoints()
    r.sel:SetColorTexture(unpack(C.sel))
    r.sel:Hide()
    r.def = def
    if def.label then
      local lb = UI.Text(r, BT.Font("GameFontNormal"), def.label)
      lb:SetPoint("LEFT", 6, 0)
      lb:SetWidth(200)
      lb:SetJustifyH("LEFT")
      lb:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
    end
    if def.edit then
      local e = UI.EditBox(r, 280, 24)
      e:SetPoint("LEFT", 214, 0)
      e:SetMaxLetters(30)
      e:SetScript("OnTextChanged", function(s) fr[def.edit] = s:GetText() ~= "" and s:GetText() or nil; updateForm() end)
      form[def.edit] = e
      r.activate = function() e:SetFocus() end
    elseif def.save then
      local b = UI.OfficerAction(UI.Button(r, 150, 26, "rk_save", saveForm))
      b:SetPoint("LEFT", 214, 0)
      local cancel = UI.Button(r, 100, 26, "cancel", function() form:Hide() end)
      cancel:SetPoint("LEFT", b, "RIGHT", 8, 0)
      r.activate = saveForm
    else
      local b = UI.OfficerAction(UI.Button(r, 280, 24, nil, function(_, btn) def.step(btn == "RightButton" and -1 or 1); updateForm() end))
      b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      b:SetPoint("LEFT", 214, 0)
      b:EnableMouseWheel(true)
      b:SetScript("OnMouseWheel", function(_, dd) def.step(dd > 0 and 1 or -1); updateForm() end)
      r.btn = b
      r.activate = function() def.step(1); updateForm() end
      r.left = function() def.step(-1); updateForm() end
      r.right = function() def.step(1); updateForm() end
    end
    fRows[#fRows + 1] = r
    y = y + 32
  end
  form.count = UI.Text(c, BT.Font("GameFontHighlight"))
  form.count:SetPoint("TOPLEFT", 6, -y - 6)
  form.count:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  form.ctx.onAction = function(action)
    local focused = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if action == "BACK" then
      if focused then focused:ClearFocus() else form:Hide() end
      return
    end
    local r = fRows[fSel]
    if action == "UP" then setSel(fSel - 1)
    elseif action == "DOWN" then setSel(fSel + 1)
    elseif action == "LEFT" then if r.left then r.left() end
    elseif action == "RIGHT" then if r.right then r.right() end
    elseif action == "PREV" and r.def.fast then r.def.step(-r.def.fast); updateForm()
    elseif action == "NEXT" and r.def.fast then r.def.step(r.def.fast); updateForm()
    elseif action == "ACCEPT" then if r.activate then r.activate() end
    elseif action == "ALT" then saveForm() end
  end
end

function K.OpenRuleForm(i)
  if readOnlyCouncil() then return end
  if not form then buildForm() end
  local d = gdb()
  fIndex = i
  local src = i and d.rules[i]
  fr = { on = true }
  if src then for k, v in pairs(src) do fr[k] = v end end
  if fr.rank == nil then fr.rank = math.max((myRank() or 0) + 1, K.NumRanks() - 2) end
  form.note:SetText(fr.note or "")
  form.onote:SetText(fr.onote or "")
  updateForm()
  setSel(1)
  form:Show()
  form:Raise()
end

-- ============================================================================
--  View: Stats
-- ============================================================================
local statsList, onlineOnly = nil, false

local function statsItems()
  local out = {}
  local total, online, lvSum, new7, away14, away30, max, addon = 0, 0, 0, 0, 0, 0, 0, 0
  local byClass, byBand, byRank = {}, {}, {}
  for _, m in pairs(BT.roster) do
    if not onlineOnly or m.online then
      total = total + 1
      if m.online then online = online + 1 end
      lvSum = lvSum + (m.level or 0)
      if (m.level or 0) >= LEVEL_MAX then max = max + 1 end
      local d = BT.MemberDays(m.name)
      if d and d <= 7 then new7 = new7 + 1 end
      local off = (not m.online) and m.offHours and m.offHours / 24 or 0
      if off >= 30 then away30 = away30 + 1 elseif off >= 14 then away14 = away14 + 1 end
      if BT.HasAddon(m.name) then addon = addon + 1 end
      if m.class then byClass[m.class] = (byClass[m.class] or 0) + 1 end
      local b = band(m.level or 0)
      byBand[b] = (byBand[b] or 0) + 1
      if m.rankIndex then byRank[m.rankIndex] = (byRank[m.rankIndex] or 0) + 1 end
    end
  end
  local function head(t) out[#out + 1] = { kind = "head", text = t } end
  local function num(t, v) out[#out + 1] = { kind = "num", text = t, v = v } end
  local function bar(t, v, filter, hex) out[#out + 1] = { kind = "bar", text = t, v = v, of = total, filter = filter, hex = hex } end
  head(L.rk_st_summary)
  num(L.rk_st_total, total)
  num(L.rk_st_online, online)
  num(L.rk_st_avg, total > 0 and string.format("%.1f", lvSum / total) or "-")
  num(BT.Lf("rk_st_max", LEVEL_MAX), max)
  num(L.rk_st_new7, new7)
  num(L.rk_st_away14, away14)
  num(L.rk_st_away30, away30)
  num(L.rk_st_addon, addon .. " / " .. total)
  head(L.rk_st_class)
  local classes = {}
  for c, n in pairs(byClass) do classes[#classes + 1] = { c = c, n = n } end
  table.sort(classes, function(a, b) return a.n > b.n end)
  for _, x in ipairs(classes) do bar(className(x.c), x.n, { class = x.c }, BT.ClassHex(x.c)) end
  head(L.rk_st_level)
  for i = 1, #BANDS do bar(bandName(i), byBand[i] or 0, { band = i }) end
  head(L.rk_st_rank)
  for r = 0, K.NumRanks() - 1 do bar((r + 1) .. ". " .. rankLabel(r), byRank[r] or 0, { rank = r }) end
  return out
end

function K.RefreshStats()
  if statsList and statsList.frame:IsVisible() then
    statsList:SetData(statsItems(), true)
    K.statsToggle:SetLabel((onlineOnly and "[x] " or "[  ] ") .. L.rk_st_online_only)
  end
end

function K.BuildStats(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetAllPoints()
  f:Hide()
  K.statsToggle = UI.Button(f, 200, 24, nil, function() onlineOnly = not onlineOnly; K.RefreshStats() end)
  K.statsToggle:SetPoint("TOPRIGHT", -4, 0)
  K.statsToggle:SetPadKey("PAD3")
  local help = UI.Text(f, BT.Font("GameFontHighlightSmall"), "rk_st_help")
  help:SetPoint("TOPLEFT", 4, -4)
  help:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  statsList = UI.VList(f, {
    rows = 16, rowH = 24, width = 730,
    cols = { { x = 10, w = 240 }, { x = 254, w = 90, justify = "RIGHT" }, { x = 560, w = 60, justify = "RIGHT" } },
    buildRow = function(r)
      r.bar = r:CreateTexture(nil, "ARTWORK")
      r.bar:SetPoint("LEFT", 356, 0)
      r.bar:SetHeight(12)
      r.bar:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    end,
  })
  statsList.frame:SetPoint("TOPLEFT", 0, -30)
  statsList.canSelect = function(it) return it.kind == "bar" end
  statsList.render = function(row, it)
    row.bar:Hide()
    if it.kind == "head" then
      row.cols[1]:SetText("|cffe3d8c4" .. it.text .. "|r")
      row.headBg:Show()
    elseif it.kind == "num" then
      row.cols[1]:SetText(it.text)
      row.cols[2]:SetText(tostring(it.v))
    else
      row.cols[1]:SetText((it.hex or "") .. it.text .. (it.hex and "|r" or ""))
      row.cols[2]:SetText(tostring(it.v))
      local pct = it.of > 0 and it.v / it.of or 0
      row.cols[3]:SetText(string.format("%d%%", math.floor(pct * 100 + 0.5)))
      row.bar:SetWidth(math.max(1, 196 * pct))
      -- (a class line: the bar in that class's color)
      local cc = it.filter and it.filter.class and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[it.filter.class]
      if cc then row.bar:SetVertexColor(cc.r, cc.g, cc.b, 0.85)
      else row.bar:SetVertexColor(C.accent[1], C.accent[2], C.accent[3], 0.85) end
      row.bar:SetShown(pct > 0)
    end
  end
  local function open(it)
    if it and it.filter then
      local fl = {}
      for k, v in pairs(it.filter) do fl[k] = v end
      fl.online = onlineOnly
      K.ShowFiltered(fl)
      if K.OpenView then K.OpenView("crew") end
    end
  end
  statsList.onActivate = open
  statsList.onClick = function(it) open(it) end
  return f
end

function K.StatsAction(action)
  if action == "ALT" then onlineOnly = not onlineOnly; K.RefreshStats() return true end
  return statsList:HandleAction(action)
end

-- hub line texts
function K.CrewSummary()
  return BT.Lf("rk_hub_crew", BT.rosterCount or 0, #K.Plan(), #K.queue)
end
function K.RulesSummary()
  local d = gdb()
  local on = 0
  for _, r in ipairs(d and d.rules or {}) do if r.on then on = on + 1 end end
  return BT.Lf("rk_hub_rules", on)
end

BT.On("GUILD_ROSTER_UPDATE", function()
  K.RefreshCrew()
  K.RefreshRules()
  K.RefreshStats()
end)
K.OnChange(function() K.RefreshCrew(); K.RefreshQueue() end)

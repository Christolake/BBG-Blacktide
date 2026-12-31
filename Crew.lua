local ADDON, BT = ...

-- ============================================================================
--  One crew list for the company (1.3): Blacktide and The Tide Rises in one
--  list, each PLAYER once, their alts folded under the main (Links.lua).
--    * "Online" = online on any character, and which one.
--    * Last seen = the latest of all the player's characters.
--    * Whisper / invite go to whichever character is online.
--
--  My guild comes from the game's roster. The other guild's roster comes
--  from the officers (see Sync below) and is kept on this PC: names, class,
--  level, rank, online and hours since last online - no zones.
--  Each character is ONLINE, OFFLINE (last seen ...) or UNKNOWN: the other
--  guild's roster is older than FRESH, so who is online there can't be told.
-- ============================================================================
local Cr = {}
BT.Crew = Cr
local L = BT.L
local UI = BT.UI
local C = UI.colors
local Sec = BT.Security

local PAYLOAD = 190
local MAX_MEMBERS = 1000

-- ---------------------------------------------------------------------------
--  The company's guilds
-- ---------------------------------------------------------------------------
local function sisterGuilds()
  local mine = BT.GuildName()
  local company = BT.CompanyOf(mine)
  local out = {}
  if not company then return out end
  local myCfg = BT.GuildCfgByName(mine)
  for _, cfg in pairs(BT.Config.guilds) do
    if cfg.company == company and cfg ~= myCfg and BT.IsSisterGuild(cfg.displayName) then
      local name = cfg.displayName
      for k in pairs((BT.db and BT.db.crewRoster) or {}) do
        local c = BT.GuildCfgByName(k)
        if c and c.key == cfg.key then name = k break end
      end
      out[#out + 1] = name
    end
  end
  table.sort(out)
  return out
end
Cr.SisterGuilds = sisterGuilds

-- ---------------------------------------------------------------------------
--  Sync. WHO may provide or ask across the two guilds: officers only, checked
--  by Officers.CompanyOfficerGuild (the signed list) - never a guild a client
--  says it is in. Each officer sends its OWN guild's roster, read from the
--  game, to the other guild's officers (whisper, when they meet: the ledger's
--  hello). Officers then pass it to the members of their own guild (guild
--  channel); members accept it only from an officer on their roster.
--
--  Every roster travels as ONE numbered sync (sync id + the time it was read
--  at the source): parts are buffered by sender and sync id, duplicates are
--  ignored, an incomplete sync never replaces anything, an older read never
--  replaces a newer one, and a complete sync REPLACES the guild's list (who
--  left is gone). Sizes and rates are capped.
--
--    XR  sid t part total entries        (whisper, officer -> officer of the other guild)
--    XB  guild sid t part total entries  (guild channel, officer -> members)
--    XQ  t                               (guild channel, member) "newer than t, please"
--    entries: "name:class:level:rankIndex:rank:online:offHours;..."
-- ---------------------------------------------------------------------------
local MAX_PARTS = 250                  -- (Blacktide has 700+ members: ~150 parts)
local FRESH = 30 * 60                  -- older than this: who is online is UNKNOWN

local function clean(s) return (tostring(s or ""):gsub("[:;%^|%c]", " ")) end

local function packMember(m)
  return clean(m.name) .. ":" .. (m.class or "") .. ":" .. (tonumber(m.level) or 0) .. ":" .. (tonumber(m.rankIndex) or 9)
    .. ":" .. BT.Clip(clean(m.rank), 24) .. ":" .. (m.online and "1" or "0") .. ":" .. math.floor(tonumber(m.offHours) or 0)
end

local function chunk(tokens)
  local chunks, cur = {}, ""
  for _, t in ipairs(tokens) do
    if cur ~= "" and #cur + #t + 1 > PAYLOAD then chunks[#chunks + 1] = cur; cur = "" end
    cur = (cur == "") and t or (cur .. ";" .. t)
  end
  if cur ~= "" or #chunks == 0 then chunks[#chunks + 1] = cur end
  return chunks
end

local function newSid() return tostring(math.random(100000, 999999)) .. tostring(math.floor(GetTime() * 10) % 100000) end

-- the crew roster goes first in the officers' paced queue (Comms.Paced)
local function queue(to, kind, ...) BT.Comms.Paced(to, 1, kind, ...) end

-- the stored roster of a guild of my company
local function bst() return type(BT.Trust)=="table" and BT.Trust.Enabled() end
local function stored(g)
  BT.db.crewRoster = BT.db.crewRoster or {}
  for k, v in pairs(BT.db.crewRoster) do
    if k:lower() == g:lower() then return v, k end
  end
end

-- parse a complete sync (nil when it is not sane)
local function parse(text, guild, t)
  local members, n = {}, 0
  for item in text:gmatch("[^;]+") do
    local name, class, level, rankIndex, rank, online, off = item:match("^([^:]+):([^:]*):(%d+):(%d+):([^:]*):([01]):(%d+)$")
    name = name and BT.Short(Sec.CleanName(name, 40))
    if not name or name == "" then return nil end                -- (one bad line: the whole sync is refused)
    if members[name] then return nil end
    n = n + 1
    if n > MAX_MEMBERS then return nil end
    members[name] = {
      name = name, guild = guild, class = (class or ""):match("^%u+$"), level = math.min(tonumber(level) or 0, 100),
      rankIndex = math.min(tonumber(rankIndex) or 9, 9), rank = Sec.CleanName(rank or "", 24),
      online = online == "1", lastSeen = (online == "1") and t or (t - math.min(tonumber(off) or 0, 100000) * 3600),
    }
  end
  return members, n
end

-- install a complete sync if it is newer than what I have
local function install(guild, t, members, n, by, via)
  local old, key = stored(guild)
  if old and (old.t or 0) >= t then return false end
  local entry={t=t,got=BT.Now(),by=by,via=via,members=members,n=n}
  if bst() then
    local state=BT.Trust.Status()
    if not state.active then return false end
    entry.bstPolicy=state.version;entry.bstDomain=BT.Trust.Domain()
  end
  BT.db.crewRoster[key or guild]=entry
  if type(BT.Mentions)=="table" then BT.Mentions.Invalidate() end
  if Cr.Refresh then Cr.Refresh() end
  if type(BT.Links) == "table" and BT.Links.Refresh then BT.Links.Refresh() end
  if type(BT.Fleet)=="table" and BT.Fleet.ReviewAccess then BT.Fleet.ReviewAccess() end
  return true
end

-- parts of one sync, by sender and sync id
local inbox = {}
local function collect(sender, sid, part, total, payload)
  part, total = tonumber(part), tonumber(total)
  if type(sid) ~= "string" or not sid:match("^%d+$") or #sid > 16 then return nil end
  if not part or not total or total < 1 or total > MAX_PARTS or part < 1 or part > total then return nil end
  if type(payload) ~= "string" or #payload > PAYLOAD + 20 then return nil end
  local k = sender .. "|" .. sid
  local b = inbox[k]
  if not b then
    b = { total = total, parts = {}, n = 0, t = GetTime() }
    inbox[k] = b
    Sec.Cap(inbox, 8, "t")                                       -- (abandoned syncs don't pile up)
  end
  if b.total ~= total or b.parts[part] then return nil end      -- (inconsistent or a duplicate)
  b.parts[part] = payload
  b.last = GetTime()                                             -- (the missing-parts check waits for the last one)
  b.n = b.n + 1
  if b.n < total then return nil end
  inbox[k] = nil
  return table.concat(b.parts, ";", 1, total)
end

local function saneTime(t)
  t = tonumber(t)
  if not t or t > BT.Now() + 300 or t < BT.Now() - 30 * 86400 then return nil end
  return t
end

-- officer -> officer of the other guild: my guild's roster, as the game shows it now
-- (kept 10 minutes, so a receiver missing parts can ask for just those: XM)
local sentSyncs = {}
local function sendOwn(to)
  local tokens = {}
  for _, m in pairs(BT.roster) do tokens[#tokens + 1] = packMember(m) end
  if type(BT.rosterCount) == "number" and (#tokens == 0 or #tokens ~= BT.rosterCount
    or not BT.SameGuild(BT.rosterGuild, BT.GuildName())
    or (GetNumGuildMembers and GetNumGuildMembers() ~= #tokens)) then return end
  table.sort(tokens)
  local sid, t = newSid(), BT.Now()
  local chunks = chunk(tokens)
  sentSyncs[sid] = { to = to:lower(), t = t, chunks = chunks, at = GetTime() }
  Sec.Cap(sentSyncs, 10, "at")
  for i, c in ipairs(chunks) do queue(to, "XR", sid, t, i, #chunks, c) end
end

-- how each officer-to-officer roster sync ended (Handbook shows a failed one)
-- BT.db.crewSyncLog[lower officer] = { t, ok, guild }
local function logSync(who, ok, g)
  BT.db.crewSyncLog = BT.db.crewSyncLog or {}
  BT.db.crewSyncLog[who:lower()] = { t = BT.Now(), ok = ok, guild = g, name = BT.Short(who) }
  Sec.Cap(BT.db.crewSyncLog, 30, "t")
end
function Cr.FailedSyncs()
  local out = {}
  for _, e in pairs((BT.db and BT.db.crewSyncLog) or {}) do
    if not e.ok and BT.Now() - (e.t or 0) < 86400 then out[#out + 1] = e.name end
  end
  table.sort(out)
  return out
end

-- a sync stays incomplete 30 s after its last part: ask for the missing parts
-- (twice at most), then give up until the next meeting - and say so
local checks = {}
local function watch(sender, sid, g)
  local k = sender .. "|" .. sid
  if checks[k] then return end
  checks[k] = { tries = 0 }
  local function check()
    local b = inbox[k]
    if not b then checks[k] = nil return end                       -- (complete, or dropped)
    if b.n >= b.total then checks[k] = nil return end
    -- still arriving (a big roster takes a minute or two at the officers' pace): wait
    if GetTime() - (b.last or 0) < 25 then BT.After(30, check) return end
    local c = checks[k]
    if c.tries >= 2 then
      inbox[k], checks[k] = nil, nil
      logSync(sender, false, g)
      return
    end
    c.tries = c.tries + 1
    local missing = {}
    for i = 1, b.total do if not b.parts[i] and #missing < 40 then missing[#missing + 1] = i end end
    BT.Comms.Paced(BT.WhisperTarget(sender), 1, "XM", sid, table.concat(missing, ","))
    BT.After(30, check)
  end
  BT.After(30, check)
end

-- the ledger's hello met an authorized officer of the other guild (Ledger.lua)
function Cr.OfficerMet(target)
  if not BT.RealOfficerSelf() then return end
  if not Sec.Allow("crew_send", target, 300) then return end
  sendOwn(target)
end

-- officer -> members of my guild: what I have of the other guild
local xbSeen = {}
local function distribute(g, force)
  if not BT.RealOfficerSelf() then return end
  local r, key = stored(g)
  if not r or not r.members then return end
  if bst() then
    local state=BT.Trust.Status()
    if not state.active or r.bstPolicy~=state.version or r.bstDomain~=BT.Trust.Domain() then return end
  end
  if not Sec.Allow("crew_dist", key:lower(), force and 60 or 600) then return end
  local tokens = {}
  for _, m in pairs(r.members) do
    tokens[#tokens + 1] = packMember({ name = m.name, class = m.class, level = m.level, rankIndex = m.rankIndex, rank = m.rank,
      online = m.online, offHours = m.online and 0 or math.max(0, math.floor((r.t - (m.lastSeen or r.t)) / 3600)) })
  end
  table.sort(tokens)
  local sid = newSid()
  local chunks = chunk(tokens)
  xbSeen[key:lower()] = GetTime()
  for i, c in ipairs(chunks) do BT.Comms.Broadcast("XB", key, sid, r.t, i, #chunks, c) end
end

BT.Comms.On("XR", function(sender, dist, gk, sid, t, part, total, payload)
  if dist ~= "WHISPER" or not BT.RealOfficerSelf() then return end
  local g = BT.Officers.CompanyOfficerGuild(sender)               -- the signed list, not a claim
  if not g or not BT.IsSisterGuild(g) then return end
  if not BT.Officers.Expected(sender) then return end            -- (only after a hello)
  if not Sec.Budget("crew_in:" .. sender, 3 * MAX_PARTS, 600) then return end
  t = saneTime(t)
  if not t then return end
  local text = collect(sender, sid, part, total, payload)
  if not text then watch(sender, sid, g) return end
  local members, n = parse(text, g, t)
  if not members then logSync(sender, false, g) return end
  logSync(sender, true, g)
  if install(g, t, members, n, bst() and sender or BT.Short(sender), nil) then
    distribute(g)                                                 -- my guild's members get it
    if Sec.Allow("crew_send", sender, 300) then sendOwn(BT.WhisperTarget(sender)) end   -- (and they get mine)
  end
end)

-- an officer of the other ship missed some parts of my roster: those again
BT.Comms.On("XM", function(sender, dist, gk, sid, list)
  if dist ~= "WHISPER" or not BT.RealOfficerSelf() then return end
  local g = BT.Officers.CompanyOfficerGuild(sender)
  if not g or not BT.IsSisterGuild(g) then return end
  local s = sentSyncs[sid or ""]
  if not s or s.to ~= BT.WhisperTarget(sender):lower() or GetTime() - s.at > 600 then return end
  if not Sec.Budget("crew_xm:" .. sender, 4, 600) then return end
  local n = 0
  for i in (list or ""):gmatch("%d+") do
    i = tonumber(i)
    if s.chunks[i] and n < 40 then
      n = n + 1
      queue(BT.WhisperTarget(sender), "XR", sid, s.t, i, #s.chunks, s.chunks[i])
    end
  end
end)

BT.Comms.On("XB", function(sender, dist, gk, g, sid, t, part, total, payload)
  if dist ~= "GUILD" or not BT.IsOfficerName(sender) then return end   -- an officer on my roster
  if type(g) ~= "string" or not BT.IsSisterGuild(g) then return end
  xbSeen[g:lower()] = GetTime()
  if not Sec.Budget("crew_xb:" .. sender, 3 * MAX_PARTS, 600) then return end
  t = saneTime(t)
  if not t then return end
  local old = stored(g)
  if old and (old.t or 0) >= t then return end                    -- (not newer: don't even collect)
  local text = collect(sender, sid, part, total, payload)
  if not text then return end
  local members, n = parse(text, g, t)
  if members then install(g, t, members, n, old and old.by or nil, bst() and sender or BT.Short(sender)) end
end)

-- a member asks (login, opening the list); one officer answers if it has newer
BT.Comms.On("XQ", function(sender, dist, gk, since)
  if dist ~= "GUILD" or not BT.RealOfficerSelf() or not BT.roster[sender] then return end
  since = tonumber(since) or 0
  local asked = GetTime()
  BT.After(2 + math.random() * 8, function()
    for _, g in ipairs(sisterGuilds()) do
      local r = stored(g)
      if r and (r.t or 0) > since and (xbSeen[g:lower()] or 0) < asked then distribute(g, true) end
    end
  end)
end)

function Cr.Ask(force)
  if not BT.db or not BT.HasSisterGuild() or not BT.InGuild() then return end
  if not Sec.Allow(force and "crew_ask_now" or "crew_ask", "me", force and 15 or 120) then return end
  local since
  for _, g in ipairs(sisterGuilds()) do
    local r = stored(g)
    local t = r and r.t or 0
    since = since and math.min(since, t) or t
  end
  BT.Comms.Broadcast("XQ", since or 0)
end

-- how fresh a guild's stored roster is (nil: never received)
function Cr.SyncedAt(g)
  local r = stored(g)
  return r and r.t, r and r.by, r and r.via
end
Cr.FRESH = FRESH

function Cr.ChatRoster(g)
  local r = BT.db and stored(g)
  if not r or not r.t or not BT.Fleet or not BT.Fleet.SisterMembers then return end
  local age = BT.Now() - r.t
  if age > FRESH then return nil,nil,"stale" end
  if age < -300 or BT.Fleet.SisterMembers(g) ~= r.members then return nil,nil,"unverified" end
  return r.members, r.n
end

-- Presentation only. Quoted names never establish membership or identity.
function Cr.ChatClass(guild,name)
  if not BT.db or not BT.IsSisterGuild(guild) then return end
  local roster=stored(guild)
  local m=roster and roster.members and roster.members[BT.Short(name)]
  return m and m.class
end

-- ---------------------------------------------------------------------------
--  The list: characters of both guilds, grouped into players
-- ---------------------------------------------------------------------------
local function myChars()
  local out = {}
  local g, now = BT.GuildName(), BT.Now()
  for short, m in pairs(BT.roster) do
    out[#out + 1] = { name = short, full = BT.Links.Full(m.full or short) or short, guild = g, class = m.class, level = m.level,
                      rankIndex = m.rankIndex, rank = m.rank, online = m.online,
                      lastSeen = m.online and now or (now - (tonumber(m.offHours) or 0) * 3600) }
  end
  return out
end

local function sisterChars()
  local out = {}
  for _, g in ipairs(sisterGuilds()) do
    local r = stored(g)
    local fresh = r and (BT.Now() - (r.t or 0)) <= FRESH
    local seen = {}
    for short, m in pairs((r and r.members) or {}) do
      local full = BT.Links.Full(short) or short
      seen[full:lower()] = true
      out[#out + 1] = { name = short, full = full, guild = g, class = m.class, level = m.level,
                        rankIndex = m.rankIndex, rank = m.rank, online = fresh and m.online or false,
                        unknown = not fresh, rosterT = r.t, lastSeen = m.lastSeen }
    end
    -- my OWN characters in that guild (this account's saved data: no sync
    -- needed, and they are offline - I am playing this one)
    for _, c in ipairs(BT.Links.MyChars()) do
      local full = BT.Links.Full(c.name) or c.name
      if BT.SameGuild(c.guild, g) and not seen[full:lower()] then
        out[#out + 1] = { name = BT.Short(full), full = full, guild = g, class = c.class, level = c.level,
                          rankIndex = c.rankIndex, rank = c.rank, online = false, lastSeen = c.t, mine = true }
      end
    end
  end
  return out
end

-- players: { key, main = char row, chars = { rows, main first }, online = { rows }, lastSeen, guilds }
function Cr.Players()
  local chars = myChars()
  for _, c in ipairs(sisterChars()) do chars[#chars + 1] = c end
  local byFull, players, order = {}, {}, {}
  for _, c in ipairs(chars) do byFull[c.full:lower()] = c end
  for _, c in ipairs(chars) do
    local p = BT.Links.Player(c.full)
    local k = (p and (p.main or p.members[1]) or c.full):lower()
    local pl = players[k]
    if not pl then
      pl = { key = k, chars = {}, online = {}, unknown = false, lastSeen = 0, link = p }
      players[k] = pl
      order[#order + 1] = pl
    end
    pl.chars[#pl.chars + 1] = c
    if c.online then pl.online[#pl.online + 1] = c end
    if c.unknown then pl.unknown = true; pl.rosterT = math.max(pl.rosterT or 0, c.rosterT or 0) end
    if (c.lastSeen or 0) > pl.lastSeen then pl.lastSeen = c.lastSeen end
  end
  for _, pl in ipairs(order) do
    local mainFull = pl.link and pl.link.main
    table.sort(pl.chars, function(a, b)
      local am, bm = mainFull and a.full == mainFull, mainFull and b.full == mainFull
      if am ~= bm then return am end
      return a.name:lower() < b.name:lower()
    end)
    pl.main = pl.chars[1]
    -- the state: ONLINE on any character; else UNKNOWN when some character
    -- comes from a roster too old to tell; else OFFLINE
    pl.state = (#pl.online > 0) and "online" or (pl.unknown and "unknown" or "offline")
    pl.isMainKnown = mainFull ~= nil and pl.main.full == mainFull
  end
  return order
end

-- ---------------------------------------------------------------------------
--  Window
-- ---------------------------------------------------------------------------
local win, list, search, onlineBtn, guildBtn, status
local onlyOnline, guildFilter = false, 0                       -- 0 = both guilds
local expanded = {}

local function guildChoices()
  local out = { BT.GuildName() }
  for _, g in ipairs(sisterGuilds()) do out[#out + 1] = g end
  return out
end

local function ago(t)
  if not t or t <= 0 then return "?" end
  local h = (BT.Now() - t) / 3600
  if h < 1 then return L.crew_recently end
  if h < 48 then return BT.Lf("crew_hours_ago", math.floor(h)) end
  return BT.Lf("crew_days_ago", math.floor(h / 24))
end

local function rows()
  local q = (search and search:GetText() or ""):lower()
  local gsel = guildFilter > 0 and guildChoices()[guildFilter] or nil
  local players = Cr.Players()
  -- online first, then my ship, then the other ships (by name), then rank, then name
  local mine = BT.GuildName()
  table.sort(players, function(a, b)
    if (#a.online > 0) ~= (#b.online > 0) then return #a.online > 0 end
    local ag, bg = a.main.guild or "", b.main.guild or ""
    if ag ~= bg then
      if BT.SameGuild(ag, mine) then return true end
      if BT.SameGuild(bg, mine) then return false end
      return ag:lower() < bg:lower()
    end
    if (a.main.rankIndex or 9) ~= (b.main.rankIndex or 9) then return (a.main.rankIndex or 9) < (b.main.rankIndex or 9) end
    return a.main.name:lower() < b.main.name:lower()
  end)
  local out = {}
  for _, pl in ipairs(players) do
    local hit = q == ""
    local inGuild = gsel == nil
    for _, c in ipairs(pl.chars) do
      if q ~= "" and c.name:lower():find(q, 1, true) then hit = true end
      if gsel and BT.SameGuild(c.guild, gsel) then inGuild = true end
    end
    if hit and inGuild and (not onlyOnline or #pl.online > 0) then
      out[#out + 1] = { kind = "player", pl = pl }
      if expanded[pl.key] and #pl.chars > 1 then
        for i = 2, #pl.chars do out[#out + 1] = { kind = "alt", pl = pl, c = pl.chars[i] } end
      end
    end
  end
  return out, players
end

local function charLine(c)
  return BT.ClassHex(c.class) .. c.name .. "|r"
end

-- the rank name; a character written down before 1.3.0-beta1 kept only its number
local function rankText(c)
  if c.rank and c.rank ~= "" then return UI.RankLabel(c.rank,c.rankIndex,c.guild) end
  return c.rankIndex and BT.Lf("crew_rank_n", c.rankIndex) or ""
end

local function guildTag(g)
  return "|cff" .. BT.Network.AllyColor(g or "") .. (g or "?") .. "|r"
end

-- one status text for a character or a player
local function stateText(state, lastSeen, rosterT, onlineName, more)
  if state == "online" then
    return "|cff6fae8f" .. (onlineName and BT.Lf("crew_online_as", onlineName) or L.crew_online) .. (more and more > 0 and (" +" .. more) or "") .. "|r"
  elseif state == "unknown" then
    return "|cffb89a62" .. BT.Lf("crew_unknown", ago(rosterT)) .. "|r"
  end
  return "|cff978f9a" .. BT.Lf("crew_last_seen", ago(lastSeen)) .. "|r"
end
local function charState(c) return c.online and "online" or (c.unknown and "unknown" or "offline") end

-- who to reach: the online character (the main when it is online), else the main
local function reach(pl)
  for _, c in ipairs(pl.online) do if c == pl.main then return c end end
  return pl.online[1] or pl.main
end

local function whisper(c)
  local target = (c.guild == BT.GuildName()) and BT.WhisperTarget(c.name) or c.name
  if ChatFrame_SendTell then ChatFrame_SendTell(target) elseif ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. target .. " ") end
end
local function invite(c)
  if not c.online then BT.Print(BT.Lf("crew_not_online", c.name)) return end
  if C_PartyInfo and C_PartyInfo.InviteUnit then C_PartyInfo.InviteUnit(c.name) elseif InviteUnit then InviteUnit(c.name) end
end

-- the menu: on a player row, every character that is online (a player may have
-- several online - two accounts, a linked friend): whisper / invite each; on
-- an alt row, that character
-- officers: who invited a character of my guild (GuildLog.lua; nothing when
-- that is off, or for anybody else)
local function invitedLine(c)
  if not (BT.GuildLog and BT.GuildLog.InvitedLine and BT.SameGuild(c.guild, BT.GuildName())) then return nil end
  return BT.GuildLog.InvitedLine(c.name)
end

local function menu(it)
  local pl = it.pl
  local items = {}
  local targets = it.c and { it.c } or ((#pl.online > 0) and pl.online or { pl.main })
  for _, c in ipairs(targets) do
    items[#items + 1] = { text = BT.Lf("crew_whisper_as", c.name), onClick = function() whisper(c) end }
    if c.online then items[#items + 1] = { text = BT.Lf("crew_invite_as", c.name), onClick = function() invite(c) end } end
  end
  if #pl.chars > 1 then
    items[#items + 1] = { text = expanded[pl.key] and L.crew_fold or L.crew_unfold, onClick = function() expanded[pl.key] = not expanded[pl.key]; Cr.Refresh() end }
  end
  for _, c in ipairs(it.c and { it.c } or pl.chars) do       -- (in the menu too: a controller has no tooltip)
    local line = invitedLine(c)
    if line then items[#items + 1] = { text = "|cff978f9a" .. line .. "|r" } end
  end
  items[#items + 1] = { text = L.cancel }
  UI.Menu(pl.main.name, items)
end

function Cr.Refresh()
  if not win or not win:IsShown() then return end
  local data, players = rows()
  list:SetData(data, true)
  onlineBtn:SetLabel(onlyOnline and L.crew_show_online or L.crew_show_all)
  local gl = guildFilter > 0 and guildChoices()[guildFilter] or L.crew_both_guilds
  guildBtn:SetLabel(BT.Lf("crew_guild_btn", gl or "?"))
  local online, nchars = 0, 0
  for _, pl in ipairs(players) do if #pl.online > 0 then online = online + 1 end; nchars = nchars + #pl.chars end
  local parts = { BT.Lf("crew_summary", #players, online, nchars) }
  -- when each guild's list was last synced (mine: the game, live)
  for _, g in ipairs(sisterGuilds()) do
    local r = stored(g)
    parts[#parts + 1] = r and BT.Lf("crew_sister_from", g, ago(r.t)) .. ((BT.Now() - (r.t or 0)) > FRESH and (" |cffb89a62" .. L.crew_stale .. "|r") or "")
      or BT.Lf("crew_sister_none", g)
  end
  status:SetText(table.concat(parts, "   |   "))
  win.empty:SetShown(#data == 0)
end

function Cr.Open()
  if not BT.db or not BT.InGuild() then return end
  if not win then
    win = UI.Window("BlacktideCrewFrame", 840, 580, "crew_title", { plaqueW = 320 })
    win.hintFn = function() return L.hint_crew end
    local c = win.content
    search = UI.EditBox(c, 200, 24)
    search:SetPoint("TOPLEFT", 0, 0)
    UI.Placeholder(search, "search_players_ph", function()
      local items={
        {text=onlyOnline and L.crew_show_all or L.crew_show_online,onClick=function() onlyOnline=not onlyOnline;Cr.Refresh() end},
        {text=L.crew_both_guilds,onClick=function() guildFilter=0;Cr.Refresh() end},
      }
      for i,g in ipairs(guildChoices()) do
        items[#items+1]={text=g,onClick=function() guildFilter=i;Cr.Refresh() end}
      end
      return items
    end)
    search:SetScript("OnTextChanged", function() Cr.Refresh() end)
    onlineBtn = UI.Button(c, 190, 24, nil, function() onlyOnline = not onlyOnline; Cr.Refresh() end)
    onlineBtn:SetPoint("LEFT", search, "RIGHT", 8, 0)
    onlineBtn:SetPadKey("PAD4")
    guildBtn = UI.Button(c, 220, 24, nil, function(_, btn)
      local n = #guildChoices() + 1
      guildFilter = (guildFilter + ((btn == "RightButton") and -1 or 1)) % n
      Cr.Refresh()
    end)
    guildBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    guildBtn:SetPoint("LEFT", onlineBtn, "RIGHT", 8, 0)
    local refresh = UI.Button(c, 120, 24, "refresh_btn", function() Cr.Ask(true); BT.RequestRoster(true) end)
    refresh:SetPoint("TOPRIGHT", 0, 0)

    local heads = { { "crew_col_player", 30 }, { "crew_col_guild", 250 }, { "crew_col_rank", 420 }, { "crew_col_level", 560 }, { "crew_col_status", 610 } }
    for _, h in ipairs(heads) do
      local fs = UI.Text(c, BT.Font("GameFontNormalSmall"), h[1])
      fs:SetPoint("TOPLEFT", h[2], -34)
      fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
    end
    list = UI.VList(c, {
      rows = 16, rowH = 26, width = 800,
      cols = { { x = 8, w = 20 }, { x = 30, w = 216 }, { x = 250, w = 166 }, { x = 420, w = 136 }, { x = 560, w = 44, justify = "CENTER" }, { x = 610, w = 186 } },
    })
    list.frame:SetPoint("TOPLEFT", 0, -50)
    list.render = function(row, it)
      local pl = it.pl
      if it.kind == "player" then
        local m = pl.main
        row.cols[1]:SetText(#pl.chars > 1 and (expanded[pl.key] and "|cffe3d8c4-|r" or "|cffe3d8c4+|r") or "")
        local extra = #pl.chars > 1 and (" |cff978f9a(" .. #pl.chars .. ")|r") or ""
        row.cols[2]:SetText(charLine(m) .. extra)
        row.cols[3]:SetText(guildTag(m.guild))
        row.cols[4]:SetText(rankText(m))
        row.cols[5]:SetText(m.level and tostring(m.level) or "")
        local on = reach(pl)
        row.cols[6]:SetText(stateText(pl.state, pl.lastSeen, pl.rosterT, (pl.state == "online" and on ~= m) and on.name or nil, #pl.online - 1))
      else
        local a = it.c
        row.cols[1]:SetText("")
        row.cols[2]:SetText("    |cff978f9a" .. L.crew_alt .. "|r " .. charLine(a))
        row.cols[3]:SetText(guildTag(a.guild))
        row.cols[4]:SetText(rankText(a))
        row.cols[5]:SetText(a.level and tostring(a.level) or "")
        row.cols[6]:SetText(stateText(charState(a), a.lastSeen, a.rosterT))
      end
    end
    list.onEnter = function(row, it)
      local pl = it.pl
      GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
      GameTooltip:ClearLines()                               -- (no title: the first line is the main itself)
      for _, ch in ipairs(pl.chars) do
        GameTooltip:AddDoubleLine(charLine(ch) .. "  " .. guildTag(ch.guild), stateText(charState(ch), ch.lastSeen, ch.rosterT), 1, 1, 1, 0.7, 0.7, 0.7)
      end
      for _, ch in ipairs(pl.chars) do
        local line = invitedLine(ch)
        if line then GameTooltip:AddLine(line, 0.7, 0.7, 0.7, true) end
      end
      if pl.link and not pl.link.direct then GameTooltip:AddLine(BT.Lf("links_tip_via", table.concat(pl.link.via, ", ")), 0.6, 0.6, 0.6, true) end
      if #pl.chars > 1 and not pl.isMainKnown then GameTooltip:AddLine(L.links_tip_nomain, 1, 0.6, 0.2, true) end
      GameTooltip:Show()
    end
    list.onLeave = function() GameTooltip:Hide() end
    list.onActivate = function(it)
      if it.kind == "player" and #it.pl.chars > 1 then
        expanded[it.pl.key] = not expanded[it.pl.key]
        Cr.Refresh()
      else
        menu(it)
      end
    end
    list.onClick = function(it, idx, button)               -- (mouse: left = like A, right = the menu)
      if button == "RightButton" then menu(it) else list.onActivate(it) end
    end
    win.empty = UI.Text(c, BT.Font("GameFontDisable"), "crew_empty")
    win.empty:SetPoint("TOP", 0, -160)
    win.empty:SetWidth(600)
    status = UI.Text(c, BT.Font("GameFontHighlightSmall"))
    status:SetPoint("BOTTOMLEFT", 0, 4)
    status:SetWidth(800)
    status:SetJustifyH("LEFT")
    status:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    win.ctx.onAction = function(action)
      local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
      if action == "BACK" then if f then f:ClearFocus() else win:Hide() end return end
      if action == "ALT2" then onlyOnline = not onlyOnline; Cr.Refresh() return end
      if action == "LEFT" or action == "RIGHT" then
        local n = #guildChoices() + 1
        guildFilter = (guildFilter + (action == "RIGHT" and 1 or -1)) % n
        Cr.Refresh()
        return
      end
      local it = list.data[list.sel]
      if action == "ALT" and it then                       -- X: whisper (several online: choose)
        if not it.c and #it.pl.online > 1 then menu(it) else whisper(it.c or reach(it.pl)) end
        return
      end
      if action == "MENU" and it then menu(it) return end
      list:HandleAction(action)
    end
  end
  win:Show()
  win:Raise()
  BT.RequestRoster(true)
  Cr.Ask()
  Cr.Refresh()
end

BT.Links.OnChange(function() if Cr.Refresh then Cr.Refresh() end end)
BT.On("GUILD_ROSTER_UPDATE", function() if win and win:IsShown() then BT.After(0.5, Cr.Refresh) end end)
BT.On("PLAYER_LOGIN", function() BT.After(50, function() if BT.db and BT.HasSisterGuild() then Cr.Ask() end end) end)

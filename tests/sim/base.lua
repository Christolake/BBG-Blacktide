-- ============================================================================
--  Simulation harness: several clients of the addon talking to each other
--  (guild, Community, Fleet channel, whispers, the paced queue), with a fake
--  clock and timers. Loaded by tests/run.lua before every scenario, twice:
--  with realm names (SIM_REALM = true) and without (WoW Forever has none).
--  RS is the realm suffix the scenarios add to full names ("-Realm" or "").
-- ============================================================================
unpack = unpack or table.unpack
table.pack = table.pack or function(...) return { n = select("#", ...), ... } end
F = dofile("tests/fixtures.lua")
NOW = F.now
clock = 1000
timers = {}
GetTime = function() return clock end
RS = SIM_REALM and "-Realm" or ""
GetNormalizedRealmName = function() if SIM_REALM then return "Realm" end end
GetRealmName = function() return SIM_REALM and "Realm" or "" end
C_Timer = {
  After = function(s, fn) timers[#timers + 1] = { at = clock + s, fn = fn } end,
  NewTicker = function(s, fn)
    local t = { every = s, at = clock + s, fn = fn, ticker = true }
    t.Cancel = function() t.dead = true end
    timers[#timers + 1] = t
    return t
  end,
}
CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end
GetItemInfo = function(id) return "Item" .. id, "|cffffffff|Hitem:" .. id .. "|h[Item" .. id .. "]|h|r" end
math.randomseed(1)
FLEET_OFF, ARMADA_OFF, AUTH = nil, nil, nil

function run(seconds)
  local stop = clock + seconds
  while true do
    local best
    for i, t in ipairs(timers) do if not t.dead and t.at <= stop and (not best or t.at < timers[best].at) then best = i end end
    if not best then break end
    local t = timers[best]
    clock = t.at
    if t.ticker then t.at = clock + t.every else table.remove(timers, best) end
    t.fn()
  end
  clock = stop
end

clients, byName = {}, {}
WMETER, WMAX, PACEDQ, SEQ = {}, 0, {}, 0
maxLen = 0
-- what each way in may carry: read from the real Comms.lua, so a kind the
-- addon would drop on arrival is dropped here too
local function kindsOf(src, list)
  local body = src:match("local " .. list .. " = (%b{})")
  assert(body, "Comms.lua: " .. list .. " not found")
  local out = {}
  for line in body:gmatch("[^\n]+") do
    for k in line:gsub("%-%-.*$", ""):gmatch("([%w_]+)%s*=%s*true") do out[k] = true end
  end
  return out
end
do
  local fh = assert(io.open("Comms.lua", "r"))
  local src = fh:read("*a")
  fh:close()
  KINDS = { WHISPER = kindsOf(src, "WHISPER_KINDS"), community = kindsOf(src, "COMMUNITY_KINDS"), fleet = kindsOf(src, "FLEET_KINDS") }
end
DROPPED = {}

function deliver(to, kind, dist, sender, fields, chan)
  local c = byName[to]
  if not c then return end
  local way = dist == "WHISPER" and "WHISPER" or (dist == "CHANNEL" and (chan and chan.ch or "community")) or nil
  if way and not KINDS[way][kind] then DROPPED[kind .. "@" .. way] = true return end
  local fn = c.handlers[kind]
  if not fn then return end
  local BTc = c.BT
  BTc.Comms.fromGuild, BTc.Comms.fromOwn, BTc.Comms.fromChannel, BTc.Comms.fromVerified = chan and chan.guild, chan and chan.own, chan and (chan.ch or "community"), true
  if chan and chan.ch == "fleet" then
    -- the real check: who is this, by MY data (Fleet.Vouch)
    local g, verified = BTc.Fleet.Vouch(sender, chan.guild)
    if not g then BTc.Comms.fromGuild = nil; return end
    BTc.Comms.fromGuild, BTc.Comms.fromOwn, BTc.Comms.fromVerified = g, BTc.SameGuild(g, BTc.GuildName()), verified
  end
  -- the wire: every field a string
  local s = {}
  for i = 1, fields.n do s[i] = tostring(fields[i] == nil and "" or fields[i]) end
  local msg = kind .. "^x^" .. table.concat(s, "^")
  if #msg > maxLen then maxLen = #msg end
  local ok, err = pcall(fn, sender, dist, "x", unpack(s, 1, fields.n))
  if not ok then print("ERR handler " .. kind, err) end
  BTc.Comms.fromGuild, BTc.Comms.fromOwn, BTc.Comms.fromChannel = nil, true, nil
end

function makeClient(me, guild, roster, rankMine)
  local handlers, events = {}, {}
  local noop = function() end
  local BTc
  BTc = setmetatable({
    db = {}, roster = roster, me = me,
    Config = { guilds = {
      blacktide = { key = "blacktide", displayName = "Blacktide", nameMatch = { "blacktide" }, company = "blacktide", officerMaxRank = 3 },
      tiderises = { key = "tiderises", displayName = "The Tide Rises", nameMatch = { "the tide rises" }, company = "blacktide", officerMaxRank = 2, altGuild = true } },
      authority = { guild = "Blacktide", e = "010001", keys = { { name = "Test", role="gm", n= F.n } } } },
    L = setmetatable({}, { __index = function(_, k) return k end }),
    Lf = function(k, ...) return k end,
    Now = function() return math.floor(NOW + clock) end,          -- (whole seconds, as the game's time())
    Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
    Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
    Short = function(n) return (tostring(n):gsub("%-[^%-]*$", "")) end,
    GuildName = function() return guild end,
    InGuild = function() return true end,
    SameGuild = function(a, b) return type(a) == "string" and type(b) == "string" and a:lower() == b:lower() end,
    CompanyOf = function(g) local c = BTc.GuildCfgByName(g); return c and c.company end,
    HasSisterGuild = function() return BTc.CompanyOf(guild) ~= nil end,
    IsSisterGuild = function(g) return g ~= nil and not BTc.SameGuild(g,guild) and BTc.CompanyOf(g) ~= nil and BTc.CompanyOf(g) == BTc.CompanyOf(guild) end,
    GuildCfgByName = function(g) for _, c in pairs(BTc.Config.guilds) do if g and g:lower() == c.nameMatch[1] then return c end end end,
    ChannelAccess = function() return true end,
    RealOfficerSelf = function() local cap=BTc.CompanyOfficerMaxRank(BTc.GuildCfgByName(guild)); return cap ~= nil and rankMine <= cap end,
    IsOfficerSelf = function() return BTc.RealOfficerSelf() end,
    IsOfficerName = function(n) local r,cap=roster[n],BTc.CompanyOfficerMaxRank(BTc.GuildCfgByName(guild)); return r ~= nil and cap ~= nil and r.rankIndex <= cap end,
    WhisperTarget = function(n) return (tostring(n):gsub("%-Realm$", "")) end,   -- (my own realm is left out, as in the game)
    HasAddon = function() return true end, IsMe = function(n) return n == me end,
    Print = noop, Err = function(w, e) print("ERR", me, w, e) end, On = function(event, fn)
      events[event] = events[event] or {}; table.insert(events[event], fn)
    end,
    After = function(s, fn) C_Timer.After(s, fn) end,
    Bounty = { Money = function(c) return tostring(c) end, Ago = function() return "1h" end },
    UI = setmetatable({ colors = {} }, { __index = function() return noop end }),
  }, { __index = function() return noop end })
  BTc.Comms = {
    On = function(k, fn) handlers[k] = fn end,
    VersionAtLeast = function() return true end,
    Lobby = noop, LobbyId = function() return 1 end,
    PrivateChannelReply = function(to,guard,...)
      if guard() then
        local bst=type(BTc.Trust)=="table" and BTc.Trust.Enabled()
        BTc.Comms.Whisper(to,bst and "FC3" or "FM3",...)
      end
    end,
    Whisper = function(to, kind, ...)
      -- (meter: whispers from me to "to" in the current minute)
      local mk = me .. ">" .. to .. ">" .. math.floor(clock / 60)
      WMETER[mk] = (WMETER[mk] or 0) + 1
      if WMETER[mk] > WMAX then WMAX = WMETER[mk] end
      deliver(to, kind, "WHISPER", me, table.pack(...))
    end,
    Paced = function(to, prio, kind, ...)
      local q = PACEDQ[me] or {}
      PACEDQ[me] = q
      SEQ = SEQ + 1
      q[#q + 1] = { to = to, prio = prio or 3, seq = SEQ, kind = kind, args = table.pack(...) }
      if not q.ticker then
        q.ticker = C_Timer.NewTicker(0.4, function()
          local best
          for i, m in ipairs(q) do
            if not best or m.prio < q[best].prio or (m.prio == q[best].prio and m.seq < q[best].seq) then best = i end
          end
          if best then
            local m = table.remove(q, best)
            BTc.Comms.Whisper(m.to, m.kind, unpack(m.args, 1, m.args.n))
          end
          if #q == 0 then q.ticker:Cancel(); q.ticker = nil end
        end)
      end
      return true
    end,
    PacedTo = function(to, kind, first)
      local n = 0
      for _, m in ipairs(PACEDQ[me] or {}) do
        if m.to == to and m.kind == kind and (first == nil or tostring(m.args[1]) == tostring(first)) then n = n + 1 end
      end
      return n
    end,
    Broadcast = function(kind, ...)
      local f = table.pack(...)
      for _, c in ipairs(clients) do if c ~= BTc.client and c.guild == guild then deliver(c.me, kind, "GUILD", me, f) end end
    end,
    Community = function(kind, ...)
      if ARMADA_OFF then return false end                 -- (a guild that does not hold the Armada channel)
      local f = table.pack(...)
      for _, c in ipairs(clients) do if c ~= BTc.client then deliver(c.me, kind, "CHANNEL", me, f, { guild = guild, own = c.guild == guild }) end end
    end,
    Fleet = function(kind, ...)
      if FLEET_OFF then return false end
      local f = table.pack(...)
      -- (a channel reaches those who are on it: two clients that hold different Fleet channels don't hear each other)
      local mine = BTc.db.fleetChan and BTc.db.fleetChan.name
      local function on(c) local theirs = c.BT.db.fleetChan and c.BT.db.fleetChan.name; return not mine or not theirs or mine == theirs end
      for _, c in ipairs(clients) do if c ~= BTc.client and on(c) then deliver(c.me, kind, "CHANNEL", me, f, { guild = guild, own = c.guild == guild, ch = "fleet" }) end end
      return true
    end,
  }
  local productionConfig = {}
  assert(loadfile("Config.lua"))("Blacktide", productionConfig)
  BTc.CompanyOfficerMaxRank = productionConfig.CompanyOfficerMaxRank
  local function load(file) assert(loadfile(file))("Blacktide", BTc) end
  load("Security.lua"); load("Officers.lua"); load("Company.lua"); load("Bank.lua"); load("Ledger.lua"); load("Links.lua"); load("Crew.lua"); load("Handbook.lua")
  BTc.Network = { Authenticate = function(sender, g) return AUTH[sender] == g end, AllyColor = function() return "ffffff" end, ChannelName = function() return nil end,
    RandomString = function(n) SEQ = SEQ + 1; return ("R" .. SEQ .. string.rep("x", n)):sub(1, n) end }
  BTc.db.versions = { Tia = "1.3.0-beta1", Ali = "1.3.0-beta1", Alice = "1.3.0-beta1", Bob = "1.3.0-beta1" }
  local c = { me = me, guild = guild, BT = BTc, handlers = handlers, events = events }
  BTc.client = c
  clients[#clients + 1] = c
  byName[me] = c
  -- the signed officers list (Blacktide: Alice, Bob; The Tide Rises: Tia)
  local d = SIM_REALM and F.officers.v2 or F.officers.plain
  local all = d.text .. "|" .. d.sig
  local chunks = {}
  for i = 1, #all, 170 do chunks[#chunks + 1] = all:sub(i, i + 169) end
  for i, ch in ipairs(chunks) do handlers.OD("Carol", "GUILD", "x", i, #chunks, d.version, ch) end
  return c
end



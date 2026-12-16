local ADDON, BT = ...
local G = {}
BT.RaidLedger = G

-- Dad KP kept by the guild's officers (Config.raidPointsAuthority = "officers").
-- No key and no signature: an officer or Iron Lord makes a change from the
-- addon and every client checks, against the guild roster the server keeps,
-- that the sender holds that rank before applying it. Each change starts with
-- an N line naming who made it, and a receiver checks that it names the sender.
-- The journal is the same append-only RAIDPOINTS1 text, read by the same parser
-- (RaidPoints.Replay) as the GM-signed one: no balance is ever sent, only the
-- operations, so a change that breaks the rules is refused everywhere.
-- What this trusts: any officer or Iron Lord (or whoever holds their account)
-- can change Dad KP. The history shows who made each change.
G.DOMAIN, G.EPOCH = "guild", 1
local R = BT.RaidPoints
local CHUNK = 160              -- printable characters per message (a message is at most 250)
local SEGMENT = 20000          -- raw bytes per compressed piece of a full copy
local MAX_RAW = R.MaxBytes
local MAX_PARTS = 400

local function now() return BT.Now() end
local function hash(s) return BT.Security.SHA256(s or ""):sub(1, 16) end
local function short(n) return type(n) == "string" and (BT.Short and BT.Short(n) or n):lower() or "" end
local function same(a, b) return short(a) ~= "" and short(a) == short(b) end

function G.Head(seq) return "RAIDPOINTS1|" .. G.DOMAIN .. "|" .. G.EPOCH .. "|" .. seq end
function G.Me() return BT.me or (UnitName and UnitName("player")) or "?" end

-- the saved journal of my guild: BT.db.raidLedger[guild] = { raw = text }
local function store()
  local g = BT.GuildName and BT.GuildName()
  if not BT.db or type(g) ~= "string" or g == "" then return nil end
  if type(BT.db.raidLedger) ~= "table" then BT.db.raidLedger = {} end
  local s = BT.db.raidLedger[g]
  if type(s) ~= "table" then s = {}; BT.db.raidLedger[g] = s end
  if type(s.raw) ~= "string" then s.raw = nil end
  return s, g
end

local cache
function G.State()
  local s = store()
  if not s then return nil end
  if not s.raw then
    return { sequence = 0, body = "", phase = 1, bonusRules = 1, members = {}, raids = {}, history = {},
      rolls = {}, phaseOneRaids = 0, crewNames = {}, notes = {} }
  end
  if cache and cache.raw == s.raw then return cache.state end
  local state = R.Replay(s.raw, G.DOMAIN, G.EPOCH)
  if not state then return nil end          -- damaged saved data: no balances at all
  cache = { raw = s.raw, state = state }
  return state
end
function G.View()
  local state = G.State()
  if not state then return nil, "invalid" end
  return R.Snapshot(state)
end
local function wireHash()
  local s = store()
  if not s then return nil end
  if cache and cache.raw == s.raw and cache.hash then return cache.hash end
  local h = hash(s.raw or "")
  if cache and cache.raw == s.raw then cache.hash = h end
  return h
end
local function changed()
  if BT.RaidPoints and BT.RaidPoints.RefreshOpen then pcall(BT.RaidPoints.RefreshOpen) end
end

-- ---------------------------------------------------------------------------
--  Who may change Dad KP: an officer or Iron Lord of my guild, by the roster
-- ---------------------------------------------------------------------------
local function rosterOf(name)
  local r = BT.roster
  if type(r) ~= "table" or type(name) ~= "string" then return nil end
  return r[name] or (BT.Short and r[BT.Short(name)]) or nil
end
function G.Authorized(name)
  if not BT.InGuild or not BT.InGuild() then return false end
  local r = rosterOf(name)
  if not r then return false end
  if BT.IsOfficerName(name) or (BT.Short and BT.IsOfficerName(BT.Short(name))) then return true end
  if type(r.rank) == "string" and r.rank:lower() == "iron lord" then return true end
  for _, t in ipairs(BT.Config and BT.Config.spoilsTeams or {}) do
    if t.leader and same(t.leader, name) then return true end
  end
  return false
end
function G.CanEdit()
  if not R.OfficerMode() then return false end
  local T = BT.RaidTeams
  return BT.RealOfficerSelf() or (T and T.IsIronLord and T.IsIronLord()) or false
end

-- ---------------------------------------------------------------------------
--  Sending: a change goes out as its new lines; a full copy only on request
-- ---------------------------------------------------------------------------
local function pieces(text)
  local out = {}
  for i = 1, #text, CHUNK do out[#out + 1] = text:sub(i, i + CHUNK - 1) end
  return out
end
local function packed(raw)
  local C = BT.Compression
  local p = C and C.Pack(raw)
  if p then return p end
  return "H" .. raw:gsub(".", function(c) return ("%02x"):format(c:byte()) end)
end
local function unpacked(wire, size)
  if wire:sub(1, 1) == "H" then
    local hex = wire:sub(2)
    if #hex ~= size * 2 or not hex:match("^[0-9a-f]*$") then return nil end
    return (hex:gsub("..", function(c) return string.char(tonumber(c, 16)) end))
  end
  return BT.Compression and BT.Compression.Unpack(wire, size)
end
-- one text, in compressed segments, each split into short messages
local function send(kind, seq, tag, text)
  local segs = {}
  for i = 1, math.max(1, #text), SEGMENT do segs[#segs + 1] = text:sub(i, i + SEGMENT - 1) end
  local total, list = 0, {}
  for s, raw in ipairs(segs) do
    local wire = packed(raw)
    for _, part in ipairs(pieces(wire)) do list[#list + 1] = { s, #raw, part } end
  end
  total = #list
  if total > MAX_PARTS then return false end
  for i, p in ipairs(list) do
    BT.Comms.Broadcast(kind, seq, tag, #segs, p[1], p[2], i, total, p[3])
  end
  return true
end

-- An officer's change: a draft from RaidPoints.Draft (a raid session closed,
-- raiders added) that extends the journal by one revision.
function G.Commit(raw)
  if not G.CanEdit() then return false, "authority" end
  local state = G.State()
  local s = store()
  if not state or not s then return false, "invalid" end
  local new = type(raw) == "string" and #raw <= MAX_RAW and R.Replay(raw, G.DOMAIN, G.EPOCH)
  if not new or new.sequence ~= state.sequence + 1 then return false, "stale" end
  local old = state.body
  if old ~= "" and new.body:sub(1, #old + 1) ~= old .. "\n" then return false, "stale" end
  local delta = old == "" and new.body or new.body:sub(#old + 2)
  if not delta:match("^N|") then return false, "invalid" end
  local base = wireHash()
  s.raw, cache = raw, nil
  send("DKA", new.sequence, base, delta)
  changed()
  return true
end

-- New raiders: one M line each, and the team's name (T line) the first time.
-- Ids are short tokens the journal accepts; names stay as the game spells them.
local function crewToken(name, used)
  local t = name:lower():gsub("[^a-z0-9]+", "-"):gsub("^-+", ""):gsub("-+$", "")
  if t == "" then t = "team" end
  t = t:sub(1, 32)
  return t
end
function G.AddRaiders(list)
  if not G.CanEdit() then return false, "authority" end
  local state = G.State()
  if not state then return false, "invalid" end
  local known, ids, crews, byName = {}, {}, {}, {}
  for id, m in pairs(state.members) do known[m.main:lower()] = true; ids[id] = true end
  for token, display in pairs(state.crewNames or {}) do crews[display] = token; byName[token] = display end
  local lines, n = {}, 0
  for _, r in ipairs(list or {}) do
    local main, team = r.name, r.team
    if type(main) == "string" and type(team) == "string" and not known[main:lower()]
      and #main <= 60 and not main:find("[|%c]") and #team <= 60 and not team:find("[|%c]") then
      local crew = crews[team]
      if not crew then
        crew = crewToken(team)
        local base, i = crew, 1
        while byName[crew] and byName[crew] ~= team do i = i + 1; crew = base .. "-" .. i end
        crews[team], byName[crew] = crew, team
        lines[#lines + 1] = "T|" .. crew .. "|" .. team
      end
      local id
      repeat n = n + 1; id = "m" .. (state.sequence + 1) .. "-" .. n until not ids[id]
      ids[id], known[main:lower()] = true, true
      lines[#lines + 1] = "M|" .. id .. "|" .. crew .. "|" .. main
    end
  end
  if #lines == 0 then return false, "none" end
  local raw, err = R.Draft(state.sequence, lines)
  if not raw then return false, err end
  local ok, why = G.Commit(raw)
  return ok, ok and n or why
end
-- A manual adjustment: amount (+/-, up to 60) and a reason code (RaidPoints.AdjustReasons).
function G.Adjust(id, amount, code)
  if not G.CanEdit() then return false, "authority" end
  local state = G.State()
  if not state or not state.members[id] or type(amount) ~= "number" or amount == 0 then return false, "invalid" end
  local raw, err = R.Draft(state.sequence, { "J|" .. id .. "|" .. ("%+d"):format(amount) .. "|" .. tostring(code) .. "|@" .. BT.Now() })
  if not raw then return false, err end
  return G.Commit(raw)
end

-- Everyone on my Guilds of WoW teams, as { name, team }.
function G.TeamRaiders()
  local out = {}
  local S, B = BT.GoWShare, BT.GoWBridge
  local teams = S and S.Teams and S.Teams()
  for _, t in ipairs(type(teams) == "table" and teams.list or {}) do
    for _, full in ipairs(t.members or {}) do
      out[#out + 1] = { name = full:match("^([^%-]+)") or full, team = t.name }
    end
  end
  if #out == 0 and B and B.LiveTeams and B.LiveMembers then
    local ok, rows = pcall(B.LiveTeams)
    for _, t in ipairs(ok and type(rows) == "table" and rows or {}) do
      local ok2, members = pcall(B.LiveMembers, t.id)
      for _, m in ipairs(ok2 and type(members) == "table" and members or {}) do
        out[#out + 1] = { name = m.name, team = t.name }
      end
    end
  end
  return out
end

-- ---------------------------------------------------------------------------
--  Receiving
-- ---------------------------------------------------------------------------
local inbound = {}
local function collect(kind, sender, seq, tag, segs, seg, size, part, total, data)
  seq, segs, seg, size, part, total = tonumber(seq), tonumber(segs), tonumber(seg), tonumber(size), tonumber(part), tonumber(total)
  if not seq or seq < 1 or seq > 999999 or type(tag) ~= "string" or not tag:match("^[0-9a-f]+$")
    or not segs or segs < 1 or segs > 8 or not seg or seg < 1 or seg > segs or not size or size < 0 or size > SEGMENT
    or not total or total < 1 or total > MAX_PARTS or not part or part < 1 or part > total
    or type(data) ~= "string" or #data > CHUNK or not data:match("^[a-zA-Z0-9()]+$") then return nil end
  local key = kind .. ":" .. short(sender)
  local a = inbound[key]
  if not a or a.seq ~= seq or a.tag ~= tag or a.total ~= total or now() - a.last > 120 then
    a = { seq = seq, tag = tag, total = total, segs = segs, got = 0, parts = {}, sizes = {}, segOf = {} }
    inbound[key] = a
  end
  if a.parts[part] then return nil end
  a.parts[part], a.segOf[part], a.got, a.last = data, seg, a.got + 1, now()
  a.sizes[seg] = size
  if a.got < a.total then return nil end
  inbound[key] = nil
  local wires = {}
  for i = 1, a.total do
    local s = a.segOf[i]
    wires[s] = (wires[s] or "") .. a.parts[i]
  end
  local text = {}
  for s = 1, a.segs do
    local raw = wires[s] and unpacked(wires[s], a.sizes[s])
    if not raw then return nil end
    text[#text + 1] = raw
  end
  return table.concat(text), a.seq, a.tag
end

local asked = -1e9
function G.Ask(force)
  if not R.OfficerMode() or not BT.InGuild or not BT.InGuild() then return end
  if not force and now() - asked < 60 then return end
  asked = now()
  local state = G.State()
  if not state then return end
  BT.Comms.Broadcast("DKQ", state.sequence, wireHash())
end

-- a change from an officer: applies only on top of exactly my revision
BT.Comms.On("DKA", function(sender, dist, gk, ...)
  if not R.OfficerMode() or dist ~= "GUILD" or not G.Authorized(sender)
    or not BT.Security.Budget("dka:" .. short(sender), MAX_PARTS, 120) then return end
  local text, seq, base = collect("DKA", sender, ...)
  if not text then return end
  local state, s = G.State(), store()
  if not state or not s or seq <= state.sequence then return end
  if seq ~= state.sequence + 1 or base ~= wireHash() then G.Ask(); return end
  -- one author per change, and it must be the sender
  local by = text:match("^N|([^\n|]+)|@%d+")
  if not by or not same(by, sender) or text:find("\nN|", 1, true) then return end
  local raw = G.Head(seq) .. "\n" .. (state.body ~= "" and state.body .. "\n" or "") .. text
  if #raw > MAX_RAW or not R.Replay(raw, G.DOMAIN, G.EPOCH) then return end
  s.raw, cache = raw, nil
  changed()
end)

-- someone's revision: an officer with a newer one answers with a full copy
local serving, served = {}, {}
BT.Comms.On("DKQ", function(sender, dist, gk, seq, tag)
  if not R.OfficerMode() or dist ~= "GUILD" or not rosterOf(sender)
    or not BT.Security.Budget("dkq", 6, 60) then return end
  seq = tonumber(seq)
  local state = G.State()
  if not seq or not state then return end
  if seq > state.sequence or (seq == state.sequence and seq > 0 and tag ~= wireHash()) then
    if G.Authorized(sender) then G.Ask() end
    return
  end
  if seq == state.sequence or not G.CanEdit() then return end
  local mine = state.sequence
  if serving[mine] then return end
  serving[mine] = true
  -- (if another officer's copy of this revision starts meanwhile, it serves this request too)
  local mark = served[mine] or 0
  BT.After(1 + math.random() * 4, function()
    serving[mine] = nil
    if (served[mine] or 0) > mark then return end
    local s = store()
    local st = G.State()
    if not s or not s.raw or not st or st.sequence ~= mine then return end
    served[mine] = (served[mine] or 0) + 1
    send("DKF", mine, wireHash(), s.raw)
  end)
end)

-- a full copy from an officer: only one that extends mine (or my first)
BT.Comms.On("DKF", function(sender, dist, gk, ...)
  if not R.OfficerMode() or dist ~= "GUILD" then return end
  if not G.Authorized(sender) or not BT.Security.Budget("dkf:" .. short(sender), MAX_PARTS * 2, 300) then return end
  local seq, part = tonumber((...)), tonumber((select(6, ...)))
  if seq and part == 1 then served[seq] = (served[seq] or 0) + 1 end   -- an officer answers: no second copy
  local raw, n, tag = collect("DKF", sender, ...)
  if not raw then return end
  local state, s = G.State(), store()
  if not s or #raw > MAX_RAW or hash(raw) ~= tag then return end
  local new = R.Replay(raw, G.DOMAIN, G.EPOCH)
  if not new or new.sequence ~= n then return end
  if state and n <= state.sequence then return end
  if state and state.body ~= "" and new.body:sub(1, #state.body + 1) ~= state.body .. "\n" then
    -- a different history: keep mine and say so once
    if s.conflict ~= n then
      s.conflict = n
      if BT.Print and BT.L then BT.Print(BT.Lf("raid_ledger_conflict", short(sender), n)) end
    end
    return
  end
  s.raw, s.conflict, cache = raw, nil, nil
  changed()
end)

-- on login (once the roster is in), ask for anything newer
local function start()
  if not R.OfficerMode() then return end
  BT.After(20 + math.random() * 20, function() G.Ask(true) end)
end
BT.On("PLAYER_ENTERING_WORLD", function(_, login, reload)
  if login or reload then start() end
end)

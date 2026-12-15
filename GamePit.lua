local ADDON, BT = ...
-- ============================================================================
--  Game Pit: small games with guildmates - choose a game, open a table,
--  guildmates join (or are invited), the host starts it.
--  (Ideas from OneForAll's Guild Games by Smoergi; the code here is ours.)
--
--   Death Roll   take turns with the game's /roll: the first from 1 to 1000,
--                each next one from 1 to the last result. Whoever rolls a 1
--                loses; the one who rolled before wins.
--   High / Low   everyone rolls once; highest wins, lowest loses, ties roll
--                again. With a stake everyone rolls 1..stake (gold) and the
--                lowest owes the highest the difference.
--   Tic-tac-toe  two players, three in a row.
--  Stakes are only written down: the addon never moves gold.
--
--  The host keeps the table and decides; players only send their move. A roll
--  is the game's own /roll: each client reads its own result from the chat
--  (players far apart don't see each other's) and sends it; the host checks
--  it is in the range it asked for.
--
--  Wire (Comms.lua):
--    guild   GPO id game host stake players max status   a table, announced
--            GPC id                                      it closed
--            GPQ                                         "which tables are open?"
--    whisper GPJ id            join      GPL id         leave
--            GPI id game stake invite    GPM id value   my move (a roll or a cell)
--            GPS id game status stake turn max players data result   the table, from its host
-- ============================================================================
local G = {}
BT.GamePit = G
local L = BT.L

G.GAMES = {
  { key = "deathroll", max = 10, icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01" },
  { key = "highlow", max = 10, icon = "Interface\\Buttons\\UI-GroupLoot-Dice-Up" },
  { key = "ttt", max = 2, icon = "Interface\\Icons\\INV_Sword_04" },
}
local GAME = {}
for _, g in ipairs(G.GAMES) do GAME[g.key] = g end
G.GAME = GAME
local TURN_TIME = 90
local LINES = { { 1, 2, 3 }, { 4, 5, 6 }, { 7, 8, 9 }, { 1, 4, 7 }, { 2, 5, 8 }, { 3, 6, 9 }, { 1, 5, 9 }, { 3, 5, 7 } }

-- ---------------------------------------------------------------------------
--  Rules (pure: no network, no frames)
-- ---------------------------------------------------------------------------
local R = {}
G.Rules = R

-- what the player whose turn it is must roll: 1..max (nil: no roll now)
function R.RollRange(t, who)
  if t.status ~= "play" then return nil end
  if t.game == "deathroll" then return t.players[t.turn] == who and t.max or nil end
  if t.game == "highlow" then
    if t.wait[who] and not t.rolls[who] then return t.max end
  end
end

function R.Start(t)
  if t.status ~= "open" or #t.players < 2 then return false end
  t.status, t.result, t.turnAt = "play", nil, BT.Now and BT.Now() or 0
  if t.game == "deathroll" then
    t.turn, t.max, t.last = 1, 1000, nil
  elseif t.game == "highlow" then
    t.max = (t.stake or 0) >= 10000 and math.min(100000, math.floor(t.stake / 10000)) or 100
    t.rolls, t.wait = {}, {}
    for _, p in ipairs(t.players) do t.wait[p] = true end
  elseif t.game == "ttt" then
    t.board, t.turn = "---------", 1
  end
  return true
end

local function finish(t, winner, loser, owed)
  t.status, t.winner, t.loser = "done", winner, loser
  t.owed = owed
  return true
end

-- a player's move; true if the table changed
function R.Move(t, who, value)
  if t.status ~= "play" then return false end
  value = tonumber(value)
  if not value or value % 1 ~= 0 then return false end
  if t.game == "deathroll" then
    if t.players[t.turn] ~= who or value < 1 or value > t.max then return false end
    t.turnAt = BT.Now and BT.Now() or 0
    if value == 1 then
      local winner = t.last
      if not winner or winner == who then winner = t.players[t.turn % #t.players + 1] end
      t.lastRoll = { who = who, value = 1 }
      return finish(t, winner, who, t.stake or 0)
    end
    t.lastRoll = { who = who, value = value }
    t.max, t.last = value, who
    t.turn = t.turn % #t.players + 1
    return true
  elseif t.game == "highlow" then
    if not t.wait[who] or t.rolls[who] or value < 1 or value > t.max then return false end
    t.rolls[who] = value
    for p in pairs(t.wait) do if not t.rolls[p] then return true end end
    -- everyone rolled: the highest and the lowest must be alone, else the tied roll again
    local hi, lo
    for _, p in ipairs(t.players) do
      local v = t.rolls[p]
      if v and (not hi or v > hi) then hi = v end
      if v and (not lo or v < lo) then lo = v end
    end
    local top, bottom = {}, {}
    for _, p in ipairs(t.players) do
      if t.rolls[p] == hi then top[#top + 1] = p end
      if t.rolls[p] == lo then bottom[#bottom + 1] = p end
    end
    if hi == lo or #top > 1 or #bottom > 1 then
      t.wait = {}
      for _, group in ipairs({ top, bottom }) do
        if #group > 1 or hi == lo then for _, p in ipairs(group) do t.wait[p] = true; t.rolls[p] = nil end end
      end
      t.reroll = true
      return true
    end
    local owed = (t.stake or 0) > 0 and (hi - lo) * 10000 or 0
    return finish(t, top[1], bottom[1], owed)
  elseif t.game == "ttt" then
    local mark = (t.players[1] == who and "X") or (t.players[2] == who and "O") or nil
    if not mark or t.players[t.turn] ~= who or value < 1 or value > 9 or t.board:sub(value, value) ~= "-" then return false end
    t.board = t.board:sub(1, value - 1) .. mark .. t.board:sub(value + 1)
    t.turnAt = BT.Now and BT.Now() or 0
    for _, l in ipairs(LINES) do
      local a, b, c = t.board:sub(l[1], l[1]), t.board:sub(l[2], l[2]), t.board:sub(l[3], l[3])
      if a == mark and b == mark and c == mark then
        t.line = l
        return finish(t, who, t.players[3 - t.turn], t.stake or 0)
      end
    end
    if not t.board:find("-", 1, true) then return finish(t, nil, nil, 0) end
    t.turn = 3 - t.turn
    return true
  end
  return false
end

-- the player whose turn ran out gives up (the host checks every second)
function R.Timeout(t, now)
  if t.status ~= "play" or not t.turnAt or now - t.turnAt < TURN_TIME then return false end
  if t.game == "highlow" then
    local slow = {}
    for p in pairs(t.wait) do if not t.rolls[p] then slow[#slow + 1] = p end end
    table.sort(slow)
    local p = slow[1]
    if not p then return false end
    local other
    for _, q in ipairs(t.players) do if q ~= p then other = other or q end end
    return finish(t, other, p, t.stake or 0)
  end
  local p = t.players[t.turn]
  local other = t.players[(t.turn % #t.players) + 1]
  if t.game == "deathroll" then other = t.last or other end
  return finish(t, other, p, t.stake or 0)
end

-- ---------------------------------------------------------------------------
--  Reading my own /roll from the chat, whatever its range
-- ---------------------------------------------------------------------------
local rollPattern, rollFormat
local function parseRoll(msg)
  local fmt = RANDOM_ROLL_RESULT
  if type(fmt) ~= "string" or type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return nil end
  if fmt ~= rollFormat then
    rollFormat = fmt
    local order, n, out, i = {}, 0, {}, 1
    while i <= #fmt do
      local c = fmt:sub(i, i)
      if c == "%" then
        local pos, k = fmt:match("^%%(%d)%$([sd])", i)
        if pos then
          order[#order + 1] = tonumber(pos); out[#out + 1] = k == "s" and "(.+)" or "(%d+)"; i = i + 4
        else
          local k2 = fmt:match("^%%([sd])", i)
          if k2 then n = n + 1; order[#order + 1] = n; out[#out + 1] = k2 == "s" and "(.+)" or "(%d+)"; i = i + 2
          else out[#out + 1] = "%%"; i = i + 1 end
        end
      else
        out[#out + 1] = c:match("[%^%$%(%)%.%[%]%*%+%-%?]") and ("%" .. c) or c
        i = i + 1
      end
    end
    rollPattern = { pattern = "^" .. table.concat(out) .. "$", order = order }
  end
  local got = { msg:match(rollPattern.pattern) }
  if #got ~= 4 then return nil end
  local v = {}
  for i, slot in ipairs(rollPattern.order) do v[slot] = got[i] end
  return v[1], tonumber(v[2]), tonumber(v[3]), tonumber(v[4])
end
G.ParseRoll = parseRoll

-- ---------------------------------------------------------------------------
--  Tables
-- ---------------------------------------------------------------------------
G.tables = {}           -- every table announced in the guild: id -> { id, game, host, stake, n, max, status, at }
G.mine = nil            -- the table I'm at (full state when I host it, the host's copy otherwise)
local listeners = {}
function G.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do pcall(fn) end end

local function now() return BT.Now() end
local function clean(v, n)
  if v == nil or (issecretvalue and issecretvalue(v)) then return "" end
  return BT.Clip((tostring(v):gsub("[%c|%^,]", " ")), n or 40)
end
-- The Company plays together: my guild (its roster) and the other guild (the
-- roster the two guilds share, Fleet.lua). Their tables come on the Company's
-- channel, from a sender the channel verified as the other guild.
local function sister(name)
  if not (BT.Crew and BT.Crew.SisterGuilds and BT.Fleet and BT.Fleet.Member) then return false end
  for _, g in ipairs(BT.Crew.SisterGuilds() or {}) do
    if BT.Fleet.Member(g, name) then return true end
  end
  return false
end
local function member(name)
  return type(name) == "string" and (BT.roster[name] ~= nil or BT.roster[BT.Short(name)] ~= nil or sister(name))
end
G.Member = member
local function company(sender, dist)
  if dist == "GUILD" then return member(sender) end
  if dist ~= "CHANNEL" then return false end
  local C = BT.Comms
  return C.fromChannel == "fleet" and C.fromVerified == true and C.fromOwn == false
    and BT.IsSisterGuild and BT.IsSisterGuild(C.fromGuild) or false
end
local function shout(kind, ...)
  BT.Comms.Broadcast(kind, ...)
  if BT.HasSisterGuild and BT.HasSisterGuild() and BT.Comms.Fleet then BT.Comms.Fleet(kind, ...) end
end
local function isHost() return G.mine and BT.IsMe(G.mine.host) end
function G.IsHost() return isHost() and true or false end

local function serialize(t)
  local data = ""
  if t.game == "highlow" then
    local parts = {}
    for _, p in ipairs(t.players) do
      parts[#parts + 1] = (t.rolls and t.rolls[p] or 0) .. (t.wait and t.wait[p] and "w" or "")
    end
    data = table.concat(parts, ",")
  elseif t.game == "ttt" then data = t.board or ""
  elseif t.game == "deathroll" and t.lastRoll then data = t.lastRoll.who .. "," .. t.lastRoll.value end
  local result = t.status == "done" and ((t.winner or "") .. "," .. (t.loser or "") .. "," .. (t.owed or 0)) or ""
  return t.id, t.game, t.status, tostring(t.stake or 0), tostring(t.turn or 0), tostring(t.max or 0),
    table.concat(t.players, ","), data, result
end
local function announce(t)
  shout("GPO", t.id, t.game, t.host, tostring(t.stake or 0), tostring(#t.players), tostring(GAME[t.game].max), t.status)
end
local function share(t)
  local a = G.tables[t.id]
  if a then a.n, a.status, a.at = #t.players, t.status, now() end
  for _, p in ipairs(t.players) do
    if not BT.IsMe(p) then BT.Comms.Whisper(BT.WhisperTarget(p), "GPS", serialize(t)) end
  end
  announce(t)
  changed()
end

function G.Open(game, stake)
  if not GAME[game] or G.mine or not BT.InGuild() then return false end
  local me = BT.me or "?"
  local t = { id = string.format("%x", now()) .. BT.Clip((me:gsub("[%s%^,]", "")), 6), game = game, host = me,
    stake = math.max(0, math.floor(tonumber(stake) or 0)), players = { me }, status = "open" }
  G.mine = t
  G.tables[t.id] = { id = t.id, game = game, host = me, stake = t.stake, n = 1, max = GAME[game].max, status = "open", at = now() }
  share(t)
  return t
end
function G.Invite(name)
  local t = G.mine
  if not isHost() or t.status ~= "open" or not member(name) or BT.IsMe(name) then return false end
  BT.Comms.Whisper(BT.WhisperTarget(name), "GPI", t.id, t.game, tostring(t.stake or 0))
  BT.Print(BT.Lf("gp_invited", BT.PlayerTag(BT.Short(name), { noLevel = true })))
  return true
end
function G.Join(id)
  local a = G.tables[id]
  if not a or G.mine or a.status ~= "open" then return false end
  G.joining = id
  BT.Comms.Whisper(BT.WhisperTarget(a.host), "GPJ", id)
  return true
end
function G.Start()
  local t = G.mine
  if not isHost() or not R.Start(t) then return false end
  share(t)
  return true
end
function G.Leave()
  local t = G.mine
  if not t then return end
  if isHost() then
    shout("GPC", t.id)
    for _, p in ipairs(t.players) do if not BT.IsMe(p) then BT.Comms.Whisper(BT.WhisperTarget(p), "GPC", t.id) end end
    G.tables[t.id] = nil
  else
    BT.Comms.Whisper(BT.WhisperTarget(t.host), "GPL", t.id)
  end
  G.mine = nil
  changed()
end
function G.Again()
  local t = G.mine
  if not isHost() or t.status ~= "done" then return false end
  t.status, t.winner, t.loser, t.owed, t.line, t.lastRoll, t.reroll = "open", nil, nil, nil, nil, nil, nil
  return G.Start()
end

-- my move: a roll (with the game's /roll) or a cell
local pendingRoll
function G.Roll()
  local t = G.mine
  local max = t and R.RollRange(t, BT.me)
  if not max then return false end
  pendingRoll = { id = t.id, max = max, at = GetTime and GetTime() or 0 }
  if RandomRoll then RandomRoll(1, max) end
  return true
end
local function move(value)
  local t = G.mine
  if not t then return false end
  if isHost() then
    if R.Move(t, BT.me, value) then share(t) return true end
    return false
  end
  BT.Comms.Whisper(BT.WhisperTarget(t.host), "GPM", t.id, tostring(value))
  return true
end
function G.Cell(i)
  local t = G.mine
  if not t or t.game ~= "ttt" or t.status ~= "play" or t.players[t.turn] ~= BT.me then return false end
  return move(i)
end
function G.MyRoll(msg)
  if not pendingRoll then return false end
  local who, value, low, high = parseRoll(msg)
  if not who or not BT.IsMe(who) or low ~= 1 or high ~= pendingRoll.max then return false end
  pendingRoll = nil
  return move(value)
end
BT.On("CHAT_MSG_SYSTEM", function(_, msg) if pendingRoll then G.MyRoll(msg) end end)

-- ---------------------------------------------------------------------------
--  Messages
-- ---------------------------------------------------------------------------
local function guildSender(sender, dist, want)
  if BT.IsMe(sender) or not BT.Security.Budget("gp:" .. sender, 40, 60) then return false end
  if want == "GUILD" then return company(sender, dist) end
  return dist == want and member(sender)
end
BT.Comms.On("GPO", function(sender, dist, gk, id, game, host, stake, n, max, status)
  if not guildSender(sender, dist, "GUILD") or not GAME[game] or BT.Short(sender) ~= BT.Short(clean(host)) then return end
  id = clean(id, 24)
  if status ~= "open" and status ~= "play" and status ~= "done" then return end
  G.tables[id] = { id = id, game = game, host = sender, stake = math.max(0, tonumber(stake) or 0),
    n = math.max(0, math.min(10, tonumber(n) or 0)), max = GAME[game].max, status = status, at = now() }
  changed()
end)
BT.Comms.On("GPC", function(sender, dist, gk, id)
  if not (company(sender, dist) or (dist == "WHISPER" and member(sender))) then return end
  local a = G.tables[id]
  if a and a.host == sender then G.tables[id] = nil end
  if G.mine and G.mine.id == id and G.mine.host == sender then
    G.mine = nil
    BT.Print(L.gp_closed)
  end
  changed()
end)
BT.Comms.On("GPQ", function(sender, dist)
  if not guildSender(sender, dist, "GUILD") then return end
  if isHost() then announce(G.mine) end
end)
BT.Comms.On("GPJ", function(sender, dist, gk, id)
  if not guildSender(sender, dist, "WHISPER") then return end
  local t, who = G.mine, sender
  if not isHost() or t.id ~= id or t.status ~= "open" or #t.players >= GAME[t.game].max then return end
  for _, p in ipairs(t.players) do if p == who then share(t) return end end
  t.players[#t.players + 1] = who
  BT.Print(BT.Lf("gp_joined", BT.PlayerTag(who, { noLevel = true })))
  share(t)
end)
BT.Comms.On("GPL", function(sender, dist, gk, id)
  if not guildSender(sender, dist, "WHISPER") then return end
  local t, who = G.mine, sender
  if not isHost() or t.id ~= id then return end
  for i, p in ipairs(t.players) do
    if p == who then
      table.remove(t.players, i)
      if t.status == "play" then
        -- leaving a game in play is giving up
        local other
        for _, q in ipairs(t.players) do other = other or q end
        finish(t, other, who, t.stake or 0)
      end
      share(t)
      return
    end
  end
end)
BT.Comms.On("GPI", function(sender, dist, gk, id, game, stake)
  if not guildSender(sender, dist, "WHISPER") or not GAME[game] then return end
  G.invites = G.invites or {}
  G.invites[clean(id, 24)] = { host = sender, game = game, at = now() }
  G.tables[clean(id, 24)] = G.tables[clean(id, 24)] or { id = clean(id, 24), game = game, host = sender,
    stake = math.max(0, tonumber(stake) or 0), n = 1, max = GAME[game].max, status = "open", at = now() }
  BT.Print(BT.Lf("gp_invite_msg", BT.PlayerTag(sender, { noLevel = true }), L["gp_game_" .. game]))
  changed()
end)
BT.Comms.On("GPM", function(sender, dist, gk, id, value)
  if not guildSender(sender, dist, "WHISPER") then return end
  local t = G.mine
  if not isHost() or t.id ~= id then return end
  if R.Move(t, sender, value) then share(t) end
end)
BT.Comms.On("GPS", function(sender, dist, gk, id, game, status, stake, turn, max, players, data, result)
  if not guildSender(sender, dist, "WHISPER") or not GAME[game] or isHost() then return end
  local host = sender
  if G.mine and (G.mine.id ~= id or G.mine.host ~= host) then return end
  if not G.mine and G.joining ~= id and not (G.invites and G.invites[id]) then return end
  local list = {}
  for p in (players or ""):gmatch("[^,]+") do list[#list + 1] = clean(p) end
  local inside = false
  for _, p in ipairs(list) do if BT.IsMe(p) then inside = true end end
  if not inside then
    if G.mine then G.mine = nil; BT.Print(L.gp_left) end
    changed()
    return
  end
  local t = { id = id, game = game, host = host, status = status, stake = tonumber(stake) or 0, turn = tonumber(turn) or 0,
    max = tonumber(max) or 0, players = list }
  if game == "highlow" then
    t.rolls, t.wait = {}, {}
    local i = 0
    for part in (data or ""):gmatch("[^,]+") do
      i = i + 1
      local v, w = part:match("^(%d+)(w?)$")
      if list[i] then
        if tonumber(v) and tonumber(v) > 0 then t.rolls[list[i]] = tonumber(v) end
        if w == "w" then t.wait[list[i]] = true end
      end
    end
  elseif game == "ttt" then
    t.board = (data or ""):match("^[XO%-]+$") and #data == 9 and data or "---------"
  elseif game == "deathroll" then
    local who, v = (data or ""):match("^(.-),(%d+)$")
    if who then t.lastRoll = { who = who, value = tonumber(v) } end
  end
  if status == "done" then
    local w, l, o = (result or ""):match("^(.-),(.-),(%d+)$")
    t.winner, t.loser, t.owed = w ~= "" and w or nil, l ~= "" and l or nil, tonumber(o) or 0
  end
  G.mine, G.joining = t, nil
  changed()
end)

-- the host: turns that ran out, and stale tables of others
local ticker = C_Timer and C_Timer.NewTicker and C_Timer.NewTicker(1, function()
  if isHost() and R.Timeout(G.mine, now()) then share(G.mine) end
  for id, a in pairs(G.tables) do
    if now() - (a.at or 0) > 600 and not (G.mine and G.mine.id == id) then G.tables[id] = nil end
  end
end)
G.ticker = ticker

function G.Query() if BT.InGuild and BT.InGuild() and BT.Comms.Broadcast then shout("GPQ") end end
function G.OpenTables()
  local out = {}
  for _, a in pairs(G.tables) do if a.status ~= "done" then out[#out + 1] = a end end
  table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
  return out
end

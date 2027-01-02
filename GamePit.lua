local ADDON, BT = ...
-- ============================================================================
--  Game Pit: small games with the Company - choose a game, open a table,
--  verified players join (or are invited), the host starts it.
--  (Ideas from OneForAll's Guild Games by Smoergi; the code here is ours.)
--
--   Death Roll       take turns with the game's /roll: the first from 1 to
--                    1000, each next one from 1 to the last result. Whoever
--                    rolls a 1 loses; the one who rolled before wins.
--   High / Low       everyone rolls once; highest wins, lowest loses, ties
--                    roll again. A single game with a stake rolls 1..stake (in
--                    silver; in gold from 2 gold up) and the lowest owes the
--                    highest the difference.
--   Tic-tac-toe      two players, three in a row.
--   Bluff            a simple Truco for two: 20 cards (1-10 in Swords and
--                    Shields), three each, win 2 of 3 rounds with the better
--                    card (Truco's order: 1 of Swords, 1 of Shields, 7 of
--                    Swords, 7 of Shields, then by number 10 ... 2); Raise / Call /
--                    Fold / Re-raise up to 4 points a hand; first to 15.
--   Dead Man's Hand  a Blackjack for two: 52 cards in four suits, the four
--                    roles (Tank, Healer, DPS, Hybrid). Two cards each; draw
--                    (Hit) or Stand to come nearest 21 without going over.
--                    Aces 1 or 11, faces 10. Over 21 loses; a tie is no win.
--                    Who plays first changes game by game.
--  Each player is sent only their own cards (of the rival's hand in Dead
--  Man's Hand, only the first card until the end).
--
--  A table is one game or a series: first to 2, 3 or 4 games (for two
--  players, best of 3, 5 or 7). The host chooses it with the stake. A draw
--  counts for nobody. The stake is paid once, by the series' loser - and
--  only written down: the addon never moves gold.
--  Practice ("Try it"): a table only on my screen, against a bot that plays
--  its moves by itself; nothing is sent, nothing is rolled in the chat.
--  Sounds and dice: GamePitUI.lua, GamePitDice.lua.
--
--  The host keeps the table and decides; players only send their move. A roll
--  is the game's own /roll: each client reads its own result from the chat
--  (players far apart don't see each other's) and sends it; the host checks
--  it is in the range it asked for.
--
--  Wire (Comms.lua; on the guild and the Company's channel, and whispers):
--    lobby   GPH              presence only, no guild or table data
--    guild   GPO id game host stake players max status goal   also direct to verified guests
--            GPC id                                           it closed
--            GPQ                                              "which tables are open?"
--    whisper GPJ id            join        GPL id             leave
--            GPI id game stake goal token  an invitation
--            GPA id token answer           receipt or decline
--    fleet   GPV target kind ...           addressed retry (GPI, GPA, GPJ only)
--            GPM id value                  my move: a roll, a cell, a card or a
--                                          Bluff answer (101-104), Hit 1 / Stand 2
--            GPS id game status stake turn max players data result goal scores round
--                                          the table, from its host (scores: each
--                                          player's games won, one digit each)
--  goal, scores and round came last, so an older client reads the rest.
-- ============================================================================
local G = {}
BT.GamePit = G
local L = BT.L

G.GAMES = {
  { key = "deathroll", max = 10, icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01" },
  { key = "highlow", max = 10, icon = "Interface\\Buttons\\UI-GroupLoot-Dice-Up" },
  { key = "ttt", max = 2, icon = "Interface\\Icons\\INV_Sword_04" },
  { key = "bluff", max = 2, icon = "Interface\\Icons\\INV_Shield_06" },
  { key = "deadhand", max = 2, icon = "Interface\\AddOns\\" .. ADDON .. "\\Media\\games\\deadhand" },
}
local GAME = {}
for _, g in ipairs(G.GAMES) do GAME[g.key] = g end
GAME.bluffhard={key="bluffhard",max=2,icon=GAME.bluff.icon}
G.GAME = GAME
local TURN_TIME = 90
local LINES = { { 1, 2, 3 }, { 4, 5, 6 }, { 7, 8, 9 }, { 1, 4, 7 }, { 2, 5, 8 }, { 3, 6, 9 }, { 1, 5, 9 }, { 3, 5, 7 } }

-- ---------------------------------------------------------------------------
--  Rules (pure: no network, no frames)
-- ---------------------------------------------------------------------------
local R = {}
G.Rules = R

-- Bluff: card 1-10 = Swords 1-10, 11-20 = Shields 1-10. Moves sent as numbers:
-- Hard tables add Cups (21-30) and Coins (31-40). Moves above 100 are actions.
local BLUFF_GOAL = 15
R.BLUFF_GOAL = BLUFF_GOAL
R.TURN_TIME = TURN_TIME
R.RAISE, R.CALL, R.FOLD, R.RERAISE = 101, 102, 103, 104
function R.CardValue(c) return (c - 1) % 10 + 1 end
function R.IsBluff(game) return game=="bluff" or game=="bluffhard" end
local function deckSize(game) return game=="bluffhard" and 40 or 20 end
local suits={"swords","shields","cups","coins"}
function R.CardSuit(c) return suits[math.ceil(c/10)] end
-- as in Truco, best to worst: 1 of Swords, 1 of Shields, 7 of Swords, 7 of
-- Shields; then the rest by number, 10 down to 2. On equal cards Swords
-- beats Shields. (Simpler than Truco's 3-and-2-on-top, and our deck has 8s and 9s.)
local POWER = { [1] = 14, [11] = 13, [7] = 12, [17] = 11 }
-- Hard cards use the same compact IDs on the wire as Normal.
function R.Face(c,game)
  local v=R.CardValue(c)
  return game=="bluffhard" and v>=8 and v+2 or v
end
local function spanish(c)
  local suit=({0,20,60,40})[math.ceil(c/10)]
  return suit+R.Face(c,"bluffhard")
end
function R.Rank(c,game)
  if game=="bluffhard" then return BT.Truco.Power(spanish(c)) end
  return POWER[c] or R.CardValue(c) end
function R.Brava(c) return R.Rank(c) >= 11 end      -- the four best cards
function R.Beats(a, b, game)
  if game=="bluffhard" then return R.Rank(a,game)>R.Rank(b,game) end
  local ra, rb = R.Rank(a), R.Rank(b)
  if ra ~= rb then return ra > rb end
  return a < b
end
function R.Deal(t, rng)
  rng = rng or math.random
  local deck = {}
  for i = 1, deckSize(t.game) do deck[i] = i end
  for i = #deck, 2, -1 do local j = rng(i); deck[i], deck[j] = deck[j], deck[i] end
  t.hands = { { deck[1], deck[2], deck[3] }, { deck[4], deck[5], deck[6] } }
  -- (lastRound stays: the hand's last two cards remain in view until the next card)
  -- (the hand's cards so far: { card of 1, card of 2, winner } a round; the
  -- last hand's stay in prevHistory so a screen can show them being gathered)
  t.envDone,t.envResult,t.savedRaise=nil,nil,nil
  t.prevHistory = t.history
  t.rounds, t.cards, t.worth, t.pending, t.raiseRight, t.history = {}, {}, 1, nil, nil, {}
  t.lead = t.lead and (3 - t.lead) or 1        -- who starts takes turns, hand by hand
  t.turn = t.lead
  t.hand = (t.hand or 0) + 1
end

-- what the player whose turn it is must roll: 1..max (nil: no roll now)
function R.RollRange(t, who)
  if t.status ~= "play" then return nil end
  if t.game == "deathroll" then return t.players[t.turn] == who and t.max or nil end
  if t.game == "highlow" then
    if t.wait[who] and not t.rolls[who] then return t.max end
  end
end

-- Head-to-head 21. Each player sees one opposing card until showdown.
function R.Total(hand)
  local total, ace = 0, false
  for _, card in ipairs(hand) do
    local rank = (card - 1) % 13 + 1
    total, ace = total + math.min(rank, 10), ace or rank == 1
  end
  return total + (ace and total <= 11 and 10 or 0)
end

local function draw(t, seat)
  table.insert(t.hands[seat], table.remove(t.deck, math.random(#t.deck)))
end

-- a table's goal: games to win (1-4), or in Bluff the points to reach (10, 15, 30)
local function target(n, game)
  n = tonumber(n)
  if R.IsBluff(game) then return (n == 10 or n == 15 or n == 30) and n or 15 end
  return (n == 2 or n == 3 or n == 4) and n or 1
end
R.Target = target

function R.Start(t)
  if t.status ~= "open" or #t.players < 2 then return false end
  t.goal, t.wins = target(t.goal, t.game), t.wins or {}
  t.round = (t.round or 0) + 1
  t.status, t.result, t.turnAt = "play", nil, BT.Now and BT.Now() or 0
  if t.game == "deathroll" then
    t.turn, t.max, t.last = 1, 1000, nil
  elseif t.game == "highlow" then
    t.unit = (t.stake or 0) >= 20000 and 10000 or 100
    t.max = math.min(100000, math.floor((t.stake or 0) / t.unit))
    if t.max < 2 then t.max = 100 end
    t.rolls, t.wait = {}, {}
    for _, p in ipairs(t.players) do t.wait[p] = true end
  elseif t.game == "deadhand" then
    if t.hands then t.discard = (t.discard or 0) + #t.hands[1] + #t.hands[2] end
    if t.round == 1 or not t.deck or #t.deck < 15 then
      t.deck, t.discard = {}, 0
      for c = 1, 52 do t.deck[c] = c end
    end
    t.hands, t.turn = { {}, {} }, (t.round - 1) % 2 + 1
    for seat = 1, 2 do draw(t, seat); draw(t, seat) end
  elseif t.game == "ttt" then
    t.board, t.turn = "---------", 1
  elseif R.IsBluff(t.game) then
    t.score, t.lead, t.hand, t.lastHand = { 0, 0 }, nil, 0, nil
    R.Deal(t)
  end
  return true
end

local function finish(t, winner, loser, owed)
  t.status, t.winner, t.loser = "done", winner, loser
  if winner then t.wins[winner] = (t.wins[winner] or 0) + 1 end
  -- Bluff's goal is points: one game is the whole match
  local need = R.IsBluff(t.game) and 1 or t.goal
  t.complete = winner and t.wins[winner] >= need or false
  t.owed = t.complete and ((need > 1 or R.IsBluff(t.game)) and t.stake or owed) or 0
  return true
end

-- a Bluff hand is over: its points to the winner, then the next hand or the end
local function endHand(t, w, points, how)
  t.score[w] = t.score[w] + points
  t.lastHand = { winner = w, points = points, how = how }
  if t.score[w] >= (t.goal or BLUFF_GOAL) then return finish(t, t.players[w], t.players[3 - w], t.stake or 0) end
  R.Deal(t)
  return true
end

R.ENV,R.REAL,R.FALTA=105,106,107
function R.CanBid(t,me,value)
  if t.game~="bluffhard" or t.envDone or not t.hands[me] or #t.hands[me]~=3 or #t.rounds>0 then return false end
  local p=t.pending
  if p and p.env then
    return p.env~=107 and (value==107 or p.env==105 and (value==106 or value==105 and p.to==2))
  end
  return t.worth==1 and (value==105 or value==106 or value==107)
end
local function countHand(t,i)
  local cards={}
  for _,c in ipairs(t.hands[i]) do cards[#cards+1]=spanish(c) end
  if t.cards[i] then cards[#cards+1]=spanish(t.cards[i]) end
  return BT.Truco.Envido(cards)
end
local function bid(t,me,value)
  local p=t.pending
  if R.CanBid(t,me,value) then
    local previous=p and p.env and p.to or 0
    if previous==0 then t.savedRaise=p end
    local goal=t.goal or BLUFF_GOAL
    local leader=math.max(t.score[1],t.score[2])
    local points=value==107 and ((leader<goal/2 and math.ceil(goal/2) or goal)-leader)
      or previous+(value==106 and 3 or 2)
    t.pending={env=value,by=me,to=points,back=previous>0 and p.back or me,decline=math.max(1,previous)}
    t.turn=3-me
    return true
  end
  if not p or not p.env or (value~=R.CALL and value~=R.FOLD) then return false end
  local a,b=countHand(t,1),countHand(t,2)
  local winner=value==R.FOLD and p.by or a==b and t.lead or a>b and 1 or 2
  local points=value==R.CALL and p.to or p.decline
  t.envResult=winner.."."..points
  t.score[winner]=t.score[winner]+points
  t.turn,t.pending,t.savedRaise,t.envDone=p.back,t.savedRaise,nil,true
  if t.score[winner]>=(t.goal or BLUFF_GOAL) then
    return finish(t,t.players[winner],t.players[3-winner],t.stake or 0)
  end
  return true
end

-- a player's move; true if the table changed
function R.Move(t, who, value)
  if t.status ~= "play" then return false end
  value = tonumber(value)
  if not value or value % 1 ~= 0 then return false end
  if t.game == "deadhand" then
    local seat = t.turn
    if who ~= t.players[seat] or (value ~= 1 and value ~= 2) then return false end
    local hand = t.hands[seat]
    if value == 1 then
      if R.Total(hand) >= 21 then return false end
      draw(t, seat)
    end
    t.turnAt = BT.Now()
    local total = R.Total(hand)
    if total > 21 then return finish(t, t.players[3-seat], who, t.stake) end
    if total < 21 and value == 1 then return true end
    if not t.stood then
      t.stood, t.turn = true, 3-seat
      return true
    end
    local other = R.Total(t.hands[3-seat])
    if total == other then return finish(t, nil, nil, 0) end
    local w = total > other and seat or 3-seat
    return finish(t, t.players[w], t.players[3-w], t.stake)
  elseif t.game == "deathroll" then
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
    local owed = (t.stake or 0) > 0 and math.min(t.stake, (hi - lo) * t.unit) or 0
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
  elseif R.IsBluff(t.game) then
    local me = (t.players[1] == who and 1) or (t.players[2] == who and 2) or nil
    if not me or t.turn ~= me then return false end
    if t.game=="bluffhard" and (value>=105 or t.pending and t.pending.env) then
      local changed=bid(t,me,value)
      if changed then t.turnAt=BT.Now and BT.Now() or 0 end
      return changed
    end
    t.turnAt = BT.Now and BT.Now() or 0
    if t.pending then
      -- the other raised: Call (the hand is worth more), Fold (they take what
      -- it was worth), or Re-raise (call and raise one more)
      if value == R.CALL then
        -- (back to whoever was about to play a card when the raising began)
        t.worth, t.raiseRight, t.turn, t.pending = t.pending.to, me, t.pending.back, nil
      elseif value == R.FOLD then
        return endHand(t, t.pending.by, t.worth, "fold")
      elseif value == R.RERAISE and t.pending.to < 4 then
        t.worth = t.pending.to
        t.pending, t.raiseRight, t.turn = { by = me, to = t.worth + 1, back = t.pending.back }, nil, 3 - me
      else return false end
      return true
    end
    if value == R.RAISE then
      -- up to 4; after a Call only the one who called may raise next
      if t.worth >= 4 or (t.raiseRight and t.raiseRight ~= me) then return false end
      t.pending, t.turn = { by = me, to = t.worth + 1, back = me }, 3 - me
      return true
    end
    local at
    for i, c in ipairs(t.hands[me]) do if c == value then at = i end end
    if not at then return false end
    table.remove(t.hands[me], at)
    t.cards[me] = value
    local other = 3 - me
    if not t.cards[other] then t.turn = other; return true end
    -- both played: the higher card takes the round; 2 rounds take the hand
    local w = R.Beats(t.cards[1], t.cards[2],t.game) and 1 or 2
    if t.game=="bluffhard" and R.Rank(t.cards[1],t.game)==R.Rank(t.cards[2],t.game) then w=0 end
    t.rounds[#t.rounds + 1] = w
    t.lastRound = { t.cards[1], t.cards[2], w }
    t.history = t.history or {}
    t.history[#t.history + 1] = t.lastRound
    t.cards = {}
    if t.game=="bluffhard" then
      local winner=BT.Truco.Winner(t.rounds,t.lead)
      if winner then return endHand(t,winner,t.worth,"cards") end
      t.turn=w==0 and 3-me or w
      return true
    end
    local won = 0
    for _, r in ipairs(t.rounds) do if r == w then won = won + 1 end end
    if won >= 2 then return endHand(t, w, t.worth, "cards") end
    t.turn = w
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
G.invites = {}
G.mine = nil            -- the table I'm at (full state when I host it, the host's copy otherwise)
local listeners = {}
function G.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do pcall(fn) end end

local function now() return BT.Now() end
local function clean(v, n)
  if v == nil or (issecretvalue and issecretvalue(v)) then return "" end
  return BT.Clip((tostring(v):gsub("[%c|%^,]", " ")), n or 40)
end
-- The allied test guild participates only here. It has no Company roster
-- or channel access. Never take an affiliation from a Game Pit packet.
local function guestLink(g)
  local mine, other = BT.MyGuildCfg(), BT.GuildCfgByName(g)
  if not mine or not other or not BT.Network.IsAlly(g) then return false end
  if mine.key == "artissanus" then return BT.ConfiguredCompanyOf(g) == "blacktide" end
  return other.key == "artissanus" and BT.CompanyOf(BT.GuildName()) == "blacktide"
end
local function observed(name)
  local seen = BT.Network and BT.Network.SeenGuildOf
  if not seen then return end
  local g = seen(name)
  if g or not UnitName then return g end
  -- Older Forever observations used "First Last-Last". Only use this
  -- compatibility lookup for games, on a client that splits surnames.
  -- Never shorten an incoming realm-qualified sender.
  local surname = name:match("^[^%s%-]+ ([^%s%-]+)$")
  if not surname then return end
  local first, last = UnitName("player")
  if issecretvalue and (issecretvalue(first) or issecretvalue(last)) then return end
  if type(first) == "string" and type(last) == "string" and last ~= "" and BT.me == first .. " " .. last then
    local legacy = seen(name .. "-" .. surname)
    if legacy then return legacy, true end
  end
end
local function sister(name)
  local g = observed(name)
  if g then return BT.IsSisterGuild(g) or guestLink(g) end
  local officer = BT.Officers and BT.Officers.GuildOf and BT.Officers.GuildOf(name)
  if officer and BT.IsSisterGuild(officer) then return true end
  if name ~= BT.Short(name) then return false end
  if not (BT.Crew and BT.Crew.SisterGuilds and BT.Fleet and BT.Fleet.Member) then return false end
  for _, g in ipairs(BT.Crew.SisterGuilds() or {}) do
    if BT.Fleet.Member(g, name) then return true end
  end
  return false
end
local function member(name)
  return type(name) == "string" and (BT.roster[name] ~= nil or sister(name))
end
G.Member = member
local peers = {}
local function heard(name, browsing)
  if BT.roster[name] and not browsing then return end
  local p = peers[name] or {}
  p.t = now()
  if browsing then p.browsing = p.t end
  peers[name] = p
  BT.Security.Cap(peers, 2000)
end
function G.OnlinePeers()
  local out = {}
  for name, p in pairs(peers) do
    if now() - p.t > 200 then peers[name] = nil
    elseif not BT.roster[name] and member(name) then out[name] = true end
  end
  return out
end
local function company(sender, dist)
  if dist == "GUILD" then return BT.roster[sender] ~= nil end
  if dist ~= "CHANNEL" then return false end
  local C = BT.Comms
  if C.fromChannel ~= "fleet" or C.fromOwn ~= false or not BT.IsSisterGuild(C.fromGuild) then return false end
  -- Fleet.Vouch cannot read the old Forever surname keys. Match an
  -- independent, live game observation to the exact originating guild.
  if C.fromVerified == true then return true end
  local g = observed(sender)
  return g and BT.SameGuild(g, C.fromGuild) or false
end
local function shout(kind, ...)
  BT.Comms.Broadcast(kind, ...)
  if BT.HasSisterGuild and BT.HasSisterGuild() and BT.Comms.Fleet then BT.Comms.Fleet(kind, ...) end
end
local function isHost() return G.mine and BT.IsMe(G.mine.host) end
function G.IsHost() return isHost() and true or false end

-- a hand's played rounds on the wire: "a.b.w,a.b.w"
local function rounds(list)
  local out = {}
  for _, r in ipairs(list or {}) do out[#out + 1] = r[1] .. "." .. r[2] .. "." .. r[3] end
  return table.concat(out, ",")
end
local function readRounds(text,game)
  local out = {}
  for a, b, w in (text or ""):gmatch("(%d+)%.(%d+)%.(%d)") do
    a, b, w = tonumber(a), tonumber(b), tonumber(w)
    if #out < 3 and a >= 1 and a <= deckSize(game) and b >= 1 and b <= deckSize(game) and (w == 1 or w == 2 or game=="bluffhard" and w==0) then out[#out + 1] = { a, b, w } end
  end
  return out
end
G.ReadRounds = readRounds

local function serialize(t, forPlayer)
  local data = ""
  if t.game == "highlow" then
    local parts = {}
    for _, p in ipairs(t.players) do
      parts[#parts + 1] = (t.rolls and t.rolls[p] or 0) .. (t.wait and t.wait[p] and "w" or "")
    end
    data = table.concat(parts, ",")
  elseif t.game == "deadhand" and t.hands then
    local parts = {}
    for i, hand in ipairs(t.hands) do
      parts[i] = (t.status == "done" or t.players[i] == forPlayer) and table.concat(hand, ".") or tostring(hand[1])
    end
    parts[3], parts[4] = tostring(#(t.deck or {})), tostring(t.discard or 0)   -- the shoe and the discards: counts only
    data = table.concat(parts, ";")
  elseif t.game == "ttt" then data = t.board or ""
  elseif R.IsBluff(t.game) and t.score then
    local mine = forPlayer == t.players[2] and 2 or 1
    local lh, lr = t.lastHand, t.lastRound
    data = table.concat({ t.score[1], t.score[2], t.worth or 1, t.pending and t.pending.by or 0, t.pending and t.pending.to or 0,
      t.raiseRight or 0, table.concat(t.rounds or {}, "."), table.concat(t.hands and t.hands[mine] or {}, "."),
      t.cards and t.cards[1] or 0, t.cards and t.cards[2] or 0,
      lh and (lh.winner .. "." .. lh.points .. "." .. lh.how) or "", lr and table.concat(lr, ".") or "", t.hand or 0,
      #(t.hands and t.hands[3 - mine] or {}), rounds(t.history), rounds(t.prevHistory) }, ";")
    if t.game=="bluffhard" then
      data=data..";"..(t.pending and t.pending.env or t.envDone and 1 or 0)..";"..(t.envResult or "")
    end
  elseif t.game == "deathroll" and t.lastRoll then data = t.lastRoll.who .. "," .. t.lastRoll.value end
  local result = t.status == "done" and ((t.winner or "") .. "," .. (t.loser or "") .. "," .. (t.owed or 0)) or ""
  local scores = {}
  for i,p in ipairs(t.players) do scores[i] = (t.wins or {})[p] or 0 end
  return t.id, t.game, t.status, tostring(t.stake or 0), tostring(t.turn or 0), tostring(t.max or 0),
    table.concat(t.players, ","), data, result, tostring(t.goal or 1), table.concat(scores), tostring(t.round or 0)
end
local function announce(t, to)
  local function send(...)
    if to then BT.Comms.Whisper(BT.WhisperTarget(to), "GPO", ...)
    else shout("GPO", ...) end
  end
  send(t.id, t.game, t.host, tostring(t.stake or 0), tostring(#t.players), tostring(GAME[t.game].max), t.status, tostring(t.goal or 1))
end
local function guestTables(t, close)
  local disconnected = BT.Comms.FleetId and not BT.Comms.FleetId()
  local targets = G.OnlinePeers()
  -- A recent GPQ identifies an active viewer. Reach them directly even
  -- when a busy Company channel cannot send another announcement yet.
  for name, p in pairs(peers) do
    if p.browsing and now() - p.browsing < 45 and member(name) then
      t.direct = t.direct or {}
      t.direct[name], targets[name] = true, true
    end
  end
  for name in pairs(targets) do
    local g, legacy = observed(name)
    if disconnected or legacy or (t.direct and t.direct[name]) or (g and guestLink(g)) then
      if close then BT.Comms.Whisper(BT.WhisperTarget(name), "GPC", t.id)
      else announce(t, name) end
    end
  end
end
local function refreshOpenTable(t, retry)
  if G.mine ~= t or not isHost() or t.status ~= "open" or t.practice or not BT.InGuild() then return end
  announce(t)
  if retry then guestTables(t) end
  BT.After(20, function() refreshOpenTable(t, false) end)
end
BT.Comms.On("GPH", function(sender, dist, key, ...)
  if dist ~= "CHANNEL" or BT.Comms.fromChannel ~= "lobby" or key ~= "-" or select("#", ...) ~= 0
    or BT.roster[sender] or BT.IsMe(sender) or not BT.Security.Budget("gph:" .. sender, 6, 60) then return end
  heard(sender)
  -- A verified player can ask before the Company channel is ready.
  -- Reply privately and keep that player updated until the table closes.
  if isHost() and not G.mine.practice and G.mine.status == "open" and member(sender) then
    G.mine.direct = G.mine.direct or {}
    G.mine.direct[sender] = true
    announce(G.mine, sender)
  end
end)
local lastPresence
local function presence()
  if not BT.Comms.PitPresence or not BT.InGuild() or (lastPresence and now() - lastPresence < 15) then return end
  local cfg = BT.MyGuildCfg()
  if cfg and (cfg.key == "artissanus" or BT.CompanyOf(BT.GuildName())) then
    lastPresence = now()
    BT.Comms.PitPresence()
  end
end
BT.On("PLAYER_LOGIN", function()
  BT.After(18, presence)
  C_Timer.NewTicker(90, presence)
end)
local botTurn
local function share(t)
  if t.practice then changed(); botTurn(t) return end
  local a = G.tables[t.id]
  if a then a.n, a.status, a.at = #t.players, t.status, now() end
  for _, p in ipairs(t.players) do
    if not BT.IsMe(p) then BT.Comms.Whisper(BT.WhisperTarget(p), "GPS", serialize(t, p)) end
  end
  -- A move changes the players' private state, not the lobby listing.
  local state = t.status .. #t.players
  if t.guestState ~= state then
    t.guestState = state
    announce(t)
    guestTables(t)
  end
  changed()
end

function G.Open(game, stake, goal)
  if not GAME[game] or G.mine or not BT.InGuild() then return false end
  local me = BT.me or "?"
  local t = { id = string.format("%x", now()) .. BT.Clip((me:gsub("[%s%^,]", "")), 6), game = game, host = me,
    goal = target(goal, game), stake = math.max(0, math.floor(tonumber(stake) or 0)), players = { me }, status = "open" }
  G.mine = t
  G.tables[t.id] = { id = t.id, game = game, host = me, goal = t.goal, stake = t.stake, n = 1, max = GAME[game].max, status = "open", at = now() }
  share(t)
  if BT.After then BT.After(2, function() refreshOpenTable(t, true) end) end
  return t
end
-- ---------------------------------------------------------------------------
--  Practice: me against the bot
-- ---------------------------------------------------------------------------
local Bot = {}
G.Bot = Bot
-- tic-tac-toe: win, else block, else the centre, a corner, any cell
function Bot.Cell(board, mark)
  local other = mark == "X" and "O" or "X"
  for _, want in ipairs({ mark, other }) do
    for _, l in ipairs(LINES) do
      local n, free = 0, nil
      for _, i in ipairs(l) do
        local c = board:sub(i, i)
        if c == want then n = n + 1 elseif c == "-" then free = i end
      end
      if n == 2 and free then return free end
    end
  end
  if board:sub(5, 5) == "-" then return 5 end
  local open = {}
  for _, i in ipairs({ 1, 3, 7, 9 }) do if board:sub(i, i) == "-" then open[#open + 1] = i end end
  if #open == 0 then for i = 1, 9 do if board:sub(i, i) == "-" then open[#open + 1] = i end end end
  return open[math.random(#open)]
end
-- Bluff: the strength of its hand (0..1), from its cards and the rounds won
local function strength(t, me)
  local hand, sum = t.hands[me], 0
  for _, c in ipairs(hand) do sum = sum + R.Rank(c,t.game) end
  local avg = #hand > 0 and sum / #hand / 14 or 0
  local won, lost = 0, 0
  for _, r in ipairs(t.rounds) do if r == me then won = won + 1 elseif r~=0 then lost = lost + 1 end end
  return math.max(0, math.min(1, avg + won * .25 - lost * .25))
end
function Bot.Bluff(t, me, rng)
  rng = rng or math.random
  if t.game=="bluffhard" then
    if t.pending and t.pending.env then return countHand(t,me)>=24 and R.CALL or R.FOLD end
    if R.CanBid(t,me,R.ENV) and countHand(t,me)>=26 then return R.ENV end
  end
  local s = strength(t, me)
  if t.pending then
    if s > .75 and t.pending.to < 4 then return R.RERAISE end
    if s > .45 or rng() < .25 then return R.CALL end
    return R.FOLD
  end
  -- raise when strong, and now and then with nothing (it lies too)
  if t.worth < 4 and (not t.raiseRight or t.raiseRight == me) and (s > .7 or rng() < .12) and rng() < .6 then
    return R.RAISE
  end
  local hand, theirs = t.hands[me], t.cards[3 - me]
  table.sort(hand, function(a, b) return R.Beats(b, a,t.game) end)        -- lowest first
  if theirs then
    for _, c in ipairs(hand) do if R.Beats(c, theirs,t.game) then return c end end
    return hand[1]                                                  -- can't win it: the lowest
  end
  return hand[#hand]                                                -- leading: the highest
end
function Bot.Move(t, who)
  if t.game == "deadhand" then return R.Total(t.hands[t.turn]) < 17 and 1 or 2 end
  if t.game == "deathroll" or t.game == "highlow" then return math.random(t.max) end
  if t.game == "ttt" then return Bot.Cell(t.board, t.players[1] == who and "X" or "O") end
  if R.IsBluff(t.game) then return Bot.Bluff(t, t.players[1] == who and 1 or 2) end
end
local function botDue(t)
  if not t.practice or t.status ~= "play" then return false end
  if t.game == "highlow" then return t.wait[t.bot] and not t.rolls[t.bot] end
  return t.players[t.turn] == t.bot
end
botTurn = function(t)
  if not botDue(t) or t.botWaiting then return end
  t.botWaiting = true
  local function go()
    t.botWaiting = nil
    if G.mine ~= t or not botDue(t) then return end
    if R.Move(t, t.bot, Bot.Move(t, t.bot)) then share(t) end
  end
  if C_Timer and C_Timer.After then C_Timer.After(0.7 + math.random() * 0.8, go) else go() end
end
function G.Practice(game, goal)
  if not GAME[game] or G.mine then return false end
  local me, bot = BT.me or "?", L.gp_bot
  G.practiceN = (G.practiceN or 0) + 1
  local t = { id = "practice" .. G.practiceN, game = game, host = me, stake = 0, players = { me, bot }, bot = bot,
    status = "open", goal = target(goal, game), practice = true }
  G.mine = t
  R.Start(t)
  share(t)
  return t
end
function G.IsPractice() return G.mine and G.mine.practice or false end

local function retryOnCompany(name, kind, ...)
  if BT.roster[name] or not BT.HasSisterGuild() or not BT.Comms.Fleet then return end
  local g = observed(name)
  if g and not BT.IsSisterGuild(g) then return end
  if member(name) then BT.Comms.Fleet("GPV", name, kind, ...) end
end
local function feedback(t, key, name)
  local text = BT.Lf(key, BT.PlayerTag(name, { noLevel = true }))
  BT.Print(text)
  if t and t == G.mine then
    G.log = G.log or {}
    G.log[#G.log + 1] = text
    changed()
  end
end
local inviteSerial = 0
function G.Invite(name)
  local t = G.mine
  if not isHost() or t.practice or t.status ~= "open" or not member(name) or BT.IsMe(name) then return false end
  inviteSerial = inviteSerial + 1
  local token = tostring(inviteSerial)
  t.sent = t.sent or {}
  t.sent[name] = { token = token }
  feedback(t, "gp_inviting", name)
  BT.Comms.Whisper(BT.WhisperTarget(name), "GPI", t.id, t.game, tostring(t.stake or 0), tostring(t.goal or 1), token)
  local function pending()
    local p = t.sent[name]
    return t == G.mine and t.status == "open" and p and p.token == token and not p.answer
  end
  if BT.After then
    BT.After(1, function()
      if pending() then retryOnCompany(name, "GPI", t.id, t.game, tostring(t.stake or 0), tostring(t.goal or 1), token) end
    end)
    BT.After(4, function()
      if pending() and member(name) then
        BT.Comms.Whisper(BT.WhisperTarget(name), "GPI", t.id, t.game, tostring(t.stake or 0), tostring(t.goal or 1), token)
      end
    end)
    BT.After(15, function() if pending() then feedback(t, "gp_unconfirmed", name) end end)
  end
  return true
end
function G.Join(id)
  local a = G.tables[id]
  if not a or G.mine or a.status ~= "open" or not member(a.host) then return false end
  G.joining, G.joinHost, G.invites[id] = id, a.host, nil
  changed()
  BT.Comms.Whisper(BT.WhisperTarget(a.host), "GPJ", id)
  if BT.After then
    BT.After(3, function()
      if G.joining == id and not G.mine then retryOnCompany(a.host, "GPJ", id) end
    end)
    BT.After(15, function()
      if G.joining == id and not G.mine then
        G.joining, G.joinHost = nil, nil
        BT.Print(L.gp_join_failed)
      end
    end)
  end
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
  if t.practice then
  elseif isHost() then
    shout("GPC", t.id)
    guestTables(t, true)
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
  if #t.players < 2 then return false end
  if t.complete then t.wins, t.round = {}, 0 end
  t.complete, t.stood = nil, nil
  t.status, t.winner, t.loser, t.owed, t.line, t.lastRoll, t.reroll = "open", nil, nil, nil, nil, nil, nil
  return G.Start()
end

-- my move: a roll (with the game's /roll) or a cell
local pendingRoll, move
function G.Roll()
  local t = G.mine
  local max = t and R.RollRange(t, BT.me)
  if not max then return false end
  if t.practice then return move(math.random(max)) end   -- (no /roll in the chat)
  pendingRoll = { id = t.id, max = max, at = GetTime and GetTime() or 0 }
  if RandomRoll then RandomRoll(1, max) end
  return true
end
move = function(value)
  local t = G.mine
  if not t then return false end
  if isHost() then
    if R.Move(t, BT.me, value) then share(t) return true end
    return false
  end
  BT.Comms.Whisper(BT.WhisperTarget(t.host), "GPM", t.id, tostring(value))
  return true
end
function G.DrawCard(stand)
  local t = G.mine
  if not t or t.game ~= "deadhand" or t.status ~= "play" or not BT.IsMe(t.players[t.turn]) then return false end
  return move(stand and 2 or 1)
end
function G.Cell(i)
  local t = G.mine
  if not t or t.game ~= "ttt" or t.status ~= "play" or t.players[t.turn] ~= BT.me then return false end
  return move(i)
end
function G.Bluff(value)
  local t = G.mine
  if not t or not R.IsBluff(t.game) or t.status ~= "play" or not BT.IsMe(t.players[t.turn] or "") then return false end
  return move(value)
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
BT.Comms.On("GPO", function(sender, dist, gk, id, game, host, stake, n, max, status, goal)
  if dist == "WHISPER" then
    if not guildSender(sender, dist, "WHISPER") then return end
  elseif not guildSender(sender, dist, "GUILD") then return end
  if not GAME[game] or BT.Short(sender) ~= BT.Short(clean(host)) then return end
  id = clean(id, 24)
  if status ~= "open" and status ~= "play" and status ~= "done" then return end
  heard(sender)
  G.tables[id] = { id = id, game = game, host = sender, goal = target(goal, game), stake = math.max(0, tonumber(stake) or 0),
    n = math.max(0, math.min(10, tonumber(n) or 0)), max = GAME[game].max, status = status, at = now() }
  if status ~= "open" or G.tables[id].n >= GAME[game].max then G.invites[id] = nil end
  changed()
end)
BT.Comms.On("GPC", function(sender, dist, gk, id)
  if not (company(sender, dist) or (dist == "WHISPER" and member(sender))) then return end
  local a = G.tables[id]
  if a and a.host == sender then
    G.tables[id], G.invites[id] = nil, nil
    if G.joining == id then G.joining, G.joinHost = nil, nil end
  end
  if G.mine and G.mine.id == id and G.mine.host == sender then
    G.mine = nil
    BT.Print(L.gp_closed)
  end
  changed()
end)
BT.Comms.On("GPQ", function(sender, dist)
  if not guildSender(sender, dist, "GUILD") then return end
  heard(sender, true)
  if isHost() and not G.mine.practice then
    if member(sender) then announce(G.mine, sender) end
    announce(G.mine)
  end
end)
local function seat(sender, id)
  local t, who = G.mine, sender
  if not isHost() or t.practice or t.id ~= id or t.status ~= "open" then return end
  if t.sent then t.sent[who] = nil end
  for _, p in ipairs(t.players) do if p == who then share(t) return end end
  if #t.players >= GAME[t.game].max then return end
  t.players[#t.players + 1] = who
  BT.Print(BT.Lf("gp_joined", BT.PlayerTag(who, { noLevel = true })))
  share(t)
end
BT.Comms.On("GPJ", function(sender, dist, gk, id)
  if guildSender(sender, dist, "WHISPER") then seat(sender, id) end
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
local function receipt(inv, answer)
  if not inv.token then return end
  if inv.channel then retryOnCompany(inv.host, "GPA", inv.id, inv.token, answer)
  else BT.Comms.Whisper(BT.WhisperTarget(inv.host), "GPA", inv.id, inv.token, answer) end
end
local INVITE_TTL = 120
local function available(inv)
  local a = G.tables[inv.id]
  return a and a.host == inv.host and a.game == inv.game and a.status == "open" and a.n < a.max
    and now() - inv.at <= INVITE_TTL
end
function G.PendingInvites()
  local out = {}
  for _, inv in pairs(G.invites) do
    if not inv.declined and available(inv) then out[#out + 1] = inv end
  end
  table.sort(out, function(a, b)
    if a.at == b.at then return a.host < b.host end
    return a.at > b.at
  end)
  return out
end
function G.AnswerInvite(inv, accept, leaveTable)
  if not inv or G.invites[inv.id] ~= inv or inv.declined then return false end
  if not available(inv) or not member(inv.host) then return false end
  if accept then
    if G.mine then
      -- A delayed click must never close a different table or forfeit a game.
      if G.mine ~= leaveTable or G.mine.status ~= "open" then return false end
      G.Leave()
    end
    return G.Join(inv.id)
  end
  inv.declined = true
  receipt(inv, "no")
  changed()
  return true
end
local function invitation(sender, channel, id, game, stake, goal, token)
  if not GAME[game] or not id or id == "" or clean(id, 24) ~= id then return end
  if token and (#token > 10 or not token:match("^%d+$")) then return end
  local a, old = G.tables[id], G.invites[id]
  if a and (a.host ~= sender or a.game ~= game or a.status ~= "open" or a.n >= a.max) then return end
  if G.mine and G.mine.id == id or G.joining == id then return end
  if old and old.host == sender and old.token == token and now() - old.at <= INVITE_TTL then
    old.channel = old.channel or channel
    receipt(old, old.declined and "no" or "seen")
    return
  end
  if not BT.Security.Budget("gp-invite:" .. sender, 4, 60) then return end
  local inv = { id = id, host = sender, game = game, at = now(), token = token, channel = channel }
  G.invites[id] = inv
  G.tables[id] = a or { id = id, game = game, host = sender, goal = target(goal, game),
    stake = math.max(0, tonumber(stake) or 0), n = 1, max = GAME[game].max, status = "open", at = now() }
  heard(sender)
  receipt(inv, "seen")
  local text = BT.Lf("gp_invite_msg", BT.PlayerTag(sender, { noLevel = true }), L["gp_game_" .. game])
  BT.Print(text)
  changed()
  if G.ShowInvite and (not G.mine or G.mine.status == "open") then G.ShowInvite(inv, text) end
end
local function received(sender, id, token, answer)
  local t = G.mine
  local p = t and t.sent and t.sent[sender]
  if not p or t.id ~= id or t.status ~= "open" or p.token ~= token then return end
  if (answer ~= "seen" and answer ~= "no") or p.answer == answer or p.answer == "no" then return end
  p.answer = answer
  feedback(t, answer == "no" and "gp_declined" or "gp_invited", sender)
end
BT.Comms.On("GPI", function(sender, dist, gk, ...)
  if guildSender(sender, dist, "WHISPER") then invitation(sender, false, ...) end
end)
BT.Comms.On("GPA", function(sender, dist, gk, ...)
  if guildSender(sender, dist, "WHISPER") then received(sender, ...) end
end)
BT.Comms.On("GPV", function(sender, dist, gk, to, kind, ...)
  if dist ~= "CHANNEL" or to ~= BT.me or not guildSender(sender, dist, "GUILD") or not member(sender) then return end
  if kind == "GPI" then invitation(sender, true, ...)
  elseif kind == "GPA" then received(sender, ...)
  elseif kind == "GPJ" then seat(sender, ...) end
end)
BT.Comms.On("GPM", function(sender, dist, gk, id, value)
  if not guildSender(sender, dist, "WHISPER") then return end
  local t = G.mine
  if not isHost() or t.id ~= id then return end
  if R.Move(t, sender, value) then share(t) end
end)
BT.Comms.On("GPS", function(sender, dist, gk, id, game, status, stake, turn, max, players, data, result, goal, scores, round)
  if not guildSender(sender, dist, "WHISPER") or not GAME[game] or isHost() then return end
  local host = sender
  if G.mine and (G.mine.id ~= id or G.mine.host ~= host) then return end
  if not G.mine and (G.joining ~= id or G.joinHost ~= host) then return end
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
  t.goal, t.wins, t.round = target(goal, game), {}, tonumber(round) or 0
  for i,p in ipairs(list) do t.wins[p] = tonumber((scores or ""):sub(i,i)) or 0 end
  if game == "deadhand" then
    t.hands = { {}, {} }
    local a,b,left,gone = (data or ""):match("^([%d.]+);([%d.]+);?(%d*);?(%d*)$")
    t.deckCount, t.discard = math.min(52, tonumber(left) or 0), math.min(52, tonumber(gone) or 0)
    if status ~= "open" and not a then return end
    for i,part in ipairs({a,b}) do
      for card in part:gmatch("%d+") do
        local c = tonumber(card)
        if c < 1 or c > 52 or #t.hands[i] >= 12 then return end
        table.insert(t.hands[i], c)
      end
    end
  elseif game == "highlow" then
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
  elseif R.IsBluff(game) then
    local f = {}
    for part in ((data or "") .. ";"):gmatch("([^;]*);") do f[#f + 1] = part end
    local function nums(text, max)
      local out = {}
      for n in (text or ""):gmatch("%d+") do
        n = tonumber(n)
        if n >= (max==2 and game=="bluffhard" and 0 or 1) and n <= max and #out < 3 then out[#out + 1] = n end
      end
      return out
    end
    local mine = BT.IsMe(list[2] or "") and 2 or 1
    t.score = { math.min(99, tonumber(f[1]) or 0), math.min(99, tonumber(f[2]) or 0) }
    t.worth = math.max(1, math.min(4, tonumber(f[3]) or 1))
    local by, to = tonumber(f[4]) or 0, tonumber(f[5]) or 0
    t.pending = (by == 1 or by == 2) and to >= 2 and to <= 4 and { by = by, to = to } or nil
    t.raiseRight = (tonumber(f[6]) == 1 or tonumber(f[6]) == 2) and tonumber(f[6]) or nil
    if game=="bluffhard" then
      local env=tonumber(f[17])
      t.envDone=env==1
      t.envResult=(f[18] or ""):match("^[12]%.%d%d?$")
      if (env==105 or env==106 or env==107) and (by==1 or by==2) and to>=1 and to<=30 then
        t.pending={env=env,by=by,to=to}
      end
    end
    t.rounds = nums(f[7], 2)
    t.hands = {}
    t.hands[mine] = nums(f[8], deckSize(game))
    t.cards = {}
    for i = 1, 2 do local c = tonumber(f[8 + i]); if c and c >= 1 and c <= deckSize(game) and c==math.floor(c) then t.cards[i] = c end end
    local w, pts, how = (f[11] or ""):match("^(%d)%.(%d)%.(%a+)$")
    if w then t.lastHand = { winner = tonumber(w), points = tonumber(pts), how = how } end
    local a, b, rw = (f[12] or ""):match("^(%d+)%.(%d+)%.(%d)$")
    if a and tonumber(a)>=1 and tonumber(a)<=deckSize(game) and tonumber(b)>=1 and tonumber(b)<=deckSize(game) then t.lastRound = { tonumber(a), tonumber(b), tonumber(rw) } end
    t.hand = tonumber(f[13]) or 0
    t.otherCards = math.min(3, tonumber(f[14]) or 0)
    t.history, t.prevHistory = readRounds(f[15],game), readRounds(f[16],game)
  end
  if status == "done" then
    local w, l, o = (result or ""):match("^(.-),(.-),(%d+)$")
    t.winner, t.loser, t.owed = w ~= "" and w or nil, l ~= "" and l or nil, tonumber(o) or 0
  end
  t.complete = t.winner and (t.wins[t.winner] or 0) >= t.goal or false
  if not scores and t.winner then t.complete = true end
  G.mine, G.joining, G.joinHost = t, nil, nil
  changed()
end)

-- Crew replaces the members table only after a complete, trusted sync.
-- Repeat discovery when that happens or when the Company channel connects.
local rosterSeen, channelSeen, lastQuery = setmetatable({}, { __mode = "v" }), nil, nil
local function elapsedTime() return GetTime and GetTime() or now() end
local function discoveryChanged()
  local channel = BT.Comms.FleetId and BT.Comms.FleetId()
  local dirty = channel ~= channelSeen
  channelSeen = channel
  if BT.Fleet and BT.Fleet.SisterMembers and BT.Crew and BT.Crew.SisterGuilds then
    for _, g in ipairs(BT.Crew.SisterGuilds()) do
      local members = BT.Fleet.SisterMembers(g)
      if members ~= rosterSeen[g] then dirty = true end
      rosterSeen[g] = members
    end
  end
  return dirty
end
function G.RefreshDiscovery()
  if not G.mine and (not lastQuery or elapsedTime() - lastQuery >= 30) then
    G.Query()
  elseif discoveryChanged() then
    if isHost() and G.mine.status == "open" and not G.mine.practice then announce(G.mine)
    elseif not G.mine then G.Query() end
  end
end
function G.ExpireTables()
  local dirty = false
  for id, inv in pairs(G.invites) do
    if not available(inv) then G.invites[id], dirty = nil, true end
  end
  for id, a in pairs(G.tables) do
    if now() - (a.at or 0) > 600 and not (G.mine and G.mine.id == id) then G.tables[id], dirty = nil, true end
  end
  if dirty then changed() end
end
local ticker = C_Timer and C_Timer.NewTicker and C_Timer.NewTicker(1, function()
  if G.IsVisible and G.IsVisible() then G.RefreshDiscovery() end
  if isHost() and R.Timeout(G.mine, now()) then share(G.mine) end
  G.ExpireTables()
end)
G.ticker = ticker

function G.Query()
  lastQuery = elapsedTime()
  discoveryChanged()
  if BT.Crew and BT.Crew.Ask then BT.Crew.Ask() end
  presence()
  if BT.InGuild and BT.InGuild() and BT.Comms.Broadcast then shout("GPQ") end
end
function G.OpenTables()
  local out = {}
  for _, a in pairs(G.tables) do if a.status ~= "done" then out[#out + 1] = a end end
  table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
  return out
end

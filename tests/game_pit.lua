-- Game Pit (the real GamePit.lua): the three games' rules, reading my own
-- /roll in any range and language, and a whole game between two clients
-- (a host and a guest) talking through fake guild and whisper channels.
local clock = 1800000000
local oldRoll, oldRandom, oldTimer = RANDOM_ROLL_RESULT, RandomRoll, C_Timer
C_Timer = nil
local clients = {}
local function client(name)
  local c = { name = name, handlers = {}, events = {}, prints = {} }
  c.BT = {
    L = setmetatable({}, { __index = function(_, k) return k end }),
    Lf = function(k, ...) local t = { k }; for _, v in ipairs({ ... }) do t[#t + 1] = tostring(v) end; return table.concat(t, ":") end,
    Now = function() return clock end,
    Clip = function(s, n) return s:sub(1, n) end,
    Short = function(n) return n end,
    IsMe = function(n) return n == name end,
    InGuild = function() return true end,
    WhisperTarget = function(n) return n end,
    PlayerTag = function(n) return n end,
    Print = function(s) c.prints[#c.prints + 1] = s end,
    me = name,
    roster = name == "Tidal" and { Tidal = {} } or { Host = {}, Guest = {}, Third = {} },
    HasSisterGuild = function() return true end,
    IsSisterGuild = function(g) return g == (name == "Tidal" and "Blacktide" or "The Tide Rises") end,
    Crew = { SisterGuilds = function() return { name == "Tidal" and "Blacktide" or "The Tide Rises" } end },
    Fleet = { Member = function(_, n) if name == "Tidal" then return n == "Host" or n == "Guest" end return n == "Tidal" end },
    Security = { Budget = function() return true end, Cap = function() end },
    On = function(e, f) c.events[e] = f end,
  }
  c.BT.Comms = {
    On = function(kind, f) c.handlers[kind] = f end,
    Broadcast = function(kind, ...)
      for _, o in pairs(clients) do if o ~= c and o.handlers[kind] then o.handlers[kind](name, "GUILD", "k", ...) end end
    end,
    -- the Company's channel: the other guild's clients get it verified as that guild
    Fleet = function(kind, ...)
      for _, o in pairs(clients) do
        if o ~= c and o.handlers[kind] then
          local C = o.BT.Comms
          C.fromChannel, C.fromVerified, C.fromOwn = "fleet", true, (name == "Tidal") == (o.name == "Tidal")
          C.fromGuild = name == "Tidal" and "The Tide Rises" or "Blacktide"
          o.handlers[kind](name, "CHANNEL", "k", ...)
          C.fromChannel = nil
        end
      end
    end,
    Whisper = function(to, kind, ...)
      local o = clients[to]
      if o and o.handlers[kind] then o.handlers[kind](name, "WHISPER", "k", ...) end
    end,
  }
  assert(loadfile("Truco.lua"))("Blacktide", c.BT)
  assert(loadfile("GamePit.lua"))("Blacktide", c.BT)
  c.G = c.BT.GamePit
  clients[name] = c
  return c
end
local host, guest = client("Host"), client("Guest")
local R = host.G.Rules
local function test(ok, label) check(ok, "game pit: " .. label) end

-- reading my own /roll, whatever its range, in English and in Spanish
RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
local who, v, lo, hi = host.G.ParseRoll("Host rolls 523 (1-1000)")
test(who == "Host" and v == 523 and lo == 1 and hi == 1000, "an English /roll of any range")
RANDOM_ROLL_RESULT = "%1$s tira %2$d (%3$d-%4$d)"
who, v, lo, hi = host.G.ParseRoll("Lakhae Sunblight tira 7 (1-847)")
test(who == "Lakhae Sunblight" and v == 7 and hi == 847, "a Spanish /roll with numbered slots and a surname")
test(host.G.ParseRoll("Host says hi") == nil, "anything else is not a roll")

-- Death Roll
local t = { game = "deathroll", status = "open", players = { "A", "B", "C" }, stake = 50000 }
test(R.Start(t) and t.max == 1000 and t.turn == 1, "starts at 1-1000 with the first player")
test(not R.Move(t, "B", 500), "only the player whose turn it is")
test(not R.Move(t, "A", 1001), "never above the range")
test(R.Move(t, "A", 600) and t.max == 600 and t.turn == 2, "the next roll goes to the last result")
test(R.Move(t, "B", 40) and t.max == 40 and t.turn == 3, "and on")
test(R.Move(t, "C", 1) and t.status == "done" and t.loser == "C" and t.winner == "B" and t.owed == 50000, "a 1 loses; the one who rolled before wins the stake")

-- High / Low
t = { game = "highlow", status = "open", players = { "A", "B", "C" }, stake = 0 }
R.Start(t)
test(t.max == 100 and R.RollRange(t, "A") == 100, "no stake: 1-100")
R.Move(t, "A", 50); R.Move(t, "B", 50); R.Move(t, "C", 90)
test(t.status == "play" and t.reroll and t.wait.A and t.wait.B and not t.wait.C and t.rolls.C == 90, "a tie at the bottom: only the tied roll again")
test(not R.Move(t, "C", 10), "the others don't roll again")
R.Move(t, "A", 20); R.Move(t, "B", 70)
test(t.status == "done" and t.winner == "C" and t.loser == "A" and t.owed == 0, "highest wins, lowest loses")
t = { game = "highlow", status = "open", players = { "A", "B" }, stake = 250000 }
R.Start(t)
test(t.max == 25, "with a stake: 1 to the stake in gold")
R.Move(t, "A", 20); R.Move(t, "B", 5)
test(t.winner == "A" and t.loser == "B" and t.owed == 150000, "the lowest owes the difference")

-- Tic-tac-toe
t = { game = "ttt", status = "open", players = { "X1", "O1" }, stake = 10000 }
R.Start(t)
test(not R.Move(t, "O1", 5) and R.Move(t, "X1", 5) and not R.Move(t, "O1", 5), "turns, and a taken cell can't be played")
R.Move(t, "O1", 1); R.Move(t, "X1", 3); R.Move(t, "O1", 2)
test(R.Move(t, "X1", 7) and t.status == "done" and t.winner == "X1" and t.loser == "O1", "three in a row wins")
t = { game = "ttt", status = "open", players = { "X1", "O1" }, stake = 0 }
R.Start(t)
for _, m in ipairs({ { "X1", 1 }, { "O1", 2 }, { "X1", 3 }, { "O1", 5 }, { "X1", 4 }, { "O1", 6 }, { "X1", 8 }, { "O1", 7 }, { "X1", 9 } }) do R.Move(t, m[1], m[2]) end
test(t.status == "done" and t.winner == nil, "a full board with no line is a draw")

for _,stake in ipairs({1000,2500,5000,7500,10000}) do
  local h={game="highlow",status="open",players={"A","B"},stake=stake}
  test(R.Start(h) and h.max==stake/100, "roll in silver up to one gold")
  R.Move(h,"A",1)
  R.Move(h,"B",h.max)
  test(h.owed==stake-100, "difference in silver")
end
test(R.Total({1,14,9})==21 and R.Total({13,12,1})==21,"soft aces and faces")
local d={game="deadhand",status="open",players={"A","B"},stake=5000}
R.Start(d)
d.hands={{1,10},{12,14}}
test(not R.Move(d,"B",1) and not R.Move(d,"A",1),"turn and 21 enforced")
test(R.Move(d,"A",2) and R.Move(d,"B",2) and not d.winner and d.owed==0,"push")
-- a slow player gives up
t = { game = "deathroll", status = "open", players = { "A", "B" } }
R.Start(t)
test(not R.Timeout(t, clock + 30) and R.Timeout(t, clock + 91) and t.loser == "A" and t.winner == "B", "after 90 seconds the turn is lost")

local match = host.G.Open("deadhand",5000,3)
test(guest.G.tables[match.id].goal==3 and guest.G.Join(match.id) and host.G.Start(),"series announced")
for i=1,3 do
  test(#guest.G.mine.hands[1]==1 and #guest.G.mine.hands[2]==2,"only one rival card transmitted")
  match.hands={{1,10},{2,4}}
  if match.turn==1 then host.G.DrawCard(true); guest.G.DrawCard(true)
  else guest.G.DrawCard(true); host.G.DrawCard(true) end
  test(guest.G.mine.wins.Host==i and #guest.G.mine.hands[1]==2,"shared score and showdown")
  test(guest.G.mine.owed==(i==3 and 5000 or 0) and guest.G.mine.complete==(i==3),"charge only at match end")
  test(host.G.Again(),"continue or rematch")
end
test(not match.wins.Host and guest.G.mine.wins.Host==0,"rematch clears scores")
host.G.Leave()
-- a whole game between two clients
RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
local rolled
RandomRoll = function(lo2, hi2) rolled = { lo2, hi2 } end
local tbl = host.G.Open("deathroll", 10000)
test(tbl and guest.G.tables[tbl.id] and guest.G.tables[tbl.id].host == "Host", "an open table is announced to the guild")
test(guest.G.Join(tbl.id) and #host.G.mine.players == 2 and guest.G.mine and guest.G.mine.id == tbl.id, "a guildmate sits down and gets the table")
test(not guest.G.Start() and host.G.Start() and guest.G.mine.status == "play", "only the host starts it")
test(host.G.Roll() and rolled[2] == 1000, "the host rolls 1-1000 with the game's /roll")
host.events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", "Host rolls 300 (1-1000)")
test(host.G.mine.max == 300 and guest.G.mine.max == 300 and guest.G.mine.turn == 2, "its result moves the game on for both")
test(guest.G.Roll() and rolled[2] == 300, "the guest rolls 1-300")
guest.events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", "Guest rolls 999 (1-1000)")
test(host.G.mine.max == 300, "a roll in the wrong range is ignored")
guest.events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM", "Guest rolls 1 (1-300)")
test(host.G.mine.status == "done" and guest.G.mine.winner == "Host" and guest.G.mine.loser == "Guest" and guest.G.mine.owed == 10000, "the guest's 1: the host wins, and both see it")
test(host.G.Again() and guest.G.mine.status == "play", "play again")
guest.G.Leave()
test(#host.G.mine.players == 1 and host.G.mine.status == "done", "leaving a game in play is giving up")
host.G.Leave()
test(not host.G.mine and not guest.G.tables[tbl.id], "closing the table tells the guild")

-- the Company: a member of the other guild sees the table and plays
do
  local target = host.G.Open("ttt",0)
  local own = guest.G.Open("highlow",0)
  local prompt
  guest.G.ShowInvite = function(inv) prompt = inv end
  host.G.Invite("Guest")
  test(prompt and guest.G.PendingInvites()[1] == prompt and guest.G.mine == own, "an open host receives an invitation without leaving")
  test(not guest.G.AnswerInvite(prompt,true) and guest.G.mine == own, "leaving requires the specific table shown")
  guest.G.Leave()
  test(guest.G.PendingInvites()[1] == prompt and guest.G.AnswerInvite(prompt,true), "accept later after closing my own table")
  test(guest.G.mine.id == target.id and #guest.G.PendingInvites()==0, "the inbox clears on joining")
  host.G.Leave()
  clock = clock + 1
  host.G.Open("highlow",0)
  own = guest.G.Open("ttt",0)
  host.G.Invite("Guest")
  test(guest.G.AnswerInvite(prompt,true,own) and guest.G.mine.host=="Host", "switch from an open table in one step")
  host.G.Leave()
  clock = clock + 1
  host.G.Open("ttt",0)
  host.G.Invite("Guest")
  clock = clock + 121
  guest.G.ExpireTables()
  test(#guest.G.PendingInvites()==0 and not guest.G.AnswerInvite(prompt,true), "expired invitation cannot be accepted")
  guest.G.ShowInvite=nil
  host.G.Leave()
end
do
  local oldName = UnitName
  local a, b = client("Ari Vale"), client("Bo Ray")
  local function setup(c, other, guild)
    local bt = c.BT
    bt.roster = { [bt.me] = {} }
    bt.Fleet.Member = function() return false end
    bt.IsSisterGuild = function(g) return g == guild end
    bt.Comms.Fleet = function() end
    bt.Comms.fromChannel = "lobby"
    bt.Network = { SeenGuildOf = function(n) if n == other then return guild end end }
  end
  setup(a, "Bo Ray-Ray", "The Tide Rises")
  setup(b, "Ari Vale-Vale", "Blacktide")
  local function as(c) UnitName = function() return c.name:match("^(%S+) (%S+)$") end end
  as(a)
  a.handlers.GPH(b.name, "CHANNEL", "-")
  test(a.G.OnlinePeers()[b.name] and not a.G.Member("Bo Ray-Other"), "verified old surname binding, no realm alias")
  local function direct(c, other)
    local whisper = c.BT.Comms.Whisper
    c.BT.Comms.Whisper = function(...)
      as(other)
      whisper(...)
      as(c)
    end
  end
  direct(a, b)
  direct(b, a)
  local t = a.G.Open("ttt", 0)
  as(b)
  test(b.G.tables[t.id] and b.G.OnlinePeers()[a.name], "two old observations, no shared roster: table and invite list")
  test(b.G.Join(t.id) and #a.G.mine.players == 2, "verified players with surnames can join")
  as(a)
  a.G.Leave()
  UnitName = function() return "Ari Vale", "Other" end
  test(not a.G.Member("Bo Ray"), "a normal realm client never guesses a surname binding")
  clients[a.name], clients[b.name] = nil, nil
  UnitName = oldName
end
local tidal = client("Tidal")
do
  local synced, asked, originalFleet = nil, 0, host.BT.Comms.Fleet
  tidal.BT.Crew.Ask = function() asked = asked + 1 end
  tidal.BT.Fleet.SisterMembers = function() return synced end
  tidal.BT.Fleet.Member = function(_, n) return synced and synced[n] ~= nil end
  host.BT.Comms.Fleet = function() end
  local open = host.G.Open("highlow", 0)
  tidal.G.Query()
  test(asked == 1 and not tidal.G.tables[open.id], "request a roster on open, no unverified table")
  host.BT.Comms.fromChannel = "lobby"
  host.handlers.GPH("Tidal", "CHANNEL", "-")
  test(not tidal.G.tables[open.id], "private discovery also needs proof of membership")
  synced = { Host = { online = false } }
  host.BT.Comms.Fleet = originalFleet
  tidal.G.RefreshDiscovery()
  tidal.G.RefreshDiscovery()
  test(asked == 2 and tidal.G.tables[open.id] and tidal.G.OnlinePeers().Host,
    "late roster triggers one requery and a verified announcement overrides stale offline status")
  tidal.G.tables[open.id] = nil
  host.BT.Comms.Fleet = function() end
  host.BT.Comms.fromChannel = "lobby"
  host.handlers.GPH("Tidal", "CHANNEL", "-")
  test(tidal.G.tables[open.id], "verified sister gets the open table even without the Company channel")
  host.G.Leave()
  test(not tidal.G.tables[open.id], "private discovery also closes the table")
  host.BT.Comms.Fleet = originalFleet
  host.BT.Comms.fromChannel = nil
end
do
  local timers, fleet, whisper = {}, host.BT.Comms.Fleet, host.BT.Comms.Whisper
  host.BT.After = function(s, f) timers[s] = f end
  host.BT.Comms.Fleet = function() end
  tidal.G.Query()
  local direct = host.G.Open("ttt", 0)
  test(tidal.G.tables[direct.id], "a recent lobby viewer gets the opening before the channel is available")
  host.G.Leave()
  clock = clock + 1
  host.BT.Comms.Whisper = function() end
  local lost = host.G.Open("ttt", 0)
  test(not tidal.G.tables[lost.id], "simulated loss of both initial announcements")
  host.BT.Comms.Fleet, host.BT.Comms.Whisper = fleet, whisper
  timers[2]()
  test(tidal.G.tables[lost.id] and not tidal.G.invites[lost.id], "open table retries without an invitation")
  tidal.G.tables[lost.id] = nil
  timers[20]()
  test(tidal.G.tables[lost.id], "an idle open table is rediscovered")
  host.G.Leave()
  timers[20]()
  test(not tidal.G.tables[lost.id], "a scheduled refresh cannot reopen a closed table")
  host.BT.After = nil
end
local ct = host.G.Open("highlow", 0)
test(tidal.G.tables[ct.id] and tidal.G.tables[ct.id].host == "Host", "the other guild sees the table on the Company channel")
do
  local timers, prompts, whisper = {}, 0, host.BT.Comms.Whisper
  host.BT.After = function(s, f) timers[s] = f end
  tidal.G.ShowInvite = function() prompts = prompts + 1 end
  host.BT.Comms.Whisper = function(to, kind, ...) if kind ~= "GPI" then whisper(to, kind, ...) end end
  test(host.G.Invite("Tidal") and not ct.sent.Tidal.answer and prompts == 0, "sending is not a receipt")
  timers[1]()
  local inv = tidal.G.invites[ct.id]
  test(inv and prompts == 1 and ct.sent.Tidal.answer == "seen", "a dropped whisper retries on the private Company channel")
  timers[4]()
  test(prompts == 1, "receipt stops scheduled invitation retries")
  test(not guest.G.invites[ct.id], "only the named player receives the invitation")
  whisper("Tidal", "GPI", ct.id, ct.game, "0", "1", inv.token)
  test(prompts == 1, "late original whisper does not reopen the prompt")
  whisper("Tidal", "GPS", ct.id, ct.game, "open", "0", "0", "0", "Host,Tidal")
  test(not tidal.G.mine, "receipt alone never seats a player")
  test(tidal.G.AnswerInvite(inv, false) and ct.sent.Tidal.answer == "no" and not tidal.G.mine, "decline is acknowledged")
  host.BT.Comms.Whisper = whisper
  test(host.G.Invite("Tidal") and prompts == 2 and ct.sent.Tidal.answer == "seen", "direct invitation acknowledged")
  test(not tidal.G.AnswerInvite(inv, true), "a superseded invitation cannot join")
  test(tidal.G.AnswerInvite(tidal.G.invites[ct.id], true) and #ct.players == 2 and tidal.G.mine.id == ct.id, "accept seats the guest")
  host.BT.After, tidal.G.ShowInvite = nil, nil
end
host.G.Leave()
test(not tidal.G.mine and not tidal.G.tables[ct.id], "and learns it closed")
clients.Tidal = nil

do
  local visitor = client("Visitor")
  local known = { Visitor = "Hidden", Host = "Blacktide" }
  for _, c in ipairs({ host, visitor }) do
    local b = c.BT
    b.Network = { SeenGuildOf = function(n) return known[n] end, IsAlly = function(g) return g ~= "Blocked" end }
    b.GuildCfgByName = function(g) return { key = g == "Hidden" and "artissanus" or g } end
    b.GuildName = function() return known[b.me] end
    b.MyGuildCfg = function() return b.GuildCfgByName(b.GuildName()) end
    b.CompanyOf = function(g) if g == "Blacktide" then return "blacktide" end end
    b.ConfiguredCompanyOf = b.CompanyOf
    b.Security.Cap = function() end
    b.Comms.fromChannel = "lobby"
  end
  visitor.BT.roster = { Visitor = {} }
  visitor.BT.IsSisterGuild = function() return false end
  visitor.BT.HasSisterGuild = function() return false end
  host.handlers.GPH("Unknown", "CHANNEL", "-")
  host.handlers.GPH("Visitor", "CHANNEL", "-")
  visitor.handlers.GPH("Host", "CHANNEL", "-")
  test(not host.G.OnlinePeers().Unknown and host.G.OnlinePeers().Visitor and visitor.G.OnlinePeers().Host,
    "presence needs independent verification in both directions")
  local t = visitor.G.Open("ttt", 0)
  test(host.G.tables[t.id] and visitor.G.Invite("Host") and host.G.invites[t.id], "hidden host advertises and invites privately")
  test(host.G.Join(t.id) and visitor.G.Start() and host.G.mine.status == "play", "hidden host shares the game")
  visitor.G.Leave()
  test(not host.G.mine and not host.G.tables[t.id], "hidden host closes the table")
  known.Visitor = "Blocked"
  test(not host.G.Member("Visitor"), "presence grants no lasting access")
  known.Visitor = "Hidden"
  clock = clock + 201
  test(not host.G.OnlinePeers().Visitor, "presence expires")
  clients.Visitor = nil
  host.BT.Network = nil
end

-- a stranger can't play
local third = client("Stranger")
host.G.Open("ttt", 0)
third.BT.Comms.Whisper("Host", "GPJ", host.G.mine.id)
test(#host.G.mine.players == 1, "only guildmates can sit down")
host.G.Leave()

-- Bluff: the simple Truco
test(R.CardValue(7) == 7 and R.CardValue(17) == 7 and R.CardSuit(7) == "swords" and R.CardSuit(17) == "shields", "cards: 1-10 Swords, 11-20 Shields")
-- the four powers (1 Swords, 1 Shields, 7 Swords, 7 Shields), then by number 10 ... 2
local order = { 1, 11, 7, 17, 10, 9, 8, 6, 5, 4, 3, 2 }
local ordered = true
for i = 1, #order - 1 do ordered = ordered and R.Beats(order[i], order[i + 1]) and not R.Beats(order[i + 1], order[i]) end
test(ordered, "the 1 of Swords is the best card, then the 1 of Shields, the 7s, then 10 down to 2")
test(R.Beats(1, 3) and R.Beats(11, 10) and not R.Beats(14, 11), "the 1s beat everything else")
test(R.Beats(9, 18) and not R.Beats(18, 9) and R.Beats(5, 15) and not R.Beats(15, 5), "on equal cards Swords beats Shields")
test(R.Brava(1) and R.Brava(11) and R.Brava(7) and R.Brava(17) and not R.Brava(3) and not R.Brava(10), "the four best cards")
local function fixed() return 1 end                      -- (a deal with no shuffling: 1,2,3 / 4,5,6 ... after swaps)
t = { game = "bluff", status = "open", players = { "A", "B" }, stake = 20000 }
test(R.Start(t) and t.score[1] == 0 and #t.hands[1] == 3 and #t.hands[2] == 3 and t.turn == 1 and t.worth == 1, "a deal: three cards each, A starts")
local seen = {}
for _, h in ipairs(t.hands) do for _, c in ipairs(h) do seen[c] = (seen[c] or 0) + 1 end end
local unique = true
for _, n in pairs(seen) do if n > 1 then unique = false end end
test(unique, "no card twice")
-- a hand played out by hand-picked cards
t.hands = { { 10, 4, 16 }, { 5, 19, 15 } }
test(not R.Move(t, "B", 9), "only the player whose turn it is")
test(not R.Move(t, "A", 9), "only your own cards")
test(R.Move(t, "A", 4) and t.turn == 2 and R.Move(t, "B", 5) and t.rounds[1] == 2 and t.turn == 2, "the better card takes the round and leads the next")
-- B raises, A re-raises, B calls: the hand is worth 3, and only B may raise again
test(R.Move(t, "B", R.RAISE) and t.pending.to == 2 and t.turn == 1, "Raise: the other answers")
test(not R.Move(t, "A", 10), "no card while a raise waits for an answer")
test(R.Move(t, "A", R.RERAISE) and t.worth == 2 and t.pending.by == 1 and t.pending.to == 3 and t.turn == 2, "Re-raise: accepted, and one more")
test(R.Move(t, "B", R.CALL) and t.worth == 3 and not t.pending and t.raiseRight == 2 and t.turn == 2, "Call: the hand is worth 3, back to B's card")
test(not R.Move(t, "A", R.RAISE), "after a Call only the one who called raises")
test(R.Move(t, "B", 19) and R.Move(t, "A", 10) and t.rounds[2] == 1, "Swords 10 beats Shields 9")
test(R.Move(t, "A", 16) and R.Move(t, "B", 15) and t.score[2] == 0 and t.score[1] == 3 and t.lastHand.winner == 1 and t.lastHand.points == 3,
  "2 of 3 rounds take the hand and its points")
test(t.turn == 2 and t.hand == 2 and #t.hands[1] == 3 and t.worth == 1, "a new hand: the other player starts")
-- a fold gives what the hand was worth before the raise
test(R.Move(t, "B", R.RAISE) and R.Move(t, "A", R.FOLD) and t.score[2] == 1 and t.lastHand.how == "fold", "Fold: the raiser takes the hand's worth before the raise")
-- never past 4
t.worth = 4
test(not R.Move(t, "A", R.RAISE), "a hand is worth 4 at most")
-- the game ends at 15
t.worth, t.score = 2, { 14, 0 }
t.hands, t.cards, t.rounds, t.turn = { { 1, 11, 8 }, { 4, 5, 6 } }, {}, {}, 1
R.Move(t, "A", 1); R.Move(t, "B", 4); R.Move(t, "A", 11); R.Move(t, "B", 5)
test(t.status == "done" and t.winner == "A" and t.loser == "B" and t.owed == 20000, "first to 15 wins the game and the stake")

-- a Bluff table between two clients: each sees only their own cards
local bt = host.G.Open("bluff", 0)
guest.G.Join(bt.id)
host.G.Start()
local hostHand = host.G.mine.hands[1]
local guestView = guest.G.mine
test(guestView.hands[2] and #guestView.hands[2] == 3 and not guestView.hands[1], "the guest gets its own 3 cards and never the host's")
local mineSent = table.concat(guestView.hands[2], ",")
test(mineSent == table.concat(host.G.mine.hands[2], ","), "the guest's cards are the ones the host dealt it")
test(guestView.otherCards == 3, "the guest knows how many cards the host holds")
local first = hostHand[1]
test(host.G.Bluff(first) and guest.G.mine.cards[1] == first and guest.G.mine.turn == 2, "the host plays: the guest sees the card on the table")
test(not host.G.Bluff(hostHand[1]), "not twice in a row")
test(guest.G.Bluff(R.RAISE) and host.G.mine.pending and host.G.mine.pending.by == 2, "the guest raises through the host")
test(host.G.Bluff(R.CALL) and guest.G.mine.worth == 2, "the host calls: worth 2 for both")
host.G.Leave()
do
  local hard=host.G.Open("bluffhard",0)
  guest.G.Join(hard.id)
  host.G.Start()
  hard.hands={{7,6,3},{17,16,4}}
  test(host.G.Bluff(105) and guest.G.mine.pending.env==105 and not guest.G.mine.hands[1],"private side bid")
  guest.G.Bluff(106)
  test(hard.pending.to==5 and host.G.Bluff(102) and hard.score[1]==5 and guest.G.mine.score[1]==5
    and hard.turn==1 and guest.G.mine.envDone,"equal 33 goes to opener and play resumes")
  hard.hands={{40,1,3},{30,2,4}}
  test(host.G.Bluff(40) and guest.G.mine.cards[1]==40 and guest.G.mine.hands[2][1]==30
    and not guest.G.mine.hands[1],"hard table transmits coins and cups without revealing the other hand")
  test(guest.G.Bluff(30) and guest.G.mine.history[1][3]==0 and guest.G.mine.history[1][1]==40,
    "equal face cards tie on both clients")
  host.G.Leave()
end

-- Practice: me against the bot, nothing sent, nothing rolled in the chat
local solo = client("Solo")
local sent = 0
for _, k in ipairs({ "Broadcast", "Fleet", "Whisper" }) do
  local f = solo.BT.Comms[k]
  solo.BT.Comms[k] = function(...) sent = sent + 1; return f(...) end
end
local rolled = 0
RandomRoll = function() rolled = rolled + 1 end
local B = solo.G.Bot
do
  local hard={game="bluffhard"}
  local size
  R.Deal(hard,function(n) size=size or n;return n==40 and 1 or n end)
  test(size==40 and hard.hands[1][1]==40,"hard bluff shuffles all forty cards")
  local game="bluffhard"
  test(R.Rank(37,game)>R.Rank(3,game) and R.Rank(3,game)==R.Rank(33,game)
    and R.Rank(23,game)>R.Rank(2,game) and R.Rank(12,game)==R.Rank(32,game)
    and R.Rank(2,game)>R.Rank(21,game) and R.Rank(21,game)>R.Rank(40,game)
    and R.Rank(17,game)==R.Rank(27,game),"hard hierarchy and ties across suits")
  hard.players={"A","B"};hard.status="play";hard.score={0,0};hard.goal=30;hard.wins={}
  hard.hands={{2,7,3},{12,17,13}}
  test(R.Move(hard,"A",R.RAISE) and R.Move(hard,"B",R.ENV) and R.Move(hard,"A",R.ENV)
    and not R.Move(hard,"B",R.ENV) and R.Move(hard,"B",R.FALTA) and R.Move(hard,"A",R.FOLD)
    and hard.score[2]==4 and hard.pending.to==2 and hard.turn==2,"decline pays previous bid and restores Truco")
  test(R.Move(hard,"B",R.CALL) and not R.Move(hard,"A",R.ENV)
    and R.Move(hard,"A",2) and R.Move(hard,"B",12) and hard.turn==1
    and R.Move(hard,"A",7) and R.Move(hard,"B",17) and hard.score[1]==2,"parda then decisive second")
  hard.score={28,20};hard.hands={{6,7,3},{12,13,14}}
  test(R.Move(hard,"B",R.FALTA) and R.Move(hard,"A",R.CALL) and hard.winner=="A","Falta ends match")
  test(R.CardSuit(21)=="cups" and R.CardSuit(40)=="coins","hard suits")
  test(R.Beats(17,40) and R.Beats(20,30) and R.Beats(30,40) and not R.Beats(40,30),"four-suit order")
end
test(B.Cell("XX-OO----", "O") == 6 and B.Cell("XX-O-----", "O") == 3 and B.Cell("---------", "X") == 5,
  "the bot wins, else blocks, else takes the centre")
for _, game in ipairs({ "deathroll", "highlow", "ttt", "bluff", "deadhand", "bluffhard" }) do
  local t = solo.G.Practice(game)
  test(t and t.practice and t.status == "play" and t.players[2] == "gp_bot", game .. ": a practice table starts at once")
  for _ = 1, 400 do
    if t.status ~= "play" then break end
    if game == "ttt" then
      if t.players[t.turn] == "Solo" then solo.G.Cell(B.Cell(t.board, "X")) end
    elseif game == "bluff" or game == "bluffhard" then
      if t.players[t.turn] == "Solo" then solo.G.Bluff(B.Bluff(t, 1)) end
    elseif game == "deadhand" then solo.G.DrawCard(true)
    else solo.G.Roll() end
  end
  test(t.status == "done", game .. ": the bot plays its moves and the game ends")
  test(solo.G.Again() and (solo.G.mine.status == "play" or (game == "deadhand" and solo.G.mine.winner == "Solo")), game .. ": play again")
  solo.G.Leave()
  test(solo.G.mine == nil, game .. ": leaving ends practice")
end
test(sent == 0 and rolled == 0, "practice sends nothing and rolls nothing in the chat")

RANDOM_ROLL_RESULT, RandomRoll, C_Timer = oldRoll, oldRandom, oldTimer

-- the dice that show a roll (GamePitDice.lua)
do
  local DB = {}
  assert(loadfile("GamePitDice.lua"))("Blacktide", DB)
  local P = DB.GamePitDice.Plan
  -- kind:face, and a "-" on the dice that burst (they don't count)
  local function kinds(plan)
    local k = {}
    if plan.crown then k[1] = "+" .. plan.crown.kind .. ":" .. plan.crown.face end
    for _, x in ipairs(plan.dice) do k[#k + 1] = (x.keep and "" or "-") .. x.kind .. ":" .. x.face end
    return table.concat(k, " ")
  end
  local plan = P(1000, 1000)
  check(kinds(plan) == "+coin:1 d10:0 d10:0 d10:0" and plan.golden, "game pit dice: 1000 is 0 0 0 and a golden 1 in front")
  check(kinds(P(1000, 7)) == "-d10:0 -d10:0 d10:7", "game pit dice: 7 of 1000 - the leading zeros burst")
  check(kinds(P(1000, 205)) == "d10:2 d10:0 d10:5", "game pit dice: a zero inside the number counts")
  plan = P(523, 412)
  check(kinds(plan) == "d6:4 d10:1 d10:2" and plan.dice[1].high == 5, "game pit dice: the first die shrinks with the range (0-5 on a d6)")
  check(kinds(P(187, 99)) == "-coin:0 d10:9 d10:9", "game pit dice: 0-1 on a coin")
  plan = P(100, 100)
  check(kinds(plan) == "+coin:1 d10:0 d10:0" and plan.golden, "game pit dice: 100 is 00, as percentile dice")
  check(kinds(P(20, 13)) == "d20:13" and kinds(P(12, 5)) == "d12:5" and kinds(P(7, 7)) == "d8:7"
    and kinds(P(3, 2)) == "d4:2" and kinds(P(2, 1)) == "coin:1", "game pit dice: small ranges roll one real die")
  -- High / Low: five Spoils d20s, poor to epic; the ones above the roll break, the rest add up to it
  local ok = true
  for v = 1, 100 do
    local hl = DB.GamePitDice.PlanHighLow(100, v)
    local sum, kept = 0, 0
    for i, x in ipairs(hl.dice) do
      if x.keep then sum = sum + x.face; kept = kept + 1; ok = ok and x.face >= 1 and x.face <= 20 and not x.early
      else ok = ok and x.early end
    end
    ok = ok and #hl.dice == 5 and hl.sum and sum == v and kept == math.ceil(v / 20)
  end
  check(ok, "game pit dice: High / Low - the dice left add up to every roll from 1 to 100")
  check(DB.GamePitDice.PlanHighLow(100, 1).dice[5].tex == "amethyst", "game pit dice: the fifth die is the epic one")
  check(kinds(DB.GamePitDice.PlanHighLow(5000, 42)) == "-d6:0 -d10:0 d10:4 d10:2",
    "game pit dice: a gold-stake range rolls digits")
  for _, k in ipairs({ "coin", "d4", "d6", "d8", "d10", "d12", "d20" }) do
    local f = io.open("Media/games/" .. k .. ".tga", "rb")
    check(f ~= nil, "game pit dice: picture of the " .. k)
    if f then f:close() end
  end
end

-- Death Roll's harp: higher the nearer the range gets to 1; our sound files are there
do
  local DB = {}
  assert(loadfile("GamePitDice.lua"))("Blacktide", DB)
  local T = DB.GamePitDice.Tension
  check(T(1000) == 1 and T(1) == 12 and T(100) < T(10) and T(500) <= T(400), "game pit sounds: the harp climbs as the range falls")
  for _, f in ipairs({ "dice_roll", "dice_break", "win", "harp_01", "harp_12" }) do
    local h = io.open("Media/sounds/" .. f .. ".ogg", "rb")
    check(h ~= nil, "game pit sounds: " .. f .. ".ogg")
    if h then h:close() end
  end
end

-- Bluff plays to the table's points; Dead Man's Hand keeps one shoe through a series
do
  test(R.Target(10, "bluff") == 10 and R.Target(30, "bluff") == 30 and R.Target(3, "bluff") == 15 and R.Target(3, "ttt") == 3,
    "Bluff's goal is 10, 15 or 30 points; other games 1-4 wins")
  local b = { game = "bluff", status = "open", players = { "A", "B" }, stake = 100, goal = 10 }
  R.Start(b)
  b.score, b.worth = { 9, 0 }, 1
  b.hands, b.cards, b.rounds, b.turn = { { 1, 11, 8 }, { 4, 5, 6 } }, {}, {}, 1
  R.Move(b, "A", 1); R.Move(b, "B", 4); R.Move(b, "A", 11); R.Move(b, "B", 5)
  test(b.status == "done" and b.winner == "A" and b.complete and b.owed == 100, "Bluff to 10: the 10th point ends the match and pays the stake")
  local d = { game = "deadhand", status = "open", players = { "A", "B" }, stake = 0, goal = 3 }
  R.Start(d)
  test(#d.deck == 48 and (d.discard or 0) == 0, "a fresh shoe: 52 cards, 4 dealt")
  d.status = "open"
  R.Start(d)
  test(#d.deck == 44 and d.discard == 4, "the next game draws from the same shoe; the used cards are discards")
  d.deck = { 1, 2, 3 }
  d.status = "open"
  R.Start(d)
  test(#d.deck == 48 and d.discard == 0, "under 15 cards the shoe is shuffled anew")
end

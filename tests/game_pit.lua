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
    Security = { Budget = function() return true end },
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

-- a slow player gives up
t = { game = "deathroll", status = "open", players = { "A", "B" } }
R.Start(t)
test(not R.Timeout(t, clock + 30) and R.Timeout(t, clock + 91) and t.loser == "A" and t.winner == "B", "after 90 seconds the turn is lost")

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
local tidal = client("Tidal")
local ct = host.G.Open("highlow", 0)
test(tidal.G.tables[ct.id] and tidal.G.tables[ct.id].host == "Host", "the other guild sees the table on the Company channel")
test(tidal.G.Join(ct.id) and #host.G.mine.players == 2 and tidal.G.mine and tidal.G.mine.id == ct.id, "and sits at it")
test(host.G.Invite("Tidal") ~= false, "the other guild can be invited")
host.G.Leave()
test(not tidal.G.mine and not tidal.G.tables[ct.id], "and learns it closed")
clients.Tidal = nil

-- a stranger can't play
local third = client("Stranger")
host.G.Open("ttt", 0)
third.BT.Comms.Whisper("Host", "GPJ", host.G.mine.id)
test(#host.G.mine.players == 1, "only guildmates can sit down")
host.G.Leave()

RANDOM_ROLL_RESULT, RandomRoll, C_Timer = oldRoll, oldRandom, oldTimer

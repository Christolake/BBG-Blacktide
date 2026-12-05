-- The two ships' officers meet and settle on one Fleet channel (run after base.lua)
local btRoster = { Alice = { rankIndex = 0, online = true }, Bob = { rankIndex = 1, online = true }, Mem = { rankIndex = 7, online = true } }
local ttrRoster = { Tia = { rankIndex = 0, online = true }, Tmem = { rankIndex = 5, online = true } }
local A = makeClient("Alice", "Blacktide", btRoster, 0)
local B = makeClient("Bob", "Blacktide", btRoster, 1)
local M = makeClient("Mem", "Blacktide", btRoster, 7)
local T = makeClient("Tia", "The Tide Rises", ttrRoster, 0)
local TM = makeClient("Tmem", "The Tide Rises", ttrRoster, 5)
local all, bt, ttr = { A, B, M, T, TM }, { A, B, M }, { T, TM }
local function chan(c) return c.BT.db.fleetChan end
local function hold(list, name, rev)
  for _, c in ipairs(list) do c.BT.db.fleetChan = { name = name, pw = "password" .. name:sub(-4), rev = rev, by = "x", confirmed = c.BT.Now() } end
end
local function same(name)
  for _, c in ipairs(all) do if not chan(c) or chan(c).name ~= name then return false end end
  return true
end
-- FK whispers that arrive, per receiver
local whispers = {}
for _, c in ipairs(all) do
  local fn = c.handlers.FK
  c.handlers.FK = function(sender, dist, ...)
    if dist == "WHISPER" then whispers[#whispers + 1] = sender .. ">" .. c.me end
    return fn(sender, dist, ...)
  end
end
local function count(pair)
  local n = 0
  for _, w in ipairs(whispers) do if w == pair then n = n + 1 end end
  return n
end
local function settle() run(400); whispers = {} end          -- (past every once-in-5-minutes limit)

-- a replacement the other ship missed: its officer was offline (not on Alice's copy of the roster)
hold(all, "BBGFold000001", NOW)
A.BT.Fleet.New()
run(5)
local new = chan(A).name
check(new ~= "BBGFold000001" and chan(B).name == new and chan(M).name == new, "meet: Blacktide has the new channel")
check(chan(T).name == "BBGFold000001" and chan(TM).name == "BBGFold000001", "meet: The Tide Rises still holds the old one")
T.BT.Ledger.Hello()
run(30)
check(same(new), "meet: one hello from the ship left behind and both ships hold the new channel")
check(not DROPPED["FK@WHISPER"], "meet: the channel passed by whisper is not dropped on arrival")
check(count("Alice>Tia") + count("Bob>Tia") >= 1 and count("Tia>Alice") == 0, "meet: the officers who hold the newer one sent it")

-- the same, but the ship that holds the newer one says hello first
settle()
hold(ttr, "BBGFold000002", chan(A).rev - 50)
A.BT.Ledger.Hello()
run(30)
check(same(new), "meet: a hello from the ship that is ahead: the older channel is answered with the newer one")
check(count("Tia>Alice") == 1 and count("Alice>Tia") == 1, "meet: one whisper each way, no more")
check(count("Tia>Bob") == 0 or count("Bob>Tia") <= 1, "meet: and no more than one each way with the second officer")

-- hello after hello: never more than one whisper each way in five minutes
whispers = {}
for _ = 1, 4 do
  run(61)
  hold(ttr, "BBGFold000002", chan(A).rev - 50)
  A.BT.Ledger.Hello(); T.BT.Ledger.Hello()
end
run(30)
check(count("Tia>Alice") <= 1 and count("Alice>Tia") <= 1, "meet: repeated hellos inside five minutes: still one whisper each way at most")
settle()
T.BT.Ledger.Hello()
run(30)
check(same(new), "meet: and at the next hello the ships are together again")

-- two channels made in the same second, one on each ship: the lower name stands
for _, first in ipairs({ "bt", "ttr" }) do
  settle()
  local rev = chan(A).rev + 1000
  NOW = NOW + 2000
  hold(bt, "BBGFtiezzz001", rev)
  hold(ttr, "BBGFtieaaa001", rev)
  if first == "bt" then A.BT.Ledger.Hello() else T.BT.Ledger.Hello() end
  run(30)
  check(same("BBGFtieaaa001"), "meet: same revision on both ships (hello from " .. first .. "): everyone settles on the lower name")
  check(chan(A).pw == chan(T).pw and chan(M).pw == chan(T).pw, "meet: with its password")
end

-- the same inside one guild: a member who was offline holds the one that lost
settle()
local rev = chan(A).rev
hold({ M }, "BBGFtiezzz002", rev)
local got = 0
local fn = M.handlers.FK
M.handlers.FK = function(...) got = got + 1; return fn(...) end
M.BT.Fleet.Ask(true)
run(40)
check(chan(M).name == "BBGFtieaaa001", "meet: a member holding the channel that lost a tie is answered and takes the one that stands")
-- ... and a member who holds the right one is not answered (no password sent for nothing)
got = 0
run(200)
M.BT.Fleet.Ask(true)
run(40)
check(got == 0, "meet: a member holding the very channel is not answered")
-- an older addon sends no mark: as before, the same revision is not answered
deliver("Alice", "FKQ", "GUILD", "Mem", table.pack(rev))
run(40)
check(got == 0, "meet: a request without the mark at the same revision is not answered")

-- who is believed by whisper: only a signed officer of the other ship, to an officer
settle()
local before = chan(T).name
local function fk(to, from, rev2, name) deliver(to, "FK", "WHISPER", from, table.pack(rev2, name, "newpassword1")) end
fk("Tia", "Mem", chan(T).rev + 10, "BBGFfake00001")
check(chan(T).name == before, "meet: a member of the other ship whispering a channel is refused")
fk("Tia", "Mallory", chan(T).rev + 10, "BBGFfake00002")
check(chan(T).name == before, "meet: a stranger whispering a channel is refused")
fk("Tmem", "Alice", chan(T).rev + 10, "BBGFfake00003")
check(chan(TM).name == before, "meet: a channel whispered to a member is refused")
fk("Alice", "Bob", chan(A).rev + 10, "BBGFfake00004")
check(chan(A).name == before, "meet: an officer of my own guild does not pass it by whisper")
whispers = {}
fk("Alice", "Tmem", 1, "BBGFfake00005")
run(10)
check(#whispers == 1, "meet: an older channel whispered by someone who is no officer gets no answer")
-- a tie with a name that is no channel name changes nothing
fk("Tia", "Alice", chan(T).rev, "AAAA")
fk("Tia", "Alice", chan(T).rev, "BBGF")
check(chan(T).name == before, "meet: at the same revision a name that is no channel name is refused")

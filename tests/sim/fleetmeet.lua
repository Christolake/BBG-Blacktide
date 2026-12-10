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
check(count("Alice>Tia") == 1 and count("Bob>Tia") == 1 and count("Tia>Alice") == 0 and count("Tia>Bob") == 0, "meet: the officers who hold the newer one sent it, once each")

-- the same, but the ship that holds the newer one says hello first
settle()
hold(ttr, "BBGFold000002", chan(A).rev - 50)
A.BT.Ledger.Hello()
run(30)
check(same(new), "meet: a hello from the ship that is ahead: the older channel is answered with the newer one")
check(count("Tia>Alice") == 1 and count("Alice>Tia") == 1, "meet: one whisper each way, no more")
check(count("Tia>Bob") <= 1 and count("Bob>Tia") <= 1, "meet: and no more than one each way with the second officer")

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
local beforeA = chan(A).name
fk("Alice", "Bob", chan(A).rev + 10, "BBGFfake00004")
check(chan(A).name == beforeA, "meet: an officer of my own guild does not pass it by whisper")
whispers = {}
fk("Alice", "Tmem", 1, "BBGFfake00005")
run(10)
check(#whispers == 1, "meet: an older channel whispered by someone who is no officer gets no answer")
-- a tie with a name that is no channel name changes nothing
fk("Tia", "Alice", chan(T).rev, "AAAA")
fk("Tia", "Alice", chan(T).rev, "BBGF")
check(chan(T).name == before, "meet: at the same revision a name that is no channel name is refused")

-- an older channel whispered out of nowhere by a signed officer (no hello either way): no answer
settle()
for _ = 1, 3 do fk("Alice", "Tia", 5, "BBGFjunk00001") end
run(10)
check(count("Alice>Tia") == 0, "meet: an older channel whispered with no hello before it is not answered with mine")
-- after her hello: answered, but once in five minutes however often she sends it
run(600)                                                -- (past the limit on whispers taken from one officer)
T.BT.Ledger.Hello()
run(30)
whispers = {}
for _ = 1, 3 do A.BT.Officers.Met("Tia"); fk("Alice", "Tia", 5, "BBGFjunk00001"); run(5) end
check(count("Alice>Tia") == 0, "meet: the channel is whispered to one officer once in five minutes, however often they send an old one")
run(300)
A.BT.Officers.Met("Tia")
fk("Alice", "Tia", 5, "BBGFjunk00001")
run(5)
check(count("Alice>Tia") == 1, "meet: and once again after five minutes")
-- newer channels by whisper from one officer: five in ten minutes at most
settle()
local took, r0 = 0, chan(A).rev
for i = 1, 12 do
  local was = chan(A).name
  fk("Alice", "Tia", r0 + i, "BBGFmany000" .. (10 + i))
  if chan(A).name ~= was then took = took + 1 end
end
check(took == 5, "meet: one officer's whispered channels are taken five times in ten minutes at most")

-- two officers of one guild hold different channels at the same revision: the guild settles
for _, first in ipairs({ "loser", "winner" }) do
  settle()
  NOW = NOW + 2000
  local rv = chan(A).rev + 1000
  hold(all, "BBGFsameaaa01", rv)
  hold({ B }, "BBGFsamezzz01", rv)
  whispers = {}
  if first == "loser" then B.BT.Fleet.Ask(true) else A.BT.Fleet.Ask(true) end
  run(10)
  M.BT.Fleet.Ask(true)                                  -- (a member logs in: its mark differs from Bob's, Bob answers with his)
  run(40)
  check(chan(B).name == "BBGFsameaaa01" and chan(A).name == "BBGFsameaaa01" and chan(M).name == "BBGFsameaaa01",
    "meet: two officers of one guild at the same revision (" .. first .. " first): both end on the name that sorts first")
end
-- ... and an officer who passes on an older one is put right the same way
settle()
hold({ B }, "BBGFolder00001", chan(A).rev - 500)
deliver("Alice", "FK", "GUILD", "Bob", table.pack(chan(B).rev, chan(B).name, chan(B).pw))
deliver("Mem", "FK", "GUILD", "Bob", table.pack(chan(B).rev, chan(B).name, chan(B).pw))
run(10)
check(chan(B).name == chan(A).name and chan(M).name == chan(A).name, "meet: an officer passing on an older channel hears the newer one from a fellow officer")
-- a member never does that (the channel only ever comes from an officer)
local sent = 0
local mb = M.BT.Comms.Broadcast
M.BT.Comms.Broadcast = function(kind, ...) if kind == "FK" then sent = sent + 1 end return mb(kind, ...) end
deliver("Mem", "FK", "GUILD", "Bob", table.pack(chan(M).rev - 500, "BBGFolder00002", "oldpassword2"))
run(10)
check(sent == 0, "meet: a member who hears an officer pass on an older channel sends nothing")
-- without the Armada channel the hello still crosses on the Fleet channel the ships share
settle()
run(600)
hold(all, "BBGFshared0001", chan(A).rev + 1)
ARMADA_OFF = true
T.BT.Ledger.Hello()
run(1)
check(A.BT.Officers.InTouch("Tia"), "meet: with no Armada channel, officers on the same Fleet channel still hear each other's hello")
ARMADA_OFF = nil
-- saved data with a name that is no text: asking raises nothing
M.BT.db.fleetChan.name = 12345
check(pcall(M.BT.Fleet.Ask, true), "meet: a saved channel name that is no text raises no error when asking")

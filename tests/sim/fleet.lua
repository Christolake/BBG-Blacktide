-- The Fleet channel is replaced when someone leaves (run after base.lua)
local btRoster = {
  Alice = { rankIndex = 0, online = true }, Bob = { rankIndex = 1, online = true },
  Mem = { rankIndex = 7, online = true }, Leaver = { rankIndex = 7, online = false }, Leaver2 = { rankIndex = 7, online = false } }
local ttrRoster = { Tia = { rankIndex = 0, online = true }, Tmem = { rankIndex = 5, online = true } }
local A = makeClient("Alice", "Blacktide", btRoster, 0)
local B = makeClient("Bob", "Blacktide", btRoster, 1)
local M = makeClient("Mem", "Blacktide", btRoster, 7)
local T = makeClient("Tia", "The Tide Rises", ttrRoster, 0)
local TM = makeClient("Tmem", "The Tide Rises", ttrRoster, 5)
local function chan(c) return c.BT.db.fleetChan end
for _, c in ipairs({ A, B, M, T, TM }) do
  c.BT.db.fleetChan = { name = "BBGFold000001", pw = "oldpassword1", rev = NOW, by = "Alice" }
  c.BT.Fleet.CheckCrew()
end
-- the other ship's roster as Alice has it: Tia online
A.BT.db.crewRoster = { ["The Tide Rises"] = { t = A.BT.Now(), members = { Tia = { online = true }, Tmem = { online = true } } } }
run(5)
check(chan(A).name == "BBGFold000001" and not chan(A).due, "fleet: nobody left, the channel stays")

-- who used the addon (only they ever held the channel)
for _, c in ipairs({ A, B, M }) do
  for _, n in ipairs({ "Leaver", "Leaver2", "Mem2", "Quiet", "Mover" }) do c.BT.db.versions[n] = "1.3.0-beta4" end
  c.BT.db.versions.Quiet = nil                        -- (Quiet never used the addon)
end

-- someone who never used the addon leaves: nothing to replace
btRoster.Quiet = { rankIndex = 7 }
for _, c in ipairs({ A, B, M }) do c.BT.Fleet.CheckCrew() end
btRoster.Quiet = nil
for _, c in ipairs({ A, B, M }) do c.BT.Fleet.CheckCrew() end
run(30)
check(chan(A).name == "BBGFold000001" and not chan(A).due, "fleet: someone who never used the addon leaves: the channel stays (they never had it)")
-- someone moves to the other ship: still in the Fleet
btRoster.Mover = { rankIndex = 7 }
for _, c in ipairs({ A, B, M }) do c.BT.Fleet.CheckCrew() end
btRoster.Mover = nil
ttrRoster.Mover = { rankIndex = 7 }
A.BT.db.crewRoster["The Tide Rises"].members.Mover = { online = true }
for _, c in ipairs({ A, B, M }) do c.BT.db.crewRoster = A.BT.db.crewRoster; c.BT.Fleet.CheckCrew() end
run(30)
check(chan(A).name == "BBGFold000001" and not chan(A).due, "fleet: someone who moved to the other ship (still in the Fleet): the channel stays")
for _, c in ipairs({ B, M }) do c.BT.db.crewRoster = nil end

-- Leaver (who used the addon) leaves Blacktide
btRoster.Leaver = nil
for _, c in ipairs({ A, B, M }) do c.BT.Fleet.CheckCrew() end
run(10)
check(chan(A).name == "BBGFold000001" and A.BT.Fleet.WaitingOther(), "fleet: the replacement waits until an officer of the other ship is reachable (Alice says hello)")
run(200)                                              -- (Tia answers the hello: in touch; Alice replaces it)
local new = chan(A)
check(new.name ~= "BBGFold000001" and new.rev > NOW and new.by == "Alice", "fleet: Alice (the first officer by name) made a new channel")
check(chan(B).name == new.name and chan(M).name == new.name, "fleet: the guild got the new channel on the guild channel")
check(chan(T).name == new.name, "fleet: the other ship's officer online got it by whisper")
check(chan(TM).name == new.name, "fleet: and passed it to the other ship's guild")
check(not chan(B).due and not chan(A).due, "fleet: nobody else replaces it again")
local rev1 = new.rev

-- who is believed with a newer one: only an officer on my roster, on the guild channel
local function fk(to, from, dist, rev, name) deliver(to, "FK", dist, from, table.pack(rev, name, "newpassword1")) end
fk("Mem", "Mem", "GUILD", rev1 + 10, "BBGFfake00001")
check(chan(M).name == new.name, "fleet: FK from a member is ignored")
fk("Mem", "Alice-OtherRealm", "GUILD", rev1 + 10, "BBGFfake00002")
check(chan(M).name == new.name, "fleet: FK from our officer's name on another realm is ignored")
fk("Mem", "Alice", "WHISPER", rev1 + 10, "BBGFfake00003")
check(chan(M).name == new.name, "fleet: FK by whisper to a member is ignored")
fk("Mem", "Bob", "GUILD", rev1 - 1, "BBGFfake00004")
check(chan(M).name == new.name, "fleet: an older FK is ignored")
fk("Mem", "Bob", "GUILD", rev1 + 99999, "BBGFfake00005")
check(chan(M).name == new.name, "fleet: an FK far in the future is ignored")

-- the first officer by name is offline: the next one does it
btRoster.Alice.online = false
btRoster.Leaver2 = nil
for _, c in ipairs({ B, M }) do c.BT.Fleet.CheckCrew() end
run(200)
check(chan(B).rev > rev1 and chan(B).by == "Bob" and chan(M).name == chan(B).name, "fleet: Alice offline, Bob made it")
local rev2 = chan(B).rev

-- the chosen officer does not do it (an older version): after 10 minutes, any officer does
btRoster.Alice.online = true
btRoster.Mem2 = { rankIndex = 7 }
B.BT.Fleet.CheckCrew()
btRoster.Mem2 = nil
B.BT.Fleet.CheckCrew()                                -- (Alice's addon never notices)
run(30)
check(chan(B).rev == rev2 and chan(B).due, "fleet: Bob waits for Alice")
run(600)
B.BT.Fleet.CheckCrew()                                -- (the next roster update)
run(200)
check(chan(B).rev > rev2 and not chan(B).due, "fleet: after 10 minutes Bob does it himself")

-- the other ship can't be reached at all: the replacement waits, and after a day happens anyway
FLEET_OFF, ARMADA_OFF = true, true
run(400)                                              -- (the last contact with the other ship gets old)
local rev3 = chan(B).rev
btRoster.Mem2 = { rankIndex = 7 }
B.BT.Fleet.CheckCrew()
btRoster.Mem2 = nil
B.BT.Fleet.CheckCrew()
run(400)
check(chan(B).rev == rev3 and chan(B).due, "fleet: nobody of the other ship reachable: the old channel stays a while (no split)")
clock = clock + 24 * 3600
B.BT.Fleet.CheckCrew()
run(200)
check(chan(B).rev > rev3, "fleet: after a day it is replaced anyway")
FLEET_OFF, ARMADA_OFF = nil, nil

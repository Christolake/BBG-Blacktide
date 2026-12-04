-- A member whose officers are offline after the Fleet channel was replaced (run after base.lua)
local btRoster = {
  Alice = { rankIndex = 0, online = false }, Bob = { rankIndex = 1, online = false },
  Mem = { rankIndex = 7, online = true }, Mem2 = { rankIndex = 7, online = true }, Mem3 = { rankIndex = 7, online = true } }
local A = makeClient("Alice", "Blacktide", btRoster, 0)
local M = makeClient("Mem", "Blacktide", btRoster, 7)
local M2 = makeClient("Mem2", "Blacktide", btRoster, 7)
local M3 = makeClient("Mem3", "Blacktide", btRoster, 7)
local OLD = { name = "BBGFold000001", pw = "oldpassword1", rev = NOW - 500, by = "Alice" }
local NEW = { name = "BBGFnew000001", pw = "newpassword1", rev = NOW - 100, by = "Alice" }
local function give(c, d) c.BT.db.fleetChan = { name = d.name, pw = d.pw, rev = d.rev, by = d.by } end
local function chan(c) return c.BT.db.fleetChan end
for _, c in ipairs({ A, M, M2, M3 }) do
  c.printed = {}
  c.BT.Print = function(m) c.printed[#c.printed + 1] = m end
end
local function said(c, key) for _, m in ipairs(c.printed) do if m == key then return true end end return false end
local function offline(c)
  for i, x in ipairs(clients) do if x == c then table.remove(clients, i) break end end
  byName[c.me] = nil
end
local function online(c) clients[#clients + 1] = c; byName[c.me] = c end
give(A, NEW); give(M, OLD); give(M2, OLD); give(M3, OLD)
offline(A)                                            -- (every officer offline)

-- 1. nobody can tell: one line says it may be out of date
M.BT.Fleet.Ask()
run(40)
check(chan(M).name == OLD.name and said(M, "fleet_stale_maybe"), "fleet ask: no officer online, nobody knows better: the member is told it may be out of date")

-- 2. a guildmate who holds a newer one says so - only that
give(M2, NEW)
M3.BT.Fleet.Ask()
run(40)
check(said(M3, "fleet_stale_known") and not said(M3, "fleet_stale_maybe"), "fleet ask: a guildmate holding a newer channel says so: the member is told it is out of date")
check(chan(M3).name == OLD.name, "fleet ask: a guildmate never hands out the details themselves")
-- a signal from someone not on the roster, or for an older channel, means nothing
M.printed = {}
run(200)
deliver("Mem", "FKS", "GUILD", "Stranger", table.pack(NOW + 50, "Mem"))
deliver("Mem", "FKS", "GUILD", "Mem3", table.pack(NOW - 9999, "Mem"))
M.BT.Fleet.Ask()
run(40)
check(not said(M, "fleet_stale_known"), "fleet ask: a signal from a stranger or for an older channel is ignored")

-- 3a. while waiting, the member asks again every ~5 minutes on its own
local asks = 0
local count = function(sender) if sender == "Mem3" then asks = asks + 1 end end
local m2FKQ = M2.handlers.FKQ
M2.handlers.FKQ = function(sender, ...) count(sender); return m2FKQ(sender, ...) end
run(400)
check(asks >= 1, "fleet ask: while waiting, a member asks again every few minutes (" .. asks .. " in 400 s)")
M2.handlers.FKQ = m2FKQ
-- /bt fleet for a member: its state (never the name or password) and asks again
M3.printed = {}
M3.BT.Fleet.Show()
check(said(M3, "fleet_status_wait") and not said(M3, "fleet_show"), "fleet: /bt fleet for a member shows its state, not the details")
check(M3.BT.Fleet.Waiting() == true, "fleet: still waiting for an officer")

-- 3. an officer comes online: the member asks again and gets it
run(200)
btRoster.Alice.online = true
online(A)
for _, c in ipairs({ M, M2, M3 }) do c.BT.Fleet.RosterChanged() end
run(40)
check(chan(M3).name == NEW.name and chan(M).name == NEW.name, "fleet ask: when an officer comes online, members who were left behind ask again and get the new channel")
check(said(M3, "fleet_back") and said(M, "fleet_back"), "fleet ask: and are told the shared chat is up to date again")
check(not M3.BT.Fleet.Waiting(), "fleet ask: no longer waiting")
M3.printed = {}
run(200)
M3.BT.Fleet.Show()
check(said(M3, "fleet_status_ok"), "fleet: /bt fleet then says an officer confirmed it")

-- 4. revisions are whole positive numbers
local before = chan(M).name
for _, bad in ipairs({ "nan", "inf", "1e999", tostring(NOW + 10.5), "-5", "0x10" }) do
  deliver("Mem", "FK", "GUILD", "Alice", table.pack(bad, "BBGFbad000001", "badpassword1"))
end
check(chan(M).name == before, "fleet: a revision that is not a whole number is refused (nan, inf, fractions, negatives)")
check(M.BT.Fleet.WholeRev("1800000000") == 1800000000 and M.BT.Fleet.WholeRev("nan") == nil, "fleet: whole revisions are read as numbers")

-- 5. officers see how many guildmates were heard on the channel
A.printed = {}
A.BT.Fleet.Show()
check(said(A, "fleet_heard"), "fleet: /bt fleet tells officers how many guildmates were heard on it")

-- Officers' bank ledger between the two Fleet guilds (run after base.lua)
local btRoster = { Alice = { rankIndex = 0 }, Bob = { rankIndex = 1 }, Mem = { rankIndex = 6 } }
local ttrRoster = { Tia = { rankIndex = 0 }, Tre = { rankIndex = 3 }, Tmem = { rankIndex = 5 } }
local A = makeClient("Alice", "Blacktide", btRoster, 0)
local M = makeClient("Mem", "Blacktide", btRoster, 6)
local T = makeClient("Tia", "The Tide Rises", ttrRoster, 0)
local X = makeClient("Tre", "The Tide Rises", ttrRoster, 3)          -- rank 3 of The Tide Rises: NOT an officer there


-- records each officer read from the game (A: Blacktide bank, T: The Tide Rises bank)
local function seed(c, bank, n, base)
  local now = c.BT.Now()
  local read = {}
  for i = 1, n do
    local t = math.floor((now - i * 7 * 3600) / 3600) * 3600
    read[#read + 1] = { t = t, age = now - t, k = (i % 3 == 0) and "withdraw" or "deposit", who = "P" .. (i % 7), amt = base + i, sig = "" }
    read[#read].sig = read[#read].k .. "|" .. read[#read].who .. "|" .. read[#read].amt
  end
  c.BT.Bank.Merge(bank, "money", read)
  c.BT.Bank.Merge(bank, "items", { { t = math.floor(now / 3600) * 3600 - 7200, age = 7200, k = "deposit", who = "P1", item = "|cff|Hitem:2589|h[Linen]|h|r", cnt = 20, tab = 1, sig = "deposit|P1|2589|20|1" } })
end
seed(A, "Blacktide", 120, 10000)
seed(T, "The Tide Rises", 60, 50000)
local function count(c, bank) local d = c.BT.Bank.Data(bank); return d and (#d.money + #d.items) or 0 end

check(count(A, "Blacktide") == 121 and count(T, "The Tide Rises") == 61, "each officer starts with its own bank")

-- 1. Alice says hello (guild + Armada channel); Tia answers; both end with both banks
A.BT.Ledger.Hello()
run(600)
check(count(A, "The Tide Rises") == 61, "Blacktide officer got The Tide Rises' bank: " .. count(A, "The Tide Rises"))
check(count(T, "Blacktide") == 121, "The Tide Rises officer got Blacktide's bank: " .. count(T, "Blacktide"))
check(count(M, "Blacktide") == 0 and count(M, "The Tide Rises") == 0, "a member gets no entries")
check(count(X, "Blacktide") == 0, "rank 3 of The Tide Rises (not an officer there) gets no entries")
check(maxLen <= 250, "every message fits in 250 bytes (longest " .. maxLen .. ")")
local d = A.BT.Bank.Data("The Tide Rises")
check(d.money[1].by == "Tia", "entries passed on remember who passed them")

-- 2. a second exchange adds nothing (the same entries stay one)
A.BT.Ledger.Hello()
clock = clock + 400
A.BT.Ledger.Hello()
run(600)
check(count(A, "The Tide Rises") == 61 and count(T, "Blacktide") == 121, "a second sync duplicates nothing")

-- 3. forged entries
local function ld(from, to, bank, log, payload) deliver(to, "LD", "WHISPER", from, table.pack(bank, log, payload)) end
A.BT.Officers.Met("Tia")                              -- (Tia said hello: her whispers are expected)
local h = math.floor(A.BT.Now() / 3600)
ld("Mem", "Alice", "Blacktide", "m", h .. ",deposit,Mem,999999999")
check(count(A, "Blacktide") == 121, "a guildmate who is not an officer cannot add an entry")
ld("Tre", "Alice", "The Tide Rises", "m", h .. ",deposit,Tre,999999999")
check(count(A, "The Tide Rises") == 61, "rank 3 of The Tide Rises cannot add an entry")
ld("Mallory", "Alice", "The Tide Rises", "m", h .. ",deposit,Mallory,5")
check(count(A, "The Tide Rises") == 61, "a stranger cannot add an entry")
ld("Tia", "Alice", "Sea Wolves", "m", h .. ",deposit,Tia,5")
check(A.BT.Bank.Data("Sea Wolves") == nil, "no entries for a bank outside the company")
ld("Tia", "Alice", "The Tide Rises", "m", (h + 50) .. ",deposit,Tia,5;" .. h .. ",steal,Tia,5;" .. h .. ",deposit,Ti|a,5;" .. h .. ",deposit,Tia,-5;" .. h .. ",deposit,Tia,5,Tia,9")
check(count(A, "The Tide Rises") == 61, "malformed entries are refused (future, unknown kind, bad name, negative, extra field)")
ld("Tia", "Alice", "The Tide Rises", "m", h .. ",deposit,Tia,5")
check(count(A, "The Tide Rises") == 62, "a valid entry from a signed officer of the other guild is accepted")
run(200)                                              -- (no hello since)
ld("Tia", "Alice", "The Tide Rises", "m", h .. ",deposit,Tia,7")
check(count(A, "The Tide Rises") == 62, "an entry from a signed officer with no hello lately is ignored")

-- 4. Top donors: members get names and totals from officers only
A.BT.Ledger.PublishBoard()
run(5)
local b = M.BT.Ledger.Board()
check(b and b.periods[0] and #b.periods[0] > 0, "a member got Top donors from an officer")
local top = b and b.periods[0][1]
check(top and top.gold > 0 and top.name ~= nil, "with each donor's total")
local rows = 0
for _, r in ipairs(b.periods[0]) do rows = rows + 1 end
check(rows <= 20, "at most 20 names")
deliver("Mem", "TD", "GUILD", "Mem", table.pack(A.BT.Now() + 10, 0, 1, 1, "Mem:999999999:0"))
check(M.BT.Ledger.Board().periods[0][1].name ~= "Mem", "a member cannot publish Top donors")
deliver("Mem", "TD", "GUILD", "Tia", table.pack(A.BT.Now() + 10, 0, 1, 1, "Tia:999999999:0"))
check(M.BT.Ledger.Board().periods[0][1].name ~= "Tia", "an officer of the other guild cannot publish in mine (roster only)")

-- 5. audit views (officer)
local K = A.BT.Bank
local all = K.Entries({ filter = "all", days = 0 })
check(#all == 121 + 62, "the log shows both banks: " .. #all)
local onlyTTR = K.Entries({ banks = { "The Tide Rises" }, filter = "all", days = 0 })
check(#onlyTTR == 62, "one bank at a time")
local wd = K.Entries({ filter = "withdrawals", days = 0 })
local okw = true
for _, e in ipairs(wd) do if e.r.k ~= "withdraw" then okw = false end end
check(#wd > 0 and okw, "withdrawals only")
local p3 = K.Entries({ filter = "all", days = 0, q = "p3" })
local okq = #p3 > 0
for _, e in ipairs(p3) do if e.r.who ~= "P3" then okq = false end end
check(okq, "by member name")
local linen = K.Entries({ filter = "all", days = 0, q = "LiNe" })
local oki = #linen > 0
for _, e in ipairs(linen) do if not (e.r.item and e.r.item:find("[Linen]", 1, true)) then oki = false end end
check(oki, "by item name, any case: " .. #linen)
check(#K.Entries({ filter = "deposits", days = 0, q = "linen" }) == #linen and #K.Entries({ filter = "withdrawals", days = 0, q = "linen" }) == 0, "an item search keeps the Show filter")
check(#K.Entries({ filter = "all", days = 0, q = "hitem" }) == 0 and #K.Entries({ filter = "all", days = 0, q = "item:" }) == 0 and #K.Entries({ filter = "all", days = 0, q = "cff" }) == 0, "an item's link code and colour are not searched")
local byItem = K.ByMember({ filter = "all", days = 0, q = "linen" })
local sumIn, goldIn = 0, 0
for _, m in ipairs(byItem) do sumIn = sumIn + m.iIn; goldIn = goldIn + m.gIn end
check(#byItem > 0 and sumIn == 20 * #linen and goldIn == 0, "totals per member for one item only")
check(#K.Entries({ filter = "all", days = 0, q = "item2589" }) == 1, "an item passed on by another officer is found once the game names it")
local raw = K.Data("Blacktide").items
raw[#raw + 1] = { t = raw[1].t, k = "deposit", who = "P2", item = "item:abc", cnt = 1, sig = "x" }
check(#K.Entries({ filter = "all", days = 0, q = "abc" }) == 0, "an item with no name yet is not found by its id")
raw[#raw] = nil
check(#K.Entries({ filter = "all", days = 0, q = "[" }) == 0, "a pattern character in the search raises nothing and finds no gold entry")
local week = K.Entries({ filter = "all", days = 7 })
check(#week < #all and #week > 0, "by period")
local by = K.ByMember({ filter = "all", days = 0 })
local p = by[1]
check(p and p.net == p.gIn - p.gOut and p.gOut >= (by[2] and by[2].gOut or 0), "totals per member, biggest takers first")
local d = K.Data("Blacktide")
d.money[#d.money + 1] = { t = d.money[1].t, k = "withdraw", who = "Greedy", amt = 50000000, sig = "withdraw|Greedy|50000000" }
local g = K.ByMember({ filter = "all", days = 0 })
check(g[1].name == "Greedy" and g[1].large == 1, "a large withdrawal is marked and comes first")
check(#M.BT.Bank.Banks() == 1, "a member sees only their own bank")
-- 6. totals by PLAYER: P1 (main, Blacktide) and P3 (alt) linked -> one row
local now6 = A.BT.Now()
A.BT.Links.Store("P1", now6, "Blacktide", "P1", { "P1", "P3" })
A.BT.Links.Store("P3", now6, "The Tide Rises", "P1", { "P1", "P3" })
local rows6 = K.ByMember({ filter = "all", days = 0 })
local p1, p3
for _, r in ipairs(rows6) do if r.name == "P1" then p1 = r end; if r.name == "P3" then p3 = r end end
check(p1 and p1.nChars == 2 and p3 == nil, "bank audit: main and alt add up as one player (P1 +1)")
local who = {}
for k in pairs(p1.chars) do who[k] = true end
local e6 = K.Entries({ filter = "all", days = 0, who = who })
local okw = #e6 > 0
for _, e in ipairs(e6) do if e.r.who ~= "P1" and e.r.who ~= "P3" then okw = false end end
check(okw, "the player's entries: only their characters")
-- 7. phase 2: who read it; flood protection; pacing; month buckets
local dA = A.BT.Bank.Data("Blacktide")
check(dA.money[1].by == nil, "own entries keep no 'by'")
local dT = T.BT.Bank.Data("Blacktide")
local anyRelayed
for _, r in ipairs(dT.money) do if r.by == "Alice" then anyRelayed = r break end end
check(anyRelayed ~= nil, "relayed entries remember who passed them on")
-- a flood from one officer: at most 2000 entries per 10 minutes
local hh = math.floor(A.BT.Now() / 3600) - 2
local flood = {}
for i = 1, 60 do
  local parts = {}
  for j = 1, 40 do parts[#parts + 1] = hh .. ",deposit,Flood" .. i .. "x" .. j .. "," .. (i * 100 + j) .. ",Tia" end
  flood[#flood + 1] = table.concat(parts, ";")
end
local before = #A.BT.Bank.Data("The Tide Rises").money
A.BT.Officers.Met("Tia")                              -- (Tia said hello)
for _, p in ipairs(flood) do ld("Tia", "Alice", "The Tide Rises", "m", p) end
local got = #A.BT.Bank.Data("The Tide Rises").money - before
check(got > 0 and got <= 2000, "a flood from one officer is capped (" .. got .. " of 2400 taken)")
-- one big exchange never goes over 200 whispers a minute to one officer
WMAX = 0
seed(A, "Blacktide", 900, 70000)
clock = clock + 400
A.BT.Ledger.Hello()
run(900)
check(WMAX <= 200, "officers' sync stays under 200 whispers a minute (peak " .. WMAX .. ")")

-- 6. summaries (LS) by whisper: only after a hello, never two batches at once, a few per 10 minutes
run(900)                                              -- (queues empty, no hello since)
local function pacedTo(c, to, kind) local n = 0; for _, m in ipairs(PACEDQ[c.me] or {}) do if m.to == to and m.kind == kind then n = n + 1 end end; return n end
local function ls(reply) deliver("Alice", "LS", "WHISPER", "Tia", table.pack(reply, "Blacktide", 1, 1, "")) end
ls("0")
check(pacedTo(A, "Tia", "LS") == 0 and pacedTo(A, "Tia", "LD") == 0, "a summary from a signed officer with no hello is ignored")
A.BT.Officers.Met("Tia")
ls("1")
local ldq = pacedTo(A, "Tia", "LD")
check(ldq > 0, "after a hello, a summary is answered with the missing entries")
ls("1")
check(pacedTo(A, "Tia", "LD") == ldq, "no second batch for the same officer while the first is on its way")
for _ = 1, 10 do ls("0") end
check(pacedTo(A, "Tia", "LS") == 6, "summaries from one officer stop being answered at the limit (8 per 10 minutes): " .. pacedTo(A, "Tia", "LS"))

-- 8. who read it, across hops; passed-on entries never push out what this PC read; nothing from the future
local Lg = A.BT.Ledger
local hNow = math.floor(A.BT.Now() / 3600)
local read0 = { t = (hNow - 5) * 3600, k = "deposit", who = "Donor", amt = 777, src = "Alice" .. RS }
local hop1 = Lg.Decode("money", Lg.Encode("money", read0), "Tia")
local hop2 = hop1 and Lg.Decode("money", Lg.Encode("money", hop1), "Bob")
check(hop1 and hop1.src == "Alice" .. RS and hop1.by == "Tia", "an entry keeps who read it after one hop")
check(hop2 and hop2.src == "Alice" .. RS and hop2.by == "Bob", "an entry keeps who read it after two hops")
check(Lg.Decode("money", (hNow + 1) .. ",deposit,Donor,5", "Tia") == nil, "an entry dated after now is refused")
check(Lg.Decode("money", hNow .. ",deposit,Donor,5", "Tia") ~= nil, "an entry of this hour is taken")
local K8 = A.BT.Bank
local mine = 0
for _, r in ipairs(K8.Data("Blacktide").money) do if r.by == nil then mine = mine + 1 end end
local big = {}
for i = 1, 3500 do big[i] = { t = (hNow - 1) * 3600, age = 3600, k = "deposit", who = "Flood" .. i, amt = i, by = "Tia", sig = "deposit|Flood" .. i .. "|" .. i } end
K8.Merge("Blacktide", "money", big)
local mine2, total = 0, #K8.Data("Blacktide").money
for _, r in ipairs(K8.Data("Blacktide").money) do if r.by == nil then mine2 = mine2 + 1 end end
check(mine > 0 and mine2 == mine and total <= 3000, "a flood of passed-on entries never removes an entry this PC read (" .. mine2 .. " of " .. mine .. ", " .. total .. " kept)")
-- the marks officers see
local someRelayed
for _, r in ipairs(K8.Data("Blacktide").money) do if r.by then someRelayed = r break end end
check(K8.PassedTag(someRelayed) ~= "" and K8.PassedTag(K8.Data("Blacktide").money[1].by == nil and K8.Data("Blacktide").money[1] or nil) == "", "a passed-on entry carries a visible mark, one read here none")
local bm = K8.ByMember({ filter = "all", days = 0, banks = { "Blacktide" } })
local fl
local own0
for _, m in ipairs(bm) do if m.name:find("^Flood") then fl = m end; if m.name == "P1" then own0 = m end end
check(fl and fl.passed == 1 and own0 and own0.passed == 0, "by member: passed-on entries are counted apart")
local lb = K8.Leaderboard(0, { "Blacktide" })
local lf
for _, v in ipairs(lb) do if v.name:find("^Flood") then lf = v end end
check(lf and lf.passedGold == lf.gold, "top donors: the passed-on part of a total is known")

-- 9. Search in the real bank window, with lightweight widget stand-ins.
-- Two unresolved items arrive from another officer while searching by name.
local function widget()
  return setmetatable({}, { __index = function() return function() end end })
end
local ui, lists, buttons, edit = A.BT.UI, {}, {}
ui.colors.dim, ui.colors.accent = {0, 0, 0}, {1, 1, 1}
local window = widget()
window.content, window.title, window.ctx = widget(), widget(), {}
window.IsShown = function() return true end
ui.Window = function() return window end
ui.Text = widget
ui.Button = function(_, _, _, _, fn)
  buttons[#buttons + 1] = fn; return widget()
end
ui.EditBox = function()
  edit = widget()
  local value, changed = "", nil
  edit.GetText = function() return value end
  edit.SetScript = function(_, name, fn) if name == "OnTextChanged" then changed = fn end end
  edit.SetText = function(_, text) value = text; changed(edit, false) end
  edit.Type = function(_, text) value = text; changed(edit, true) end
  return edit
end
ui.VList = function()
  local list = { frame = widget(), updates = 0 }
  list.SetData = function(self, rows) self.rows = rows; self.updates = self.updates + 1 end
  lists[#lists + 1] = list
  return list
end
local items = K.Data("Blacktide").items
local savedItemCount = #items
local function addItem(who, id, link)
  items[#items + 1] = { t = math.floor(A.BT.Now() / 3600) * 3600, k = "deposit", who = who,
    item = link or "item:" .. id, cnt = 2, sig = "search-test|" .. who .. "|" .. id }
end
addItem("NectarDonor", 90001)
addItem("NectarDonor", 90002)
addItem("NectarDonor", 90003, "|cffffffff|Hitem:90003|h[Water]|h|r")
addItem("OtherDonor", 90004, "|cffffffff|Hitem:90004|h[Sweet Nectar]|h|r")
local oldCItem, requests, loaded = C_Item, {}, {}
C_Item = {
  GetItemInfo = function(id)
    if id == 90001 or id == 90002 then
      if loaded[id] then return "Sweet Nectar", "|cffffffff|Hitem:" .. id .. "|h[Sweet Nectar]|h|r" end
      return nil
    end
    return GetItemInfo(id)
  end,
  RequestLoadItemDataByID = function(id) requests[id] = (requests[id] or 0) + 1 end,
}
K.OpenLog()
edit:Type("Sweet Nectar")
check(#lists[1].rows == 1, "unresolved items are not guessed by name")
edit:Type("sweet nectar")
check(requests[90001] == 1 and requests[90002] == 1, "uncached items are requested only once while pending")
local function itemEvent(event, id, success)
  for _, fn in ipairs(A.events[event] or {}) do fn(event, id, success) end
end
local beforeRefresh = lists[1].updates
itemEvent("GET_ITEM_INFO_RECEIVED", 99999, true)
run(0.2)
check(lists[1].updates == beforeRefresh, "unrelated item loads do not refresh the bank log")
loaded[90001], loaded[90002] = true, true
itemEvent("GET_ITEM_INFO_RECEIVED", 90001, true)
itemEvent("ITEM_DATA_LOAD_RESULT", 90002, true)
run(0.2)
check(#lists[1].rows == 3 and lists[1].updates == beforeRefresh + 1, "a burst of item loads refreshes the active search once")
buttons[4]() -- By member
local donor
for _, row in ipairs(lists[2].rows) do if row.name == "NectarDonor" then donor = row end end
check(donor and donor.iIn == 4, "member totals count only matching items")
lists[2].onActivate(donor)
check(edit:GetText() == "sweet nectar" and #lists[1].rows == 2, "selecting a member keeps the item filter")
local match = true
for _, e in ipairs(lists[1].rows) do
  if e.r.who ~= "NectarDonor" or not e.r.item:find("[Sweet Nectar]", 1, true) then match = false end
end
check(match, "drill-down excludes other members and other items")
edit:Type("Sweet Nectar ")
edit:Type("Sweet Nectar")
check(#lists[1].rows == 3, "editing the search clears the member drill-down")
C_Item = oldCItem
for i = #items, savedItemCount + 1, -1 do items[i] = nil end

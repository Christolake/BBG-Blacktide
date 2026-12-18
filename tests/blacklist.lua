-- Officers' blacklist (the real Blacklist.lua): quick exits from the guild
-- log, officer decisions, sharing only between Company officers, and the
-- warning when someone on the list is back.
local handlers, events, paced, whispers, prints, alerts = {}, {}, {}, {}, {}, {}
local clock = 1800000000
local B = {
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, ...) return k .. ":" .. table.concat({ ... }, ",") end,
  On = function(e, f) events[e] = f end,
  Now = function() return clock end,
  Clip = function(s, n) return s:sub(1, n) end,
  Comms = {
    On = function(kind, f) handlers[kind] = f end,
    Paced = function(to, prio, kind, ...) paced[#paced + 1] = { to, kind, ... } end,
    Whisper = function(to, kind, ...) whispers[#whispers + 1] = { to, kind, ... } end,
  },
  Security = { Budget = function() return true end },
  Print = function(s) prints[#prints + 1] = s end,
  Alerts = { Push = function(a) alerts[#alerts + 1] = a end },
  PlayerTag = function(n) return n end,
  IsMe = function(n) return n == "Me" end,
  GuildName = function() return "Blacktide" end,
  GuildCfgByName = function(g) return (g == "Blacktide" or g == "The Tide Rises") and {} or nil end,
  WhisperTarget = function(n) return n end,
  HasSisterGuild = function() return true end,
  After = function(_, f) f() end,
  db = {},
  me = "Me",
  roster = { Me = { online = true, rankIndex = 0 }, Ofi = { online = true, rankIndex = 1 }, Member = { online = true, rankIndex = 6 } },
}
local officer = true
B.RealOfficerSelf = function() return officer end
B.IsOfficerName = function(n) return B.roster[n] and B.roster[n].rankIndex <= 3 or false end
B.Officers = {
  CompanyOfficerGuild = function(n)
    if n == "Ofi" then return "Blacktide" elseif n == "Tidal" then return "The Tide Rises" end
  end,
  SisterInTouch = function() return {} end,
}
B.Fleet = { SisterOfficersOnline = function() return { "Tidal" } end }
assert(loadfile("Blacklist.lua"))("Blacktide", B)
local BL = B.Blacklist
local function test(ok, label) check(ok, "blacklist: " .. label) end
local H = 3600

-- quick exits: joined (or was invited) and quit within 24 hours
local log = {
  { t = clock - 30 * H, k = "join", a = "Spy" },
  { t = clock - 27 * H, k = "quit", a = "Spy" },                         -- 3 h
  { t = clock - 80 * H, k = "invite", a = "Ofi", b = "Slow" },
  { t = clock - 20 * H, k = "quit", a = "Slow" },                        -- 60 h: not quick
  { t = clock - 10 * H, k = "join", a = "Kicked" },
  { t = clock - 9 * H, k = "remove", a = "Ofi", b = "Kicked" },          -- removed by an officer: not a quick exit
  { t = clock - 6 * H, k = "invite", a = "Ofi", b = "Again" },
  { t = clock - 5 * H, k = "quit", a = "Again" },
}
test(BL.Scan(log) == 2, "two quick exits found")
local spy = BL.Get("spy")
test(spy and spy.k == "q" and spy.l - spy.j == 3 * H and spy.g == "Blacktide", "quick exit with its times and guild")
test(not BL.Merge({ n = "Geralak", g = "Artissanus Gherrae", k = "q", j = 1, l = 2 }), "a quick exit of a guild outside the Company: never kept")
test(not BL.Merge({ n = "?", g = "The Tide Rises", k = "q", j = 1, l = 2 }), "a quick exit with no name: never kept")
test(BL.Get("Again").inv == "Ofi", "who invited them")
test(not BL.Get("Slow") and not BL.Get("Kicked"), "long stays and removals are not quick exits")
test(#paced == 4 and paced[1][2] == "BLE", "shared by whisper with my officers online and the other guild's")
local sentTo = {}
for _, p in ipairs(paced) do sentTo[p[1]] = true end
test(sentTo.Ofi and sentTo.Tidal and not sentTo.Member and not sentTo.Me, "only officers, never members")
test(BL.Scan(log) == 0, "reading the log again adds nothing")

-- officer decisions
test(BL.Mark("Spy", "watched our raid prep") and BL.Get("spy").k == "b" and BL.Get("spy").r == "watched our raid prep", "an officer blacklists with a reason")
test(BL.Get("spy").j == spy.j and BL.Get("spy").l == spy.l, "keeps when they came and went")
clock = clock + 10
BL.Scan({ { t = clock - 3 * H, k = "join", a = "Spy" }, { t = clock - 2 * H, k = "quit", a = "Spy" } })
test(BL.Get("spy").k == "b" and BL.Get("spy").l == clock - 2 * H, "a new quick exit never undoes the blacklist")
clock = clock + 10
test(BL.Clear("Again") and BL.Get("again").k == "x", "an officer takes someone off")
officer = false
test(not BL.Mark("Member", "x") and not BL.Clear("Spy") and BL.Scan(log) == 0, "members cannot mark, clear or scan")
officer = true

-- receiving: only Company officers, only by whisper
local function ble(from, dist, name, kind, at)
  handlers.BLE(from, dist, "k", name, "The Tide Rises", kind, tostring(clock - 5 * H), tostring(clock - 4 * H), "", "MAGE", "20", "spy", from, tostring(at))
end
ble("Member", "WHISPER", "Planted", "b", clock)
ble("Tidal", "GUILD", "Planted", "b", clock)
test(not BL.Get("Planted"), "nothing from members or outside a whisper")
ble("Tidal", "WHISPER", "TideSpy", "b", clock)
test(BL.Get("tidespy") and BL.Get("tidespy").g == "The Tide Rises" and BL.Get("tidespy").c == "MAGE", "a signed officer of The Tide Rises shares one")
ble("Tidal", "WHISPER", "TideSpy", "x", clock - 100)
test(BL.Get("tidespy").k == "b", "an older change loses")
ble("Ofi", "WHISPER", "TideSpy", "x", clock + 1)
test(BL.Get("tidespy").k == "x", "a newer change wins")
officer = false
ble("Ofi", "WHISPER", "Other", "b", clock)
test(not BL.Get("Other"), "a member's client takes nothing")
officer = true

-- the login digest: send what they lack, ask once for what I lack
paced, whispers = {}, {}
handlers.BLV("Tidal", "WHISPER", "k", "0", "0", "")
local shared = 0
for _, p in ipairs(paced) do if p[1] == "Tidal" and p[2] == "BLE" then shared = shared + 1 end end
test(shared == 3 and #whispers == 0, "an empty officer gets everything")
paced, whispers = {}, {}
handlers.BLV("Tidal", "WHISPER", "k", tostring(clock + 999), "9", "")
test(#paced == 0 and whispers[1][2] == "BLV" and whispers[1][5] == "r", "a fuller officer is asked for theirs")
whispers = {}
handlers.BLV("Tidal", "WHISPER", "k", tostring(clock + 999), "9", "r")
test(#whispers == 0, "an answer is never answered (no loops)")
handlers.BLV("Member", "WHISPER", "k", "0", "0", "")
test(#whispers == 0, "members get nothing")

-- someone on the list is back in a guild roster
B.roster.Spy = { online = false, rankIndex = 9, class = "ROGUE", level = 12 }
BL.CheckRoster()
test(#alerts == 1 and alerts[1].title == "bl_title" and alerts[1].chat:find("bl_back_black", 1, true)
  and alerts[1].chat:find("watched our raid prep", 1, true), "officers are warned, with the reason (one banner, its one chat line)")
local printed = #prints
BL.CheckRoster()
test(#alerts == 1 and #prints == printed, "once per session, and no second chat line")
B.roster.Again = { online = true, rankIndex = 9 }
BL.CheckRoster()
test(#alerts == 1, "nobody is warned about someone taken off the list")

-- not again at the next login, until they leave and come back
local function relog() assert(loadfile("Blacklist.lua"))("Blacktide", B); BL = B.Blacklist end
relog()
BL.CheckRoster()
test(#alerts == 1, "the next login doesn't warn again about the same return")
local e = BL.Get("spy"); e.l = clock + 3600     -- (they left again, and are back)
relog()
BL.CheckRoster()
test(#alerts == 2, "a new return warns again")
-- a quick exit back: one chat line, no banner, no sound
BL.Scan({ { t = clock - 5 * 3600, k = "join", a = "Clint" }, { t = clock - 3 * 3600, k = "quit", a = "Clint" } })
B.roster.Clint = { online = true, rankIndex = 9 }
local before = #prints
BL.CheckRoster()
test(#alerts == 2 and #prints == before + 1 and prints[#prints]:find("bl_back_quick", 1, true), "a quick exit back: one chat line, no banner")
relog()
BL.CheckRoster()
test(#prints == before + 1, "and only once, not at every login")

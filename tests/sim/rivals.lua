-- Rivals: kills and deaths against enemy guilds, read and shared (stand-alone: the real Rivals.lua)
local noop = function() end
local stub = function() return setmetatable({}, { __index = function() return noop end }) end
CreateFrame = stub
C_Timer = { After = noop, NewTicker = stub }
local clock = 100
GetTime = function() return clock end
GetNormalizedRealmName = function() if SIM_REALM then return "Realm" end end
GetRealmName = function() return SIM_REALM and "Realm" or "" end
local NOW = 1800000000
local timers = {}
local function run(secs)
  local stop = clock + secs
  while true do
    local best
    for i, t in ipairs(timers) do if t.at <= stop and (not best or t.at < timers[best].at) then best = i end end
    if not best then break end
    local t = table.remove(timers, best)
    clock = t.at
    t.fn()
  end
  clock = stop
end
-- the game
local inInstance = false
IsInInstance = function() return inInstance end
local GUIDS = { ["Player-1-AAA"] = "Grimgor", ["Player-1-BBB"] = "Snik Toby", ["Player-1-OWN"] = "Mem" }
GetPlayerInfoByGUID = function(g) local n = GUIDS[g]; if n then return "Orc", "ROGUE", "Orc", "Orc", 2, n, "" end end
local ownPet = "Pet-1-WOLF"
UnitGUID = function(u)
  if u == "player" then return "Player-1-ME" elseif u == "pet" then return ownPet
  elseif u == "party1" then return "Player-1-OWN" elseif u == "partypet1" then return "Pet-1-MEMCAT" end
end
UnitExists = function(u) return u == "pet" or u == "party1" or u == "partypet1" end
IsInRaid = function() return false end
UnitLevel = function() return 0 end
UnitClass = function() return nil end
GetGuildInfo = function() return nil end
GetZoneText = function() return "Hillsbrad" end
local recap
C_DeathRecap = { GetRecapEvents = function(id) return recap end }

local events, handlers, sent, fleetSent, whispers, killed, witnessed = {}, {}, {}, {}, {}, {}, {}
local officer = false
BT = setmetatable({
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,   -- (Core.lua: a unit call, no secrets here)
  db = { seen = { Grimgor = { guild = "Bloodfang", enemy = true, class = "ROGUE" }, ["Red Hand"] = { guild = "Bloodfang", enemy = true, class = "WARRIOR", level = 60 },
                  ["Friend Ly"] = { guild = "Blue", enemy = false } } },
  roster = { Me = { rankIndex = 7 }, Mem = { rankIndex = 7 }, Boss = { rankIndex = 0 } },
  me = "Me",
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k) return k end,
  Now = function() return NOW + clock end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  Short = function(n) return (tostring(n):gsub("%-[^%-]*$", "")) end,
  IsMe = function(n) return n == "Me" end,
  GuildName = function() return "Blacktide" end,
  InGuild = function() return true end,
  HasSisterGuild = function() return true end,
  IsSisterGuild = function(g) return g == "The Tide Rises" end,
  IsOfficerName = function(n) return n == "Boss" end,
  RealOfficerSelf = function() return officer end,
  WhisperTarget = function(n) return n end,
  On = function(ev, fn) events[ev] = fn end,
  UnitFullName = function(u) if u == "party1" then return "Mem" end end,
  After = function(s, fn) timers[#timers + 1] = { at = clock + s, fn = fn } end,
  Err = function(w, e) print("ERR", w, e) end,
  UI = setmetatable({ colors = { accent = { 1, 1, 1 }, dim = { 1, 1, 1 } } }, { __index = function() return noop end }),
}, { __index = function() return noop end })
BT.Comms = setmetatable({
  On = function(k, fn) handlers[k] = fn end,
  Broadcast = function(kind, ...) sent[#sent + 1] = { kind, ... } end,
  Fleet = function(kind, ...) fleetSent[#fleetSent + 1] = { kind, ... } return true end,
  Whisper = function(to, kind, ...) whispers[#whispers + 1] = { to, kind, ... } end,
  fromOwn = true,
}, { __index = function() return noop end })
BT.Bounty = { FindUnit = function() return nil end, ZoneText = function() return "Hillsbrad" end,
              KillDetected = function(n) killed[#killed + 1] = n end, NoteDeath = function(n) witnessed[#witnessed + 1] = n end }
assert(loadfile("Security.lua"))("Blacktide", BT)
assert(loadfile("Rivals.lua"))("Blacktide", BT)
local R = BT.Rivals
local function count(k) local n = 0; for _, e in pairs(BT.db.rivals.ev) do if not k or e.k == k then n = n + 1 end end return n end

-- 1. my killing blow (or my pet's): a kill, told to the guild and the Fleet, and the bounty claimed
events.PARTY_KILL(nil, "Player-1-ME", "Player-1-AAA")
check(count("K") == 1 and sent[#sent][1] == "RK" and sent[#sent][3] == "Grimgor" and fleetSent[#fleetSent][1] == "RK", "rivals: my kill is counted and told to the guild and the Fleet")
check(killed[1] == "Grimgor", "rivals: my kill claims a bounty on them (the game's own PARTY_KILL)")
clock = clock + 1
events.PARTY_KILL(nil, "Pet-1-WOLF", "Player-1-BBB")
check(count("K") == 2, "rivals: my pet's killing blow is mine too")
-- 2. a groupmate's kill: I saw it, I am not the killer
events.PARTY_KILL(nil, "Player-1-MATE", "Player-1-AAA")
check(count("K") == 2 and witnessed[#witnessed] == "Grimgor", "rivals: a groupmate's kill on a player is a death I saw (the bounty picture)")
events.UNIT_DIED(nil, "Player-1-BBB")
check(witnessed[#witnessed] == "Snik Toby", "rivals: a player dying in front of me is passed to the Bounty Board")
-- 3. never in an instance or a battleground
inInstance = true
events.PARTY_KILL(nil, "Player-1-ME", "Player-1-BBB")
check(count("K") == 2, "rivals: nothing counts in instances or battlegrounds")
inInstance = false
-- 4. my death: the game's death recap names the killer
local function die(r, id)
  recap = r
  if id then events.CHAT_MSG_SYSTEM(nil, "You died. |Hdeath:" .. id .. "|h[Death Recap]|h") end
  events.PLAYER_DEAD()
  run(2)
end
die({ { sourceName = "Mob", overkill = 0 }, { sourceName = "Grimgor", sourceGUID = "Player-1-AAA", overkill = 120 } }, 7)
check(count("D") == 1 and sent[#sent][1] == "RDE" and sent[#sent][3] == "Grimgor", "rivals: the death recap's killing blow counts as a death to them")
check(R.LastKiller() and R.LastKiller().name == "Grimgor", "rivals: the auto bounty hears who really killed me")
clock = clock + 5
die({ { sourceName = "Defias Thug", sourceGUID = "Creature-0-1", overkill = 50 } }, 8)
check(count("D") == 1, "rivals: a death to a mob is not counted")
clock = clock + 5
die({ { sourceName = "Unknown Guy", overkill = 50 } }, 9)
check(count("D") == 1, "rivals: a name never seen as a player (no GUID) is not counted")
clock = clock + 5
die({ { sourceName = "Friend Ly", overkill = 50 } }, 10)
check(count("D") == 1, "rivals: someone of my own side is not counted")
clock = clock + 5
die({ { sourceName = "Red Hand", overkill = 50 } }, 11)
local rh
for _, e in pairs(BT.db.rivals.ev) do if e.e == "Red Hand" then rh = e end end
check(rh and rh.k == "D" and rh.g == "Bloodfang" and rh.c == "WARRIOR", "rivals: an enemy seen before counts, with the guild we saw them in")

-- 5. hearing guildmates and the other ship
local T = NOW + clock
local function hear(kind, sender, dist, t, enemy, guild, class, ch, from, verified)
  BT.Comms.fromChannel, BT.Comms.fromGuild, BT.Comms.fromVerified, BT.Comms.fromOwn = ch, from, verified, ch == nil
  handlers[kind](sender, dist, "x", t, enemy, guild, class, 60, "Hillsbrad", "Orc")
  BT.Comms.fromChannel, BT.Comms.fromGuild, BT.Comms.fromVerified, BT.Comms.fromOwn = nil, nil, true, true
end
local before = count()
hear("RDE", "Mem", "GUILD", T - 10, "Grimgor", "Bloodfang", "ROGUE")
check(count() == before + 1, "rivals: a guildmate's death is heard")
hear("RDE", "Stranger", "GUILD", T - 11, "Grimgor", "Bloodfang", "ROGUE")
check(count() == before + 1, "rivals: someone not on the roster is not heard")
hear("RK", "Tess", "CHANNEL", T - 12, "Grimgor", "Bloodfang", "ROGUE", "fleet", "The Tide Rises", true)
local tess
for _, e in pairs(BT.db.rivals.ev) do if e.m == "Tess" then tess = e end end
check(tess and tess.s == "The Tide Rises", "rivals: the other ship's verified member is heard, under their ship")
before = count()
hear("RK", "Fake", "CHANNEL", T - 13, "Grimgor", "Bloodfang", "ROGUE", "fleet", "The Tide Rises", false)
hear("RK", "Wolf", "CHANNEL", T - 14, "Grimgor", "Bloodfang", "ROGUE", "community", "Sea Wolves", true)
check(count() == before, "rivals: an unverified sender, or the Armada channel, is not heard")
hear("RK", "Mem", "GUILD", T + 99999, "Grimgor", "Bloodfang", "ROGUE")
hear("RK", "Mem", "GUILD", "nan", "Grimgor", "Bloodfang", "ROGUE")
hear("RK", "Mem", "GUILD", T - 60 * 86400, "Grimgor", "Bloodfang", "ROGUE")
hear("RK", "Mem", "GUILD", T - 15, "Boss", "Bloodfang", "ROGUE")
check(count() == before, "rivals: dates in the future or too old, and our own guildmates as 'enemies', are refused")
hear("RK", "Mem", "GUILD", T - 16, "Evil One", "Evil|cffff0000Guild", "NOTACLASS")
local ev1
for _, e in pairs(BT.db.rivals.ev) do if e.e == "Evil One" then ev1 = e end end
check(ev1 and ev1.g == "" and ev1.c == "", "rivals: a guild name with escapes and an unknown class are dropped (counted as no guild)")
hear("RK", "Mem", "GUILD", T - 16, "Evil One", "Evil Guild", "ROGUE")
check(count() == before + 1, "rivals: the same event twice counts once")
for i = 1, 50 do hear("RK", "Mem", "GUILD", T - 100 - i, "Flood" .. i, "Spam", "ROGUE") end
local fl = 0
for _, e in pairs(BT.db.rivals.ev) do if e.g == "Spam" then fl = fl + 1 end end
check(fl > 0 and fl < 50, "rivals: one member can't flood the counts (" .. fl .. " of 50 taken)")

-- 6. a login: answers by whisper only while I asked
before = count()
hear("RK", "Boss", "WHISPER", T - 20, "Late One", "Bloodfang", "ROGUE")
check(count() == before, "rivals: a whisper nobody asked for is ignored")
R.Ask()
check(sent[#sent][1] == "RQ", "rivals: a login asks the guild what it missed")
hear("RK", "Boss", "WHISPER", T - 20, "Late One", "Bloodfang", "ROGUE")
check(count() == before + 1, "rivals: guildmates' answers to my login are heard")
local w0 = #whispers
handlers.RQ("Mem", "GUILD", "x", 0)
run(15)
local mineOnly = #whispers > w0
for i = w0 + 1, #whispers do if whispers[i][1] ~= "Mem" then mineOnly = false end end
check(mineOnly and #whispers - w0 <= 20, "rivals: I answer a guildmate's login with my own events, by whisper (" .. (#whispers - w0) .. ")")

-- 7. the marked rival: officers only
officer = false
check(R.Track("Bloodfang") == false, "rivals: a member can't mark the rival")
handlers.RT("Mem", "GUILD", "x", NOW + clock, "Bloodfang")
check(R.Tracked() == nil, "rivals: a member's RT is ignored")
handlers.RT("Boss", "GUILD", "x", NOW + clock + 99999, "Bloodfang")
check(R.Tracked() == nil, "rivals: an RT from the future is ignored")
handlers.RT("Boss", "GUILD", "x", NOW + clock, "Bloodfang")
check(R.Tracked() == "Bloodfang", "rivals: an officer's RT marks our rival")

-- 8. no witnesses (as Grudgekeeper): a guildmate's kill or death counts as
-- reported; nobody vouches, an old client's RW changes nothing
local function rk(sender, t, enemy, vg)
  BT.Comms.fromChannel, BT.Comms.fromOwn = nil, true
  handlers.RK(sender, "GUILD", "x", t, enemy, "Bloodfang", "ROGUE", 60, "Hillsbrad", "Orc", vg)
end
local function evOf(m, k, t, e) return BT.db.rivals.ev[R.EventKey(m, k, t, e)] end
GUIDS["Player-1-CCC"] = "Witnessed One"
clock = clock + 700                                    -- (a new budget window for Mem)
T = NOW + clock
local sentBefore = #sent
events.PARTY_KILL(nil, "Player-1-OWN", "Player-1-CCC")          -- I saw Mem's killing blow ...
rk("Mem", T, "Witnessed One", "Player-1-CCC")                     -- ... then Mem says so
local rw = false
for k = sentBefore + 1, #sent do if sent[k][1] == "RW" then rw = true end end
check(evOf("Mem", "K", T, "Witnessed One") and not rw, "no witnesses: a guildmate's kill counts, nobody vouches (no RW)")
rk("Mem", T + 3, "Grimgor", "Player-1-AAA")                       -- nobody of us saw that one
check(evOf("Mem", "K", T + 3, "Grimgor") ~= nil, "no witnesses: a kill nobody saw counts all the same")
BT.Comms.fromChannel, BT.Comms.fromOwn = nil, true
handlers.RDE("Mem", "GUILD", "x", T + 5, "Grimgor", "Bloodfang", "ROGUE", 60, "Hillsbrad", "Orc")
check(evOf("Mem", "D", T + 5, "Grimgor") ~= nil, "no witnesses: a guildmate's death counts")
local c8 = #R.Counted(0)
handlers.RW("Boss", "GUILD", "x", "Mem", T + 3, "K", "Grimgor")
check(#R.Counted(0) == c8, "no witnesses: an old client's RW changes nothing")

-- 9. live events only just happened; a day's farming of one enemy counts 3
clock = clock + 700
T = NOW + clock
local c0 = #R.Counted(0)
rk("Mem", T - 3600, "Too Old Live", "Player-1-OLD")
check(evOf("Mem", "K", T - 3600, "Too Old Live") == nil, "limits: a live event from an hour ago is refused (only a login's catch-up may be older)")
for i = 1, 6 do rk("Mem", T - i, "Farmed", "Player-1-F" .. i) end
local farmed = 0
for _, e in ipairs(R.Counted(0)) do if e.e == "Farmed" then farmed = farmed + 1 end end
check(farmed == 3, "limits: one member's kills of the same enemy count 3 a day (" .. farmed .. ")")
for i = 1, 20 do rk("Mem", T - 10 - i, "Many" .. i, "Player-1-M" .. i) end
local many = 0
for _, e in pairs(BT.db.rivals.ev) do if e.e:find("^Many") then many = many + 1 end end
check(many < 20, "limits: at most 12 own events in 10 minutes (" .. many .. " of 20 taken, with the 7 before)")

-- 10. the counts: their worst and the bounty by every death they caused
local gs = R.Guilds(0)
check(gs[1].g == "Bloodfang" and gs[1].tracked and gs[1].killedUs >= 2, "rivals: the marked rival first, with what they did to us")
check(gs[1].worst and gs[1].worst.name == "Grimgor", "rivals: their worst is by the deaths they caused")
check(gs[#gs].g == "", "rivals: 'no guild seen' goes last")
local v = R.Versus("Bloodfang", 0)
check(v.killedUs >= 2 and v.weKilled >= 1 and v.worst.name == "Grimgor" and v.fights[1].t >= v.fights[#v.fights].t,
  "rivals: one guild versus the Fleet: the score, the latest fights first")
do
  local gp
  for _, p in ipairs(v.players) do if p.name == "Grimgor" then gp = p end end
  local sc = R.PlayerScore("Grimgor")
  check(gp and sc.killedUs == gp.killedUs and sc.weKilled == gp.weKilled and sc.last > 0, "rivals: one enemy's score for the bounty poster matches the guild's view")
  check(R.PlayerScore("Nobody At All").killedUs == 0 and R.PlayerScore(nil).weKilled == 0, "rivals: someone never fought scores nothing")
end
local offered
BT.Roleplay = { OfferAutoBounty = function(info) offered = info end }
R.OfferBounty({ name = "Red Hand", killedUs = 0 }, "Bloodfang")
check(offered and offered.reason == "rivals_bounty_reason_none", "bounty: no deaths, no count in the reason")
R.OfferBounty(v.worst, "Bloodfang")
check(offered.reason == "rivals_bounty_reason", "bounty: the deaths they caused go in the reason")

-- 11. officers void a member's events; the audit
officer = false
check(R.Void("Mem", 24) == false, "void: a member can't void")
handlers.RX("Mem", "GUILD", "x", NOW + clock, "Mem", 1, NOW + clock)
local cv = #R.Counted(0)
handlers.RX("Boss", "GUILD", "x", NOW + clock + 99999, "Mem", 1, NOW + clock)
check(#R.Counted(0) == cv, "void: a member's RX, or one from the future, is ignored")
handlers.RX("Boss", "GUILD", "x", NOW + clock, "Mem", 1, NOW + clock)
local memLeft = 0
for _, e in ipairs(R.Counted(0)) do if e.m == "Mem" then memLeft = memLeft + 1 end end
check(memLeft == 0 and #R.Counted(0) < cv, "void: an officer's RX takes the member's events out of every count")
handlers.RX("Boss", "GUILD", "x", NOW + clock + 1, "Mem", 0, 0)
check(#R.Counted(0) == cv, "void: and it can be restored")
local audit = R.Audit(0)
local am
for _, a in ipairs(audit) do if a.name == "Mem" then am = a end end
check(am and am.flags.farm and am.flags.burst and am.flagged and audit[1].flagged, "audit: farming and bursts are flagged, flagged members first")
officer = true
check(R.Void("Mem", 24) == true and sent[#sent][1] == "RX", "void: an officer voids and tells the Fleet")
-- 12. the leaderboard: every kill and every verified bounty score
BT.db.bounties = { bb = { id = "bb", target = "X", status = "slain", verified = true, slainBy = "Mem", slainAt = NOW + clock, reward = 100 } }
local lb = R.Leaderboard(0)
local mem
for _, r in ipairs(lb) do if r.name == "Mem" then mem = r end end
check(mem and mem.bounties == 1 and mem.points == mem.kills * R.POINTS.kill + R.POINTS.bounty, "leaderboard: points = every kill and verified bounties")
-- Grudgekeeper's pages: News, my Grudges, my record
local news = R.News(0)
check(#news > 0 and news[1].t >= news[#news].t, "news: the latest kills and deaths, newest first")
check(#R.News(0, 2) == 2, "news: as many as asked")
local savedMe = BT.me
R.Void("Mem", nil, true)                               -- (the audit above voided Mem: restored)
BT.me = "Mem"
local gr = R.Grudges(0)
local gg
for _, g in ipairs(gr) do if g.name == "Grimgor" then gg = g end end
check(gg and gg.killedMe >= 1 and gg.iKilled >= 1 and gg.guild == "Bloodfang", "grudges: my own enemies, who killed me and whom I killed")
local prof = R.Profile("Mem", 0)
check(prof and prof.name == "Mem" and prof.rank >= 1, "you: my record is my leaderboard row")
check(R.Profile("Nobody At All", 0) == nil, "you: never fought, no record")
BT.me = savedMe
check(lb[1].points >= lb[#lb].points and lb[1].rank == 1, "leaderboard: sorted by points")
-- the pages themselves (the real UI code on stand-in frames): every page
-- builds, refreshes and draws its rows from the real counts
do
  local function any()
    return setmetatable({}, { __index = function(t, k) local v = any(); rawset(t, k, v); return v end,
                              __call = function() return any() end })
  end
  local lists = {}
  local savedMT, savedCF, savedPlates = getmetatable(BT.UI), CreateFrame, BT.Plates
  BT.UI.VList = function() local l = any(); lists[#lists + 1] = l; return l end      -- (Rivals.lua holds this very table)
  setmetatable(BT.UI, { __index = function() return function() return any() end end })
  CreateFrame = function() return any() end
  BT.Plates = any()
  BT.BountyPay = { Unpaid = function() return {} end, Total = function(b) return b.reward or 0 end }
  local host = R.Embed(any())
  check(host and host.embedded and #lists == 7, "rivals ui: the pages build inside the board (" .. #lists .. " lists)")
  local list, pList, nList, gList, hList, uList, aList = lists[1], lists[2], lists[3], lists[4], lists[5], lists[6], lists[7]
  local function row() return { cols = { any(), any(), any(), any(), any(), any() } } end
  officer = true
  local ok, err = pcall(function()
    for _, page in ipairs({ "guilds", "news", "grudges", "hunters", "you", "unpaid", "audit", "Bloodfang" }) do
      R.Show(page)
      host.ctx.onAction("DOWN")
    end
    local m, g = R.Mode()
    assert(m == "guilds" and g == "Bloodfang", "a guild's name opens it on the guilds page")
    list.render(row(), R.Guilds(0)[1])
    pList.render(row(), R.Versus("Bloodfang", 0).players[1])
    for _, e in ipairs(R.News(0, 20)) do nList.render(row(), e) end
    hList.render(row(), R.Leaderboard(0)[1])
    aList.render(row(), R.Audit(0)[1])
    local savedMe = BT.me
    BT.me = "Mem"
    R.Show("grudges")
    gList.render(row(), R.Grudges(0)[1])
    R.Show("you")
    BT.me = savedMe
    host.ctx.onAction("ACCEPT")
    host.ctx.onAction("BACK")
  end)
  check(ok, "rivals ui: every page refreshes and draws its rows" .. (ok and "" or (": " .. tostring(err))))
  officer = false
  BT.UI.VList = nil
  setmetatable(BT.UI, savedMT)
  CreateFrame, BT.Plates, BT.BountyPay = savedCF, savedPlates, nil
  host.IsShown = function() return false end          -- (the rest of this file runs with the pages closed)
end
-- 13. Hunter / warlock pet kills survive a delayed final blow, but only
-- for a GUID we actually observed as our own pet, and only briefly.
BT.db.rivals.ev = {}
events.PLAYER_ENTERING_WORLD()
local before = count("K")
ownPet = nil
events.UNIT_PET(nil, "player")
clock = clock + 1
events.PARTY_KILL(nil, "Pet-1-WOLF", "Player-1-AAA")
check(count("K") == before + 1 and killed[#killed] == "Grimgor", "rivals: recently despawned own pet receives full kill credit and claims bounty")
events.PARTY_KILL(nil, "Pet-1-WOLF", "Player-1-AAA")
check(count("K") == before + 1, "rivals: duplicate party kill in same second counts once")
clock = clock + 6
events.PARTY_KILL(nil, "Pet-1-WOLF", "Player-1-BBB")
check(count("K") == before + 1, "rivals: expired pet GUID does not grant kill credit")
ownPet = "Pet-1-NEW"
events.UNIT_PET(nil, "player")
events.PARTY_KILL(nil, "Pet-1-NEW", "Player-1-BBB")
check(count("K") == before + 2, "rivals: swapped-in own pet gets full kill credit")
events.PARTY_KILL(nil, "Pet-1-OTHER", "Player-1-AAA")
check(count("K") == before + 2, "rivals: unknown or other player's pet is not my kill")
ownPet = nil
events.UNIT_PET(nil, "player")
events.PLAYER_ENTERING_WORLD()
clock = clock + 1
events.PARTY_KILL(nil, "Pet-1-NEW", "Player-1-AAA")
check(count("K") == before + 2, "rivals: pet ownership cache never crosses world entry")
BT = nil

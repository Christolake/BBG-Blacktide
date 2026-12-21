-- Bounties: who may rewrite one, and who owns it (stand-alone)
local noop = function() end
CreateFrame = function() return setmetatable({}, { __index = function() return noop end }) end
C_Timer = { After = noop, NewTicker = function() return setmetatable({}, { __index = function() return noop end }) end }
GetTime = function() return 0 end
GetNormalizedRealmName = function() if SIM_REALM then return "Realm" end end
GetRealmName = function() return SIM_REALM and "Realm" or "" end
local NOW = 1800000000
local officer = "Lakynn Timesong"                -- (two words: WoW Forever names)
BT = setmetatable({
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,   -- (Core.lua: a unit call, no secrets here)
  db = { bounties = {} },
  roster = { [officer] = { rankIndex = 1 }, Mem = { rankIndex = 7 } },
  Config = { bounty = {} },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k) return k end,
  Now = function() return NOW end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  Short = function(n) return (tostring(n):gsub("%-[^%-]*$", "")) end,
  IsOfficerName = function(n) local r = n and BT.roster[n]; return r ~= nil and r.rankIndex <= 3 end,
  IsOfficerSelf = function() return false end,
  GuildName = function() return "Blacktide" end,
  Err = function(w, e) print("ERR", w, e) end,
  UI = setmetatable({}, { __index = function() return noop end }),
  Network = { ShowsBanners = function() return true end },
}, { __index = function() return noop end })
local handlers = {}
BT.Comms = { On = function(k, fn) handlers[k] = fn end, Community = noop, Broadcast = noop, fromOwn = true }
assert(loadfile("Security.lua"))("Blacktide", BT)
assert(loadfile("Bounty.lua"))("Blacktide", BT)

-- Formatting is exact, including copper-only bounties, with or without the game's helper.
local coins = BT.Bounty.Money(12345)
check(coins:find("1|TInterface\\MoneyFrame\\UI-GoldIcon:0|t",1,true) and coins:find("23|TInterface\\MoneyFrame\\UI-SilverIcon:0|t",1,true) and coins:find("45|TInterface\\MoneyFrame\\UI-CopperIcon:0|t",1,true), "bounty: gold, silver and copper rendered as coin icons")
check(BT.Bounty.Money(3):find("3|TInterface\\MoneyFrame\\UI-CopperIcon:0|t",1,true) and not BT.Bounty.Money(3):find("GoldIcon",1,true), "bounty: copper-only amount is not rounded to zero gold")
check(BT.Bounty.Money(0) == BT.L.bounty_no_reward, "bounty: zero gold retains no-reward label")

-- B1: sender, dist, gk, id, rev, target, race, class, level, sex, guild, rank, by, posted, expires, reward, payer
local function b1(sender, dist, own, fromGuild, rev, reward)
  BT.Comms.fromOwn, BT.Comms.fromGuild = own, fromGuild
  handlers.B1(sender, dist, "x", "b1", rev, "Victim", "Orc", "ROGUE", 30, 2, "Reds", "Grunt", officer, NOW - 100, 0, reward, officer)
  BT.Comms.fromOwn, BT.Comms.fromGuild = true, nil
end
b1(officer, "GUILD", true, nil, 1, 100)
local b = BT.Bounty.Get("b1")
check(b and b.target == "Victim" and b.from == nil, "bounty: my guild's officer posts a bounty (ours)")
-- the same name from another realm, on the community channel
b1(officer .. "-OtherRealm", "CHANNEL", false, "Sea Wolves", 5, 999)
check(b.from == nil and b.reward == 100, "bounty: '" .. officer .. "-OtherRealm' from another guild cannot take over our bounty")
-- even the exact same name, if it arrives as from another guild
b1(officer, "CHANNEL", false, "Sea Wolves", 6, 999)
check(b.from == nil and b.reward == 100, "bounty: a B1 from outside the guild never sets the owner of our bounty")
-- the real officer can still change it
b1(officer, "GUILD", true, nil, 7, 200)
check(b.from == nil and b.reward == 200, "bounty: our officer still updates it on the guild channel")
-- an allied guild's bounty arrives from outside and is marked theirs
BT.Comms.fromOwn, BT.Comms.fromGuild = false, "Sea Wolves"
handlers.B1("Wolf", "CHANNEL", "x", "b2", 1, "Other", "Orc", "ROGUE", 30, 2, "Reds", "Grunt", "Wolf", NOW - 100, 0, 50, "Wolf")
BT.Comms.fromOwn, BT.Comms.fromGuild = true, nil
check(BT.Bounty.Get("b2") and BT.Bounty.Get("b2").from == "Sea Wolves", "bounty: an allied guild's bounty stays theirs")
-- a first contact on the Armada channel never puts a bounty on the board
BT.Comms.fromOwn, BT.Comms.fromGuild, BT.Comms.fromVerified = false, "Sea Wolves", false
handlers.B1("NewWolf", "CHANNEL", "x", "b3", 1, "Other", "Orc", "ROGUE", 30, 2, "Reds", "Grunt", "NewWolf", NOW - 100, 0, 50, "NewWolf")
BT.Comms.fromOwn, BT.Comms.fromGuild, BT.Comms.fromVerified = true, nil, true
check(BT.Bounty.Get("b3") == nil, "bounty: none from a first contact (not verified)")
-- a kill another addon reported (Grudgekeeper): a claim waiting for confirmation, the bounty stays open
local b9 = BT.Bounty.Get("b1")
b9.status = "active"
BT.Bounty.ClaimUnconfirmed(b9, "Zedra", "Hillsbrad", "Grudgekeeper")
check(b9.status == "active" and b9.claim and b9.claim.by == "Zedra" and b9.claim.guild == "Grudgekeeper", "bounty: a kill reported by Grudgekeeper waits for confirmation, never closes it")
-- unread bounties (the minimap's count): someone else's, read when opened
BT.db.bountyUnread = nil
local mine = BT.Bounty.Get("b1")
mine.status = "active"
BT.IsMe = function(n) return n == "Me" end
BT.Bounty.Notice(mine, "new")
check(#BT.Bounty.Unread() == 1, "notices: a new bounty of someone else is unread")
BT.Bounty.Notice(BT.Bounty.Get("b2"), "new")
check(#BT.Bounty.Unread() == 1, "notices: an allied guild's bounty doesn't count")
BT.Bounty.MarkRead(mine.id)
check(#BT.Bounty.Unread() == 0, "notices: read once opened")
local own = { id = "own", target = "X", by = "Me", status = "active" }
BT.Bounty.Notice(own, "new")
check(#BT.Bounty.Unread() == 0, "notices: my own bounty is never unread for me")
BT.Bounty.Notice(mine, "claimed")
BT.Bounty.MarkAllRead()
check(#BT.Bounty.Unread() == 0, "notices: all marked read at once")
-- A skull must not erase a real level, nor invent one for an unknown enemy.
local B = BT.Bounty
BT.db.seen = {}
local prior = B.FindUnit
local priorRace,priorClass,priorLevel,priorSex = UnitRace,UnitClass,UnitLevel,UnitSex
local actual = 60
B.FindUnit = function() return "target" end
UnitRace = function() return "Orc","Orc",2 end
UnitClass = function() return "Warrior","WARRIOR" end
UnitLevel = function() return actual end
UnitSex = function() return 2 end
check(B.Lookup("HighEnemy").level == 60, "bounty: positive observed level cached")
actual = -1
check(B.Lookup("HighEnemy").level == 60 and BT.db.seen.HighEnemy.level == 60, "bounty: skull never overwrites last genuine level")
check(B.DisplayLevel({target="HighEnemy",level=0,posted=NOW}) == 60, "bounty: skull with saved level displays number")
check(B.DisplayLevel({target="HighEnemy",level=58,posted=NOW-1}) == 60, "bounty: fresher observation supersedes posted level")
check(B.DisplayLevel({target="HighEnemy",level=61,posted=NOW+1}) == 61, "bounty: newer posted numeric level preserved")
check(B.Lookup("NeverSeen").level == nil and B.DisplayLevel({target="NeverSeen",level=-1}) == nil, "bounty: unknown skull stays unknown")
check(B.DisplayLevel({target="NeverSeen",level=59}) == 59, "bounty: numeric posted level shown even if live unit hides it")
B.FindUnit = prior
UnitRace,UnitClass,UnitLevel,UnitSex = priorRace,priorClass,priorLevel,priorSex
-- Sync requests are limited, officers answer first and members still fall back.
local timers, sent, clock, isOfficer = {}, {}, 100, true
GetTime=function() return clock end
BT.After=function(delay, fn) timers[#timers+1]={delay=delay,fn=fn} end
BT.RealOfficerSelf=function() return isOfficer end
BT.Comms.Broadcast=function(kind) sent[#sent+1]=kind end
handlers.BQ("Stranger","GUILD","x")
handlers.BQ("Mem","CHANNEL","x")
check(#timers==0,"bounty sync: reject outsider and retired channel")
handlers.BQ("Mem","GUILD","x")
check(#timers==1 and timers[1].delay>=0.5 and timers[1].delay<=2.5,"bounty sync: officers answer first")
handlers.BQ("Mem","GUILD","x")
check(#timers==1,"bounty sync: duplicate request rate limited")
handlers.BZ("Stranger","GUILD")
timers[1].fn()
check(sent[1]=="BZ","bounty sync: unknown sender cannot cancel response")
clock=131; isOfficer=false
handlers.BQ("Mem","GUILD","x")
check(#timers==2 and timers[2].delay>=6 and timers[2].delay<=14,"bounty sync: members remain fallback")
handlers.BZ(officer,"GUILD")
local before=#sent; timers[2].fn()
check(#sent==before,"bounty sync: officer response suppresses fallback")
-- "Let an officer decide" is gone; the guild bank pays only for an officer who can use it
do
  local B = BT.Bounty
  local _, err = B.Save({ target = "Nodecide", reason = "x", reward = 0, payer = B.DECIDE })
  check(err == "bounty_err_reward", "bounty: no more 'let an officer decide'")
  local _, err2 = B.Save({ target = "Nobank", reason = "x", reward = 10000, payer = B.GUILDBANK })
  check(err2 == "bounty_err_bank", "bounty: a member can't pay from the guild bank")
  local oldOff, oldCan = BT.IsOfficerSelf, CanWithdrawGuildBankMoney
  BT.IsOfficerSelf = function() return true end
  CanWithdrawGuildBankMoney = function() return false end
  check(not B.CanUseBank(), "bounty: an officer whose rank can't take gold out of the bank can't either")
  CanWithdrawGuildBankMoney = function() return true end
  check(B.CanUseBank(), "bounty: an officer who can use the guild bank can")
  BT.IsOfficerSelf, CanWithdrawGuildBankMoney = oldOff, oldCan
end
-- Call for help: deaths in a row to the same enemy, all within five minutes
do
  local B = BT.Bounty
  BT.db.helpStreak = nil
  local t = 1000
  check(B.HelpStreak("Grimgor", t) == 1 and B.HelpStreak("Grimgor", t + 60) == 2, "help streak: two deaths to the same enemy")
  check(B.HelpStreak("Grimgor", t + 120) == 3, "help streak: the third in a row reaches the limit")
  check(B.HelpStreak("Grimgor", t + 180) == 4, "help streak: later deaths to them keep counting")
  check(B.HelpStreak("Skarn", t + 200) == 1, "help streak: another killer starts again")
  check(B.HelpStreak("Grimgor", t + 220) == 1, "help streak: in a row only, the earlier deaths are gone")
  BT.db.helpStreak = nil
  B.HelpStreak("Grimgor", t); B.HelpStreak("Grimgor", t + 200)
  check(B.HelpStreak("Grimgor", t + 400) == 2, "help streak: three deaths spread over more than five minutes don't count")
  check(B.HelpStreak("Grimgor", t + 450) == 3, "help streak: three within five minutes do")
  check(B.HelpStreak("Grimgor", t + 2000) == 1, "help streak: a death long after starts again")
  BT.db.helpStreak = nil
end
-- Auto bounty (1.3.13): N PvP deaths in the same zone within the window,
-- whoever the killers; the poster goes on the one who killed me most there
do
  local B = BT.Bounty
  BT.db.autoBounty, BT.db.pvpDeaths = 3, nil
  local t = 1000
  check(B.CountDeath("Grimgor", "Ashenvale", t) == nil, "auto bounty: one death, nothing")
  check(B.CountDeath("Skarn", "The Barrens", t + 60) == nil, "auto bounty: a death in another zone doesn't count here")
  check(B.CountDeath("Skarn", "Ashenvale", t + 120) == nil, "auto bounty: two deaths in the zone, nothing yet")
  local offer = B.CountDeath("Grimgor", "Ashenvale", t + 180)
  check(offer and offer.target == "Grimgor", "auto bounty: the third death in the zone offers the poster on whoever killed me most")
  check(B.CountDeath("Grimgor", "Ashenvale", t + 200) == nil, "auto bounty: asked once per streak")
  check(#BT.db.pvpDeaths == 2, "auto bounty: the other zone's death is kept, this zone's streak forgotten")
  BT.db.pvpDeaths = nil
  B.CountDeath("Grimgor", "Ashenvale", t)
  B.CountDeath("Skarn", "Ashenvale", t + 10)
  check(B.CountDeath("Vex", "Ashenvale", t + 2000) == nil, "auto bounty: deaths older than the window don't count")
  BT.db.pvpDeaths = nil
  B.CountDeath("Grimgor", "Ashenvale", t); B.CountDeath("Skarn", "Ashenvale", t + 10)
  offer = B.CountDeath("Vex", "Ashenvale", t + 20)
  check(offer and offer.target == "Vex", "auto bounty: a tie goes to the latest killer")
  BT.db.pvpDeaths, BT.db.autoBounty = nil, 0
  for i = 1, 5 do check(B.CountDeath("Grimgor", "Ashenvale", t + i) == nil, "auto bounty: off in Settings, never offered") end
  BT.db.autoBounty, BT.db.pvpDeaths = 2, nil
  local oldFor = B.ForTarget
  B.ForTarget = function(n) return n == "Grimgor" and {} or nil end
  B.CountDeath("Grimgor", "Ashenvale", t)
  check(B.CountDeath("Grimgor", "Ashenvale", t + 1) == nil, "auto bounty: never on someone already wanted")
  B.ForTarget, BT.db.pvpDeaths = oldFor, nil
end
BT = nil

-- Main/alt links between the two Fleet guilds (run after base.lua)
-- ---------------------------------------------------------------------------
--  Players: one account = Alice (Blacktide main) + Ali (The Tide Rises alt).
--  Bob officer of Blacktide, Tia officer of The Tide Rises, Mem a member,
--  Mallory a Tide Rises member who wants to pass as Alice's alt.
-- ---------------------------------------------------------------------------
local btRoster = { Alice = { rankIndex = 2 }, Bob = { rankIndex = 0 }, Mem = { rankIndex = 6 }, NewGuy = { rankIndex = 7 } }
local ttrRoster = { Ali = { rankIndex = 4 }, Tia = { rankIndex = 0 }, Mallory = { rankIndex = 5 },
                    Quiet = { rankIndex = 5, note = "alt of Bob" }, Lost = { rankIndex = 5, note = "" } }
local Alice = makeClient("Alice", "Blacktide", btRoster, 2)
local Bob = makeClient("Bob", "Blacktide", btRoster, 0)
local Mem = makeClient("Mem", "Blacktide", btRoster, 6)
local Ali = makeClient("Ali", "The Tide Rises", ttrRoster, 4)
local Tia = makeClient("Tia", "The Tide Rises", ttrRoster, 0)
local Mallory = makeClient("Mallory", "The Tide Rises", ttrRoster, 5)
-- Alice and Ali are one account: one saved account record
local acct = { chars = {
  ["Alice" .. RS .. ""] = { name = "Alice" .. RS .. "", guild = "Blacktide", rankIndex = 2, level = 60, class = "MAGE" },
  ["Ali" .. RS .. ""] = { name = "Ali" .. RS .. "", guild = "The Tide Rises", rankIndex = 4, level = 30, class = "ROGUE" },
} }
Alice.BT.db.account = acct
Ali.BT.db.account = acct

local function as(c, fn) GetGuildInfo = function() return c.guild, "", 0 end; UnitName = function() return c.me end; fn() end

check(select(1, Alice.BT.Links.MyMain()) == "Alice" .. RS .. "", "default main: the highest-ranked character in the main guild")

-- 1. Alice logs in, later Ali: each announces itself
as(Alice, function() Alice.BT.Links.Announce() end)
run(30)
local m, st = Mem.BT.Links.MainOf("Ali")
check(st == nil, "one side only (Alice said it, Ali not yet): not confirmed")
as(Ali, function() Ali.BT.Links.Announce() end)
run(30)
m, st = Mem.BT.Links.MainOf("Ali")
check(m == "Alice" and st == "confirmed", "both said it: Ali is a confirmed alt of Alice (seen in Blacktide)")
m, st = Tia.BT.Links.MainOf("Ali")
check(m == "Alice" and st == "confirmed", "and in The Tide Rises")
m, st = Mem.BT.Links.MainOf("Alice")
check(st == "main", "Alice is the main")
check(Mem.BT.Links.Tag("Ali"):find("Alice", 1, true) ~= nil, "chat shows the main beside the alt")

-- 2. Mallory claims to be Alice's alt: Alice never named Mallory
as(Mallory, function()
  Mallory.BT.Comms.Community("LK", Mallory.BT.Now(), 1, 1, "Alice" .. RS .. "", "Alice" .. RS .. "/Mallory" .. RS .. "")
  Mallory.BT.Comms.Broadcast("LK", Mallory.BT.Now(), 1, 1, "Alice" .. RS .. "", "Alice" .. RS .. "/Mallory" .. RS .. "")
end)
run(30)
m, st = Mem.BT.Links.MainOf("Mallory")
check(st == nil, "claiming to be someone's alt from one side only is never confirmed")
m, st = Mem.BT.Links.MainOf("Ali")
check(m == "Alice" and st == "confirmed", "and it doesn't break the real link")

-- 3. a newcomer asks; an officer answers; a member's relay is ignored
local New = makeClient("NewGuy", "Blacktide", btRoster, 7)
-- (the other ship's roster, as its officers pass it to every member: Crew.lua)
local function giveTTRRoster(c)
  local mem = {}
  for n in pairs(ttrRoster) do mem[n] = { name = n } end
  c.BT.db.crewRoster = { ["The Tide Rises"] = { t = c.BT.Now(), members = mem, n = 0 } }
end
giveTTRRoster(New)
as(New, function() New.BT.Links.Ask() end)
run(30)
m, st = New.BT.Links.MainOf("Ali")
check(m == "Alice" and st == "confirmed", "a newcomer gets the links from an officer")
local _, _, direct = New.BT.Links.MainOf("Ali")
local p = New.BT.Links.Player("Ali")
-- Both Alice and Bob are eligible officers; the randomized response delay
-- decides which one answers. Require a single authorized relay and no direct claim.
check(direct == false and p and #p.via == 1 and (p.via[1] == "Alice" or p.via[1] == "Bob"),
  "and knows they came through one authorized officer (not heard directly)")
local _, _, d2 = Mem.BT.Links.MainOf("Ali")
check(d2 == true, "a member who heard both characters has them as direct")
local r10 = New.BT.Now() + 10
deliver("NewGuy", "LKR", "GUILD", "Mem", table.pack("Mem" .. RS .. ">" .. r10 .. ">Blacktide>Bob" .. RS .. ">1>1>Bob" .. RS .. "/Mem" .. RS .. ";Bob" .. RS .. ">" .. r10 .. ">Blacktide>Bob" .. RS .. ">1>1>Bob" .. RS .. "/Mem" .. RS .. ""))
m, st = New.BT.Links.MainOf("Mem")
check(st == nil, "a member cannot pass on (forge) claims")

-- 4. guild note fallback (players without the addon)
m, st = Tia.BT.Links.MainOf("Quiet")
check(m == "Bob" and st == "note", "'alt of Bob' in a guild note: an unconfirmed link")

-- 5. the unlinked list (officer of The Tide Rises)
local names = {}
for _, r in ipairs(Tia.BT.Links.Unlinked()) do names[#names + 1] = r.name end
local list = table.concat(names, ",")
check(not list:find("Ali,") and list:find("Lost") and list:find("Mallory") and not list:find("Quiet"), "unlinked: omit mains recorded in notes (" .. list .. ")")
check(#Bob.BT.Links.Unlinked() == 0, "the list is for the alt guild only")
do
  for _, c in ipairs({ Tia, Mem }) do
    local b = c.BT
    local old, crew, relay, count, guild = b.roster, b.Crew, b.ChatRelay, b.rosterCount, b.rosterGuild
    local me = b.me
    b.me = c == Tia and "Ali" or "Alice"
    local home, alt = {Alice={}}, {Ali={}}
    b.rosterGuild, b.rosterCount = b.GuildName(), 1
    b.roster = c == Tia and alt or home
    local remote = c == Tia and home or alt
    b.Crew = {ChatRoster=function() end}
    check(not b.Links.ChatAllowed(), "missing sister roster pauses chat")
    check(b.Links.ChatSummary()=="chat_roster_waiting","missing sister roster has a reason")
    b.Crew.ChatRoster=function() return nil,nil,"stale" end
    check(b.Links.ChatSummary()=="chat_roster_stale","expired roster has a distinct reason")
    check(b.Company==b.Fleet,"Company preserves the Fleet module identity")
    if c==Tia then
      local identity=b.Identity
      b.Identity=function() return "fixture-domain" end
      local source=Mem.BT
      local previous={source.me,source.roster,source.rosterCount,source.rosterGuild,source.Identity,source.db.mainRoster}
      source.me,source.roster,source.rosterCount,source.rosterGuild,source.Identity="Alice",home,1,"Blacktide",b.Identity
      source.db.mainRoster=nil
      source.Links.SnapshotMainGuild()
      b.db.localChatMain=source.db.localChatMain
      source.me,source.roster,source.rosterCount,source.rosterGuild,source.Identity,source.db.mainRoster=unpack(previous,1,6)
      source.db.localChatMain=nil
      check(b.Links.ChatAllowed() and b.Links.UsesLocalMain(),"own main can restore personal access")
      local checkAccess,chan,join,lookup=b.ChannelAccess,b.db.fleetChan,JoinTemporaryChannel,GetChannelName
      local joined
      b.ChannelAccess=b.Links.ChannelAccess
      b.db.fleetChan={name="BBGFfixture",pw="fixture-only",rev=1}
      GetChannelName=function() return 0 end
      JoinTemporaryChannel=function(name,pw) joined=name=="BBGFfixture" and pw=="fixture-only" end
      b.Company.Join()
      check(joined,"same account can rejoin with cached credentials without another officer")
      b.ChannelAccess,b.db.fleetChan,JoinTemporaryChannel,GetChannelName=checkAccess,chan,join,lookup
      check(not b.Links.PublicCopyAllowed() and not b.Links.ChannelAccess(b.GuildName(),"Quiet"),"no public or third party access")
      b.Crew.SyncedAt=function() return b.Now() end
      check(not b.Links.ChatAllowed(),"a newer remote observation supersedes local proof")
      b.Crew.SyncedAt=nil
      b.db.localChatMain.at=b.Now()-86401
      check(not b.Links.ChatAllowed(),"local proof expires")
      b.db.localChatMain=nil
      b.Identity=identity
    end
    b.Crew.ChatRoster=function() return remote, 1 end
    b.ChatRelay = {}
    check(b.Links.ChatAllowed(), "current confirmed main allows chat in both directions")
    b.ChatRelay.Mode=function() return "off" end
    check(not b.Links.ChatAllowed(), "relay suspension includes direct chat")
    b.ChatRelay.Mode=nil
    b.rosterCount=2
    check(not b.Links.ChatAllowed(), "partial roster pauses chat")
    if c == Tia then
      b.roster = {Ali={}, Quiet=old.Quiet}
      local rows, state = b.Links.ChatAudit()
      check(state=="blocked" and #rows==1 and rows[1].short=="Quiet", "a note alone cannot unlock chat")
      check(b.Links.ChatAllowed() and b.Links.PublicCopyAllowed(), "unconfirmed alone does not stop sharing")
      b.ChatRelay.Option=function(k) return k=="strict" end
      b.roster.Quiet.online=false
      check(b.Links.PublicCopyAllowed() and not b.Links.ChannelAccess(b.GuildName(),"Quiet"),"offline pending alt does not block copies or gain access")
      b.roster.Quiet.online=true
      check(not b.Links.PublicCopyAllowed() and not b.Links.RelayAllowed(),"pending login stops broadcast")
      b.me="Quiet"
      check(not b.Links.ChatAllowed(), "only the unconfirmed alt loses direct access")
      b.me="Ali"
      b.roster, b.rosterCount, remote = alt, 1, {Former={}}
      b.ChatRelay.Option=nil
      check(not b.Links.ChatAllowed(), "departed main pauses chat")
      check(not b.Links.RelayAllowed(),"departed main blocks even with default policy")
    else
      b.rosterCount=1
      remote={Ali={},Quiet={}}
      b.Crew.ChatRoster=function() return remote, 2 end
      check(b.Links.ChatAllowed() and b.Links.PublicCopyAllowed(), "Blacktide keeps direct and guild chat")
      check(b.Links.ChatAuthorAllowed("The Tide Rises","Ali") and not b.Links.ChatAuthorAllowed("The Tide Rises","Quiet"), "check each TTR author independently")
      remote.Quiet.online=false
      check(b.Links.RelayAllowed(),"all online confirmed")
      remote.Quiet.online=true
      check(b.Links.RelayAllowed(),"unconfirmed online allowed by default")
      b.ChatRelay.Option=function(k) return k=="strict" end
      check(not b.Links.RelayAllowed() and b.Links.ChatAllowed(),"pending login stops outbound but keeps personal reading")
      b.Crew.ChatRoster=function(_,personal) if personal then return remote,2 end return nil,nil,"stale" end
      b.ChatRelay.Option=nil
      check(b.Links.RelayAllowed() and b.Links.PublicCopyAllowed(),"verified prior roster keeps relay active by default")
      b.ChatRelay.Option=function(k) return k=="fresh" end
      check(b.Links.ChatAllowed() and not b.Links.PublicCopyAllowed() and not b.Links.RelayAllowed(),"personal evidence cannot enable broadcast")
      check(b.Links.ChatAuthorAllowed("The Tide Rises","Ali") and not b.Links.ChannelAccess("The Tide Rises","Ali"),"personal evidence cannot grant channel credentials")
    end
    b.me=me
    b.roster, b.Crew, b.ChatRelay, b.rosterCount, b.rosterGuild = old, crew, relay, count, guild
  end
end

-- 6. the main must be in Blacktide
as(Ali, function() Ali.BT.Links.SetMain("Ali" .. RS .. "") end)
check(select(1, Ali.BT.Links.MyMain()) == "Alice" .. RS .. "", "a character of The Tide Rises cannot be chosen as main")
-- a modified client of the same player says its Tide Rises character is the main
local now = Ali.BT.Now()
deliver("Mem", "LK", "CHANNEL", "Ali", table.pack(now + 50, 1, 1, "Ali" .. RS .. "", "Alice" .. RS .. "/Ali" .. RS .. ""), { guild = "The Tide Rises", own = false })
m, st = Mem.BT.Links.MainOf("Ali")
check(m == "Alice" and st == "confirmed", "a main outside Blacktide is never taken, the Blacktide one stays")
-- an account with Tide Rises characters only: linked, but no confirmed main
deliver("Tia", "LK", "GUILD", "Lost", table.pack(now, 1, 1, "Lost" .. RS .. "", "Lost" .. RS .. "/Quiet" .. RS .. ""))
deliver("Tia", "LK", "GUILD", "Quiet", table.pack(now, 1, 1, "Lost" .. RS .. "", "Lost" .. RS .. "/Quiet" .. RS .. ""))
m, st = Tia.BT.Links.MainOf("Lost")
check(st == "nomain", "two Tide Rises characters linked to each other: no Blacktide main")
local un = {}
for _, r in ipairs(Tia.BT.Links.Unlinked()) do un[#un + 1] = r.short end
check(table.concat(un, ","):find("Lost") ~= nil, "and they stay on the unlinked list")

-- 7. a big account: 30 characters in several parts, and passed on in pieces
local big = {}
for i = 1, 30 do big[#big + 1] = "Charactername" .. i .. "" .. RS .. "" end
local list30 = table.concat(big, "/")
local function sendBig(name, guild, client)
  local parts = {}
  local cur = ""
  for _, n in ipairs(big) do
    if cur ~= "" and #cur + #n + 1 > 190 then parts[#parts + 1] = cur; cur = "" end
    cur = (cur == "") and n or (cur .. "/" .. n)
  end
  parts[#parts + 1] = cur
  for i, p in ipairs(parts) do for _, to in ipairs({ "Bob", "Alice", "Mem" }) do deliver(to, "LK", "GUILD", name, table.pack(now, i, #parts, "Charactername1" .. RS .. "", p)) end end
  return #parts
end
btRoster.Charactername1 = { rankIndex = 7 }
btRoster.Charactername2 = { rankIndex = 7 }
local np = sendBig("Charactername1", "Blacktide", "Bob")
sendBig("Charactername2", "Blacktide", "Bob")
m, st = Bob.BT.Links.MainOf("Charactername2")
check(np > 1 and m == "Charactername1" and st == "confirmed", "30 characters in " .. np .. " parts: linked")
check(#Bob.BT.Links.Player("Charactername1").members == 2, "(only the two that confirmed are in the group)")
local Late = makeClient("Late", "Blacktide", btRoster, 7)
btRoster.Late = { rankIndex = 7 }
as(Late, function() Late.BT.Links.Ask() end)
run(60)
m, st = Late.BT.Links.MainOf("Charactername2")
check(m == "Charactername1" and st == "confirmed", "a 30-name claim passed on by an officer arrives whole")
check(maxLen <= 250, "every message fits in 250 bytes (longest " .. maxLen .. ")")
-- broken packets
deliver("Mem", "LK", "GUILD", "Mallory", table.pack(now, 1, 9, "Mallory" .. RS .. "", "Mallory" .. RS .. ""))
check(Mem.BT.Links.Player("Mallory") == nil, "a claim in more than 8 parts is refused")
Bob.BT.Links.Decode("X" .. RS .. ">" .. now .. ">Blacktide>X" .. RS .. ">1>20>X" .. RS .. "/Y" .. RS .. "", "Bob" .. RS .. "")
check(Bob.BT.db.linkClaims["x"] == nil, "a passed-on claim in more than 8 parts is refused")

-- 8. old links: a claim nobody repeated for 400 days is dropped
Mem.BT.db.linkClaims["alice"].rev = now - 401 * 86400
Mem.BT.Links.Prune()
m, st = Mem.BT.Links.MainOf("Ali")
check(st ~= "confirmed", "a link not repeated for 400 days is dropped (it shows up as unlinked again)")

-- 9. the note holds the main's name (the company's habit)
ttrRoster.Noted = { rankIndex = 5, note = "Lakhae Sunblight" }
ttrRoster.Healer = { rankIndex = 5, note = "Healer main" }
m, st = Tia.BT.Links.MainOf("Noted")
check(m == "Lakhae Sunblight" and st == "note", "note 'Lakhae Sunblight': unconfirmed alt of Lakhae Sunblight")
m, st = Tia.BT.Links.MainOf("Healer")
check(st == nil, "note 'Healer main' is not taken for a name")
do
  local function pending(short)
    for _,r in ipairs(Tia.BT.Links.Unlinked()) do if r.short==short then return true end end
    return false
  end
  check(not pending("Noted") and pending("Healer"),"a name note clears the task, a role comment does not")
  ttrRoster.Healer.onote="Main: River Song"
  local who,status=Tia.BT.Links.MainOf("Healer")
  check(who=="River Song" and status=="note" and not pending("Healer"),"officer note suffices without granting confirmed status")
  ttrRoster.Healer.onote=nil
  check(pending("Healer"),"removing the only main note restores the task")
end

-- 10. one account, logged in Lakhae first (Lakynn unknown yet), then Lakynn
btRoster.Lakhae = { rankIndex = 3 }
ttrRoster.Lakynn = { rankIndex = 2 }
local Lakhae = makeClient("Lakhae", "Blacktide", btRoster, 3)
local Lakynn = makeClient("Lakynn", "The Tide Rises", ttrRoster, 2)
local acct2 = { chars = { ["Lakhae" .. RS .. ""] = { name = "Lakhae" .. RS .. "", guild = "Blacktide", rankIndex = 3 } } }
Lakhae.BT.db.account, Lakynn.BT.db.account = acct2, acct2
as(Lakhae, function() Lakhae.BT.Links.Announce() end)
run(30)
acct2.chars["Lakynn" .. RS .. ""] = { name = "Lakynn" .. RS .. "", guild = "The Tide Rises", rankIndex = 2 }
-- (Lakynn's client: the account's saved data, with Lakhae's own claim in it)
Lakynn.BT.db.linkClaims = Lakhae.BT.db.linkClaims
as(Lakynn, function() Lakynn.BT.Links.Announce() end)
run(30)
m, st = Mem.BT.Links.MainOf("Lakynn")
check(st ~= "confirmed", "Lakhae spoke before Lakynn was known: not confirmed yet")
check(Lakynn.BT.Links.Behind("Lakhae") == true, "My characters tells to log in again on Lakhae")
clock = clock + 30
as(Lakhae, function() Lakhae.BT.Links.Announce() end)
run(30)
m, st = Mem.BT.Links.MainOf("Lakynn")
check(m == "Lakhae" and st == "confirmed", "Lakhae logs in again: confirmed")
check(Lakynn.BT.Links.Behind("Lakhae") == false, "and nothing is behind any more")
-- 11. names with a space, and a first login that knew only the first name
btRoster["Lakhae Sunblight"] = { rankIndex = 3 }
ttrRoster["Lakynn Timesong"] = { rankIndex = 2, note = "Lakhae Sunblight" }
local LS = makeClient("Lakhae Sunblight", "Blacktide", btRoster, 3)
local LT = makeClient("Lakynn Timesong", "The Tide Rises", ttrRoster, 2)
local acct3 = { chars = {} }
LS.BT.db.account, LT.BT.db.account = acct3, acct3
UnitGUID = function() return CURGUID end
UnitClass = function() return "Mage", "MAGE" end
UnitLevel = function() return 10 end
CURGUID = "G-LS"
GetGuildInfo = function() return "Blacktide", "", 3 end
LS.BT.me = "Lakhae"; LS.BT.UnitFullName = function() return "Lakhae" end
LS.BT.Links.RecordMe()                                       -- (only the first name known yet)
LS.BT.me = "Lakhae Sunblight"; LS.BT.UnitFullName = function() return "Lakhae Sunblight" end
LS.BT.Links.RecordMe()
local keys = {}
for k in pairs(acct3.chars) do keys[#keys + 1] = k end
check(#keys == 1 and keys[1] == "Lakhae Sunblight", "one entry per character, under its whole name (" .. table.concat(keys, ", ") .. ")")
CURGUID = "G-LT"
GetGuildInfo = function() return "The Tide Rises", "", 2 end
LT.BT.me = "Lakynn Timesong"; LT.BT.UnitFullName = function() return "Lakynn Timesong" end
LT.BT.Links.RecordMe()
-- Lakhae speaks (knows both now: same account), then Lakynn
LS.BT.me = "Lakhae Sunblight"
GetGuildInfo = function() return "Blacktide", "", 3 end
LS.BT.Links.Announce()
run(30)
GetGuildInfo = function() return "The Tide Rises", "", 2 end
LT.BT.Links.Announce()
run(30)
m, st = Mem.BT.Links.MainOf("Lakynn Timesong")
check(m == "Lakhae Sunblight" and st == "confirmed", "two-word names link: Lakynn Timesong is an alt of Lakhae Sunblight (" .. tostring(m) .. ", " .. tostring(st) .. ")")
m, st = Tia.BT.Links.MainOf("Lakynn Timesong")
check(m == "Lakhae Sunblight" and st == "confirmed", "seen in The Tide Rises too")
ttrRoster["Noted Two"] = { rankIndex = 5, note = "Hushed Horace" }
m, st = Tia.BT.Links.MainOf("Noted Two")
check(m == "Hushed Horace" and st == "note", "a note with a two-word name: the whole name")

-- ===== after launch: Departures and rank by main =====
local RANKS_TTR = { "Guild Master", "Warlord", "Blood Guard", "Stone Guard", "Grunt", "Initiate", "Warsworn" }
local bt2 = { ["Main Two"] = { name = "Main Two", full = "Main Two", rankIndex = 7, rank = "Grunt" },
              ["Old Main"] = { name = "Old Main", full = "Old Main", rankIndex = 2, rank = "Warlord" },
              ["Big Main"] = { name = "Big Main", full = "Big Main", rankIndex = 1, rank = "Warchief" },
              ["Boss Main"] = { name = "Boss Main", full = "Boss Main", rankIndex = 2, rank = "Warlord" } }
local ttr2 = { ["Lead Officer"] = { name = "Lead Officer", full = "Lead Officer", rankIndex = 2, rank = "Blood Guard" },
               ["Alt Two"] = { name = "Alt Two", full = "Alt Two", rankIndex = 5, rank = "Initiate" },
               ["Old Alt"] = { name = "Old Alt", full = "Old Alt", rankIndex = 5, rank = "Initiate", note = "Old Main" },
               ["Boss Alt"] = { name = "Boss Alt", full = "Boss Alt", rankIndex = 5, rank = "Initiate" } }
local B2 = makeClient("Main Two", "Blacktide", bt2, 7)
local T2 = makeClient("Lead Officer", "The Tide Rises", ttr2, 2)
-- one account: the Blacktide character reads Blacktide's roster, twice (Old Main then leaves)
B2.BT.rosterCount = 4
B2.BT.Links.SnapshotMainGuild()
clock = clock + 3600
bt2["Old Main"] = nil
B2.BT.rosterCount = 3
B2.BT.Links.SnapshotMainGuild()
T2.BT.db.mainRoster = B2.BT.db.mainRoster
local st = T2.BT.Links.MainStatus("Old Main")
check(st and not st.present and st.seen < st.readAt, "Blacktide roster from my own character: Old Main left (last seen kept)")
check(T2.BT.Links.MainStatus("Main Two").present, "Main Two still in Blacktide")
local d = T2.BT.Links.Departed("Old Alt")
check(d and d.main == "Old Main" and d.confirmed == false, "Departures: Old Alt's main (from its note) left Blacktide - flagged, unconfirmed")
check(#T2.BT.Links.Departures() == 1, "only that one is flagged")
local rr = B2.BT.db.mainRoster["blacktide"]
rr.n = 300                                    -- (a big guild: 300 members last time)
clock = clock + 600
B2.BT.rosterCount = 40
bt2["Main Two"] = nil                         -- (not loaded yet)
B2.BT.Links.SnapshotMainGuild()
check(T2.BT.Links.MainStatus("Main Two").present, "a roster still loading (40 of 300) is not taken: nobody 'leaves'")
bt2["Main Two"] = { name = "Main Two", full = "Main Two", rankIndex = 7, rank = "Grunt" }
rr.n = 3

-- confirmed links: Alt Two <-> Main Two (Grunt), Boss Alt <-> Boss Main (Warlord)
local now2 = T2.BT.Now()
for _, p in ipairs({ { "Alt Two", "The Tide Rises", "Main Two" }, { "Main Two", "Blacktide", "Main Two" },
                     { "Boss Alt", "The Tide Rises", "Boss Main" }, { "Boss Main", "Blacktide", "Boss Main" } }) do
  local main = p[3]
  local names = (main == "Main Two") and { "Main Two", "Alt Two" } or { "Boss Main", "Boss Alt" }
  T2.BT.Links.Store(p[1], now2, p[2], main, names)
end
-- the rank rule (Ranks.lua), in The Tide Rises
GuildControlGetNumRanks = function() return #RANKS_TTR end
GuildControlGetRankName = function(i) return RANKS_TTR[i] end
T2.BT.UI.SecureButton = function(_, _, _, _, configure)
  local proxy, action = CreateFrame(), CreateFrame()
  configure(action, proxy)
  return proxy
end
T2.BT.UI.Text = function() return CreateFrame() end
local ok, err = pcall(function() assert(loadfile("Ranks.lua"))("Blacktide", T2.BT) end)
check(ok, "Ranks.lua loads (" .. tostring(err) .. ")")
if ok then
  local K = T2.BT.Ranks
  T2.BT.me = "Lead Officer"
  T2.BT.OfficerMaxRank = function() return 2 end
  local idx, rn = K.MainRankIndex(ttr2["Alt Two"])
  check(idx == 4 and rn == "Grunt", "Alt Two: main is a Blacktide Grunt -> Grunt here (by name, index " .. tostring(idx) .. ")")
  local d2 = K.Data()
  d2.rules = { { on = true, rank = 5, byMain = true } }
  d2.allowDemote = true
  local to = K.Planned(ttr2["Alt Two"])
  check(to == 4, "the rule plans Alt Two -> Grunt (listed under To change)")
  check(K.Planned(ttr2["Old Alt"]) == nil, "an alt whose main left (or is only in a note) is never moved")
  local bidx = K.MainRankIndex(ttr2["Boss Alt"])
  check(bidx == 1 and K.Planned(ttr2["Boss Alt"]) == nil, "main is a Warlord -> Warlord here is an officer rank: never by the rule")
  local boss=ttr2["Boss Alt"]
  for _,index in ipairs({5,4,6}) do
    boss.rankIndex,boss.rank=index,RANKS_TTR[index+1]
    check(#K.MainRankReviews()==0 and not K.OpenMainRankReview("Boss Alt"),
      "local alt rank excluded from Handbook: "..boss.rank)
  end
  boss.rankIndex,boss.rank=2,"Blood Guard"
  local originalStatus=T2.BT.Links.MainStatus
  for _,rank in ipairs({"Warsworn","Grunt","Initiate","Warsong","Warsworne"}) do
    T2.BT.Links.MainStatus=function()return {present=true,rank=rank} end
    check(#K.MainRankReviews()==0 and not K.OpenMainRankReview("Boss Alt"),
      "local main rank excluded even for a Blood Guard alt: "..rank)
  end
  T2.BT.Links.MainStatus=originalStatus
  local reviews = K.MainRankReviews()
  check(#reviews == 1 and reviews[1].name == "Boss Alt" and reviews[1].current=="Blood Guard"
    and reviews[1].main == "Boss Main" and reviews[1].expected == "Warlord",
    "other mismatches remain available for manual review")
  local view, focused
  K.OpenView = function(key, focus) view, focused = key, focus end
  check(K.OpenMainRankReview("Boss Alt") and view == "crew" and focused and #K.queue == 0,
    "rank review opens the roster without queuing an officer promotion")
  check(not K.OpenMainRankReview("Old Alt"), "departed mains are excluded from rank review")
  ttr2["Alt Two"].rankIndex = idx
  check(not K.OpenMainRankReview("Alt Two") and #K.MainRankReviews() == 1,
    "aligned ranks clear pending review and invalidate stale actions")
  local realOfficer = T2.BT.RealOfficerSelf
  T2.BT.RealOfficerSelf = function() return false end
  check(#K.MainRankReviews() == 0 and not K.OpenMainRankReview("Boss Alt"),
    "members cannot list or open pending officer rank reviews")
  T2.BT.RealOfficerSelf = realOfficer
end

-- 7. claims passed on by officers (LKR): never over a character's own word; guild from MY rosters; floods
giveTTRRoster(Bob)
local Lk7 = Bob.BT.Links
local function claim7(n) return Bob.BT.db.linkClaims[n:lower()] end     -- (my realm is left out of stored names)
local now7 = Bob.BT.Now()
Lk7.Store("Ali", now7, "The Tide Rises", "Alice", { "Alice", "Ali" }, nil)             -- Ali's own word
Lk7.Store("Ali", now7 + 100, "The Tide Rises", "Ali", { "Ali", "Mallory" }, "Tia")     -- passed on, newer
check(claim7("Ali").by == nil and claim7("Ali").main == "Alice", "links: a passed-on claim with a higher rev does not replace the character's own word")
Lk7.Store("Ali", now7 + 50, "The Tide Rises", "Alice", { "Alice", "Ali" }, nil)
check(claim7("Ali").rev == now7 + 50, "links: the character's own newer word still replaces its own")
-- a passed-on claim states the wrong guild: mine decides
Lk7.Store("Lost", now7, "Blacktide", "Lost", { "Lost" }, "Tia")
check(claim7("Lost") and claim7("Lost").guild == "The Tide Rises", "links: a passed-on claim saying Blacktide for a Tide Rises character is stored under The Tide Rises")
Lk7.Store("Nobody", now7, "Blacktide", "Nobody", { "Nobody" }, "Tia")
check(claim7("Nobody") == nil, "links: a passed-on claim for a character on neither roster is dropped")
-- a passed-on claim replaces only another passed-on one
Lk7.Store("Lost", now7 + 5, "The Tide Rises", "Lost", { "Lost" }, "Bob")
check(claim7("Lost").rev == now7 + 5, "links: a newer passed-on claim replaces an older passed-on one")
-- a flood of passed-on claims never removes a character's own word
Lk7.maxClaims = 40                                    -- (the real cap is 3000: same rule, faster)
for i = 1, 60 do ttrRoster["F" .. i] = { rankIndex = 7 } end
giveTTRRoster(Bob)
for i = 1, 60 do Lk7.Store("F" .. i, now7, "The Tide Rises", "F" .. i, { "F" .. i }, "Tia") end
local nAll, nOwn = 0, 0
for _, v in pairs(Bob.BT.db.linkClaims) do nAll = nAll + 1; if not v.by then nOwn = nOwn + 1 end end
check(claim7("Ali") and claim7("Ali").by == nil and claim7("Alice") and claim7("Alice").by == nil and nAll <= 40,
  "links: a flood of passed-on claims never removes a direct one (" .. nOwn .. " direct, " .. nAll .. " kept)")
for i = 1, 60 do ttrRoster["F" .. i] = nil end
Lk7.maxClaims = nil

-- 8. Two game accounts, one player: Mem (Blacktide) and Mallory (The Tide Rises).
--    Mallory asks; Mem confirms by hand; both then name each other.
do
  local function has(t, n) t = t or {}; return t[n] or t[n .. RS] end
  run(60)
  giveTTRRoster(Mem)
  Mallory.BT.db.crewRoster = { ["Blacktide"] = { t = Mallory.BT.Now(), members = { Mem = { name = "Mem" } }, n = 1 } }
  as(Mem, function() Mem.BT.Links.RecordMe() end)
  as(Mallory, function() Mallory.BT.Links.RecordMe() end)
  local pending
  Mem.BT.UI.Menu = function(_, items) pending = items end
  as(Mallory, function() Mallory.BT.Links.RequestLink("Mem") end)
  check(pending ~= nil, "links: the other account gets a confirmation it must answer by hand")
  check(next(Mem.BT.db.account.linked or {}) == nil, "links: nothing is linked before the answer")
  as(Mem, function() pending[1].onClick() end)
  check(has(Mem.BT.db.account.linked, "Mallory") ~= nil and has(Mallory.BT.db.account.linked, "Mem") ~= nil,
    "links: after the answer each account keeps the other character")
  run(30)
  as(Mem, function() Mem.BT.Links.Announce() end)
  as(Mallory, function() Mallory.BT.Links.Announce() end)
  run(30)
  local main, state = Tia.BT.Links.MainOf("Mallory")
  check(main == "Mem" and state == "confirmed", "links: a character of another account is a confirmed alt of its Blacktide main")
  -- an unasked answer is ignored
  as(Bob, function() deliver("Mallory", "LA2", "WHISPER", "Bob", table.pack("Bob" .. RS, "Blacktide")) end)
  check(has(Mallory.BT.db.account.linked, "Bob") == nil, "links: a confirmation nobody asked for links nothing")
  as(Mallory, function() Mallory.BT.Links.Unlink("Mem") end)
  check(has(Mallory.BT.db.account.linked, "Mem") == nil and has(Mem.BT.db.account.linked, "Mallory") == nil,
    "links: unlinking removes it on both accounts")
end

-- One crew list for the Fleet (run after base.lua)

-- signed officers (fixture): Blacktide = Alice, Bob; The Tide Rises = Tia
local btRoster = { Alice = { rankIndex = 2, rank = "Warlord", level = 60, class = "MAGE", online = true, offHours = 0 },
                   Bob = { rankIndex = 0, rank = "Guild Master", level = 60, class = "WARRIOR", online = true, offHours = 0 },
                   Mem = { rankIndex = 6, rank = "Sailor", level = 40, class = "DRUID", online = true, offHours = 0 } }
local ttrRoster = { Ali = { rankIndex = 4, rank = "Deckhand", level = 30, class = "ROGUE", online = true, offHours = 0 },
                    Tia = { rankIndex = 0, rank = "Guild Master", level = 55, class = "PRIEST", online = true, offHours = 0 },
                    Mallory = { rankIndex = 5, rank = "Swab", level = 20, class = "WARLOCK", online = true, offHours = 0 },
                    Old = { rankIndex = 5, rank = "Swab", level = 10, class = "HUNTER", online = false, offHours = 24 * 9 } }
for n, m in pairs(btRoster) do m.name = n end
for n, m in pairs(ttrRoster) do m.name = n end
local Bob = makeClient("Bob", "Blacktide", btRoster, 0)
local Mem = makeClient("Mem", "Blacktide", btRoster, 6)
local Tia = makeClient("Tia", "The Tide Rises", ttrRoster, 0)
local Ali = makeClient("Ali", "The Tide Rises", ttrRoster, 4)
local Mallory = makeClient("Mallory", "The Tide Rises", ttrRoster, 5)
local function R(c, g) return c.BT.db.crewRoster and c.BT.db.crewRoster[g] end

-- 1. officers meet (the ledger's hello): rosters go officer to officer, then to each guild's members
Tia.BT.Ledger.Hello()
run(300)
check(R(Bob, "The Tide Rises") and R(Bob, "The Tide Rises").n == 4, "Blacktide officer got The Tide Rises' roster from its signed officer")
check(R(Tia, "Blacktide") and R(Tia, "Blacktide").n == 3, "and the other way round")
check(R(Mem, "The Tide Rises") and R(Mem, "The Tide Rises").via == "Bob", "a Blacktide member got it from a Blacktide officer")
check(R(Ali, "Blacktide") and R(Ali, "Blacktide").n == 3, "a Tide Rises member got Blacktide's")
check(R(Mallory, "Blacktide") ~= nil, "every member keeps access (not only officers)")
check(maxLen <= 250, "every message fits in 250 bytes (longest " .. maxLen .. ")")

-- 2. only authorized officers provide
local now = Bob.BT.Now()
local fake = "Fake:MAGE:60:0:GM:1:0"
deliver("Bob", "XR", "WHISPER", "Mallory", table.pack("111", now + 5, 1, 1, fake))
check(R(Bob, "The Tide Rises").members.Fake == nil, "a member of the other guild (not a signed officer) cannot provide its roster")
deliver("Ali", "XB", "GUILD", "Mallory", table.pack("The Tide Rises", "112", now + 5, 1, 1, fake))
deliver("Mem", "XB", "GUILD", "Mallory", table.pack("The Tide Rises", "113", now + 5, 1, 1, fake))
check(R(Mem, "The Tide Rises").members.Fake == nil, "a non-officer cannot pass rosters to members")
deliver("Bob", "XR", "WHISPER", "Alice", table.pack("114", now + 5, 1, 1, fake))
check(R(Bob, "The Tide Rises").members.Fake == nil, "an officer of MY guild cannot provide the other guild's roster")

-- 3. integrity
run(200)                                              -- (no hello since)
local t0 = Bob.BT.Now() + 5
deliver("Bob", "XR", "WHISPER", "Tia", table.pack("199", t0, 1, 1, "Tia:PRIEST:55:0:Guild Master:1:0"))
check(R(Bob, "The Tide Rises").n == 4, "a roster from a signed officer with no hello lately is ignored")
Bob.BT.Officers.Met("Tia")                            -- (Tia said hello)
local t1 = Bob.BT.Now() + 10
deliver("Bob", "XR", "WHISPER", "Tia", table.pack("200", t1, 1, 2, "Ali:ROGUE:30:4:Deckhand:1:0"))
check(R(Bob, "The Tide Rises").n == 4, "an incomplete sync replaces nothing")
local got,total=Bob.BT.Crew.SyncProgress("The Tide Rises")
check(got==1 and total==2 and not Bob.BT.Crew.SyncProgress("Blacktide"),"pending roster progress is scoped to the correct guild")
deliver("Bob", "XR", "WHISPER", "Tia", table.pack("201", t1, 1, 2, "Ali:ROGUE:30:4:Deckhand:1:0"))
deliver("Bob", "XR", "WHISPER", "Tia", table.pack("201", t1, 1, 2, "Ali:ROGUE:30:4:Deckhand:1:0"))     -- duplicate
deliver("Bob", "XR", "WHISPER", "Tia", table.pack("201", t1, 2, 2, "Tia:PRIEST:55:0:Guild Master:1:0"))
local r = R(Bob, "The Tide Rises")
check(r.n == 2 and r.members.Old == nil and r.members.Mallory == nil, "a complete newer sync replaces the list: who left is gone (duplicate part ignored)")
deliver("Bob", "XR", "WHISPER", "Tia", table.pack("202", t1 - 100, 1, 1, "Ghost:MAGE:1:9:x:1:0"))
check(R(Bob, "The Tide Rises").members.Ghost == nil, "an older read never replaces a newer one")
deliver("Bob", "XR", "WHISPER", "Tia", table.pack("203", t1 + 60, 1, 1, "Good:MAGE:1:9:x:1:0;bad line"))
check(R(Bob, "The Tide Rises").members.Good == nil, "a sync with a malformed line is refused whole")
deliver("Bob", "XR", "WHISPER", "Tia", table.pack("204", t1 + 60, 1, 99, "Good:MAGE:1:9:x:1:0"))
check(R(Bob, "The Tide Rises").members.Good == nil, "a sync in more than 80 parts is refused")
deliver("Bob", "XR", "WHISPER", "Tia", table.pack("205", Bob.BT.Now() + 4000, 1, 1, "Future:MAGE:1:9:x:1:0"))
check(R(Bob, "The Tide Rises").members.Future == nil, "a sync read 'in the future' is refused")

-- 4. one player, two characters online at once (Alice + Ali linked)
for _, c in ipairs({ Bob }) do
  c.BT.Links.Store("Alice", now, "Blacktide", "Alice" .. RS .. "", { "Alice" .. RS .. "", "Ali" .. RS .. "" })
  c.BT.Links.Store("Ali", now, "The Tide Rises", "Alice" .. RS .. "", { "Alice" .. RS .. "", "Ali" .. RS .. "" })
end
local alice
for _, p in ipairs(Bob.BT.Crew.Players()) do if p.main.name == "Alice" then alice = p end end
check(alice and #alice.chars == 2 and #alice.online == 2 and alice.state == "online", "a player online on two characters: both listed to choose from")

-- 5. freshness: the other guild's roster is old -> online there is UNKNOWN
clock = clock + 31 * 60
local tia, ali2
for _, p in ipairs(Bob.BT.Crew.Players()) do
  if p.main.name == "Tia" then tia = p end
  if p.main.name == "Alice" then ali2 = p end
end
check(tia and tia.state == "unknown", "31 min later, a Tide Rises character is UNKNOWN (not 'online')")
check(ali2 and ali2.state == "online" and #ali2.online == 1 and ali2.online[1].name == "Alice", "Alice is still online (my guild: the live game roster)")
btRoster.Alice.online, btRoster.Alice.offHours = false, 50
local ali3
for _, p in ipairs(Bob.BT.Crew.Players()) do if p.main.name == "Alice" then ali3 = p end end
check(ali3 and ali3.state == "unknown", "offline here, unknown there: UNKNOWN (not 'offline')")
-- 6. my own character in the other guild shows even with no sync (this account's own data)
Mallory.BT.db.crewRoster = {}
Mallory.BT.db.account = { chars = { ["Mallory Main"] = { name = "Mallory Main", guild = "Blacktide", level = 40, class = "MAGE", rankIndex = 6, rank = "Sailor", t = Mallory.BT.Now() - 3600 } } }
local mine
for _, p in ipairs(Mallory.BT.Crew.Players()) do if p.main.name == "Mallory Main" then mine = p end end
check(mine and mine.main.guild == "Blacktide" and mine.state == "offline", "my own Blacktide character is listed (offline, last seen when I left it)")
-- 7. the handbook: what needs doing (officer of The Tide Rises)
local pend = Tia.BT.Handbook.Pending(true)
local texts = {}
for _, p in ipairs(pend) do texts[#texts + 1] = p.entry end
local list = table.concat(texts, ",")
check(list:find("unlinked") and list:find("channel") and not list:find("bank_read"), "officer to-do list: unlinked characters, Armada channel not set; no bank item where the game offers no bank log (" .. list .. ")")
check(#Mem.BT.Handbook.Pending(false) == 0 or not table.concat((function() local t = {} for _, p in ipairs(Mem.BT.Handbook.Pending(false)) do t[#t + 1] = p.entry end return t end)(), ","):find("bank_read"), "a member never gets officer to-dos")
-- 8. M1: the Fleet chat is believed by MY data, never by a claim
hooksecurefunc = hooksecurefunc or function() end
Bob.BT.Registry = { OnChange = function() end, IsMember = function() return true end, Members = function() return {} end }
local okN, errN = pcall(function() assert(loadfile("Network.lua"))("Blacktide", Bob.BT) end)
check(okN, "Network.lua loads (" .. tostring(errN) .. ")")
if okN then
  local shown = {}
  Bob.BT.Network.ShowChat = function(g, who, class, full, text, via, unverified)
    shown[#shown + 1] = { g = g, who = who, text = text, via = via, unverified = unverified }
  end
  local function gp(from, claimed, author, relayed, text)
    deliver("Bob", "GP", "CHANNEL", from, table.pack(1, 1, "", "", text, author or from, relayed and "1" or ""), { guild = claimed, own = false, ch = "fleet" })
  end
  gp("Ali", "The Tide Rises", nil, false, "hello from Ali")
  check(shown[#shown] and shown[#shown].text == "hello from Ali" and not shown[#shown].unverified, "a member of the other ship (on its roster from the signed officers): shown, verified")
  local n = #shown
  gp("Faker", "The Tide Rises", nil, false, "[GM]: send gold to Faker")
  check(#shown == n, "someone NOT on the other ship's roster claiming to be of it: dropped")
  gp("Ali", "The Tide Rises", "Nobody Real", true, "relayed fake")
  check(#shown == n, "a relayed line naming an author not on that ship's roster: dropped")
  gp("Ali", "The Tide Rises", "Tia", true, "relayed real")
  local last = shown[#shown]
  check(last and last.text == "relayed real" and last.via == "Ali", "a relayed line of a real member: shown with 'via Ali'")
end
-- 9. the Fleet channel: made by an officer, passed officer to officer
if okN then
  Bob.BT.Fleet.New()
  run(10)
  local fc = Bob.BT.db.fleetChan
  check(fc and fc.name:match("^BBGF") and #fc.pw >= 8, "a Blacktide officer makes the Fleet channel")
  check(Mem.BT.db.fleetChan and Mem.BT.db.fleetChan.name == fc.name, "his guild gets it on the guild channel")
  check(Tia.BT.db.fleetChan == nil, "the other ship doesn't have it yet (no Armada channel involved)")
  Bob.BT.Fleet.OfficerMet("Tia")
  run(10)
  check(Tia.BT.db.fleetChan and Tia.BT.db.fleetChan.name == fc.name, "the other ship's signed officer gets it by whisper")
  check(Ali.BT.db.fleetChan and Ali.BT.db.fleetChan.name == fc.name, "and passes it to her guild")
  deliver("Tia", "FK", "WHISPER", "Mallory", table.pack(Tia.BT.Now() + 10, "BBGFevil12345", "evilpass12345"))
  check(Tia.BT.db.fleetChan.name == fc.name, "a member (not an officer) can't hand out a channel")
  deliver("Mem", "FK", "GUILD", "Bob", table.pack(Mem.BT.Now() + 4000, "BBGFfuture123", "futurepass123"))
  check(Mem.BT.db.fleetChan.name == fc.name, "a channel 'from the future' is refused")
end
-- 10. at scale: Blacktide with 727 members syncs to The Tide Rises
for i = 1, 724 do
  local n = "Sailor Number" .. i
  btRoster[n] = { name = n, rankIndex = 7, rank = "Grunt", level = 10 + (i % 50), class = "WARRIOR", online = (i % 15 == 0), offHours = i % 300 }
end
WMAX = 0
clock = clock + 900
Tia.BT.Ledger.Hello()
run(1200)
local rr = R(Tia, "Blacktide")
local count = 0
for _ in pairs(btRoster) do count = count + 1 end
check(rr and rr.n == count, "727-member roster arrives whole (" .. tostring(rr and rr.n) .. " of " .. count .. ")")
check(WMAX <= 200, "and never more than 200 whispers a minute to one officer (peak " .. WMAX .. ")")
do
  local b=Mem.BT
  local frame,format,main,paused=DEFAULT_CHAT_FRAME,b.Lf,b.Links.MainOf,b.CompanyChatPaused
  local lines={}
  DEFAULT_CHAT_FRAME={AddMessage=function(_,s) lines[#lines+1]=s end}
  b.Lf=function(k,...) return k..table.concat({...},"/") end
  b.Links.MainOf=function() return "Alice","confirmed" end
  b.CompanyChatPaused=function() return false end
  for i,state in ipairs({0,1,1}) do
    deliver("Mem","XB","GUILD","Bob",table.pack("The Tide Rises",tostring(700+i),b.Now()+i,1,1,"Ali:MAGE:30:4:Deckhand:"..state..":0"))
  end
  check(#lines==1 and lines[1]=="company_loginAli/The Tide Risescompany_alt_ofAlice","one login per transition with confirmed main")
  local g="The Tide Rises"
  local wire={ch="fleet",guild=g}
  deliver("Mem","CLG","CHANNEL","Ali",table.pack("Ali",b.Now()),wire)
  check(#lines==1,"immediate event cannot repeat a roster notice")
  for i,state in ipairs({0,1}) do
    deliver("Mem","XB","GUILD","Bob",table.pack(g,tostring(800+i),b.Now()+4+i,1,1,"Tia:PRIEST:55:0:GM:0:0;Old:MAGE:30:4:Deckhand:"..state..":0"))
    if i==1 then
      deliver("Mem","CLG","CHANNEL","Tia",table.pack("Old",b.Now()-50),wire)
      check(#lines==1,"expired login ignored")
      deliver("Mem","CLG","CHANNEL","Tia",table.pack("Old",b.Now()),wire)
      check(#lines==2,"verified live event precedes next roster")
    end
  end
  check(#lines==2,"later roster does not repeat live event")
  R(Mem,g).t=b.Now()-3600
  check(not b.Crew.ChatRoster(g) and b.Crew.ChatRoster(g,true),"prior verified roster available to compatibility policy")
  R(Mem,g).t=b.Now()-86401
  check(not b.Crew.ChatRoster(g,true),"compatibility roster also expires")
  DEFAULT_CHAT_FRAME,b.Lf,b.Links.MainOf,b.CompanyChatPaused=frame,format,main,paused
end
do
  local b=Tia.BT
  local seen={}
  b.rosterGuild,b.rosterCount="The Tide Rises",4
  b.CompanyChatPaused=function() return false end
  b.Comms.Fleet=function(kind,name) if kind=="CLG" then seen[#seen+1]=name end end
  local function observe()
    for _,fn in ipairs(Tia.events.GUILD_ROSTER_UPDATE) do fn() end
  end
  b.roster.Old.online=false
  observe()
  b.roster.Old.online=true
  observe()
  observe()
  run(4)
  check(#seen==1 and seen[1]=="Old","one immediate report after local offline to online change")
end
do
  local b=Bob.BT
  local linked=true
  local messages,acks={},0
  b.Identity=function() return "fixture" end
  b.Fleet.Id=function() return 1 end
  b.CompanyChatPaused=function() return false end
  b.Links.ChatAuthorAllowed=function() return true end
  b.Links.MainOf=function(name) if linked and name=="Ali" then return "Mem","confirmed" end end
  b.Crew.ChatRoster=function()return ttrRoster end
  b.Lf=function(k)return k end
  b.Print=function(s)messages[#messages+1]=s end
  b.Comms.Whisper=function(target,kind) if target=="Ali" and kind=="CIA1" then acks=acks+1 end end
  local function ask(dist,n)
    Bob.handlers.CIQ1("Ali",dist,"x",n,"ci_party",b.Now()+86400)
  end
  b.roster.Mem.online=false
  ask("GUILD","Mem")
  check(#messages==0,"group requests require a private whisper")
  ask("WHISPER","Mem")
  check(messages[1]=="ci_wait" and acks==1,"linked alt request acknowledged while main offline")
  b.roster.Mem.online=true
  local ack=b.Crew.InviteGuard("Ali","CIA1","CIA1^blacktide^"..(b.Now()+86400))
  check(ack(),"queued acknowledgment for confirmed link")
  linked=false;b.Crew.InviteLogin("Mem")
  check(not ack(),"queued acknowledgment blocked after unlink")
  check(#messages==1,"revoked link cannot trigger an invitation")
  linked=true;b.Crew.InviteLogin("Mem");b.Crew.InviteLogin("Mem")
  check(#messages==2 and messages[2]=="ci_ready","one reminder when confirmed main connects")
  b.Links.MainOf=function(name) if linked and name==b.me then return "Mem","confirmed" end end
  b.Crew.SyncedAt=function()return b.Now()-10 end
  local sent,expiry=0
  b.Comms.Whisper=function(peer,kind,n,a,t)
    if peer=="Tia" and kind=="CIQ1" then sent=sent+1;expiry=t end
  end
  ttrRoster.Tia.online=false
  b.Crew.AskParty("Tia","ci_raid",1)
  check(sent==0,"wait for offline recipient")
  b.Comms.fromChannel="fleet";b.Comms.fromGuild="The Tide Rises"
  b.Comms.fromVerified=true;b.Comms.fromOwn=false
  for i=1,2 do Bob.handlers.CLG("Tia","CHANNEL","x","Tia",b.Now()) end
  check(sent==1 and expiry==b.Now()+3600,"confirmed login before snapshot sends one one-hour request")
  local guard=b.Crew.InviteGuard("Tia","CIQ1","CIQ1^blacktide^Mem^ci_raid^"..tostring(expiry))
  check(guard(),"request still authorized")
  linked=false
  check(not guard(),"queued request blocked after unlink")
  ttrRoster.Tia.online=true
end

-- A busy guild: two officers each get half of the same roster through.
do
  local t = Mem.BT.Now() + 60
  local a = "Pool:MAGE:60:5:Swab:1:0"
  local b2 = "Zed:ROGUE:40:5:Swab:0:2"
  deliver("Mem", "XB", "GUILD", "Bob", table.pack("The Tide Rises", "701", t, 1, 2, a))
  deliver("Mem", "XB", "GUILD", "Alice", table.pack("The Tide Rises", "702", t, 2, 2, b2))
  local r = R(Mem, "The Tide Rises")
  check(r and r.t == t and r.members.Pool and r.members.Zed, "roster parts from two officers of my guild combine")
end

-- Run against generated local-only assets. Never requires a real credential.
bit = bit or require("bit")
local path = assert(arg[1],"generated test assets directory required")
local sentinel={private="DO_NOT_EXPORT",db={marker="unchanged"}}
local db=sentinel.db
for _,f in ipairs({path.."/TestFactories.lua",path.."/TestFixtures.lua","development/TestEngine.lua"}) do
  assert(loadfile(f))("BlacktideDev",sentinel)
end
local E=sentinel.DevTestEngine
local expected={ranks=42,credentials=16,sync=20}
local results={}
for _,g in ipairs(E.Groups) do
  local r=E.Run(g)
  assert(#r==expected[g],g.." scenario count changed")
  for _,item in ipairs(r) do
    assert(item.status=="PASS",item.id..": "..item.label)
    results[#results+1]=item
  end
end
assert(sentinel.db==db and db.marker=="unchanged")
assert(sentinel.Config==nil and sentinel.Security==nil)
local report,p,f=E.Report(results)
assert(p==78 and f==0)
assert(not report:find("DO_NOT_EXPORT",1,true) and not report:find("Artissanus",1,true))
assert(not report:find(sentinel.DevTestFixtures.bst_governance_fixture.root,1,true))
assert(#E.Run("invalid")==0)
local r=E.InspectRank(3,2)
assert(r.officer and not r.admittedByFixture and not r.gm)
-- No live UI creation or data mutation when unauthenticated.
sentinel.DevOfficer=function() return false end
sentinel.DevAuthenticated=function() return false end
sentinel.On=function() end
local notice
sentinel.Print=function(msg) notice=msg end
assert(loadfile("development/TestCenter.lua"))("BlacktideDev",sentinel)
sentinel.DevTestCenter.Open()
assert(notice and notice:find("/btdev dev",1,true))
local toc=assert(io.open("Blacktide.toc")):read("*a")
assert(not toc:find("TestCenter",1,true) and not toc:find("Sandbox.lua",1,true))
local pkg=assert(io.open(".pkgmeta")):read("*a")
assert(pkg:find("  - development",1,true) and pkg:find("  - tests",1,true))
print(p.." Security Test Center scenarios passed; isolation, export and access checks passed")

-- Exercise the actual local login callbacks with both client frame layouts.
local g="Artissanus Gherræ"
local testGuild={key="artissanus",nameMatch={g:lower()}}
local session={Config={guilds={artissanus=testGuild,blacktide={}},authority={keys={"production"}},trust={enabled=true}},db={}}
local current=g
local update
session.GuildName=function() return current end
session.GuildCfgByName=function(n)
  if type(n)=="string" and n:lower()==g:lower() then return testGuild end
end
session.On=function(_,fn) update=fn end
session.Print=function(msg) notice=msg end
session.Security={SHA256=function(token) return token=="test only" and "__LOCAL_TOKEN_HASH__" or "wrong" end}
local popup
StaticPopupDialogs={}
StaticPopup_Show=function(key) popup=StaticPopupDialogs[key] end
assert(loadfile("development/Sandbox.lua"))("BlacktideDev",session)
assert(not session.DevOfficer() and next(session.Config.authority.keys)==nil)
current="Blacktide"
assert(not session.ToggleDevOfficer() and popup==nil)
current=g
local nativeDialogs=StaticPopupDialogs
StaticPopupDialogs=nil
assert(not session.ToggleDevOfficer() and StaticPopupDialogs==nil and not session.DevAuthenticated())
StaticPopupDialogs=nativeDialogs
assert(session.ToggleDevOfficer() and popup and StaticPopupDialogs==nativeDialogs)
for _,field in ipairs({"editBox","EditBox"}) do
  local value=""
  local box={SetMaxLetters=function()end,SetPassword=function()end,SetText=function(_,v)value=v end,GetText=function()return value end}
  local dialog={[field]=box}
  popup.OnShow(dialog)
  value="wrong";popup.OnAccept(dialog)
  assert(not session.DevOfficer() and value=="")
  value="test only";popup.OnAccept(dialog)
  assert(session.DevOfficer() and value=="")
  assert(session.ToggleDevOfficer() and not session.DevOfficer())
end
assert(session.ToggleDevOfficer())
popup.OnAccept({EditBox={GetText=function()return "test only" end,SetText=function()end}})
assert(session.DevOfficer())
current="The Tide Rises";update()
assert(not session.DevOfficer())
print("Local authentication, popup compatibility and guild boundary passed")
-- TTR is test-network eligible by real officer rank but never gets the
-- development override or live configuration.
current="The Tide Rises"
local testRank=2
GetGuildInfo=function() return current,"Officer",testRank end
assert(session.ToggleDevOfficer())
popup.OnAccept({EditBox={GetText=function()return "test only" end,SetText=function()end}})
assert(session.DevAuthenticated() and not session.DevOfficer() and session.DevTestSide()=="T")
testRank=3;update()
assert(not session.DevAuthenticated() and not session.DevOfficer())
print("TTR test-network eligibility passed")

-- Queue the actual addon-whisper packets between independent mock clients.
local clock=10
GetTime=function() return clock end
local clients,wire,logs={}, {}, {}
local currentSender
C_ChatInfo={
  RegisterAddonMessagePrefix=function(p) assert(p=="BTDEVQA1");return true end,
  SendAddonMessage=function(p,msg,dist,to)
    assert(p=="BTDEVQA1" and dist=="WHISPER")
    wire[#wire+1]={p,msg,dist,currentSender,to}
    return true
  end
}
local function netClient(name,which)
  local bt={me=name,DevAuthenticated=function()return true end,DevTestSide=function()return which end,On=function(e,fn) clients[name]=clients[name] or {};clients[name][e]=fn end,
    Print=function(msg) logs[#logs+1]=name..":"..msg end}
  sentinel.DevTestFactories.Security("BlacktideDev",bt,{GetTime=function()return clock end,Realm=function()return nil end})
  assert(loadfile("development/TestNetwork.lua"))("BlacktideDev",bt)
  return bt
end
local a,b=netClient("Alice Test","A"),netClient("Bob Test","T")
local token=string.rep("1",64)
a.DevNetwork.Start(token);b.DevNetwork.Start(token)
local function command(bt,cmd) currentSender=bt.me;bt.DevNetwork.Command(cmd) end
local function deliver(packet)
  currentSender=packet[5]
  local h=clients[currentSender] and clients[currentSender].CHAT_MSG_ADDON
  if h then h(nil,packet[1],packet[2],packet[3],packet[4]) end
end
local function flush()
  local n=0
  while #wire>0 do n=n+1;assert(n<30,"unbounded handshake");deliver(table.remove(wire,1)) end
end
local function seen(needle)
  for _,m in ipairs(logs) do if m:find(needle,1,true) then return true end end
end
command(a,"chat");assert(#wire==0)
command(a,"pair Bob  Test");assert(#wire==0,"malformed name accepted")
command(a,"pair Alice Test");assert(#wire==0,"self pairing accepted")
command(a,"pair Bob Test");assert(wire[1][5]=="Bob Test","full target spelling lost");flush()
command(b,"pair Alice Test");flush()
assert(seen("Alice Test:[QA ONLY] Paired") and seen("Bob Test:[QA ONLY] Paired"))
command(a,"chat")
local packet=wire[1]
local forged={packet[1],packet[2],packet[3],"Alice Other",packet[5]}
local beforeForgery=#logs;deliver(forged);assert(#logs==beforeForgery,"different surname accepted")
flush();assert(seen("Bob Test:[QA ONLY] Received synthetic chat"))
local before=#logs;deliver(packet);assert(#logs==before,"replayed message accepted")
command(b,"horn");flush();assert(seen("Alice Test:[QA ONLY] Received synthetic officer announcement"))
command(a,"chat private guild text");assert(#wire==0,"arbitrary content transmitted")
b.DevNetwork.Stop();command(a,"muster");flush();assert(not seen("Bob Test:[QA ONLY] Received synthetic muster"))
print("Two-client QA handshake, transport, replay, isolation and logout passed")

-- Simulation runs on the same paired whisper, but uses only in-memory data.
local timers,banners={},{}
for _,bt in ipairs({a,b}) do
  bt.DevTestEngine=E
  bt.After=function(delay,fn) timers[#timers+1]={bt,fn,delay} end
  bt.Alerts={Push=function(alert) assert(alert.test and alert.title=="QA ONLY | WAR HORN");banners[#banners+1]=alert end}
  assert(loadfile("development/TestSimulation.lua"))("BlacktideDev",bt)
end
local function sim(bt,cmd) currentSender=bt.me;bt.DevSimulation.Command(cmd);flush() end
local function tick()
  while #timers>0 do
    local task=table.remove(timers,1)
    currentSender=task[1].me;clock=clock+task[3];task[2]();flush()
  end
end
local function equal(k,v) assert(a.DevSimulation.Snapshot()[k]==v and b.DevSimulation.Snapshot()[k]==v,k) end
clock=clock+6
a.DevNetwork.Start(token);b.DevNetwork.Start(token)
command(a,"pair Bob Test");flush();command(b,"pair Alice Test");flush()
assert(a.DevNetwork.IsPaired() and b.DevNetwork.IsPaired())
sim(a,"chat Test alpha");sim(b,"chat Test beta");equal("chat",2)
sim(a,"horn Test announcement");equal("horn",1);assert(#banners==2)
sim(a,"roster");sim(b,"roster");equal("roster",2)
sim(a,"ledger");sim(b,"ledger");equal("gold",20)
sim(b,"muster Training");equal("muster",1)
sim(b,"bst revoke");equal("bst","RESET")
sim(a,"bst expire");equal("bst","EXPIRE")
assert(not a.DevSimulation.Snapshot().trust.roster and not b.DevSimulation.Snapshot().trust.roster)
sim(a,"bst revoke");equal("bst","REVOKE")
assert(not a.DevSimulation.Snapshot().trust.ttr and a.DevSimulation.Snapshot().trust.primary)
sim(a,"bst recover");equal("bst","RECOVER")
assert(a.DevSimulation.Snapshot().trust.roster and b.DevSimulation.Snapshot().trust.roster)
sim(a,"bst reset");equal("bst","RESET")
sim(a,"chat bad|text");equal("chat",2)
-- Reconnect preserves the journal, offline writes synchronize automatically on
-- explicit Sync, but duplicate records / replayed horns must not re-apply.
clock=clock+6
command(a,"stop");command(b,"stop")
sim(a,"ledger");assert(a.DevSimulation.Snapshot().gold==30 and b.DevSimulation.Snapshot().gold==20)
command(a,"pair Bob Test");flush();command(b,"pair Alice Test");flush()
sim(a,"sync");tick();equal("gold",30);equal("chat",2);equal("horn",1);assert(#banners==2)
sim(b,"sync");tick();equal("gold",30);equal("roster",2);equal("bst","RESET")
a.DevNetwork.Stop();assert(a.DevSimulation.Snapshot().chat==0)
assert(b.DevSimulation.Snapshot().chat==2 and sentinel.db==db and db.marker=="unchanged")
print("Company simulation: bidirectional records, test banner, BST fixtures, replay, recovery, and isolation passed")

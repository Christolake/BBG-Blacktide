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
-- Each group must execute in a separate scheduled callback, including completion.
local callbacks,groupCount,done={},0,false
local active=true
E.RunAsync(E.Groups,function(_,fn) callbacks[#callbacks+1]=fn end,function() return active end,
  function(_,rows) assert(#rows>0);groupCount=groupCount+1 end,
  function(rows) local _,p,f=E.Report(rows);assert(p==78 and f==0);done=true end)
assert(#callbacks==1 and groupCount==0)
for i=1,3 do
  table.remove(callbacks,1)()
  assert(groupCount==i and #callbacks==1 and not done)
end
table.remove(callbacks,1)()
assert(done and #callbacks==0)
done=false
E.RunAsync(E.Groups,function(_,fn) callbacks[#callbacks+1]=fn end,function() return active end,nil,function() done=true end)
active=false;table.remove(callbacks,1)()
assert(not done and #callbacks==0)
print("Frame-separated BST runner and cancellation passed")


-- Exercise the actual addon-owned login UI without the native popup manager.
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
local nativeDialogs={}
StaticPopupDialogs=nativeDialogs
StaticPopup_Show=function() error("native popup used") end
local dialog,field,buttons
local function frame()
  local f={scripts={},shown=false,value=""}
  for _,name in ipairs({"SetSize","SetPoint","SetFrameStrata","EnableMouse","SetMaxLetters","SetPassword","SetAutoFocus","ClearFocus","SetLabel"}) do f[name]=function() end end
  f.SetScript=function(self,event,fn) self.scripts[event]=fn end
  f.SetText=function(self,text) self.value=text end
  f.GetText=function(self) return self.value end
  f.Show=function(self) self.shown=true end
  f.Hide=function(self) self.shown=false;if self.scripts.OnHide then self.scripts.OnHide(self) end end
  f.IsShown=function(self) return self.shown end
  return f
end
session.UI={Box=function() dialog=frame();buttons={};return dialog end,Text=frame,
  EditBox=function() field=frame();return field end,
  Button=function(_,_,_,_,fn) local b=frame();b.click=fn;buttons[#buttons+1]=b;return b end}
assert(loadfile("development/Sandbox.lua"))("BlacktideDev",session)
assert(not session.DevOfficer() and next(session.Config.authority.keys)==nil)
current="Blacktide"
assert(not session.ToggleDevOfficer() and dialog==nil)
current=g
assert(session.ToggleDevOfficer() and dialog:IsShown())
field:SetText("wrong");buttons[1].click()
assert(not session.DevOfficer() and field:GetText()=="" and not dialog:IsShown())
assert(session.ToggleDevOfficer())
field:SetText("test only");buttons[2].click()
assert(not session.DevOfficer() and field:GetText()=="" and not dialog:IsShown())
assert(session.ToggleDevOfficer())
field:SetText("test only");field.scripts.OnEscapePressed()
assert(not session.DevOfficer() and field:GetText()=="" and not dialog:IsShown())
assert(session.ToggleDevOfficer())
field:SetText("test only");field.scripts.OnEnterPressed()
assert(session.DevOfficer() and field:GetText()=="" and not dialog:IsShown())
assert(session.ToggleDevOfficer() and not session.DevOfficer())
assert(session.ToggleDevOfficer())
field:SetText("test only");buttons[1].click()
assert(session.DevOfficer())
current="The Tide Rises";update()
assert(not session.DevOfficer())
assert(StaticPopupDialogs==nativeDialogs and next(nativeDialogs)==nil)
print("Local authentication, private dialog and guild boundary passed")
-- TTR is test-network eligible by real officer rank but never gets the
-- development override or live configuration.
local testRank=2
GetGuildInfo=function() return current,"Officer",testRank end
assert(session.ToggleDevOfficer())
field:SetText("test only");testRank=3;update()
assert(not dialog:IsShown() and field:GetText()=="" and not session.DevAuthenticated())
testRank=2;assert(session.ToggleDevOfficer())
field:SetText("test only");buttons[1].click()
assert(session.DevAuthenticated() and not session.DevOfficer() and session.DevTestSide()=="T")
testRank=3;update()
assert(not session.DevAuthenticated() and not session.DevOfficer())
print("TTR test-network eligibility passed")

-- The named primary-guild developer needs the same local test credential,
-- never gains the real officer override, and is pilot-only for transport.
current="Blacktide";testRank=6
local fullName="Lakhae"
session.UnitFullName=function() return fullName end
session.me="Lakhae"
local pilotStarts,netStarts,pilotStops=0,0,0
session.DevPilot={Start=function() pilotStarts=pilotStarts+1 end,Stop=function() pilotStops=pilotStops+1 end}
session.DevNetwork={Start=function() netStarts=netStarts+1 end,Stop=function() end}
assert(not session.ToggleDevOfficer()) -- first name alone is not enough
fullName="Lakhae Other";session.me="Lakhae Sunblight"
assert(not session.ToggleDevOfficer()) -- conflicting full identity
fullName="Lakhae Sunblight";session.me="Lakhae"
assert(session.ToggleDevOfficer() and dialog:IsShown())
field:SetText("wrong");buttons[1].click()
assert(not session.DevAuthenticated() and pilotStarts==0 and netStarts==0)
assert(session.ToggleDevOfficer())
field:SetText("test only");buttons[1].click()
assert(session.DevAuthenticated() and session.DevTestSide()=="L" and not session.DevOfficer())
assert(pilotStarts==1 and netStarts==0)
assert(session.Config.guilds.blacktide==nil and next(session.Config.authority.keys)==nil and not session.Config.trust.enabled)
current="Unrelated Guild";update()
assert(not session.DevAuthenticated() and pilotStops==1 and not session.ToggleDevOfficer())
current="Blacktide";session.me="Lakhae Sunblight";fullName="Lakhae"
assert(session.DevTestSide()=="L") -- roster-resolved full name
current="The Tide Rises";assert(not session.DevTestSide()) -- non-officer TTR unchanged
print("Named Blacktide developer pilot access and isolation passed")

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

-- Actual application modules running across the authenticated QA transport.
clock=clock+6
for _,bt in ipairs({a,b}) do
  bt.DevTestFactories=sentinel.DevTestFactories
  bt.DevTestFixtures=sentinel.DevTestFixtures
  bt.Alerts={Push=function(alert) assert(alert.test and alert.title=="MVP QA | WAR HORN") end}
  assert(loadfile("development/TestMVP.lua"))("BlacktideDev",bt)
end
a.DevNetwork.Start(token);b.DevNetwork.Start(token)
command(a,"pair Bob Test");flush();command(b,"pair Alice Test");flush()
local function mvp(bt,cmd) currentSender=bt.me;bt.DevMVP.Command(cmd);flush() end
mvp(a,"status");mvp(b,"status")
assert(a.DevMVP.Snapshot() and b.DevMVP.Snapshot(),table.concat(logs,"\n"))
mvp(a,"chat");mvp(b,"chat")
assert(a.DevMVP.Snapshot().chat==1 and b.DevMVP.Snapshot().chat==1)
mvp(a,"chat");assert(b.DevMVP.Snapshot().chat==1)
mvp(a,"relay");mvp(b,"relay");tick()
assert(a.DevMVP.Snapshot().chat==2 and b.DevMVP.Snapshot().chat==2)
assert(a.DevMVP.Snapshot().bridge==2 and b.DevMVP.Snapshot().bridge==2)
clock=clock+6
mvp(a,"horn");mvp(b,"horn");tick()
assert(not a.DevMVP.Snapshot().failed and not b.DevMVP.Snapshot().failed
  and a.DevMVP.Snapshot().horn==2 and b.DevMVP.Snapshot().horn==2,table.concat(logs,"\n"))
clock=clock+6
mvp(a,"ledger");tick()
for _,bt in ipairs({a,b}) do
  local s=bt.DevMVP.Snapshot()
  assert(not s.failed and s.blacktide==1 and s.ttr==1,table.concat(logs,"\n"))
  assert(#s.donors==2 and s.donors[1].gold==200000 and s.donors[2].gold==100000)
  mvp(bt,"donors")
  local m=bt.DevMVP.Snapshot()
  assert(m.board>=3 and m.memberDonors==2 and m.memberGold==300000 and not m.memberPrivate)
end
a.DevNetwork.Stop();assert(a.DevMVP.Snapshot()==nil and sentinel.db==db)
print("Real MVP application modules: chat relay, deduplication, signed War Horn, ledger exchange and donors passed")

-- One batch starts both clients and returns independently computed reports.
clock=clock+6
timers={}
for _,bt in ipairs({a,b}) do
  bt.After=function(delay,fn) timers[#timers+1]={bt,fn,clock+delay} end
end
a.DevNetwork.Start(token);b.DevNetwork.Start(token)
command(a,"pair Bob Test");flush();command(b,"pair Alice Test");flush()
mvp(a,"all")
local count=0
while #timers>0 do
  table.sort(timers,function(a,b)return a[3]<b[3] end)
  local task=table.remove(timers,1)
  currentSender=task[1].me;clock=task[3];task[2]();flush()
  count=count+1;assert(count<300,"unbounded batch")
end
mvp(a,"report");mvp(b,"report")
assert(seen("Alice Test:[MVP QA] Local: 10/10 passed | peer: 10/10 passed") and seen("Bob Test:[MVP QA] Local: 10/10 passed | peer: 10/10 passed"),table.concat(logs,"\n"))
assert(not seen(" | peer: FAIL") and sentinel.db==db)
print("One-command batch: both clients, guild-local applications, cross-guild applications and BST fixture suite passed")

-- Native custom-channel contract: API calls are mocked here; in-game QA
-- uses the real JoinTemporaryChannel / CHAT_MSG_ADDON transport.
local function pilotTest(countClients)
  local allNames={"Lakhae Sunblight","Other Officer","Test Leader"}
  local active,handlers,joined,queue,pending,output={}, {}, {}, {}, {}, {}
  local now,exec=1000,nil
  local joinCalls,leaveCalls,sends=0,0,0
  GetTime=function() return now end
  local function channelName(name)
    local v=joined[exec]
    return v and v.name==name and v.id or 0
  end
  GetChannelName=channelName
  JoinTemporaryChannel=function(name,password)
    assert(name:match("^BTQAPilot[0-9a-f]+$") and #password==18)
    for _,v in pairs(joined) do assert(v.name==name and v.password==password,"group channel mismatch") end
    joinCalls=joinCalls+1;joined[exec]={name=name,password=password,id=100+joinCalls}
  end
  LeaveChannelByName=function(name)
    if joined[exec] and joined[exec].name==name then joined[exec]=nil;leaveCalls=leaveCalls+1 end
  end
  local captured
  C_ChatInfo={
    RegisterAddonMessagePrefix=function(prefix) assert(prefix=="BTDEVPILOT1");return true end,
    SendAddonMessage=function(prefix,msg,dist,target)
      assert(prefix=="BTDEVPILOT1" and dist=="CHANNEL" and joined[exec] and joined[exec].id==target and #msg<=255)
      sends=sends+1
      for i,v in pairs(joined) do
        queue[#queue+1]={i,prefix,msg,dist,allNames[exec],v.name,v.id}
        if msg:find("|CHAT|",1,true) then
          queue[#queue+1]={i,prefix,msg,dist,allNames[exec],v.name,v.id} -- transport replay
        end
      end
      captured={prefix,msg,dist,allNames[exec]}
      return true
    end}
  local function flushPilot()
    local previous=exec
    while #queue>0 do
      local q=table.remove(queue,1);exec=q[1]
      handlers[exec].CHAT_MSG_ADDON(nil,q[2],q[3],q[4],q[5],q[6],nil,q[7],q[6])
    end
    exec=previous
  end
  for i=1,countClients do
    local idx=i
    active[i]=true;handlers[i]={}
    local b={me=allNames[i],db={marker="isolated"},DevAuthenticated=function()return active[idx] end,
      DevTestSide=function()return idx==1 and "L" or (idx==3 and "A" or "T") end,
      DevTestFactories=sentinel.DevTestFactories,DevTestEngine=E,
      On=function(event,fn) handlers[idx][event]=fn end,
      After=function(delay,fn) pending[#pending+1]={idx,now+delay,fn} end,
      Print=function(msg) output[#output+1]=idx..":"..msg end,
      Alerts={Push=function(alert) assert(alert.test and alert.title=="PILOT QA | WAR HORN") end}}
    sentinel["pilot"..i]=b
    sentinel.DevTestFactories.Security("BlacktideDev",b,{GetTime=GetTime,Realm=function()return nil end})
    assert(loadfile("development/TestPilot.lua"))("BlacktideDev",b)
    exec=i;b.DevPilot.Command("join Other Officer")
    assert(not joined[i],"unauthenticated session entered channel")
    b.DevPilot.Start(token)
    local names={}
    for j=1,countClients do if j~=i then names[#names+1]=allNames[j] end end
    b.DevPilot.Command("join "..table.concat(names,", "))
    assert(joined[i])
  end
  exec=1;sentinel.pilot1.DevPilot.Command("all");flushPilot()
  -- The sender cannot be substituted, even if the packet itself is genuine.
  exec=2;local v=joined[2]
  handlers[2].CHAT_MSG_ADDON(nil,captured[1],captured[2],captured[3],"Outside Person",v.name,nil,v.id,v.name)
  local n=0
  while #pending>0 do
    table.sort(pending,function(a,b)return a[2]<b[2] end)
    local t=table.remove(pending,1)
    exec=t[1];now=t[2];t[3]();flushPilot()
    n=n+1;assert(n<250,"pilot timer runaway")
  end
  local pass={}
  for _,line in ipairs(output) do
    local idx=line:match("^(%d+):%[PILOT QA%] PILOT COMPLETE: ALL PASS$")
    if idx then pass[idx]=true end
  end
  for i=1,countClients do assert(pass[tostring(i)],table.concat(output,"\n")) end
  assert(joinCalls==countClients*2-1 and leaveCalls==countClients-1 and sends>0)
  for i=1,countClients do
    exec=i;active[i]=false;handlers[i].GUILD_ROSTER_UPDATE()
    assert(not joined[i] and sentinel["pilot"..i].db.marker=="isolated")
  end
  assert(next(joined)==nil)
  print("Native channel pilot contract passed with "..countClients.." clients")
end
pilotTest(2)
pilotTest(3)

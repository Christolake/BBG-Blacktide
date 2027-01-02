-- Synthetic encounter stream. No WoW client or saved variables required.
local event,now,officer,linked,known= nil,1000000,true,true,false
local guild="A"
local BT={db={},L=setmetatable({},{__index=function(_,k) return k end}),
  Lf=function(k,n) return k..n end,
  RealOfficerSelf=function() return officer end,
  ExperimentalVisible=function(f) return f=="spoils" end,
  GuildName=function() return guild end,Identity=function() return guild end,
  SameGuild=function(a,b) return a==b end,IsSisterGuild=function(g) return linked and g=="B" end,
  Now=function() return now end,
  RaidPoints={View=function() return {members={{main="Alpha",crew="red"},{main="Beta",crew="red"}}} end}}
local env=setmetatable({
  CreateFrame=function() return {RegisterEvent=function() end,SetScript=function(_,_,fn) event=fn end} end,
  IsInRaid=function() return true end,UnitGUID=function() return "test" end,
  GetTime=BT.Now, date=os.date,GetNumGroupMembers=function() return 4 end,
  GetRaidRosterInfo=function(i) return ({"Alpha","Beta","Guest","Bench"})[i],0,1,60,"Mage",nil,i==4 and "City" or "Test",true end,
  GetGuildInfo=function(unit) return ({raid1="A",raid2="B"})[unit] end,
  GetInstanceInfo=function() return "Test","raid",1,"Normal",10,nil,nil,99 end,
  GetNumSavedInstances=function() return known and 1 or 0 end,
  GetSavedInstanceInfo=function() return "Test",0,0,1,true,nil,nil,true,0,0,2 end,
  UnitHealth=function() return 17 end,UnitHealthMax=function() return 100 end
},{__index=_G})
setfenv(assert(loadfile("RaidProgress.lua")),env)("Test",BT)
local P=BT.RaidProgress
local function start(id)
  event(nil,"ENCOUNTER_START",id,"Boss"..id,1,10)
  event(nil,"UNIT_HEALTH","boss1")
end
local function finish(id,win,seconds)
  now=now+seconds
  event(nil,"ENCOUNTER_END",id,"Boss"..id,1,10,win)
end
linked=false
start(1);finish(1,1,15)
assert(not BT.db.raidProgress)
linked=true
BT.RaidTeams={Info=function() return {confirmed=true,leader="Alpha"} end}
local crew,leader=P.VictoryTeam("Test")
assert(crew=="red" and leader=="Alpha")
BT.RaidTeams.Info=function() return {confirmed=false,leader="Alpha"} end
assert(not select(2,P.VictoryTeam("Test")))
BT.RaidTeams.Info=function() return {confirmed=true,leader="Bench"} end
assert(not select(2,P.VictoryTeam("Test")) and not P.VictoryTeam("Other"))
start(1);officer=false;finish(1,1,10)
assert(not BT.db.raidProgress)
officer=true
start(1);finish(1,0,33)
local r=P.Data()["99:1"]
assert(#P.Firsts()==0 and r.bosses[1].tries[1].low==17)
assert(P.NextCrew("")=="red" and P.NextCrew("red")=="")
start(1);finish(1,1,20);finish(1,1,5)
start(1);finish(1,1,10)
assert(#P.Firsts()==1 and r.bosses[1].fastest.red==10)
local first=r.bosses[1].first[""]
assert(first.seconds==20 and #first.people==3 and first.people[3].guest)
start(2);now=now+42;event(nil,"BOSS_KILL",2,"Boss2");finish(2,1,1)
assert(#r.bosses[2].tries==1)
assert(#P.Firsts()==2 and not r.clear)
known=true;event(nil,"UPDATE_INSTANCE_INFO")
assert(#P.Firsts()==3 and r.clear.id==2)
local state={crew="red"}
local rows=P.Rows(state)
assert(rows[1].balance=="2/2" and #rows==3 and rows[1].attempts==4 and rows[1].raidName=="Test")
rows[2].action()
rows=P.Rows(state)
assert(rows[2].focus and #rows==4)
rows[3].action()
assert(#P.Rows(state)==7)
now=now+604801
assert(#P.Rows({crew="",week=true})==0)
assert(#P.Rows({crew="blue"})==0)
guild="B";assert(#P.Firsts()==0)
guild="A";assert(#P.Firsts()==3)
for i=1,105 do start(1);finish(1,0,5) end
assert(#r.bosses[1].tries==100 and r.bosses[1].first[""]==first)
assert(r.bosses[1].counts.red==108 and r.bosses[1].best.red.low==17)
officer=false;assert(#P.Firsts()==0)
local saved=BT.db.raidProgress["A:test"]
start(3);finish(3,1,9)
assert(#P.Firsts()==1 and not saved["99:1"].bosses[3],"member observations never write the officer record")
print("Raid Progress: mixed guilds, scope, permissions, wipes, records, roster, delayed totals, filters and retention OK")

-- Public read model with actual compression, distinct private observations.
local function verify(cond) assert(cond);passed=passed+1 end
local function client(me,admin)
  local handlers,out={},{}
  local b={db={},roster={Chief={online=true},Viewer={online=true}},Comms={},RaidProgress={revision=0},
    InGuild=function() return true end,Identity=BT.Identity,ExperimentalVisible=BT.ExperimentalVisible,
    Now=BT.Now,GuildName=BT.GuildName,SameGuild=BT.SameGuild,IsSisterGuild=BT.IsSisterGuild,
    IsOfficerName=function(n) return n=="Chief" end,RealOfficerSelf=function() return admin end,
    IsMe=function(n) return me==n end,Short=function(n) return n end,WhisperTarget=function(n) return n end,
    Security={Budget=function() return true end,CleanName=function(s,n) return s:sub(1,n) end},
    Officers={CompanyOfficerGuild=function(n) if n=="Chief" then return guild end end},
    Fleet={SisterOfficersOnline=function() return {} end,Vouch=function() end}}
  b.Comms.On=function(k,fn) handlers[k]=fn end
  b.Comms.Whisper=function(to,k,...)
    local p={}
    for i=1,select("#",...) do p[i]=tostring((select(i,...))) end
    out[#out+1]={k=k,args=p}
  end
  b.Comms.Paced=function(to,_,...) b.Comms.Whisper(to,...) return true end
  assert(loadfile("LibDeflate.lua"))("Test",b)
  assert(loadfile("Compression.lua"))("Test",b)
  setfenv(assert(loadfile("RaidHistory.lua")),env)("Test",b)
  b.receive=function(who,p) handlers[p.k](who,"WHISPER","a",unpack(p.args)) end
  b.out=out
  return b
end
local sender=client("Chief",true)
local viewer=client("Viewer",false)
viewer.roster.Chief.online=false
viewer.RaidProgress.RequestHistory()
verify(viewer.RaidProgress.HistoryStatus()=="rp_sync_none")
viewer.roster.Chief.online=true
now=now+6
sender.db.raidProgress={["A:other"]=saved,["B:other"]={}}
viewer.RaidProgress.RequestHistory()
verify(viewer.RaidProgress.HistoryStatus()=="rp_sync_wait")
local empty=client("Chief",true)
local other=client("Viewer",false)
other.RaidProgress.RequestHistory()
empty.receive("Viewer",other.out[1])
other.receive("Chief",empty.out[1])
verify(other.RaidProgress.HistoryStatus()=="rp_sync_empty")
sender.receive("Viewer",viewer.out[1])
verify(#sender.out>1)
viewer.receive("Unknown",sender.out[1])
for i=#sender.out,2,-1 do viewer.receive("Chief",sender.out[i]) end
verify(viewer.RaidProgress.HistoryStatus()=="rp_sync_parts")
now=now+95
viewer.RaidProgress.RequestHistory()
verify(#viewer.out==1)
verify(not next(viewer.RaidProgress.PublicData()))
viewer.receive("Chief",sender.out[1])
local data=viewer.RaidProgress.PublicData()["99:1"]
verify(data and data.clear and data.bosses[1].first.red and #data.bosses[1].first.red.people==2)
verify(not viewer.db.raidProgress and not data.bosses[3])
-- A rejected final part must not leave the UI stuck at 100%.
do
  local retry=client("Viewer",false)
  retry.RaidProgress.RequestHistory()
  local id=retry.out[1].args[1]
  retry.receive("Chief",{k="RHD1",args={id,"5","1","1","bad"}})
  verify(retry.RaidProgress.HistoryStatus()=="rp_sync_invalid")
  verify(not next(retry.RaidProgress.PublicData()))
  now=now+181
  retry.RaidProgress.RequestHistory()
  verify(#retry.out==2 and retry.RaidProgress.HistoryStatus()=="rp_sync_wait")
  retry.receive("Chief",{k="RHD1",args={id,"0","0","0","empty"}})
  verify(retry.RaidProgress.HistoryStatus()=="rp_sync_wait")
  local fresh=client("Chief",true)
  fresh.db.raidProgress=sender.db.raidProgress
  fresh.receive("Viewer",retry.out[2])
  for _,part in ipairs(fresh.out) do retry.receive("Chief",part) end
  verify(retry.RaidProgress.PublicData()["99:1"].clear and not retry.RaidProgress.HistoryStatus())
end
local guard=sender.RaidProgress.HistoryGuard("Viewer","RHD1")
verify(guard())
sender.roster.Viewer=nil
verify(not guard())
local loaded=client("Viewer",false)
loaded.db=viewer.db
verify(loaded.RaidProgress.PublicData()["99:1"].bosses[2].first.red)
guild="B"
verify(not next(loaded.RaidProgress.PublicData()))
guild="A"
BT.RaidPoints.View=function() return nil end
BT.GoWBridge={Teams=function() return {{name="Blue",id=1}} end,
  Members=function() return {{name="Alpha"},{name="Beta"}} end}
verify(P.VictoryTeam("Test")=="Blue")
BT.GoWBridge.Teams=function() return {{name="Blue",id=1},{name="Red",id=2}} end
verify(not P.VictoryTeam("Test"))
event(nil,"BOSS_KILL",4,"Boss4")
event(nil,"BOSS_KILL",4,"Boss4")
verify(#P.Data()["99:1"].bosses[4].tries==1)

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

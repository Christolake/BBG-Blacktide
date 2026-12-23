local oldTime,oldLevel=GetTime,UnitLevel
local now,home=100,"Home"
GetTime=function() return now end
UnitLevel=function() return 43 end
local events,sent,timers={}, {}, {}
local function send(...) sent[#sent+1]={...} end
local b={
  me="Demo",db={roles={Demo="TH"}},roster={Mate={online=true}},
  IsMe=function(n) return n=="Demo" end,InGuild=function() return true end,
  GuildName=function() return home end,HasSisterGuild=function() return true end,
  IsSisterGuild=function(g) return g=="Other" end,
  GuildCfgByName=function() return {displayName="Other"} end,
  After=function(_,fn) timers[#timers+1]=fn end,
  On=function(k,fn) events[k]=fn end,
  Comms={On=function(k,fn) events[k]=fn end,Broadcast=send,Fleet=send},
}
assert(loadfile("Security.lua"))("Blacktide",b)
assert(loadfile("Warband.lua"))("Blacktide",b)
local w,recv=b.Warband,events.WBG
assert(#sent==0 and #w.List(0)==0)
w.Set(2,30)
assert(#sent==2 and sent[1][3]==1800 and sent[1][5]=="TH")
assert(#w.List(2,"T")==1 and #w.List(3)==0 and #w.List(2,"D")==0)
assert(#w.List(2,nil,true)==0)
b.db.voiceMode=2
now=now+60; timers[1]()
assert(#w.List(2,nil,true)==1 and sent[3][6]==2)
assert(sent[3][3]==1740)
w.Set(0)
timers[2]()
assert(#sent==6 and sent[5][2]==0 and #w.List(0)==0)
recv("Mate","GUILD","x","1","0","30","D")
assert(#w.List(3,"D")==1)
b.roster.Mate.online=false
assert(#w.List(0)==0)
local c=b.Comms
c.fromGuild,c.fromOwn,c.fromVerified,c.fromChannel="Other",false,false,"fleet"
local function other(k,t,roles) recv("Guest","CHANNEL","x",k,t,40,roles) end
other(2,600,"H")
assert(#w.List(0)==0)
c.fromVerified=true
other(2,8000,"H"); other(2,600,"X"); other(5,0,"-")
assert(#w.List(0)==0)
other(2,600,"H")
assert(w.List(2,"H")[1].guild=="Other")
now=now+136
assert(#w.List(0)==0)
other(3,10,"-"); now=now+11
assert(#w.List(0)==0)
w.Set(1,0)
home="Changed"
events.PLAYER_GUILD_UPDATE()
timers[#timers]()
assert(#sent==8 and #w.List(0)==0)
GetTime,UnitLevel=oldTime,oldLevel
print("Warband availability OK")

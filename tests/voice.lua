local saved={}
for _,k in ipairs({"GetNumGroupMembers","UnitIsGroupLeader","UnitGUID","IsInRaid","InCombatLockdown","GetInstanceInfo","GetTime"}) do
  saved[k]={_G[k]}
end
local size,lead,combat,raid,now,member=4,"player",false,false,1000,"one"
GetNumGroupMembers=function() return size end
UnitIsGroupLeader=function(u) return u==lead end
UnitGUID=function(u) return u=="party4" and member or u end
IsInRaid=function() return raid end
InCombatLockdown=function() return combat end
GetTime=function() return now end
GetInstanceInfo=function() return "Test dungeon","party" end
local events,alerts,sent,menu={},{},{}
local function register(k,f) events[k]=f end
local b={db={},Now=GetTime,On=register,After=function(_,f) f() end,
  L=setmetatable({vc_join="%s %s"},{__index=function(_,k)return k end}),
  Lf=function(_,a,c) return a.." "..c end,Print=function() end,
  IsMe=function() return false end,Security={Budget=function()return true end},
  LootRoll={UnitOf=function(n) return n=="Lead" and "party1" or "party2" end},
  Comms={On=register,Group=function(...) sent[#sent+1]={...} end},
  UI={Menu=function(_,items) menu=items end},Warband={VoiceChanged=function()end},
  Alerts={Push=function(a) alerts[#alerts+1]=a end}}
assert(loadfile("Voice.lua"))("Blacktide",b)
local update,recv=events.GROUP_ROSTER_UPDATE,events.VCH
update(); assert(#alerts==0)
size=5; combat=true; update(); assert(#alerts==0)
combat=false; events.PLAYER_REGEN_ENABLED(); update()
assert(#alerts==1 and alerts[1].title=="Test dungeon" and #sent==0)
b.Voice.Open(); menu[10].onClick(); menu[1].onClick()
assert(#sent==1 and sent[1][2]==6 and sent[1][3]=="OOC")
now=1020; update(); assert(#sent==1)
member="two"; update(); update(); assert(#sent==2)
lead="party1"; update(); assert(not b.Voice.choice)
recv("Wrong","PARTY","x","6","IC")
recv("Lead","RAID","x","6","IC")
recv("Lead","PARTY","x","99","IC")
recv("Lead","PARTY","x","6","invalid")
assert(#alerts==1)
combat=true; recv("Lead","PARTY","x","6","IC")
assert(#alerts==1)
combat=false; update(); recv("Lead","PARTY","x","6","IC")
assert(#alerts==2 and alerts[2].text=="Dungeon 1 IC")
b.Voice.Open(); menu[3].onClick()
recv("Lead","PARTY","x","7","IC"); assert(#alerts==2)
b.db.voiceMode=1; b.db.voiceReminders=false
recv("Lead","PARTY","x","7","IC"); assert(#alerts==2)
b.db.voiceReminders=true; raid=true
recv("Lead","RAID","x","13","OOC"); assert(#alerts==3)
events.GROUP_LEFT()
lead,raid,size,now="player",false,3,1050
b.Voice.Open(); menu[10].onClick(); menu[2].onClick()
assert(#sent==2)
size=5; update(); update()
assert(#sent==3 and sent[3][3]=="IC")
for k,v in pairs(saved) do _G[k]=v[1] end
print("Voice invitations OK")

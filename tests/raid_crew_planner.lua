local old=GuildsOfWow
local officer,guild,seq=true,"Blacktide",1
local people={}
for i=1,6 do people[i]={id="m"..i,main="Raider"..i,crew="alpha",balance=i*5} end
local B={RealOfficerSelf=function()return officer end,ExperimentalVisible=function()return true end,
  Identity=function()return "domain" end,GuildName=function()return guild end,Now=function()return 100 end,
  Voyages={RaidScope=function()return guild,"Realm",1 end,RaidEvents=function()return {{id="e",guild=guild,t=200,title="Raid"}}end},
  RaidPoints={View=function()return {members=people,sequence=seq}end}}
local function test(ok,label)check(ok,"crew planner: "..label)end
local data={guild="Blacktide",guildRealmNormalized="Realm",guildRegionId=1,wishlists={
  {name="Raider1",realmNameNormalized="Realm",wishlist={{itemId=1},{itemId=2,isObtained=true}}}}}
GuildsOfWow={Wishlists={state={guildWishlistData=data},
  GetGuildTeams=function()return {{id=7,name="Team"}}end,
  BuildRosterMemberSet=function(_,id)if id==7 then return {["Raider1-Realm"]=true,["Guest-Realm"]=true}end end,
  IsWishlistDataStale=function()return false end}}
assert(loadfile("GoWBridge.lua"))("Blacktide",B)
assert(loadfile("RaidCrewPlanner.lua"))("Blacktide",B)
local G,P=B.GoWBridge,B.RaidCrewPlanner
test(#G.Teams()==1,"scoped team")
test(P.New("gow","7") and #P.View().people==2,"team imported read-only")
local v=P.View();test(v.people[1].balance==nil and v.people[2].balance==5 and v.people[2].wishlist==1,"guest not assigned points, matching signed main and wishlist")
test(P.New("signed","alpha") and #P.View().people==6,"signed fallback")
test(not P.Assign("m1",1),"unconfirmed cannot be grouped")
for i=1,6 do test(P.SetStatus("m"..i,"confirmed"),"confirm "..i) end
for i=1,5 do test(P.Assign("m"..i,1),"assign "..i) end
test(not P.Assign("m6",1),"max five per group")
test(P.SetRole("m1","tank") and P.SetRole("m2","healer") and P.View().counts.tank==1,"role counts")
test(P.Assign("m6",8) and not P.SetSize(20),"size cannot orphan group")
test(P.SetStatus("m6","standby") and P.SetSize(20) and P.View().assigned==5,"standby removes slot")
test(P.Event("e") and P.Export():find("Raid",1,true),"event and CSV")
v=P.View();v.people[1].balance=999;test(P.View().people[1].balance==5 and people[1].balance==5,"copy and no ledger mutation")
seq=2;test(P.View().stale and P.View().people[1].balance==nil and not P.Export():find('"5","1"',1,true),"signed revision invalidates displayed balance")
officer=false;test(not P.View() and not P.New("signed","alpha"),"rank revocation discards plan")
officer=true;guild="Other";test(#G.Teams()==0 and not P.New("gow","7"),"foreign guild rejected")
guild="Blacktide";data.wishlists[1].wishlist[1].itemId=0
local _,status=G.WishlistCounts();test(status=="invalid","malformed wishlist rejected")
GuildsOfWow=old

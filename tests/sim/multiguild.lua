-- Four explicitly configured guilds; production itself still has only two.
local fixture = dofile("tests/multi_guild_fixture.lua")
local defs = {
  {"Alice","Blacktide",0},
  {"Tia","The Tide Rises",0},
  {"Dora","Blacktide 2",0},
  {"Eli","Tides Still Rises",0},
  {"Dgrunt","Blacktide 2",3},
}
local rosters = {}
for _,d in ipairs(defs) do
  rosters[d[2]]=rosters[d[2]] or {}
  rosters[d[2]][d[1]]={name=d[1],rankIndex=d[3],online=true}
end
local all={}
for _,d in ipairs(defs) do all[#all+1]=makeClient(d[1],d[2],rosters[d[2]],d[3]) end
local A,T,D,E,M=unpack(all)
for _,c in ipairs(all) do
  local B=c.BT
  B.Config.guilds.bt2={key="bt2",displayName="Blacktide 2",nameMatch={"blacktide 2"},company="blacktide",officerMaxRank=9}
  B.Config.guilds.tsr={key="tsr",displayName="Tides Still Rises",nameMatch={"tides still rises"},company="blacktide"}
  B.Config.authority.keys={{name="Test multi",role="gm", n=fixture.n}}
  B.db.officerDoc=nil
  local txt=fixture.text.."|"..fixture.sig
  local total=math.ceil(#txt/170)
  for i=1,total do c.handlers.OD("TestSigner","GUILD","x",i,total,fixture.version,txt:sub((i-1)*170+1,i*170)) end
  B.db.fleetChan={name="BBGFold000001",pw="password1234",rev=NOW,confirmed=B.Now()}
  check(#B.Crew.SisterGuilds()==3,"three linked guilds discovered from "..c.guild)
  check(#B.Bank.CompanyBanks()==4,"four banks discovered from "..c.guild)
  check(B.Officers.IsOfficer("Blacktide 2","Dora") and B.Officers.IsOfficer("Tides Still Rises","Eli"),"signed third and fourth guild officers accepted")
  check(not B.Officers.IsOfficer("Blacktide 2","Dgrunt"),"rank 3 not on signed list")
end
check(not M.BT.RealOfficerSelf() and M.BT.Officers.CompanyOfficerGuild("Dgrunt")==nil,"rank 3 member denied locally")
local B=A.BT
do
  local n=0
  for _,client in ipairs({M,A}) do
    local b=client.BT
    local hello,broadcast=b.Ledger.Hello,b.Comms.Broadcast
    b.Ledger.Hello=function() n=n+1 end
    b.Comms.Broadcast=function() end
    b.Crew.Ask(true)
    b.Crew.Ask(true)
    b.Ledger.Hello,b.Comms.Broadcast=hello,broadcast
    check(n==(client==A and 1 or 0),"manual roster recovery is officer-only and throttled")
  end
end
B.db.fleetChan.due=B.Now()
B.Officers.Met("Tia")
B.Fleet.MaybeRotate()
check(B.Fleet.WaitingOther() and B.db.fleetChan.name=="BBGFold000001","one reachable guild does not trigger rotation")
B.Officers.Met("Dora")
B.Fleet.MaybeRotate()
check(B.Fleet.WaitingOther() and B.db.fleetChan.name=="BBGFold000001","two reachable guilds do not trigger rotation")
B.Officers.Met("Eli")
B.Fleet.MaybeRotate()
local name=B.db.fleetChan.name
check(name~="BBGFold000001" and not B.Fleet.WaitingOther(),"all three linked guilds reachable triggers rotation")
run(5)
for _,c in ipairs(all) do check(c.BT.db.fleetChan.name==name,"new channel converges in "..c.guild) end
-- Activity must be individually selectable, and the combined view must only
-- count intervals observed by all participating guilds.
B.Identity=function(g) return "US:RPPVP:Horde:"..g:lower() end
assert(loadfile("CompanyIntelligence.lua"))("Blacktide",B)
local slot=math.floor(B.Now()/900)
B.db.fleetIntelligence={}
for i,g in ipairs({"Blacktide","The Tide Rises","Blacktide 2","Tides Still Rises"}) do
  B.db.fleetIntelligence[B.Identity(g)]={[slot]={n=i,trust=2}}
end
check(B.Intelligence.Summary("sister",7,"Blacktide 2").average==3,"individual third guild activity")
check(B.Intelligence.Summary("sister",7,"Tides Still Rises").average==4,"individual fourth guild activity")
check(B.Intelligence.Summary("company",7).average==10,"activity combined across all four guilds")
B.db.fleetIntelligence[B.Identity("Tides Still Rises")]={}
check(B.Intelligence.Summary("company",7).observed==0,"missing fourth guild interval is not zero")

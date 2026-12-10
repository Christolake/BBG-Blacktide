-- Actual BST signatures and channel recovery across simulated guilds.
local K=dofile("tests/bst_roster_fixture.lua")
local domain="US:RPPVP:Horde:blacktide"
local ar={Alice={rankIndex=0,online=true},Member={rankIndex=7,online=true}}
local dr={Dora={rankIndex=0,online=true},Other={rankIndex=5,online=true}}
local a=makeClient("Alice","Blacktide",ar,0)
local b=makeClient("Dora","The Tide Rises",dr,0)
local m=makeClient("Member","Blacktide",ar,7)
local function enable(c)
  local x=c.BT
  x.Now=function() return K.now+math.floor(clock-1000) end
  x.Config.guilds.future={key="future",displayName="Tides Still Rises",nameMatch={"tides still rises"},company="blacktide"}
  x.Config.trust={enabled=true,rootKeys={gm=K.root},policyMinVersion={}}
  x.Identity=function() return domain end
  x.MyGuildCfg=function() return x.GuildCfgByName(c.guild) end
  assert(loadfile("Trust.lua"))("Blacktide",x)
  check(x.Trust.InstallPolicy(K.v1.raw,K.v1.sig,"gm"),"BST active policy")
  check(x.Trust.InstallOfficerRoster(K.primary.record,K.primary.sig) and x.Trust.InstallOfficerRoster(K.first.record,K.first.sig),"BST signed officers installed")
  x.db.fleetChan={name="BBGFold000001",pw="oldpassword1",rev=K.now}
end
for _,c in ipairs({a,b,m}) do enable(c) end
check(not m.BT.Fleet.ChannelName(),"legacy channel not imported into BST")
check(a.BT.Fleet.New(),"authorized primary creates independent channel")
local name=a.BT.Fleet.ChannelName()
check(name~=nil and m.BT.Fleet.ChannelName()==name,"local guild receives policy-bound channel")
check(a.BT.db.fleetChan.name=="BBGFold000001","legacy saved data preserved")
check(not b.BT.Fleet.ChannelName(),"other guild initially disconnected")
-- The existing shared channels are not required by a directed officer probe.
ARMADA_OFF,FLEET_OFF=true,true
check(b.BT.Fleet.Probe("Alice"),"authorized remote officer probes directly")
check(b.BT.Fleet.ChannelName()==name,"direct authenticated recovery works across split channels")
local function packet(sender,dist,rev,p,nonce,pw)
  deliver("Dora","FC2",dist,sender,table.pack(domain,p,rev,"BBGFbad000001",pw or "badpassword1",nonce or ""))
end
packet("Alice","WHISPER",K.now+10,1,"wrong")
check(b.BT.Fleet.ChannelName()==name,"unsolicited credential rejected even from officer")
packet("Alice","WHISPER",K.now+10,99,"wrong")
check(b.BT.Fleet.ChannelName()==name,"wrong policy rejected")
deliver("Member","FK","GUILD","Alice",table.pack(K.now+10,"BBGFbad000001","badpassword1"))
check(m.BT.Fleet.ChannelName()==name,"legacy channel downgrade rejected")
deliver("Member","FC2","GUILD","Member",table.pack(domain,1,K.now+10,"BBGFbad000001","badpassword1",""))
check(m.BT.Fleet.ChannelName()==name,"ordinary member cannot distribute credential")
local d=m.BT.db.bstFleetChannels[domain];local confirmed=d.confirmed
d.confirmed=confirmed-1
deliver("Member","FC2","GUILD","Alice",table.pack(domain,1,d.rev,d.name,"wrongpassword1",""))
check(d.confirmed==confirmed-1,"wrong password does not confirm current channel")
-- A known departure invalidates the old channel immediately, even if the
-- player was never seen with the addon. Local rotation does not wait a day.
ar.Leaver={rankIndex=7,online=true}
a.BT.Fleet.CheckCrew();m.BT.Fleet.CheckCrew()
ar.Leaver=nil
a.BT.Fleet.CheckCrew();m.BT.Fleet.CheckCrew()
check(not a.BT.Fleet.TrustStamp() and not m.BT.Fleet.TrustStamp(),"departed member retires old channel")
run(12)
check(a.BT.Fleet.ChannelName()~=nil and a.BT.Fleet.ChannelName()~=name
  and m.BT.Fleet.ChannelName()==a.BT.Fleet.ChannelName(),"rotation proceeds even when other guild is offline")
-- The new ledger protocol also uses actual signed BST officer authorization.
b.BT.Officers.Met("Alice")
local hour=math.floor(b.BT.Now()/3600)
local payload=hour..",deposit,FixtureDonor,10000"
deliver("Dora","LD2","WHISPER","Alice",table.pack("Blacktide","m",2,payload))
local bd=b.BT.Bank.Data("Blacktide")
check(bd and #bd.money==2,"BST signed remote officer may sync cumulative ledger entries")
deliver("Dora","LD2","WHISPER","Alice",table.pack("Blacktide","m",2,payload))
check(#bd.money==2,"BST cumulative ledger replay rejected")
deliver("Dora","LD","WHISPER","Alice",table.pack("Blacktide","m",hour..",deposit,OtherDonor,20000"))
check(#bd.money==2,"BST refuses legacy ledger protocol")
-- Policy replacement invalidates channel, and an older policy cannot reactivate it.
check(a.BT.Trust.InstallPolicy(K.v2.raw,K.v2.sig,"gm"),"policy revision changes")
check(not a.BT.Fleet.ChannelName() and not a.BT.Fleet.TrustStamp(),"old channel generation invalidated")
check(not a.BT.Trust.InstallPolicy(K.v1.raw,K.v1.sig,"gm"),"policy rollback denied")
ARMADA_OFF,FLEET_OFF=nil,nil

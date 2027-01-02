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
-- Members of The Tide Rises on 1.3.x only take the channel from a guild
-- broadcast. A 1.14 officer sends it only while everyone online may have it.
do
  local x=b.BT
  local versions={Old="1.3.17",New="1.14.0-beta1",Other="1.3.17"}
  local allowed={Dora=true,Old=true,New=true,Other=true}
  dr.Old={rankIndex=5,online=true};dr.New={rankIndex=5,online=true}
  local saved={x.HasAddon,x.ChannelAccess,x.Comms.VersionAtLeast,x.Comms.Broadcast,x.db.versions}
  x.db.versions=versions
  x.HasAddon=function(n) return versions[n]~=nil end
  x.ChannelAccess=function(g,n) if g=="The Tide Rises" then return allowed[n] end return true end
  x.Comms.VersionAtLeast=function(v,min) return v==min end
  local sent=0
  x.Comms.Broadcast=function(kind,...) if kind=="FC2" then sent=sent+1 end return saved[4](kind,...) end
  deliver("Dora","FQ2","GUILD","Old",table.pack(domain,1,0,nil))
  run(35)
  check(sent==1,"an older TTR member gets the channel while every online guildmate may have it")
  allowed.Other=false
  deliver("Dora","FQ2","GUILD","New",table.pack(domain,1,0,nil))
  run(35)
  check(sent==1,"no guild broadcast while an unconfirmed guildmate is online")
  x.HasAddon,x.ChannelAccess,x.Comms.VersionAtLeast,x.Comms.Broadcast,x.db.versions=unpack(saved,1,5)
  dr.Old,dr.New=nil,nil
end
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
local notices,connected={},true
local x=m.BT
local previousPrint,previousId=x.Print,x.Fleet.Id
assert(loadfile("TrustSync.lua"))("Blacktide",x)
x.Fleet.Id=function() return connected and x.Fleet.ChannelName() and 1 or nil end
x.Network.RelayCandidateName=function() return connected and "Alice" or nil end
x.db.bstLiveErrors,x.db.bstLiveRelay,x.db.bstLiveProgress,x.db.bstLiveConfirm=true,true,true,true
x.TrustSync.LiveState()
x.Print=function(line) notices[#notices+1]=line end
ar.Leaver={rankIndex=7,online=true}
a.BT.Fleet.CheckCrew();m.BT.Fleet.CheckCrew()
ar.Leaver=nil
a.BT.Fleet.CheckCrew();m.BT.Fleet.CheckCrew()
check(not a.BT.Fleet.TrustStamp() and not m.BT.Fleet.TrustStamp(),"departed member retires old channel")
connected=false
x.TrustSync.LiveState()
x.Fleet.CheckCrew()
check(#notices==1 and notices[1]=="fleet_reconnecting","one outage notice across roster and BST updates")
run(12)
check(a.BT.Fleet.ChannelName()~=nil and a.BT.Fleet.ChannelName()~=name
  and m.BT.Fleet.ChannelName()==a.BT.Fleet.ChannelName(),"rotation proceeds even when other guild is offline")
x.TrustSync.LiveState()
check(#notices==1,"channel delivery alone does not announce recovery")
connected=true
x.TrustSync.LiveState()
x.TrustSync.LiveState()
check(#notices==2 and notices[2]=="fleet_restored","one recovery after joining")
x.Print,x.Fleet.Id=previousPrint,previousId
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
-- Only the hint is broadcast. Simulate an unlinked TTR member and an
-- officer who loses access after requesting the private generation.
do
  local other=makeClient("Other","The Tide Rises",dr,5)
  enable(other)
  local allowed={Dora=true}
  local function access(g,n)
    if g=="The Tide Rises" then return allowed[n] end
    return g=="Blacktide"
  end
  local secrets=0
  for _,c in ipairs({a,b,m,other}) do
    c.BT.ChannelAccess=access
    local broadcast=c.BT.Comms.Broadcast
    c.BT.Comms.Broadcast=function(kind,...)
      if kind=="FC2" or kind=="FC3" or kind=="FK" then secrets=secrets+1 end
      return broadcast(kind,...)
    end
  end
  local old=a.BT.Fleet.ChannelName()
  check(a.BT.Fleet.New(true),"Blacktide officer starts private generation")
  local private=a.BT.Fleet.ChannelName()
  check(private and private~=old,"private rotation replaces the previous channel")
  run(55)
  b.BT.Fleet.Probe("Alice")
  run(15)
  check(m.BT.Fleet.ChannelName()==private and b.BT.Fleet.ChannelName()==private,"both guilds can recover without the previous channel")
  check(not other.BT.Fleet.ChannelName() and secrets==0,"no credential in guild broadcasts or to an unconfirmed member")
  deliver("Dora","FQ3","GUILD","Other",table.pack(domain,1,"100-1-120000"))
  check(not other.BT.db.privateFleet,"unapproved request does not install a channel")
  allowed.Other=true
  run(16)
  other.BT.Fleet.Ask(true)
  check(other.BT.Fleet.ChannelName()==private,"confirmed TTR character can join by directed reply")
  local last=other.BT.db.privateFleet and other.BT.db.privateFleet[domain]
  if last then
    allowed.Other=nil
    other.BT.Fleet.ReviewAccess()
    check(not other.BT.Fleet.ChannelName() and last.pw,"missing evidence suspends without erasing")
    allowed.Other=false
    other.BT.Fleet.ReviewAccess()
    check(not last.name and not last.pw and not other.BT.Fleet.ChannelName(),"lost link forgets credentials")
    allowed.Other=true
    deliver("Other","FC2","GUILD","Dora",table.pack(domain,1,last.rev+1,"BBGFbad000001","badpassword1",""))
    check(not other.BT.Fleet.ChannelName(),"legacy reply cannot restore a retired channel")
    run(31)
    other.BT.Fleet.ReviewAccess()
    check(other.BT.Fleet.ChannelName()==private,"link recovery can request the same private generation")
  end
end
-- Policy replacement invalidates channel, and an older policy cannot reactivate it.
check(a.BT.Trust.InstallPolicy(K.v2.raw,K.v2.sig,"gm"),"policy revision changes")
check(not a.BT.Fleet.ChannelName() and not a.BT.Fleet.TrustStamp(),"old channel generation invalidated")
check(not a.BT.Trust.InstallPolicy(K.v1.raw,K.v1.sig,"gm"),"policy rollback denied")
check(a.BT.Fleet.New() and a.BT.db.privateFleet[domain].policy==2 and not a.BT.db.bstFleetChannels[domain],
  "policy renewal never downgrades private channel delivery")
ARMADA_OFF,FLEET_OFF=nil,nil

-- Normal departures wait on the existing channel. Exercise the real localized
-- system event and roster diff without a third guild being online.
local oldLeave=ERR_GUILD_LEAVE_S
ERR_GUILD_LEAVE_S="%s has left the guild."
local function scenario()
  local ranks={Alice={rankIndex=0,online=true},Pat={rankIndex=7,online=true}}
  local client=makeClient("Alice","Blacktide",ranks,0)
  enable(client)
  local y=client.BT
  local f=y.Fleet
  check(f.New(),"rotation fixture starts with a channel")
  local messages={}
  y.Print=function(line) messages[#messages+1]=line end
  f.CheckCrew()
  local function leave(who,rank,voluntary)
    ranks[who]={rankIndex=rank,online=true}
    f.CheckCrew()
    if voluntary then
      for _,fn in ipairs(client.events.CHAT_MSG_SYSTEM) do fn(nil,who.." has left the guild.") end
    end
    ranks[who]=nil
    f.CheckCrew()
  end
  return y,f,leave,messages
end
local y,f,leave,messages=scenario()
local before=f.TrustStamp()
leave("Pat",7,true)
leave("Sam",6,true)
f.MaybeRotate()
check(f.TrustStamp()==before and #messages==1 and messages[1]=="fleet_rotation_pending","one pending notice, old chat available")
y.Officers.Met("Stranger")
f.MaybeRotate()
check(f.TrustStamp()==before,"unverified contact cannot trigger rotation")
y.Officers.Met("Dora")
local savedTime=GetTime
GetTime=function() return savedTime()+76 end
f.MaybeRotate()
GetTime=savedTime
check(f.TrustStamp()==before,"stale remote contact does not count")
f.MaybeRotate()
check(f.TrustStamp() and f.TrustStamp()~=before,"one verified sister officer suffices")
local after=f.TrustStamp()
f.MaybeRotate()
check(f.TrustStamp()==after,"burst rotates only once")
y,f,leave=scenario()
leave("Pat",7,true)
leave("Officer",2,true)
check(not f.TrustStamp(),"officer departure overrides normal wait")
y,f,leave=scenario()
leave("Pat",7,true)
leave("Removed",7,false)
check(not f.TrustStamp(),"removal or unknown departure overrides normal wait")
y,f,leave=scenario()
before=f.TrustStamp()
leave("Pat",7,true)
local pending=y.db.bstFleetChannels[domain]
pending.rotationRequested=y.Now()-600
f.MaybeRotate()
check(f.TrustStamp()==before,"one officer still waits after ten minutes")
y.roster.Zed={rankIndex=3,online=true}
y.Network.CompanyCapable=function(n) return n=="Zed" end
pending.rotationRequested=y.Now()-599
f.MaybeRotate()
check(f.TrustStamp()==before,"local pair waits for the full ten minutes")
pending.rotationRequested=y.Now()-600
f.MaybeRotate()
check(f.TrustStamp() and f.TrustStamp()~=before,"second local officer after ten minutes")
y,f,leave=scenario()
before=f.TrustStamp()
leave("Pat",7,true)
y.db.bstFleetChannels[domain].rotationRequested=y.Now()-1799
f.MaybeRotate()
check(f.TrustStamp()==before,"single officer waits for the full thirty minutes")
y.db.bstFleetChannels[domain].rotationRequested=y.Now()-1800
f.MaybeRotate()
check(f.TrustStamp() and f.TrustStamp()~=before,"single authorized officer after thirty minutes")
ERR_GUILD_LEAVE_S=oldLeave

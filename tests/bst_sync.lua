-- Two independent clients with genuine signed fixtures and an asynchronous wire.
local F=dofile("tests/bst_roster_fixture.lua")
local wall,clock=F.now,0
local oldTime=GetTime
GetTime=function() return clock end
local peers,queue,wire={}, {}, {}
local recoveryEnabled,fleetEnabled=false,true
local dropPacked
local function after(delay,fn) queue[#queue+1]={t=clock+delay,fn=fn} end
local function advance(seconds)
  local untilAt=clock+seconds
  while true do
    local best
    for i,j in ipairs(queue) do if j.t<=untilAt and (not best or j.t<queue[best].t) then best=i end end
    if not best then break end
    local j=table.remove(queue,best);clock=j.t;j.fn()
  end
  clock=untilAt
end
local function deliver(to,from,route,kind,...)
  local c=to.Comms
  if not c.handlers[kind] then return end
  c.fromChannel=route=="FLEET" and "fleet" or route=="LOBBY" and "lobby" or route=="COMMUNITY" and "community" or route=="RECOVERY" and "community" or nil
  if route=="RECOVERY" then
    for _,p in ipairs(peers) do if p._name==from then c.fromGuild=p.GuildName() end end
  end
  c.handlers[kind](from,route=="GUILD" and "GUILD" or route=="WHISPER" and "WHISPER" or "CHANNEL","tiderises",...)
  c.fromChannel=nil;c.fromGuild=nil
end
local function new(name,guild)
  local BT={_name=name,db={},roster={},Now=function() return wall end,Trim=function(s) return s:match("^%s*(.-)%s*$") end,
    GuildName=function() return guild end,Identity=function() return "US:RPPVP:Horde:blacktide" end,
    IsMe=function(s) return s==name end,On=function() end,After=after}
  assert(loadfile("Config.lua"))("Blacktide",BT)
  BT.Config.raidPointsAuthority="gm" -- (these test the GM-signed journal)
  BT.Config.trust.requireMembership=false
  BT.Config.guilds.future={key="future",displayName="Tides Still Rises",company="blacktide",officerMaxRank=2}
  function BT.GuildCfgByName(g) for _,c in pairs(BT.Config.guilds) do if c.displayName==g then return c end end end
  BT.MyGuildCfg=function() return BT.GuildCfgByName(guild) end
  BT.CompanyOf=function(g) local c=BT.GuildCfgByName(g);return c and c.company end
  BT.SameGuild=function(a,b) return a==b end
  BT.IsSisterGuild=function(g) return g~=guild and BT.CompanyOf(g)=="blacktide" end
  local handlers={}
  local function send(r,k,...)
    local fields={}
    for i=1,select("#",...) do fields[i]=tostring(select(i,...)) end
    wire[#wire+1]={from=name,route=r,kind=k,fields=fields}
    for _,to in ipairs(peers) do
      if to~=BT and (r=="FLEET" or r=="RECOVERY" or to.GuildName()==guild) then
        if not (dropPacked and dropPacked(to,name,r,k,fields)) then
          after(0.01,function() deliver(to,name,r,k,unpack(fields)) end)
        end
      end
    end
    return true
  end
  BT.Comms={handlers=handlers,On=function(k,fn) handlers[k]=fn end,
    Broadcast=function(k,...) return send("GUILD",k,...) end,
    Fleet=function(k,...) if fleetEnabled then return send("FLEET",k,...) end return false end,
    Community=function(k,...) if recoveryEnabled then return send("RECOVERY",k,...) end return false end}
  assert(loadfile("Security.lua"))("Blacktide",BT)
  assert(loadfile("Trust.lua"))("Blacktide",BT)
  assert(loadfile("Officers.lua"))("Blacktide",BT)
  assert(loadfile("TrustSync.lua"))("Blacktide",BT)
  peers[#peers+1]=BT
  BT.Config.trust.rootKeys.gm=F.root
  return BT
end
local a,b=new("Alice","Blacktide"),new("Dora","The Tide Rises")
local function bootstrap(x) x.Config.trust.enabled=true end
local function policy(x,k) return x.Trust.InstallPolicy(F[k].raw,F[k].sig,"gm") end
local function roster(x,k) return x.Trust.InstallOfficerRoster(F[k].record,F[k].sig) end
bootstrap(a)
check(policy(a,"v1") and roster(a,"first"),"BST sync source has valid documents")
do
  local original=a.Security.SHA256
  local calls={}
  a.Security.SHA256=function(text)
    calls[text]=(calls[text] or 0)+1
    return original(text)
  end
  a.TrustSync.Announce(true);advance(5)
  a.Security.SHA256=original
  for _,doc in ipairs(a.Trust.SyncDocuments()) do
    check(calls[doc.raw]==1,"scheduled announcement hashes each document once across transports")
  end
end
check(not b.Trust.Status().active,"disabled receiver ignores synchronization")
bootstrap(b)
advance(90);a.TrustSync.Announce();advance(45)
check(b.Trust.Status().active and b.Trust.Status().version==1,"root policy transferred across Company")
advance(90);a.TrustSync.Announce();advance(45)
check(b.Trust.RosterNames("The Tide Rises") and b.Trust.RosterNames("The Tide Rises")[2]=="Officer","signed roster transferred after policy")
local c=new("Member","The Tide Rises");bootstrap(c)
b.roster.Member={rankIndex=7}
advance(90);check(c.TrustSync.Pull(),"member without policy actively requests public documents");advance(45)
check(c.Trust.Status().active,"ordinary member can receive signed policy from guildmate")
advance(90);c.TrustSync.Pull();b.TrustSync.Announce();advance(45)
check(c.Trust.RosterNames("The Tide Rises")~=nil,"guildmate relays independently verified roster")
-- Valid document bound to exact advertised metadata; tampering and wrong version denied.
local docs=a.Trust.SyncDocuments()
check(#docs==2 and docs[1].kind=="P","export contains only signed current documents")
local q=new("Late","Artissanus Gherræ");bootstrap(q)
check(not q.Trust.ImportDocument(docs[1].raw,"P","-",1,0),"standalone guild cannot import")
local d=new("Late","Blacktide");bootstrap(d)
local p=docs[1]
check(not d.Trust.ImportDocument(p.raw,"P","-",2,0),"policy metadata substitution rejected")
check(not d.Trust.ImportDocument(p.raw.."x","P","-",1,0),"modified signed policy rejected")
-- Unsolicited/other-route chunks and invalid advertisements do not persist.
local function feed(to,from,r,k,...)
  local fields={...};for i,v in ipairs(fields) do fields[i]=tostring(v) end
  deliver(to,from,r,k,unpack(fields))
end
local hash=a.Security.SHA256(p.raw)
local before=#wire
feed(d,"Stranger","LOBBY","BTA","P","-",1,0,hash,#p.raw)
feed(d,"Stranger","COMMUNITY","BTA","P","-",1,0,hash,#p.raw)
feed(d,"Stranger","WHISPER","BTA","P","-",1,0,hash,#p.raw)
feed(d,"Stranger","GUILD","BTA","P","-",1,0,hash,999999999)
feed(d,"Stranger","GUILD","BTD",hash:sub(1,16),1,1,"01")
check(#wire==before and not d.Trust.Status().active,"unsolicited, disallowed and oversized traffic ignored")
-- A complete transfer with a matching digest is still not a signature.
local fake=p.raw.."x"
local fakeHash=d.Security.SHA256(fake)
local encoded=(fake:gsub(".",function(ch) return string.format("%02x",ch:byte()) end))
local total=math.ceil(#encoded/120)
feed(d,"Forger","GUILD","BTA","P","-",1,0,fakeHash,#fake)
for i=total,1,-1 do
  local part=encoded:sub((i-1)*120+1,i*120)
  feed(d,"Forger","GUILD","BTD",fakeHash:sub(1,16),i,total,part)
  if i>1 then feed(d,"Forger","GUILD","BTD",fakeHash:sub(1,16),i,total,part) end
end
check(not d.Trust.Status().active,"complete forged signed document refused despite matching digest")
-- Start intentionally incomplete transfer, then ensure timeout permits recovery.
feed(d,"Stranger","GUILD","BTA","P","-",1,0,hash,#p.raw)
feed(d,"Impostor","GUILD","BTD",hash:sub(1,16),1,1,"01")
feed(d,"Stranger","FLEET","BTD",hash:sub(1,16),1,1,"01")
advance(25)
check(not d.Trust.Status().active,"partial transfer cannot authorize")
advance(120);a.TrustSync.Announce();advance(60)
check(d.Trust.Status().active,"timed out transfer recovers")
-- Superseding/expired roster barriers propagate to late recipients.
check(roster(a,"second"),"new signed roster replaces prior one")
wall=F.now+101
advance(120);a.TrustSync.Announce();advance(45)
check(not b.Trust.RosterNames("The Tide Rises") and not roster(b,"first"),"expired replacement propagates replay barrier")
check(policy(a,"v2"),"new signed revocation source")
advance(120);a.TrustSync.Announce();advance(45)
check(b.Trust.Status().version==2 and not b.Trust.RosterNames("The Tide Rises"),"revocation distributed")
check(not roster(b,"first"),"previous policy cannot restore roster")
-- Recovery channel is only used for signed documents, including when
-- the shared chat channel is not available.
fleetEnabled=false;recoveryEnabled=true
local e=new("Recovery","The Tide Rises");bootstrap(e)
advance(120);a.TrustSync.Announce();advance(60)
check(e.Trust.Status().version==2,"signed policy recovers even when Company chat is disconnected")
-- Local-only Security Test Center exercises core BST; auxiliary tests run in CI.
if BT_CORE_SYNC_ONLY then GetTime=oldTime;return end
-- v2: real signed fixtures, actual private codec, simulated lossy wire.
peers,queue,wire={}, {}, {}
wall=F.now;clock=0;fleetEnabled=false;recoveryEnabled=false
do
  local source,receiver=new("PackedOfficer","The Tide Rises"),new("PackedMember","The Tide Rises")
  for _,p in ipairs({source,receiver}) do
    bootstrap(p)
    assert(loadfile("LibDeflate.lua"))("Blacktide",p)
    assert(loadfile("Compression.lua"))("Blacktide",p)
  end
  source.roster.PackedMember={rankIndex=7}
  check(policy(source,"v1"),"compact signed source installed")
  local raw=source.Trust.SyncDocuments()[1].raw
  local wireData=source.Compression.Pack(raw)
  check(wireData and #wireData<#raw*2 and source.Compression.Unpack(wireData,#raw)==raw,"compact codec saves wire bytes and preserves exact signed bytes")
  check(not source.Compression.Unpack(wireData,#raw-1),"wrong declared size rejected")
  local huge=source.PrivateDeflate:EncodeForPrint(source.PrivateDeflate:CompressDeflate(string.rep("a",25025)))
  check(not source.Compression.Unpack("D"..huge,25024),"inflation above hard cap rejected")
  local lost=false
  dropPacked=function(to,from,r,k,fields)
    if to==receiver and k=="BTD2" and fields[2]=="2" and not lost then lost=true;return true end
    return false
  end
  source.TrustSync.Announce();advance(30)
  check(lost and not receiver.Trust.Status().active,"missing compact fragment never authorizes")
  receiver.TrustSync.Pull();advance(40)
  check(receiver.Trust.Status().active,"selective retransmission completes signed policy")
  local retries=0
  for _,m in ipairs(wire) do if m.kind=="BTR2" and m.fields[3]~="-" then retries=retries+1 end end
  check(retries==1,"one selective repair request")
  dropPacked=nil
end
-- Raid journal synchronization uses the real parser and GM signatures.
peers,queue,wire={}, {}, {}
wall=1800000000;clock=0;fleetEnabled=true;recoveryEnabled=true
local RF=dofile("tests/raid_points_fixture.lua")
local source,receiver=new("Raid Source","Blacktide"),new("Raid Reader","The Tide Rises")
for _,p in ipairs({source,receiver}) do
  bootstrap(p)
  assert(loadfile("LibDeflate.lua"))("Blacktide",p)
  assert(loadfile("Compression.lua"))("Blacktide",p)
  p.Config.trust.rootKeys.gm=RF.n
  assert(loadfile("RaidPoints.lua"))("Blacktide",p)
  check(p.Trust.InstallPolicy(RF.policy.raw,RF.policy.sig,"gm"),"raid sync policy accepted")
end
check(source.RaidPoints.Import(RF.one.raw,RF.one.sig),"raid sync signed source")
source.TrustSync.Announce();advance(30)
check(not receiver.RaidPoints.View(),"default preview must not distribute raid data")
source.Config.experimental.raidSync=true;receiver.Config.experimental.raidSync=true
source.Lore={SyncDocument=function() error("points-only synchronization must never read Lore") end}
advance(90);source.TrustSync.Announce();advance(30)
check(receiver.RaidPoints.View() and receiver.RaidPoints.View().sequence==1,"raid sync signed journal crosses Company channel")
local packedRaid=false
for _,m in ipairs(wire) do if m.kind=="RPD2" then packedRaid=true end end
check(packedRaid,"raid journal uses compact protocol")
check(source.RaidPoints.Import(RF.two.raw,RF.two.sig),"raid sync append source")
advance(90);source.TrustSync.Announce();advance(45)
check(receiver.RaidPoints.View() and receiver.RaidPoints.View().sequence==2,"raid sync new signed revision")
local leaked=false
for _,m in ipairs(wire) do
  if m.route=="RECOVERY" and (m.kind=="RPA" or m.kind=="RPR" or m.kind=="RPD" or m.kind=="RPA2" or m.kind=="RPR2" or m.kind=="RPD2") then leaked=true end
end
check(not leaked,"raid sync never enters recovery route")
local doc=source.RaidPoints.SyncDocument()
local h=source.Security.SHA256(doc.raw)
local n=#wire
feed(receiver,"Raid Source","RECOVERY","RPA","D","-",doc.policy,doc.sequence,h,#doc.raw)
feed(receiver,"Raid Source","LOBBY","RPA","D","-",doc.policy,doc.sequence,h,#doc.raw)
feed(receiver,"Raid Source","WHISPER","RPA","D","-",doc.policy,doc.sequence,h,#doc.raw)
feed(receiver,"Raid Source","FLEET","RPA","D","-",doc.policy,doc.sequence,h,#doc.raw)
check(#wire==n,"raid sync wrong routes and identical snapshot offer ignored")
wall=1800001001;advance(90);source.TrustSync.Announce()
check(not source.RaidPoints.SyncDocument() and not receiver.RaidPoints.View(),"raid sync stops on policy expiry")
-- Editorial content uses the same bounded noncritical transport, with its
-- own signature and revision domain, never authenticated by a raid key.
peers,queue,wire={}, {}, {}
wall=1800000000;clock=0;fleetEnabled=true;recoveryEnabled=true
local LF=dofile("tests/lore_fixture.lua")
local loreSource,loreReader=new("Lore Source","Blacktide"),new("Lore Reader","The Tide Rises")
for _,p in ipairs({loreSource,loreReader}) do
  bootstrap(p);p.Config.trust.rootKeys.gm=LF.root
  assert(loadfile("LibDeflate.lua"))("Blacktide",p)
  assert(loadfile("Compression.lua"))("Blacktide",p)
  assert(loadfile("Lore.lua"))("Blacktide",p)
  check(p.Trust.InstallPolicy(LF.policy,LF.policySig,"gm"),"lore sync policy")
end
check(loreSource.Lore.Import(LF.first),"lore publisher has authentic edition")
loreSource.TrustSync.Announce();advance(60)
check(not loreReader.Lore.View(),"default preview must not distribute lore")
loreSource.Config.experimental.sync=true;loreReader.Config.experimental.sync=true
advance(90);loreSource.TrustSync.Announce();advance(60)
check(loreReader.Lore.View() and loreReader.Lore.View().revision==1,"lore crosses Company channel")
local packedLore=false
for _,m in ipairs(wire) do if m.kind=="RPD2" then packedLore=true end end
check(packedLore,"lore uses compact protocol")
check(loreSource.Lore.Import(LF.second),"lore updated edition")
advance(90);loreSource.TrustSync.Announce();advance(60)
check(loreReader.Lore.View() and loreReader.Lore.View().revision==2,"lore edition sync")
check(loreSource.Lore.Import(LF.revoke),"lore GM revocation")
advance(90);loreSource.TrustSync.Announce();advance(60)
check(not loreReader.Lore.View() and not loreReader.Lore.Import(LF.second),"lore revocation sync and replay barrier")
local leaked=false
for _,m in ipairs(wire) do if m.route=="RECOVERY" and (m.kind=="RPA" or m.kind=="RPR" or m.kind=="RPD" or m.kind=="RPA2" or m.kind=="RPR2" or m.kind=="RPD2") then leaked=true end end
check(not leaked,"lore never crosses recovery channel")
GetTime=oldTime

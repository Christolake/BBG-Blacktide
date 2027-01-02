local _, BT = ...
-- Run the actual application modules in an ephemeral fixture context.
-- Only the QA transport crosses clients. No live guild or bank APIs.
local M,N={},BT.DevNetwork
BT.DevMVP=M
local F=BT.DevTestFactories
local fixture=BT.DevTestFixtures.mvp_officers
local guilds={A="Blacktide",T="The Tide Rises"}
local names={A="Alice",T="Tia"}
local recruits={A="TestAlice",T="TestTia"}
local peerSide={A="T",T="A"}
local arity={GP=7,AP=1,LH=1,LS=5,LD=3,LS2=5,LD2=4,XR=5,XM=2,LK=5,LKR=1}
local ctx,gen
local serial=0
local function say(s) BT.Print("[MVP QA] "..s) end
local function allowed() return BT.DevAuthenticated() and N.IsPaired() end
local function safe(s) return s:gsub("[%%;|%c]",function(c) return string.format("%%%02X",c:byte()) end) end
local function decode(s) return (s:gsub("%%(%x%x)",function(h) return string.char(tonumber(h,16)) end)) end
local function send(kind,...)
  if not allowed() or arity[kind]~=select("#",...) then return false end
  local fields={"MVP",kind}
  for i=1,select("#",...) do fields[#fields+1]=safe(tostring((select(i,...)) or "")) end
  local wire=table.concat(fields,";")
  if #wire<=100 then return N.SendSimulation(wire) end
  if #wire>420 then say("Fixture packet too long.");return false end
  serial=serial+1
  local count=math.ceil(#wire/70)
  for i=1,count do
    if not N.SendSimulation(string.format("MVP;PART;%d;%d;%d;",serial,i,count)..wire:sub((i-1)*70+1,i*70)) then return false end
  end
  return true
end
local function noop() end
local function build(side)
  local guild,me,other=guilds[side],names[side],peerSide[side]
  local events,handlers={},{}
  local b={db={versions={[me]="1.3.0-beta5"}},roster={[me]={name=me,rank="GM",level=1,rankIndex=0,online=true,class="MAGE"},
    [recruits[side]]={name=recruits[side],rank="M",level=2,rankIndex=5,online=true,class="MAGE",offHours=1}},me=me}
  local x={b=b,events=events,handlers=handlers,chat={},bridge={},horn=0,memberBoard={}}
  local function record(list,line) list[#list+1]=line;if #list>30 then table.remove(list,1) end end
  local function alive() return allowed() and ctx==x and gen==N.Generation() end
  local env={GetTime=GetTime,Realm=function() return nil end,ChatFrame={AddMessage=function(_,line) record(x.chat,line) end},
    SendChatMessage=function(text,dist) if dist=="GUILD" then record(x.bridge,text);say("Mock guild relay: "..text) end end}
  b.Now=function() return 1800000000 end
  b.Trim=function(s) return (s or ""):match("^%s*(.-)%s*$") end
  b.Clip=function(s,n) return tostring(s or ""):sub(1,n) end
  b.Short=function(s) return tostring(s or ""):gsub("%-[^%-]*$","") end
  b.GuildName=function() return guild end
  b.InGuild=function() return true end
  b.SameGuild=function(a,c) return a==c end
  b.IsMe=function(n) return n==me end
  b.HasAddon=function(n) return n==me end
  b.IsOfficerName=function(n) return n==me end
  b.RealOfficerSelf=function() return true end
  b.IsOfficerSelf=b.RealOfficerSelf
  b.MyFullName=function() return me end
  b.WhisperTarget=function(n) return n end
  b.ClassHex=function() return "|cffffffff" end
  b.GuildEmblem=function() return nil end
  b.Print=function(s) say(tostring(s)) end
  b.Err=function() say("Fixture module error.") end
  b.L=setmetatable({bridge_ann="War Horn"},{__index=function(_,k) return k end})
  b.Lf=function(k,v) return k..(v and (": "..tostring(v)) or "") end
  b.UI={colors={},OnRefresh=noop}
  b.SafeName=function(s,n) return b.Clip(tostring(s or ""):gsub("[%c|]"," "),n) end
  b.RequestRoster=noop
  b.rosterCount=2
  -- Company chat pauses while the other guild's roster cannot be verified
  -- (Links.RelayAllowed). Start from a recent one, a minute older than the
  -- sync this QA runs later, as officers of both guilds would have passed it.
  b.rosterGuild=guild
  b.db.crewRoster={[guilds[other]]={t=b.Now()-60,got=b.Now()-60,n=2,members={
    [names[other]]={name=names[other],online=true,rankIndex=0,class="MAGE",level=1},
    [recruits[other]]={name=recruits[other],online=true,rankIndex=5,class="MAGE",level=2}}}}
  -- Tia is a confirmed alt of Alice (both said so): The Tide Rises may show
  -- Company chat only to characters with a Blacktide main.
  b.db.linkClaims={}
  for _,who in ipairs({names.A,names.T}) do
    b.db.linkClaims[who:lower()]={who=who,rev=b.Now()-60,t=b.Now()-60,main=names.A,
      guild=who==names.A and guilds.A or guilds.T,names={names.A,names.T}}
  end
  b.db.prof={};b.db.notes={};b.db.recipes={}
  b.Emblem={Process=function(t) return t end}
  b.Registry={OnChange=noop,IsMember=function(g) return g==guilds.A or g==guilds.T end}
  b.Fleet={Member=function(g,n) return (g==guilds[other] and (n==names[other] or n==recruits[other])) or false end,OfficerMet=noop,
    SisterMembers=function(g) local r=b.db.crewRoster and b.db.crewRoster[g];return r and r.members end}
  b.On=function(e,fn) if e=="CHAT_MSG_GUILD" then events[e]=fn end end
  b.After=function(delay,fn) BT.After(delay,function() if alive() then fn() end end) end
  local member,memberHandlers=nil,{}
  b.Comms={On=function(k,fn) handlers[k]=fn end,VersionAtLeast=function() return true end,
    Fleet=function(k,...) return send(k,...) end,Community=noop,
    Broadcast=function(k,...)
      if (k=="TD" or k=="XB" or k=="VE" or k=="VD" or k=="VR" or k=="VU" or k=="P" or k=="N") and member then
        if k=="TD" then record(x.memberBoard,{...}) end
        local args={}
        for i=1,select("#",...) do args[i]=tostring((select(i,...))) end
        if memberHandlers[k] then memberHandlers[k](me,"GUILD","fixture",unpack(args)) end
      end -- synthetic local guild delivery boundary
    end,
    PacedTo=function() return 0 end,
    Paced=function(to,_,k,...) if to==names[other] then return send(k,...) end end}
  local function load(k) F[k]("BlacktideDev",b,env) end
  load("Config")
  -- Use the real isolated presentation registry for banner colour resolution.
  -- Exercise both shipped skins without reading the live client settings.
  load("Skins"); b.db.skin=side=="A" and "blacktide" or "horde"; b.Skins.Activate(b.db)
  b.Config.trust.enabled=false
  b.Config.authority.keys={{name="Fixture",role="gm",n=fixture.n}}
  b.Config.fleetChatBridge=true
  b.GuildCfgByName=function(g) for _,c in pairs(b.Config.guilds) do if c.displayName==g then return c end end end
  b.MyGuildCfg=function() return b.GuildCfgByName(guild) end
  b.CompanyOf=function(g) local c=b.GuildCfgByName(g);return c and c.company end
  b.HasSisterGuild=function() return true end
  b.IsSisterGuild=function(g) return g~=guild and b.CompanyOf(g)=="blacktide" end
  load("Security");load("Officers")
  local d=fixture.doc
  local signed=d.text.."|"..d.sig
  local parts={}
  for i=1,#signed,170 do parts[#parts+1]=signed:sub(i,i+169) end
  for i,p in ipairs(parts) do handlers.OD(me,"GUILD","fixture",tostring(i),tostring(#parts),tostring(d.version),p) end
  assert(b.Officers.IsOfficer(guilds[other],names[other]),"signed fixture not installed")
  load("Network");load("Alerts");load("Bank");load("Ledger");load("Links");load("Crew");load("Voyages");load("Professions")
  -- A separate non-officer receives only public donor totals through the
  -- actual TD handler; it never receives the private ledger packets.
  member={}
  for k,v in pairs(b) do member[k]=v end
  member.db={prof={},notes={},recipes={}};member.me=recruits[side]
  member.MyFullName=function() return recruits[side] end
  member.IsMe=function(n) return n==recruits[side] end
  member.IsOfficerSelf=function() return false end
  member.RealOfficerSelf=member.IsOfficerSelf
  member.On=noop;member.After=noop
  member.Comms={On=function(k,fn) memberHandlers[k]=fn end,
    Broadcast=function(k,...) if handlers[k] then
      local args={};for i=1,select("#",...) do args[i]=tostring((select(i,...))) end
      handlers[k](member.me,"GUILD","fixture",unpack(args))
    end end,
    Whisper=function(to,k,...) if to==me and handlers[k] then
      local args={};for i=1,select("#",...) do args[i]=tostring((select(i,...))) end
      handlers[k](member.me,"WHISPER","fixture",unpack(args))
    end end}
  b.Comms.Whisper=function(to,k,...) if to==member.me and memberHandlers[k] then
    local args={};for i=1,select("#",...) do args[i]=tostring((select(i,...))) end
    memberHandlers[k](me,"WHISPER","fixture",unpack(args))
  end end
  for _,k in ipairs({"Security","Bank","Ledger","Links","Crew","Voyages","Professions"}) do F[k]("BlacktideDev",member,env) end
  x.member=member; x.memberHandlers=memberHandlers
  x.side=side; x.alive=alive
  b.db.account={chars={Alice={name="Alice",guild=guilds.A,rankIndex=0,level=1},Tia={name="Tia",guild=guilds.T,rankIndex=0,level=1}},main="Alice"}
  b.Alerts.Push=function(a)
    x.horn=x.horn+1
    if BT.Alerts and BT.Alerts.Push then BT.Alerts.Push({title="MVP QA | WAR HORN",text=a.text,test=true}) end
  end
  -- One fixed deposit per side; all merge logic and wire codecs are real.
  local gold=side=="A" and 100000 or 200000
  b.Bank.Merge(guild,"money",{{t=b.Now()-3600,age=3600,k="deposit",who=me,amt=gold,sig="deposit|"..me.."|"..gold}})
  return x
end
local function ensure()
  if not allowed() then return nil end
  if not ctx or gen~=N.Generation() then
    gen=N.Generation()
    local ok,x=pcall(build,BT.DevTestSide())
    if not ok then say("Unable to initialize application fixtures.");return nil end
    ctx=x
  end
  return ctx
end
function M.Clear() ctx=nil;gen=nil end
function M.Receive(side,payload)
  if not allowed() or side~=peerSide[BT.DevTestSide()] then return end
  local id,part,total,chunk=payload:match("^MVP;PART;(%d+);(%d+);(%d+);(.*)$")
  if id then
    part,total=tonumber(part),tonumber(total)
    if total<2 or total>6 or part<1 or part>total or #chunk>70 or #id>9 then return end
    local x=ensure();if not x then return end
    local p=x.fragment
    if part==1 then p={id=id,total=total,parts={}};x.fragment=p end
    if not p or p.id~=id or p.total~=total or part~=#p.parts+1 then return end
    p.parts[part]=chunk
    if part==total then
      x.fragment=nil
      local all=table.concat(p.parts)
      local kind=all:match("^MVP;([A-Z0-9]+);");if arity[kind] then M.Receive(side,all) end
    end
    return
  end
  if payload=="MVP;RUN" and side=="A" then
    M.RunBatch();return
  end
  local result=payload:match("^MVP;RESULT;([PF]+)$")
  if result and #result==10 then
    local x=ensure();if x and x.batch then x.batch.peer=result;if x.batch.done then M.Report() else say("Peer batch result received.") end end
    return
  end
  local kind,rest=payload:match("^MVP;([A-Z0-9]+)(.*)$")
  if not kind or arity[kind]==nil then return end
  local args={}
  if rest~="" then
    if rest:sub(1,1)~=";" then return end
    for value in (rest:sub(2)..";"):gmatch("(.-);") do args[#args+1]=decode(value) end
  end
  if #args~=arity[kind] then return end
  local x=ensure();if not x then return end
  local b=x.b
  local fn=x.handlers[kind];if not fn then return end
  b.Comms.fromGuild,b.Comms.fromOwn,b.Comms.fromChannel,b.Comms.fromVerified=guilds[side],false,"fleet",true
  local dist=(kind=="LS" or kind=="LD" or kind=="LS2" or kind=="LD2" or kind=="XR" or kind=="XM" or kind=="LKR") and "WHISPER" or "CHANNEL"
  local ok=pcall(fn,names[side],dist,"fixture",unpack(args))
  b.Comms.fromGuild,b.Comms.fromOwn,b.Comms.fromChannel,b.Comms.fromVerified=nil,nil,nil,nil
  if not ok then say("Application handler failed: "..kind);x.failed=true;return end
  say("Processed "..kind.." via application module.")
end
function M.Snapshot()
  local x=ctx;if not x then return end
  local b=x.b;local a,t=b.Bank.Data(guilds.A),b.Bank.Data(guilds.T)
  local rows=x.member.Bank.BoardRows(0)
  local gold=0
  for _,r in ipairs(rows) do gold=gold+r.gold end
  return {memberDonors=#rows,memberGold=gold,memberPrivate=next(x.member.db.bankLog or {})~=nil,
    chat=#x.chat,bridge=#x.bridge,horn=x.horn,blacktide=a and #a.money or 0,ttr=t and #t.money or 0,
    donors=b.Bank.Leaderboard(0,b.Bank.CompanyBanks()),board=#x.memberBoard,failed=x.failed}
end
function M.Command(cmd)
  local x=ensure();if not x then say("Authenticate and pair both clients first.");return end
  local b=x.b
  cmd=(cmd or ""):lower():match("^%s*(.-)%s*$")
  if cmd=="all" then
    if BT.DevTestSide()~="A" then say("Start the batch from Artissanus only.");return end
    if x.batch and not x.batch.done then say("Batch already running.");return end
    if N.SendSimulation("MVP;RUN") then M.RunBatch() else say("Could not start peer batch.") end
  elseif cmd=="report" then M.Report()
  elseif cmd=="roster" then b.Officers.SaidHello();b.Crew.OfficerMet(names[peerSide[x.side]])
  elseif cmd=="links" then b.Links.Announce()
  elseif cmd=="chat" or cmd=="relay" then
    x.events.CHAT_MSG_GUILD(nil,cmd=="chat" and "QA Hello Company" or "QA member without addon",cmd=="chat" and b.me or recruits[BT.DevTestSide()])
  elseif cmd=="horn" then b.Alerts.SendAnnouncement("QA Training muster",false)
  elseif cmd=="ledger" then b.Ledger.Hello();say("Ledger hello sent; wait 10 seconds.")
  elseif cmd=="donors" then
    b.Ledger.PublishBoard()
    local rows=b.Bank.Leaderboard(0,b.Bank.CompanyBanks())
    for _,r in ipairs(rows) do say(r.name..": "..(r.gold/10000).."g") end
    local s=M.Snapshot()
    say(string.format("Member board: %d donors | %gg | private ledger: %s",s.memberDonors,s.memberGold/10000,s.memberPrivate and "ERROR" or "none"))
  elseif cmd=="status" or cmd=="" then
    local s=M.Snapshot()
    say(string.format("Chat received %d | mock relays %d | horns %d | Blacktide entries %d | TTR entries %d | %s",s.chat,s.bridge,s.horn,s.blacktide,s.ttr,s.failed and "ERROR" or "OK"))
    for _,l in ipairs(x.chat) do say(l) end
    say("/btdev mvp all | report | chat | relay | horn | ledger | donors | roster | links | status")
  else say("Unknown MVP test. Use /btdev mvp status.") end
end

-- Local guild application protocols deliberately remain guild-local. These
-- checks use the real sender and receiver in separate fixture databases.
local function musters(x)
  local v,w=x.b.Voyages,x.member.Voyages
  local t=x.b.Now()+3600
  -- These guild-local protocols must never receive another guild's event.
  x.memberHandlers.VE(names[peerSide[x.side]],"CHANNEL","fixture","outside",tostring(x.b.Now()),tostring(t),"3","bt","Outside","")
  assert(not w.Get("outside"))
  assert(v.Save("qa1",t,3,"Training","QA"))
  assert(w.Get("qa1") and w.Get("qa1").title=="Training")
  assert(not w.Save("unauthorized",t,3,"No",""))
  assert(v.Save("qa1",t,3,"Training updated","QA"))
  assert(w.Get("qa1").title=="Training updated")
  w.Respond("qa1",1);assert(v.Get("qa1").rsvp[x.member.me]==1)
  w.Respond("qa1",2);assert(v.Get("qa1").rsvp[x.member.me]==2)
  w.Respond("qa1",0);assert(not v.Get("qa1").rsvp[x.member.me])
  assert(w.SaveUnchecked("gqa",t,3,"Proposed","QA"))
  assert(v.Get("gqa") and v.Get("gqa").unchecked)
  assert(v.Save("gqa",t,3,"Approved","QA","gow"))
  assert(w.Get("gqa") and not w.Get("gqa").unchecked)
  local old=w.Get("qa1").rev
  assert(v.Delete("qa1") and not w.Get("qa1"))
  x.memberHandlers.VE(x.b.me,"GUILD","fixture","qa1",tostring(old),tostring(t),"3","bt","Old","")
  assert(not w.Get("qa1"))
  return true
end
local function workshop(x)
  local b,m=x.b,x.member
  b.db.prof[b.me]={[171]={rank=85,max=150,name="Alchemy",ids={101,102}}}
  b.db.notes[b.me]="QA artisan"
  b.db.recipes[101]={out=201,r="301:2,302:1"}
  b.Professions.RequestSync()
  local ix=m.Professions.BuildIndex()
  assert(ix[171] and ix[171].recipes[101] and ix[171].recipes[102])
  assert(m.db.prof[b.me][171].rank==85 and m.db.notes[b.me]=="QA artisan")
  x.memberHandlers.P(b.me,"GUILD","fixture","186","50","150","Mining","1","123")
  assert(not m.Professions.BuildIndex()[186])
  x.memberHandlers.P(names[peerSide[x.side]],"CHANNEL","fixture","164","85","150","Outside","1","555")
  assert(not m.Professions.BuildIndex()[164])
  x.memberHandlers.Y(b.me,"WHISPER","fixture","101","201","301:2")
  assert(not m.db.recipes[101]) -- unsolicited material data not kept
  m.Professions.requested[101]=true
  m.Comms.Whisper(b.me,"X",101)
  assert(m.db.recipes[101] and m.db.recipes[101].r=="301:2,302:1")
  return true
end
local labels={"Chat / dedup","Relay","War Horn","Ledger","Donors / privacy","Roster","Main / alt","Musters (local guild)","Workshop (local guild)","BST fixture suite"}
function M.Report()
  local x=ctx; if not x or not x.batch then say("No batch result. Start /btdev mvp all from Artissanus.");return end
  local r=x.batch
  for i,label in ipairs(labels) do
    local own=r.results[i];local peer=r.peer and r.peer:sub(i,i)
    say(label..": "..(own==nil and "PENDING" or own and "PASS" or "FAIL").." | peer: "..(not peer and "PENDING" or peer=="P" and "PASS" or "FAIL"))
  end
  local n=0;for i=1,#labels do if r.results[i] then n=n+1 end end
  local peerCount=r.peer and select(2,r.peer:gsub("P",""))
  say(string.format("Local: %d/%d passed | peer: %s",n,#labels,peerCount and (peerCount.."/"..#labels.." passed") or "pending"))
  if r.done and r.peer then say((n==#labels and peerCount==#labels) and "BATCH COMPLETE: ALL PASS" or "BATCH COMPLETE: CHECK FAILED GROUPS") end
end
function M.RunBatch()
  if not allowed() then return end
  if ctx and ctx.batch and not ctx.batch.done then return end
  M.Clear()
  local x=ensure();if not x then return end
  local b=x.b
  x.batch={results={}}
  local r=x.batch.results
  local function test(i,fn)
    local ok,value=pcall(fn);r[i]=ok and value==true
  end
  local function later(delay,fn)
    BT.After(delay,function() if x.alive() then
      local ok=pcall(fn);if not ok then x.failed=true;say("Batch step could not complete.") end
    end end)
  end
  say("Batch started: keep both clients online until BATCH COMPLETE (about 45 seconds).")
  later(2,function() M.Command("chat");M.Command("chat") end)
  later(6,function()
    test(1,function()
      local n=0;for _,l in ipairs(x.chat) do if l:find("QA Hello Company",1,true) then n=n+1 end end
      return n==1
    end)
  end)
  later(8,function() M.Command("relay") end)
  later(11,function() test(2,function() return #x.chat==2 and #x.bridge>=1 end);M.Command("horn") end)
  later(15,function() b.Officers.SaidHello() end)
  later(17,function()
    test(3,function() return x.horn==2 end)
    M.Command("links");M.Command("roster")
  end)
  later(23,function() M.Command("ledger") end)
  later(34,function()
    test(8,function() return musters(x) end)
    test(9,function() return workshop(x) end)
  end)
  local function finish()
    if not x.batch.appDone or not x.batch.bstDone or x.batch.done then return end
    local flags={};for i=1,#labels do flags[i]=r[i] and "P" or "F" end
    x.batch.done=true
    N.SendSimulation("MVP;RESULT;"..table.concat(flags))
    M.Report()
  end
  later(38,function()
    local engine=BT.DevTestEngine
    engine.RunAsync(engine.Groups,BT.After,x.alive,function(group,rows)
      local _,p,f=engine.Report(rows)
      say(string.format("BST %s: %d passed / %d failed",group,p,f))
    end,function(all)
      local _,p,f=engine.Report(all)
      r[10]=p==81 and f==0
      x.batch.bstDone=true
      finish()
    end)
  end)
  later(45,function()
    M.Command("donors")
    local s=M.Snapshot()
    test(4,function() return not x.failed and s.blacktide==1 and s.ttr==1 end)
    test(5,function() return s.memberDonors==2 and s.memberGold==300000 and not s.memberPrivate end)
    test(6,function()
      local g=guilds[peerSide[x.side]]
      local remote=b.db.crewRoster and b.db.crewRoster[g]
      local pub=x.member.db.crewRoster and x.member.db.crewRoster[g]
      return remote and pub and remote.n==2 and pub.n==2 and remote.members[names[peerSide[x.side]]].online==true
    end)
    test(7,function()
      local p=b.Links.Player("Tia")
      return p and p.main=="Alice" and #p.members==2 and p.direct and #b.Crew.Players()==3
    end)
    x.batch.appDone=true
    finish()
  end)
end

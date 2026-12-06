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
local arity={GP=7,AP=1,LH=0,LS=5,LD=3}
local ctx,gen
local function say(s) BT.Print("[MVP QA] "..s) end
local function allowed() return BT.DevAuthenticated() and N.IsPaired() end
local function safe(s) return s:gsub("[%%;|%c]",function(c) return string.format("%%%02X",c:byte()) end) end
local function decode(s) return (s:gsub("%%(%x%x)",function(h) return string.char(tonumber(h,16)) end)) end
local function send(kind,...)
  if not allowed() or arity[kind]~=select("#",...) then return false end
  local fields={"MVP",kind}
  for i=1,select("#",...) do fields[#fields+1]=safe(tostring((select(i,...)) or "")) end
  local wire=table.concat(fields,";")
  if #wire>100 then say("Fixture packet too long.");return false end
  return N.SendSimulation(wire)
end
local function noop() end
local function build(side)
  local guild,me,other=guilds[side],names[side],peerSide[side]
  local events,handlers={},{}
  local b={db={versions={[me]="1.3.0-beta5"}},roster={[me]={rankIndex=0,online=true,class="MAGE"},
    [recruits[side]]={rankIndex=5,online=true,class="MAGE"}},me=me}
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
  b.UI={colors={}}
  b.Emblem={Process=function(t) return t end}
  b.Registry={OnChange=noop,IsMember=function(g) return g==guilds.A or g==guilds.T end}
  b.Fleet={Member=function(g,n) return (g==guilds[other] and (n==names[other] or n==recruits[other])) or false end,OfficerMet=noop}
  b.On=function(e,fn) if e=="CHAT_MSG_GUILD" then events[e]=fn end end
  b.After=function(delay,fn) BT.After(delay,function() if alive() then fn() end end) end
  local member,memberHandlers=nil,{}
  b.Comms={On=function(k,fn) handlers[k]=fn end,VersionAtLeast=function() return true end,
    Fleet=function(k,...) return send(k,...) end,Community=noop,
    Broadcast=function(k,...)
      if k=="TD" and member then
        record(x.memberBoard,{...})
        local args={}
        for i=1,select("#",...) do args[i]=tostring((select(i,...))) end
        memberHandlers.TD(me,"GUILD","fixture",unpack(args))
      end -- synthetic local guild delivery boundary
    end,
    PacedTo=function() return 0 end,
    Paced=function(to,_,k,...) if to==names[other] then return send(k,...) end end}
  local function load(k) F[k]("BlacktideDev",b,env) end
  load("Config")
  b.Config.trust.enabled=false
  b.Config.authority.keys={{name="Fixture",n=fixture.n}}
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
  load("Network");load("Alerts");load("Bank");load("Ledger")
  -- A separate non-officer receives only public donor totals through the
  -- actual TD handler; it never receives the private ledger packets.
  member={}
  for k,v in pairs(b) do member[k]=v end
  member.db={};member.me=recruits[side]
  member.MyFullName=function() return recruits[side] end
  member.IsMe=function(n) return n==recruits[side] end
  member.IsOfficerSelf=function() return false end
  member.RealOfficerSelf=member.IsOfficerSelf
  member.On=noop;member.After=noop
  member.Comms={On=function(k,fn) memberHandlers[k]=fn end,Broadcast=noop}
  for _,k in ipairs({"Security","Bank","Ledger"}) do F[k]("BlacktideDev",member,env) end
  x.member=member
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
  local kind,rest=payload:match("^MVP;([A-Z]+)(.*)$")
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
  local dist=(kind=="LS" or kind=="LD") and "WHISPER" or "CHANNEL"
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
  if cmd=="chat" or cmd=="relay" then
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
    say("/btdev mvp chat | relay | horn | ledger | donors | status")
  else say("Unknown MVP test. Use /btdev mvp status.") end
end

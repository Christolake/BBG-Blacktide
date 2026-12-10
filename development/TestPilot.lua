local _,BT=...
-- Opt-in native custom-channel pilot. Fixed fictional traffic, independent
-- prefix, build-specific credentials, in-memory state, explicit participant list.
local P={}
BT.DevPilot=P
local PREFIX="BTDEVPILOT1"
local secret,group,run,generation
generation=0
local serial=0
local function say(s) BT.Print("[PILOT QA] "..s) end
local function allowed() return secret~=nil and BT.DevAuthenticated() end
local function clean(s)
  if type(s)~="string" or #s<1 or #s>80 or s:find("[%c|,]") then return nil end
  if not s:match("^%S+$") and not s:match("^%S+ %S+$") then return nil end
  return s:lower()
end
local function me()
  local name=BT.me
  if BT.UnitFullName then
    local n=BT.UnitFullName("player")
    if type(n)=="string" and (not name or #n>#name) then name=n end
  end
  return clean(name)
end
local function hex(s) return (s:gsub("..",function(x) return string.char(tonumber(x,16)) end)) end
local function mac(s)
  local k=secret
  local i,o={},{}
  for n=1,64 do i[n]=string.char(bit.bxor(k:byte(n),54));o[n]=string.char(bit.bxor(k:byte(n),92)) end
  return BT.Security.SHA256(table.concat(o)..hex(BT.Security.SHA256(table.concat(i)..s)))
end
local function id()
  if not group or not GetChannelName then return nil end
  local ok,n=pcall(GetChannelName,group.name)
  if ok and type(n)=="number" and n>0 then return n end
end
local function leave()
  if group and LeaveChannelByName then pcall(LeaveChannelByName,group.name) end
end
local function clear()
  generation=generation+1
  leave();group=nil;run=nil
end
function P.Stop() clear();secret=nil end
function P.Start(token)
  P.Stop()
  if BT.DevAuthenticated() and type(token)=="string" and #token==64 and token:match("^[0-9a-f]+$") then
    secret=BT.Security.SHA256("BlacktideDev pilot v1:"..token)
  end
end
local function join()
  if not allowed() or not group or not JoinTemporaryChannel then return false end
  if id() then return true end
  local ok,res=pcall(JoinTemporaryChannel,group.name,group.password)
  return ok and res~=false
end
local function register()
  local f=C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
  if not f then return false end
  local ok,res=pcall(f,PREFIX);return ok and res~=false
end
local function later(delay,fn)
  local g=generation
  BT.After(delay,function()
    if allowed() and group and g==generation then fn() end
  end)
end
local valid={START=true,CHAT=true,HORN=true,DEPOSIT=true,REVOKE=true,RECOVER=true,TRY=true,BLOCK=true,RESUME=true,PING=true,RESULT=true}
local function app()
  local F=BT.DevTestFactories
  local noop=function() end
  local handlers={}
  local b={db={},L={alert_t_officer="QA War Horn"},UI={colors={}},Comms={On=function(k,fn) handlers[k]=fn end},On=noop,After=noop,
    Registry={OnChange=noop},Now=function() return 1800000000 end,GuildName=function() return "Pilot" end,
    SameGuild=function(a,c) return a==c end,IsSisterGuild=function()return false end,
    Clip=function(s,n) return s:sub(1,n) end}
  local env={GetTime=GetTime,Realm=function()return nil end}
  F.Config("BlacktideDev",b,env)
  F.Security("BlacktideDev",b,env)
  F.Network("BlacktideDev",b,env)
  F.Bank("BlacktideDev",b,env)
  F.Alerts("BlacktideDev",b,env)
  b.IsOfficerName=function(name)
    for i=1,#group.names do if name=="QAOfficer"..i then return true end end
    return false
  end
  return b,handlers
end
local function count(t) local n=0;for _ in pairs(t) do n=n+1 end;return n end
local function report()
  if not run then say("No batch yet.");return end
  local r=run
  if not r.result then say("Batch running; wait for completion.");return end
  local labels={"Native channel","Chat dedup","Concurrent horns","Ledger merge","Officer authority","Revocation","Recovery","Rejoin"}
  for i,label in ipairs(labels) do say(label..": "..(r.result:sub(i,i)=="P" and "PASS" or "FAIL")) end
  local n=select(2,r.result:gsub("P",""))
  say(string.format("Local: %d/8 | peer reports: %d/%d",n,count(r.results)-1,#group.names-1))
  local all=n==8 and count(r.results)==#group.names
  for _,name in ipairs(group.names) do
    if name~=group.me then
      local flags=r.results[name]
      say("Peer "..group.slots[name]..": "..(flags and (select(2,flags:gsub("P","")).."/8") or "PENDING"))
      if flags~="PPPPPPPP" then all=false end
    end
  end
  if count(r.results)==#group.names then say(all and "PILOT COMPLETE: ALL PASS" or "PILOT COMPLETE: CHECK FAILED GROUPS") end
end
local receive
local function send(kind,value)
  if not allowed() or not group or not run or not id() then return false end
  serial=serial+1
  local body=table.concat({run.id,tostring(serial),kind,value or "-"},"|")
  local wire=body.."|"..mac(group.name.."|"..group.me.."|"..body)
  local f=C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
  if not f or #wire>255 then return false end
  -- Self-reception varies by game client. Apply once, then ignore its echo.
  receive(group.me,body)
  local ok,res=pcall(f,PREFIX,wire,"CHANNEL",id())
  if not ok or res==false then run.error=true;return false end
  return true
end
local function start(runId,host)
  if run and not run.result then return false end
  if group.seen[runId] or count(group.seen)>=24 then return false end
  group.seen[runId]=true
  local ok,b,handlers=pcall(app)
  if not ok then say("Pilot application fixtures unavailable.");return false end
  -- Signed public credentials are loaded only into a fresh private context.
  local trust=BT.DevTestEngine.NewPilotTrust()
  if not trust then say("Pilot trust fixture unavailable.");return false end
  local r={id=runId,host=host,b=b,trust=trust,seq={},chat={},horn={},deposit={},
    denied={},blocked={},resumed={},ping={},results={},joined=id()~=nil,handlers=handlers}
  b.Alerts.Push=function(alert)
    if not alert.verified then return end
    r.hornShown=(r.hornShown or 0)+1
    if BT.Alerts and BT.Alerts.Push then BT.Alerts.Push({title="PILOT QA | WAR HORN",text=alert.text,test=true}) end
  end
  run=r
  local function step(delay,fn)
    later(delay,function() if run==r and not r.result then
      local ok=pcall(fn);if not ok then r.error=true;say("Pilot step could not complete.") end
    end end)
  end
  say("Pilot started; keep all clients online for approximately 85 seconds.")
  step(4,function() send("CHAT");send("CHAT") end)
  step(10,function() send("HORN");send("HORN") end)
  step(16,function() send("DEPOSIT");send("DEPOSIT") end)
  step(23,function() if group.me~=host then send("TRY") end end)
  step(29,function() if group.me==host then send("REVOKE") end end)
  step(35,function() if group.me~=host then send("BLOCK") end end)
  step(42,function() if group.me==host then send("RECOVER") end end)
  step(49,function() send("RESUME") end)
  -- Only the non-host clients rejoin, in separate windows. The host remains
  -- connected and retains the test channel. No production channel is touched.
  if group.me~=host then
    local ownSlot=group.slots[group.me]
    local offset=(ownSlot-(group.slots[host]<ownSlot and 1 or 0)-1)*6
    step(52+offset,function() leave() end)
    step(57+offset,function() r.left=id()==nil;r.rejoinRequested=r.left and join() end)
  end
  step(72,function() send("PING") end)
  step(79,function()
    local n=#group.names
    local bank=r.b.Bank.Data("Pilot")
    local rows=bank and bank.money or {}
    local tot=0;for _,v in ipairs(rows) do tot=tot+v.amt end
    local flags={
      r.joined and id()~=nil and count(r.chat)==n and not r.error,
      count(r.chat)==n and r.chatAccepted==n and r.chatRejected==n,
      count(r.horn)==n and r.hornShown==n,
      count(r.deposit)==n and #rows==n*2 and tot==n*200000,
      count(r.denied)==n-1 and r.authorityUnchanged==true,
      r.revoked==true and count(r.blocked)==n-1,
      r.recovered==true and count(r.resumed)==n,
      count(r.ping)==n and (group.me==host or (r.left and r.rejoinRequested and id()~=nil))
    }
    local out={}
    for i=1,8 do out[i]=flags[i] and "P" or "F" end
    r.result=table.concat(out)
    r.results[group.me]=r.result
    send("RESULT",r.result)
    report()
  end)
  return true
end
receive=function(sender,body)
  if not allowed() or not group or not group.slots[sender] then return end
  local rid,seq,kind,value=body:match("^([0-9a-f]+)|(%d+)|([A-Z]+)|([^|]+)$")
  seq=tonumber(seq)
  if not rid or #rid~=24 or not seq or seq<1 or seq>1000000 or not valid[kind] then return end
  if kind=="RESULT" then
    if #value~=8 or not value:match("^[PF]+$") then return end
  elseif value~="-" then return end
  if kind=="START" then
    if run and run.id==rid then return end
    if not start(rid,sender) then return end
    run.seq[sender]=seq;return
  end
  local r=run
  if not r or r.id~=rid or seq<=(r.seq[sender] or 0) then return end
  r.seq[sender]=seq
  if kind=="RESULT" then
    if not r.results[sender] then r.results[sender]=value;if r.result then report() end end
    return
  end
  if r.result then return end
  local alias="QAOfficer"..group.slots[sender]
  if kind=="CHAT" then
    r.chat[sender]=true
    if r.b.Network.FirstTimeLine("Pilot",alias,"Fixed message") then r.chatAccepted=(r.chatAccepted or 0)+1
    else r.chatRejected=(r.chatRejected or 0)+1 end
  elseif kind=="HORN" then
    if not r.horn[sender] then
      r.horn[sender]=true
      -- Native transport terminates at the private synthetic guild boundary.
      r.handlers.A(alias,"GUILD","fixture",alias.." - training")
    end
  elseif kind=="DEPOSIT" then
    r.deposit[sender]=true
    r.b.Bank.MergeCount("Pilot","money",{t=r.b.Now()-3600,age=3600,k="deposit",who=alias,amt=100000,sig="fixture:"..alias},2)
  elseif kind=="TRY" and sender~=r.host then
    if r.trust.DenyOfficer() then r.denied[sender]=true;r.authorityUnchanged=true end
  elseif kind=="REVOKE" and sender==r.host and not r.revoked then
    r.revoked=r.trust.Revoke()
  elseif kind=="BLOCK" and sender~=r.host and r.revoked and not r.trust.Admitted() then
    r.blocked[sender]=true
  elseif kind=="RECOVER" and sender==r.host and r.revoked and not r.recovered then
    r.recovered=r.trust.Recover()
  elseif kind=="RESUME" and r.recovered and r.trust.Admitted() then
    r.resumed[sender]=true
  elseif kind=="PING" then r.ping[sender]=true end
end
BT.On("CHAT_MSG_ADDON",function(_,prefix,msg,dist,sender,target,zone,localID,chName)
  if prefix~=PREFIX or dist~="CHANNEL" or not allowed() or not group or not id() then return end
  if issecretvalue and (issecretvalue(msg) or issecretvalue(sender) or issecretvalue(target) or issecretvalue(localID) or issecretvalue(chName)) then return end
  local who=clean(sender)
  if not who or who==group.me or not group.slots[who] or type(msg)~="string" or #msg>255 then return end
  local function channel(v)
    return tonumber(v)==id() or (type(v)=="string" and v:gsub("^%d+%.%s*",""):lower()==group.name:lower())
  end
  if not (channel(localID) or channel(chName) or channel(target)) then return end
  local now=GetTime()
  local budget=group.budget[who]
  if not budget or now-budget.t>=5 then budget={t=now,n=0};group.budget[who]=budget end
  if budget.n>=12 then return end
  budget.n=budget.n+1
  local body,tag=msg:match("^(.*)|([0-9a-f]+)$")
  if not body or #tag~=64 or mac(group.name.."|"..who.."|"..body)~=tag then return end
  receive(who,body)
end)
function P.Command(input)
  if not allowed() then say("Authenticate with /btdev dev first.");return end
  local cmd,arg=(input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd=cmd:lower()
  if cmd=="join" then
    if run and not run.result then say("Stop the current run first.");return end
    local own=me();if not own then say("Wait for your full game name.");return end
    local names,slots={own}, {[own]=true}
    for text in (arg..","):gmatch("(.-),") do
      local n=clean(text:match("^%s*(.-)%s*$"))
      if not n or slots[n] then say("Enter 1 or 2 other exact game names, separated by commas.");return end
      names[#names+1]=n;slots[n]=true
    end
    if #names<2 or #names>3 then say("Enter 1 or 2 other exact game names, separated by commas.");return end
    table.sort(names)
    for i,n in ipairs(names) do slots[n]=i end
    clear()
    local label=table.concat(names,",")
    group={name="BTQAPilot"..mac("channel|"..label):sub(1,12),
      password=mac("password|"..label):sub(1,18),names=names,slots=slots,me=own,seen={},budget={}}
    if not register() or not join() then say("Native channel unavailable.");clear();return end
    say("Joining temporary pilot channel. Wait a few seconds, then /btdev pilot status.")
  elseif cmd=="all" then
    if not group or not id() then say("Join the same pilot group on every client first.");return end
    if run and not run.result then say("Batch already running.");return end
    local rid=mac("run|"..group.me.."|"..GetTime().."|"..math.random().."|"..serial):sub(1,24)
    if start(rid,group.me) and not send("START") then say("Native START could not be sent. Stop and retry.") end
  elseif cmd=="status" or cmd=="" then
    say(group and ("Participants "..#group.names.." | native channel: "..(id() and "JOINED" or "NOT JOINED")) or "Not configured.")
    if run then report() end
    say("/btdev pilot join <other names> | all | report | stop")
  elseif cmd=="report" then report()
  elseif cmd=="stop" then clear();say("Pilot channel left; test data cleared.")
  else say("Use /btdev pilot status.") end
end
BT.On("PLAYER_GUILD_UPDATE",function() if not allowed() then P.Stop() end end)
BT.On("GUILD_ROSTER_UPDATE",function() if not allowed() then P.Stop() end end)
BT.On("PLAYER_LOGOUT",P.Stop)

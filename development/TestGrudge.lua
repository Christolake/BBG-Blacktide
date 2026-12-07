local _, BT = ...
-- Development only. The actual Blacktide parser and bounty index are loaded
-- into private contexts; the only send API in them captures synthetic packets.
local Q = {}
BT.DevGrudgeQA = Q
local PREFIX, NOW = "Grudgekeeper", 1800000000
local function noop() end
local function authorized() return BT.DevAuthenticated and BT.DevAuthenticated() end
local function localGuild() return authorized() and BT.DevTestSide and BT.DevTestSide()=="A" end
local function context(clock, me, roster)
  local sent, flags = {}, {loaded=false,world=true}
  local b={db={grudgeLink=true,bounties={}},roster=roster or {["QA Poster"]={},["QA Hunter"]={},["QA Backer"]={}},
    me=me or "QA Self",Now=clock,On=noop,After=noop,Print=noop,Err=function() error("fixture error") end,
    L=setmetatable({},{__index=function(_,k) return k end}),Lf=function(k) return k end,
    Trim=function(s) return tostring(s or ""):match("^%s*(.-)%s*$") end,
    Clip=function(s,n) return tostring(s or ""):sub(1,n) end,
    Short=function(s) return tostring(s or ""):gsub("%-[^%s%-]*$","") end,
    InGuild=function() return true end,
    Comms={On=noop,Broadcast=noop},Rivals={InWorld=function() return flags.world end}}
  b.IsMe=function(n) return n==b.me end
  local env={GetTime=clock,Realm=function() return nil end,IsGrudgeLoaded=function() return flags.loaded end,
    SendAddonMessage=function(p,msg,dist) sent[#sent+1]={p,msg,dist};return true end}
  local f=BT.DevTestFactories
  for _,name in ipairs({"Security","Bounty","GrudgeLink"}) do f[name]("BlacktideDev",b,env) end
  return b,sent,flags
end
-- Field order checked against Grudgekeeper 1.16.0 Core/Guild.lua (OrderText,
-- OnRelayedOrder, OnFulfil, OnRelayedPot). Trailing killedAt was added upstream.
local function order(id,target,kind)
  local fields={kind or "C","1",tostring(id),target,"ROGUE","Human","60","Player-1-ABCD",
    "500000",tostring(NOW-60),tostring(NOW+86400),"o","","QA note","","Human","2",""}
  if kind=="O" then table.insert(fields,3,"QA Poster") end
  return table.concat(fields,";")
end
function Q.Run()
  local results={}
  local function test(label,fn,gap)
    local ok,val=pcall(fn)
    results[#results+1]={label=label,status=not ok and "FAIL" or val and "PASS" or gap and "GAP" or "FAIL"}
  end
  local function fixture()
    local b,s,f=context(function()return NOW end)
    return b,s,f,function(sender,msg,dist) b.GrudgeLink.OnMessage(msg,dist or "GUILD",sender) end
  end
  test("C: import and read-only board",function()
    local b,_,_,hear=fixture();hear("QA Poster",order(1,"QA Enemy"))
    local x=b.GrudgeLink.BoardItems()[1]
    return x and x.gk and x.reward==500000 and x.target=="QA Enemy" and next(b.db.bounties)==nil
  end)
  test("O: relayed order while poster offline",function()
    local b,_,_,hear=fixture();hear("QA Hunter",order(2,"QA Enemy","O"))
    return #b.GrudgeLink.Orders()==1 and b.GrudgeLink.Orders()[1].poster=="QA Poster"
  end)
  test("T: direct pot contribution",function()
    local b,_,_,hear=fixture();hear("QA Poster",order(1,"QA Enemy"));hear("QA Backer","T;1;QA Poster;1;10000")
    return b.GrudgeLink.Total(b.GrudgeLink.Orders()[1])==510000
  end)
  test("P: relayed pot contribution (not implemented)",function()
    local b,_,_,hear=fixture();hear("QA Poster",order(1,"QA Enemy"));hear("QA Hunter","P;1;QA Poster;1;QA Backer;10000")
    return b.GrudgeLink.Total(b.GrudgeLink.Orders()[1])==510000
  end,true)
  test("F: upstream completion with killedAt",function()
    local b,_,_,hear=fixture();hear("QA Poster",order(1,"QA Enemy"));hear("QA Hunter","F;1;QA Poster;1;;;"..NOW)
    return #b.GrudgeLink.Orders()==0
  end)
  test("F: our verified local kill generates one packet",function()
    local b,s,_,hear=fixture();hear("QA Poster",order(1,"QA Enemy"))
    b.GrudgeLink.OnMyKill("QA Enemy","Player-1-ABCD");b.GrudgeLink.OnMyKill("QA Enemy","Player-1-ABCD")
    return #s==1 and s[1][1]==PREFIX and s[1][2]=="F;1;QA Poster;1;;" and s[1][3]=="GUILD"
  end)
  test("F: GUID mismatch never sends",function()
    local b,s,_,hear=fixture();hear("QA Poster",order(1,"QA Enemy"));b.GrudgeLink.OnMyKill("QA Enemy","Player-1-FFFF")
    return #s==0 and #b.GrudgeLink.Orders()==1
  end)
  test("F: installed Grudgekeeper prevents duplicate",function()
    local b,s,f,hear=fixture();hear("QA Poster",order(1,"QA Enemy"));f.loaded=true;b.GrudgeLink.OnMyKill("QA Enemy","Player-1-ABCD")
    return #s==0
  end)
  test("F: no instances or battlegrounds",function()
    local b,s,f,hear=fixture();hear("QA Poster",order(1,"QA Enemy"));f.world=false;b.GrudgeLink.OnMyKill("QA Enemy","Player-1-ABCD")
    return #s==0
  end)
  test("K: real Blacktide bounty stays pending",function()
    local b,s,_,hear=fixture()
    b.db.bounties.qa={id="qa",target="QA Enemy",status="active",by="QA Self",reward=1000}
    b.Bounty.Reindex()
    hear("QA Hunter","K;1;QA Enemy;ROGUE;Human;60;QA zone;5;0;1;Human;2;1")
    local x=b.db.bounties.qa
    return x.status=="active" and x.claim and x.claim.by=="QA Hunter" and x.claim.guild==PREFIX and #s==0
  end)
  test("Same target: native order takes display priority",function()
    local b,_,_,hear=fixture();b.db.bounties.qa={id="qa",target="QA Enemy",status="active"};b.Bounty.Reindex()
    hear("QA Poster",order(1,"QA Enemy"))
    return #b.GrudgeLink.Orders()==1 and #b.GrudgeLink.BoardItems()==0
  end)
  test("Reject non-guild, whispers, unknown protocol, opt-out",function()
    local b,s,_,hear=fixture();hear("Outsider",order(1,"QA Enemy"));hear("QA Poster",order(2,"QA Enemy"),"WHISPER")
    hear("QA Poster",order(3,"QA Enemy"):gsub("^C;1;","C;2;"))
    b.db.grudgeLink=false;hear("QA Poster",order(4,"QA Enemy"))
    return #b.GrudgeLink.Orders()==0 and #s==0
  end)
  test("AceComm multipart order",function()
    local b,_,_,hear=fixture();local msg=order(1,"QA Enemy")
    hear("QA Poster","\001"..msg:sub(1,40));hear("QA Poster","\002"..msg:sub(41,80));hear("QA Poster","\003"..msg:sub(81))
    return #b.GrudgeLink.Orders()==1
  end)
  test("Native-only kill does not announce invented order",function()
    local b,s,_,hear=fixture();hear("QA Poster",order(1,"QA Different"))
    b.GrudgeLink.OnMyKill("QA Enemy","Player-1-FFFF")
    return #s==0
  end)
  return results
end
function Q.Report(results)
  local p,f,g=0,0,0
  for _,r in ipairs(results) do
    if r.status=="PASS" then p=p+1 elseif r.status=="GAP" then g=g+1 else f=f+1 end
  end
  return p,f,g
end
-- Passive monitor: only the authenticated local test guild, no messages sent,
-- no raw packets printed or stored beyond the isolated parser's in-memory state.
local live,received,errors,deadline
local generation=0
function Q.Stop() generation=generation+1;live,received,errors,deadline=nil,nil,nil,nil end
local function refreshRoster()
  live.roster={}
  for name in pairs(BT.roster or {}) do live.roster[name]={} end
  live.me=BT.me
end
local function liveActive()
  if not live then return false end
  if not localGuild() or GetTime()>=deadline then Q.Stop();return false end
  return true
end
BT.On("CHAT_MSG_ADDON",function(_,prefix,msg,dist,sender)
  if not liveActive() or prefix~=PREFIX or dist~="GUILD" then return end
  if issecretvalue and (issecretvalue(msg) or issecretvalue(sender)) then return end
  if type(msg)~="string" or type(sender)~="string" then return end
  if not BT.roster[BT.Short(sender)] or BT.IsMe(BT.Short(sender)) then return end
  refreshRoster();received=received+1
  if not pcall(live.GrudgeLink.OnMessage,msg,dist,sender) then errors=errors+1 end
end)
BT.On("PLAYER_GUILD_UPDATE",function() if not localGuild() then Q.Stop() end end)
function Q.Command(rest)
  if not authorized() then Q.Stop();BT.Print("[GK QA] Authenticate with /btdev dev first.");return end
  rest=(rest or ""):match("^%s*(.-)%s*$"):lower()
  if rest=="stop" then Q.Stop();BT.Print("[GK QA] Listener stopped; memory erased.")
  elseif rest=="listen" then
    if not localGuild() then BT.Print("[GK QA] Live listening is restricted to the local test guild.");return end
    local register=(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
    local ok,result=pcall(function() return register and register(PREFIX) end)
    if not ok or result==false or not register then BT.Print("[GK QA] Cannot register prefix.");return end
    Q.Stop()
    live=context(BT.Now,BT.me,{})
    received,errors,deadline=0,0,GetTime()+600
    local session=generation
    BT.After(600,function() if generation==session then Q.Stop() end end)
    BT.Print("[GK QA] Listening for 10 minutes in test guild only. Ask another guildmate to post in Grudgekeeper.")
  elseif rest=="status" then
    if not liveActive() then BT.Print("[GK QA] Listener is off.");return end
    BT.Print(string.format("[GK QA] Live packets: %d | Open imported: %d | Parser errors: %d",received,#live.GrudgeLink.Orders(),errors))
  elseif rest=="" or rest=="run" then
    local results=Q.Run();for _,r in ipairs(results) do BT.Print("[GK QA] "..r.status.." | "..r.label) end
    local p,f,g=Q.Report(results)
    BT.Print(string.format("[GK QA] Grudgekeeper 1.16.0 protocol fixtures: %d PASS / %d FAIL / %d GAP",p,f,g))
    BT.Print("[GK QA] Synthetic only. /btdev grudgeqa listen | status | stop")
  else BT.Print("[GK QA] /btdev grudgeqa run | listen | status | stop") end
end

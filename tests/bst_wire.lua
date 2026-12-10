-- Run real Comms.lua and TrustSync.lua in two independent client environments.
-- Only the WoW server, clock, roster and timers are simulated.
local F=dofile("tests/bst_roster_fixture.lua")
local oldTime=GetTime
local clock,queue=0,{}
local clients,wire={},{}
local rejected,missing=0,false
GetTime=function() return clock end
local function after(delay,fn)
  queue[#queue+1]={at=clock+delay,fn=fn}
end
local function advance(dt)
  local stop=clock+dt
  while true do
    local best
    for i,v in ipairs(queue) do
      if v.at<=stop and (not best or v.at<queue[best].at) then best=i end
    end
    if not best then break end
    local v=table.remove(queue,best);clock=v.at;v.fn()
  end
  clock=stop
end
local function ticker(delay,fn)
  local t={}
  function t.Cancel() t.dead=true end
  local function tick()
    if t.dead then return end
    fn()
    if not t.dead then after(delay,tick) end
  end
  after(delay,tick)
  return t
end
local function client(name)
  local events={}
  local B={db={},roster={},me=name,Now=function() return F.now end,After=after,
    Print=function() end,Err=function(where,msg) check(false,where..": "..tostring(msg)) end,
    On=function(event,fn) events[event]=events[event] or {};table.insert(events[event],fn) end,
    GuildName=function() return "The Tide Rises" end,
    Identity=function() return "US:RPPVP:Horde:blacktide" end,
    InGuild=function() return true end,HasSisterGuild=function() return false end,
    IsMe=function(who) return who==name end,Short=function(who) return who end,
    Trim=function(v) return v:match("^%s*(.-)%s*$") end,
    Clip=function(v,n) return v:sub(1,n) end,
    SameGuild=function(a,b) return a==b end,IsSisterGuild=function() return false end}
  assert(loadfile("Config.lua"))("Blacktide",B)
  B.Config.trust.enabled=true
  B.Config.trust.requireMembership=false
  -- v1 fixture includes a synthetic third guild; mirror the fixture config.
  B.Config.guilds.future={key="future",displayName="Tides Still Rises",company="blacktide",officerMaxRank=2}
  B.Config.trust.rootKeys.gm=F.root
  function B.GuildCfgByName(g)
    for _,cfg in pairs(B.Config.guilds) do if cfg.displayName==g then return cfg end end
  end
  B.MyGuildCfg=function() return B.GuildCfgByName(B.GuildName()) end
  B.CompanyOf=function(g) local cfg=B.GuildCfgByName(g);return cfg and cfg.company end
  local function api(prefix,msg,dist,target)
    local kind=msg:match("^([^%^]+)")
    if kind=="BTD2" and rejected<2 then rejected=rejected+1;return 7 end
    check(#msg<=250,"real Comms sends within the addon-message limit")
    wire[#wire+1]={kind=kind,name=name,msg=msg}
    if kind=="BTD2" and not missing then
      local index=msg:match("^[^^]+%^[^^]+%^[^^]+%^([^%^]+)")
      if index=="2" then missing=true;return 0 end
    end
    for _,peer in ipairs(clients) do
      if peer.name~=name and (dist=="GUILD" or (dist=="WHISPER" and target==peer.name)) then
        after(.01,function()
          for _,fn in ipairs(peer.events.CHAT_MSG_ADDON or {}) do fn(nil,prefix,msg,dist,name,target) end
        end)
      end
    end
    return 0
  end
  local env=setmetatable({C_ChatInfo={SendAddonMessage=api},Enum={SendAddonMessageResult={Success=0}},
    C_Timer={NewTicker=ticker,After=after},GetTime=GetTime,
    GetNormalizedRealmName=function() return "" end,GetRealmName=function() return "" end,
    ChatFrame_AddMessageEventFilter=false}, {__index=_G})
  for _,path in ipairs({"Security.lua","LibDeflate.lua","Compression.lua","Trust.lua","Comms.lua","Officers.lua","TrustSync.lua"}) do
    local loader=assert(loadfile(path))
    setfenv(loader,env)
    loader("Blacktide",B)
  end
  clients[#clients+1]={name=name,events=events,B=B}
  return B
end
local source,receiver=client("WireOfficer"),client("WireMember")
source.roster.WireMember={rankIndex=7}
receiver.roster.WireOfficer={rankIndex=1}
check(source.Trust.InstallPolicy(F.v1.raw,F.v1.sig,"gm"),"real wire source starts with valid policy")
source.TrustSync.Announce();advance(45)
check(rejected==2 and missing,"server rejected two sends and silently lost another")
check(not receiver.Trust.Status().active,"partial wire data cannot install policy")
receiver.TrustSync.Pull();advance(30)
check(receiver.Trust.Status().active,"real Comms retries and selective repair install policy")
local stats=source.Comms.BSTTransportStats
check(stats.errors==2 and stats.retries==2 and stats.dropped==0 and stats.confirmed>0,"API result and retry counters are accurate")
local repairs=0
for _,v in ipairs(wire) do if v.kind=="BTR2" and not v.msg:match("%^%-$") then repairs=repairs+1 end end
check(repairs==1,"real wire requested only missing data once")
-- The compact envelope preserves the original handler and transport.
local received={}
receiver.Comms.On("P",function(sender,dist,gk,data)
  received[#received+1]={sender=sender,dist=dist,data=data}
end)
local payload=string.rep("professions:alchemy;",9)
source.Comms.Whisper("WireMember","P",payload);advance(2)
check(received[1] and received[1].data==payload and wire[#wire].kind=="P","legacy whisper before capability stays unchanged")
receiver.Comms.Broadcast("CZ1","1");advance(2)
source.Comms.Whisper("WireMember","P",payload);advance(2)
check(received[2] and received[2].data==payload and received[2].sender=="WireOfficer" and received[2].dist=="WHISPER","compact whisper retains original sender route and payload")
check(wire[#wire].kind=="Z1" and source.Comms.TransportStats.saved>0 and receiver.Comms.TransportStats.decoded==1,"compact wire saves bytes after capability negotiation")
local before=#wire
source.Comms.Broadcast("TQ",0)
source.Comms.Broadcast("CG2","-")
advance(2)
check(wire[before+1] and wire[before+1].kind=="CG2","live chat readiness overtakes normal queue")
GetTime=oldTime

-- A bounded recent-history transport over simulated loss; the real GP2 parser
-- retains the final identity, generation and relay checks in Network.lua.
local old=GetTime
local time=0
GetTime=function() return time end
local peers,drop={},{}
local function make(name,guild,sister)
  local handlers={}
  local B={db={},roster={},GuildName=function() return guild end,IsSisterGuild=function(g) return g==sister end,
    IsMe=function(n) return n==name end,Now=function() return 1800000000+math.floor(time) end,
    Clip=function(s,n) return s:sub(1,n) end,On=function() end,Print=function() end,
    Trust={Enabled=function() return true end},Fleet={TrustStamp=function() return "generation" end}}
  local function send(kind,...)
    local args={...}
    for i=1,#args do args[i]=tostring(args[i]) end
    for _,p in ipairs(peers) do
      if p.name~=name and p.handlers[kind] and not (drop[kind] and drop[kind](args)) then
        local c=p.B.Comms
        c.fromGuild,c.fromChannel,c.fromOwn,c.fromVerified=guild,"fleet",false,true
        p.handlers[kind](name,"CHANNEL","x",unpack(args))
      end
    end
    return true
  end
  B.Comms={On=function(k,fn) handlers[k]=fn end,Fleet=send,FleetRelayed=send}
  assert(loadfile("Security.lua"))("Blacktide",B)
  assert(loadfile("LibDeflate.lua"))("Blacktide",B)
  assert(loadfile("Compression.lua"))("Blacktide",B)
  local received,frames={},{}
  B.Network={ReceiveCompanyFrame=function(sender,dist,gk,id,i,n,payload)
    i,n=tonumber(i),tonumber(n)
    local x=frames[id] or {};frames[id]=x
    x[i]=payload
    B.ChatTransport.Observe(sender,id,"L",i,n)
    for j=1,n do if not x[j] then return end end
    received[id]=table.concat(x);B.ChatTransport.Complete(sender,id)
  end}
  handlers.GP2=B.Network.ReceiveCompanyFrame
  assert(loadfile("ChatTransport.lua"))("Blacktide",B)
  peers[#peers+1]={name=name,B=B,handlers=handlers}
  B.ChatTransport.Tick()
  return B,received
end
local A=make("Sender","Blacktide","The Tide Rises")
local B,received=make("Receiver","The Tide Rises","Blacktide")
local function tick(dt) time=time+dt;A.ChatTransport.Tick();B.ChatTransport.Tick() end
local id="1800000000-123456-1"
local one=string.rep("a",120)
local two=string.rep("b",100)
drop.GP2=function(a) return a[2]=="2" end
A.ChatTransport.Send(id,{one,two},false,"Sender")
check(not received[id],"chat missing fragment stays incomplete")
drop.GP2=nil;tick(6)
check(received[id]==one..two,"chat selectively recovers missing legacy fragment")
check(B.ChatTransport.Stats.recovered==1,"chat repair increments receiver count")
local id2="1800000006-123456-2"
drop.GP2=function() return true end
A.ChatTransport.Send(id2,{one,two},false,"Sender")
drop.GP2=nil;tick(6);tick(2)
check(received[id2]==one..two,"manifest recovers entirely lost message through compact repair")
local id3="1800000014-123456-3"
A.db.chatCompactOnly=true
A.ChatTransport.Send(id3,{one,two},false,"Sender")
check(received[id3]==one..two and A.ChatTransport.Stats.compact==1,"updated-client compact chat reconstructs original bytes")
GetTime=old

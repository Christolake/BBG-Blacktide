local now=1900000000
local messages={}
local function client(name)
  local handlers={}
  local b={db={recipes={}},me=name,roster={One={},Two={},Three={}},L=setmetatable({},{__index=function(_,k) return k end}),UI={colors={},OnRefresh=function() end},
    GuildName=function() return "Test" end,Identity=function() return "Test" end,
    Now=function() return now end,Print=function() end,On=function() end,
    Comms={On=function(k,f) handlers[k]=f end,Broadcast=function(k,...)
      messages[#messages+1]={name,k,...}
    end}}
  assert(loadfile("Professions.lua"))("Fixture",b)
  b.receive=function(m,dist) handlers[m[2]](m[1],dist or "GUILD","-",unpack(m,3)) end
  b.get=function() return b.db.craftingOrders.Test["One#1900000000"] end
  return b,b.Professions.Orders
end
local a,A=client("One")
local b,B=client("Two")
local c,C=client("Three")
local o=assert(A.Post(123,2,501,"buyer"))
local initial=messages[1]
b.receive(initial,"WHISPER")
assert(not b.db.craftingOrders)
b.receive(initial);c.receive(initial)
assert(b.get().fee==501 and b.get().qty==2 and b.get().mats=="buyer")
B.Action(b.get(),"take");C.Action(c.get(),"take")
a.receive(messages[2]);a.receive(messages[3])
assert(o.worker=="Two" and o.rev==2)
b.receive(messages[4]);b.receive(initial)
assert(b.get().worker=="Two")
a.receive({"Three","WOA","One",now,2,"deliver"})
assert(o.state=="taken")
B.Action(b.get(),"release");a.receive(messages[#messages])
assert(o.state=="open")
c.receive(messages[#messages]);C.Action(c.get(),"take");a.receive(messages[#messages])
assert(o.worker=="Three")
c.receive(messages[#messages]);C.Action(c.get(),"deliver");a.receive(messages[#messages])
assert(o.state=="ready")
A.Action(o,"confirm");b.receive(messages[#messages])
assert(b.get().state=="done")
assert(not A.Post(123,0,1,"buyer"))
now=now+1
local another=assert(A.Post(124,1,0,"artisan"))
A.Action(another,"cancel");assert(another.state=="cancelled")
now=now+48*3600
assert(A.Post(125,1,1,"buyer") and not a.get())
assert(A.Fits(1100,1,1600) and not A.Fits(1100,1.1,1600))
local saved=Auctionator
Auctionator={API={v1={GetAuctionPriceByItemID=function(_,id) if id==234 then return 12500 end end}}}
a.db.recipes[101]={out=234}
assert(A.Estimate(101,2,"buyer")==250)
a.db.recipes[101]={out=0,r="234:2,999:1"}
assert(not A.Estimate(101,2,"artisan"))
Auctionator=saved
now=now+1
local notice,badge
a.Alerts={Push=function(msg) notice=msg end}
a.Main={SetTabAlert=function(k,n) assert(k=="professions");badge=n end}
a.L.order_proposal="%s %s %d %s"
local order=assert(A.Post(101,2,10,"artisan","pct"))
local key="One#"..now
local function remote() return b.db.craftingOrders.Test[key] end
local function last(peer) peer.receive(messages[#messages]) end
last(b)
B.Action(remote(),"take");last(a);assert(order.state=="open")
B.Action(remote(),"bid",1000);last(a);assert(order.state=="offered" and order.fee==1100)
assert(badge==1 and notice.text:find("Two") and notice.text:find("11g"))
last(b);now=now+7
B.Action(remote(),"bid",800);last(a);assert(order.fee==880)
last(b);A.Action(order,"accept");last(b)
assert(remote().state=="taken" and remote().fee==880)
B.Action(remote(),"bid",1100);last(a);assert(order.fee==880)
B.Action(remote(),"deliver");last(a);A.Action(order,"confirm")
assert(order.state=="done" and A.Total(120,20,"flat")==140)
print("Crafting Orders: concurrent claims, release, delivery, confirmation, cancellation and expiry OK")

local e={}
local b={Trust={},On=function(name,fn)e[name]=fn end}
assert(loadfile("TrustRenewal.lua"))("Blacktide",b)
local w=b.TrustRenewal
local DAY=86400
assert(w.Stage(31*DAY,0)==nil)
assert(w.Stage(30*DAY,0)==30)
assert(w.Stage(15*DAY,0)==15)
assert(w.Stage(7*DAY,0)==7)
assert(w.Stage(3*DAY,0)==3)
assert(w.Stage(DAY,0)==1)
assert(w.Stage(0,0)==0 and w.Stage(nil,0)==0)
local now,expires,change=1000,nil,"missing"
local notices,lines={},{}
local cfg={company="blacktide",key="blacktide",displayName="Blacktide"}
b.db={alertChat=true}
b.me="Example"
b.Config={guilds={blacktide=cfg}}
b.Now=function()return now end
b.RealOfficerSelf=function()return true end
b.ResolveLang=function()return "en" end
b.Print=function(msg)lines[#lines+1]=msg end
b.Alerts={Push=function(a)
  notices[#notices+1]=a
  if b.db.alertChat then b.Print(a.text) end
end}
local t=b.Trust
t.Enabled=function()return true end
t.Domain=function()return "fixture" end
t.Status=function()return {active=true,version=1,expires=90*DAY} end
t.IsAdmitted=function()return true end
t.RosterStatus=function()return {active=false,expires=expires} end
t.LocalRosterChange=function()return change end
for i=1,50 do
  now=now+40
  expires=i%2==0 and now-1 or nil
  w.Check()
end
assert(#notices==1 and #lines==1 and notices[1].text:find("Blacktide",1,true),"missing and expired share one alert")
assert(loadfile("TrustRenewal.lua"))("Blacktide",b)
w=b.TrustRenewal
w.Check()
assert(#notices==1,"reload does not rearm renewal alert")
now=now+DAY
w.Check()
assert(#notices==2,"unresolved outage gets a daily reminder")
t.RosterStatus=function()return {active=true,expires=now+50*DAY} end
change="revocation"
w.Check()
assert(#notices==3 and notices[3].title=="Officer Access Changed","urgent access change remains separate")
change="current"
local deadline=now+7*DAY
t.RosterStatus=function()return {active=true,expires=deadline} end
w.Check();w.Check()
now=now+4*DAY
w.Check()
assert(#notices==5,"distinct renewal thresholds still announced once")
print("BST renewal thresholds, daily limit, reload and revocation OK")

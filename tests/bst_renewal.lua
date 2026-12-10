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
print("BST renewal threshold smoke OK")

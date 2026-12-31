local b={}
assert(loadfile("Modules.lua"))("Example",b)
local m=b.Modules
local function verify(value)
  assert(value)
  passed=passed+1
end
verify(not m.Call("administration","Reader","Vault"))
local opened,rest=0,nil
b.Vault={Open=function() opened=opened+1 end}
b.PlacedNotesUI={Slash=function(arg) rest=arg end}
verify(m.Call("administration","Reader","Vault") and opened==1)
verify(m.Call("deeds","Engine","Notes","list") and rest=="list")
verify(not m.Resolve("deeds",2,"Engine","Notes"))
verify(not m.Resolve("deeds",1,"Reader","Notes"))
verify(not m.Resolve("vault",1,"Reader","Vault"))
verify(not m.Resolve("deeds",1,"Protocol","Notes"))
b.Vault=nil
verify(not m.Call("administration","Reader","Vault") and opened==1)

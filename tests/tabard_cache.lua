local now = 1800000000
local events = {}
local bt = {
  db = {guildTabards={}}, Now=function() return now end,
  On=function(ev, fn) events[ev]=fn end,
}
assert(loadfile("Security.lua"))("Blacktide",bt)
assert(loadfile("Nameplates.lua"))("Blacktide",bt)
local cache=bt.db.guildTabards
for i=1,101 do cache["Old"..i]={emblem=1,t=i} end
events.PLAYER_LOGIN()
local count=0; for _ in pairs(cache) do count=count+1 end
assert(count==100 and not cache.Old1,"old saved tabard cache pruned on login")
bt.Plates.StoreTabard("New",123,"ffffff","123456","654321",17)
count=0; for _ in pairs(cache) do count=count+1 end
assert(count==100 and not cache.Old2 and cache.New.style==17 and cache.New.t==now,"tabard capped and current style preserved")
print("Tabard cache regression OK")

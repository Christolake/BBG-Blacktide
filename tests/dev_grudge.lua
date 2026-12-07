-- Isolated compatibility contract for the development-only Grudgekeeper harness.
bit=bit or require("bit")
local path=assert(arg[1],"generated test assets path required")
local events,log,timers={}, {}, {}
local active,side,clock=false,"A",100
local b={db={marker="unchanged"},roster={["QA Poster"]={}},me="QA Self",
  On=function(e,fn) events[e]=fn end,After=function(_,fn) timers[#timers+1]=fn end,
  Print=function(s) log[#log+1]=s end,Now=function() return 1800000000 end,
  Short=function(s)return (s:gsub("%-[^%s%-]*$","")) end,IsMe=function(s)return s=="QA Self" end,
  DevAuthenticated=function()return active end,DevTestSide=function()return side end}
GetTime=function()return clock end
local registrations=0
C_ChatInfo={RegisterAddonMessagePrefix=function(p) assert(p=="Grudgekeeper");registrations=registrations+1;return true end,
  SendAddonMessage=function()error("live transport called")end}
SendAddonMessage=C_ChatInfo.SendAddonMessage
assert(loadfile(path.."/TestFactories.lua"))("BlacktideDev",b)
assert(loadfile("development/TestGrudge.lua"))("BlacktideDev",b)
local Q=b.DevGrudgeQA
local rows=Q.Run()
local p,f,g=Q.Report(rows)
for _,r in ipairs(rows) do assert(r.status~="FAIL",r.label) end
assert(p==13 and f==0 and g==1)
Q.Command("listen");assert(registrations==0)
active=true;side="T";Q.Command("listen");assert(registrations==0)
side="A";Q.Command("listen");assert(registrations==1)
local packet="C;1;1;QA Enemy;ROGUE;Human;60;Player-1-ABCD;10000;1799999940;1800086400;o;;private sample"
events.CHAT_MSG_ADDON(nil,"Grudgekeeper",packet,"WHISPER","QA Poster")
events.CHAT_MSG_ADDON(nil,"Grudgekeeper",packet,"GUILD","Outsider")
events.CHAT_MSG_ADDON(nil,"Grudgekeeper",packet,"GUILD","QA Poster")
Q.Command("status");assert(log[#log]:find("Live packets: 1 | Open imported: 1 | Parser errors: 0",1,true))
assert(not table.concat(log):find("private sample",1,true))
assert(b.db.marker=="unchanged" and b.db.gkOrders==nil)
side="T";events.PLAYER_GUILD_UPDATE();Q.Command("status");assert(log[#log]:find("off",1,true))
side="A";Q.Command("listen");timers[#timers]();Q.Command("status");assert(log[#log]:find("off",1,true))
Q.Command("listen");Q.Command("stop");Q.Command("status");assert(log[#log]:find("off",1,true))
print("Grudgekeeper 1.16.0 QA: "..p.." passed, "..g.." known gap; passive listener isolation passed.")

-- The demo runs without real roster, journal, Comms, WoW rolls or UI.
local B={DiceRolls={Preview=function(a,b) end}}
assert(loadfile("RaidPoints.lua"))("Blacktide",B)
assert(loadfile("RaidPointsDemo.lua"))("Blacktide",B)
local D=B.RaidPointsDemo
local function test(ok,label) check(ok,"raid demo: "..label) end
B.RaidPoints.Draft=function() error("demo touched signed draft") end
B.RaidPoints.Import=function() error("demo touched signed import") end
B.RaidPoints.View=function() error("demo touched signed view") end
local previews={}
B.DiceRolls.Preview=function(a,b) previews[#previews+1]={a,b} end
test(not D.New(41,2),"bounded roster")
for _,n in ipairs({5,10,20,40}) do test(D.New(n,2) and #D.View().people==n,"fake roster "..n) end
test(D.New(5,2),"start phase II")
for i,expected in ipairs({40,20,0,0}) do
  test(D.Roll(true) and D.View().score==100+math.max(0,60-(i-1)*20),"scripted winner uses remaining balance")
  test(not D.Activate(false),"activation locked during raid")
  test(D.Confirm() and D.View().people[1].balance==expected,"debit after delivery")
  test(not D.Confirm(),"no double debit")
  test(D.Next(),"next round")
end
test(#previews==4 and previews[1][1]==100 and previews[1][2]==160 and previews[4][2]==100,"dice preview gets base and total")
test(D.Finish() and D.View().people[1].balance==10 and not D.Finish(),"credit once on close")
test(D.New(10,2) and D.Activate(false) and D.Roll(true) and D.Confirm() and D.View().people[1].balance==60,"inactive win does not debit")
test(D.New(5,1) and not D.Activate(true) and D.Roll(true) and D.View().score==100 and D.Confirm() and D.Finish(),"phase I no bonus")
local v=D.View();v.people[1].balance=999
test(D.View().people[1].balance~=999,"view cannot mutate state")
D.Reset()
test(not D.View() and not D.Roll(true) and not D.Confirm() and not D.Finish(),"discard leaves no demo state")
test(not B.db and not B.Comms and not B.Trust,"no saved or network state required")

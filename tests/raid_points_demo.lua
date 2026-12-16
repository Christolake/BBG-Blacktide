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
local original=math.random
local rolls={20,80,3,1,2,40,41}
math.random=function() return table.remove(rolls,1) end
test(D.New(5,2) and D.Roll(false) and D.View().stage=="tie","two-way tie after applying points")
test(D.Reroll() and D.View().winners[1]=="demo-2" and D.View().score==41,"only tied players reroll without bonuses")
test(not D.View().people[3].roll and #rolls==0 and D.View().round==1,"tiebreak excludes others and keeps same item")
math.random=original
local v=D.View();v.people[1].balance=999
test(D.View().people[1].balance~=999,"view cannot mutate state")
D.Reset()
test(not D.View() and not D.Roll(true) and not D.Confirm() and not D.Finish(),"discard leaves no demo state")
test(not B.db and not B.Comms and not B.Trust,"no saved or network state required")

-- Example team for the real Spoils tab: same rules, RAM-only, copies only.
test(not D.Previewing() and not D.PreviewView(),"no example team until asked")
test(D.Preview(true,"Tester") and D.Previewing(),"example team on")
local ev=D.PreviewView()
test(ev.example and ev.phase==2 and #ev.members==19,"example view shape (two teams)")
test(#D.PreviewTeams()==2 and D.PreviewTeams()[1].members==11,"example team list")
local byId,mine={}
for _,m in ipairs(ev.members) do byId[m.id]=m;if m.main=="Tester" then mine=m end
  test(m.balance>=0 and m.balance<=60,"example balance within cap") end
test(mine~=nil,"example includes the player")
local sums={}
for _,h in ipairs(ev.history) do
  test(byId[h.member]~=nil and B.L==nil,"example history names a member")
  sums[h.member]=(sums[h.member] or 0)+h.delta
  test(h.balance==sums[h.member],"example running balance matches deltas")
end
for id,m in pairs(byId) do test((sums[id] or 0)==m.balance,"example history adds up for "..id) end
local wins=0
for _,r in ipairs(ev.rolls) do test(r.member=="you","example rolls are the player's");if r.result=="win" then wins=wins+1 end end
test(wins>0 and #ev.rolls>wins,"example rolls show wins and losses")
test(#D.PreviewTeam().members==11,"example GoW team")
ev.members[1].balance=999
test(D.PreviewView().members[1].balance~=999,"example view cannot mutate state")
test(not D.Preview(false) and not D.PreviewView() and not D.PreviewTeam(),"example team off")
test(not B.db and not B.Comms,"example team needs no saved or network state")
-- /bt screenshot: "you" are Lakertman Thousandtruths, and no real name shows
B.ScreenshotMode=true
test(D.Preview(true,"Tester") and D.MeName()=="Lakertman Thousandtruths","screenshot mode: you are Lakertman")
local sv,team1=D.PreviewView(),0
local you,real
for _,m in ipairs(sv.members) do
  if m.crew=="Artissanus" then team1=team1+1 end
  if m.id=="you" then you=m end
  if m.main=="Tester" then real=true end
end
test(team1==10 and you and you.main=="Lakertman Thousandtruths" and you.class=="PALADIN" and not real,"his row is yours; your name is nowhere")
test(D.NameColor("Lakertman Thousandtruths")=="f86b60","in Scarlet, the example's Paladin colour")
B.ScreenshotMode=nil
test(D.Preview(true,"Tester") and D.MeName()=="You","off: yourself again")
D.Preview(false)
test(D.Preview(true,"Tester") and D.ExampleTitle("Lakertman Thousandtruths")=="Inquisitor" and D.ExampleTitle("Ahgwstoh Angusan")=="Loabound"
  and not D.ExampleTitle("Tester"),"the example's class titles")
D.Preview(false)
test(not D.ExampleTitle("Lakertman Thousandtruths"),"no titles with the example off")

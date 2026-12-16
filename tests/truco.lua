local bt={}
assert(loadfile("Truco.lua"))("Blacktide",bt)
local T=bt.Truco
local function fixed() return 1 end
local function fresh()
  local s=T.New(fixed)
  s.hands={{1,6,7},{21,46,47}}
  return s
end
local function play(s,...)
  for _,k in ipairs({...}) do assert(T.Step(s,k),tostring(k)) end
end
local order={1,21,7,47,3,2,41,12,11,10,27,6,5,4}
for i,c in ipairs(order) do assert(T.Power(c)==15-i) end
assert(T.Envido({7,6,5})==33 and T.Envido({1,10,11})==21 and T.Envido({12,26,47})==7)
for _,m in ipairs({1,2}) do
  assert(T.Winner({0,0,0},m)==m and T.Winner({0,0,1},m)==1)
  assert(T.Winner({2,1,0},m)==2 and T.Winner({0,2},m)==2 and T.Winner({1,0},m)==1)
end
local s=fresh()
assert(not T.Step(s,"yes") and not T.Step(s,4))
play(s,"truco","envido","real","yes")
assert(s.score[1]==5 and s.bid.key=="truco" and T.Actor(s)==2)
play(s,"retruco","vale","yes",1,1,2,2)
assert(s.done and s.score[1]==9 and not T.Step(s,"fold"))
play(s,"next");assert(s.mano==2 and s.stake==1 and s.score[1]==9)
s=fresh();play(s,"envido","envido","real","falta","no")
assert(s.score[2]==7 and not s.done and not T.Step(s,"envido"))
s=fresh();s.score[2]=12;play(s,"falta","yes")
assert(s.score[1]==3)
s=fresh();play(s,1,"envido","real","yes")
assert(s.score[1]==5 and s.turn==2)
s=fresh();play(s,"truco","yes")
assert(not T.Step(s,"retruco"));play(s,1,"retruco","no")
assert(s.score[2]==2 and s.done)
s=fresh();play(s,"fold");assert(s.score[2]==2)
s=fresh();s.hands={{1,4,6},{21,3,7}}
play(s,1,1,1,1,1,"truco")
assert(T.Actor(s)==2 and #s.hands[2]==0 and T.Step(s,T.Bot(s)))
s=fresh();s.score[1]=14;play(s,"envido","yes")
assert(s.winner==1 and s.done);play(s,"new");assert(s.score[1]==0 and s.hand==1)
-- Deterministic runs exercise both seats without touching global math.random.
local seed=23
local function rng(n) seed=seed*16807%2147483647;return seed%n+1 end
for _=1,200 do
  s=T.New(rng)
  local steps=0
  while not s.winner do
    steps=steps+1;assert(steps<500)
    local seen={}
    for p=1,2 do
      assert(#s.plays[p]+#s.hands[p]==3)
      for _,set in ipairs({s.plays[p],s.hands[p]}) do
        for _,c in ipairs(set) do assert(not seen[c] and T.Power(c));seen[c]=true end
      end
    end
    local options=T.Options(s)
    local key=T.Actor(s)==2 and T.Bot(s) or options[rng(#options)]
    assert(T.Step(s,key))
  end
  assert(s.score[s.winner]>=15 and s.score[3-s.winner]<15)
end
print("Truco scoring, calls, ties, dealing and 200 matches OK")

-- Local Argentine Truco. Player 1 is the user, player 2 the practice opponent.
-- Each suit occupies a block of 20, with ranks 1..7,10..12.
local _,BT=...
local T={goal=15,suits={"espada","basto","oro","copa"}}
BT.Truco=T
local function suit(c) return math.floor(c/20)+1 end
T.Suit=suit
local strength={[1]=8, [2]=9, [3]=10, [4]=1, [5]=2, [6]=3, [7]=4, [10]=5, [11]=6, [12]=7}
local high={[1]=14,[21]=13,[7]=12,[47]=11}
function T.Power(c) return high[c] or strength[c%20] end
local function pip(c) local n=c%20; return n<10 and n or 0 end
function T.Envido(hand)
  local best=0
  for i,c in ipairs(hand) do
    best=math.max(best,pip(c))
    for j=1,i-1 do
      local d=hand[j]
      if suit(c)==suit(d) then best=math.max(best,20+pip(c)+pip(d)) end
    end
  end
  return best
end
local function deal(s)
  local deck={}
  for i=0,3 do
    for n=1,12 do if n~=8 and n~=9 then deck[#deck+1]=20*i+n end end
  end
  s.hands={{},{}}
  for i=1,3 do
    for p=1,2 do s.hands[p][i]=table.remove(deck,s.random(#deck)) end
  end
  s.hand=s.hand+1
  s.lead,s.turn=s.mano,s.mano
  s.plays,s.tricks={{},{}},{}
  s.stake,s.raise,s.bid,s.resume,s.envDone=1,nil,nil,nil,false
  s.done,s.events=false,{}
end
function T.New(random)
  random=random or math.random
  local s={score={0,0},hand=0,mano=random(2),random=random}
  deal(s)
  return s
end
local function note(s,p,key,a,b)
  s.events[#s.events+1]={p=p,key=key,a=a,b=b}
end
local function award(s,p,points,handOver)
  s.score[p]=s.score[p]+points
  note(s,p,"points",points)
  if s.score[p]>=T.goal then s.winner=p end
  if handOver or s.winner then s.done=true;s.bid=nil;s.resume=nil end
end
-- A tied trick favours the earlier winner. After two ties the third
-- decides, and three ties go to mano.
function T.Winner(tricks,mano)
  local a,b,c=unpack(tricks)
  if not b then return end
  if a==0 and b~=0 then return b end
  if a~=0 and (a==b or b==0) then return a end
  if c then return c~=0 and c or (a~=0 and a or mano) end
end
local raises={"truco","retruco","vale"}
local env={envido=2,real=3,falta=0}
function T.Actor(s)
  if s.done then return 1 end
  return s.bid and 3-s.bid.by or s.turn
end
function T.Options(s)
  if s.done then return {s.winner and "new" or "next"} end
  local actions={}
  local p,b=T.Actor(s),s.bid
  if b then
    actions={"yes","no"}
  else
    for i in ipairs(s.hands[p]) do actions[#actions+1]=i end
  end
  if not s.envDone and (#s.plays[p]==0 or (b and b.env)) and s.stake==1 and (not b or b.key=="truco" or b.env) then
    local last=b and b.env and b.key
    if not last or (last=="envido" and b.value==2) then actions[#actions+1]="envido" end
    if not last or last=="envido" then actions[#actions+1]="real" end
    if last~="falta" then actions[#actions+1]="falta" end
  end
  if (not b or not b.env) and (b or not s.raise or s.raise==p) then
    local nextBid=raises[b and b.value or s.stake]
    if nextBid then actions[#actions+1]=nextBid end
  end
  if not b then actions[#actions+1]="fold" end
  return actions
end
local function play(s,p,i)
  local c=table.remove(s.hands[p],i)
  local n=#s.tricks+1
  s.plays[p][n]=c
  if p==s.lead then s.turn=3-p;return end
  local diff=T.Power(s.plays[1][n])-T.Power(s.plays[2][n])
  local winner=diff==0 and 0 or (diff>0 and 1 or 2)
  s.tricks[n]=winner
  if winner~=0 then s.lead=winner end
  s.turn=s.lead
  local won=T.Winner(s.tricks,s.mano)
  if won then award(s,won,s.stake,true) end
end
local function envScore(s,p)
  local cards={unpack(s.hands[p])}
  for _,c in ipairs(s.plays[p]) do cards[#cards+1]=c end
  return T.Envido(cards)
end
local function answer(s,p,yes)
  local b=s.bid
  if not b.env then
    s.bid=nil
    if yes then s.stake=b.value;s.raise=p;s.envDone=true
    else award(s,b.by,s.stake,true) end
    return
  end
  s.envDone,s.bid,s.resume=true,s.resume,nil
  if not yes then award(s,b.by,b.refused,false);return end
  local a,c=envScore(s,1),envScore(s,2)
  note(s,0,"count",a,c)
  award(s,a==c and s.mano or (a>c and 1 or 2),b.value,false)
end
function T.Step(s,key)
  local legal=false
  for _,k in ipairs(T.Options(s)) do if k==key then legal=true;break end end
  if not legal then return false end
  if key=="new" or key=="next" then
    if key=="new" then s.score={0,0};s.hand=0;s.winner=nil end
    s.mano=3-s.mano;deal(s);return true
  end
  local p,b=T.Actor(s),s.bid
  if type(key)=="number" then play(s,p,key);return true end
  note(s,p,key)
  if key=="yes" or key=="no" then answer(s,p,key=="yes")
  elseif key=="fold" then
    local early=not s.envDone and #s.tricks==0 and s.stake==1
    award(s,3-p,early and 2 or s.stake,true)
  elseif env[key] then
    if b and not b.env then s.resume=b end
    local prev=b and b.env and b.value or 0
    local value=key=="falta" and T.goal-math.max(unpack(s.score)) or prev+env[key]
    s.bid={by=p,key=key,env=true,value=value,refused=math.max(1,prev)}
  else
    if b then s.stake=b.value end
    s.bid={by=p,key=key,value=s.stake+1}
  end
  return true
end

-- Decide using only the opponent's own cards and exposed plays.
function T.Bot(s)
  local hand=s.hands[2]
  local low,strong,beat=1,1,nil
  local target=s.plays[1][#s.tricks+1]
  for i,c in ipairs(hand) do
    local power=T.Power(c)
    if power<T.Power(hand[low]) then low=i end
    if power>T.Power(hand[strong]) then strong=i end
    if target and power>T.Power(target) and (not beat or power<T.Power(hand[beat])) then beat=i end
  end
  local opts={}
  for _,k in ipairs(T.Options(s)) do opts[k]=true end
  -- The last responder may call Truco after the leader's third card.
  local best=T.Power(hand[strong] or s.plays[2][3])
  local roll=s.random(100)
  if opts.envido and envScore(s,2)>=27 and roll<=65 then return "envido" end
  if s.bid and s.bid.env then
    local points=envScore(s,2)
    if opts.real and points>=30 and roll<=55 then return "real" end
    return (points>=(s.bid.key=="falta" and 29 or 22) or roll<15) and "yes" or "no"
  end
  for _,k in ipairs(raises) do
    if opts[k] and ((best>=11 and roll<53) or roll<6) then return k end
  end
  if s.bid then return (best>=5+s.bid.value or roll<=25) and "yes" or "no" end
  return target and (beat or low) or strong
end

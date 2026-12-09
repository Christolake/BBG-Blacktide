-- Run standalone from repository root: lua tests/dice_rolls.lua
local BT={On=function() end, RaidPointsSession={RollParser=function()
  return function(s) local name,n=s:match("^(.+) rolls (%d+) %(1%-100%)$"); n=tonumber(n); if n and n>=1 and n<=100 then return name,n end end
end}}
RANDOM_ROLL_RESULT="%s rolls %d (%d-%d)"
assert(loadfile("DiceRolls.lua"))("Blacktide",BT)
local D=BT.DiceRolls
for n=1,160 do assert(D.Tier(n)==math.ceil(n/20));assert(D.Texture(n));assert(D.Format(n,true,true):find(tostring(n),1,true)) end
for _,n in ipairs({0,161,-1,1.5,math.huge,"100"}) do assert(not D.Tier(n)) end
assert(D.Decorate("Someone rolls 76 (1-100)",false,true)=="Someone rolls |cff0070dd76|r (1-100)")
assert(not D.Decorate("Someone rolls 76 (1-100)",false,false))
assert(not D.Decorate("Someone rolls 76 (1-99)",true,true))
print("Dice presentation tests passed")

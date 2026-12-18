-- Run standalone from repository root: lua tests/dice_rolls.lua
local events={}
local BT={On=function(k,f) events[k]=f end,db={diceAnimate=true,diceOthers=true},
  IsMe=function(name) return name=="Demo One" end}
assert(loadfile("RaidPointsSession.lua"))("Blacktide",BT)
RANDOM_ROLL_RESULT="%s rolls %d (%d-%d)"
assert(loadfile("DiceRolls.lua"))("Blacktide",BT)
local D=BT.DiceRolls
for n=1,160 do assert(D.Tier(n)==math.ceil(n/20));assert(D.Texture(n));assert(D.Format(n,true,true):find(tostring(n),1,true)) end
for _,n in ipairs({0,161,-1,1.5,math.huge,"100"}) do assert(not D.Tier(n)) end
assert(D.Decorate("Someone rolls 76 (1-100)",false,true)=="Someone rolls |cff0070dd76|r (1-100)")
assert(not D.Decorate("Someone rolls 76 (1-100)",false,false))
assert(not D.Decorate("Someone rolls 76 (1-99)",true,true))
assert(not BT.RaidPointsSession.RollParser(RANDOM_ROLL_RESULT)("Demo One rolls 80 (1-160)"))
assert(not D.Decorate("Demo One rolls 161 (1-160)",true,true))
assert(D.Decorate("Demo One rolls 160 (1-160)",false,true)=="Demo One rolls |cff00ccff160|r (1-160)")
RANDOM_ROLL_RESULT="%1$s tira %2$d (%3$d-%4$d)"
assert(D.Decorate("Demo One tira 42 (1-160)",false,true)=="Demo One tira |cff1eff0042|r (1-160)")
local function noop() end
local function widget() return setmetatable({},{__index=function() return noop end}) end
local frame,label=widget(),widget()
local particles={}
function frame:CreateTexture(_,layer,_,level)
  local tex=widget()
  if layer=="OVERLAY" and level==2 then
    particles[#particles+1]=tex
    function tex:SetTexture(path) self.path=path end
    function tex:SetRotation(angle) self.angle=angle end
    function tex:Show() self.shown=true end
    function tex:Hide() self.shown=false end
  end
  return tex
end
local sub=widget()
function sub:SetText(t) self.value=t end
local fonts=0
function frame:CreateFontString() fonts=fonts+1;return fonts==1 and label or sub end
function frame:SetScript(_,f) self.tick=f end
function frame:Show() self.visible=true end
function frame:Hide() self.visible=false end
function label:SetText(t) self.value=t end
UIParent={}
CreateFrame=function() return frame end
GetNormalizedRealmName=function() return "Home" end
events.PLAYER_LOGIN()
InCombatLockdown=function() return true end
CreateFrame=function() error("must reuse login frame") end
local function roll(s) events.CHAT_MSG_SYSTEM(nil,s) end
roll("Demo One-Home tira 160 (1-160)")
assert(frame.visible)
roll("Other tira 5 (1-100)")
roll("Demo One tira 64 (1-100)")
frame:tick(.6)
assert(label.value=="160","plain number, inked for the die")
frame:tick(1.4)
frame:tick(.6)
assert(label.value=="64")
frame:tick(1.4)
assert(not frame.visible)
BT.db.diceAnimate=false
roll("Demo One-Home tira 10 (1-100)")
assert(not frame.visible)
assert(D.Preview(100,160))
frame:tick(.2)
assert(label.value=="","no number while the die spins")
frame:tick(1.3)
assert(label.value=="160","plain number, inked for the die")
-- the high dice's effects run through landing, hold and fade without errors
for _,total in ipairs({70,90,110,130,150}) do
  assert(D.Preview(total,total))
  for _=1,30 do frame:tick(.1) end
end
assert(not frame.visible,"every effect ends with its die")
for _,total in ipairs({160,110,160,130,60}) do
  assert(D.Preview(total,total))
  frame:tick(.8)
  assert(#particles>4)
  for i,p in ipairs(particles) do
    assert(p.shown==(total>60))
    if p.shown then
      assert(p.path:match(total==160 and i>4 and "star$" or "spark$"))
      assert(p.angle==(total==160 and i<=4 and -.52 or 0))
    end
  end
  frame:tick(1.2)
  assert(not frame.visible)
end
BT.db.diceAnimate=true
BT.LootRoll={WaitForScore=function(n) return n==62 end}
roll("Demo One-Home tira 62 (1-100)")
assert(not frame.visible,"no preliminary die for a pending score")
D.PersonalScore(62,20)
frame:tick(.9)
assert(label.value=="82" and sub.value=="62 + 20 Dad KP","score on the die and breakdown below")
print("Dice presentation tests passed")

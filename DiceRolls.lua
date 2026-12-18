local ADDON,BT=...
local D={}
BT.DiceRolls=D
local colors={"9d9d9d","ffffff","1eff00","0070dd","a335ee","ff8000","e6cc80","00ccff"}
local materials={"iron","marble","jade","sapphire","amethyst","amber","gold","platinum"}
local function accessible(v)
  return not (issecretvalue and issecretvalue(v)) and (not canaccessvalue or canaccessvalue(v))
end
function D.Tier(n)
  if not accessible(n) or type(n)~="number" or n<1 or n>160 or n~=math.floor(n) then return nil end
  return math.ceil(n/20)
end
function D.Texture(n)
  local t=D.Tier(n)
  return t and ("Interface\\AddOns\\"..ADDON.."\\Media\\dice\\"..materials[t])
end
function D.Format(n,icon,color)
  local t=D.Tier(n)
  if not t then return "" end
  local v=tostring(n)
  if color then v="|cff"..colors[t]..v.."|r" end
  if icon then v="|T"..D.Texture(n)..":16:16|t "..v end
  return v
end
local formatKey,parser
local function parse(msg)
  if not accessible(msg) or type(msg)~="string" or #msg>300 then return end
  if formatKey~=RANDOM_ROLL_RESULT then
    formatKey=RANDOM_ROLL_RESULT
    parser=BT.RaidPointsSession.DisplayRollParser(formatKey)
  end
  if parser then return parser(msg) end
end
-- Format the complete localized Blizzard string with a marker in the roll slot.
-- Never match a numeric substring (it may occur in a name or in the range).
function D.Decorate(msg,icon,color)
  local name,n,high=parse(msg)
  if not name or not (icon or color) then return nil end
  local fmt=RANDOM_ROLL_RESULT
  local index=0
  local rendered=fmt:gsub("%%(%d?)(%$?)([sd])",function(pos,_,kind)
    index=index+1
    local k=pos~="" and tonumber(pos) or index
    if k==1 then return name elseif k==2 then return D.Format(n,false,color)
    elseif k==3 then return "1" elseif k==4 then return tostring(high) end
    return ""
  end)
  if icon then rendered="|T"..D.Texture(n)..":16:16|t "..rendered end
  return rendered
end
local function filter(_,_,msg,...)
  if not BT.db then return false end
  local ok,v=pcall(D.Decorate,msg,BT.db.diceIcons,BT.db.diceColor)
  if ok and v then return false,v,... end
  return false
end
local frame,tex,label,sub,glow,flash,active
local ink
local pending={}
local function rgb(n)
  local hex=colors[D.Tier(n)]
  return tonumber(hex:sub(1,2),16)/255,tonumber(hex:sub(3,4),16)/255,tonumber(hex:sub(5,6),16)/255
end
-- The die rolls already in the colour of its result: no face or colour
-- changes while it spins. When it lands, a strong flash, and the number
-- appears under it (with the roll + points line when Dad KP were added).
local LAND=.55
-- ---------------------------------------------------------------------------
--  The higher dice (61+) carry an effect once they land:
--   61-80 blue      a small glow
--   81-100 violet   a stronger, breathing glow
--   101-120 orange  fire rising from under the die
--   121-140 gold    holy light: turning rays, a strong halo, motes rising
--   141-160 cyan    a turning galaxy, twinkling stars, shooting stars
-- ---------------------------------------------------------------------------
local FXP="Interface\\AddOns\\"..ADDON.."\\Media\\fx\\"
local fx
local PARTS=28
local function buildFx()
  fx={}
  local function add(layer,file,sub)
    local t=frame:CreateTexture(nil,layer,nil,sub or 0)
    t:SetTexture(file);t:SetBlendMode("ADD");t:SetPoint("CENTER");t:Hide()
    return t
  end
  fx.aura=add("BACKGROUND",FXP.."glow",1)
  fx.rays=add("BACKGROUND","Interface\\Cooldown\\star4",2)
  fx.swirl=add("BACKGROUND","Interface\\AddOns\\"..ADDON.."\\Media\\swirl",2)
  fx.parts={}
  for i=1,PARTS do fx.parts[i]=add("OVERLAY",FXP.."spark",2) end
end
local function seeded(i,k) local x=math.sin(i*12.9898+k*78.233)*43758.5453;return x-math.floor(x) end
local function hideFx()
  if not fx then return end
  fx.aura:Hide();fx.rays:Hide();fx.swirl:Hide()
  for _,p in ipairs(fx.parts) do p:Hide() end
end
local function playFx(tier,age,fade)
  if tier<4 or age<0 then return end
  if not fx then buildFx() end
  -- The pool survives consecutive rolls. Reset star shapes and angles once,
  -- including when a fire or holy roll follows a galaxy.
  if tier>=6 and fx.particleTier~=tier then
    fx.particleTier=tier
    for i,p in ipairs(fx.parts) do
      p:SetTexture(FXP..(tier==8 and i>4 and "star" or "spark"))
      if p.SetRotation then p:SetRotation(tier==8 and i<=4 and -.52 or 0) end
    end
  end
  local a=fade
  local pulse=.5+.5*math.sin(age*5)
  if tier==4 then
    fx.aura:SetVertexColor(.3,.55,1);fx.aura:SetSize(190,190);fx.aura:SetAlpha(.45*a);fx.aura:Show()
  elseif tier==5 then
    fx.aura:SetVertexColor(.7,.3,1);fx.aura:SetSize(230+30*pulse,230+30*pulse);fx.aura:SetAlpha((.6+.3*pulse)*a);fx.aura:Show()
  elseif tier==6 then
    fx.aura:SetVertexColor(1,.45,.1);fx.aura:SetSize(220,220);fx.aura:SetAlpha((.45+.2*math.sin(age*13))*a);fx.aura:Show()
    for i,p in ipairs(fx.parts) do
      local life=.7+seeded(i,1)*.5
      local u=((age+seeded(i,2)*life)%life)/life
      local x=(seeded(i,3)-.5)*90+math.sin(age*6+i)*6*u
      local y=-50+u*130
      local s=(22+seeded(i,4)*14)*(1-u*.7)
      p:ClearAllPoints();p:SetPoint("CENTER",x,y);p:SetSize(s,s*1.4)
      p:SetVertexColor(1,.35+.45*(1-u),.08);p:SetAlpha((1-u)*a);p:Show()
    end
  elseif tier==7 then
    fx.aura:SetVertexColor(1,.85,.4);fx.aura:SetSize(300+40*pulse,300+40*pulse);fx.aura:SetAlpha(.8*a);fx.aura:Show()
    fx.rays:SetVertexColor(1,.9,.55);fx.rays:SetSize(380,380);fx.rays:SetAlpha(.75*a)
    if fx.rays.SetRotation then fx.rays:SetRotation(age*.6) end
    fx.rays:Show()
    for i,p in ipairs(fx.parts) do
      local life=1.4+seeded(i,1)
      local u=((age+seeded(i,2)*life)%life)/life
      local x=(seeded(i,3)-.5)*170
      local y=-70+u*170
      p:ClearAllPoints();p:SetPoint("CENTER",x,y);p:SetSize(10+seeded(i,4)*10,10+seeded(i,4)*10)
      p:SetVertexColor(1,.92,.6);p:SetAlpha(math.sin(u*math.pi)*a);p:Show()
    end
  else
    fx.aura:SetVertexColor(.3,.85,1);fx.aura:SetSize(320,320);fx.aura:SetAlpha(.6*a);fx.aura:Show()
    fx.swirl:SetVertexColor(.45,.7,1);fx.swirl:SetSize(340,340);fx.swirl:SetAlpha(.7*a)
    if fx.swirl.SetRotation then fx.swirl:SetRotation(-age*.9) end
    fx.swirl:Show()
    fx.rays:SetVertexColor(.6,.4,1);fx.rays:SetSize(300,300);fx.rays:SetAlpha(.35*a)
    if fx.rays.SetRotation then fx.rays:SetRotation(age*.4) end
    fx.rays:Show()
    for i,p in ipairs(fx.parts) do
      p:ClearAllPoints()
      if i<=4 then
        -- shooting stars: across and down, each on its own clock
        local life=.9+seeded(i,1)*.6
        local u=((age+seeded(i,2)*life)%life)/life
        local sx,sy=-170+seeded(i,3)*120,120-seeded(i,4)*60
        p:SetPoint("CENTER",sx+u*300,sy-u*170)
        p:SetSize(46,10);p:SetVertexColor(.85,.95,1);p:SetAlpha(math.sin(u*math.pi)*a)
      else
        -- stars all around, twinkling
        local ang,rad=seeded(i,5)*6.283,70+seeded(i,6)*110
        local tw=.5+.5*math.sin(age*(3+seeded(i,7)*5)+i)
        local s=10+seeded(i,8)*16
        p:SetPoint("CENTER",math.cos(ang+age*.15)*rad,math.sin(ang+age*.15)*rad*.8)
        p:SetSize(s*tw+4,s*tw+4);p:SetVertexColor(i%3==0 and .8 or .6,i%3==0 and .6 or .9,1);p:SetAlpha(tw*a)
      end
      p:Show()
    end
  end
end
local function start(r)
  active=r
  frame:SetAlpha(0)
  frame:SetScale(.72)
  tex:SetTexture(D.Texture(r.total))
  glow:SetVertexColor(rgb(r.total));flash:SetVertexColor(rgb(r.total))
  glow:SetAlpha(0);flash:SetAlpha(0)
  label:SetText("");sub:SetText("")
  hideFx()
  r.landed=false
  frame:Show()
  if BT.db.diceSound and PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
    pcall(PlaySound,SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
  end
end
local function update(_,dt)
  local r=active
  if not r then return end
  r.t=r.t+dt
  local t=r.t
  local spin=math.min(1,t/LAND)
  local settle=math.max(0,t-LAND)
  local hold=r.total~=r.base and 2.1 or 1.65
  tex:SetRotation(-6.283185*2*(1-spin)^2)
  frame:SetScale(.72+.28*spin+.10*math.sin(settle*19)*math.exp(-settle*7))
  frame:SetAlpha(math.max(0,math.min(1,t/.10,(hold+.28-t)/.28)))
  if spin>=1 then
    if not r.landed then
      r.landed=true
      ink(r.total)
      if r.total~=r.base then sub:SetText(r.base.." + "..(r.total-r.base).." Dad KP") end
    end
    local f=math.exp(-settle*5)
    flash:SetAlpha(f);flash:SetSize(120+260*f,120+260*f)
    glow:SetAlpha(.35+.5*f)
    -- the high dice's own effect, fading in after the flash and out with the die
    playFx(D.Tier(r.total) or 1,settle,math.min(1,settle/.3)*math.max(0,math.min(1,(hold+.28-t)/.28)))
  end
  if t>=hold+.28 then
    if #pending>0 then start(table.remove(pending,1))
    else hideFx();frame:Hide();active=nil end
  end
end
-- The number on the die: dark ink on the pale poor and common dice, white with
-- a heavy black outline on every coloured one (a coloured number on a die of
-- its own colour could not be read).
ink=function(n)
  local path,size=label:GetFont()
  if D.Tier(n)<=2 then
    if path then label:SetFont(path,size,"") end
    label:SetTextColor(.08,.06,.05);label:SetShadowColor(1,1,1,.55);label:SetShadowOffset(1,-1)
  else
    if path then label:SetFont(path,size,"THICKOUTLINE") end
    label:SetTextColor(1,1,1);label:SetShadowColor(0,0,0,.9);label:SetShadowOffset(2,-2)
  end
  label:SetText(tostring(n))
end
local function prepare()
  if frame or not CreateFrame or not UIParent then return end
  frame=CreateFrame("Frame",nil,UIParent)
  frame:Hide()
  frame:SetSize(120,120);frame:SetPoint("CENTER",UIParent,"CENTER",0,140)
  frame:SetFrameStrata("DIALOG");frame:EnableMouse(false)
  glow=frame:CreateTexture(nil,"BACKGROUND")
  glow:SetTexture("Interface\\Cooldown\\star4")
  glow:SetPoint("CENTER");glow:SetSize(180,180);glow:SetBlendMode("ADD")
  tex=frame:CreateTexture(nil,"ARTWORK");tex:SetAllPoints()
  label=frame:CreateFontString(nil,"OVERLAY","GameFontNormalHuge")
  label:SetPoint("CENTER",0,3);label:SetShadowOffset(2,-2)   -- (on the die's centre face)
  sub=frame:CreateFontString(nil,"OVERLAY","GameFontHighlight")
  sub:SetPoint("TOP",frame,"BOTTOM",0,-4);sub:SetShadowOffset(1,-1)
  -- above the number: it shows through as the flash fades
  flash=frame:CreateTexture(nil,"OVERLAY",nil,7)
  flash:SetTexture("Interface\\Cooldown\\starburst")
  flash:SetPoint("CENTER");flash:SetBlendMode("ADD")
  frame:SetScript("OnUpdate",update)
end
local function animate(a,b,high,other)
  if not D.Tier(a) or not D.Tier(b) then return false end
  prepare()
  if not frame then return false end
  local r={base=a,total=b,high=high or 100,t=0,other=other}
  if active and not active.other then
    if other then return false end
    if #pending>=8 then table.remove(pending,1) end
    pending[#pending+1]=r
  else start(r) end
  return true
end
-- Explicit local preview: does not emit a game roll or synthetic system event.
function D.Preview(base,total)
  if not D.Tier(base) or not D.Tier(total) then return false end
  local ok,shown=pcall(animate,base,total,base>100 and 160 or 100)
  return ok and shown
end
local lastAnimation=-math.huge
local function mine(name)
  if BT.IsMe and BT.IsMe(name) then return true end
  if GetNormalizedRealmName then
    local short,realm=name:match("^(.+)%-([^%-]+)$")
    if realm and realm==GetNormalizedRealmName() then name=short end
  end
  if BT.IsMe and BT.IsMe(name) then return true end
  local me=BT.UnitFullName and BT.UnitFullName("player")
  return accessible(me) and type(me)=="string" and name==me
end
BT.On("PLAYER_LOGIN",function()
  prepare()
  local register=(ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
  if register then pcall(register,"CHAT_MSG_SYSTEM",filter) end
end)
BT.On("CHAT_MSG_SYSTEM",function(_,msg)
  if not BT.db then return end
  local name,n,high=parse(msg)
  if not name then return end
  local self=mine(name)
  if not ((self and BT.db.diceAnimate) or (not self and BT.db.diceOthers)) then return end
  local LR = BT.LootRoll
  if self and high == 100 and LR and LR.WaitForScore and LR.WaitForScore(n) then return end
  local now=GetTime and GetTime() or 0
  if not self and now-lastAnimation<2 then return end
  lastAnimation=now
  pcall(animate,n,n,high,not self)
end)
function D.PersonalScore(base, bonus)
  if BT.db and BT.db.diceAnimate then return D.Preview(base, base + bonus) end
end
function D.ShowResults(candidates,people)
  if not BT.db then return end
  for _,c in ipairs(candidates) do
    local bonus=(c.activated and not c.spent) and c.balance or 0
    local total=c.roll+bonus
    local p=people[c.member]
    if bonus>0 and p and D.Tier(total) then
      if BT.db.diceBonus and DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("[Spoils of War / "..BT.L.dice_provisional.."] "..p.name..": "..c.roll.." + "..bonus.." DKP = "..D.Format(total,BT.db.diceIcons,BT.db.diceColor))
      end
      local LR = BT.LootRoll
      local managed = LR and LR.Round and LR.Round()
      if BT.db.diceAnimate and mine(p.name) and not (managed and managed.scores) then pcall(animate,c.roll,total) end
    end
  end
end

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
local function parse(msg)
  if not accessible(msg) or type(msg)~="string" or #msg>300 then return end
  local p=BT.RaidPointsSession.RollParser(RANDOM_ROLL_RESULT)
  if p then return p(msg) end
end
-- Format the complete localized Blizzard string with a marker in the roll slot.
-- Never match a numeric substring (it may occur in a name or in the range).
function D.Decorate(msg,icon,color)
  local name,n=parse(msg)
  if not name or not (icon or color) then return nil end
  local fmt=RANDOM_ROLL_RESULT
  local index=0
  local rendered=fmt:gsub("%%(%d?)(%$?)([sd])",function(pos,_,kind)
    index=index+1
    local k=pos~="" and tonumber(pos) or index
    if k==1 then return name elseif k==2 then return D.Format(n,false,color)
    elseif k==3 then return "1" elseif k==4 then return "100" end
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
local frame,tex,label,elapsed,from,to
local function animate(a,b)
  if not CreateFrame or not UIParent then return end
  if InCombatLockdown and InCombatLockdown() then return end
  if not D.Tier(a) or not D.Tier(b) then return end
  if not frame then
    frame=CreateFrame("Frame",nil,UIParent)
    frame:SetSize(120,120);frame:SetPoint("CENTER",UIParent,"CENTER",0,140)
    frame:SetFrameStrata("HIGH");frame:EnableMouse(false)
    tex=frame:CreateTexture(nil,"ARTWORK");tex:SetAllPoints()
    label=frame:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
    label:SetPoint("CENTER")
    frame:SetScript("OnUpdate",function(_,dt)
      elapsed=elapsed+dt
      local n
      if elapsed<0.45 then
        n=from; if tex.SetRotation then tex:SetRotation(elapsed*14) end
      else
        if tex.SetRotation then tex:SetRotation(0) end
        n=math.floor(from+(to-from)*math.min(1,(elapsed-0.45)/0.65))
      end
      tex:SetTexture(D.Texture(n));label:SetText(D.Format(n,false,true))
      if elapsed>=1.8 then frame:Hide() end
    end)
  end
  from,to,elapsed=a,b,0
  tex:SetTexture(D.Texture(a));label:SetText(D.Format(a,false,true));frame:Show()
  if BT.db.diceSound and PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
    pcall(PlaySound,SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
  end
end
-- Explicit local preview: does not emit a game roll or synthetic system event.
function D.Preview(base,total)
  if not D.Tier(base) or not D.Tier(total) then return false end
  return pcall(animate,base,total)
end
local lastAnimation=0
local function mine(name)
  local me=BT.UnitFullName and BT.UnitFullName("player")
  return accessible(me) and type(me)=="string" and name==me
end
BT.On("PLAYER_LOGIN",function()
  local register=(ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
  if register then pcall(register,"CHAT_MSG_SYSTEM",filter) end
end)
BT.On("CHAT_MSG_SYSTEM",function(_,msg)
  if not BT.db then return end
  local name,n=parse(msg)
  if not name then return end
  local self=mine(name)
  if not ((self and BT.db.diceAnimate) or (not self and BT.db.diceOthers)) then return end
  local now=GetTime and GetTime() or 0
  if not self and now-lastAnimation<2 then return end
  lastAnimation=now
  pcall(animate,n,n)
end)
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
      if BT.db.diceAnimate and mine(p.name) then pcall(animate,c.roll,total) end
    end
  end
end

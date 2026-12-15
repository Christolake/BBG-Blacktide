local ADDON,BT=...
local T,UI,L=BT.Truco,BT.UI,BT.L
local win,state,board,help,score,status,info,journal,bet,env
local hand,played,tricks,buttons,choices={},{ {},{} },{},{},{}
local selected=1
local gold={.88,.72,.42,1}
local red={.66,.12,.10,1}
local edge={.39,.30,.21,1}
local ink={.16,.09,.06,1}
local stains={{.16,.29,.37},{.18,.34,.22},{.66,.39,.06},{.57,.09,.07}}
local calls={truco="Truco",retruco="Retruco",vale="Vale cuatro",envido="Envido",real="Real envido",falta="Falta envido"}
local function word(k) return calls[k] or L["tr_"..k] end
local function who(p) return p==1 and L.tr_you or L.tr_bot end
local function text(parent,x,y,w,h,font,color)
  local label=UI.Text(parent,BT.Font(font or "GameFontHighlight"))
  label:SetPoint("TOPLEFT",x,-y);label:SetSize(w,h)
  label:SetJustifyH("CENTER");label:SetJustifyV("MIDDLE")
  if color then label:SetTextColor(unpack(color)) end
  return label
end
local function art(parent,path,x,y,size)
  local icon=parent:CreateTexture(nil,"ARTWORK")
  icon:SetTexture(path);icon:SetSize(size,size);icon:SetPoint("CENTER",x,y)
  return icon
end

-- Original suit marks, drawn from strips around the card centre.
local shapes={
  {{0,6,5,25},{0,18,4,4,45},{0,-6,20,3},{0,-11,3,9},{0,-16,5,5,45}},
  {{0,0,6,34,-18},{3,9,10,15,-18},{-1,5,4,11,35},{-4,-11,10,2,-18}},
  {{0,0,23,23,45},{0,0,18,18,0},{0,0,12,12,45,true},{0,0,6,6,45}},
  {{0,14,26,3},{0,8,22,10},{0,2,16,5},{0,-2,10,4},{0,-8,4,12},{0,-15,18,3}},
}
local function card(parent,x,y,big)
  local w,h=big and 112 or 91,big and 132 or 98
  local b=UI.Button(parent,w,h)
  b:SetPoint("TOPLEFT",x,-y)
  b:EnableMouse(big)
  b.back=art(b,BT.Config.icon,0,0,54)
  b.value=text(b,6,4,28,23,"GameFontNormalLarge")
  b.suit=text(b,3,h-24,w-6,19,"GameFontHighlightSmall")
  b.value:SetShadowOffset(0,0);b.suit:SetShadowOffset(0,0)
  b.pips={}
  for i=1,6 do b.pips[i]=b:CreateTexture(nil,"ARTWORK") end
  function b:Paint(c,hidden)
    self:SetShown(c~=nil or hidden==true)
    self.back:SetShown(not c)
    self.value:SetShown(not not c);self.suit:SetShown(not not c)
    self.bgColor=c and {.91,.82,.64,1} or {.22,.035,.035,1}
    self:SetBackdropColor(unpack(self.bgColor))
    self:SetBackdropBorderColor(unpack(edge))
    local suit=c and T.Suit(c)
    if c then
      self.value:SetText(c%20);self.value:SetTextColor(unpack(stains[suit]))
      self.suit:SetText(word(T.suits[suit]));self.suit:SetTextColor(unpack(ink))
    end
    for i,t in ipairs(self.pips) do
      local shape=c and shapes[suit][i]
      t:SetShown(not not shape)
      if shape then
        t:ClearAllPoints();t:SetPoint("CENTER",shape[1],shape[2])
        t:SetSize(shape[3],shape[4]);t:SetRotation(math.rad(shape[5] or 0))
        t:SetColorTexture(unpack(shape[6] and self.bgColor or stains[suit]))
      end
    end
  end
  return b
end

local function focus()
  for i,b in ipairs(choices) do
    b:SetBackdropBorderColor(unpack(i==selected and gold or edge))
    if b.command then b:SetActive(i==selected) end
  end
end
local function refresh()
  local s=state
  score:SetText(("%s    |cffb89a62%d|r     /     15          ·          %s    |cffb89a62%d|r     /     15"):format(
    L.tr_you,s.score[1],L.tr_bot,s.score[2]))
  info:SetText(BT.Lf("tr_hand",s.hand,who(s.mano)))
  bet:SetText(BT.Lf("tr_stake",s.stake))
  local original={unpack(s.hands[1])}
  for _,c in ipairs(s.plays[1]) do original[#original+1]=c end
  env:SetText("Envido    "..T.Envido(original))
  local history={}
  for i=math.max(1,#s.events-6),#s.events do
    local e=s.events[i]
    local label=e.a and BT.Lf("tr_"..e.key,e.a,e.b) or word(e.key)
    local actor=e.p==0 and "" or ((e.p==1 and "|cffb89a62" or "|cffd8423f")..who(e.p).."|r   ")
    history[#history+1]=actor..label
  end
  journal:SetText(table.concat(history,"\n"))
  status:SetText(s.winner and (s.winner==1 and L.tr_won or L.tr_lost)
    or s.done and L.tr_end or s.bid and BT.Lf("tr_reply",word(s.bid.key),s.bid.value) or L.tr_turn)
  for i=1,3 do
    played[2][i]:Paint(s.plays[2][i],not s.done)
    played[1][i]:Paint(s.plays[1][i])
    local p=s.tricks[i]
    tricks[i]:SetText(p==0 and L.tr_draw or p==1 and "|cffb89a62+|r" or p==2 and "|cffd8423f+|r" or "·")
    hand[i]:Paint(s.hands[1][i])
    hand[i]:EnableMouse(false)
    hand[i]:SetAlpha(s.done and .45 or 1)
  end
  choices={}
  for _,b in ipairs(buttons) do b:Hide() end
  local n=0
  for _,key in ipairs(T.Options(s)) do
    local b
    if type(key)=="number" then
      b=hand[key];b:EnableMouse(true)
    else
      n=n+1;b=buttons[n];b:SetLabel(word(key));b:Show()
    end
    b.command=type(key)=="string" and key or false
    b.action=key
    choices[#choices+1]=b
  end
  selected=math.min(selected,#choices)
  focus()
end
local function advance()
  while not state.done and T.Actor(state)==2 do
    assert(T.Step(state,T.Bot(state)))
  end
  selected=1
  refresh()
end
local function choose(b)
  if help:IsShown() then return end
  for _,v in ipairs(choices) do
    if v==b and T.Step(state,b.action) then advance();return end
  end
end
local function ruleText()
  local function suit(i) return word(T.suits[i]) end
  help.body:SetText(L.tr_help.."\n\n|cffb89a62"..
    "1 "..suit(1).."   >   1 "..suit(2).."   >   7 "..suit(1).."   >   7 "..suit(3)..
    "\n3   >   2   >   1 ("..suit(3).." / "..suit(4)..")   >   12   >   11   >   10\n"..
    "7 ("..suit(2).." / "..suit(4)..")   >   6   >   5   >   4|r")
end
local function rules()
  if help:IsShown() then help:Hide();board:Show();return end
  board:Hide();help:Show()
  ruleText()
end
local function build()
  win=UI.Window(ADDON.."TrucoFrame",804,586,"tr_title",{plaqueW=320})
  local root=win.content
  board=CreateFrame("Frame",nil,root);board:SetAllPoints()
  score=text(board,4,0,616,36,"GameFontNormalLarge")
  local rule=UI.Button(root,126,28,"tr_rules",rules)
  rule:SetPoint("TOPRIGHT",-6,-4)
  local mat=UI.Box(board,{.09,.055,.045,1},edge)
  mat:SetPoint("TOPLEFT",4,-43);mat:SetSize(430,280)
  local grain=mat:CreateTexture(nil,"BORDER")
  grain:SetTexture("Interface\\AddOns\\"..ADDON.."\\Media\\bountyBoardWood")
  grain:SetAllPoints();grain:SetAlpha(.26)
  art(mat,BT.Config.icon,0,0,164):SetAlpha(.14)
  local opponent=text(mat,0,4,430,20,"GameFontNormalSmall",gold)
  local player=text(mat,0,256,430,20,"GameFontNormalSmall",gold)
  local function hover(b)
    for j,choice in ipairs(choices) do
      if choice==b then selected=j;focus();return end
    end
  end
  for i=1,3 do
    local x=46+(i-1)*123
    played[2][i]=card(mat,x,26,false)
    played[1][i]=card(mat,x,155,false)
    tricks[i]=text(mat,x,125,91,28,"GameFontNormalLarge")
    hand[i]=card(board,27+(i-1)*136,368,true)
    hand[i]:SetScript("OnClick",choose)
    -- Keep the parchment light under the dark suit marks on mouse-over.
    hand[i]:SetScript("OnEnter",hover)
  end
  local ledger=UI.Box(board,{.09,.065,.075,1},edge)
  ledger:SetPoint("TOPLEFT",446,-43);ledger:SetSize(312,280)
  info=text(ledger,6,8,300,40,"GameFontNormal",gold)
  bet=text(ledger,8,49,145,24)
  env=text(ledger,155,49,150,24)
  local bar=ledger:CreateTexture(nil,"ARTWORK")
  bar:SetColorTexture(unpack(red));bar:SetSize(274,2);bar:SetPoint("TOP",0,-81)
  journal=text(ledger,10,91,292,182,"GameFontHighlightSmall")
  journal:SetJustifyV("TOP");journal:SetSpacing(5)
  status=text(board,4,325,754,39,"GameFontNormalLarge",gold)
  for i=1,6 do
    local b=UI.Button(board,151,39,nil,choose)
    b:SetPoint("TOPLEFT",446+((i-1)%2)*160,-368-math.floor((i-1)/2)*46)
    b:SetScript("OnEnter",hover)
    buttons[i]=b
  end
  help=UI.Box(root,{.08,.06,.075,1},edge)
  help:SetPoint("TOPLEFT",4,-43);help:SetSize(754,457)
  art(help,BT.Config.icon,0,154,102)
  help.body=text(help,40,128,674,295,"GameFontHighlightLarge")
  help.body:SetSpacing(6);help:Hide()
  win.hintFn=function() return L.tr_hint end
  win.ctx.onAction=function(action)
    if action=="ALT" or (action=="BACK" and help:IsShown()) then rules()
    elseif action=="BACK" then win:Hide()
    elseif not help:IsShown() then
      if action=="ACCEPT" then choose(choices[selected])
      elseif action=="LEFT" or action=="RIGHT" or action=="UP" or action=="DOWN" then
        local dir=(action=="LEFT" or action=="UP") and -1 or 1
        selected=(selected-1+dir)%#choices+1
        focus()
      end
    end
  end
  local function labels()
    opponent:SetText(L.tr_bot);player:SetText(L.tr_you)
    if win:IsShown() and state then
      refresh()
      if help:IsShown() then ruleText() end
    end
  end
  labels()
  UI.OnRefresh(labels)
end
function T.Open()
  if not BT.db then return end
  if not win then build() end
  if not state then state=T.New() end
  help:Hide();board:Show()
  advance()
  win:Show();win:Raise()
  return win
end

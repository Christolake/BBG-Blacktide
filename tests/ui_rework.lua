-- UI branch smoke test: execute the real UI, Roleplay and Professions Lua with
-- mock WoW frames. This checks callbacks and displayed data, not game rendering.
date = date or os.date  -- WoW global used by the raider card
local noop=function() end
local frames={}
local methods={}
local vertexAvailable=true
local function make(kind,parent)
  local f=setmetatable({kind=kind,parent=parent,visible=true,w=100,h=16,value="",scripts={}}, {__index=function(t,k) if k=="SetFocused" or k=="glowNative" or k=="padIcons" or k=="padTokens" or k=="btOwnerTab" or k=="padTarget" then return rawget(t,k) end; return methods[k] or noop end})
  frames[#frames+1]=f
  return f
end
function methods:CreateAnimationGroup() return make("AnimationGroup",self) end
function methods:CreateAnimation() return make("Animation",self) end
function methods:CreateTexture(_, layer)
  local tex=make("Texture",self)
  tex.layer=layer
  if not vertexAvailable then tex.SetVertexOffset=false end
  return tex
end
function methods:CreateFontString() return make("FontString",self) end
function methods:SetSize(w,h) self.w,self.h=w,h end
function methods:SetPoint(...) self.point={...}; self.points=rawget(self,"points") or {}; self.points[#self.points+1]=self.point end
function methods:ClearAllPoints() self.points={};self.point=nil end
function methods:SetTexCoord(...) self.texCoord={...} end
function methods:SetVertexOffset(i,x,y)
  local vertices=rawget(self,"vertices") or {}
  vertices[i]={x,y};self.vertices=vertices
end
function methods:SetTexture(texture) self.texture=texture end
function methods:SetVertexColor(...) self.vertexColor={...} end
function methods:SetAllPoints(anchor) self.allPoints=anchor end
function methods:SetWordWrap(wrap) self.wrap=wrap end
function methods:SetHitRectInsets(...) self.hitInsets={...} end
function methods:SetBackdropBorderColor(...) self.borderColor={...} end
function methods:SetWidth(w) self.w=w end
function methods:SetHeight(h) self.h=h end
function methods:GetWidth() return self.w end
function methods:GetHeight() return self.h end
function methods:GetFrameLevel() return rawget(self,"frameLevel") or 1 end
function methods:SetFrameLevel(level) self.frameLevel=level end
function methods:SetScale(scale) self.scale=scale end
function methods:GetParent() return rawget(self,"parent") end
function methods:SetParent(p) self.parent=p end
function methods:SetText(v) self.value=v end
function methods:SetColorTexture(...) self.colorTexture={...} end
function methods:SetTextColor(...) self.textColor={...} end
function methods:GetText() return self.value end
function methods:GetStringHeight() return 70 end
function methods:GetStringWidth() return #(self.value or "") * 7 end
function methods:SetShown(v) self.visible=not not v end
function methods:Hide() self.visible=false end
function methods:Show() self.visible=true end
function methods:IsShown() return self.visible end
function methods:IsVisible() return self.visible and (not rawget(self,"parent") or self.parent:IsVisible()) end
function methods:GetVerticalScrollRange() return 100 end
function methods:GetVerticalScroll() return rawget(self,"scroll") or 0 end
function methods:SetVerticalScroll(v) self.scroll=v end
function methods:SetScript(e,fn) self.scripts[e]=fn end
function methods:HookScript(e,fn) self.scripts[e]=fn end
function methods:SetClipsChildren(v) self.clips=v end
function methods:SetScrollChild(child) self.child=child end
function methods:GetScript(e) return self.scripts[e] end
function methods:Click(btn) if self.scripts.OnClick then self.scripts.OnClick(self,btn or "LeftButton") end end
function methods:GetHighlightTexture() return nil end
function methods:SetFont() return true end
function methods:HasFocus() return false end
function methods:GetTop() return 1 end
function methods:GetCenter() return 0,0 end
function methods:GetEffectiveScale() return 1 end
CreateFrame=function(kind,_,parent) return make(kind,parent) end
STANDARD_TEXT_FONT="font"
SetPortraitTexture=nil
C_Texture=nil
RACE_ICON_TCOORDS=nil
C_Item=nil
C_TradeSkillUI=nil
GameTooltip=nil
CreateColor=function() return {} end
time=os.time
local bounties={{id="a",target="Enemy",class="ROGUE",reason="test",reward=50000,by="Member",posted=1,expires=0},{id="b",target="OtherEnemy",class="MAGE",reason="Second reason",reward=90000,by="Member",posted=1,expires=0}}
local errors={}
local BT={
  db={prof={Member={[171]={ids={101,102},rank=300,max=300,name="Alchemy"}},Other={[171]={ids={101},rank=200,max=300,name="Alchemy"}}},recipes={},notes={},favorites={},favoriteCrafters={},collapsed={}},
  me="Member",roster={Member={online=true,class="MAGE"},Other={online=false,class="ROGUE"}},rosterCount=2,
  L=setmetatable({prof_171="Alchemy"},{__index=function(_,k) return k end}),
  Lf=function(k,...) return k end, On=noop, After=noop, FullName=function(n) return n end,
  Err=function(w,e) errors[#errors+1]=w..": "..tostring(e) end,
  ClassHex=function() return "|cff00ff00" end, SetClassIcon=function() return false end,
  Config={icon="Interface\\AddOns\\Blacktide\\Media\\BlacktideIcon"},
  GuildEmblem=function() return "crest" end,GuildName=function() return "Blacktide" end,
  GamePad={UIActive=function() return false end}, RequestRoster=noop, Comms={On=noop,Broadcast=noop},
  Players={OpenMenu=noop},Bank={OpenBoard=noop},Rivals={Open=noop},
  Bounty={List=function() return {unpack(bounties)} end,Enabled=function() return true end,OnChange=noop,
    Display=function(b) return b.target end,FindUnit=function() return nil end,Date=function() return "date" end,
    Ago=function() return "ago" end,Money=function(m) return tostring(m) end,
    PayerText=function() return "payer" end,State=function() return "active" end,IsActive=function() return true end,
    CanManage=function() return true end,Hunters=function() return {} end,MarkRead=noop,
    RACE_ID={},RACES={},CLASSES={},RaceName=function() return "" end,ClassName=function() return "Rogue" end
  },
  Voyages={Build=function(parent) return make("Frame",parent) end,On=function() return false end,OnChange=noop},
}
C_Spell={GetSpellName=function(id) return "Recipe "..id end}
local function button(label)
  for _,f in ipairs(frames) do
    if f.kind=="Button" and type(rawget(f,"label"))=="table" and (f.label:GetText()==label or rawget(f,"warKey")==label) and f:IsVisible() then return f end
  end
  error("button not found: "..label)
end
local function hasText(needle)
  for _, f in ipairs(frames) do if f.kind=="FontString" and f:IsVisible() and tostring(f:GetText()):find(needle,1,true) then return true end end
  return false
end
local useHorde=arg and arg[1]=="horde"
assert(loadfile("Skins.lua"))("Blacktide",BT)
BT.db.skin=useHorde and "horde" or "blacktide"
BT.db.hordeSkinOptIn=useHorde and true or nil
BT.Skins.Activate(BT.db)
assert(loadfile("Fonts.lua"))("Blacktide",BT)
assert(loadfile("UI.lua"))("Blacktide",BT)
-- #25: independent protected click target, no combat-time changes to
-- its parent/anchors, and a normal window remains movable/closable.
do
  local oldParent, oldCreate, oldCombat, oldDriver = UIParent, CreateFrame, InCombatLockdown, RegisterStateDriver
  local root = make("Frame")
  UIParent = root
  local combat, secureExecution = false, false
  local actions, stateDrivers = {}, {}
  InCombatLockdown = function() return combat end
  local function protectedMutation() assert(not combat or secureExecution, "insecure protected mutation in combat") end
  CreateFrame = function(kind, name, parent, template)
    local f = oldCreate(kind, name, parent)
    if template and template:find("SecureActionButtonTemplate", 1, true) then
      assert(parent == root, "protected frame has a window parent")
      protectedMutation()
      actions[name] = f
      f.attributes = {}
      f.SetAttribute = function(self, key, val) protectedMutation(); self.attributes[key] = val end
      f.SetPoint = function(self, point, relative, ...)
        protectedMutation(); assert(relative == root, "secure target anchored to window")
        methods.SetPoint(self, point, relative, ...)
      end
      for _, m in ipairs({ "ClearAllPoints", "SetSize", "Show", "Hide" }) do
        local impl = methods[m]
        f[m] = function(self, ...) protectedMutation(); return impl(self, ...) end
      end
    end
    return f
  end
  RegisterStateDriver = function(f, key, rule) stateDrivers[f] = { key = key, rule = rule } end
  local panel = make("Frame", root)
  local configured = 0
  local button = BT.UI.SecureButton(panel, 100, 30, "BlacktideIssue25Test", function(action, proxy)
    assert(action ~= proxy and proxy.parent == panel)
    configured = configured + 1
    action:SetAttribute("type", "macro")
  end)
  button.GetLeft = function() return 100 end
  button.GetBottom = function() return 200 end
  local driver
  for _, f in ipairs(frames) do if f.kind == "Frame" and f.scripts.OnUpdate then driver = f end end
  assert(driver, "secure layout update driver missing")
  driver.scripts.OnUpdate(driver)
  local action = assert(actions.BlacktideIssue25Test)
  assert(configured == 1 and action.parent == root and button.parent == panel and action:IsShown())
  assert(action.point[2] == root and action.point[4] == 100 and action.point[5] == 200)
  assert(stateDrivers[action].rule == "[combat] c; n")
  action:SetAttribute("macrotext", "/test")
  -- Execute the registered secure state snippet as the game would.
  combat, secureExecution = true, true
  local snippet = assert(loadstring("return function(self,newstate) " .. action.attributes["_onstate-btcombat"] .. " end"))()
  snippet(action, "c")
  secureExecution = false
  assert(not action:IsShown() and action.attributes.macrotext == "")
  panel:Hide()
  panel:SetPoint("CENTER", root, "CENTER", 20, 20)
  driver.scripts.OnUpdate(driver) -- no protected operations
  local late = BT.UI.SecureButton(panel, 100, 30, "BlacktideIssue25Late", function() end)
  assert(not actions.BlacktideIssue25Late, "no protected control created in combat")
  combat = false
  driver.scripts.OnUpdate(driver)
  assert(not action:IsShown(), "closed window's target stays hidden after combat")
  assert(actions.BlacktideIssue25Late, "deferred control created after combat")
  panel:Show()
  driver.scripts.OnUpdate(driver)
  assert(action:IsShown(), "reopened window regains its secure action")
  button.GetLeft = function() return 120 end
  driver.scripts.OnUpdate(driver)
  assert(action.point[4] == 120, "target follows moved window")
  panel:Hide()
  driver.scripts.OnUpdate(driver)
  UIParent, CreateFrame, InCombatLockdown, RegisterStateDriver = oldParent, oldCreate, oldCombat, oldDriver
end
print("Combat window isolation smoke OK")
-- Pasting a full signed document may enlarge its EditBox, but never the
-- enclosing viewport. Verify scroll-to-caret and clearing its content.
local editor,viewport=BT.UI.ScrollEditBox(make("Frame"),630,116)
assert(viewport.kind=="ScrollFrame" and viewport.child==editor and viewport.clips)
editor:SetText(string.rep("a",2200));editor:SetHeight(650)
editor.scripts.OnTextChanged(editor)
assert(viewport:GetHeight()==116 and viewport:GetWidth()==604 and editor:GetHeight()==650)
editor.scripts.OnCursorChanged(editor,0,-184,1,16)
assert(viewport:GetVerticalScroll()==84)
editor:SetText("");editor.scripts.OnTextChanged(editor)
assert(editor:GetHeight()==116 and viewport:GetVerticalScroll()==0)

local originalDialogs=StaticPopupDialogs
local nativeDialogs={}
StaticPopupDialogs=nativeDialogs
assert(loadfile("Roleplay.lua"))("Blacktide",BT)
assert(StaticPopupDialogs==nativeDialogs and next(nativeDialogs)==nil,"bounty dialog must not register at addon load")
assert(loadfile("Professions.lua"))("Blacktide",BT)
-- Campfire: the Game Pit is available with or without officer tools.
local originalGrid=BT.UI.Grid
local campfire
BT.UI.Grid=function(parent,opt)
  local result=originalGrid(parent,opt)
  if opt.layeredArt then campfire=result end
  return result
end
BT.RealOfficerSelf=function() return true end
BT.ExperimentalVisible=function(feature) return feature=="spoils" or feature=="deeds" or BT.RealOfficerSelf() end
local deedsOpens=0
BT.LoreUI={Open=function() deedsOpens=deedsOpens+1 end}
local board=BT.Roleplay.Build()
do
  UISpecialFrames=UISpecialFrames or {}
  tinsert=table.insert
  local old=UnitGUID
  UnitGUID=function()return "fictional" end
  local before=#frames
  local journal=BT.Roleplay.Personal()
  local fields={}
  for i=before+1,#frames do if frames[i].kind=="EditBox" then fields[#fields+1]=frames[i] end end
  assert(#fields==3)
  fields[1]:SetText("Scout");fields[3]:SetText("Day one")
  journal.ctx.onAction("ACCEPT")
  assert(BT.db.personalJournal.fictional.pages[1].text=="Day one")
  BT.Roleplay.Personal()
  journal.ctx.onAction("NEXT");fields[3]:SetText("Day two")
  journal.ctx.onAction("ACCEPT")
  assert(#BT.db.personalJournal.fictional.pages==2)
  BT.Roleplay.Personal();fields[3]:SetText("Discard");journal.ctx.onAction("BACK")
  assert(BT.db.personalJournal.fictional.pages[2].text=="Day two")
  BT.db.personalJournal=nil;UnitGUID=old
end
do
  local content=make("Frame")
  content:SetSize(useHorde and 740 or 852,482)
  board:SetParent(content)
  board:SetWidth(740)
end
BT.UI.Grid=originalGrid
local campColor="a65c4e"
-- no colour chosen by the officers: the art takes the website's blood red
BT.Network={OwnColor=function() return campColor end,OwnColorChoice=function() return nil end}
do
  local r,g,b=BT.UI.ArtAccent()
  local expected=useHorde and {166,92,78} or {0xb3,0x14,0x1a}
  assert(math.abs(r-expected[1]/255)<.0001 and math.abs(g-expected[2]/255)<.0001 and math.abs(b-expected[3]/255)<.0001,"art follows skin-specific fallback")
end
-- a colour the officers chose: the art follows it
BT.Network.OwnColorChoice=function() return campColor end
local mustersOn, bountyOn, donorsOpens, mustersOpens=true,true,0,0
BT.Voyages.On=function() return mustersOn end
BT.Voyages.UpcomingCount=function() return 2 end
BT.Voyages.Refresh=function() mustersOpens=mustersOpens+1 end
BT.Bounty.Enabled=function() return bountyOn end
BT.Bank.OpenBoard=function() donorsOpens=donorsOpens+1 end
board.OnShowTab()
assert(campfire and #campfire.data==5 and campfire.cols==5 and campfire.maxCards==5)
assert(campfire.frame:GetWidth()==720 and 184+campfire.frame:GetHeight()<=482)
assert(campfire.cards[1].icon:GetWidth()==96 and campfire.cards[1].artAnchor.point[3]==30 and campfire.cards[1].icon.point[3]==0)
local campNames={"bountyBoard","musters","topDonors","gamePit","companyHonors",
  "trainingGrounds","companyChronicles","fieldContracts"}
for i,name in ipairs(campNames) do
  for _,suffix in ipairs({"","Fill"}) do
    local file=assert(io.open("Media/campfire/"..name..suffix..".tga","rb"))
    local header=file:read(18)
    assert(header:byte(3)==2 and header:byte(13)==0 and header:byte(14)==1
      and header:byte(15)==0 and header:byte(16)==1 and header:byte(17)==32)
    local raw=file:read("*a");file:close()
    if suffix=="Fill" then
      local count=0
      for x=1,256*256*4,4 do
        local b,g,r,a=raw:byte(x,x+3)
        assert(b==g and g==r,"Campfire fill must be grayscale")
        if a>0 then count=count+1 end
      end
      assert(count>100 and count<256*256,"Campfire fill has selective alpha")
    end
  end
  if i<=3 then
    local c=campfire.cards[i]
    assert(c.icon.texture:match("campfire\\"..name.."$"))
    assert(c.iconFill.texture:match("campfire\\"..name.."Fill$"))
    assert(c.iconFill.allPoints==c.icon and c.iconFill:IsShown())
    assert(rawget(c.icon,"vertexColor")==nil)
  end
end
campColor="48c7ad";BT.UI.RefreshLabels()
for _,c in ipairs(campfire.cards) do
  assert(math.abs(c.iconFill.vertexColor[2]-(useHorde and 199 or 0x14)/255)<.0001)
  assert(rawget(c.icon,"vertexColor")==nil)
end
board.onAction("ACCEPT")
assert(board.canBack() and board.titleKey=="bounty_board")
assert(board.onBack())
board.onAction("RIGHT");board.onAction("ACCEPT")
assert(board.titleKey=="voy_title" and mustersOpens>0)
assert(board.onBack())
board.onAction("RIGHT");board.onAction("ACCEPT")
assert(donorsOpens==1 and not board.canBack())
campfire.cards[3]:Click();assert(donorsOpens==2)
assert(campfire.cards[4].icon.texture:match("campfire\\companyChronicles$"))
campfire.cards[4]:Click();assert(deedsOpens==1)
do
  UISpecialFrames=UISpecialFrames or {}
  tinsert=table.insert
  assert(loadfile("Truco.lua"))("Blacktide",BT)
  assert(loadfile("TrucoUI.lua"))("Blacktide",BT)
  GetTime = GetTime or function() return 1 end
  do -- the Game Pit (its handlers are tested in tests/game_pit.lua)
    local comms=BT.Comms or {}
    BT.Comms=comms
    local register=comms.On
    comms.On=function() end
    assert(loadfile("GamePit.lua"))("Blacktide",BT)
    assert(loadfile("GamePitDice.lua"))("Blacktide",BT)
    assert(loadfile("GamePitUI.lua"))("Blacktide",BT)
    comms.On=register
  end
  assert(campfire.cards[5].icon.texture:match("gamePit$"))
  campfire.cards[5]:Click()
  local pit=BT.GamePit.OpenWindow()
  assert(pit:IsShown(),"the Game Pit card opens the guild's table games")
  assert(pit:GetParent()==board and board.titleKey=="gp_title" and board.canBack())
  assert(#BT.GamePit.GAMES==5 and BT.GamePit.GAME.bluffhard and BT.GamePit.GAME.deadhand and BT.GamePit.GAME.bluff and not BT.GamePit.GAME.truco,"Both Bluff modes share a lobby entry")
  assert(board.hintFn()==BT.L.gp_hint_lobby and button("tr_games"))
  do -- a Bluff hand on the table: my cards, the round, a raise to answer
    local G=BT.GamePit
    local oldTag=BT.PlayerTag
    BT.PlayerTag=BT.PlayerTag or function(n) return n end
    local oldIsMe=BT.IsMe
    BT.IsMe=BT.IsMe or function(n) return n==BT.me end
    do
      local menu, oldMenu, oldPeers, oldRoster = nil, BT.UI.Menu, G.OnlinePeers, BT.roster
      local oldClass, oldFull, oldInvite = BT.ClassHex, BT.FullName, G.Invite
      local names, invited = {}, nil
      for i=1,30 do names[string.format("Peer%02d",i)]=true end
      BT.roster={}
      BT.ClassHex=function() return "" end
      BT.FullName=function(n) return n end
      G.OnlinePeers=function() return names end
      G.Invite=function(n) invited=n end
      BT.UI.Menu=function(_,items) menu=items end
      G.mine={id="invite",game="bluff",host=BT.me,status="open",players={BT.me},stake=0,goal=1}
      pit.refresh()
      board.onAction("ALT2")
      assert(menu and #menu==31 and menu[30].text=="Peer30","all peers plus cancel, no guild labels")
      menu[30].onClick()
      assert(invited=="Peer30","the last peer can be invited")
      local answer, oldAnswer, oldOpen, opened = nil, G.AnswerInvite, G.OpenWindow
      G.AnswerInvite=function(_,yes) answer=yes; return true end
      G.OpenWindow=function() opened=true end
      local oldNow=BT.Now
      BT.Now=function() return 100 end
      local inv={id="testinvite",host="Visiting Host",game="ttt",at=100}
      G.tables[inv.id]={id=inv.id,game="ttt",host=inv.host,status="open",goal=1,stake=0,n=1,max=2}
      G.invites[inv.id]=inv
      pit.refresh()
      button("gp_inbox (1)"):Click()
      assert(menu[1].text=="gp_switch" and menu[3].text=="gp_later","an open host can review an invitation")
      G.mine=nil
      pit.refresh()
      assert(hasText("Visiting Host") and hasText("gp_seats") and hasText("gp_status_open"),"open table renders all three columns")
      board.onAction("MENU")
      assert(#menu==3 and menu[1].text==BT.L.gp_accept and menu[2].text==BT.L.join_decline)
      menu[2].onClick()
      assert(answer==false and not opened,"decline leaves the current screen alone")
      menu[1].onClick()
      assert(answer and opened,"accept opens the table")
      G.tables[inv.id],G.AnswerInvite,G.OpenWindow=nil,oldAnswer,oldOpen
      G.invites[inv.id],BT.Now=nil,oldNow
      BT.UI.Menu,G.OnlinePeers,BT.roster=oldMenu,oldPeers,oldRoster
      BT.ClassHex,BT.FullName,G.Invite=oldClass,oldFull,oldInvite
    end
    G.mine={id="b1",game="bluff",host=BT.me,status="play",players={BT.me,"Rival"},stake=0,score={3,5},worth=2,turn=1,
      hands={{3,14,20}},cards={7},rounds={1},otherCards=2,hand=4,lastHand={winner=2,points=1,how="fold"}}
    pit.refresh()
    assert(hasText("bf_worth") and hasText("bf_your_turn") and board.hintFn()==BT.L.bf_hint,"Bluff: worth, my turn, its hint")
    G.mine.pending={by=2,to=3,back=2}
    pit.refresh()
    assert(hasText("bf_raised") and button("bf_fold"):IsShown() and button("bf_reraise"):IsShown(),"a raise to answer: Call, Fold, Re-raise")
    G.mine=nil
    pit.refresh()
    assert(hasText("gp_desc_bluff"),"back in the lobby on Bluff, the table's game")
    board.onAction("DOWN")
    assert(hasText("gp_desc_deadhand"))
    G.mine={id="d1",game="deadhand",host=BT.me,status="play",players={BT.me,"Rival"},stake=5000,turn=1,
      hands={{1,23},{26}},goal=3,wins={}}
    pit.refresh()
    assert(button("gp_stand"):IsShown() and board.hintFn()==BT.L.gp_dead_hint)
    local oldSound, oldKit, played = PlaySound, SOUNDKIT, {}
    SOUNDKIT=nil
    PlaySound=function(id) played[#played+1]=id; return true end
    G.mine.status,G.mine.winner="done",BT.me
    pit.refresh()
    pit.refresh()
    assert(#played==1 and played[1]==880,"one short cue per game won: the message of the day banner's")
    G.mine.status="play"
    pit.refresh()
    G.mine.status,G.mine.complete="done",true
    pit.refresh()
    assert(#played==2 and played[2]==878,"quest completed only for the match")
    G.mine.status="play"
    pit.refresh()
    G.mine.status,G.mine.complete,G.mine.winner,G.mine.loser="done",nil,"Rival",BT.me
    pit.refresh()
    assert(#played==3 and played[3]==847,"a lost game: failed quest")
    PlaySound,SOUNDKIT=oldSound,oldKit
    G.mine=nil
    pit.refresh()
    board.onAction("DOWN")
    BT.PlayerTag,BT.IsMe=oldTag,oldIsMe
  end
  assert(hasText("gp_desc_deadhand"))
  for i=1,3 do board.onAction("UP") end
  assert(hasText("gp_desc_highlow"))
  board.onAction("DOWN")
  assert(hasText("gp_desc_ttt"))
  assert(board.onBack() and not pit:IsShown() and not board.canBack())
  local originalMain=BT.Main
  board:Hide()
  BT.Main={OpenTab=function(key) assert(key=="roleplay"); board:Show(); board.OnShowTab() end,
    UpdateTitle=noop,UpdateHint=noop}
  assert(BT.GamePit.OpenWindow()==pit and pit:IsVisible(),"direct open reuses Campfire")
  board.onAction("UP")
  assert(hasText("gp_desc_highlow") and board.onBack())
  BT.Main=originalMain
  assert(board.titleKey=="tab_roleplay" and not rawget(board,"hintFn"))
  local tableFrame=BT.Truco.Open()
  assert(tableFrame:IsShown())
  for _,action in ipairs({"ALT","BACK","RIGHT","LEFT","ACCEPT","BACK"}) do tableFrame.ctx.onAction(action) end
  assert(not tableFrame:IsShown())
  local officer=BT.RealOfficerSelf
  BT.RealOfficerSelf=function() return false end
  BT.Roleplay.RefreshHub()
  assert(#campfire.data==5 and campfire.data[4].key=="deeds")
  campfire.cards[4]:Click();assert(deedsOpens==2)
  campfire.cards[5]:Click();assert(pit:IsShown() and board.onBack())
  BT.RealOfficerSelf=officer
end
mustersOn=false;BT.Roleplay.RefreshHub()
assert(campfire.data[2].dim and campfire.data[2].key=="voyages_soon")
campfire.cards[2]:Click();assert(not board.canBack())
BT.db.voyagesOn=false; bountyOn=false; BT.Roleplay.RefreshHub()
assert(campfire.data[1].dim and campfire.data[2].key=="off")
campfire.cards[1]:Click();assert(not board.canBack())
board.onAction("RTRIG")
assert(donorsOpens==3,"triggers skip disabled modules")
BT.db.voyagesOn=nil;bountyOn=true;BT.Network=nil
BT.Roleplay.RefreshHub()
print("Campfire: public Game Pit, officer tools, live tint, gamepad and mouse OK")
-- Rolled-scroll fields are live data and the portrait is below the painted aperture.
bounties[1].full="Enemy of the Tide"
bounties[1].guild="Stormguard"
bounties[1].level=60
bounties[1].seen="Hillsbrad Foothills"
bounties[1].seenAt=1
local savedUnitLevel,savedU=UnitLevel,BT.U
local ownLevel=55
UnitLevel=function(unit) assert(unit=="player"); return ownLevel end
BT.U=function(fn,...) return fn(...) end
GetQuestDifficultyColor=function(level) assert(level==60); return {r=1,g=0.1,b=0.1} end
BT.Bounty.DisplayLevel=function(b) return b.target=="Enemy" and 60 or nil end
bounties[1].level=-1
BT.Roleplay.OpenBoard()
local rolled
for _,f in ipairs(frames) do
  if type(rawget(f,"paper"))=="table" and f.paper.texture=="Interface\\AddOns\\Blacktide\\Media\\bountyRolledScroll" and rawget(f,"item")==bounties[1] then rolled=f;break end
end
assert(rolled,"rolled scroll list item exists")
assert(not rolled.selMark and not rolled.selParts, "ordinary bounty rows have no sidebar accent")
local function visibleWood()
  local visible={}
  local parent
  for _,f in ipairs(frames) do
    if f.texture=="Interface\\AddOns\\Blacktide\\Media\\bountyBoardDark" and f:IsVisible() then
      parent=parent or f:GetParent()
      assert(f:GetParent()==parent,"only one board background visible")
      visible[#visible+1]=f
    end
  end
  assert(#visible>0,"wood background visible")
  return visible[1],visible
end
local listGrain=visibleWood()
local woodFrame=listGrain:GetParent()
woodFrame:GetScript("OnSizeChanged")(woodFrame,800,400)
local _,tiles=visibleWood()
assert(#tiles==6,"three columns by two rows")
assert(tiles[1]:GetWidth()==320 and tiles[1]:GetHeight()==320)
assert(tiles[1].texCoord[2]==1 and tiles[1].texCoord[4]==1)
assert(tiles[6]:GetWidth()==158 and tiles[6]:GetHeight()==78)
assert(tiles[6].texCoord[2]==158/320 and tiles[6].texCoord[4]==78/320)
woodFrame:GetScript("OnSizeChanged")(woodFrame,200,200)
local _,smaller=visibleWood()
assert(#smaller==1 and smaller[1]==listGrain,"resize reuses tiles and hides excess")
-- the dark Blacktide board: an uncompressed 32-bit 320x320 tile
local woodFile=assert(io.open("Media/bountyBoardDark.tga","rb"))
local woodHeader=woodFile:read(18);woodFile:close()
assert(woodHeader:byte(3)==2 and woodHeader:byte(13)+woodHeader:byte(14)*256==320 and woodHeader:byte(15)+woodHeader:byte(16)*256==320 and woodHeader:byte(17)==32)
assert(rolled.target:GetText():find("Enemy",1,true))
assert(rolled.guild:GetText()=="<Stormguard>")
assert(rolled.seen:GetText()=="Hillsbrad Foothills" and rolled.ago:GetText()=="ago")
assert(rolled.level:GetText()=="60" and rolled.poster:GetText()=="Member • Blacktide")
assert(rolled.level:GetWidth()>=32 and rolled.level.point[1]=="CENTER","level label has room and stays centered on the medallion")
-- Simulate a client font whose outlined digits exceed the badge size.
local savedFont=methods.SetFont
methods.SetFont=function(self,path,size,flags)
  self.fontSize=size
  return savedFont(self,path,size,flags)
end
rolled.level.GetUnboundedStringWidth=function(f) return f.fontSize*2 end
BT.Roleplay.RefreshBoard()
assert(rolled.level:GetText()=="60" and rolled.level.fontSize==8,"wide numeric glyphs shrink rather than ellipsize")
rolled.level.GetUnboundedStringWidth=nil
BT.Roleplay.RefreshBoard()
assert(rolled.level.fontSize==10,"font size resets on recycled rows")
methods.SetFont=savedFont
assert(rolled.level.textColor[1]==1 and rolled.level.textColor[2]==0.1,"numeric skull level uses difficulty color")
local function whiteLevel(fs)
  return fs.textColor and fs.textColor[1]==1 and fs.textColor[2]==1 and fs.textColor[3]==1
end
ownLevel=60
BT.Roleplay.RefreshBoard()
assert(whiteLevel(rolled.level),"same-level target is white even if the difficulty API says red")
assert(rolled.focusFrame.borderColor[4]==0 and rolled.selTex.colorTexture[4]==0,"rolled scroll has no yellow focus rectangle")
assert(rolled.reward:GetText()=="50000")
assert(rolled.paper:GetWidth()==328 and rolled.icon:GetWidth()==46)
assert(hasText("Enemy"),"list target displayed")
assert(hasText("50000"),"list reward displayed")
-- The portrait-independent, untinted open-scroll texture is used in both
-- detail views; each has nine contiguous UV regions and explicit anchors.
local function visibleWarrant()
  for _, f in ipairs(frames) do
    if type(rawget(f,"warrantSlices"))=="table" and f:IsVisible() then return f end
  end
end
local function checkWarrant(f)
  assert(f and #f.warrantSlices==9 and not rawget(f,"pin"))
  local u,v={0,.075,.88,1},{0,.13,.86,1}
  for i,t in ipairs(f.warrantSlices) do
    local row,col=math.floor((i-1)/3)+1,(i-1)%3+1
    assert(t.texture=="Interface\\AddOns\\Blacktide\\Media\\bountyOpenScroll")
    assert(t.texCoord[1]==u[col] and t.texCoord[2]==u[col+1])
    assert(t.texCoord[3]==v[row] and t.texCoord[4]==v[row+1])
    assert(#t.points==2 and t.points[1][1]=="TOPLEFT" and t.points[2][1]=="BOTTOMRIGHT")
    assert(not rawget(t,"vertexColor"),"warrant is not guild-tinted")
  end
  assert(f.warrantSlices[1].points[2][4]==28 and f.warrantSlices[1].points[2][5]==-36)
  assert(f.warrantSlices[9].points[1][4]==-44 and f.warrantSlices[9].points[1][5]==46)
  for _,child in ipairs(frames) do
    if child.kind=="ScrollFrame" and child.parent==f then
      assert(child.clips and child.child and child.child:GetHeight()>1)
      child:GetScript("OnMouseWheel")(child,-1)
      assert(child:GetVerticalScroll()==24)
      return child
    end
  end
  error("warrant has no scrollable text")
end
local previewWarrant=visibleWarrant()
local previewScroller=checkWarrant(previewWarrant)
local function whiteHeader(warrant)
  for _,fs in ipairs(frames) do
    if fs.kind=="FontString" and fs.parent==warrant and fs:GetText()=="60" then return whiteLevel(fs) end
  end
end
assert(whiteHeader(previewWarrant),"same-level target is white in the list preview")
assert(hasText("wanted"),"list parchment uses wanted heading")

do
  local old=BT.GrudgeLink
  local linked=false
  local adopted=0
  BT.GrudgeLink={Imported=function() return linked end,ToggleImport=function() linked=not linked;return linked end,
    MineToAdopt=function() return {{},{}} end,AskAdopt=function() adopted=adopted+1 end,ShowWanted=function() end,
    BoardItems=function() return linked and {{id="gk:dummy#1",gk=true,gkLocal=true,by="Member",payer="Member",
      target="Imported",level=60,reward=1200,status="active",reason="test",posted=1,expires=2}} or {} end}
  local oldMenu,menu=BT.UI.Menu
  BT.UI.Menu=function(_,items) menu=items end
  button("gk_import"):Click()
  assert(#menu==4 and menu[1].text=="gk_import_show" and menu[2].text:find("gk_adopt_item",1,true),"Grudgekeeper menu: show theirs, move mine, wanted")
  menu[1].onClick()
  assert(linked and hasText("Imported"),"local Grudgekeeper import on the bounty board")
  button("gk_stop"):Click()
  assert(menu[1].text=="gk_import_hide")
  menu[1].onClick()
  assert(not linked and not hasText("Imported"),"ending the import removes its cards")
  menu[2].onClick()
  assert(adopted==1,"moving my own orders asks first (AskAdopt)")
  BT.UI.Menu=oldMenu
  BT.GrudgeLink=old
end
board.onAction("DOWN")
assert(hasText("Second reason"),"list focus selects the second preview")
assert(previewScroller:GetVerticalScroll()==0,"selection resets reading position")
board.onAction("UP")
button("bounty_view_grid"):Click()
assert(BT.db.bountyBoardView=="grid" and hasText("Enemy"),"grid displayed")
assert(hasText("|cfffffffflevel_n|r"),"same-level target is white in the grid")
assert(visibleWood()~=listGrain)
button("bounty_view_list"):Click()
assert(BT.db.bountyBoardView=="list" and hasText("Enemy"),"list restored")
assert(visibleWood()==listGrain)
board.onAction("ACCEPT")
assert(board.canBack(),"detail open")
local detailWarrant=visibleWarrant()
assert(detailWarrant~=previewWarrant)
local detailScroller=checkWarrant(detailWarrant)
assert(whiteHeader(detailWarrant),"same-level target is white in the full warrant")
assert(hasText("wanted"),"full parchment uses wanted heading")
assert(hasText("test"),"full detail retains bounty reason")
local money
for _,f in ipairs(frames) do
  if f.kind=="Button" and type(rawget(f,"label"))=="table" and f.label:GetText()=="pay_button" then money=f end
end
assert(money and money.point[1]=="BOTTOMRIGHT" and money.point[2]==-108,"payment button reserves the global Back slot")
BT.Roleplay.RefreshDetail()
assert(detailScroller:GetVerticalScroll()==24,"refresh preserves reading position")
local asset=assert(io.open("Media/bountyOpenScroll.tga","rb"))
local header=asset:read(18);asset:close()
assert(header:byte(3)==2 and header:byte(13)==0 and header:byte(14)==2 and header:byte(15)==0 and header:byte(16)==2 and header:byte(17)==32)
UnitLevel,BT.U=savedUnitLevel,savedU
print("Bounty warrants: both open views, nine slices, fixed palette, scroll wheel, selection reset and asset validation OK")
board.onBack()
assert(hasText("Enemy"),"back to list")
-- The Bounty Board's sections: a sidebar, Rivals' pages inside the board
do
  local seen, host, savedRivals = {}, nil, BT.Rivals
  BT.Rivals = { Open = noop,
    Embed = function(parent) host = make("Frame", parent); host.ctx = { onAction = function(a) seen.action = a end }; return host end,
    Show = function(g) seen.g = g end, Mode = function() return "guilds" end }
  assert(button("bounty_section") and button("rivals_button") and button("unpaid_button"), "the sections in a sidebar")
  assert(button("rivals_news") and button("rivals_grudges") and button("rivals_you"), "... with Grudgekeeper's News, Grudges and You")
  assert(button("tab_roleplay") and button("tab_roleplay"):IsShown(), "the Campfire's sections in a bar along the top")
  assert(button("voy_title") and button("tr_games"), "... the bar has the other Campfire sections")
  button("hunters_button"):Click()
  assert(host and host:IsShown() and seen.g == "hunters", "Slayers opens inside the board")
  assert(not hasText("Enemy"), "the bounties step aside for the section")
  board.onAction("ACCEPT")
  assert(seen.action == "ACCEPT", "the controller drives the section")
  board.onAction("PAGEUP")
  assert(seen.g == "grudges", "the controller steps through the sections (Slayers -> Grudges)")
  board.onBack()
  assert(hasText("Enemy") and not host:IsShown(), "back from a section returns to the bounties")
  button("rivals_news"):Click()
  assert(seen.g == "news" and host:IsShown(), "News opens inside the board")
  button("bounty_board"):Click()
  assert(hasText("Enemy") and not host:IsShown(), "the bar's Bounty Board goes back to the bounties")
  -- the controller: left from the first column to the sidebar, up / down its sections, A back in
  board.onAction("LEFT")
  board.onAction("DOWN")
  assert(host:IsShown() and seen.g == nil, "the D-pad walks the sidebar: Bounties -> Rivals")
  board.onAction("UP"); board.onAction("UP")
  assert(hasText("Enemy") and not host:IsShown(), "... and stops at the top (no going round)")
  board.onAction("ACCEPT")
  board.onAction("DOWN")
  assert(hasText("Enemy"), "A gives the controller back to the bounties")
  -- LT / RT: the Campfire's sections, stopping at the ends
  board.onAction("LTRIG")
  assert(not hasText("Enemy"), "LT: back to the Campfire")
  board.onAction("LTRIG")
  assert(not hasText("Enemy"), "LT at the first section stays")
  board.onAction("RTRIG")
  assert(hasText("Enemy"), "RT: on to the Bounty Board")
  BT.Rivals = savedRivals
end
print("Bounty Board sections: sidebar, Rivals inside, controller and back OK")
-- The real create/edit window uses the same parchment, with the edit controls
-- grouped in the sheet and publish/cancel in a separate footer.
UISpecialFrames=UISpecialFrames or {}
tinsert=table.insert
BT.InGuild=function() return true end
BT.Short=function(v) return v end
BT.Trim=function(v) return (v:gsub("^%s+",""):gsub("%s+$","")) end
BT.U=function() return false end
BT.IsOfficerSelf=function() return false end
BT.Bounty.DECIDE="@decide"
BT.Bounty.GUILDBANK="@bank"
BT.Bounty.DURATIONS={0,1,3,7,14,30}
BT.Bounty.Lookup=function() return nil end
BT.Bounty.ZoneText=function() return "Durotar" end
BT.Bounty.Get=function(id) for _,b in ipairs(bounties) do if b.id==id then return b end end end
local submitted,edited,accepted
BT.Bounty.Save=function(data,id)
  submitted,edited=data,id
  if not accepted then return nil,"bounty_err_reason" end
  return bounties[1]
end
BT.Roleplay.OpenForm(nil,{target="Foe",full="Foe of the Tide",guild="Stormguard",level=60,class="MAGE",reward=123400,seen="Durotar",reason="Test order"})
local f
for _, fr in ipairs(frames) do
  if type(rawget(fr,"sheet"))=="table" and fr:IsVisible() then f=fr;break end
end
assert(f and f:GetWidth()==780 and f:GetHeight()==710)
assert(#f.sheet.warrantSlices==9 and f.sheet.warrantSlices[1].texture=="Interface\\AddOns\\Blacktide\\Media\\bountyOpenScroll")
assert(hasText("form_section_target") and hasText("form_section_order") and hasText("form_section_reward"))
assert(f.reasonViewport.child==f.reason and f.reasonViewport.clips)
assert(f.reasonViewport:GetHeight()==60 and f.draftName:GetText():find("Foe of the Tide",1,true))
assert(f.draftWho:GetText():find("Stormguard",1,true) and f.draftReward:GetText()=="123400")
assert(f.submit.parent.parent==f.content,"action is outside the artwork")
assert(f.gold:GetText()=="12" and f.silver:GetText()=="34")
f.gold:SetText("21"); f.gold:GetScript("OnTextChanged")(f.gold)
assert(f.draftReward:GetText()=="213400" and not submitted,"draft is local only")
f.full:SetText("Foe |Tbad|t");f.full:GetScript("OnTextChanged")(f.full)
assert(f.draftName:GetText():find("||Tbad||t",1,true),"typed markup escaped")
-- All rows fit the scroll, and remain accessible in order by controller.
local rows={}
for _,fr in ipairs(frames) do if fr.parent==f.sheet and type(rawget(fr,"sel"))=="table" then rows[#rows+1]=fr end end
assert(#rows==12 and rows[1].sel:IsShown())
for _,r in ipairs(rows) do assert(-r.point[3]+r:GetHeight()<=539,"field stays above bottom roll") end
for i=1,11 do f.ctx.onAction("DOWN");assert(rows[i+1].sel:IsShown()) end
f.ctx.onAction("RIGHT") -- non-officer skips bank, goes to other
assert(f.payerOther:IsShown())
f.ctx.onAction("RIGHT") -- back to me: "Let an officer decide" is gone
assert(not f.payerOther:IsShown() and f.draftReward:GetText()~="reward_tbd")
f.ctx.onAction("ALT")
assert(submitted.payer~="@decide" and f:IsShown() and f.msg:GetText():find("bounty_err_reason",1,true))
f.ctx.onAction("BACK")
assert(not f:IsShown())
BT.Roleplay.OpenForm("a")
assert(f.title:GetText()=="bounty_form_edit" and f.submit.label:GetText()=="bounty_save")
assert(f.name:GetText()=="Enemy" and f.reason:GetText()=="test")
accepted=true
f.submit:Click()
assert(edited=="a" and submitted.target=="Enemy" and submitted.reason=="test" and submitted.reward==50000)
assert(not f:IsShown())
print("Kill Order form: shared artwork, field geometry, live draft, markup escaping, scrollable reason, payer navigation, validation, cancel and edit submission OK")
bounties = {}
BT.Roleplay.RefreshBoard()
assert(hasText("bounty_empty"),"empty list has an empty state")
board:Hide()
-- The pot's gold is typed in the addon's own prompt, never a StaticPopup
-- (an addon popup taints the gamepad bindings on Forever).
local oldMenu,oldShow,oldPrompt=BT.UI.Menu,StaticPopup_Show,BT.UI.Prompt
local items,opened,contributed,accept
BT.UI.Menu=function(_,entries) items=entries end
BT.UI.Prompt=function(_,fn) accept=fn end
BT.Short=function(n) return n end
BT.BountyPay={Debts=function() return {} end,Back=function(id,amount) contributed={id,amount};return true end}
StaticPopup_Show=function(key) opened=key end
BT.Roleplay.MoneyMenu({id="test-pot",target="Enemy"})
assert(items and items[1].text=="pot_add")
items[1].onClick()
assert(accept and not opened and StaticPopupDialogs==nativeDialogs and next(nativeDialogs)==nil)
accept("10")
assert(contributed[1]=="test-pot" and contributed[2]==100000)
BT.UI.Menu,StaticPopup_Show,BT.UI.Prompt=oldMenu,oldShow,oldPrompt
StaticPopupDialogs=originalDialogs
local workshop=BT.Professions.Build()
workshop.OnShowTab()
assert(hasText("Member") and hasText("Recipe 101"),"artisan recipes shown")
local workshopSearch
for _, f in ipairs(frames) do
  if f.kind=="EditBox" and f:IsVisible() and f:GetWidth()==430 then workshopSearch=f;break end
end
assert(workshopSearch,"Workshop search input found")
local function searchFor(q)
  workshopSearch:SetText(q)
  workshopSearch:GetScript("OnTextChanged")(workshopSearch)
end
searchFor("recipe 102")
assert(hasText("Recipe 102") and not hasText("Recipe 101"),"recipe-only search filters artisan preview")
searchFor("Member")
assert(hasText("Recipe 101") and hasText("Recipe 102"),"artisan name search keeps entire recipe list")
searchFor("")

button("workshop_recipes"):Click()
assert(hasText("Recipe 101") and hasText("Member"),"recipe crafters shown")
workshop.onAction("RIGHT")
workshop.onAction("DOWN")
assert(hasText("Recipe 102"),"second recipe displayed")
assert(#errors==0,table.concat(errors,"\n"))
do
  local savedNow,savedIdentity,oldCreate=BT.Now,BT.Identity,CreateFrame
  local tip,board,detail,recipes,editor
  CreateFrame=function(kind,name,...)
    local f=oldCreate(kind,name,...)
    if name=="BlacktideCraftingOrders" then board=f
    elseif name=="BlacktideOrderEditor" then editor=f
    elseif name=="BlacktideRecipesFrame" then recipes=f
    elseif name=="BlacktideRecipeFrame" then detail=f
    elseif name=="BlacktideWorkshopTooltip" then f.SetHyperlink=function(_,v) tip=v end end
    return f
  end
  GameTooltip={SetOwner=noop,Hide=noop,SetHyperlink=function(_,v) tip=v end}
  BT.Now=function() return 1900000000 end
  BT.Identity=function() return "Fixture" end
  BT.db.recipes[102]={out=234,r="567:1"}
  workshop.onAction("ACCEPT")
  assert(detail and tip=="item:234","controller opens recipe item tooltip")
  detail.tip:SetSize(258,190)
  detail:GetScript("OnUpdate")(detail,.2)
  assert(detail:GetWidth()==274 and detail.icon.point[1]=="TOP","compact detail fits actual tooltip")
  detail.ctx.onAction("DOWN");detail.ctx.onAction("DOWN");detail.ctx.onAction("ACCEPT")
  assert(tip=="item:567","reagent preview")
  detail:Hide()
  assert(BT.UI.ActiveSearch(workshop).edit==workshopSearch)
  button("workshop_artisans"):Click()
  workshop.onAction("ACCEPT")
  assert(recipes and recipes:IsShown() and recipes:GetParent()==workshop)
  local side=BT.UI.ActiveSearch(workshop)
  assert(side and side.edit~=workshopSearch)
  workshop.onAction("ACCEPT")
  assert(detail:IsShown() and not recipes:IsShown() and not BT.UI.ActiveSearch(workshop))
  local function press(...) for _,action in ipairs({...}) do workshop.onAction(action) end end
  press("ACCEPT","RIGHT","ACCEPT","DOWN","DOWN","DOWN","ACCEPT","BACK")
  assert(editor:IsShown() and editor.list.sel==1 and detail.draft.qty==3,"quantity preserved on back")
  press("DOWN","ACCEPT","DOWN","DOWN","RIGHT","ACCEPT","DOWN","DOWN","DOWN","DOWN","DOWN","ACCEPT","BACK")
  assert(editor:IsShown() and editor.list.sel==4 and detail.draft.pct==6 and detail.draft.mats=="artisan","tip preserved on back")
  press("BACK")
  assert(detail:IsShown() and not editor:IsShown(),"draft back to item")
  press("ACCEPT")
  assert(editor:IsShown() and detail.draft.qty==3 and detail.draft.pct==6,"reopen draft on same item")
  press("BACK")
  assert(workshop.onBack() and recipes:IsShown() and BT.UI.ActiveSearch(workshop)==side)
  assert(workshop.onBack() and BT.UI.ActiveSearch(workshop).edit==workshopSearch)
  assert(BT.Professions.Orders.Post(102,3,204,"artisan"))
  button("order_title"):Click()
  assert(board and board:IsShown() and hasText("order_open"),"order board")
  local savedDate=date
  date=function() return "12/12" end
  press("ACCEPT","ACCEPT","BACK")
  assert(editor:IsShown() and hasText("order_cancel"),"cancel dialog back to order")
  press("ACCEPT","ACCEPT")
  assert(board:IsShown() and hasText("order_empty") and not hasText("order_cancelled"),"cancelled order disappears")
  press("ALT2","BACK")
  assert(board:IsShown(),"recipe picker back to board")
  date=savedDate
  board:Hide()
  BT.Now,BT.Identity,CreateFrame,GameTooltip=savedNow,savedIdentity,oldCreate,nil
  BT.db.recipes[102],BT.db.craftingOrders=nil,nil
end
-- War Council: actual hub, all eight approved images, floating geometry,
-- tooltip, keyboard/gamepad movement, mouse activation and return to hub.
workshop:Hide()
local openedHub, grid, openedView
local realGrid=BT.UI.Grid
BT.UI.Grid=function(parent,opt)
  grid=realGrid(parent,opt)
  return grid
end
local function viewFrame(parent)
  local f=make("Frame",parent); f.onAction=noop; return f
end
BT.Recruit={Count=function() return 2 end,OnChange=noop}
BT.Ranks={CrewSummary=function()return "Roster" end,RulesSummary=function()return "Rules" end,
  BuildCrew=viewFrame,BuildRules=viewFrame,BuildStats=viewFrame,
  CrewAction=function() return false end,
  ResetCrewZone=noop,RefreshCrew=noop,RefreshRules=noop,RefreshStats=noop,
  CrewZone=function()return "list" end,OnChange=noop}
BT.Settings={BuildAnnounce=function()return viewFrame(nil) end,ShowSection=function(v)openedView=v end}
BT.Intelligence={Build=viewFrame,CanView=function()return true end,RequestHistory=noop}
BT.Handbook={Pending=function()return {{entry="one",text="First task"}} end,PendingCount=function()return 1 end,Open=function(fromHub)openedHub=fromHub end,BuildOfficer=viewFrame}
BT.AddonUsers=function()return 1,2 end
BT.Bank.Summary=function() return "Bank" end
BT.IsOfficerSelf=function()return true end
BT.db.joinReq={One={t=1},Two={t=2}}
assert(loadfile("Quarterdeck.lua"))("Blacktide",BT)
local selectedColor="a65c4e"
local connected, officerOnline = true, true
BT.Network={OwnColor=function() return selectedColor end,OwnColorChoice=function() return selectedColor end,
  CompanyChatStatus=function()
    if connected then return "joined", "unknown", "self", "idle" end
    return "unlinked", "unknown", "unknown", "unknown"
  end}
local savedRelay = BT.ChatRelay
BT.ChatRelay = {
  State = function() return connected and "active" or "unavailable" end,
  OfficerOnline = function() return officerOnline end,
}
local realBuildChatStatus=BT.Quarterdeck.BuildChatStatus   -- (the shared Company chat strip, kept for a later test)
do
  local checked=false
  BT.UI.Menu("Ranks",{{text="Rank",keepOpen=true,isChecked=function() return checked end,
    onClick=function() checked=not checked end}})
  local row
  for _,frame in ipairs(frames) do if rawget(frame,"menuCheck") then row=frame;break end end
  assert(row and not row.menuCheck.mark:IsShown())
  row:Click()
  assert(checked and row.menuCheck.mark:IsShown())
  row:Click()
  assert(not checked and not row.menuCheck.mark:IsShown())
  BT.UI.Menu("Other",{{text="Done"}})
  assert(not row.menuCheck:IsShown() and row.cols[1]:IsShown())
  BT.UI.CloseMenu()
end
local council=BT.Quarterdeck.Build()
council.OnShowTab()
local statusTexts = {}
local statusDots = {}
for _, frame in ipairs(frames) do
  if frame.kind=="FontString" and frame.parent and frame.parent.parent==council then
    statusTexts[frame:GetText() or ""]=true
    if frame:GetText()=="•" then statusDots[#statusDots+1]=frame end
  end
end
assert(statusTexts.company_status_joined and statusTexts.company_status_unknown
  and statusTexts.company_status_self and statusTexts.company_status_idle)
assert(#statusDots==5 and statusDots[1].textColor[1]==0.38 and statusDots[2].textColor[1]==1)
officerOnline=false
statusDots[1].parent.scripts.OnUpdate(nil, 2)
assert(statusDots[1].textColor[1]==1 and statusDots[5].textColor[1]==1)
connected=false
statusDots[1].parent.scripts.OnUpdate(nil, 2)
for _, dot in ipairs(statusDots) do assert(dot.textColor[1]==0.95) end
connected=true
BT.Network.CompanyChatRoles=function() return "Hack Hellfury", nil end
statusDots[1].parent.scripts.OnUpdate(nil, 2)
local relayNamed, selfShown
for _, frame in ipairs(frames) do
  if frame.kind=="FontString" and frame.parent==statusDots[1].parent then
    if frame:GetText()=="Hack Hellfury" then relayNamed=true end
    if frame:GetText()=="company_status_self" then selfShown=true end
  end
end
assert(relayNamed and not selfShown, "the status strip names the relay instead of This client")
BT.Network.CompanyChatRoles=nil
BT.ChatRelay=savedRelay
local savedMain=BT.Main
local joins,bookCount
BT.Main={SetCouncilAlerts=function(j,b) joins,bookCount=j,b end}
BT.Quarterdeck.UpdateAlert()
assert(joins==0 and bookCount==1,"legacy applications no longer raise notices")
local oldRecruit,oldPending,oldTasks,oldRequests=BT.Recruit.Count,BT.Handbook.PendingCount,BT.Handbook.Pending,BT.db.joinReq
BT.Recruit.Count=function() return 0 end
BT.db.joinReq={}
local tasks={{entry="one",text="First task"},{entry="two",text="Second task"}}
BT.Handbook.Pending=function() return tasks end
BT.Handbook.PendingCount=function() return #tasks end
BT.Quarterdeck.UpdateAlert()
assert(joins==0 and bookCount==2,"Handbook alone alerts")
BT.db.councilBookNotices=false
BT.Quarterdeck.UpdateAlert()
assert(joins==0 and bookCount==0)
assert(BT.Handbook.PendingCount()==2,"muting does not change tasks")
BT.db.councilBookNotices=true
BT.Quarterdeck.UpdateAlert()
assert(bookCount==2)
BT.Quarterdeck.DismissNotice("handbook")
assert(bookCount==0 and BT.Handbook.PendingCount()==2)
BT.Quarterdeck.UpdateAlert()
assert(bookCount==0,"dismissal survives polling")
tasks[#tasks+1]={entry="three",text="New task"}
BT.Quarterdeck.UpdateAlert()
assert(bookCount==1,"new task alerts after dismissal")
BT.IsOfficerSelf=function() return false end
BT.Quarterdeck.UpdateAlert()
assert(joins==0 and bookCount==0,"no officer alerts for members")
BT.IsOfficerSelf=function() return true end
BT.Recruit.Count,BT.Handbook.PendingCount,BT.Handbook.Pending,BT.db.joinReq=oldRecruit,oldPending,oldTasks,oldRequests
BT.db.councilDismissed={}
BT.Quarterdeck.UpdateAlert()
BT.Main=savedMain
if useHorde then
assert(#grid.data==8 and grid.cols==4 and grid.frame:GetWidth()==732 and grid.frame:GetHeight()==414)
local gridTop=-grid.frame.point[3]
assert(grid.gapY>=grid.artOverhang and gridTop-grid.artOverhang>=36 and gridTop+grid.frame:GetHeight()<=482)
assert(grid.cards[1].icon:GetWidth()==108 and grid.cards[1].artAnchor.point[3]==30 and grid.cards[1].icon.point[3]==0)
assert(grid.cards[1].hitInsets[3]==-30 and grid.cards[5].point[3]==-225)
local filenames={"warHorn","rankRoster","rankRegulations","guildLedger","warchiefsTent","coffers","companyIntelligence","officersHandbook"}
for i,name in ipairs(filenames) do
  local card=grid.cards[i]
  local suffix=(i==5 or i==8) and "Heraldry" or ""
  assert(card.icon.texture:match("warCouncil\\"..name..suffix.."$"))
  assert(card.iconFill.texture:match("warCouncil\\"..name..suffix.."Fill$"))
  assert(card.iconFill.allPoints==card.icon and card.iconFill:IsShown())
  assert(rawget(card.icon,"vertexColor")==nil,"base artwork must not be tinted")
  assert(math.abs(card.iconFill.vertexColor[1]-166/255)<0.0001)
  assert(card.title.wrap and card.desc.wrap and card.title:GetHeight()==30 and card.desc:GetHeight()==28)
  assert(card.sub.wrap and card.sub:GetHeight()==37)
  local asset=assert(io.open("Media/quarterdeck/warCouncil/"..name..suffix..".tga","rb"))
  local h=asset:read(18)
  assert(h:byte(3)==2 and h:byte(13)==0 and h:byte(14)==1 and h:byte(15)==0 and h:byte(16)==1 and h:byte(17)==32)
  asset:close()
  local fill=assert(io.open("Media/quarterdeck/warCouncil/"..name..suffix.."Fill.tga","rb"))
  local fh=fill:read(18)
  assert(fh:byte(3)==2 and fh:byte(13)==0 and fh:byte(14)==1 and fh:byte(15)==0 and fh:byte(16)==1 and fh:byte(17)==32)
  local raw=fill:read("*a");fill:close()
  local colored,clear=0,0
  for offset=1,256*256*4,4 do
    local blue,green,red,alpha=raw:byte(offset,offset+3)
    assert(blue==green and green==red,"fill must be neutral grayscale")
    if alpha>0 then colored=colored+1 else clear=clear+1 end
  end
  assert(colored>100 and clear>100,"selective alpha, not a whole-icon tint")
end
selectedColor="48c7ad"
BT.UI.RefreshLabels()
for _, card in ipairs(grid.cards) do
  local tint=card.iconFill.vertexColor
  assert(math.abs(tint[1]-72/255)<0.0001 and math.abs(tint[2]-199/255)<0.0001 and math.abs(tint[3]-173/255)<0.0001)
  assert(rawget(card.icon,"vertexColor")==nil)
end
selectedColor="invalid"
BT.UI.RefreshLabels()
assert(math.abs(grid.cards[1].iconFill.vertexColor[1]-(useHorde and 166 or 0xb3)/255)<0.0001,"an unreadable colour falls back to the skin default")
-- The live pilot uses only the player's own tabard, or the original
-- Blacktide crest as a local visual fallback. Valid atlas style/color = registered
-- book quad plus three shared-boundary cloth strips with subpixel contours.
assert(grid.cards[5].artHeraldry[21].texture:match("blacktideHeraldry$") and grid.cards[8].artHeraldry[7]:IsShown())
local tabard={style=37,ec="d5f5ff"}
BT.Plates={MyTabard=function() return tabard end}
BT.UI.RefreshLabels()
local tent,book=grid.cards[5].artHeraldry,grid.cards[8].artHeraldry
assert(#tent==21 and #book==7)
assert(tent[21]:IsShown() and book[7]:IsShown())
assert(tent[19].texCoord[2]==tent[20].texCoord[1] and tent[20].texCoord[2]==tent[21].texCoord[1])
assert(tent[19].vertices[1] and book[7].vertices[4])
assert(book[7].texture:match("GuildEmblemsLG_01$"))
assert(math.abs(book[7].vertexColor[1]-213/255*.91)<.0001)
assert(book[2].vertexColor[1]==.10)
local prev=book[7].texCoord[1]
tabard={style=55,ec="101010"}
BT.UI.RefreshLabels()
assert(book[7].texCoord[1]~=prev and book[2].vertexColor[1]==.83,"contrasting edge")
assert(grid.cards[5].artHeraldry==tent and grid.cards[8].artHeraldry==book,"no texture churn")
tabard={style=256,ec="ffffff"}
BT.UI.RefreshLabels()
assert(tent[21]:IsShown() and book[7]:IsShown() and book[7].texture:match("blacktideHeraldry$"))
tabard={style=2,ec="oops"}
BT.UI.RefreshLabels()
assert(book[7]:IsShown() and book[7].texture:match("blacktideHeraldry$"))
BT.Plates.MyTabard=function() error("no tabard API") end
BT.UI.RefreshLabels()
assert(book[7]:IsShown() and book[7].texture:match("blacktideHeraldry$"))
BT.Plates=nil
assert(grid.data[5].alert==0 and grid.data[8].alert==1,"retired recruitment badge absent; Handbook badge retained")
assert(grid.cards[8].alertSwirl[1].tex:IsShown())
assert(grid.cards[8].alertSwirl[1].tex.parent==grid.cards[8].artAnchor)
BT.Quarterdeck.DismissNotice("handbook")
assert(not grid.cards[8].alertSwirl[1].tex:IsShown() and grid.data[8].alert==0)
BT.db.councilDismissed={}
BT.Quarterdeck.UpdateAlert()
assert(grid.cards[8].alertSwirl[1].tex:IsShown())
local tooltipOwner,tooltipText
GameTooltip={SetOwner=function(_,owner)tooltipOwner=owner end,SetText=function(_,v)tooltipText=v end,
  AddLine=noop,Show=noop,IsOwned=function(_,owner)return tooltipOwner==owner end,Hide=function()tooltipOwner=nil end}
local function finishMotion()
  local tick=grid.frame.scripts.OnUpdate
  if tick then tick(grid.frame,0.15) end
  assert(not grid.frame.scripts.OnUpdate,"animation stops when at rest")
end
finishMotion()
assert(grid.cards[1].visual.scale==1.03 and grid.cards[1].visual.point[5]*1.03==4)
assert(grid.cards[1].hl.layer=="BORDER" and grid.cards[1].icon.layer=="ARTWORK")
assert(grid.cards[1].icon.parent==grid.cards[1].visual)
assert(grid.cards[1].title.parent==grid.cards[1] and grid.cards[1].desc.parent==grid.cards[1] and grid.cards[1].sub.parent==grid.cards[1])
assert(grid.cards[1].title.point[2]==grid.cards[1].artAnchor and grid.cards[1].hl.parent==grid.cards[1])
assert(grid.cards[1].visual.parent==grid.cards[1].artAnchor)
grid.cards[2].scripts.OnEnter()
local tick=grid.frame.scripts.OnUpdate
tick(grid.frame,0.075)
assert(grid.cards[2].visual.scale>1 and grid.cards[2].visual.scale<1.03)
finishMotion()
assert(grid.cards[2].visual.scale==1.03 and grid.cards[1].visual.scale==1)
assert(grid.cards[2].hl:IsShown() and grid.cards[2].visual.frameLevel>grid.cards[1].visual.frameLevel)
grid.cards[2].scripts.OnLeave()
finishMotion()
assert(grid.cards[2].visual.scale==1 and not grid.cards[2].hl:IsShown())
grid.cards[1].scripts.OnEnter()
assert(tooltipOwner==grid.cards[1] and tooltipText==grid.data[1].title)
grid.cards[1].scripts.OnLeave()
assert(tooltipOwner==nil)
GameTooltip=nil
council.onAction("RIGHT");council.onAction("RIGHT");council.onAction("RIGHT");council.onAction("RIGHT")
assert(grid.sel==4,"no row wrapping")
council.onAction("DOWN");assert(grid.sel==8)
council.onAction("ACCEPT");assert(openedHub and not council.canBack(),"Handbook opens from gamepad")
grid.cards[1]:Click()
assert(openedView=="announce" and council.canBack() and grid.sel==1)
local oldFocus=GetCurrentKeyBoardFocus
GetCurrentKeyBoardFocus=nil
assert(council.onBack() and not council.canBack())
GetCurrentKeyBoardFocus=oldFocus
for i,key in pairs({[2]="crew",[3]="rules",[4]="stats",[5]="guild",[6]="bank",[7]="intel"}) do
  grid.cards[i]:Click()
  assert(council.titleKey=="qd_"..key and council.canBack())
  council.OnShowTab()
  local oldFocus=GetCurrentKeyBoardFocus;GetCurrentKeyBoardFocus=nil
  assert(council.onBack());GetCurrentKeyBoardFocus=oldFocus
end
else
  for _,name in ipairs({"tank","dps","heal","hybrid"}) do
    local f=assert(io.open("Media/roles/minimal/"..name..".tga","rb"))
    local h=f:read(18);local raw=f:read("*a");f:close()
    assert(h:byte(3)==2 and h:byte(13)==64 and h:byte(15)==64 and h:byte(17)==32)
    assert(#raw>=64*64*4)
  end
  -- Build the real embedded Handbook as well, not just the council mock.
  BT.HasSisterGuild=function() return false end
  BT.Links={IsAltGuild=function() return false end,MyChars=function() return {} end}
  BT.Bank.Available=function() return false end
  local mockHandbook=BT.Handbook
  assert(loadfile("Handbook.lua"))("Blacktide",BT)
  local handbook=BT.Handbook.BuildOfficer(make("Frame"))
  assert(not handbook:IsShown() and type(handbook.onAction)=="function")
  handbook:Show();handbook.Refresh();handbook.onAction("DOWN")
  assert(hasText("hb_s_pending"))
  handbook:Hide()
  BT.Handbook=mockHandbook
  local menu=council.councilMenu
  assert(#menu.data==8 and menu.frame:GetWidth()==224 and openedView=="announce")
  assert(council.titleKey=="qd_announce" and not council.canBack())
  assert(menu.rows[1].selTex:IsShown() and menu.rows[1].selMark:IsShown())
  local menuRoot=menu.frame:GetParent():GetParent()
  assert(menuRoot==council and council.padTarget==menu.rows[1])
  assert(menu.rows[1].icon.texture:match("minimal\\announce$"))
  local right
  for _,f in ipairs(frames) do
    if f.parent==council and f~=menu.frame:GetParent() then right=f; break end
  end
  assert(right)
  BT.UI.PadPoint(right)
  assert(council.padTarget==menu.rows[1],"right-pane refresh cannot steal left focus")
  assert(menu.rows[1].selTex.colorTexture[1]==0x1c/255 and menu.rows[1].selMark.colorTexture[1]==0xb3/255)
  assert(menu.rows[1].cols[1].textColor[1]==0xd8/255)
  assert(menu.rows[1].cols[1].point[2]==45 and menu.rows[1].icon.point[2]==9)
  assert(#menu.rows[1].selParts==5)
  local ordinary=BT.UI.VList(make("Frame"),{rows=1,cols={{x=4,w=100}}})
  ordinary:SetData({{name="row"}})
  assert(ordinary.rows[1].selTex:IsShown() and not ordinary.rows[1].selMark and not ordinary.rows[1].selParts)
  for _,t in ipairs(menu.rows[1].selParts) do assert(t:IsShown()) end
  for _,t in ipairs(menu.rows[2].selParts) do assert(not t:IsShown()) end
  assert(not menu.rows[2].selTex:IsShown() and not menu.rows[2].selMark:IsShown() and menu.rows[2].bg.colorTexture[4]==0)
  assert(menu.rows[2].cols[1].textColor[1]==0x97/255)
  council.onAction("DOWN")
  assert(council.titleKey=="qd_crew")
  council.onAction("RIGHT")
  assert(council.canBack())
  assert(council.padTarget~=menu.rows[2])
  local rightTarget=council.padTarget
  BT.UI.PadPoint(menu.rows[2])
  assert(council.padTarget==rightTarget,"left-pane refresh cannot steal right focus")
  assert(menu.rows[2].selMark:IsShown() and menu.rows[2].selTex:IsShown(), "active section remains selected while content has focus")
  council.onAction("LEFT")
  assert(not council.canBack())
  assert(council.padTarget==menu.rows[2],"Back restores the left cursor")
  council.onAction("ACCEPT")
  assert(council.onBack() and not council.canBack(),"B also returns to the menu")
  for i,key in ipairs({"announce","crew","rules","stats","guild","bank","intel","handbook"}) do
    menu.rows[i]:Click()
    assert(council.titleKey=="qd_"..key and menu.rows[i].selMark:IsShown())
  end
end
-- Rank selection uses the same picker for mouse and controller activation.
do
  local oldCount, oldName=GuildControlGetNumRanks, GuildControlGetRankName
  GuildControlGetNumRanks, GuildControlGetRankName=nil,nil
  local rankBT=setmetatable({
    db={}, me="Officer", Links=false, On=noop,
    UI=setmetatable({
      SecureButton=function(parent,w,h) return BT.UI.Button(parent,w,h) end,
    }, {__index=BT.UI}),
    roster={
      Officer={name="Officer",rankIndex=1,rank="Officer",note="",onote=""},
      Veteran={name="Veteran",rankIndex=2,rank="Veteran",note="",onote=""},
      Recruit={name="Recruit",rankIndex=3,rank="Recruit",note="",onote=""},
    },
    HasAddon=function() return false end, MemberDays=noop,
  }, {__index=BT})
  assert(loadfile("Ranks.lua"))("Blacktide",rankBT)
  local rankPanel=rankBT.Ranks.BuildCrew()
  rankPanel:Show()
  rankBT.Ranks.RefreshCrew()
  local rankButton
  for _, f in ipairs(frames) do
    local label=rawget(f,"label")
    if f.parent==rankPanel and label and label:GetText()=="rk_pick_rank  ..." then rankButton=f end
  end
  assert(rankButton)
  local oldMenu, items=BT.UI.Menu
  BT.UI.Menu=function(title, options) assert(title=="rk_pick_rank"); items=options end
  assert(not rankBT.Ranks.CrewAction("LEFT") and not rankBT.Ranks.CrewAction("RIGHT"))
  rankButton:Click()
  assert(#items==3 and items[1].text=="Veteran" and items[2].text=="Recruit" and items[3].text:find("rk_expel",1,true),"ranks, then expel last")
  items[2].onClick()
  assert(rankButton.label:GetText()=="Recruit  ..." and #rankBT.Ranks.queue==0)
  items=nil
  rankBT.Ranks.CrewAction("PAGEDOWN")
  rankBT.Ranks.CrewAction("DOWN")
  assert(rankBT.Ranks.CrewZone()=="bar")
  rankBT.Ranks.CrewAction("ACCEPT")
  assert(items and items[1].text=="Veteran")
  items[1].onClick()
  assert(rankButton.label:GetText()=="Veteran  ..." and not rankBT.Ranks.CrewAction("LEFT"))
  assert(rankBT.Ranks.CrewAction("RIGHT") and rankBT.Ranks.CrewAction("LEFT"))
  BT.UI.Menu=oldMenu
  GuildControlGetNumRanks, GuildControlGetRankName=oldCount,oldName
  rankPanel:Hide()
end
-- Company Intelligence is real, not the stub used for the hub tests above.
do
  local saved={}
  local keys={"Intelligence","Now","RealOfficerSelf","SameGuild","Identity","HasSisterGuild","IsSisterGuild"}
  for _,k in ipairs(keys) do saved[k]=BT[k] end
  local guilds=BT.Config.guilds
  local uiActive=BT.GamePad.UIActive
  BT.GamePad.UIActive=function() return true end
  BT.Config.guilds={own={displayName="Blacktide"},sister={displayName="Sister"}}
  BT.Now=function() return 1700000000 end
  BT.RealOfficerSelf=function() return true end
  BT.SameGuild=function(a,b) return a==b end
  BT.Identity=function(g) return g end
  BT.HasSisterGuild=function() return true end
  BT.IsSisterGuild=function(g) return g=="Sister" end
  assert(loadfile("CompanyIntelligence.lua"))("Blacktide",BT)
  local intel=BT.Intelligence
  local synced=0
  intel.RequestHistory=function() synced=synced+1 end
  local root=make("Frame")
  local v=intel.Build(root)
  v:SetSize(520,482)
  v:GetScript("OnSizeChanged")(v)
  v:Refresh(); v:SetPadActive(true)
  local scope=root.padTarget
  assert(scope:GetWidth()<250)
  v.onAction("RIGHT")
  local period=root.padTarget
  assert(period~=scope and period:GetWidth()<135+10)
  v.onAction("ACCEPT")
  v.onAction("RIGHT")
  local sync=root.padTarget
  assert(sync~=scope and sync~=period)
  v.onAction("ACCEPT"); assert(synced==1)
  v.onAction("DOWN")
  local c=root.padTarget
  assert(c.day==1 and c.hour==21 and c:GetWidth()<24)
  v.onAction("LEFT"); assert(root.padTarget.hour==20)
  v.onAction("DOWN"); assert(root.padTarget.day==2)
  for i=1,30 do v.onAction("RIGHT"); v.onAction("DOWN") end
  assert(root.padTarget.day==7 and root.padTarget.hour==23)
  v:Refresh(); assert(root.padTarget.day==7 and root.padTarget.hour==23)
  for i=1,7 do v.onAction("UP") end
  assert(root.padTarget==sync)
  v.onAction("ALT2"); assert(synced==2)
  v:SetPadActive(false); root.padTarget=scope
  v:Refresh(); assert(root.padTarget==scope)
  v:Hide()
  BT.Config.guilds=guilds
  BT.GamePad.UIActive=uiActive
  for _,k in ipairs(keys) do BT[k]=saved[k] end
  print("Company Intelligence: responsive heatmap, controller buttons, all cells, shortcuts and focus OK")
end
-- Other hubs can retain the original compact layout without layered art.
local compact=realGrid(make("Frame"),{cols=3,cardW=232,cardH=176,gap=12,max=3})
assert(compact.cards[1].icon:GetWidth()==64 and not compact.cards[1].title.wrap and not rawget(compact.cards[1],"iconFill"))
-- A client without vertex offsets still receives the correct flat badge.
vertexAvailable=false
BT.Plates={MyTabard=function() return {style=10,ec="ffeecc"} end}
local flat=realGrid(make("Frame"),{cols=1,max=1,layeredArt=true,iconSize=108})
flat:SetData({{icon="book",iconFill="bookFill",heraldry="officersHandbook"}})
assert(#flat.cards[1].artHeraldry==7 and flat.cards[1].artHeraldry[7]:IsShown())
assert(not rawget(flat.cards[1].artHeraldry[7],"vertices"))
vertexAvailable=true
BT.Plates=nil
BT.UI.Grid=realGrid
print(useHorde and "War Council Horde: eight art assets, tint, heraldry, hover, mouse/controller OK" or "War Council Blacktide: eight split destinations, role textures, badges, mouse/controller OK")
print("UI smoke OK")

-- War Council seal: same registered base/fill system as the other art,
-- but the actual banner theme belongs to the sending guild.
function methods:SetAlpha(a) self.alpha=a end
function methods:SetRotation(angle) self.rotation=angle end
function methods:GetAlpha() return rawget(self,"alpha") or 1 end
BT.db.alerts=true
BT.BannerIcon=function() return "crest" end
BT.Network={OwnColor=function() return "a65c4e" end,
  GuildColorOf=function() return "a65c4e" end}
GetTime=function() return 1 end
assert(loadfile("Alerts.lua"))("Blacktide",BT)
function methods:SetTextColor(...) self.textColor={...} end
local A=BT.Alerts
A.Push({title="Officer",text="Local announcement",sound="officer",verified=true})
local banner
for _, frame in ipairs(frames) do
  if rawget(frame,"seal") then banner=frame;break end
end
assert(banner and banner.seal:IsShown() and banner.seal:GetWidth()==84)
local seal=banner.seal
assert(seal.tex.texture:match("VerifiedSeal$") and seal.fill.texture:match("VerifiedSealFill$"))
assert(seal.fill.allPoints==seal.tex and not rawget(seal.tex,"vertexColor"))
-- no colour chosen by the officers: the seal takes the accent, blood red
local fallback=useHorde and {166,92} or {0xb3,0x14}
assert(math.abs(seal.fill.vertexColor[1]-fallback[1]/255)<.0001 and math.abs(seal.fill.vertexColor[2]-fallback[2]/255)<.0001)
if not useHorde then assert(math.abs(banner.title.textColor[1]-0xe3/255)<.0001,"the guild's own banner has a bone title") end
A.OnUpdate(banner,9)
-- a colour the officers chose: the seal follows it
BT.Network.OwnColorChoice=function() return "a65c4e" end
A.Push({title="Officer",text="Second local announcement",sound="officer",verified=true})
assert(math.abs(seal.fill.vertexColor[1]-(useHorde and 166 or 0xb3)/255)<.0001 and math.abs(seal.fill.vertexColor[2]-(useHorde and 92 or 0x14)/255)<.0001)
A.OnUpdate(banner,9)
A.Push({title="Sister officer",text="Remote announcement",sound="officer",verified=true,color={72/255,199/255,173/255}})
assert(seal:IsShown() and math.abs(seal.fill.vertexColor[2]-199/255)<.0001)
assert(not rawget(seal.tex,"vertexColor"),"fixed gold not tinted")
A.OnUpdate(banner,9)
A.Push({title="Allied player",text="Unverified announcement",sound="officer",verified=false,color={.55,.55,.55}})
assert(not seal:IsShown())
BT.L.alert_update_title="ATTENTION"
BT.L.alert_update_version="Update to %s"
A.UpdateNotice("1.3.99",true)
assert(not banner.updateBg:IsShown(),"a preview waits for the real announcement")
A.OnUpdate(banner,30)
assert(banner.updateBg:IsShown() and banner.title.textColor[1]==216/255 and banner.text.textColor[1]==1 and banner.text.textColor[2]==1 and banner.text.textColor[3]==0,"priority maintenance banner has red title and yellow text")
A.OnUpdate(banner,30)
A.Push({title="Normal",text="Ordinary alert",sound="officer"})
assert(not banner.updateBg:IsShown(),"ordinary banner restores background")
for _,name in ipairs({"VerifiedSeal","VerifiedSealFill"}) do
  local file=assert(io.open("Media/"..name..".tga","rb"))
  local hdr=file:read(18)
  assert(hdr:byte(3)==2 and hdr:byte(13)==0 and hdr:byte(14)==1 and hdr:byte(15)==0 and hdr:byte(16)==1 and hdr:byte(17)==32)
  if name=="VerifiedSealFill" then
    local pixels=file:read(256*256*4);local filled,clear=0,0
    for i=1,#pixels,4 do
      local b,g,r,a=pixels:byte(i,i+3)
      assert(b==g and g==r)
      if a>0 then filled=filled+1 else clear=clear+1 end
    end
    assert(filled>100 and clear>100)
  end
  file:close()
end
print("War Council verified-officer seal: local / sender guild tint, gold detail, visibility and texture validation OK")

-- Settings starts with General and emphasizes the two character resources.
do
  local listFactory = BT.UI.VList
  local settingsList, settingsCategories
  BT.UI.VList=function(...)
    if not settingsCategories then
      settingsCategories=listFactory(...)
      return settingsCategories
    end
    settingsList=listFactory(...)
    return settingsList
  end
  local oldPlates=BT.Plates
  assert(loadfile("Nameplates.lua"))("Blacktide",BT)
  BT.Plates.MyTabard=function()return {style=10,ec="ffccaa"} end
  BT.Plates.RefreshAll=noop
  BT.Plates.RefreshPvP=noop
  assert(loadfile("Settings.lua"))("Blacktide",BT)
  local settings=BT.Settings.BuildSettings()
  settings.OnShowTab()
  for _, option in ipairs(settingsList.data) do
    local label=option.label()
    if label=="opt_skin" then
      local old,printFn=BT.db.skin,BT.Print
      BT.Print=noop
      option.change(1)
      assert(BT.db.skin~=old and (BT.db.hordeSkinOptIn==true)==(BT.db.skin=="horde"))
      option.change(-1)
      assert(BT.db.skin==old)
      BT.Print=printFn
    end
    assert(label~="opt_fonts" and label~="opt_apply_appearance")
  end
  assert(settingsList.data[1].label():find("opt_sec_general",1,true))
  assert(settingsList.data[2].label()=="opt_crew_guide" and settingsList.rows[2].headBg:IsShown())
  for i,o in ipairs(settingsList.data) do
    assert(o.label()~="raid_points_title","Spoils has its own tab")
  end
  assert(settingsList.data[3].label()=="opt_my_chars" and settingsList.rows[3].headBg:IsShown())
  assert(settingsList.data[4].label()=="opt_lore_dates" and not settingsList.rows[4].headBg:IsShown())
  assert(settingsList.data[5].label()=="opt_lore_text_dates" and settingsList.data[6].label()=="opt_bg_opacity")
  -- Search: both lists narrow to the settings that match, and come back.
  do
    local S=BT.Settings
    assert(S.SearchText("|cffe3d8c4CRÉDITOS|r |TInterface\\x:0|t Ñandú")=="creditos  nandu", "no colours, icons, capitals or accents")
    local function hit(text,typed) return S.SearchMatches(S.SearchText(text),S.SearchWords(typed)) end
    assert(hit("Background opacity","OPAC back") and not hit("Background opacity","opac chat"), "every word, any order, any case")
    assert(hit("Mensajes de la Compañía","compania") and hit("Compania","COMPAÑÍA"), "accents ignored both ways")
    assert(hit("Name plates","name.*plate") and hit("Chat logo","^chat") and not hit("Guild chat","^chat"), "Lua patterns")
    assert(hit("Width [px]","[px") and not hit("Width","[px") and hit("50%","%"), "a broken pattern is plain text, never an error")
    assert(hit("Level 60","%d%d") and not hit("Level","%d") and hit("Level 60","%D"), "a class letter keeps its case")
    assert(hit("Show a pop-up when mentioned","pop-up") and hit("Bate-papo","bate-papo") and hit("a+b (c)","a+b (c)"),
      "punctuation is looked for as written before it is a pattern")
    local started=os.clock()
    assert(not hit(string.rep("setting text ",20),".*.*.*.*.*.*.*.*.*.*zq") and os.clock()-started<.2,
      "a word with many repeats is never run as a pattern")
    local full, general = #settingsCategories.data, #settingsList.data
    local box=S.SearchBox
    box:SetText("opacity"); box.scripts.OnTextChanged(box)
    assert(settingsCategories.data[1].key=="settings_search_all" and settingsCategories.sel==1, "a search opens on all results")
    assert(#settingsCategories.data<full+1 and #settingsCategories.data>=2, "only sections with a match are listed")
    local rows=0
    for _,o in ipairs(settingsList.data) do
      if not o.isHeader then rows=rows+1; assert(o.label():find("opacity",1,true), "only matching settings: "..o.label()) end
    end
    assert(rows>=1 and rows==settingsCategories.data[1].count, "the count beside All results")
    assert(settingsList.data[1].isHeader and settingsList.data[1].label():find("opt_sec_general",1,true), "results sit under their section")
    settingsCategories.onClick(settingsCategories.data[2])
    assert(settingsList.data[1].isHeader and #settingsList.data==settingsCategories.data[2].count+1, "a section shows its own matches")
    S.Search("reopen")
    local before,changed=BT.db.reopenLast,false
    for _,o in ipairs(settingsList.data) do if o.label()=="opt_reopen_last" then o.change(1); changed=true end end
    assert(changed and BT.db.reopenLast~=before, "a result is the live setting"); BT.db.reopenLast=before
    S.Search("opt_sec_alerts")
    assert(#settingsCategories.data==2 and settingsCategories.data[2].key=="opt_sec_alerts"
      and settingsCategories.data[2].count==#settingsList.data-1 and settingsCategories.data[2].count>3, "a section's name finds all of its settings")
    S.Search("")
    for _,category in ipairs(settingsCategories.data) do
      if category.key=="opt_sec_alerts" then settingsCategories.onClick(category); break end
    end
    settingsList.sel,settingsList.offset=5,1
    S.Search("opacity")
    assert(settingsList.offset==0 and settingsList.sel<=3, "results open from their top, not where the section was scrolled")
    S.Search("")
    assert(settingsList.sel==5 and settingsList.offset==1 and settingsList.data[1].label():find("opt_sec_alerts",1,true),
      "clearing returns to the section, row and scroll left behind")
    for _,category in ipairs(settingsCategories.data) do
      if category.key=="opt_sec_general" then settingsCategories.onClick(category); break end
    end
    S.Search("no such setting [")
    settingsCategories.onActivate(settingsCategories.data[1])
    assert(not settingsList.showSel, "the controller never steps into a list with nothing to change")
    assert(#settingsCategories.data==1 and #settingsList.data==1 and settingsList.data[1].isReadOnly
      and settingsList.data[1].label()=="settings_search_none", "nothing found says so")
    S.Search("credits")
    assert(#settingsCategories.data==2 and settingsCategories.data[2].key=="opt_sec_credits", "Credits is found by name")
    settingsCategories.onClick(settingsCategories.data[2])
    assert(S.CreditsPage:IsShown(), "and opens its page")
    box:SetText("x"); box.scripts.OnTextChanged(box)
    box.scripts.OnEscapePressed(box)
    assert(box:GetText()=="" and #settingsCategories.data==full and #settingsList.data==general
      and settingsList.data[2].label()=="opt_crew_guide" and not S.CreditsPage:IsShown(), "Escape clears the search and returns to the section left behind")
    S.Search("opacity"); settings.scripts.OnHide(settings)
    assert(#settingsCategories.data==full and box:GetText()=="", "leaving Settings clears the search")
    print("Settings search: words, accents, patterns, narrowing, Credits and clearing OK")
  end
  for _, category in ipairs(settingsCategories.data) do
    if category.key=="opt_sec_alerts" then settingsCategories.onClick(category); break end
  end
  for _,category in ipairs(settingsCategories.data) do
    if category.key=="opt_sec_credits" then
      settingsCategories.onClick(category)
      local page=BT.Settings.CreditsPage
      assert(page and page:IsShown() and not settingsList.frame:IsShown(), "Credits shows its own page in place of the list")
      assert(page.art.texture:find("credits.tga",1,true), "the creators' picture")
      local fx=page.fx
      assert(fx and fx.scripts.OnUpdate, "the picture has an animated layer")
      for _=1,200 do fx.scripts.OnUpdate(fx,0.05) end           -- (10 seconds of sparks, lightning and glints)
      local adds=0
      for _,f in ipairs(frames) do if f.parent==fx and f.kind=="Texture" and f.texture and f.texture:find("Media\\fx\\",1,true) then adds=adds+1 end end
      assert(adds>=25, "glows, sparks, lightning and glints over the picture ("..adds..")")
      assert(#page.headings==3 and page.headings[1]:GetText():find("credits_h_lead",1,true), "Creator and Lead first")
      assert(page.headings[2]:GetText():find("credits_h_devs",1,true) and page.headings[3]:GetText():find("credits_h_testers",1,true))
      local lead, devs, testers = page.names[1]:GetText(), page.names[2]:GetText(), page.names[3]:GetText()
      assert(lead:find("Lakhae Sunblight",1,true) and not lead:find("·",1,true), "the lead, alone")
      local function order(text, a, b, c)
        local i, j, k = text:find(a,1,true), text:find(b,1,true), text:find(c,1,true)
        return i and j and k and i < j and j < k
      end
      assert(order(devs,"Koffin Karl","Hack Hellfury","Reaves Ashenmoore"), "Hack in the middle")
      assert(order(testers,"Thraxus Bloodrayne","Tyjin Gravespeaker","Hux Blackhorn"), "Tyjin in the middle")
      assert(select(2, devs:gsub("·","")) == 2 and select(2, testers:gsub("·","")) == 2, "the same separator between names")
      for g=1,3 do assert(page.names[g].parent==page.box and page.names[g].point[1]=="TOP", "centred rows in one box") end
      assert(page.thanks.parent==page and page.thanks:GetText()=="credits_thanks", "one thanks, plain text")
      assert(page.version.point[1]=="BOTTOMRIGHT" and page.version:GetText():find("github.com/Christolake/BBG%-Blacktide"), "version, date and repository at the bottom right")
      settingsCategories.onActivate(category)
      assert(not settingsList.showSel, "the controller never steps into Credits")
      assert(#settingsCategories.rows>=#settingsCategories.data, "every Settings category, Credits included, is visible without scrolling")
      break
    end
  end
  for _,category in ipairs(settingsCategories.data) do
    if category.key=="opt_sec_alerts" then settingsCategories.onClick(category);break end
  end
  local alertRow=settingsList.rows[2]
  assert(alertRow.example:IsShown())
  assert(alertRow.cols[1].point[2]+alertRow.cols[1]:GetWidth()<alertRow.cols[2].point[2])
  assert(alertRow.cols[2].point[2]+alertRow.cols[2]:GetWidth()+16<=530-12-8-alertRow.example:GetWidth())
  BT.db.plateTags=true
  for _,category in ipairs(settingsCategories.data) do
    if category.key=="opt_sec_plates" then settingsCategories.onClick(category);break end
  end
  local sample
  for _,f in ipairs(frames) do if rawget(f,"deco") then sample=f end end
  assert(sample and sample:IsShown() and #settingsList.data==16)
  assert(sample.clips and sample.point[2]==settingsList.frame and sample.point[3]=="BOTTOMLEFT")
  assert(settingsList.nRows==7 and settingsList.frame:GetHeight()+8+sample:GetHeight()==451)
  settingsList:Scroll(99)
  assert(settingsList.rows[7].item==settingsList.data[16])
  for i=8,11 do assert(not settingsList.rows[i]:IsShown() and not rawget(settingsList.rows[i],"item")) end
  settingsList:Scroll(-99)
  local deco=sample.deco
  settingsList.data[2].change()
  assert(not deco.icon:IsShown() and deco.tag:GetText()=="")
  settingsList.data[2].change()
  assert(deco.icon:IsShown() and deco.tag:GetText()~="")
  assert(deco.icon:GetFrameLevel()>sample:GetFrameLevel())
  assert(deco.emblem.vertexColor[2]==1 and deco.emblem.vertexColor[3]==1)
  assert(deco.icon:GetHeight()==76 and deco.emblem:GetWidth()==76*7/8)
  settingsList.data[6].slider.set(80)
  settingsList.data[7].slider.set(50)
  settingsList.data[8].change(-1)
  settingsList.data[9].change(1)
  assert(deco.icon:GetHeight()==40 and deco.emblem:GetHeight()==80)
  assert(deco.icon.point[4]==-1 and deco.icon.point[5]==3)
  settingsList.data[10].change(1)
  assert(deco.emblem.vertexColor[2]==204/255 and deco.emblem.vertexColor[3]==170/255)
  settingsList.data[10].change(1)
  assert(not deco.icon:IsShown() and BT.db.plateCrestColor=="off")
  settingsList.data[10].change(-1)
  settingsList.data[6].slider.set(250)
  assert(deco.icon:GetHeight()==100 and deco.emblem:GetHeight()==200 and deco.icon.point[4]==-1)
  settingsList.data[11].change()
  assert(deco.emblem.vertexColor[2]==1 and not BT.db.plateCrestColor)
  assert(deco.icon:GetHeight()==76 and deco.icon.point[5]==2)
  local mock=deco.parent
  settingsList.data[13].slider.set(-30)
  settingsList.data[14].slider.set(20)
  local badge=mock.btPvP.rank
  local y=(mock.point[5]+mock:GetHeight()/2+badge.point[5]-badge:GetHeight()/2)*mock.scale
  assert(y>=7.99,"rank badge stays in the preview at maximum separation")
  settingsList.data[16].change()
  for _,category in ipairs(settingsCategories.data) do
    if category.key=="opt_sec_alerts" then settingsCategories.onClick(category);break end
  end
  assert(not sample:IsShown())
  assert(settingsList.nRows==11 and settingsList.frame:GetHeight()==451)
  local optionsList=settingsList
  local function option(key)
    for _,o in ipairs(optionsList.data) do if o.label()==key then return o end end
  end
  for _,category in ipairs(settingsCategories.data) do
    if category.key=="opt_sec_chat" then
      settingsCategories.onClick(category)
      local size=assert(option("opt_emblem_size"))
      BT.db.emblemChat,BT.db.emblemSize=true,3
      size.change(1)
      assert(BT.db.emblemChat==false and size.value()=="opt_hide")
      option("opt_emblem_chat").change()
      assert(BT.db.emblemChat and BT.db.emblemSize==3)
    elseif category.key=="opt_sec_alertdisp" then
      settingsCategories.onClick(category)
      assert(option("opt_alert_chat").isReadOnly)
    end
  end
  local savedOfficer=BT.IsOfficerSelf
  local settingsNetwork=BT.Network
  BT.IsOfficerSelf=function()return false end
  BT.Network={CompanyChatStatus=function()return "joined","verified","peer","idle" end}
  settings.OnShowTab()
  local settingsStatus=optionsList.frame.point[2]
  assert(settingsStatus.parent==settings)
  assert(settingsStatus:GetHeight()==34)
  local publicState
  for _, f in ipairs(frames) do
    if f.parent==settingsStatus and f:GetText()=="company_status_peer" then publicState=f end
  end
  assert(publicState,"members see Company chat status outside the options list")
  BT.Network.CompanyChatStatus=function()return "unlinked","unknown","unknown","unknown" end
  settingsStatus.scripts.OnUpdate(nil, 2)
  assert(publicState:GetText()=="company_status_unknown")
  BT.Network=settingsNetwork
  BT.IsOfficerSelf=function()return true end
  settings.OnShowTab()
  for _, category in ipairs(settingsCategories.data) do
    if category.key=="opt_sec_notices" then settingsCategories.onClick(category); break end
  end
  local effect=assert(option("opt_notice_effect"))
  assert(effect.value()=="opt_notice_glow")
  effect.change(1)
  assert(effect.value()=="opt_notice_off")
  effect.change(1)
  assert(effect.value()=="opt_notice_tentacles")
  BT.db.noticeEffect="tentacles"
  effect.change(1)
  assert(effect.value()=="opt_notice_swirl")
  effect.change(1)
  assert(effect.value()=="opt_notice_glow")
  effect.change(1)
  assert(effect.value()=="opt_notice_off")
  BT.db.noticeEffect=nil
  assert(not option("opt_notice_book") and not option("opt_notice_joins") and option("opt_bounty_notices"))
  do
    local saved, enabled = BT.PlacedNotes, true
    BT.PlacedNotes={Enabled=function() return enabled end, SetEnabled=function(on) enabled=on end}
    for _, category in ipairs(settingsCategories.data) do
      if category.key=="opt_sec_map" then settingsCategories.onClick(category); break end
    end
    local notes=assert(option("opt_nearby_notes"))
    assert(notes.value()==BT.L.on)
    notes.change()
    assert(not enabled and notes.value()==BT.L.off)
    notes.change()
    assert(enabled)
    BT.PlacedNotes=saved
    for _, category in ipairs(settingsCategories.data) do
      if category.key=="opt_sec_notices" then settingsCategories.onClick(category); break end
    end
  end
  local savedNetwork, savedMax=BT.Network,BT.OfficerMaxRank
  BT.Network={OwnColor=function()return nil end,OwnColorChoice=function()return "tabard" end,
    RankName=function()return "Officer" end,CanSetOfficerRank=function()return false end}
  BT.OfficerMaxRank=function()return 3 end
  local ann=BT.Settings.BuildAnnounce()
  BT.Settings.ShowSection("guild")
  BT.Plates=oldPlates
  local annOptions=settingsList
  do
    local row=annOptions.rows[1]
    annOptions.render(row,{kind="dismiss",text="Dismiss"})
    assert(row.dismissBg:IsShown() and row.dismissBg.colorTexture[1]==179/255 and row.cols[1]:GetText()=="Dismiss")
    annOptions:Refresh()
    assert(not row.dismissBg:IsShown(),"recycled notification row retains no red background")
  end
  local oldRelay, oldSister, oldIdentity, oldMenu = BT.ChatRelay, BT.HasSisterGuild, BT.Identity, BT.UI.Menu
  local mode, menu, heading, updates = "day", nil, nil, 0
  BT.HasSisterGuild = function() return true end
  BT.Identity = function() return "fixture guild" end
  BT.ChatRelay = { modes = {"day", "forever"}, Mode = function() return mode end, CanSet = function() return true end,
    SetMode = function(choice, confirmed)
      assert(choice == "forever" and confirmed == true)
      mode = choice; updates = updates + 1; return true
    end }
  BT.UI.Menu = function(title, items) heading, menu = title, items end
  BT.Settings.ShowSection("guild")
  for _, row in ipairs(annOptions.data) do
    if row.kind == "chatrelay" then annOptions.onActivate(row); break end
  end
  assert(heading == "chat_relay_menu" and menu[2].text == "chat_relay_forever")
  menu[2].onClick()
  assert(heading == "chat_relay_forever_warning" and updates == 0 and not menu[2].onClick)
  menu[1].onClick()
  assert(mode == "forever" and updates == 1)
  BT.ChatRelay, BT.HasSisterGuild, BT.Identity, BT.UI.Menu = oldRelay, oldSister, oldIdentity, oldMenu
  BT.Settings.ShowSection("guild")
  local item
  for _,it in ipairs(annOptions.data) do
    if it.kind=="notice" and it.option.label()=="opt_notice_book" then item=it end
  end
  assert(item and item.option.value()=="on","officer preference available in Tent only")
  annOptions.onActivate(item)
  assert(BT.db.councilBookNotices==false)
  annOptions.onActivate(item)
  assert(BT.db.councilBookNotices==true)
  BT.IsOfficerSelf=function()return false end
  settings.OnShowTab()
  assert(not option("opt_notice_book") and option("opt_bounty_notices"))
  item.option.change()
  assert(BT.db.councilBookNotices==true,"stale officer toggle rejected")
  BT.IsOfficerSelf=savedOfficer
  ann:Hide()
  BT.Network,BT.OfficerMaxRank=savedNetwork,savedMax
  settings:Hide()
  BT.UI.VList=listFactory
end
print("General settings: handbook and main selection emphasized, opacity retained, no font controls")

-- Whisper Messenger: public panel API stays display-only. Quiet by default,
-- optional unread notifications coalesce until opened / marked read.
do
  local oldAPI, oldNet, oldHas = _G.WhisperMessengerAPI, BT.Network, BT.HasSisterGuild
  local definition, listener, refreshes = nil, nil, 0
  local log={}
  local function emit(e) log[#log+1]=e; listener(e) end
  BT.Network={fleetLog=log, OnFleetLog=function(fn)
    listener=function(e) e.scope=e.scope or BT.Network.CompanyChatScope(); fn(e) end
  end,
    CompanyChatScope=function() return "active-company" end,
    CompanyChatStatus=function() return "joined", "verified", "peer", "idle" end,
    AllyColor=function() return "b3141a" end,
    RelayMarker=function(via) return " [via:"..via.."]" end}
  BT.HasSisterGuild=function() return true end
  _G.WhisperMessengerAPI={Connect=function() return {
    RegisterPanel=function(_,def) definition=def; return true end,
    RefreshPanelBadge=function() refreshes=refreshes+1 end,
  } end}
  function methods:AddMessage(msg) self.messages=rawget(self,"messages") or {};self.messages[#self.messages+1]=msg end
  function methods:Clear() self.messages={} end
  BT.db.wmPanel=true;BT.db.wmNotify=false
  assert(loadfile("WhisperLink.lua"))("Blacktide",BT)
  BT.WhisperLink.Setup()
  assert(definition and listener)
  -- search: author or words, no case, through colours and item links
  local M=BT.WhisperLink.Matches
  local linked={author="Grim",g="Blacktide",text="need |cffa335ee|Hitem:19019::|h[Thunderfury]|h|r tonight"}
  assert(M(linked,"thunder") and M(linked,"GRIM") and M(linked,"tonight") and not M(linked,"Hitem") and not M(linked,"a335ee"),
    "WM search reads the words, not the markup")
  assert(M(linked,nil) and not M({alert=true,text="thunder"},"thunder"),"no query: everything; alerts never match")
  local e={author="Friend",g="Blacktide",text="hello",via="Relay"}
  emit(e);emit(e)
  assert(definition.badge()==0 and refreshes==0)
  BT.db.wmNotify=true;BT.WhisperLink.Setup()
  emit(e);emit(e)
  assert(definition.badge()==1 and refreshes==1)
  local messengerPanel=make("Frame")
  definition.onShow(messengerPanel)
  local messengerChat
  for _, f in ipairs(frames) do
    if f.kind=="ScrollFrame" and f.parent.parent==messengerPanel then messengerChat=f end
  end
  assert(messengerChat and messengerChat.points[1][3]=="BOTTOMLEFT")
  local messengerStatus=messengerChat.points[1][2]
  assert(messengerStatus.parent==messengerChat.parent and messengerStatus:GetHeight()==34)
  assert(definition.badge()==0 and refreshes==2)
  emit(e);assert(refreshes==2)
  definition.onHide()
  emit(e);assert(definition.badge()==1)
  BT.db.wmNotify=false;BT.WhisperLink.Setup()
  assert(definition.badge()==0 and refreshes==4)
  BT.db.wmPanel=false;emit(e);assert(refreshes==4)
  do
    local oldMentions=BT.Mentions
    local fixture={me="Demo Light",roster={["Demo Light"]={}},db={},On=noop,
      GuildName=BT.GuildName,DisplayProfile=noop,CachedRPName=noop,ChatIcons=function() return "" end,
      ClassHex=function() return "|cff112233" end,IsMe=function(n) return n=="Demo Light" end}
    assert(loadfile("Mentions.lua"))("Blacktide",fixture)
    fixture.UI=BT.UI
    fixture.roster["River Vale"]={rank="Ravager",rankIndex=7,class="MAGE"}
    BT.Mentions=fixture.Mentions
    BT.db.wmPanel=true
    local linked=BT.Mentions.Render("Hello River Vale!","Member")
    assert(linked:find("flat\\ravager:12:12",1,true) and linked:find("|cff112233|Hplayer:River Vale|hRiver Vale|h|r!",1,true),linked)
    listener({author="Member",g="Blacktide",text="Hello River Vale!"})
    assert(definition.badge()==0,"a third party name is not a personal mention")
    local ping={author="Member",g="Blacktide",text="Grats Demo!"}
    listener(ping);assert(definition.badge()==1)
    listener({author="Demo Light",g="Blacktide",text="Grats Demo!"})
    assert(definition.badge()==1)
    listener({author="Member",g="Blacktide",text="@Demo"});listener(e)
    assert(definition.badge()==2)
    ping.unverified=true;listener(ping);assert(definition.badge()==2)
    definition.onMarkAllRead();assert(definition.badge()==0)
    BT.db.wmMentions=false;ping.unverified=nil;listener(ping)
    assert(definition.badge()==0)
    BT.db.wmMentions=nil;BT.db.wmPanel=false;BT.Mentions=oldMentions
  end
  local oldScope, oldSame, oldRemote, oldGuild, oldNow = BT.Network.CompanyChatScope, BT.SameGuild, BT.IsSisterGuild, BT.GuildName, BT.Now
  local id, guild, now = "fixture-company", "Blacktide", 1800000000
  BT.Network.CompanyChatScope = function() return id end
  BT.GuildName = function() return guild end
  BT.SameGuild = function(a,b) return a==b end
  BT.IsSisterGuild = function(g) return g~=guild end
  BT.Now = function() return now end
  BT.db.wmPanel, BT.db.wmHistory = true, true
  emit({author="Local",g="Blacktide",text="Sent locally",scope=id,at=now})
  emit({author="Remote",g="The Tide Rises",text="Received remotely",scope=id,at=now})
  emit({author="Unverified",g="The Tide Rises",text="Unverified line",scope=id,at=now,unverified=true})
  assert(#BT.db.wmCompanyHistory[id].lines==2)
  guild = "The Tide Rises"
  BT.Network.fleetLog = {}
  assert(loadfile("WhisperLink.lua"))("Blacktide",BT)
  BT.WhisperLink.Setup()
  local historyPanel=make("Frame")
  definition.onShow(historyPanel)
  local historyContent
  for _,f in ipairs(frames) do
    if f.kind=="ScrollingMessageFrame" and f.parent.parent.parent.parent==historyPanel then historyContent=f.parent end
  end
  assert(historyContent)
  local function displayed()
    local lines={}
    for _,f in ipairs(frames) do
      if f.kind=="ScrollingMessageFrame" and f.parent==historyContent and f:IsShown() then
        lines[#lines+1]=f.messages[1]
      end
    end
    return table.concat(lines,"\n")
  end
  local historyText = displayed()
  local previousAccess=BT.ChannelAccess
  BT.ChannelAccess=function() return false end
  BT.WhisperLink.AccessChanged()
  assert(not displayed():find("Received remotely",1,true) and #BT.db.wmCompanyHistory[id].lines==2)
  BT.ChannelAccess=previousAccess
  BT.WhisperLink.AccessChanged()
  assert(displayed():find("Received remotely",1,true))
  BT.WhisperLink.Alert("Remote milestone")
  assert(displayed():find("Remote milestone",1,true) and #BT.db.wmCompanyHistory[id].lines==2)
  definition.onHide()
  definition.onShow(historyPanel)
  assert(displayed():find("Remote milestone",1,true))
  assert(historyText:find("Sent locally",1,true) and historyText:find("Received remotely",1,true)
    and historyText:find("wm_history_unread",1,true) and not historyText:find("Unverified line",1,true))
  BT.Network.fleetLog={}
  id = "other-company"
  definition.onShow(make("Frame"))
  assert(not displayed():find("Sent locally",1,true))
  id, now = "fixture-company", now + 8 * 86400
  definition.onShow(make("Frame"))
  assert(not BT.db.wmCompanyHistory[id], "local Company history expires")
  BT.db.wmHistory=false
  BT.WhisperLink.UpdateHistory()
  assert(not BT.db.wmCompanyHistory)
  local oldMe,oldFleet,oldPad,oldDate=BT.IsMe,BT.Fleet,BT.GamePad,date
  local oldBind,oldClear,oldRegister=SetOverrideBindingClick,ClearOverrideBindings,RegisterStateDriver
  local binding,shortcut
  RegisterStateDriver=noop
  SetOverrideBindingClick=function(_,_,key,target)
    assert(target=="BlacktideMessengerLatest" and key=="PAD4")
    binding=key
    shortcut=shortcut or frames[#frames]
  end
  ClearOverrideBindings=function() binding=nil end
  BT.Network.ChatAuthor=function(name)
    return "|cff123abc|Hplayer:"..name.."|h[RP]|h|r"
  end
  BT.IsMe=function(name) return name=="Mine" end
  BT.Fleet={ChatRank=function(_,name)
    if name=="Mine" then return "Warlord",1 end
    return "Blood Guard",2
  end}
  BT.GamePad={UIActive=function() return true end}
  date=function(_,t) return t==now and "today" or "earlier" end
  local view=historyContent.parent
  local jump,stamp,slider
  for _,f in ipairs(frames) do
    if f.parent==view.parent then
      if f.kind=="Slider" then slider=f end
      if rawget(f,"label") and f.kind=="Button" then jump=f end
      if rawget(f,"label") and f.kind=="Frame" then stamp=f end
    end
  end
  view:SetSize(600,100)
  emit({author="Friend",g=guild,text="first",scope=id,at=now-86400})
  emit({author="Mine",g=guild,text="second",scope=id,at=now})
  emit({author="Mine",g="Blacktide",text="third",scope=id,at=now,unverified=true})
  local sides={}
  for _,f in ipairs(frames) do
    if f.parent==historyContent and f.kind=="ScrollingMessageFrame" and f:IsShown() then
      sides[#sides+1]=f.point[1]
      assert(f.wmShade:IsShown()==(#sides<3))
      if #sides==1 then assert(f.rankEffects.tail:IsShown() and not f.rankEffects.active) end
      if #sides==2 then assert(f.rankEffects.active and f.entry.kit.shine=="e7ccff") end
      if #sides==3 then assert(not f.rankEffects.active and not f.entry.kit) end
    end
  end
  assert(table.concat(sides,",")=="TOPLEFT,TOPRIGHT,TOPLEFT")
  -- the author's rank icon right after the name (Whisper Messenger only)
  assert(displayed():find("|cff123abc|Hplayer:Mine|h[RP]|h|r |TInterface\\AddOns\\Blacktide\\Media\\ranks\\flat\\warlord:12:12:0:0:16:16:2:14:2:14|t: |cffc389ffsecond",1,true))
  assert(displayed():find("|cffc389ffsecond",1,true) and displayed():find("|cfff78b6bfirst",1,true))
  assert(not displayed():find("|cffc389ffthird",1,true))
  assert(slider:IsShown() and not jump:IsShown() and stamp.label.value=="wm_today")
  view:GetScript("OnMouseWheel")(view,4)
  assert(binding=="PAD4" and shortcut:GetScript("OnClick"))
  assert(view:GetVerticalScroll()==0 and jump:IsShown() and stamp.label.value=="earlier")
  emit({author="Friend",g=guild,text="new",scope=id,at=now})
  assert(view:GetVerticalScroll()==0)
  slider:GetScript("OnValueChanged")(slider,50)
  view:SetSize(420,115)
  view:GetScript("OnSizeChanged")(view)
  assert(view:GetVerticalScroll()==50 and jump:IsShown())
  local axis=view:GetScript("OnGamePadStick")
  assert(axis(view,"Left",0,1) and not axis(view,"Camera",0,.3))
  view:GetScript("OnUpdate")(view,.03)
  assert(view:GetVerticalScroll()<50 and view:GetVerticalScroll()>35)
  axis(view,"Right",0,1)
  view:GetScript("OnUpdate")(view,.03)
  assert(view:GetVerticalScroll()==0)
  shortcut:GetScript("OnClick")(shortcut)
  assert(not jump:IsShown() and not binding)
  view:GetScript("OnMouseWheel")(view,1)
  jump:GetScript("OnClick")(jump)
  assert(not jump:IsShown() and stamp.label.value=="wm_today")
  local oldCfg=BT.GuildCfgByName
  BT.GuildCfgByName=function(g) return {key=g=="Blacktide" and "blacktide" or "tiderises"} end
  do
    local oldBook,oldLf,oldShort=BT.Handbook,BT.Lf,BT.Short
    assert(loadfile("Handbook.lua"))("Blacktide",BT)
    BT.Lf=function(_,...) return string.format("%s (%s) - main: %s (%s)",...) end
    BT.Short=function(n) return n end
    local text=BT.Handbook.ReviewText({name="Alt",current="Blood Guard",main="Main",expected="Warlord"})
    assert(text=="Alt (|cffff5900Blood Guard|r) - main: Main (|cffc389ffWarlord|r)")
    BT.Handbook,BT.Lf,BT.Short=oldBook,oldLf,oldShort
  end
  BT.Fleet.ChatRank=function(_,name) return name,name=="GM" and 0 or nil end
  for _,sample in ipairs({
    {"Blacktide","GM","afdbe5"}, {"The Tide Rises","GM","afdbe5"},
    {"Blacktide","Warchief","f7d978"}, {"Blacktide","Iron Lord","d0d5db"},
    {"Blacktide","Ravager","9ebdec"}, {"Blacktide","Warsworn","58cc78"}, {"Blacktide","Stone Guard","d5bcae"},
  }) do
    local body=sample[1]..sample[2]
    emit({author=sample[2],g=sample[1],text=body,scope=id,at=now})
    assert(displayed():find("|cff"..sample[3]..body,1,true))
  end
  emit({author="Grunt",g=guild,text="plain",scope=id,at=now})
  local plain
  for _,f in ipairs(frames) do
    if f.parent==historyContent and f.kind=="ScrollingMessageFrame" and f:IsShown() and f.messages[1]:find("plain",1,true) then
      plain=f
    end
  end
  assert(plain and not plain.wmShade:IsShown() and not plain.rankEffects.active and plain.messages[1]:find(": plain",1,true))
  BT.GuildCfgByName=oldCfg
  view:GetScript("OnMouseWheel")(view,1)
  assert(binding=="PAD4")
  definition.onHide()
  assert(not binding)
  SetOverrideBindingClick,ClearOverrideBindings,RegisterStateDriver=oldBind,oldClear,oldRegister
  assert(axis(view,"Camera",0,1))
  BT.IsMe,BT.Fleet,BT.GamePad,date=oldMe,oldFleet,oldPad,oldDate
  BT.Network.CompanyChatScope, BT.SameGuild, BT.IsSisterGuild, BT.GuildName, BT.Now = oldScope, oldSame, oldRemote, oldGuild, oldNow
  _G.WhisperMessengerAPI,BT.Network,BT.HasSisterGuild=oldAPI,oldNet,oldHas
end
print("Whisper Messenger: quiet default, coalesced unread badge, safe panel lifecycle OK")

do
  local oldPlayers,oldFields,oldRequest,oldWindow=BT.Players,BT.RPFields,BT.RequestRP,BT.UI.Window
  local win,requested
  BT.UI.Window=function(...) win=oldWindow(...);return win end
  BT.RPFields=function() return {NA="River",NT="Captain",DE=string.rep("a",1800),HI="Voyage",PS="Quiet"} end
  BT.RequestRP=function(name) requested=name end
  assert(loadfile("Players.lua"))("Blacktide",BT)
  do
    local oldList,oldRoles,oldIcon,oldCfg=BT.UI.VList,BT.db.roles,BT.SetRoleIcon,BT.GuildCfgByName
    local roster
    BT.UI.VList=function(...) roster=oldList(...);return roster end
    BT.db.roles={Member="THDY"}
    BT.SetRoleIcon=noop
    BT.GuildCfgByName=function(g) return {key=g=="Blacktide" and "blacktide" or "tiderises"} end
    local oldSister=BT.HasSisterGuild
    BT.HasSisterGuild=function() return false end
    local panel=BT.Players.Build()
    BT.HasSisterGuild=oldSister
    local row=roster.rows[1]
    local m={name="Member",level=60,online=true,rank="Iron Lord",zone="Dustwallow Marsh"}
    roster.render(row,m)
    assert(row.cols[1]:GetText()=="Member" and row.cols[2]:GetText()==60)
    assert(row.cols[3]:GetText()=="|cff899bb0Iron Lord|r" and row.cols[4]:GetText()==m.zone)
    assert(row.rankIcon:IsShown() and #row.rankIcon.layers==1, "the rank kit's icon: Iron Lord is one layer (the fist)")
    assert(row.rIcons[4].point[2]+16<row.cols[3].point[2])
    assert(row.cols[3].point[2]+row.cols[3]:GetWidth()<row.cols[4].point[2])
    assert(BT.UI.RankLabel("Guild Master",0,"Blacktide")=="|cff4caed0Guild Master|r")
    assert(BT.UI.RankLabel("Guild Master",0,"The Tide Rises")=="|cff4caed0Guild Master|r")
    assert(BT.UI.RankLabel("Grunt")=="|cff749471Grunt|r" and BT.UI.RankLabel("Initiate")=="|cff69a948Initiate|r")
    assert(BT.UI.RankLabel("Ravager")=="|cff397be5Ravager|r")
    -- the kit's layers, back to front: the bars (titled with an emblem), then the emblem
    local function layers(...) return table.concat(BT.UI.RankLayers(...) or {},",") end
    assert(layers("Guild Master",0)=="titled_bar_1,helmet_horned" and layers("Whatever",0)=="titled_bar_1,helmet_horned")
    assert(layers("Warchief",1)=="helmet_horned" and layers("Warlord",2)=="titled_bar_1,helmet_plain")
    assert(layers("Blood Guard",3)=="helmet_plain" and layers("Stone Guard",4)=="titled_bar_1,fist")
    assert(layers("Iron Lord",5)=="fist" and layers("Warsworn",6)=="greataxe" and layers("Ravager",7)=="shield")
    assert(layers("Grunt",8)=="regular_bar_1,regular_bar_2" and layers("Initiate",9)=="regular_bar_1")
    assert(BT.UI.RankKit("Custom",3,"Elsewhere")==nil and BT.UI.RankInline("Custom",3,"Elsewhere")=="")
    assert(BT.UI.RankInline("Warsworn",6)=="|TInterface\\AddOns\\Blacktide\\Media\\ranks\\flat\\warsworn:12:12:0:0:16:16:2:14:2:14|t")
    local rankOnly=BT.UI.RankIconFrame(row,116,true)
    assert(BT.UI.SetRankIcon(rankOnly,"Ravager") and not rawget(rankOnly,"kraken") and not rawget(rankOnly,"seal"))
    rankOnly:GetScript("OnUpdate")(rankOnly,.6)
    local badge=BT.UI.RankIconFrame(row,64)
    for _,rank in ipairs({"Guild Master","Warchief","Warlord"}) do
      BT.UI.SetRankIcon(badge,rank)
      local tick=badge:GetScript("OnUpdate")
      tick(badge,.6)
      tick(badge,.7)
    end
    BT.UI.SetRankIcon(badge,"Stone Guard")
    assert(badge.kraken and badge.seal and not row.rankIcon.large)
    assert(not badge:GetScript("OnUpdate"),"a recycled badge stops reflecting")
    assert(BT.UI.RankKit("Ravager").gradient=="84bcff" and BT.UI.RankKit("Warchief").shine=="fff1c1")
    assert(BT.UI.RankColor("Warchief",0,"tiderises")=="f7d978")
    assert(BT.UI.RankColor("Warchief",0,"blacktide")=="4caed0")
    assert(BT.UI.RankColor("Warchief",1,"blacktide")=="f7d978")
    BT.UI.SetRankIcon(row.rankIcon,"Grunt",8)
    assert(row.rankIcon.layers[1]:IsShown() and row.rankIcon.layers[2]:IsShown())
    BT.UI.SetRankIcon(row.rankIcon,"Warsworn",6)
    assert(row.rankIcon.layers[1]:IsShown() and not row.rankIcon.layers[2]:IsShown(), "textures are reused, extras hidden")
    BT.UI.SetRankIcon(row.rankIcon,"Custom",3,"Elsewhere")
    assert(not row.rankIcon:IsShown())
    m.rank=nil
    roster.render(row,m)
    assert(row.cols[3]:GetText()=="" and row.cols[4]:GetText()==m.zone)
    -- the rank filter (the Warchief includes the GM) and the sorting
    local oldRoster=BT.roster
    BT.roster={
      Gm={name="Gm",level=60,online=true,rank="Guild Master",rankIndex=0,class="WARRIOR"},
      Chief={name="Chief",level=55,online=true,rank="Warchief",rankIndex=1,class="MAGE"},
      Ana={name="Ana",level=60,online=true,rank="Grunt",rankIndex=8,class="PRIEST"},
      Zed={name="Zed",level=20,online=true,rank="Warsworn",rankIndex=6,class="ROGUE"},
    }
    local choices={}
    for _,r in ipairs(BT.Players.RankChoices()) do choices[#choices+1]=r.rank end
    assert(table.concat(choices,",")=="Warchief,Warsworn,Grunt","ranks highest first; the GM goes with the Warchief")
    panel:Show()
    do
      local previous, opened = BT.Warband, 0
      BT.Warband = { Open=function() opened=opened+1 end }
      panel.OnShowTab()
      panel.onAction("UP")
      panel.onAction("UP")
      for i=1,4 do panel.onAction("RIGHT") end
      panel.onAction("ACCEPT")
      assert(opened==1,"the fifth search control opens Warband")
      panel.onBack()
      panel.OnShowTab()
      BT.Warband = previous
    end
    local function order() local t={} for _,x in ipairs(roster.data) do t[#t+1]=x.name end return table.concat(t,",") end
    BT.Players.Refresh()
    assert(order()=="Ana,Gm,Chief,Zed","default: level, then name")
    BT.Players.SortBy("name");BT.Players.Refresh()
    assert(order()=="Ana,Chief,Gm,Zed","by name")
    BT.Players.SortBy("name");BT.Players.Refresh()
    assert(order()=="Zed,Gm,Chief,Ana","by name, reversed")
    BT.Players.SortBy("name")
    assert(BT.Players.Sort()==nil,"a third time: the default order")
    BT.Players.SortBy("rank");BT.Players.Refresh()
    assert(order()=="Gm,Chief,Zed,Ana","by rank, highest first")
    BT.Players.SortBy("level");BT.Players.SortBy("level");BT.Players.Refresh()
    assert(order()=="Zed,Chief,Ana,Gm","by level, lowest first")
    BT.Players.SortBy("level")
    BT.roster=oldRoster
    panel:Hide()
    BT.UI.VList,BT.db.roles,BT.SetRoleIcon,BT.GuildCfgByName=oldList,oldRoles,oldIcon,oldCfg
  end
  local oldNative,oldIsMe=BT.NativeRP,BT.IsMe
  BT.IsMe=function(name) return name=="LocalPlayer" end
  BT.NativeRP={Import=function() end,Read=function() return {NA="Mariner",HI="Blacktide story"} end,Request=noop,Close=noop}
  local u,g,v,member=BT.U,UnitGUID,UnitIsVisible,BT.roster.Member
  local target="Other"
  BT.U=function(fn,...) if fn then return fn(...) end end
  UnitGUID=function(unit) if unit=="target" then return target end end
  UnitIsVisible=function() return true end
  BT.roster.Member={guid="Match",class="MAGE",classLoc="Mage",rank="Grunt",level=45}
  BT.Players.ShowProfile("Member")
  local identity=win.identity
  assert(identity.icon:IsShown() and not identity.model:IsShown())
  assert(identity.class:GetText():find("Mage") and identity.guild:GetText()=="Blacktide")
  local box=identity.model:GetParent()
  target="Match"
  box.scripts.OnEvent(box,"PLAYER_TARGET_CHANGED")
  assert(identity.model:IsShown() and not identity.icon:IsShown() and identity.unit=="target")
  win.ctx.onAction("RIGHT")
  assert(identity.angle>0)
  target="Other"
  box.scripts.OnEvent(box,"PLAYER_TARGET_CHANGED")
  assert(not identity.model:IsShown() and identity.icon:IsShown())
  BT.U,UnitGUID,UnitIsVisible,BT.roster.Member=u,g,v,member
  assert(requested=="Member" and win.titleLine:GetText()=="Member")
  assert(win.body:GetText():find("Voyage",1,true) and win.body:GetText():find("Quiet",1,true))
  assert(#win.body:GetText()>1800 and win.bodyFrame:GetHeight()>=win.body:GetStringHeight())
  win.ctx.onAction("ALT")
  assert(win.name:GetText()=="Mariner" and win.body:GetText():find("Blacktide story",1,true))
  assert(not win.edit:IsShown() and win.titleLine:GetText()=="Member")
  win.ctx.onAction("BACK")
  assert(not win:IsShown())
  BT.NativeRP,BT.IsMe=oldNative,oldIsMe
  BT.Players,BT.RPFields,BT.RequestRP,BT.UI.Window=oldPlayers,oldFields,oldRequest,oldWindow
end

-- Main navigation: run the real dispatcher and tab widgets against the same
-- frame stand-ins. No actual guild or account data is accessed.
do
  local savedSlash, savedToggle, savedOpen = SlashCmdList, _G.BlacktideToggle, _G.BlacktideOpenTab
  SlashCmdList={}
  local officer=false
  BT.IsOfficerSelf=function() return officer end
  BT.RealOfficerSelf=function() return officer end
  BT.InGuild=function() return true end
  local padActive=false
  local savedUIActive=BT.GamePad.UIActive
  BT.GamePad.UIActive=function() return padActive end
  BT.GamePad.HasFocus=function() return padActive end
  local panels={}
  local function stub(key)
    return function()
      local p=make("Frame")
      p.titleKey="tab_"..key
      p.hintKey="hint_list"
      p.onAction=function(a) p.lastAction=a end
      panels[key]=p
      return p
    end
  end
  BT.Quarterdeck={Build=stub("announce")}
  BT.Players.Build=stub("players")
  BT.Roleplay.Build=stub("roleplay")
  BT.Professions.Build=stub("professions")
  local realSettings=BT.Settings
  BT.Settings={BuildSettings=stub("settings")}
  local priorVault=BT.Vault
  BT.Vault={Build=stub("vault")}
  BT.RaidPoints={Build=stub("spoils"),MaxBytes=131072}
  local origWindow=BT.UI.Window
  local main
  BT.UI.Window=function(...)
    local w=origWindow(...)
    if (...)=="BlacktideMainFrame" then main=w end
    return w
  end
  assert(loadfile("Main.lua"))("Blacktide",BT)
  do
    local watch=frames[#frames]
    local old,root,collector=BT.db,UIParent,OneForAllMinimapCollector
    UIParent=make("Frame")
    OneForAllMinimapCollector=make("Button",UIParent)
    local bar=make("Frame",UIParent)
    local shield=make("Button",bar)
    shield:SetSize(30,30)
    BT.db={minimap=true,noticeEffect="glow"}
    BT.Main.minimapBtn,BT.Main.minimapAlert=shield,1
    local update=assert(watch:GetScript("OnUpdate"))
    update(watch,.6)
    local pulse
    for _,f in ipairs(frames) do if rawget(f,"target")==shield then pulse=f end end
    assert(pulse and pulse:IsShown())
    bar:Hide()
    update(watch,.6)
    assert(not pulse:IsShown() and pulse.target==shield,"no pulse on the closed collector")
    bar:Show()
    update(watch,.6)
    assert(pulse:IsShown() and pulse.target==shield)
    BT.Main.minimapBtn,BT.Main.minimapAlert=nil,0
    update(watch,.6)
    BT.db,UIParent,OneForAllMinimapCollector=old,root,collector
  end
  do
    local db, settings, channels, on, after, get = BT.db, BT.Settings, BT.SOUND_CHANNELS, BT.On, BT.After, GetCVar
    local handlers, pending, music = {}, nil, "1"
    BT.Settings=realSettings
    BT.On=function(event, fn) handlers[event]=fn end
    BT.After=function(_, fn) pending=fn end
    BT.SOUND_CHANNELS={"Master","SFX","Music","Ambience","Dialog"}
    GetCVar=function(key)
      if key=="Sound_EnableMusic" then return music end
      if key:find("Volume") then return "0.45" end
      return "1"
    end
    BT.db={skin=db.skin, lang="auto", gamepad="auto", minimap=true, guildMap=false, noticeEffect="off"}
    local priorRoleIcon,priorPlayers=BT.SetRoleIcon,BT.Players
    BT.SetRoleIcon=noop
    local savedRoles
    BT.Players={SetMyRoles=function(roles) savedRoles=roles end}
    assert(loadfile("Welcome.lua"))("Blacktide",BT)
    handlers.PLAYER_LOGIN()
    assert(not pending, "upgrades do not launch setup")
    BT.db.setupPending=true
    handlers.PLAYER_LOGIN()
    assert(pending)
    local savedRoot=UIParent
    UIParent=make("Frame")
    UIParent:SetSize(1440,900)
    local w=BT.Welcome.Open()
    w.OnWindowShow()
    assert(w.intro:IsShown() and w.rows[12]:IsShown() and not w.rows[13]:IsShown())
    w.ctx.onAction("ACCEPT")
    assert(not w.intro:IsShown() and not w.intro.scripts.OnUpdate and w:GetAlpha()==1)
    local links,voice=BT.Links,BT.Voice
    local opened
    BT.Links={OpenMine=function() opened="main" end}
    BT.Voice={Open=function() opened="voice" end}
    w.rows[12]:Click()
    assert(opened=="main")
    w.rows[10]:Click()
    assert(w.rows[13]:IsShown() and not w.rows[12]:IsShown())
    w.rows[13]:Click()
    assert(w.invite:IsShown() and w.invite:GetText()=="https://discord.gg/JSdTSmZdA")
    w.invite:SetText("test")
    w.invite.scripts.OnTextChanged(w.invite,true)
    assert(w.invite:GetText()=="https://discord.gg/JSdTSmZdA")
    w.rows[14]:Click()
    assert(opened=="voice")
    BT.Links,BT.Voice=links,voice
    w.tabs[4]:Click()
    assert(not w.invite:IsShown())
    assert(w.rows[6].label:GetText()=="opt_notice_off" and w.channels[3]:GetText():find("45%%"))
    music="0"
    handlers.CVAR_UPDATE()
    assert(w.channels[3]:GetText():find("setup_mute"))
    w.rows[4]:Click()
    w.rows[6]:Click()
    assert(w.rows[6].label:GetText()=="opt_notice_tentacles" and BT.db.noticeEffect=="off" and not BT.db.guildMap)
    w.ctx.onAction("BACK")
    assert(w.rows[2]:IsShown())
    w.rows[11]:Click()
    assert(not w:IsShown() and BT.db.setupPending)
    pending()
    w.OnWindowShow()
    assert(w.rows[6].label:GetText()=="opt_notice_off")
    w.intro.scripts.OnUpdate(w.intro,.9)
    assert(not w.intro:IsShown() and not w.intro.scripts.OnUpdate and w:GetAlpha()==1)
    w.tabs[4]:Click()
    for i=1,2 do w.ctx.onAction("DOWN") end
    w.ctx.onAction("LEFT")
    w.rows[10]:Click()
    assert(w.rows[9]:IsShown() and BT.db.setupPending)
    w.rows[10]:Click()
    assert(w.rows[16]:IsShown())
    w.ctx.onAction("ACCEPT")
    w.rows[17]:Click()
    assert(not savedRoles)
    w.rows[10]:Click()
    assert(savedRoles=="TH")
    BT.SetRoleIcon,BT.Players=priorRoleIcon,priorPlayers
    assert(not BT.db.setupPending and BT.db.noticeEffect=="glow" and not BT.db.guildMap)
    UIParent=savedRoot
    do
      local saved={GetGuildInfo,BT.MyGuildCfg,BT.RealOfficerSelf,BT.TrustSetup,BT.UI.Menu,BT.Print,BT.Quarterdeck}
      local rank,opened=0,nil
      GetGuildInfo=function() return "Blacktide","rank",rank end
      BT.MyGuildCfg=function() return {key="blacktide"} end
      BT.RealOfficerSelf=function() return rank<=2 end
      BT.TrustSetup={Role=function() return "officer" end,Label=function() return "Company" end}
      BT.Print=noop
      BT.Quarterdeck={Open=function(v) opened=v end}
      local guide=BT.Welcome.Officer()
      assert(guide.actions[2].label=="qd_guild_sub" and guide.actions[1].label=="Company")
      guide.ctx.onAction("DOWN")
      rank=2
      guide.ctx.onAction("ACCEPT")
      assert(not opened and not guide:IsShown(),"rank downgrade invalidates GM shortcuts")
      BT.Welcome.Officer()
      assert(guide.actions[1].label=="Company" and BT.Welcome.Role()=="officer")
      for _,entry in ipairs(guide.actions) do assert(entry.label~="qd_guild_sub") end
      rank=5
      handlers.GUILD_ROSTER_UPDATE()
      assert(not guide:IsShown(),"rank loss closes the guide")
      assert(not BT.Welcome.Role(),"a preview role cannot grant officer setup")
      GetGuildInfo,BT.MyGuildCfg,BT.RealOfficerSelf,BT.TrustSetup,BT.UI.Menu,BT.Print,BT.Quarterdeck=unpack(saved,1,7)
    end
    do
      local oldBoss,oldAlerts=BT.BossKills,BT.Alerts
      local choice
      BT.BossKills={Trial=function(value) choice=value end}
      BT.Alerts={KINDS={"welcome","boss","dadkp","level"},Test=function() choice="welcome" end}
      assert(loadfile("Previews.lua"))("Blacktide",BT)
      local p=BT.Previews.Open()
      p.ctx.onAction("DOWN");p.ctx.onAction("ACCEPT")
      assert(choice=="fight" and not p:IsShown())
      do
        local original=BT.DeclareUI
        BT.DeclareUI={TestHold=function() choice="hold" end}
        SlashCmdList.BLACKTIDE("test gamepad")
        assert(choice=="hold" and not p:IsShown())
        BT.DeclareUI=original
      end
      SlashCmdList.BLACKTIDE("test")
      p.ctx.onAction("RIGHT")
      assert(p.list.data[1].command=="test welcome")
      p.list.rows[1]:Click()
      assert(choice=="welcome")
      SlashCmdList.BLACKTIDE("test minimap")
      assert(p.sample:IsShown() and p.note:GetText()=="opt_notice_glow")
      p.ctx.onAction("BACK")
      do
        local oldNav,oldTrack,oldPrint,oldCreate,oldOn=C_Navigation,C_SuperTrack,BT.Print,methods.CreateActor,BT.On
        local last,driver,orb,id,clamped,combat,missing
        local root=UIParent
        UIParent=make("Frame")
        BT.On=function(e,fn) if e=="PLAYER_REGEN_DISABLED" then combat=fn end end
        BT.Print=function(m) last=m end
        methods.CreateActor=function()
          return {ClearModel=function() id=nil end,SetModelByFileID=function(_,n) id=n;return not missing end,
            GetActiveBoundingBox=function() return -.3,-.2,0,.3,.2,.1 end}
        end
        assert(loadfile("Relic.lua"))("Blacktide",BT)
        local start=#frames
        SlashCmdList.BLACKTIDE("test relic")
        for i=start+1,#frames do
          local f=frames[i]
          if f.kind=="Button" then orb=f elseif f:GetScript("OnUpdate") then driver=f end
        end
        assert(orb and driver and orb:IsShown() and id and last==BT.L.relic_hint)
        local original,dy=id,orb.point[5]
        driver:GetScript("OnUpdate")(driver,.45)
        assert(orb.point[5]~=dy)
        orb:Click();assert(id and id~=original)
        orb:GetScript("OnMouseWheel")(orb,1)
        driver:GetScript("OnUpdate")(driver,.1)
        assert(orb.scale>1)
        orb:Click("RightButton");assert(not driver:IsShown() and not orb:IsShown() and id==nil)
        C_SuperTrack={IsSuperTrackingUserWaypoint=function() return true end}
        C_Navigation={GetFrame=function()return UIParent end,HasValidScreenPosition=function()return true end,
          WasClampedToScreen=function()return clamped end,GetDistance=function()return 28 end}
        SlashCmdList.BLACKTIDE("test relic pin")
        assert(orb:IsShown() and orb.scale<1 and orb.point[3]=="BOTTOMLEFT")
        clamped=true;driver:GetScript("OnUpdate")(driver,.1);assert(not orb:IsShown())
        clamped=false;driver:GetScript("OnUpdate")(driver,.1);assert(orb:IsShown())
        do
          local oldMap,oldPoint,pn,nu=C_Map,UiMapPoint,BT.PlacedNotes,BT.PlacedNotesUI
          local note={id="local",mapID=1413,x=.51,y=.42}
          local point,busy,tracking,read,sets=nil,true,false,false,0
          BT.PlacedNotes={Nearest=function() return note end}
          BT.PlacedNotesUI={Read=function() read=true end}
          UiMapPoint={CreateFromCoordinates=function(map,x,y)
            return {uiMapID=map,position={GetXY=function()return x,y end}}
          end}
          C_Map={GetUserWaypoint=function()return point end,
            SetUserWaypoint=function(p) point=p;sets=sets+1 end,
            -- Some clients do not drop tracking when clearing the waypoint.
            ClearUserWaypoint=function()point=nil end}
          C_SuperTrack={IsSuperTrackingAnything=function()return busy or tracking end,
            IsSuperTrackingUserWaypoint=function()return tracking end,
            SetSuperTrackedUserWaypoint=function(v)tracking=v end}
          BT.Relic.Stop()
          BT.Relic.Sync(note)
          assert(not point and not driver:IsShown(),"keep active quest")
          SlashCmdList.BLACKTIDE("test relic pin")
          assert(last==BT.L.relic_busy and sets==0)
          busy=false
          BT.Relic.Sync(note);BT.Relic.Sync(note)
          assert(point.uiMapID==1413 and sets==1 and tracking and BT.Relic.Follows(note))
          local x,y=point.position:GetXY()
          assert(x==note.x and y==note.y)
          driver:GetScript("OnUpdate")(driver,.1)
          assert(orb:IsShown() and orb.point[3]=="BOTTOMLEFT")
          orb:Click();assert(read)
          BT.Relic.Sync(nil)
          assert(not point and not tracking and not driver:IsShown(),"leaving releases tracking before clearing our pin")
          SlashCmdList.BLACKTIDE("test relic pin")
          assert(tracking and sets==2)
          local custom=UiMapPoint.CreateFromCoordinates(1413,.40,.10)
          point=custom
          BT.Relic.Sync(note);BT.Relic.Sync(nil)
          assert(point==custom and sets==2 and not driver:IsShown(),"preserve replacement waypoint")
          point=nil;tracking=false
          BT.Relic.Sync(note);combat()
          assert(not point and not driver:IsShown())
          BT.Relic.Sync(nil)
          -- The subzone rejects waypoints. Its parent stores a rounded vector without GetXY.
          local east,north=0,10
          BT.PlacedNotes.Nearest=function() return note,east,north,10 end
          BT.PlacedNotes.api={WorldPosition=function(map,x,y)
            local size=map==1413 and 1000 or 2000
            return 1,2000-y*size,2000-x*size
          end}
          C_Map.CanSetUserWaypointOnMap=function(map)return map==12 end
          C_Map.GetMapInfo=function()return {parentMapID=12}end
          C_Map.SetUserWaypoint=function(p)
            local x,y=p.position:GetXY()
            point={uiMapID=p.uiMapID,position={x=x+.00003,y=y}}
          end
          local prevAxis=methods.SetCameraOrientationByAxisVectors
          local axis
          methods.SetCameraOrientationByAxisVectors=function(_,x,y) axis={x,y} end
          UIParent:SetSize(1600,900)
          UIParent.GetCenter=function()return 800,450 end
          SlashCmdList.BLACKTIDE("test relic")
          assert(point and point.uiMapID==12 and math.abs(point.position.y-.21)<.0001)
          driver:GetScript("OnUpdate")(driver,.1)
          assert(not orb:IsShown(),"a waypoint behind the player is hidden")
          UIParent.GetCenter=function()return 1060,450 end
          driver:GetScript("OnUpdate")(driver,.1)
          assert(orb:IsShown() and axis,"parent waypoint projects to screen")
          local x,y=axis[1],axis[2]
          driver:GetScript("OnUpdate")(driver,.4)
          assert(x==axis[1] and y==axis[2],"no timer-driven scroll rotation")
          east,north=10,0
          driver:GetScript("OnUpdate")(driver,.1)
          assert(math.abs(axis[2]-y)>.5,"viewpoint controls scroll orientation")
          local oldTime,now=GetTime,100
          GetTime=function()return now end
          local function advance(dt)
            now=now+dt
            driver:GetScript("OnUpdate")(driver,dt)
          end
          do
            do
              local calls=0
              local point={map=0,n=10,w=20,studio={Terrain=function(world,n,w)
                calls=calls+1
                return n+2*w
              end}}
              local dz=BT.Relic.StudioDelta
              assert(dz(point,4,3)==-5 and dz(point,4,3)==-5 and calls==2)
              assert(dz(point,-4,-3)==5 and calls==3)
              point.studio.Terrain=function() error("unavailable") end
              assert(not dz(point,1,1) and not dz(nil,1,1))
              local clarity=BT.Relic.Clarity
              assert(clarity(40)==0 and clarity(27.5)==.5 and clarity(15)==1 and clarity(5)==1)
              local hill={map=0,n=0,w=0,studio={Terrain=function(_,n,w)
                return w>8 and w<12 and 4 or 0
              end}}
              assert(BT.Relic.HillBlocks(hill,20,0,20))
              assert(not BT.Relic.HillBlocks(hill,0,20,20))
              assert(not BT.Relic.HillBlocks(nil,20,0,20))
              local delta=BT.Relic.TerrainDelta
              local low={mapID=1427,x=.352,y=.296}
              local high={mapID=1427,x=.346,y=.284}
              local drop=delta(low,1427,high.x,high.y)
              assert(drop< -2 and drop== -delta(high,1427,low.x,low.y))
              assert(delta(high,1427,high.x,high.y)==0)
              assert(delta(low,1427,.35,.289)>drop and delta(low,1427,.35,.289)<0)
              assert(delta(low,1427,.36,.296)==0 and delta(low,1428,high.x,high.y)==0)
            end
            local db,nowFn=BT.db.relicRelief,BT.Now
            BT.Now=function()return now end
            local function height() return orb.point[5]*orb.scale end
            local baseline=height()
            SlashCmdList.BLACKTIDE("test relic down")
            advance(.5)
            assert(height()<baseline-12,"uphill calibration lowers the projected scroll")
            for i=1,4 do orb:GetScript("OnMouseWheel")(orb,-1) end
            advance(.5)
            local lowered=height()
            local _,patch=next(BT.db.relicRelief)
            assert(#patch==1 and lowered<baseline-50,"wheel updates one sample")
            east,north=-10,0
            advance(.5)
            assert(math.abs(height()-baseline)<10,"opposite slope stays independent")
            east=10
            advance(.5)
            assert(math.abs(height()-lowered)<10,"returning restores the local slope")
            SlashCmdList.BLACKTIDE("test relic reset")
            advance(.5)
            assert(math.abs(height()-baseline)<10 and next(BT.db.relicRelief)==nil,"reset clears only this patch")
            BT.db.relicRelief,BT.Now=db,nowFn
          end
          tracking=false;advance(.1);assert(not orb:IsShown())
          tracking=true;advance(.1)
          assert(orb:IsShown(),"brief tracking loss recovers without losing the pin")
          point=nil;tracking=false
          BT.Relic.Sync(note)
          assert(not driver:IsShown() and not point,"lost waypoint waits before retry")
          now=now+2;BT.Relic.Sync(note);advance(.1)
          assert(point and orb:IsShown(),"auto-cleared pin returns in the same visit")
          tracking=false;advance(.1);advance(1)
          assert(not driver:IsShown() and not point)
          now=now+2;BT.Relic.Sync(note);advance(.1)
          assert(orb:IsShown(),"tracking can resume after a sustained loss")
          local distance,valid=2,false
          BT.PlacedNotes.Nearest=function() return note,distance,0,distance end
          C_Navigation.HasValidScreenPosition=function()return valid end
          advance(.1);assert(not orb:IsShown())
          distance=6;advance(.1)
          assert(not point,"refresh a stale near-field marker when backing away")
          valid=true;now=now+2;BT.Relic.Sync(note);advance(.1)
          assert(orb:IsShown(),"backing away restores the projected scroll")
          orb:Click("RightButton");now=now+20;BT.Relic.Sync(note)
          assert(not driver:IsShown() and not point,"explicit dismissal survives retries")
          BT.Relic.Sync(nil);BT.Relic.Sync(note);advance(.1)
          assert(orb:IsShown(),"next visit resets explicit dismissal")
          local oldZoom=GetCameraZoom
          GetCameraZoom=function()return 2 end
          advance(.1)
          local closeScale=orb.scale
          GetCameraZoom=function()return 30 end
          advance(.1)
          assert(orb.scale<closeScale and orb.alpha>0,"zoom reduces apparent size away from the player")
          distance=58;advance(.1)
          assert(orb.scale>=.38 and closeScale>=.75,"enlarged world scroll at both ends of the range")
          distance=6
          GetCameraZoom=oldZoom
          for visit=1,3 do
            BT.Relic.Sync(nil)
            assert(not tracking and not point and not orb:IsShown())
            BT.Relic.Sync(note);advance(.1)
            assert(orb:IsShown() and tracking and id,"repeat visits restore the 3D model")
          end
          valid=false;advance(.1);advance(4.1)
          assert(not point and not tracking,"discard a stalled screen position")
          valid=true;now=now+2;BT.Relic.Sync(note);advance(.1)
          assert(orb:IsShown(),"fresh valid position after a stalled visit")
          GetTime=oldTime
          methods.SetCameraOrientationByAxisVectors=prevAxis
          BT.Relic.Sync(nil)
          assert(not point and not tracking,"release normalized parent pin")
          C_Map.CanSetUserWaypointOnMap=function()return false end
          C_Map.GetMapInfo=function()return nil end
          SlashCmdList.BLACKTIDE("test relic pin")
          assert(last:find("CanSetUserWaypointOnMap 1413",1,true) and not driver:IsShown())
          BT.Relic.Sync(nil)
          BT.PlacedNotes.Enabled=function()return true end
          BT.PlacedNotes.TestPin=function()return nil end
          tracking=true
          SlashCmdList.BLACKTIDE("test relic pin")
          assert(last==BT.L.relic_none and not driver:IsShown(),"no unrelated waypoint or preview hint")
          tracking=false
          BT.PlacedNotes.TestPin=function()return note end
          BT.PlacedNotes.Nearest=function() return nil end
          C_Map.CanSetUserWaypointOnMap=function()return true end
          SlashCmdList.BLACKTIDE("test relic pin")
          assert(last==BT.L.relic_calibrate and tracking and BT.Relic.Follows(note))
          BT.Relic.Sync(nil)
          C_Map,UiMapPoint,BT.PlacedNotes,BT.PlacedNotesUI=oldMap,oldPoint,pn,nu
          C_SuperTrack={IsSuperTrackingUserWaypoint=function()return true end}
          SlashCmdList.BLACKTIDE("test relic pin")
        end
        C_Navigation=nil;driver:GetScript("OnUpdate")(driver,.1)
        assert(not driver:IsShown() and last==BT.L.relic_pin)
        SlashCmdList.BLACKTIDE("test relic")
        combat();assert(not driver:IsShown())
        missing=true
        SlashCmdList.BLACKTIDE("test relic")
        assert(orb:IsShown() and last==BT.L.relic_flat)
        SlashCmdList.BLACKTIDE("test relic off")
        assert(not driver:IsShown() and not orb:IsShown())
        UIParent=root
        C_Navigation,C_SuperTrack,BT.Print,methods.CreateActor,BT.On=oldNav,oldTrack,oldPrint,oldCreate,oldOn
      end
      BT.BossKills,BT.Alerts=oldBoss,oldAlerts
    end
    do
      local version, combat, welcome = BT.Config.version, InCombatLockdown, BT.Welcome
      BT.Welcome={IsOpen=function() return false end}
      local oldRoleIcon=BT.SetRoleIcon
      BT.SetRoleIcon=noop
      BT.Config.version="1.14.0-beta1"
      assert(loadfile("WhatsNew.lua"))("Blacktide",BT)
      pending=nil
      BT.db.setupPending=true
      handlers.PLAYER_LOGIN()
      assert(not pending and BT.db.newsSeen==BT.Config.version)
      BT.db.setupPending,BT.db.newsSeen=nil,nil
      InCombatLockdown=function() return true end
      handlers.PLAYER_LOGIN()
      pending()
      assert(not BT.db.newsSeen)
      InCombatLockdown=function() return false end
      handlers.PLAYER_LOGIN()
      local news, open = nil, BT.News.Open
      BT.News.Open=function() news=open() end
      pending()
      BT.News.Open=open
      BT.SetRoleIcon=oldRoleIcon
      assert(news:IsShown())
      news.OnWindowShow()
      local started=0
      BT.Welcome.Open=function() started=started+1 end
      news.ctx.onAction("ACCEPT")
      assert(started==1)
      pending=nil
      handlers.PLAYER_LOGIN()
      assert(not news:IsShown() and not pending)
      SlashCmdList.BLACKTIDE("news")
      assert(news:IsShown())
      news.ctx.onAction("BACK")
      assert(started==1 and not news:IsShown())
      BT.Config.version,InCombatLockdown,BT.Welcome=version,combat,welcome
    end
    BT.db,BT.Settings,BT.SOUND_CHANNELS,BT.On,BT.After,GetCVar=db,settings,channels,on,after,get
  end
  do
    for deg=0,359 do
      local a=math.rad(deg)
      local x,y=BT.Main.MinimapOffset(a,160,120,"SQUARE")
      assert(math.abs(math.max(math.abs(x)/85,math.abs(y)/65)-1)<1e-6)
      x,y=BT.Main.MinimapOffset(a,160,160,nil)
      assert(math.abs(x*x+y*y-85*85)<1e-5)
    end
    local old=BT.db.noticeEffect
    BT.db.noticeEffect="tentacles"
    local sample=BT.Main.BuildNoticeSample(UIParent)
    local effect
    for _,f in ipairs(frames) do if f.parent==sample and rawget(f,"arms") then effect=f end end
    assert(effect and #effect.arms==4)
    effect:SetSize(44,44)
    local tick=effect:GetScript("OnUpdate")
    tick(effect,1.6)
    for _,arm in ipairs(effect.arms) do
      assert(arm:IsShown() and #arm.cups==2 and arm:GetWidth()>20)
      assert(arm.cups[1].rim:GetWidth()>arm.cups[1].hole:GetWidth() and arm.tip.alpha>=.47)
    end
    local x=effect.arms[1].tip.point[4]
    tick(effect,.1)
    assert(effect.arms[1].tip.point[4]~=x)
    BT.db.noticeEffect="glow"
    tick(effect,.1)
    assert(not effect.arms[1]:IsShown())
    sample:SetEffect("off")
    assert(not effect:IsShown())
    sample:SetEffect("tentacles")
    assert(effect:IsShown() and BT.db.noticeEffect=="glow")
    sample:Hide()
    BT.db.noticeEffect=old
  end
  local selectedSkin, savedPrint = BT.db.skin, BT.Print
  local skinNotice
  BT.Print=function(msg) skinNotice=msg end
  SlashCmdList.BLACKTIDE("skin " .. (useHorde and "blacktide" or "horde"))
  assert(BT.db.skin~=selectedSkin and BT.Skins.Current().id==selectedSkin and skinNotice=="skin_reload")
  assert(BT.db.hordeSkinOptIn==(not useHorde and true or nil))
  SlashCmdList.BLACKTIDE("skin invalid")
  assert(BT.db.skin~=selectedSkin and skinNotice=="/bt skin blacktide|horde")
  SlashCmdList.BLACKTIDE("skin " .. selectedSkin)
  assert(BT.db.skin==selectedSkin)
  assert(BT.db.hordeSkinOptIn==(useHorde and true or nil))
  BT.Print=savedPrint
  BT.Main.SetTabAlert("announce",3)
  BT.Main.OpenTab("announce")
  BT.Main.OpenTab("players")
  assert(main)
  main.OnWindowShow()
  assert(BT.Main.IsTabShown("players"),"member skips War Council")
  local buttons={}
  for _,f in ipairs(frames) do
    if f.kind=="Button" and ((not useHorde and type(rawget(f,"tabBar"))=="table") or
      (useHorde and rawget(f,"baseY")~=nil and f.parent==main)) then buttons[#buttons+1]=f end
  end
  assert(#buttons==7,"Company Vault is a main tab")
  local function assertVisibleTabs(expected)
    local count=0
    for i,b in ipairs(buttons) do
      if b:IsShown() then
        count=count+1
        if not useHorde then
          local x = expected==6 and 26+(count-1)*139 or (count==1 and 26 or 26+150+(count-2)*114)
          assert(b.tabX==x, "horizontal tabs reflow without gaps")
          assert(b:GetWidth()==(expected==7 and i==1 and 150 or expected==7 and 114 or 139))
        else
          assert(b.baseY==-54-(count-1)*52,"side tabs reflow without gaps")
        end
      end
    end
    assert(count==expected)
    assert(buttons[1]:IsShown()==(expected==7))
    if useHorde then
      assert(main.padRB.point[5]==-54-(expected-1)*52-48-18)
    end
  end
  assertVisibleTabs(6)
  assert(buttons[1].locked and not panels.announce:IsShown())
  assert(not main.padLB:IsShown() and not main.padRB:IsShown())
  padActive=true
  BT.UI.PadChanged()
  assert(main.padLB:IsShown() and main.padRB:IsShown())
  assert(main.padLB.alpha==0.5 and main.padRB.alpha==1)
  assert(main.padLB:GetText()==BT.UI.PadIcon("PADLSHOULDER",useHorde and 26 or 18,"LB"))
  assert(main.padRB:GetText()==BT.UI.PadIcon("PADRSHOULDER",useHorde and 26 or 18,"RB"))
  main.ctx.onAction("PREV")
  assert(BT.Main.IsTabShown("players"),"LB stops before the hidden War Council")
  buttons[1]:Click()
  assert(BT.Main.IsTabShown("players"),"mouse cannot select locked tab")
  main.ctx.onAction("NEXT")
  assert(BT.Main.IsTabShown("vault") and panels.vault:IsShown(),"Company Vault before Campfire")
  main.ctx.onAction("NEXT")
  assert(BT.Main.IsTabShown("roleplay") and panels.roleplay:IsShown())
  main.ctx.onAction("NEXT")
  assert(BT.Main.IsTabShown("professions"))
  main.ctx.onAction("NEXT")
  assert(BT.Main.IsTabShown("spoils"),"member can navigate to Spoils")
  assert(buttons[6]:IsShown() and panels.spoils:IsShown())
  BT.Main.OpenTab("spoils")
  assert(BT.Main.IsTabShown("spoils"),"member read access")
  main.ctx.onAction("NEXT")
  assert(BT.Main.IsTabShown("settings"))
  assert(main.padLB.alpha==1 and main.padRB.alpha==0.5,"Settings stays last")
  main.ctx.onAction("PREV")
  assert(BT.Main.IsTabShown("spoils"))
  main.ctx.onAction("PREV")
  assert(BT.Main.IsTabShown("professions") and main.padRB.alpha==1)
  buttons[2]:Click()
  officer=true
  BT.Main.RefreshLocks()
  assertVisibleTabs(7)
  assert(BT.Main.IsTabShown("players"),"promotion preserves current tab")
  do
    local savedLabels,oldGuild,oldIdentity,oldTrim=BT.ModuleLabels,GetGuildInfo,BT.Identity,BT.Trim
    local rank=1
    GetGuildInfo=function() return "Demo",nil,rank end
    BT.Identity=function() return "demo" end
    BT.Trim=function(v) return v:match("^%s*(.-)%s*$") end
    assert(loadfile("Modules.lua"))("BlacktideDev",BT)
    assert(loadfile("ModuleLabels.lua"))("BlacktideDev",BT)
    local labels=BT.ModuleLabels
    local original=BT.L.tab_spoils
    local openWindow,admin,namesWindow
    local priorWindow,priorAdmin=BT.UI.Window,BT.RaidPointsAdministration
    BT.UI.Window=function(...) openWindow=origWindow(...);return openWindow end
    assert(loadfile("RaidPointsAdministration.lua"))("BlacktideDev",BT)
    BT.RaidPointsAdministration.Open()
    admin=openWindow
    admin.ctx.onAction("RIGHT")
    namesWindow=openWindow
    assert(namesWindow~=admin and namesWindow:IsShown(),"rank 1 opens local labels from Administration")
    namesWindow.ctx.onAction("DOWN")
    namesWindow.ctx.onAction("ACCEPT")
    namesWindow.ctx.onAction("ALT2")
    namesWindow.ctx.onAction("BACK")
    rank=2;openWindow=admin
    admin.ctx.onAction("RIGHT")
    assert(namesWindow:IsShown(),"recognized officers can preview local tab names")
    namesWindow.ctx.onAction("BACK")
    admin.ctx.onAction("BACK")
    rank=1
    BT.UI.Window,BT.RaidPointsAdministration=priorWindow,priorAdmin
    assert(labels.Set("raidRewards","Raid Night") and labels.Get("tab_spoils")=="Raid Night")
    if not useHorde then assert(buttons[6].label:GetText()=="Raid Night") end
    assert(BT.L.tab_spoils==original and not BT.db.moduleLabels,"preview never replaces translations or stores a setting")
    assert(not labels.Set("raidRewards","|cffffffffFake") and not labels.Set("raidRewards",string.rep("x",21)))
    assert(not labels.Set("chat","Fake"))
    rank=2;officer=false
    assert(not labels.Set("raidRewards","Bad") and not labels.Get("tab_spoils"))
    rank=0;officer=true
    assert(labels.Set("social","Camp") and labels.Get("tab_roleplay")=="Camp")
    assert(labels.Set("social","") and not labels.Get("tab_roleplay"))
    BT.ModuleLabels,GetGuildInfo,BT.Identity,BT.Trim=savedLabels,oldGuild,oldIdentity,oldTrim
  end
  assert(main.padLB.alpha==1,"unlocking War Council re-enables LB")
  if not useHorde then
    local bar=buttons[2].tabBar
    local tick=bar:GetScript("OnUpdate")
    if tick then tick(bar,.16) end
    assert(bar.indicatorX==buttons[2].tabX+3 and bar.indicatorW==buttons[2]:GetWidth()-6)
  end
  buttons[1]:Click()
  assert(BT.Main.IsTabShown("announce"))
  assert(main.padLB.alpha==0.5 and main.padRB.alpha==1)
  main.ctx.onAction("PREV")
  assert(BT.Main.IsTabShown("announce"),"LB stops at War Council for officers")
  if not useHorde then
    assert(main.crest:GetWidth()==26 and main.title:GetText()=="Blacktide")
    assert(main.plaque:GetHeight()==36 and main.content.point[3]==34)
    local bar=buttons[1].tabBar
    assert(bar.indicator:IsShown() and bar.selectedTab==buttons[1])
    local tick=bar:GetScript("OnUpdate")
    if tick then tick(bar,.16) end
    assert(bar.indicatorX==buttons[1].tabX+3)
    local x=bar.indicatorX
    buttons[2]:Click()
    tick=assert(bar:GetScript("OnUpdate"))
    tick(bar,.05)
    assert(bar.indicatorX>x and bar.indicatorX<buttons[2].tabX+3)
    local middle=bar.indicatorX
    buttons[3]:Click()
    assert(bar.indicatorX==middle)
    bar:GetScript("OnUpdate")(bar,.16)
    assert(bar.indicatorX==buttons[3].tabX+3 and not bar:GetScript("OnUpdate"))
    buttons[1]:Click()
    bar:GetScript("OnUpdate")(bar,.16)
    assert(main:GetWidth()==892)
    buttons[2]:Click()
    assert(main:GetWidth()==892,"switching away from War Council preserves width")
    buttons[1]:Click()
    assert(buttons[1].badge:IsShown() and buttons[1].badge:GetText()=="3")
    BT.Main.SetTabAlert("announce",0)
    assert(not buttons[1].badge:IsShown())
    panels.announce.titleKey="qd_intel"
    BT.Main.UpdateTitle()
    assert(main.sectionTitle:GetText()=="qd_intel")
    assert(main.title:GetText()=="Blacktide")
    local right=0
    for _,b in ipairs(buttons) do
      assert(b.point[2]>=right)
      right=b.point[2]+b:GetWidth()
    end
    assert(right<=866,"tabs remain inside the bar with LB/RB space")
  else
    assert(main.crest:GetWidth()==118 and not main.sectionTitle)
    assert(buttons[1].icon and buttons[1].active)
    local names={"warCouncil","roster","companyVault","campfire","workshop","spoilsOfWar","settings"}
    for i,name in ipairs(names) do
      local ico=buttons[i].icon
      local path=i==3 and "Media/quarterdeck/warCouncil/coffers" or "Media/tabs/"..name
      assert(ico.texture=="Interface\\AddOns\\Blacktide\\"..path:gsub("/","\\"))
      assert(ico.texCoord[1]==0 and ico.texCoord[2]==1 and ico.texCoord[3]==0 and ico.texCoord[4]==1,"the complete icon frame remains visible")
      local f=assert(io.open(path..".tga","rb"))
      local hdr=f:read(18); f:close()
      assert(hdr:byte(3)==2 and hdr:byte(13)==0 and hdr:byte(14)==1 and hdr:byte(15)==0 and hdr:byte(16)==1 and hdr:byte(17)==32,"256x256 RGBA tab art")
    end
  end
  local miniCount
  BT.Main.minimapBtn={SetAlert=function(_,n) miniCount=n end}
  BT.Main.bountyAlert=1
  BT.Main.SetCouncilAlerts(0,2)
  assert(BT.Main.qdAlert==2 and miniCount==3)
  do
    local oldPit=BT.GamePit
    BT.GamePit={PendingInvites=function() return {{},{}} end}
    BT.Main.UpdateGamePitAlert()
    assert(miniCount==5,"pending games add to the minimap count")
    BT.GamePit.PendingInvites=function() return {} end
    BT.Main.UpdateGamePitAlert()
    assert(miniCount==3,"clearing invitations preserves other alerts")
    BT.GamePit=oldPit
  end
  if not useHorde then
    assert(buttons[1].badge:GetText()=="2" and buttons[1].alertBg:IsShown())
  end
  BT.Main.SetCouncilAlerts(1,2)
  assert(BT.Main.qdAlert==3 and miniCount==4)
  BT.Main.SetCouncilAlerts(0,0)
  assert(BT.Main.qdAlert==0 and miniCount==1)
  if not useHorde then assert(not buttons[1].alertBg:IsShown() and not buttons[1].badge:IsShown()) end
  officer=false
  BT.Main.SetCouncilAlerts(3,2)
  assert(BT.Main.qdAlert==0 and miniCount==1)
  BT.Main.RefreshLocks()
  assert(BT.Main.IsTabShown("players"),"demoted officer no longer sees War Council")
  assert(main.padLB.alpha==0.5)
  assertVisibleTabs(6)
  assert(not panels.announce:IsShown())
  if not useHorde then
    local bar=buttons[2].tabBar
    local tick=bar:GetScript("OnUpdate")
    if tick then tick(bar,.16) end
    assert(bar.indicatorX==buttons[2].tabX+3 and bar.indicatorW==buttons[2]:GetWidth()-6)
  end
  BT.Vault=priorVault
  BT.UI.Window=origWindow
  BT.GamePad.UIActive=savedUIActive
  SlashCmdList,_G.BlacktideToggle,_G.BlacktideOpenTab=savedSlash,savedToggle,savedOpen
end
print("Main tabs: layout, hidden officer destination, rank changes, alerts, mouse, LB/RB and nested title OK")

-- The accounting view can render standalone for callers without the main frame.
do
  local oldWindow,oldList,oldPrint=BT.UI.Window,BT.UI.VList,BT.Print
  local oldMain=BT.Main
  BT.RealOfficerSelf=function() return true end
  BT.Main=nil
  local window,list,accepted,view,pasted
  BT.UI.Window=function(...)window=oldWindow(...);return window end
  BT.UI.VList=function(...)list=oldList(...);return list end
  BT.Print=function(msg) accepted=msg end
  BT.RaidPoints={
    MaxBytes=131072,View=function()return view end,
    ImportPasted=function(raw)pasted=raw;return false end,
    AwardCost=function(b) return math.min(20,b) end,
    AttendanceBalance=function(p,b) return math.min(p==1 and 40 or 60,b+(p==1 and 5 or 10)) end,
  }
  local oldProgress,oldGuid,oldIdentity,oldNow=BT.RaidProgress,UnitGUID,BT.Identity,BT.Now
  local opened=false
  UnitGUID=function() return "demo" end
  BT.Identity=function() return "test" end
  BT.Now=function() return 6000 end
  BT.RaidProgress={revision=1,Week=function() return 0,"Week" end,
    NextCrew=function() return "red" end,
    Rows=function(s)
      local open=s.raid~=nil and s.raid~=false
      local rows={{raidName="Onyxia's Lair",title="Onyxia's Lair",open=open,attempts=2,balance="1/?",
        action=function() s.raid="ony" end}}
      if open then rows[2]={main=s.crew,crew=s.week and "week" or "all",balance=1,action=function() opened=true end} end
      return rows
    end}
  do -- the team crests and change requests (handlers are tested in tests/raid_teams.lua)
    local comms,on=BT.Comms or {},BT.On
    BT.Comms=comms
    local register=comms.On
    comms.On=function() end
    BT.On=BT.On or function() end
    assert(loadfile("RaidTeams.lua"))("BlacktideDev",BT)
    comms.On,BT.On=register,on
    BT.PlayerTag=BT.PlayerTag or function(name) return name end
    BT.RoleTexture=BT.RoleTexture or function(code) return "roles\\"..code end
  end
  assert(loadfile("RaidPointsUI.lua"))("BlacktideDev",BT)
  do
    -- a teammate's wishlist: what they shared (no Guilds of WoW here)
    local oldShare=BT.GoWShare
    BT.GoWShare={Wishes=function(n) return n=="Ana" and {19019,19019,18205} or nil end,
      SameCharacter=function(a,b) return a==b end}
    local rows=BT.RaidPoints.MemberWishlist("Ana")
    assert(#rows==2 and #BT.RaidPoints.MemberWishlist("Bo")==0,"a teammate's shared wishlist, each item once")
    -- the raider card: who, the gear their Blacktide shared, their wishlist
    local oldGear,oldRoster=BT.Gear,BT.roster
    BT.Gear={SLOTS={1,2},SlotName=function(s) return "slot"..s end,Link=function(g) return "item:"..g.item end,
      Of=function(n) return n=="Ana" and {at=1,slots={[1]={item=19019}}} or nil end,ItemLevel=function() return 60 end}
    BT.roster={Ana={class="MAGE",level=60,rank="Grunt",rankIndex=8}}
    assert(loadfile("RaiderCard.lua"))("BlacktideDev",BT)
    BT.RaiderCard.Embed(CreateFrame("Frame"),0,700,490,nil)
    assert(BT.RaiderCard.Show("Ana") and BT.RaiderCard.Shown(),"the raider card opens, in the window")
    assert(BT.RaiderCard.Action("RIGHT") and BT.RaiderCard.Action("DOWN"),"the controller moves on the card")
    BT.RaiderCard.Hide()
    assert(not BT.RaiderCard.Shown(),"and closes")
    -- the raid declaration window: the roster's role marked, the switch, confirm
    local oldLR=BT.LootRoll
    local declared
    BT.LootRoll={Declare=function(spec,active) declared={spec,active};return true end}
    local savedTexture=C_Texture
    if useHorde then
      C_Texture={GetAtlasInfo=function(atlas)
        if atlas:find("gamepad-press&hold-",1,true)==1 then
          return {leftTexCoord=.25,rightTexCoord=.5,topTexCoord=.5,bottomTexCoord=.75}
        end
      end}
    end
    assert(loadfile("DeclareUI.lua"))("BlacktideDev",BT)
    BT.DeclareUI.Ask({ml="Lead",phase=2,crew="Raid Team Argenthum",spec="healer",state="ask",active=false})
    local dw=BT.DeclareUI.Window()
    C_Texture=savedTexture
    if useHorde then assert(dw.nativeRing and dw.gold.alpha==0 and not dw.flash:IsShown()) end
    assert(dw and dw:IsShown(),"the declaration window opens")
    local oldTime,oldFocus,oldUIActive=GetTime,BT.GamePad.HasFocus,BT.GamePad.UIActive
    local clock=10
    GetTime=function() return clock end
    BT.GamePad.HasFocus=function() return true end
    BT.GamePad.UIActive=function() return true end
    local hold=dw.hold.scripts.OnClick
    local tick=dw.switch.scripts.OnUpdate
    hold(nil,nil,true)
    clock=10.375; tick()
    local function checkTrail(quarters)
      if useHorde then
        assert(#dw.ring==0 and #dw.trailRows==44)
        assert(dw.gold:GetWidth()==22 and dw.flash:GetWidth()==22 and dw.gold.point[1]=="CENTER")
        for _,row in ipairs(dw.trailRows) do
          local quadrant=row.side==0 and (row.y<11 and 1 or 2) or (row.y<11 and 4 or 3)
          local lit=quarters<4 and quadrant<=quarters
          assert(row.t:IsShown()==lit and row.t.alpha==.64)
          if lit then
            assert(row.width==11 and row.t.texCoord[1]==(row.side==0 and .375 or .25))
            assert(row.t.point[4]==(row.side==0 and 14 or 3) and row.t.point[5]==-3-row.y)
          end
        end
      else
        for i,arc in ipairs(dw.ring) do assert(arc.alpha==(i<=quarters*16 and 1 or .5)) end
      end
    end
    checkTrail(1)
    if useHorde then
      assert(not dw.spark:IsShown() and dw.nativeRing.rotation==-math.pi/2)
    else
      assert(dw.spark:IsShown() and dw.spark.point[4]==12,"quarter hold reaches three o'clock")
    end
    clock=10.75; tick()
    assert(dw.knob.point[4]==141)
    checkTrail(2)
    if useHorde then
      assert(dw.disc.rotation==-math.pi and dw.nativeRing.rotation==-math.pi and dw.gold.alpha==0)
      assert(dw.gold.alpha==0 and not dw.flash:IsShown())
    else
      assert(dw.spark.point[5]==12 * -1,"half hold follows X")
    end
    clock=11.125; tick()
    checkTrail(3)
    hold(nil,nil,false)
    clock=11.4; tick()
    assert(dw.knob.point[4]==0,"early release returns to off")
    if useHorde then assert(dw.nativeRing.rotation==0) end
    checkTrail(0)
    hold(nil,nil,true)
    clock=12.95; tick()
    if useHorde then assert(dw.gold.alpha==.64 and dw.flash:IsShown()) end
    if useHorde then assert(dw.nativeRing.rotation==-2*math.pi) end
    checkTrail(4)
    assert(dw.knob.point[4]==282 and not dw.spark:IsShown() and dw.knobText:GetText()==BT.L.no,"wait for release")
    hold(nil,nil,false)
    assert(dw.knobText:GetText()==BT.L.yes and not declared,"release selects on without submitting")
    hold(nil,nil,true);hold(nil,nil,false)
    clock=13.3; tick()
    do
      local live=BT.DeclareUI.Info()
      local create, mixin = CreateFrame, InputIconTextureMixin
      local started, stopped = 0,0
      InputIconTextureMixin={
        BeginHold=function(_,duration) assert(duration==1.5); started=started+1 end,
        EndHold=function() stopped=stopped+1 end,
      }
      CreateFrame=function(kind,name,parent,template,...)
        local f=create(kind,name,parent,template,...)
        if template=="InputIconTextureFrameTemplate" then
          f.SetInputKey=function(_,key) assert(key==(GAMEPAD_FACE_LEFT or "PAD3")) end
          f.SetIsHoldAction=function(_,enabled) assert(enabled) end
          f.BeginHold,f.EndHold=InputIconTextureMixin.BeginHold,InputIconTextureMixin.EndHold
          f.SpinnerTip,f.LoadBarGlow=make("Texture"),make("Texture")
          f.SetHoldState=function(self,state) self.lit=state; self.SpinnerTip:SetShown(state) end
          f.HoldAnim={GetScript=function() return function() f:SetHoldState(false) end end,
            SetScript=function(self,key,fn) self[key]=fn end}
        end
        return f
      end
      local sample=BT.DeclareUI.TestHold()
      CreateFrame,InputIconTextureMixin=create,mixin
      assert(sample.holdIcon and #sample.ring==0 and not rawget(sample,"trailRows"))
      assert(sample and sample:IsShown() and sample.ctx.secure.ALT~=dw.ctx.secure.ALT)
      sample.hold.scripts.OnClick(nil,nil,true)
      clock=15
      sample.switch.scripts.OnUpdate()
      local icon=sample.holdIcon
      icon.HoldAnim:OnFinished()
      assert(icon.scale==1.1 and icon.feedback:IsShown())
      icon.feedback.scripts.OnUpdate(icon.feedback,.26)
      assert(icon.scale==1 and icon.feedback:IsShown())
      sample.switch.scripts.OnUpdate()
      assert(icon.lit and not icon.SpinnerTip:IsShown() and icon.LoadBarGlow.alpha==1)
      sample.hold.scripts.OnClick(nil,nil,false)
      assert(not icon.lit)
      assert(not icon.feedback:IsShown() and not icon.feedback.scripts.OnUpdate)
      assert(started==1 and stopped==1)
      assert(sample.knobText:GetText()==BT.L.yes and dw.knobText:GetText()==BT.L.no)
      sample.ctx.onAction("ACCEPT")
      assert(not declared and not sample:IsShown() and BT.DeclareUI.Info()==live)
    end
    GetTime,BT.GamePad.HasFocus,BT.GamePad.UIActive=oldTime,oldFocus,oldUIActive
    dw.ctx.onAction("ACCEPT")
    assert(declared and declared[1]=="healer" and declared[2]==false,"the roster's role, Dad KP off unless switched on")
    BT.DeclareUI.Ask({ml="Lead",phase=2,crew="Raid Team Argenthum",spec="healer",state="ok",active=false})
    local oldSession, tag = BT.RaidPointsSession, BT.PlayerTag
    BT.PlayerTag=function(name) return name end
    BT.RaidPointsSession={QuickPeople=function() return {},2,"Red" end,
      QuickUnknown=function() return {{name="Guest",guild="Other"}} end}
    BT.DeclareUI.Board()
    local board
    for _,frame in ipairs(frames) do if rawget(frame,"pendingCount") then board=frame end end
    assert(board and board.pendingCount==1 and board.alert:IsShown(),"pending approval stands out")
    BT.RaidPointsSession.QuickUnknown=function() return {} end
    BT.DeclareUI.RefreshBoard()
    assert(board.pendingCount==0 and not board.alert:IsShown(),"resolved approval clears alert")
    BT.DeclareUI.HideBoard()
    BT.RaidPointsSession,BT.PlayerTag=oldSession,tag
    local oldUI, after = BT.LootRollUI, BT.After
    local offer = {id="a",phase="choose",str="item:18205",item=18205,mlName="Lead"}
    local delayed, view
    local lr = {OnChange=noop, IAmMasterLooter=function() return true end,
      ItemLink=function() return "[Test]" end, Offer=function() return offer end,
      View=function() return view end, LootItems=function() return {} end,
      Choose=function(c) offer.mine=c; return true end}
    BT.LootRoll=lr
    assert(loadfile("LootRollUI.lua"))("BlacktideDev",BT)
    lr.ShowMaster()
    local ml, popup
    for _, frame in ipairs(frames) do if rawget(frame,"headers") and rawget(frame,"step") then ml=frame end end
    assert(ml and ml:GetWidth()==420 and ml:GetHeight()==146 and not ml.headers[1]:IsShown(),"idle master hides the standings")
    view={phase="choose",id="a",item=18205,link="[Test]",crew="Red",pending=1,session=true,rows={{key="ana",name="Ana",waiting=true}}}
    BT.LootRollUI.RefreshMaster()
    assert(ml:GetWidth()==580 and ml:GetHeight()==258 and ml.headers[1]:IsShown(),"two-row results fit without empty rows")
    assert(ml.headers[3]:GetWidth()>=72 and ml.headers[4]:GetWidth()>=76 and ml.headers[5]:GetWidth()>=84,
      "room for a 100 roll, Dad KP and a 160 total with dice")
    for i=2,7 do view.rows[i]={key="row"..i,name="Raider",roll=99,points=40,total=139} end
    BT.LootRollUI.RefreshMaster()
    assert(ml:GetHeight()==354 and ml.step.point[3]==-250,"six visible rows and space for controls")
    for i=7,2,-1 do view.rows[i]=nil end
    BT.LootRollUI.RefreshMaster()
    lr.ShowOffer()
    for _, frame in ipairs(frames) do if rawget(frame,"need") and rawget(frame,"roll") then popup=frame end end
    assert(popup and popup:GetHeight()==176 and not popup.declare:IsShown(),"compact offer")
    BT.After=function(_,fn) delayed=fn end
    popup.ctx.onAction("ACCEPT")
    offer.phase,offer.mayRoll="roll",true
    lr.ShowOffer()
    delayed()
    assert(popup:IsShown() and popup.roll:IsShown(),"the old choice timer cannot hide a new roll")
    lr.Roll=function() offer.rolled=true; return true end
    popup.ctx.onAction("ACCEPT")
    offer={id="b",phase="choose",str="item:2589",item=2589,mlName="Lead"}
    lr.ShowOffer()
    delayed()
    assert(popup:IsShown() and popup.need:IsShown() and not popup.roll:IsShown(),"the first roll timer cannot hide the second item")
    popup:Hide()
    local menu, oldMenu, sent = nil, BT.UI.Menu, 0
    BT.UI.Menu=function(_,items) menu=items end
    view.phase,view.winner,view.practice="result",{name="Ana",key="ana"},true
    view.rows[1]={name="Ana",key="ana",manual=true,choice="need",tier="main",roll=87}
    lr.Round=function() return view end
    lr.Give=function(r) assert(r==view); sent=sent+1; return true end
    lr.LootItems=function() return {} end
    ml.ctx.onAction("ALT2")
    menu[2].onClick()
    local confirm=menu[1].onClick
    menu[3].onClick()
    menu[1].onClick()
    assert(sent==0 and menu[1].text==BT.L.loot_roll_need,"review before giving")
    view.winner={name="Bo",key="bo"}
    confirm()
    assert(sent==0,"stale confirmation cannot give to a changed winner")
    ml.ctx.onAction("ALT2")
    menu[2].onClick()
    menu[1].onClick()
    assert(sent==1,"real practice delivery requires explicit confirmation")
    BT.UI.Menu=oldMenu
    ml:Hide()
    BT.LootRollUI,BT.After=oldUI,after
    BT.LootRoll=oldLR
    BT.Gear,BT.roster=oldGear,oldRoster
    BT.GoWShare=oldShare
  end
  BT.RealOfficerSelf=function() return false end
  BT.RaidPoints.MemberView=function() return view end
  BT.RaidPoints.Open()
  assert(window:IsShown() and #list.data==0,"member read-only view opens")
  do
    local oldMenu,oldLR,oldDice=BT.UI.Menu,BT.LootRoll,BT.DiceRolls
    local menu,rows=nil,{{item=2589,at=1800000000,roll=72,choice="need"}}
    BT.UI.Menu=function(_,items) menu=items end
    BT.DiceRolls={Format=tostring}
    BT.LootRoll={IAmMasterLooter=function() return false end,MyRolls=function() return rows end,
      PrepareClearMyRolls=function() return function() rows={};return true end end}
    local function clearAction()
      window.ctx.onAction("MENU")
      for _,item in ipairs(menu) do if item.text==BT.L.raid_rolls_clear then return item.onClick end end
    end
    window.ctx.onAction("DOWN")
    window.ctx.onAction("DOWN")
    assert(#list.data==1 and clearAction(),"local history can be cleared from the controller menu")
    clearAction()()
    assert(menu[1].text==BT.L.cancel and not menu[1].onClick and #rows==1,"cancel is the default and preserves rolls")
    window.ctx.onAction("ALT")
    assert(not clearAction(),"signed ledger has no clear action")
    window.ctx.onAction("ALT")
    clearAction()()
    menu[2].onClick()
    assert(#rows==0 and #list.data==0 and not clearAction(),"confirmation refreshes the empty list")
    window.ctx.onAction("UP")
    window.ctx.onAction("UP")
    BT.UI.Menu,BT.LootRoll,BT.DiceRolls=oldMenu,oldLR,oldDice
  end
  local officerSession=0
  local oldSessionUI=BT.RaidPointsSessionUI
  BT.RaidPointsSessionUI={Open=function() officerSession=officerSession+1 end}
  local readonly=window
  -- The public raid banners are directly before the points reader.
  for _=1,4 do window.ctx.onAction("DOWN") end
  assert(not list.frame:IsShown() and officerSession==0,"a member can reach the raid banners")
  window.ctx.onAction("DOWN")
  window.ctx.onAction("ACCEPT")
  assert(window~=readonly and officerSession==0,"member can only open the reader")
  window.ctx.onAction("BACK")
  window=readonly
  BT.RealOfficerSelf=function() return true end
  BT.RaidPoints.Open()
  assert(window:IsShown() and #list.data==0,"missing signed ledger shows no balance")
  -- The public raid banners are also entry five for officers.
  for _=1,10 do window.ctx.onAction("UP") end
  for _=1,7 do window.ctx.onAction("DOWN") end
  window.ctx.onAction("ACCEPT")
  assert(officerSession==1,"officer can reach session from points tab")
  BT.RaidPointsSessionUI=oldSessionUI
  local artBase,artFill
  for _,f in ipairs(frames) do
    local path=rawget(f,"texture")
    if f.parent==window.content and type(path)=="string" then
      if path:match("spoilsOfWar$") then artBase=f end
      if path:match("spoilsOfWarFill$") then artFill=f end
    end
  end
  if useHorde then
    assert(artBase and artFill,"the Horde skin keeps the Spoils emblem")
  else
    assert(not artBase and not artFill,"the Blacktide skin shows no Spoils emblem")
  end
  view={sequence=1,phase=1,members={{id="one",main="Demo One",crew="crew-a",balance=5}},
    history={{member="one",raid="raid-a",kind="present",delta=5}}}
  BT.RaidPoints.ShowSection(1)                      -- (back to Dad KP from the raid wishlist the arrows passed)
  window.OnShowTab()
  assert(#list.data==1 and list.data[1].balance==5)
  window.ctx.onAction("ALT2")
  assert(#list.data==1 and list.data[1].crew:find("raid-a",1,true))
  do
    local oldOfficer,oldTeams=BT.RealOfficerSelf,BT.RaidTeams
    BT.RealOfficerSelf=function() return false end
    BT.RaidTeams={CanAdminister=function() return false end}
    local visible={}
    for _,entry in ipairs(BT.RaidPoints.NavVisible()) do visible[entry.key]=entry end
    assert(visible.rewards_raids and not visible.raid_log_title and not visible.raid_open_session)
    BT.RealOfficerSelf,BT.RaidTeams=oldOfficer,oldTeams
  end
  BT.RaidPoints.ShowSection(2)
  assert(#list.data==0 and not list.frame:IsShown(),"Raids: the three banners, no list")
  window.ctx.onAction("DOWN");window.ctx.onAction("DOWN")
  window.ctx.onAction("ACCEPT")
  assert(list.data[1].crew=="all","A on Onyxia's banner opens its bosses")
  window.ctx.onAction("ALT2")
  window.ctx.onAction("ALT")
  assert(list.data[1].crew=="week" and list.data[1].main=="red")
  window.ctx.onAction("ACCEPT");assert(opened)
  opened=false;list.onClick(list.data[1]);assert(opened)
  BT.RaidPoints.ShowSection(1)
  assert(list.data[1].crew:find("raid-a",1,true))
  do
    local pointsWindow,pointsList=window,list
    local oldBank,oldOfficer,oldLedger=BT.Bank,BT.IsOfficerSelf,BT.Ledger
    BT.IsOfficerSelf=function() return false end
    BT.Ledger=nil
    BT.RaidProgress.Firsts=function()
      return {{name="Boss",zone="Raid",stamp="01/01/26",raid="one",id=1}}
    end
    assert(loadfile("Bank.lua"))("BlacktideDev",BT)
    BT.Bank.BoardRows=function() return {{name="Donor",gold=0,items=0}} end
    board:Show()
    local leaderboard=BT.Bank.OpenBoard()
    local entries=list
    assert(leaderboard:GetParent()==board and window==pointsWindow)
    assert(entries.frame:GetWidth()==board:GetParent():GetWidth())
    assert(entries.data[1].name=="Donor" and board.titleKey=="rp_board")
    local match={game="ttt",host="Mine",players={"Mine","Other"},status="play",turn=1}
    local isMe=BT.IsMe
    BT.IsMe=function(name) return name=="Mine" end
    BT.GamePit.mine=match
    board.onAction("RTRIG")
    assert(not leaderboard:IsShown() and board.titleKey=="gp_title")
    assert(board.hintFn()==BT.L.gp_hint_table and hasText("gp_your_move") and hasText("gp_log"))
    board.onAction("LTRIG")
    assert(leaderboard:IsShown() and board.titleKey=="rp_board" and BT.GamePit.mine==match)
    BT.GamePit.mine=nil
    BT.IsMe=isMe
    BT.Bank.OpenBoard(false)
    board.onAction("ALT")
    assert(entries.data[1].name=="Boss")
    BT.RealOfficerSelf=function() return false end
    BT.Bank.RefreshBoard()
    assert(entries.data[1].name=="Boss" and leaderboard.toggle:IsShown(),"members can read progress")
    BT.Bank.OpenBoard(true)
    assert(entries.data[1].name=="Boss")
    BT.RealOfficerSelf=function() return true end
    BT.Bank.OpenBoard(true)
    board.onAction("ACCEPT")
    assert(not leaderboard:IsShown() and pointsList.data[1].crew=="all")
    board:Hide()
    window,list=pointsWindow,pointsList
    BT.RaidPoints.ShowSection(1)
    BT.Bank,BT.IsOfficerSelf,BT.Ledger=oldBank,oldOfficer,oldLedger
  end
  BT.RaidProgress,UnitGUID,BT.Identity,BT.Now=oldProgress,oldGuid,oldIdentity,oldNow
  do
    local realGow,realm,me,bridge=GuildsOfWow,GetNormalizedRealmName,BT.me,BT.GoWBridge
    GetNormalizedRealmName=function() return "Realm" end
    BT.me="Demo One"
    GuildsOfWow={Wishlists={state={allItems={
      {characterName="demo one",characterRealmNormalized="realm",itemId=123},
      {characterName="demo one",characterRealmNormalized="realm",itemId=124,isObtained=true},
      {characterName="demo one",characterRealmNormalized="elsewhere",itemId=125},
      {characterName="other",characterRealmNormalized="realm",itemId=126},
    }}}}
    local menu,oldMenu=nil,BT.UI.Menu
    BT.UI.Menu=function(_,entries) menu=entries end
    window.ctx.onAction("MENU")
    BT.UI.Menu=oldMenu
    menu[1].onClick()
    assert(#list.data==1 and list.data[1].item==123,"GoW pending items for current character only")
    -- the raid's wishlist: who in my raid group wants what (mine from my GoW, theirs as shared)
    do
      local saved={IsInGroup,IsInRaid,GetNumGroupMembers,UnitName,BT.GoWShare,BT.IsMe}
      IsInGroup,IsInRaid=function() return true end,function() return true end
      GetNumGroupMembers=function() return 2 end
      UnitName=function(u) return u=="raid1" and "Demo One" or "Mate" end
      BT.IsMe=function(n) return n=="Demo One" end
      BT.GoWShare={Wishes=function(n) return n=="Mate" and {123,555} or nil end,SameCharacter=function(a,b) return tostring(a):lower()==tostring(b):lower() end}
      local rows,fromGroup=BT.RaidPoints.RaidWishRows()
      local byItem={}
      for _,r in ipairs(rows) do byItem[r.item]=r end
      assert(fromGroup and #rows==2 and byItem[123] and byItem[123].n==2 and byItem[555] and byItem[555].n==1,"raid wishlist: the group's items, each with who wants it ("..tostring(fromGroup).." "..#rows.." "..tostring(byItem[123] and byItem[123].n).." "..tostring(byItem[555] and byItem[555].n)..")")
      IsInGroup,IsInRaid,GetNumGroupMembers,UnitName,BT.GoWShare,BT.IsMe=unpack(saved,1,6)
    end
    window.ctx.onAction("ALT2")
    BT.GoWBridge={Teams=function() return {{id="999",name="Fixture"}} end,
      Members=function() return {{name="Test"}} end}
    BT.RaidPoints.ShowSection(3)
    -- the teams as cards (a few), each with its crest and name
    local R=BT.RaidPoints
    local card
    for i=1,R.cardsShown do if R.cards[i].name:GetText():find("Fixture",1,true) then card=R.cards[i] end end
    assert(card and card:IsShown(),"Teams shows the guild's teams as cards")
    assert(R.TeamCardNav("DOWN") and R.cards[R.cardSel].focusFrame:IsShown(),"the controller moves on the cards")
    window.ctx.onAction("ALT2")
    assert(#list.data==1 and list.data[1].main=="Test","GoW team roster")
    window.ctx.onAction("ALT")
    assert(list.data[1].health==100,"team breakdown")
    local personal
    for _,entry in ipairs(R.NavVisible()) do if entry.key=="spoils_my_team" then personal=entry end end
    personal.go()
    assert(#list.data==0,"My Team must not select the first team for a nonmember")
    local isMe=BT.IsMe
    BT.IsMe=function(n) return n=="Demo One" end
    BT.GoWBridge.Members=function() return {{name="Demo One"}} end
    personal.go()
    assert(#list.data==1 and list.data[1].main=="Demo One","My Team requires a roster match")
    BT.IsMe=isMe
    BT.GoWBridge={Teams=function() return {} end}
    window:GetScript("OnUpdate")(window,2)
    assert(#list.data==0,"no team from GoW: an empty list, never a made-up roster")
    BT.RaidPoints.ShowSection(1)
    GuildsOfWow,GetNormalizedRealmName,BT.me,BT.GoWBridge=realGow,realm,me,bridge
  end
  local signedWindow,signedList=window,list
  assert(loadfile("RaidPointsDemo.lua"))("BlacktideDev",BT)
  local demoMenu,menuBefore={},BT.UI.Menu
  BT.UI.Menu=function(_,entries) demoMenu=entries end
  window.ctx.onAction("ALT")
  BT.UI.Menu=menuBefore
  assert(#demoMenu==3 and demoMenu[2].text==BT.L.raid_preview_on,"demo button offers the raid and the example team")
  demoMenu[2].onClick()
  assert(#list.data==11 and BT.RaidPointsDemo.Previewing(),"example team fills the real Spoils list (ten raiders and you)")
  assert(view.members[1].balance==5,"example team never alters signed view")
  BT.RaidPointsDemo.Preview(false)
  window:GetScript("OnUpdate")(window,2)
  assert(#list.data==#view.members,"leaving the example shows the signed view again")
  demoMenu[1].onClick()
  assert(window~=signedWindow and window:IsShown() and #list.data==5,"demo opens a separate fake raid")
  assert(BT.RaidPointsDemo.View().people[1].balance==60 and view.members[1].balance==5,"demo never alters signed view")
  window.ctx.onAction("BACK")
  assert(not window:IsShown(),"demo window closes by controller")
  window,list=signedWindow,signedList
  assert(pasted==nil and accepted==nil,"read-only view cannot import")
  view=nil
  window:GetScript("OnUpdate")(window,2)
  assert(#list.data==0,"stale authorization removes signed view while open")
  window.ctx.onAction("BACK")
  assert(not window:IsShown())
  BT.UI.Window,BT.UI.VList,BT.Print=oldWindow,oldList,oldPrint
  BT.Main=oldMain
end
print("Spoils of War: signed snapshot view, history, import rejection, trust expiry and controller close OK")


-- Guild Records with the real window, list and controls.
do
  local oldWindow,oldList=BT.UI.Window,BT.UI.VList
  local w,list
  BT.UI.Window=function(...) w=oldWindow(...);return w end
  BT.UI.VList=function(...) list=oldList(...);return list end
  local b=setmetatable({
    db={},me="Angler",roster={},On=noop,Comms={On=noop},Short=tostring,
    GuildName=function() return "Home" end,PlayerTag=tostring,
    InGuild=function() return false end,HasSisterGuild=function() return false end,
  },{__index=BT})
  assert(loadfile("Records.lua"))("BlacktideDev",b)
  assert(loadfile("RecordsUI.lua"))("BlacktideDev",b)
  b.RecordsUI.Open()
  assert(w:IsShown() and w.empty:IsShown() and #list.data==0)
  b.Records.Looted(6311,1,"fish")
  assert(not w.empty:IsShown() and list.data[1].name=="Angler" and list.data[1].value==1)
  w.ctx.onAction("RIGHT")
  assert(list.data[1].value==22,"biggest catch")
  w.ctx.onAction("RIGHT")
  assert(#list.data==7 and list.data[2].name=="Angler","species and empty rows")
  button("rec_tab_ore"):Click()
  assert(w.empty:IsShown() and w.heading:GetText()=="rec_tab_ore")
  w.ctx.onAction("BACK")
  assert(not w:IsShown())
  BT.UI.Window,BT.UI.VList=oldWindow,oldList
end
print("Guild Records: live totals, mouse and controller OK")

do
  local oldWindow,oldList,oldMenu=BT.UI.Window,BT.UI.VList,BT.UI.Menu
  local w,list,menu,receive,invited
  BT.UI.Window=function(...) w=oldWindow(...);return w end
  BT.UI.VList=function(...) list=oldList(...);return list end
  BT.UI.Menu=function(_,items) menu=items end
  local b=setmetatable({me="Demo",roster={Mate={online=true}},On=noop,
    Players={Invite=function(n) invited=n end},Comms={On=function(_,fn) receive=fn end},
    Security={Budget=function() return true end,Cap=noop},RoleTexture=tostring,
    IsMe=function() return false end,InGuild=function() return true end,
    GuildName=function() return "Home" end,FullName=tostring}, {__index=BT})
  assert(loadfile("Warband.lua"))("BlacktideDev",b)
  b.Warband.Open()
  assert(w.empty:IsShown())
  receive("Mate","GUILD","x","2","600","45","H")
  assert(not w.empty:IsShown() and list.data[1].name=="Mate")
  w.ctx.onAction("RIGHT"); menu[2].onClick()
  assert(w.empty:IsShown())
  w.ctx.onAction("RIGHT"); menu[3].onClick()
  w.ctx.onAction("ACCEPT"); menu[2].onClick()
  assert(invited=="Mate")
  invited=nil
  receive("Mate","GUILD","x","0","0","45","H")
  menu[2].onClick()
  assert(not invited and w.empty:IsShown())
  w.ctx.onAction("ALT"); menu[2].onClick()
  assert(#menu==4)
  w.ctx.onAction("BACK")
  assert(not w:IsShown())
  BT.UI.Window,BT.UI.VList,BT.UI.Menu=oldWindow,oldList,oldMenu
end

-- Provisional raid-session window and its controller navigation.
do
  local oldWindow,oldList=BT.UI.Window,BT.UI.VList
  local window,list
  BT.UI.Window=function(...)window=oldWindow(...);return window end
  BT.UI.VList=function(...)list=oldList(...);return list end
  BT.RaidPointsSession={View=function()
    return {title="Demo raid",crew="crew-a",stage="running",phase=2,people={{id="one",name="Demo One",present=true,
      balance=10,active=true,spec="tank",attendance="present",tier="wish",roll=95}},round={item=123,state="result",winners={"Demo One"},score=105}}
  end}
  assert(loadfile("RaidPointsSessionUI.lua"))("BlacktideDev",BT)
  BT.RaidPointsSessionUI.Open()
  assert(window:IsShown() and #list.data==1 and list.data[1].roll==95)
  window:GetScript("OnUpdate")(window,2)
  window.ctx.onAction("BACK")
  assert(not window:IsShown())
  BT.UI.Window,BT.UI.VList=oldWindow,oldList
  BT.RaidPointsSessionUI=nil
end
print("Spoils of War: provisional session window, live rows and controller close OK")


-- Deeds: real UI with simulated verified content; no signing or networking.
do
  local oldWindow,oldList=BT.UI.Window,BT.UI.VList
  local w,list,view
  BT.UI.Window=function(...)w=oldWindow(...);return w end
  BT.UI.VList=function(...)list=oldList(...);return list end
  BT.Lore={MaxBytes=25024,View=function()return view end,ImportPasted=function()return false end}
  assert(loadfile("LoreArt.lua"))("BlacktideDev",BT)
  do
    local segments={}
    BT.LoreArt.TrailDashes({{x=0},{x=2},{x=4},{x=8},{x=18},{x=100,move=true},{x=104}},
      function(v)return v.x,0 end,false,function(x,_,a)segments[#segments+1]={x,a} end)
    assert(#segments==3 and segments[1][2]>5 and segments[2][1]==9 and segments[3][1]==100,
      "dashes span short samples and restart after breaks")
  end
  local oldMap,oldVector=C_Map,CreateVector3D
  C_Map={GetMapArtLayers=function()return {{layerWidth=400,layerHeight=300,tileWidth=256,tileHeight=256}}end,
    GetMapArtLayerTextures=function()return {10,11,12,13}end}
  CreateVector3D=function()return {}end
  local savedLight,savedDisplay,savedFreeze=methods.SetLight,methods.SetDisplayInfo,methods.FreezeAnimation
  methods.SetLight=function(self,enabled,light)self.ink=enabled and light.ambientIntensity==0 and light.diffuseIntensity==0 end
  methods.SetDisplayInfo=function(self,id)self.display=id end
  methods.FreezeAnimation=function(self)self.frozen=true end
  do
    local sizes={}
    for i=0,2 do
      local w,h=BT.LoreArt.DeedSize({variant=i,events={}},450)
      sizes[i+1]=w/h
    end
    assert(sizes[1]==1 and sizes[2]>1 and sizes[3]>sizes[2],"varied guild page formats")
    local preview=BT.LoreArt.TravelMap(UIParent)
    preview:Draw({mapID=1440,deed=true,events={},variant=1},140,140,false)
    local left=preview.project({x=0,y=.5})
    local right=preview.project({x=1,y=.5})
    assert(left<0 and right>140,"square preview fills paper without stretching")
    local redraw=0
    preview.links[1]=function()redraw=redraw+1 end
    for _,event in ipairs({"OnEnter","OnLeave"}) do
      preview:GetScript(event)(preview)
      preview:GetScript("OnUpdate")(preview,.15)
      local x=preview.project({x=1,y=.5})
      assert(not preview:GetScript("OnUpdate") and not rawget(preview,"scale"))
      assert(math.abs(x-70-(right-70)*(event=="OnEnter" and 1.04 or 1))<.01,"only map contents zoom")
    end
    assert(redraw==2,"hover redraws ink then stops")
    preview:SetMapFocus(true)
    preview:GetScript("OnUpdate")(preview,.15)
    local enlarged=preview.project({x=1,y=.5})
    assert(math.abs(enlarged-70-(right-70)*1.04)<.01,"controller uses the same zoom as hover")
    preview:SetMapFocus(false)
    preview:GetScript("OnUpdate")(preview,.15)
    assert(math.abs(preview.project({x=1,y=.5})-right)<.01,"map resets on focus loss")
    preview:Hide()
  end
  local tiles=BT.LoreArt.MapTiles(1440,402,126)
  assert(#tiles==4 and tiles[4].u==144/256 and tiles[4].v==44/256)
  C_Map.GetMapArtID=function() return 123 end
  BT.LoreMapData={[123]={{90,40,-10,20,{21}}}}
  tiles=BT.LoreArt.MapTiles(1440,402,126)
  assert(#tiles==5 and tiles[5].overlay and tiles[5].file==21)
  assert(tiles[5].u0==10/128 and tiles[5].u==90/128,"full overlays preserve the visible tile coordinates")
  BT.LoreMapData=nil
  assert(not BT.LoreArt.MapTiles(-1,402,126))
  do
    local old=OneForAll
    OneForAll=nil
    assert(not BT.LoreArt.InstanceTiles(900,300,160,{},{}))
    OneForAll={DUNGEON_MAPS={Vault={map=900,bounds={100,200,400,400},bosses={{"Watcher",250,300}}}},
      DUNGEON_MAP_DATA={[900]={tiles={{11,250,300,100,60,.5,1}},art={{"a_1",120,200,320,400}}}},
      DungeonLocator={C=500,InstanceMap=function()return 900 end,FixAge=function()return 1 end,
        Fix=function()return {x=200,y=250} end}}
    local e={kind="boss",mapID=-900,value="Watcher"}
    local marks={}
    local images,area=BT.LoreArt.InstanceTiles(900,300,160,{e},marks)
    assert(#images==2 and images[2].angle==.5 and area.w==240 and area.h==160)
    assert(#marks==1 and marks[1].landmark and marks[1].x==.5 and not e.x)
    local u,v=BT.LoreArt.InstancePosition(900)
    assert(u==.5 and v==.5 and not BT.LoreArt.InstancePosition(901))
    OneForAll.DungeonLocator.FixAge=function()return 12 end
    assert(not BT.LoreArt.InstancePosition(900))
    OneForAll=old
    local saved=ForeverDungeonJournal_NS
    ForeverDungeonJournal_NS={DUNGEON_MAPS={["Hyjal Summit"]={
      floors={{texture="Interface\\AddOns\\ForeverDungeonJournal\\Media\\Test.blp"},
        {texture="Interface\\AddOns\\ForeverDungeonJournal\\Media\\Test2.blp",texBottom=.67}},
      bosses={{floor=2,name="Watcher",x=.3,y=.6}}}}}
    local event={mapID=-2981,kind="boss",value="Watcher"}
    local art,info,points=BT.LoreArt.JournalFloor(2981,300,250,{event})
    assert(info.index==2 and info.total==2 and art[1].v==.67 and points[1].event==event)
    art,info,points=BT.LoreArt.JournalFloor(2981,300,250,{event},1)
    assert(info.index==1 and #points==0,"do not draw another floor's boss")
    ForeverDungeonJournal_NS=saved
  end
  local getFiles=C_Map.GetMapArtLayerTextures
  C_Map.GetMapArtLayerTextures=function()return {"Interface\\bad",11,12,13}end
  assert(not BT.LoreArt.MapTiles(1440,402,126))
  C_Map.GetMapArtLayerTextures=getFiles
  local sandbox=os.getenv("BT_DEEDS_SANDBOX")
  assert(loadfile(sandbox and sandbox.."/DeedsSamples.lua" or "DeedsSamples.lua"))("BlacktideDev",BT)
  assert(loadfile(sandbox and sandbox.."/LoreUI.lua" or "LoreUI.lua"))("BlacktideDev",BT)
  local savedFont=methods.SetFont
  local skurri,caveat=0,0
  methods.SetFont=function(self,path,...)
    assert(not (type(path)=="string" and path:find("PfefferMediaeval.otf",1,true)))
    if type(path)=="string" and path:find("Caveat-Medium.ttf",1,true) then
      caveat=caveat+1
      return false
    end
    if type(path)=="string" and path:find("EBGaramond-Italic.ttf",1,true) then return false end
    if path=="Fonts\\SKURRI.TTF" then skurri=skurri+1 end
    return savedFont(self,path,...)
  end
  local web=BT.WebDeeds
  BT.WebDeeds=nil
  BT.LoreUI.Open()
  methods.SetFont=savedFont
  assert(w:GetWidth()==(useHorde and 780 or 892) and w:GetHeight()==600)
  assert(caveat>=3 and skurri>=caveat,"Deeds and journal fall back to native Skurri")
  assert(w:IsShown() and #list.data==0)
  assert(list.frame.point[2]==23,"chronicle index on the narrow left page")
  view={grant=1,revision=1,entries={{id="first",year=25,month=11,day=0,title="Fictional chronicle",story="Sample text",mapID=1440,objectives={{displayID=123,label="Enemy"}}}}}
  w.refreshLore(true);assert(#list.data==1)
  local example=view.entries[1]
  local inferred,auto=BT.LoreUI.Context({title="Goldshire"},"Hogger")
  assert(auto and inferred.mapID==1429 and inferred.objectives[1].displayID==384)
  do
    local march=BT.LoreUI.March("From Goldshire the company ","hunts down Hogger.")
    assert(march and march.route[2].label=="Hogger" and march.objectives[1].displayID==384)
    assert(BT.LoreUI.March("","Splintertree Post. The party marched on Astranaar.").mapID==1440)
    assert(BT.LoreUI.March("","Tarren Mill. They take the road south toward Southshore.").mapID==1424)
    assert(not BT.LoreUI.March("","Goldshire and Hogger."))
    assert(not BT.LoreUI.March("","From the Crossroads to Goldshire."))
    assert(not BT.LoreUI.March("","Splintertree Post did not march on Astranaar."))
  end
  assert(BT.LoreUI.Context(example,"Hogger")==example)
  local north=BT.LoreUI.Context({title=""},"A tower north of the Crossroads")
  local town=BT.LoreUI.Context({title=""},"Crossroads")
  assert(north.mapID==1413 and north.focus.y<town.focus.y)
  local south=BT.LoreUI.Context({title=""},"South of Camp Taurajo")
  assert(south.focus.y>.59)
  local zoom=BT.LoreArt.MapTiles(1413,300,150,true,north.focus)
  assert(#zoom==2 and zoom[1].file==10 and zoom[1].u-zoom[1].u0<.5)
  assert(math.abs(zoom[1].w+zoom[2].w-300)<.01)
  local raw=string.rep("á雪",1200)
  local pos,joined=1,""
  while pos<=#raw do
    local part,n=BT.LoreUI.Leaf(raw,pos,function(t)return #t<=71 end)
    assert(n>pos and #part<=71 and (not raw:byte(n) or raw:byte(n)>=192))
    pos,joined=n,joined..part
  end
  assert(joined==raw)
  local clipped=BT.LoreArt.MapTiles(1440,300,150,true)
  for _,p in ipairs(clipped) do
    assert(p.x>=-.001 and p.y>=-.001 and p.x+p.w<=300.001 and p.y+p.h<=150.001)
  end
  assert(hasText("Sample text"),"text and map share first page")
  local body
  for _,f in ipairs(frames) do
    if f.kind=="FontString" and f:GetText()=="Sample text" and f:IsVisible() then body=f end
  end
  assert(body)
  example.story=string.rep("Long story ",200)
  local oldHeight=methods.GetStringHeight
  methods.GetStringHeight=function(self) return math.ceil(#self:GetText()/32)*22 end
  w.refreshLore(true)
  w.ctx.onAction("ACCEPT");w.ctx.onAction("NEXT")
  local loaded=false
  for _,f in ipairs(frames) do if f.kind=="Texture" and rawget(f,"texture")==13 and f:IsVisible() then loaded=true end end
  assert(loaded,"native map is shown on the illustration page")
  local tapeCount,sweep=0,nil
  for _,f in ipairs(frames) do
    local texture=rawget(f,"texture")
    if type(texture)=="string" and texture:find("deeds",1,true) and f:IsVisible() then
      if texture:find("tape",1,true) then tapeCount=tapeCount+1 end
      if texture:find("journalPage",1,true) and f.parent:GetWidth()>400 and f.parent:GetHeight()==464 then
        if f.parent:GetFrameLevel()>10 then sweep=f.parent:GetParent() end
      end
    end
  end
  assert(tapeCount>=3 and sweep and sweep:IsShown(),"taped map, creature card and page sweep")
  w:GetScript("OnUpdate")(w,.14);assert(sweep:GetWidth()<480 and sweep:IsShown())
  local firstWidth=sweep:GetWidth()
  w:GetScript("OnUpdate")(w,.12)
  assert(sweep:GetWidth()<firstWidth and sweep.direction==1)
  w:GetScript("OnUpdate")(w,.24);assert(not sweep:IsShown(),"page turn completes")
  local model
  for _,f in ipairs(frames) do if f.kind=="PlayerModel" and rawget(f,"display")==123 and f:IsVisible() then model=f end end
  assert(model and model:IsVisible() and model.ink and model.frozen,"client model lit as silhouette")
  w.ctx.onAction("PREV");assert(sweep.direction==-1 and sweep:IsShown())
  w:GetScript("OnUpdate")(w,.1)
  w.ctx.onAction("NEXT")
  assert(sweep.direction==1 and sweep:IsShown(),"rapid reversal replaces the old page")
  w.ctx.onAction("PREV")
  example.mapID=0;example.objectives={}
  w.refreshLore(true);assert(not model:IsVisible() and not sweep:IsShown())
  example.mapID=1440;example.objectives={{displayID=123,label="Enemy"}}
  w.refreshLore(true)
  -- A rendering failure must keep the signed label and use a native portrait.
  local oldPortrait=SetPortraitTextureFromCreatureDisplayID
  SetPortraitTextureFromCreatureDisplayID=function(t,id)t:SetTexture(id+1000)end
  methods.SetLight=function()error("unsupported")end
  w.ctx.onAction("NEXT")
  local fallback=false
  for _,f in ipairs(frames) do if f.kind=="Texture" and rawget(f,"texture")==1123 and f:IsVisible() then fallback=true end end
  assert(fallback and not model:IsVisible(),"unavailable lighting uses native portrait")
  methods.GetStringHeight=oldHeight
  example.story="We crossed Ashenvale. We returned to Orgrimmar."
  example.objectives={}
  w.refreshLore(true)
  assert(hasText(example.story),"paired map captions preserve both sentences")
  local maps=0
  for _,f in ipairs(frames) do
    if f.kind=="Texture" and rawget(f,"texture")==13 and f:IsVisible() then maps=maps+1 end
  end
  assert(maps==2,"two regions can share the right page")
  methods.SetLight,methods.SetDisplayInfo,methods.FreezeAnimation=savedLight,savedDisplay,savedFreeze
  SetPortraitTextureFromCreatureDisplayID=oldPortrait
  w.ctx.onAction("PREV");w.ctx.onAction("LEFT");w.ctx.onAction("BACK")
  C_Map,CreateVector3D=oldMap,oldVector
  assert(not w:IsShown())
  do
    local reads,imports=0,0
    BT.Lore.View=function() reads=reads+1;return view end
    BT.Lore.ImportPasted=function() imports=imports+1;return false end
    BT.LoreUI.Open(true)
    assert(w:IsShown() and #list.data==12 and reads==0 and hasText("lore_sample_status"))
    local sel=list.sel
    assert(BT.UI.PadScroll(w,3) and list.offset==3 and list.sel==sel,"right stick scrolls bookmarks, not selection")
    w.ctx.onAction("LEFT");w.ctx.onAction("DOWN")
    assert(list.sel~=sel,"left D-pad scope selects visible bookmarks")
    w.ctx.onAction("ALT");w.ctx.onAction("ALT2")
    assert(imports==0)
    for _,f in ipairs(frames) do
      if f.kind=="Button" and type(rawget(f,"label"))=="table" and f.label:GetText()=="lore_import" and f.parent==w.content then
        assert(not f:IsVisible())
        f:Click() -- even a direct callback cannot invoke the importer
      end
    end
    assert(imports==0)
    for _,r in ipairs(list.data) do
      if r.id=="the-siege-of-goldshire" then
        list.onSelect(r)
        assert(r.mapID==1429 and r.objectives[1].displayID==384)
      end
    end
    w.ctx.onAction("MENU")
    assert(reads==1 and #list.data==1 and not hasText("lore_sample_status"))
    w:Hide()
    BT.WebDeeds=web or {entries={example}}
    BT.LoreUI.Open()
    assert(list.data[1]==BT.WebDeeds.entries[1] and hasText("lore_company"))
    methods.GetStringHeight=function(self) return math.ceil(#self:GetText()/39)*21 end
    w.refreshLore(true)
    for _,r in ipairs(list.data) do
      list.onSelect(r)
      local complete=""
      while #complete<#r.story do
        local side=body.sidePassage
        local part=side:GetText()..body:GetText()
        assert(body:GetStringHeight()<=body:GetHeight(),"deed body fits above footer")
        if #side:GetText()>0 then
          assert(side:GetStringHeight()<=side:GetHeight(),"deed introduction fits beside map")
        end
        assert(#part>0 and r.story:sub(#complete+1,#complete+#part)==part,"website passage mismatch")
        complete=complete..part
        w.ctx.onAction("NEXT")
      end
      assert(complete==r.story,"all paragraphs survive pagination")
    end
    local sample={id="square-test",title="Durotar",day=2,month=1,year=25,
      story=string.rep("Durotar was quiet. ",60)}
    list.onSelect(sample)
    assert(#body.sidePassage:GetText()>0 and #body:GetText()>0,"square map leaves room beside and below")
    assert(body.sidePassage:GetWidth()<body:GetWidth(),"side text stays outside the map")
    w:GetScript("OnUpdate")(w,.5)
    assert(not hasText("Scribe of Blacktide"),"no early signature")
    for i=1,12 do
      if hasText("Scribe of Blacktide") then break end
      w.ctx.onAction("NEXT")
      w:GetScript("OnUpdate")(w,.5)
    end
    assert(hasText("Hack Hellfury") and hasText("Scribe of Blacktide"),"company deed ends with scribe signature")
    methods.GetStringHeight=oldHeight
    w.ctx.onAction("ALT");assert(imports==0)
    w.ctx.onAction("MENU");assert(list.data[1]==BT.WebDeeds.entries[1],"no alternate chronicle")
    local oldJournal=BT.Journal
    local row={id="day",title="day",subtitle="Zone",events={{at=10,kind="place",place="Zone",mapID=1413,x=.52,y=.26}}}
    local register=BT.On
    BT.On=noop
    assert(loadfile("Journal.lua"))("BlacktideDev",BT)
    BT.On=register
    BT.Journal.View=function()return {entries={row}} end
    BT.Journal.Line=function()return "Visited town" end
    local savedU=BT.U
    BT.U=function(fn,...) if fn then return fn(...) end end
    C_Map={GetMapInfo=function()return {name="Test region"} end,
      GetMapArtLayers=function()return {{layerWidth=256,layerHeight=256,tileWidth=256,tileHeight=256}} end,
      GetMapArtLayerTextures=function()return {10} end}
    BT.LoreUI.Open("journal")
    assert(list.data[1]==row and hasText("Visited town") and hasText("journal_write") and not hasText("journal_notes"))
    local zoom
    for _,f in ipairs(frames) do
      if f.parent==w.content and rawget(f,"Draw") and f.kind=="Button" then zoom=f end
    end
    w.ctx.onAction("RIGHT");w.ctx.onAction("ACCEPT")
    assert(zoom and zoom:IsShown() and zoom:GetHeight()==388 and zoom:GetWidth()<=588,"full map leaves room for the paper margins")
    local source
    for _,frame in ipairs(frames) do
      if rawget(frame,"SetMapFocus") and frame~=zoom and frame.alpha==0 then source=frame end
    end
    assert(source and zoom.scale<1,"the lifted sheet replaces its clipping")
    assert(hasText("Test region"),"the unfolded sheet names the place")
    C_Map,BT.U=oldMap,savedU
    do
      local _,left=zoom.project({x=.25,y=.5})
      local _,right=zoom.project({x=.75,y=.5})
      assert(right>left,"route and markers follow the paper tilt")
    end
    zoom.scripts.OnUpdate(zoom,.4)
    assert(not zoom.scripts.OnUpdate and zoom.alpha==1,"paper finishes unfolding")
    w.ctx.onAction("BACK")
    assert(zoom:IsShown() and source.alpha==0,"closing starts with the clipping still lifted")
    zoom.scripts.OnUpdate(zoom,.18)
    assert(zoom.scale<1 and zoom.scale>0,"map folds on the return")
    zoom.scripts.OnUpdate(zoom,.25)
    assert(source.alpha==1 and not zoom:IsShown() and w:IsShown(),"restore clipping without leaving the book")
    source.GetCenter=function() return 550,240 end
    source.GetEffectiveScale=function() return 1.2 end
    w.content.GetLeft=function() return 100 end
    w.content.GetTop=function() return 500 end
    source:Click()
    assert(math.abs(zoom.point[4]*zoom.scale-560)<.01 and math.abs(zoom.point[5]*zoom.scale+212)<.01,
      "lift starts at the actual scaled clipping relative to the book")
    zoom.scripts.OnUpdate(zoom,.13)
    zoom:Click()
    zoom.scripts.OnUpdate(zoom,.2)
    assert(source.alpha==1 and not zoom:IsShown(),"reverse mid-flight on mouse click")
    assert(math.abs(zoom.point[4]*zoom.scale-560)<.01 and math.abs(zoom.point[5]*zoom.scale+212)<.01,
      "return reaches the same scaled position")
    source.GetCenter,source.GetEffectiveScale,w.content.GetLeft,w.content.GetTop=nil,nil,nil,nil
    w.ctx.onAction("MENU")
    assert(list.data[1]==BT.WebDeeds.entries[1])
    local priorNotes=BT.PlacedNotes
    BT.PlacedNotes={Library=function() return {entries={{id="note:test",at=10,title="Message",subtitle="Scout",story="Saved words"}}} end}
    w.ctx.onAction("MENU")
    assert(list.data[1].id=="note:test" and hasText("Saved words"))
    local previousModules,used=BT.Modules,false
    BT.Modules={Call=function(id,layer,op,arg)
      used=id=="deeds" and layer=="Engine" and op=="Notes" and arg=="compass"
      return true,nil
    end}
    w.ctx.onAction("ALT")
    assert(used and w:IsShown(),"X uses the compass without a satchel and keeps the book on failure")
    BT.Modules=previousModules
    w.ctx.onAction("MENU")
    assert(list.data[1]==row)
    BT.PlacedNotes=priorNotes
    BT.Journal=oldJournal
    w:Hide()
    BT.WebDeeds=web
    BT.DeedsSamples=nil
    print("Deeds QA: 12 unsigned samples isolated from official view and importer")
  end
  BT.UI.Window,BT.UI.VList=oldWindow,oldList
  BT.LoreUI,BT.Lore,BT.LoreArt=nil,nil,nil
end
print("Deeds: signed chronicle list, native map and silhouette, fallback, gamepad paging and close OK")

-- Combat: open windows step aside when a fight starts and come back after it;
-- a window opened during the fight waits for its end
do
  local U = BT.UI
  assert(#U.windows >= 2, "windows are registered")
  local a, b = U.windows[1], U.windows[2]
  for _, f in ipairs(U.windows) do f:Hide() end
  local said, savedPrint = {}, BT.Print
  BT.Print = function(msg) said[#said + 1] = msg end
  a:Show()
  U.StepAside()
  assert(U.InFight() and not a:IsShown() and not b:IsShown(), "combat hides open windows")
  assert(#said == 1, "the player is told once")
  b:Show(); b.scripts.OnShow(b)
  assert(not b:IsShown(), "a window opened in combat waits")
  U.ComeBack()
  assert(not U.InFight() and a:IsShown() and b:IsShown(), "after combat both windows are back")
  a:Hide(); b:Hide()
  U.StepAside(); U.ComeBack()
  assert(not a:IsShown() and not b:IsShown(), "closed windows stay closed after a fight")
  BT.Print = savedPrint
end
print("Combat: windows step aside and come back OK")

-- The Company chat strip is the same one in the War Council, Settings and the
-- Whisper Messenger panel: everyone sees who relays and who bridges, by name
do
  local savedStatus, savedRoles, savedRelay = BT.Network.CompanyChatStatus, BT.Network.CompanyChatRoles, BT.ChatRelay
  BT.Network.CompanyChatStatus = function() return "joined", "seen", "self", "peer" end
  BT.Network.CompanyChatRoles = function() return "Relay Keeper", "Bridge Keeper" end
  BT.ChatRelay = nil
  for _, where in ipairs({ "settings", "messenger" }) do
    local host = make("Frame")
    local strip, refresh = realBuildChatStatus(host)
    refresh()
    local seen = {}
    for _, frame in ipairs(frames) do
      if frame.kind == "FontString" and frame.parent == strip then seen[frame:GetText() or ""] = true end
    end
    assert(seen["Relay Keeper"] and seen["Bridge Keeper"], where .. ": the strip names the relay and the bridge")
  end
  BT.Network.CompanyChatStatus, BT.Network.CompanyChatRoles, BT.ChatRelay = savedStatus, savedRoles, savedRelay
end
print("Company chat strip: relay and bridge named in Settings and Whisper Messenger OK")

-- Special button (kept, unused): the website's call-to-action look on an ordinary button
do
  local U = BT.UI
  assert(U.SpacedCaps("Answer the call") == "A N S W E R   T H E   C A L L", "spaced capitals")
  local clicks = 0
  local b = U.Button(make("Frame"), 400, 30, "raid_points_history", function() clicks = clicks + 1 end)
  U.SpecialStyle(b)
  assert(#b.warParts == 3, "three slices: point, middle, point")
  for _, t in ipairs(b.warParts) do assert(t.texture:find("war_button.tga", 1, true)) end
  assert(b.label:GetText() == U.SpacedCaps("raid_points_history"), "the label in spaced capitals")
  assert(b.warParts[2].texCoord[3] == 0 and b.warLitParts[2].texCoord[3] == 0.5, "the dark row, the crimson row over it")
  b.scripts.OnEnter(b); assert(b.warGoal == 1 and b.warLit == 0, "hovered: fading in")
  U.WarFadeStep(0.09); assert(b.warLit > 0.4 and b.warLit < 0.6, "half way")
  U.WarFadeStep(0.2); assert(b.warLit == 1 and b.warLitParts[2].alpha == 1, "hovered: the crimson row")
  b.scripts.OnLeave(b); U.WarFadeStep(1); assert(b.warLit == 0, "at rest: the dark row")
  b:SetActive(true); b.scripts.OnLeave(b); U.WarFadeStep(1); assert(b.warLit == 1, "active stays crimson")
  b:SetLabel("Close session"); assert(b.label:GetText() == U.SpacedCaps("Close session") and rawget(b, "warKey") == nil)
  b:Click(); assert(clicks == 1, "still a working button")
  local narrow = U.SpecialStyle(U.Button(make("Frame"), 120, 30, nil))
  narrow:SetLabel("Copy signed list"); assert(narrow.label:GetText() == "COPY SIGNED LIST", "too long to space: plain capitals")
end
print("Special button style OK")

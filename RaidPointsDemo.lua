local ADDON,BT=...
local D,R={},BT.RaidPoints
BT.RaidPointsDemo=D

-- Completely isolated RAM-only sandbox. No guild membership, SavedVariables,
-- real game rolls, loot API, Comms, signed journal, import or draft methods.
-- Shares only the pure production calculator and debit/attendance arithmetic.
local state
local validSizes={[5]=true,[10]=true,[20]=true,[40]=true}
local specs={"tank","healer","dps"}
local sampleItems={17075,18816,17182,18832,17063,17076}
function D.New(size,phase)
  if not validSizes[size] or (phase~=1 and phase~=2) then return false end
  local people={}
  for i=1,size do
    local balance=phase==1 and math.min(40,(i-1)*5) or (i==1 and 60 or ((i-2)*7)%61)
    people[i]={id="demo-"..i,name=i==1 and "You [Demo]" or string.format("Raider %02d",i),
      spec=specs[(i-1)%3+1],balance=balance,active=phase==2 and i%3~=0,loot=0}
  end
  state={phase=phase,people=people,round=0,stage="ready"}
  return true
end
function D.Activate(active)
  if not state or state.phase~=2 or state.round~=0 or type(active)~="boolean" then return false end
  state.people[1].active=active
  return true
end
function D.Roll(example)
  local s=state
  if not s or s.stage~="ready" or s.round>=250 then return false end
  local candidates={}
  for i,p in ipairs(s.people) do
    -- Both modes use /roll 100's range. Example is intentionally scripted
    -- (not random) so the user can verify the full 60 -> 40 -> 20 -> 0 path.
    local roll=example and (i==1 and 100 or 1+((i-1)%25)) or math.random(1,100)
    local c={member=p.id,roll=roll,priority=1,balance=p.balance,activated=p.active,spent=false}
    candidates[#candidates+1]=c
    p.roll=roll;p.bonus=p.active and p.balance or 0;p.total=roll+p.bonus
  end
  local winners,score=R.Resolve(candidates)
  if not winners then return false end
  s.round=s.round+1;s.item=sampleItems[(s.round-1)%#sampleItems+1]
  s.winners=winners;s.score=score;s.cost=nil;s.example=example==true
  s.stage=#winners==1 and "result" or "tie"
  if BT.DiceRolls and BT.DiceRolls.Preview then
    pcall(BT.DiceRolls.Preview,s.people[1].roll,s.people[1].total)
  end
  return true
end
function D.Confirm()
  local s=state
  if not s or s.stage~="result" then return false end
  for _,p in ipairs(s.people) do
    if p.id==s.winners[1] then
      local debit=s.phase==2 and p.active and R.AwardCost(p.balance) or 0
      p.balance=p.balance-debit;p.loot=p.loot+1
      s.cost=debit;s.stage="delivered"
      return true
    end
  end
  return false
end
function D.Reroll()
  local s=state
  if not s or s.stage~="tie" then return false end
  local eligible,candidates={},{}
  for _,id in ipairs(s.winners) do eligible[id]=true end
  for _,p in ipairs(s.people) do
    p.roll,p.bonus,p.total=nil,nil,nil
    if eligible[p.id] then
      p.roll=math.random(1,100)
      p.bonus,p.total=0,p.roll
      candidates[#candidates+1]={member=p.id,roll=p.roll,priority=1,balance=p.balance,activated=false,spent=false}
    end
  end
  s.winners,s.score=R.Resolve(candidates)
  s.stage=#s.winners==1 and "result" or "tie"
  return true
end
function D.Next()
  if not state or state.stage~="delivered" then return false end
  state.stage="ready";state.winners=nil;state.score=nil;state.cost=nil;state.item=nil
  for _,p in ipairs(state.people) do p.roll=nil;p.bonus=nil;p.total=nil end
  return true
end
function D.Finish()
  if not state or (state.stage~="ready" and state.stage~="delivered") then return false end
  for _,p in ipairs(state.people) do p.balance=R.AttendanceBalance(state.phase,p.balance) end
  state.stage="closed"
  return true
end
function D.Reset() state=nil end
function D.View()
  local s=state
  if not s then return nil end
  local v={phase=s.phase,round=s.round,stage=s.stage,item=s.item,score=s.score,cost=s.cost,example=s.example,
    people={},winners={}}
  for _,id in ipairs(s.winners or {}) do v.winners[#v.winners+1]=id end
  for i,p in ipairs(s.people) do
    local row={};for k,val in pairs(p) do row[k]=val end
    row.winner=s.winners and s.winners[1]==p.id and #s.winners==1 or false
    v.people[i]=row
  end
  return v
end

-- Example teams for the real Spoils tab. RAM-only like the demo above: built
-- from the same pure rules, never saved, signed, imported or sent; /reload or
-- turning it off discards them. The UI only reads copies.
local preview
local CLASS_ID={WARRIOR=1,PALADIN=2,HUNTER=3,ROGUE=4,PRIEST=5,SHAMAN=7,MAGE=8,WARLOCK=9,MONK=10,DRUID=11}
-- name, class, main role, off role, Guilds of WoW spec
-- (the example team: the guild's own Artissanus Gherræ characters)
local exampleTeams={
  {name="Artissanus",me={"WARLOCK","D","H","Affliction"},roster={
    {"Lakertman Thousandtruths","PALADIN","T","H","Protection"},{"Betacura Skullcrusher","WARRIOR","T","D","Protection"},
    {"Roninx Johanthal","PRIEST","H",nil,"Holy"},{"Ripyizu Chakumane","SHAMAN","H","Y","Restoration"},
    {"Axiifles Argenthorium","DRUID","Y","H","Balance"},{"Mauriñolto Selvayne","MAGE","D",nil,"Fire"},
    {"Eltatoo Konfuzhan","WARLOCK","D",nil,"Destruction"},{"Cetacon Imperonhy","HUNTER","D",nil,"Marksmanship"},
    {"Elnilo Frostblade","ROGUE","D",nil,"Combat"},{"Ahgwstoh Angusan","MONK","Y","H","Mistweaver"}},
   -- one raid a week. loot = {winner (1 = you, 2.. = roster order), item};
   -- standby gets the same points; absent gets none.
   raids={
    {name="Onyxia's Lair",loot={},standby={}},
    {name="Hyjal Summit",loot={{3,17075},{7,18816},{1,17182}},standby={10}},
    {name="The Barrow Deeps",loot={{9,18832},{6,17063}},standby={5},absent={1}},
    {name="Hyjal Summit",loot={{4,17075},{8,18816},{2,17076}},standby={1,9},absent={11}},
    {name="Onyxia's Lair",loot={{1,18832},{6,17182},{9,17063}},standby={}}}},
  {name="Raid Team Red",leader="Varkhal Ironmaw",roster={
    {"Varkhal Ironmaw","WARRIOR","T","D","Protection"},{"Ysolde","PALADIN","H","T","Holy"},
    {"Corvin","PRIEST","H",nil,"Discipline"},{"Tarsk","HUNTER","D",nil,"Beast Mastery"},
    {"Mirela","ROGUE","D",nil,"Assassination"},{"Quillan","MAGE","D",nil,"Arcane"},
    {"Brosk","SHAMAN","Y","H","Enhancement"},{"Nadja","WARLOCK","D",nil,"Destruction"}},
   raids={
    {name="Onyxia's Lair",loot={{2,17075}},standby={}},
    {name="Hyjal Summit",loot={{5,18816},{1,17182}},standby={3}},
    {name="Onyxia's Lair",loot={{7,18832}},standby={},absent={6}}}},
}
-- /bt screenshot: in the example "you" are Lakertman Thousandtruths (the team's
-- first character), so no real player's name shows in a picture
function D.MeName()
  if BT.ScreenshotMode then return exampleTeams[1].roster[1][1] end
  return BT.me or "You"
end
local function buildPreview(me)
  local week,start=7*86400,1794182400  -- Mondays from 2026-11-09
  local rows,history,rolls,teams,gow={}, {}, {}, {}, nil
  for t,team in ipairs(exampleTeams) do
    local members={}
    local function add(id,r)
      members[#members+1]={id=id,main=r[1],crew=team.name,balance=0,class=r[2],role1=r[3],role2=r[4],spec=r[5]}
    end
    -- (as Lakertman: his row is mine, and what was his goes to me)
    local asFirst=team.me and BT.ScreenshotMode
    if team.me then
      if asFirst then add("you",team.roster[1]) else add("you",{me,team.me[1],team.me[2],team.me[3],team.me[4]}) end
    end
    for i,r in ipairs(team.roster) do if not (asFirst and i==1) then add("t"..t.."m"..i,r) end end
    local function pos(i) if asFirst and i>1 then return i-1 end return i end
    local function remap(list) local out={} for _,i in ipairs(list or {}) do out[#out+1]=pos(i) end return out end
    for n,raid in ipairs(team.raids) do
      local at=start+(n-1)*week+72000+t*3600
      local skip={}
      for _,i in ipairs(remap(raid.absent)) do skip[i]="absent" end
      for _,i in ipairs(remap(raid.standby)) do skip[i]="standby" end
      for k,drop in ipairs(raid.loot) do
        local w=members[pos(drop[1])]
        local debit=R.AwardCost(w.balance)
        local mine=team.me and pos(drop[1])==1
        if team.me and skip[1]~="absent" then
          rolls[#rolls+1]={raid=raid.name,item=drop[2],at=at+k*900,member="you",priority=mine and 1 or 2,
            roll=mine and 71 or (13+n*17+k*29)%95+1,bonus=mine and w.balance or 0,result=mine and "win" or "loss"}
        end
        w.balance=w.balance-debit
        history[#history+1]={raid=raid.name,member=w.id,kind="loot",item=drop[2],award=raid.name.." #"..k,
          at=at+k*900,balance=w.balance,delta=-debit}
      end
      for i,m in ipairs(members) do
        if skip[i]~="absent" then
          local before=m.balance
          m.balance=R.AttendanceBalance(2,m.balance)
          history[#history+1]={raid=raid.name,member=m.id,kind=skip[i] or "present",at=at+4*3600,
            balance=m.balance,delta=m.balance-before}
        end
      end
    end
    for _,m in ipairs(members) do
      rows[#rows+1]={id=m.id,main=m.main,crew=m.crew,balance=m.balance,class=m.class,role1=m.role1,role2=m.role2}
    end
    teams[#teams+1]={name=team.name,leader=team.leader,members=#members}
    if t==1 then
      gow={id="0",name=team.name,members={},purpose="",description=""}
      for _,m in ipairs(members) do
        local role=({T=1,H=2})[m.role1] or 3
        gow.members[#gow.members+1]={name=m.main,specRoleId=role,classId=CLASS_ID[m.class],spec=m.spec}
      end
    end
  end
  table.sort(history,function(a,b) return a.at<b.at end)
  table.sort(rows,function(a,b) return a.main:lower()<b.main:lower() end)
  return {phase=2,sequence=#history,members=rows,history=history,rolls=rolls,raids={},example=true},gow,teams
end
local function copy(t)
  if type(t)~="table" then return t end
  local c={}
  for k,v in pairs(t) do c[k]=copy(v) end
  return c
end
local PALETTE_BY_CLASS={PALADIN="f86b60",WARRIOR="a65c4e",PRIEST="d5f5ff",SHAMAN="7296ef",DRUID="f99d63",
  MAGE="48c7ad",WARLOCK="c096f6",HUNTER="cbed57",ROGUE="e9d28b",MONK="82768f"}  -- Scarlet, Sanguine, Argentum, Cobalt, Ember, Tidesage, Amethyst, Fel, Aurum, Duskstone (the Loabound)
local exampleClass={}
for _,team in ipairs(exampleTeams) do
  for _,r in ipairs(team.roster) do exampleClass[r[1]:lower()]=r[2] end
end
-- an example character's colour while the example is on (BT.PlayerTag), else nil
function D.NameColor(name)
  if not preview or type(name)~="string" then return nil end
  local class=exampleClass[name:lower()]
  return class and PALETTE_BY_CLASS[class] or nil
end
-- the example team's crest: Argentum, the colour Artissanus Gherræ has in the addon
function D.TeamColor(name)
  if preview and name=="Artissanus" then return {.835,.961,1} end
end
-- the example characters' own class titles (Artissanus Gherræ), shown in the Class column
local TITLES={["lakertman thousandtruths"]="Inquisitor",["elnilo frostblade"]="Deathstalker",
  ["ripyizu chakumane"]="Geomancer",["mauriñolto selvayne"]="Tidesage",["roninx johanthal"]="Cultist",
  ["cetacon imperonhy"]="Ranger",["eltatoo konfuzhan"]="Hexxer",["ahgwstoh angusan"]="Loabound",
  ["axiifles argenthorium"]="Starhawk",["betacura skullcrusher"]="Guardian"}
function D.ExampleTitle(name)
  if not preview or type(name)~="string" then return nil end
  return TITLES[name:lower()]
end
function D.ExampleClass(name) return type(name)=="string" and exampleClass[name:lower()] or nil end
function D.Preview(on,me)
  if on then
    local view,team,teams=buildPreview(type(me)=="string" and me~="" and me or "You")
    preview={view=view,team=team,teams=teams}
  else preview=nil end
  return preview~=nil
end
function D.Previewing() return preview~=nil end
function D.PreviewView() return preview and copy(preview.view) end
function D.PreviewTeam() return preview and copy(preview.team) end
function D.PreviewTeams() return preview and copy(preview.teams) end

local win,refresh
function D.Open()
  local UI,L=BT.UI,BT.L
  if not state then D.New(5,2) end
  if not win then
    win=UI.Window(ADDON.."RaidPointsDemo",730,520,"raid_demo_title")
    local status=UI.Text(win.content,BT.Font("GameFontHighlight"))
    status:SetPoint("TOPLEFT",0,0);status:SetWidth(670);status:SetJustifyH("LEFT")
    local list=UI.VList(win.content,{rows=10,rowH=24,width=670,cols={{x=8,w=170},{x=180,w=100},{x=283,w=100},{x=386,w=125},{x=514,w=145}}})
    list.frame:SetPoint("TOPLEFT",0,-78)
    list.render=function(row,p)
      row.cols[1]:SetText((p.winner and "|cffb89a62* |r" or "")..p.name)
      row.cols[2]:SetText(L["raid_session_"..p.spec])
      row.cols[3]:SetText(tostring(p.balance)..(p.active and " (+)" or ""))
      row.cols[4]:SetText(p.roll and (p.roll.." + "..p.bonus.." =") or "-")
      row.cols[5]:SetText(p.total and BT.DiceRolls.Format(p.total,true,true) or "-")
    end
    local function run(fn,...)
      if fn(...) then refresh() else BT.Print(L.raid_session_refused) end
    end
    local function setup()
      local menu={}
      for _,phase in ipairs({1,2}) do
        for _,size in ipairs({5,10,20,40}) do
          local p,n=phase,size
          menu[#menu+1]={text="Dad KP "..p..".0 / "..n,onClick=function() run(D.New,n,p) end}
        end
      end
      menu[#menu+1]={text=L.cancel};UI.Menu(L.raid_demo_new,menu)
    end
    local function actions()
      local v=D.View();if not v then return end
      local menu={}
      local function add(key,fn) menu[#menu+1]={text=L[key],onClick=fn} end
      add("raid_demo_new",setup)
      if v.phase==2 and v.round==0 then
        add(v.people[1].active and "raid_demo_deactivate" or "raid_demo_activate",function() run(D.Activate,not v.people[1].active) end)
      end
      if v.stage=="ready" then
        add("raid_demo_random",function() run(D.Roll,false) end)
        add("raid_demo_scripted",function() run(D.Roll,true) end)
      elseif v.stage=="result" then add("raid_demo_confirm",function() run(D.Confirm) end)
      elseif v.stage=="tie" then add("raid_session_reroll",function() run(D.Reroll) end)
      elseif v.stage=="delivered" then add("raid_demo_next",function() run(D.Next) end) end
      if v.stage=="ready" or v.stage=="delivered" then add("raid_demo_finish",function() run(D.Finish) end) end
      add("cancel",function() end);UI.Menu(L.raid_demo_title,menu)
    end
    local button=UI.Button(win.content,250,30,"raid_session_actions",actions)
    button:SetPoint("TOPLEFT",0,-342)
    local note=UI.Text(win.content,BT.Font("GameFontHighlightSmall"),"raid_demo_note")
    note:SetPoint("TOPLEFT",0,-382);note:SetWidth(670);note:SetJustifyH("LEFT")
    refresh=function()
      local v=D.View()
      if not v then list:SetData({},true);return end
      local line="|cffd8423f"..L.raid_demo_title.."|r / Dad KP "..v.phase..".0 / "..#v.people.." / #"..v.round
      line=line.."\n"..L["raid_demo_"..v.stage]..(v.item and (" / #"..v.item) or "")
      if v.example and v.item then line=line.." / "..L.raid_demo_scripted end
      if v.score then
        local names={}
        for _,id in ipairs(v.winners) do for _,p in ipairs(v.people) do if p.id==id then names[#names+1]=p.name end end end
        line=line.." / "..table.concat(names,", ").." ("..v.score..")"
      end
      if v.cost~=nil then line=line.." / -" .. v.cost.." Dad KP" end
      status:SetText(line)
      list:SetData(v.people,true)
    end
    win.ctx.onAction=function(action)
      if action=="BACK" then win:Hide()
      elseif action=="ALT" or action=="ACCEPT" then actions()
      else list:HandleAction(action) end
    end
    win.hintFn=function() return L.raid_demo_hint end
    win:HookScript("OnHide",D.Reset)
  end
  refresh();win:Show()
end

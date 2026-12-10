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
function D.Next()
  if not state or (state.stage~="delivered" and state.stage~="tie") then return false end
  -- A tied demo trial is discarded, not awarded; no Phase II tie rule inferred.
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
      row.cols[1]:SetText((p.winner and "|cffffd36b* |r" or "")..p.name)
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
      elseif v.stage=="delivered" or v.stage=="tie" then add("raid_demo_next",function() run(D.Next) end) end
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
      local line="|cffffb84d"..L.raid_demo_title.."|r / Dad KP "..v.phase..".0 / "..#v.people.." / #"..v.round
      line=line.."\n"..L["raid_demo_"..v.stage]..(v.item and (" / #"..v.item) or "")
      if v.example and v.item then line=line.." / "..L.raid_demo_scripted end
      if v.score then
        local names={}
        for _,id in ipairs(v.winners) do for _,p in ipairs(v.people) do if p.id==id then names[#names+1]=p.name end end end
        line=line.." / "..table.concat(names,", ").." ("..v.score..")"
      end
      if v.cost~=nil then line=line.." / -" .. v.cost.." DKP" end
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

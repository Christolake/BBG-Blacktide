local _, BT = ...
-- In-memory QA journal. Never reads or mutates production module records.
local S,N={},BT.DevNetwork
BT.DevSimulation=S
local journal,seen,counts,trust,epoch,serial={}, {}, {A=0,T=0},nil,nil,0
local window,status,output,scroll,input
local trustOrder={}
local syncing=false
local syncRun=0
local CAP=24
local roles={A="Blacktide (fixture)",T="The Tide Rises (fixture)"}
local trustActions={RESET=true,EXPIRE=true,REVOKE=true,RECOVER=true}
local function authorized() return BT.DevAuthenticated() end
local function say(s) BT.Print("[SIM ONLY] "..s) end
local function clean(s)
  return type(s)=="string" and #s>0 and #s<=60 and not s:find("[%c|;]") and s:find("%S")
end
local function valid(kind,value,side)
  if kind=="CHAT" or kind=="HORN" or kind=="MUSTER" then return clean(value) end
  if kind=="ROSTER" then return value=="Test Recruit" end
  if kind=="LEDGER" then return value=="10" end
  return kind=="BST" and side=="A" and trustActions[value]
end
local function fixture(action)
  local ok,result=pcall(BT.DevTestEngine.SimulateTrust,action)
  return ok and result or nil
end
local function report()
  local lines={}
  local state={chat=0,horn=0,roster=0,gold=0,muster=0,bst=trust and trust.action or "RESET"}
  for _,r in ipairs(journal) do
    if r.kind=="CHAT" then state.chat=state.chat+1
    elseif r.kind=="HORN" then state.horn=state.horn+1
    elseif r.kind=="ROSTER" then state.roster=state.roster+1
    elseif r.kind=="LEDGER" then state.gold=state.gold+10
    elseif r.kind=="MUSTER" then state.muster=state.muster+1 end
    lines[#lines+1]=roles[r.side].." | "..r.kind.." | "..r.value.." ["..r.id.."]"
  end
  state.trust=trust
  return state,lines
end
function S.Snapshot()
  local state=report()
  if state.trust then
    local t=state.trust
    state.trust={action=t.action,primary=t.primary,ttr=t.ttr,roster=t.roster,version=t.version}
  end
  return state
end
local function refresh()
  if not window or not window:IsShown() then return end
  local state,lines=report()
  local t=trust
  status:SetText(string.format("%s | %s | Chat %d / Horn %d / Roster %d / Ledger %dg / Musters %d\nBST %s | Primary %s | TTR %s | Signed roster %s",
    roles[BT.DevTestSide()] or "-",N.IsPaired() and "PAIRED" or "OFFLINE",state.chat,state.horn,state.roster,state.gold,state.muster,
    state.bst,t and t.primary and "YES" or "NO",t and t.ttr and "YES" or "NO",t and t.roster and "YES" or "NO"))
  output:SetText(table.concat(lines,"\n"))
  output:SetHeight(math.max(260,#lines*24+20))
end
local function apply(side,id,kind,value,replay)
  if not roles[side] or not id:match("^[0-9a-f]+%-[1-9]%d*$") or #id>22 or #id<14 or id:find("-",1,true)~=13 or not valid(kind,value,side) then return false end
  if seen[side..id] then return false end
  if counts[side]>=CAP then return false end
  if kind=="BST" then
    local session,number=id:match("^([0-9a-f]+)%-(%d+)$")
    number=tonumber(number)
    if number>(trustOrder[session] or 0) then
      local result=fixture(value)
      if not result then return false end
      trustOrder[session]=number
      trust=result
    end
  elseif not trust then trust=fixture("RESET") end
  seen[side..id]=true;counts[side]=counts[side]+1
  journal[#journal+1]={side=side,id=id,kind=kind,value=value}
  if kind=="HORN" and not replay and BT.Alerts and BT.Alerts.Push then
    BT.Alerts.Push({title="QA ONLY | WAR HORN",text=roles[side]..": "..value,test=true})
  end
  refresh()
  return true
end
local function payload(record,replay)
  return (replay and "R;" or "E;")..record.id..";"..record.kind..";"..record.value
end
local function sync()
  if syncing or not N.IsPaired() then return end
  syncing=true;syncRun=syncRun+1
  local run,generation,records=syncRun,N.Generation(),{}
  local side=BT.DevTestSide()
  for _,r in ipairs(journal) do if r.side==side then records[#records+1]=r end end
  local function step(i)
    if run~=syncRun then return end
    if not authorized() or generation~=N.Generation() or not N.IsPaired() or not records[i] then syncing=false;return end
    N.SendSimulation(payload(records[i],true))
    BT.After(.65,function() step(i+1) end)
  end
  step(1)
end
function S.Receive(side,packet)
  if not authorized() or not N.IsPaired() or side==BT.DevTestSide() then return end
  if packet=="SYNC" then sync();return end
  local mode,id,kind,value=packet:match("^([ER]);([^;]+);([A-Z]+);([^;]+)$")
  if mode and apply(side,id,kind,value,mode=="R") then
    say("Received "..kind.." from "..roles[side]..(mode=="R" and " (sync)." or "."))
  end
end
local function submit(kind,value)
  local side=BT.DevTestSide()
  if not authorized() or not valid(kind,value,side) then say("Invalid fixture or role. BST is primary-only; text max 60 bytes, no separators.");return end
  if syncing then say("Wait until replay finishes.");return end
  if not epoch then epoch=BT.Security.SHA256(tostring(GetTime())..":"..tostring(math.random())):sub(1,12) end
  serial=serial+1
  local id=epoch.."-"..serial
  if not apply(side,id,kind,value,false) then say("Fixture rejected or QA journal full (24 per side).");return end
  if N.SendSimulation(payload(journal[#journal],false)) then say("Sent "..kind.."; check peer.")
  else say("Local fixture recorded. Pair and Sync to deliver.") end
end
function S.Clear()
  syncRun=syncRun+1;syncing=false;trustOrder={}
  journal,seen,counts,trust,epoch,serial={}, {}, {A=0,T=0},nil,nil,0
  if input then input:SetText("") end
  if window then window:Hide() end
end
local function build()
  local f=BT.UI.Window("BlacktideDevSimulationWindow",760,565,nil,{plaqueW=380})
  f.title:SetText("Company Simulation | QA ONLY")
  local p=f.content
  local function label(text,y)
    local l=BT.UI.Text(p,"GameFontHighlight")
    l:SetPoint("TOPLEFT",6,y);l:SetWidth(700);l:SetJustifyH("LEFT");l:SetText(text)
    return l
  end
  local function button(text,x,y,w,fn)
    local b=CreateFrame("Button",nil,p,"UIPanelButtonTemplate")
    b:SetSize(w,24);b:SetPoint("TOPLEFT",x,y);b:SetText(text)
    b:SetScript("OnClick",function() if authorized() then fn() else S.Clear() end end)
  end
  label("SIMULATION ONLY | Fictional records. Never enter real credentials or private messages.",0)
  status=label("",-25)
  input=BT.UI.EditBox(p,690,25);input:SetPoint("TOPLEFT",6,-73);input:SetMaxLetters(60)
  input:SetAutoFocus(false)
  local function custom(kind,default) local v=input:GetText();submit(kind,v~="" and v or default);input:SetText("") end
  button("Chat",6,-105,90,function() custom("CHAT","Hello Company!") end)
  button("War Horn",100,-105,100,function() custom("HORN","Training begins!") end)
  button("Add recruit",204,-105,112,function() submit("ROSTER","Test Recruit") end)
  button("Deposit 10g",320,-105,115,function() submit("LEDGER","10") end)
  button("New Muster",439,-105,115,function() custom("MUSTER","Training Muster") end)
  button("Sync",558,-105,100,function() S.Command("sync") end)
  label("BST signed fixtures (primary simulator only):", -140)
  button("Reset BST",6,-164,120,function() submit("BST","RESET") end)
  button("Expire roster",130,-164,120,function() submit("BST","EXPIRE") end)
  button("Revoke TTR",254,-164,120,function() submit("BST","REVOKE") end)
  button("Recover BST",378,-164,120,function() submit("BST","RECOVER") end)
  scroll=CreateFrame("ScrollFrame",nil,p,"UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT",6,-200);scroll:SetPoint("BOTTOMRIGHT",-26,12)
  -- ScrollFrame requires a frame child, not a FontString.
  local child=CreateFrame("Frame",nil,scroll);child:SetSize(665,260)
  output=BT.UI.Text(child,"GameFontHighlightSmall")
  output:SetPoint("TOPLEFT");output:SetWidth(665);output:SetJustifyH("LEFT");output:SetJustifyV("TOP")
  scroll:SetScrollChild(child)
  local oldRefresh=refresh
  -- Resize the scroll child as records grow.
  f:SetScript("OnUpdate",function(_,dt)
    f.qaElapsed=(f.qaElapsed or 0)+dt
    if f.qaElapsed>=.5 then f.qaElapsed=0;if not authorized() then S.Clear() else oldRefresh();child:SetHeight(output:GetHeight()) end end
  end)
  window=f
end
function S.Command(inputText)
  if not authorized() then say("Authenticate with /btdev dev first.");return end
  if not trust then trust=fixture("RESET") end
  local cmd,arg=(inputText or ""):match("^%s*(%S*)%s*(.-)%s*$");cmd=cmd:lower()
  if cmd=="" then if not window then build() end;window:Show();refresh()
  elseif cmd=="sync" then
    if not N.IsPaired() then say("Pair both characters first.");return end
    N.SendSimulation("SYNC");sync();say("Replaying local fixture journal; wait for both clients.")
  elseif cmd=="chat" or cmd=="horn" or cmd=="muster" then submit(cmd:upper(),arg~="" and arg or "Training")
  elseif cmd=="roster" then submit("ROSTER","Test Recruit")
  elseif cmd=="ledger" then submit("LEDGER","10")
  elseif cmd=="bst" then submit("BST",arg:upper())
  elseif cmd=="status" then local s=report();say(string.format("Chat %d | Horn %d | Roster %d | Ledger %dg | Musters %d | BST %s",s.chat,s.horn,s.roster,s.gold,s.muster,s.bst))
  else say("/btdev sim [chat|horn|roster|ledger|muster|bst|sync|status]") end
end

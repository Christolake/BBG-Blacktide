local ADDON,BT=...
local R,S=BT.RaidPoints,{}
BT.RaidPointsSession=S
-- Operator-local evidence only. Never grants loot, writes balances, receives
-- claimed rolls, or distributes unapproved wishlists. No persistence on reload.
local session
local function safe(v)
  return not (issecretvalue and issecretvalue(v))
end
local function text(v,max)
  return safe(v) and type(v)=="string" and #v>0 and #v<=max and not v:find("[%c|]") and v or nil
end
local function int(v,max)
  return safe(v) and type(v)=="number" and v>=1 and v<=max and v==math.floor(v)
end
local function call(f,...)
  if type(f)~="function" then return nil end
  local ok,a,b,c=pcall(f,...)
  if ok and safe(a) and safe(b) and safe(c) then return a,b,c end
end
local function authority()
  local domain,epoch,key=BT.Trust.RaidPointsContext()
  if not domain or not (BT.RaidOperatorSelf and BT.RaidOperatorSelf() or BT.RealOfficerSelf()) then return nil end
  local view=R.View()
  if not view then return nil end
  return view,domain,epoch,key
end
local function current()
  if not session then return nil end
  local view,domain,epoch,key=authority()
  if not view or domain~=session.domain or epoch~=session.epoch or key~=session.key
    or view.sequence~=session.sequence or BT.Trust.Status().version~=session.policy or BT.GuildName()~=session.guild then
    session=nil;return nil
  end
  return session
end
local function nameKey(name,realm,localRealm)
  if not text(name,60) or not text(realm,80) or realm:lower()~=localRealm:lower() then return nil end
  -- The journal uses full two-part character names, never RP display names.
  local n,r=name:match("^([^%-]+)%-(.+)$")
  if r and r:lower()~=realm:lower() then return nil end
  return (n or name):lower()
end
local function group(realm,guild)
  if call(IsInRaid)~=true then return nil end
  local n=call(GetNumGroupMembers)
  if not int(n,40) then return nil end
  local out={}
  for i=1,n do
    local unit="raid"..i
    if call(GetGuildInfo,unit)~=guild then return nil end
    local guid=call(UnitGUID,unit)
    local _,r=call(UnitName,unit)
    local name=call(BT.UnitFullName,unit)
    if not text(guid,100) or not text(name,60) then return nil end
    local k=nameKey(name,r and r~="" and r or realm,realm)
    if not k then return nil end
    if k then
      if out[k] then return nil end
      out[k]={guid=guid,name=name,index=i,online=call(UnitIsConnected,unit)==true}
    end
  end
  return out
end
local function master(s)
  -- the game's master looter (C_PartyInfo.GetLootMethod on newer clients,
  -- the global GetLootMethod on older ones: see BT.MasterLooterUnit)
  local unit
  if BT.MasterLooterUnit then unit=BT.MasterLooterUnit()
  else
    local method,_,raidIndex=call(GetLootMethod)
    unit=method=="master" and int(raidIndex,40) and "raid"..raidIndex or nil
  end
  if type(unit)~="string" or not unit:match("^raid%d+$") then return false end
  local guid=call(UnitGUID,"player")
  return guid~=nil and guid==call(UnitGUID,unit)
end
local function inGroup(s,p)
  local g=group(s.realm,s.guild)
  local m=g and g[p.nameKey]
  return m and m.guid==p.guid and m.online
end

local function groupMatches(s)
  local g=group(s.realm,s.guild)
  if not g then return false end
  local known={}
  for _,p in pairs(s.people) do
    if p.guid then
      local m=g[p.nameKey]
      if not m or m.guid~=p.guid or not m.online then return false end
      known[p.nameKey]=true
    end
  end
  for k in pairs(g) do if not known[k] then return false end end
  return true
end

-- No invocation of GoW debug or RCLC helpers, and no mutation of foreign data.
-- The published schema does not expose a reliable export timestamp everywhere:
-- even a non-stale indicator is not proof of freshness. Require explicit review.
-- When this client's own GoW holds no current list for this guild: the import
-- an officer pasted here (GoWShare.lua, S.Import), at most eight days old and
-- kept on this client alone. Never what other members sent over the channel.
-- A raider who is not in the import has no wishlist, and Start refuses.
local function imported(s)
  local G=BT.GoWShare
  local imp=G and G.Imported and G.Imported()
  if not imp or imp.guild~=s.guild then return nil end
  local byName={}
  for _,p in pairs(s.people) do
    local list=G.ImportedItems(p.name)
    if type(list)=="table" then
      local items={}
      for _,id in ipairs(list) do if int(id,99999999) then items[id]=true end end
      byName[p.nameKey]=items
    end
  end
  return byName,imp.at
end
local function wishes(s)
  local gow=rawget(_G,"GuildsOfWow")
  local w=type(gow)=="table" and gow.Wishlists
  local state=type(w)=="table" and w.state
  local d=type(state)=="table" and state.guildWishlistData
  if type(d)~="table" or d.guild~=s.guild or d.guildRealmNormalized~=s.realm
    or d.guildRegionId~=s.region or type(d.wishlists)~="table" then return imported(s) end
  if type(w.IsWishlistDataStale)=="function" and call(w.IsWishlistDataStale,w)~=false then return imported(s) end
  local byName,seen={},{}
  if #d.wishlists>1500 then return nil end
  for i,e in pairs(d.wishlists) do
    if not int(i,1500) or type(e)~="table" then return nil end
    local k=nameKey(e.name,e.realmNameNormalized,s.realm)
    if k then
      if seen[k] or type(e.wishlist)~="table" or #e.wishlist>250 then return nil end
      seen[k]=true
      local items={}
      for j,item in pairs(e.wishlist) do
        if not int(j,250) or type(item)~="table" or not int(item.itemId,99999999)
          or (item.isObtained~=nil and type(item.isObtained)~="boolean") then return nil end
        if not item.isObtained then items[item.itemId]=true end
      end
      byName[k]=items
    end
  end
  return byName
end
function S.Prepare(eventId,crew)
  if current() then return false,"active" end
  local view,domain,epoch,key=authority()
  if not view or type(crew)~="string" then return false,"authority" end
  local event
  for _,e in ipairs(BT.Voyages.RaidEvents()) do if e.id==eventId then event=e end end
  if not event or event.t<BT.Now() or view.raids[event.id] or (view.phase==1 and view.phaseOneRaids>=8) then return false,"event" end
  local g=group(event.realm,event.guild)
  if not g then return false,"group" end
  local s={domain=domain,epoch=epoch,key=key,sequence=view.sequence,phase=view.phase,bonusRules=view.bonusRules,policy=BT.Trust.Status().version,
    id=event.id,title=event.title,sourceId=event.sourceId,t=event.t,scheduled=event.scheduled or event.t,guild=event.guild,realm=event.realm,region=event.region,
    crew=crew,people={},phaseOneRaids=view.phaseOneRaids,stage="prepare",receipts={},audit={},roundNo=0}
  local count=0
  for _,m in ipairs(view.members) do
    if m.crew==crew then
      local k=nameKey(m.main,s.realm,s.realm)
      if not k then return false,"identity" end
      local p=g[k]
      s.people[m.id]={id=m.id,name=m.main,nameKey=k,balance=m.balance,initialBalance=m.balance,guid=p and p.guid,active=false}
      if p and p.online then count=count+1 end
    end
  end
  if count==0 then return false,"group" end
  -- No unsupported guests/alts may silently be excluded from the ranking.
  local known={}
  for _,p in pairs(s.people) do if known[p.nameKey] then return false,"identity" end;known[p.nameKey]=true end
  for k in pairs(g) do if not known[k] then return false,"identity" end end
  session=s
  return true
end
function S.Declare(id,spec,activate)
  local s=current();local p=s and s.people[id]
  if not p or s.stage~="prepare" or not p.guid or not inGroup(s,p)
    or (spec~="tank" and spec~="healer" and spec~="dps") or type(activate)~="boolean"
    or (s.phase==1 and activate) then return false end
  p.spec,p.active=spec,activate
  return true
end
function S.Start(approved)
  local s=current()
  if not s or s.stage~="prepare" or approved~=true then return false,"start" end
  if BT.Now()>s.t then return false,"event" end
  if not master(s) then return false,"master" end
  local valid=false
  for _,e in ipairs(BT.Voyages.RaidEvents()) do if e.id==s.id and (e.scheduled or e.t)==s.scheduled then valid=true end end
  if not valid then return false,"event" end
  if not groupMatches(s) then return false,"group" end
  local w,importedAt=wishes(s)
  if not w then return false,"wishlist" end
  local present=0
  for _,p in pairs(s.people) do
    if p.guid then
      if not p.spec then return false,"spec" end
      if not w[p.nameKey] then return false,"wishlist" end
      present=present+1
    end
  end
  if present==0 then return false,"group" end
  for _,p in pairs(s.people) do p.wishlist=w[p.nameKey] end
  s.wishlistImported=importedAt
  s.stage="running"
  return true
end
-- One reviewed operation, scoped to the frozen online roster. No credit
-- for standby, guests or disconnected players. The GM still signs separately.
function S.ApprovePresent(confirmed)
  local s=current()
  if not s or confirmed~=true or s.stage~="running" or s.round or not master(s) then return false,"master" end
  if not groupMatches(s) then return false,"group" end
  for _,p in pairs(s.people) do if p.guid then p.attendance="present" end end
  return true
end
function S.Attendance(id,kind,confirmed)
  local s=current();local p=s and s.people[id]
  if not p or s.stage~="running" or confirmed~=true then return false end
  if s.round and (s.round.state~="classify" or kind~="present") then return false end
  if kind=="present" then
    if not p.guid or not inGroup(s,p) then return false end
  elseif kind=="standby" then
    if s.phase~=2 or p.guid then return false end
  elseif kind=="clear" then
    if p.delivered then return false,"attendance" end
  else return false end
  if kind=="clear" then p.attendance=nil else p.attendance=kind end
  return true
end

-- Compile only the localized Blizzard format, including positional formats.
-- Match complete system message, not a substring or a player's chat.
local function rollParser(fmt,display)
  if not text(fmt,300) then return nil end
  local p,slots,i,nextSlot={}, {},1,1
  local seen={}
  while i<=#fmt do
    local c=fmt:sub(i,i)
    if c=="%" then
      local tail=fmt:sub(i)
      local pos,typ=tail:match("^%%([1-4])%$([sd])")
      local size
      if pos then size=4;pos=tonumber(pos)
      else typ=tail:match("^%%([sd])");pos=nextSlot;nextSlot=nextSlot+1;size=2 end
      if not typ or pos>4 or seen[pos] or (pos==1 and typ~="s") or (pos~=1 and typ~="d") then return nil end
      seen[pos]=true;slots[#slots+1]=pos
      p[#p+1]=typ=="s" and "(.+)" or "(%d+)"
      i=i+size
    else
      p[#p+1]=c:match("[%^%$%(%)%%%.%[%]%*%+%-%?]") and "%"..c or c
      i=i+1
    end
  end
  if #slots~=4 then return nil end
  local pattern="^"..table.concat(p).."$"
  return function(msg)
    if not text(msg,300) then return nil end
    local captured={msg:match(pattern)}
    if #captured~=4 then return nil end
    local v={}
    for j,k in ipairs(slots) do v[k]=captured[j] end
    local roll,low,high=tonumber(v[2]),tonumber(v[3]),tonumber(v[4])
    if low==1 and (high==100 or (display and high==160)) and int(roll,high) and text(v[1],80) then
      if display then return v[1],roll,high end
      return v[1],roll
    end
  end
end
-- A visual d160 is never valid evidence for a d100 + DKP round.
function S.RollParser(fmt) return rollParser(fmt,false) end
function S.DisplayRollParser(fmt) return rollParser(fmt,true) end
function S.OpenRound(item)
  local s=current()
  if not s or s.stage~="running" or s.round or s.roundNo>=250 then return false end
  if not master(s) then return false,"master" end
  if not int(item,99999999) then return false,"item" end
  if not groupMatches(s) then return false,"group" end
  s.roundNo=s.roundNo+1
  s.round={item=item,id="drop-"..s.roundNo,tiers={},rolls={},state="classify"}
  return true
end
function S.Classify(id,tier)
  local s=current();local r=s and s.round;local p=s and s.people[id]
  if not r or r.state~="classify" or not p or not p.guid or not p.wishlist
    or not inGroup(s,p) or (tier~="pass" and tier~="main" and tier~="off" and tier~="wish") then return false end
  if tier=="wish" and not p.wishlist[r.item] then return false end
  if (tier=="main" or tier=="off") and p.wishlist[r.item] then return false end
  r.tiers[id]=tier
  return true
end
function S.BeginRoll()
  local s=current();local r=s and s.round
  if not r or r.state~="classify" or not S.RollParser(RANDOM_ROLL_RESULT) then return false end
  if not master(s) then return false,"master" end
  if not groupMatches(s) then return false,"group" end
  -- Attendance cannot be changed during a roll. Check before locking the round.
  for id,p in pairs(s.people) do
    if p.guid and not r.tiers[id] then return false,"tier" end
    if p.guid and r.tiers[id]~="pass" and p.attendance~="present" then return false,"attendance" end
  end
  r.state="rolling";r.started=BT.Now()
  return true
end
local function receive(_,msg)
  local s=current();local r=s and s.round
  if not r or r.state~="rolling" or not master(s) or BT.Now()-r.started>120 then return end
  local parse=S.RollParser(RANDOM_ROLL_RESULT)
  if not parse then return end
  local name,roll=parse(msg)
  if not name then return end
  local k=nameKey(name,s.realm,s.realm)
  if not k then return end
  for id,p in pairs(s.people) do
    if k==p.nameKey and r.tiers[id] and r.tiers[id]~="pass" and not r.rolls[id]
      and (not r.restricted or r.restricted[id]) and inGroup(s,p) then r.rolls[id]=roll;return end
  end
end
BT.On("CHAT_MSG_SYSTEM",receive)
function S.Pass(id)
  local s=current();local r=s and s.round
  if not r or r.state~="rolling" or r.restricted or not r.tiers[id] or r.rolls[id] then return false end
  r.tiers[id]="pass";return true
end
function S.CloseRoll()
  local s=current();local r=s and s.round
  if not r or r.state~="rolling" then return false end
  if not master(s) then return false,"master" end
  if not groupMatches(s) then return false,"group" end
  local candidates,wishesCount={},0
  for id,roll in pairs(r.rolls) do
    local p=s.people[id];local t=r.tiers[id]
    if not inGroup(s,p) then return false end
    if t=="wish" then wishesCount=wishesCount+1 end
    candidates[#candidates+1]={member=id,roll=roll,priority=t=="wish" and 1 or t=="main" and 2 or 3,
      balance=p.balance,activated=s.phase==2 and t=="wish" and p.active,spent=false}
  end
  -- A classified wish who has not rolled must explicitly pass or roll; don't
  -- silently change priority. Same for MS/OS. Only the tied players reroll.
  for id,t in pairs(r.tiers) do
    if t~="pass" and (not r.restricted or r.restricted[id]) and not r.rolls[id] then return false,"pending" end
  end
  if #candidates==0 then
    -- Everyone explicitly passed. Keep the item in the review without a receipt.
    if r.restricted or #s.audit>=500 then return false end
    s.audit[#s.audit+1]={item=r.item,drop=r.id,contested=false,score=0,winners="PASS",scores={}}
    s.round=nil
    return true
  end
  local contested=r.contested or wishesCount>=2
  -- A tiebreaker is a fresh d100 without a bonus. Preserve the original
  -- contest and activation for the single debit on confirmed delivery.
  for _,c in ipairs(candidates) do c.activated=c.activated and contested and not r.restricted end
  local winners,score=R.Resolve(candidates)
  if not winners then return false end
  -- Retain all closed round scores for the officer/GM review export, including
  -- tie attempts. This evidence is still untrusted until independently reviewed.
  local evidence={}
  local record={item=r.item,drop=r.id,at=BT.Now(),tiebreak=r.restricted~=nil,contested=contested,score=score,winners=table.concat(winners,","),scores={}}
  record.rolled={}                -- the same rolls, kept apart for the raid report
  for _,c in ipairs(candidates) do
    local p=s.people[c.member]
    evidence[#evidence+1]=table.concat({c.member,c.priority,c.roll,c.activated and c.balance or 0},":")
    record.scores[#record.scores+1]=p.name.." | "..r.tiers[c.member].." | "..c.roll.." | +"..
      ((c.activated and not c.spent) and c.balance or 0)
    record.rolled[#record.rolled+1]={name=p.name,tier=r.tiers[c.member],roll=c.roll,
      bonus=(c.activated and not c.spent) and c.balance or 0}
  end
  table.sort(record.scores)
  table.sort(evidence)
  record.line=table.concat({"Z",r.id,r.item,record.at,table.concat(evidence,",")},"|")
  if #s.audit>=500 then return false end
  s.audit[#s.audit+1]=record
  r.winners,r.score,r.contested=winners,score,contested
  r.state=#winners==1 and "result" or "tie"
  -- Presentation only; a cosmetic failure must never affect adjudication.
  if BT.DiceRolls then pcall(BT.DiceRolls.ShowResults,candidates,s.people) end
  return true
end
function S.Reroll()
  local s=current();local r=s and s.round
  if not r or r.state~="tie" or not master(s) or not groupMatches(s) then return false end
  r.restricted={}
  for _,id in ipairs(r.winners) do r.restricted[id]=true end
  r.rolls={};r.state="rolling";r.started=BT.Now()
  r.winners,r.score=nil,nil
  return true
end
-- A tie has no Pass option. If the window expired, let only the missing
-- tied players finish. A roll already recorded cannot be replaced.
function S.ResumeTiebreak()
  local s=current();local r=s and s.round
  if not r or r.state~="rolling" or not r.restricted or BT.Now()-r.started<120
    or not master(s) or not groupMatches(s) then return false end
  for id in pairs(r.restricted) do
    if not r.rolls[id] then
      r.started=BT.Now()
      return true
    end
  end
  return false
end
function S.ConfirmDelivery(confirmed)
  local s=current();local r=s and s.round
  if not r or r.state~="result" or confirmed~=true or not master(s) or not groupMatches(s) then return false end
  local id=r.winners[1];local p=s.people[id]
  if not inGroup(s,p) or p.attendance~="present" then return false,"attendance" end
  local charge=s.phase==2 and r.tiers[id]=="wish" and r.contested and p.active
  local debit=charge and R.AwardCost(p.balance) or 0
  local row
  if debit>0 then
    row=table.concat({"L",id,r.item,r.id},"|")
  else
    row=table.concat({"W",id,r.item,r.id,s.phase==1 and "phase1" or
      r.tiers[id]=="wish" and (r.contested and (p.active and "zero" or "inactive") or "uncontested") or "other"},"|")
  end
  -- Only confirmed delivery charges the provisional balance; losing a roll
  -- never charges. Subsequent rounds use the entire remaining balance.
  p.delivered=true
  p.balance=p.balance-debit
  s.receipts[#s.receipts+1]=row.."|@"..BT.Now()
  s.audit[#s.audit].delivered=true
  s.audit[#s.audit].debit=debit
  s.audit[#s.audit].remaining=p.balance
  s.audit[#s.audit].to=p.name
  s.audit[#s.audit].tier=r.tiers[id]
  s.round=nil
  return true
end
-- No automatic award or disenchant. A cancelled round is for a mistaken
-- selection before rolls only; after rolling, abort the entire unsigned session.
function S.CancelRound()
  local s=current()
  if not s or not s.round or s.round.state~="classify" then return false end
  s.round=nil;return true
end
function S.Draft()
  local s=current()
  if not s or (s.stage~="running" and s.stage~="closed") or s.round then return nil end
  if s.stage=="closed" then return s.draft end
  local lines={}
  if s.phase==2 and s.bonusRules~=2 then lines[#lines+1]="B|2" end
  lines[#lines+1]="R|"..s.id.."|"..s.crew
  local receipt=0
  for _,record in ipairs(s.audit) do
    if record.line then lines[#lines+1]=record.line end
    if record.delivered then
      receipt=receipt+1
      lines[#lines+1]=s.receipts[receipt]
    end
  end
  if receipt~=#s.receipts then return nil,"receipt" end
  local ids={}
  for id,p in pairs(s.people) do if p.attendance then ids[#ids+1]=id end end
  if #ids==0 then return nil,"attendance" end
  table.sort(ids)
  local closed=BT.Now()
  for _,id in ipairs(ids) do lines[#lines+1]="A|"..id.."|"..s.people[id].attendance.."|@"..closed end
  lines[#lines+1]="E"
  local raw,err=R.Draft(s.sequence,lines)
  if raw then s.stage="closed";s.draft=raw end
  return raw,err
end
function S.Review()
  local s=current()
  if not s or s.stage~="closed" then return nil end
  local rows={"UNSIGNED OPERATOR EVIDENCE — NOT AN AUTHORIZATION",
    "GoW event: "..s.title.." / "..s.sourceId,"Event hash: "..s.id,
    "Guild: "..s.guild.." / Realm: "..s.realm.." / Region: "..s.region,
    "Scheduled UTC epoch: "..s.t,"Crew: "..s.crew.." / Phase: "..s.phase.." / Base revision: "..s.sequence,
    "Declarations and attendance (operator approved):"}
  local participants={}
  for id,p in pairs(s.people) do
    if p.guid or p.attendance then
      participants[#participants+1]=p.name.." | "..id.." | "..(p.spec or "-").." | "..(p.active and "activated" or "inactive").." | "..p.initialBalance.." -> "..p.balance.." | "..(p.attendance or "not credited")
    end
  end
  table.sort(participants)
  for _,line in ipairs(participants) do rows[#rows+1]=line end
  for _,r in ipairs(s.audit) do
    rows[#rows+1]=r.drop..(r.tiebreak and " reroll" or "").." item #"..r.item.." | contested: "..tostring(r.contested).." | winners: "..r.winners..
      " | score: "..r.score.." | delivered: "..tostring(r.delivered==true)..
      (r.delivered and (" | DKP debit: "..r.debit.." | remaining: "..r.remaining) or "")
    for _,line in ipairs(r.scores) do rows[#rows+1]=line end
  end
  local out=table.concat(rows,"\n")
  if #out>R.MaxBytes then return nil end
  -- Plain clipboard text, no WoW markup or arbitrary notes.
  return (out:gsub("|","/"))
end
-- The raid's results as plain text for a Discord log channel: attendance, loot
-- won, Dad KP used and every roll. The addon cannot reach Discord, so the raid
-- leader copies it and pastes it there. It is the operator's own record, the
-- same unsigned evidence as the review, and changes nothing in the session.
-- A Discord message holds 2,000 characters, so the report comes as a list of
-- messages, each whole lines and at most S.ReportMax bytes; nothing is left out.
S.ReportMax=1900
local function discord(v)
  -- nothing a name or a title holds may read as markup, a mention or a link
  v=tostring(v or ""):gsub("[%c|]"," "):gsub("([\\%*_~`>#%[%]%(%)])","\\%1"):gsub("@","@ "):gsub("://",": //")
  return v
end
local function itemName(id)
  local ok,name=pcall(function() return GetItemInfo and GetItemInfo(id) end)
  name=ok and type(name)=="string" and name~="" and name or nil
  return name and (discord(name).." (#"..id..")") or ("item #"..id)
end
local TIER={wish="wishlist",main="main spec",off="off spec"}
-- one line of names too long for a message is cut between names
local function fit(lines,line,max)
  while #line>max do
    local cut
    for at in line:gmatch("(), ") do if at<=max then cut=at else break end end
    if not cut then cut=max end
    lines[#lines+1]=line:sub(1,cut-1)
    line=(line:sub(cut):gsub("^,? *",""))
  end
  lines[#lines+1]=line
end
function S.Report()
  local s=current()
  if not s or (s.stage~="running" and s.stage~="closed") or s.round then return nil end
  local title="**Raid report: "..discord(s.title):sub(1,200).."**"
  local max=S.ReportMax-#title-16                -- (room for the title and "(12/12)" on each message)
  local lines={}
  local function add(line) fit(lines,line,max) end
  add("Team: "..discord(s.crew).." · "..(date or os.date)("!%Y-%m-%d",s.t).." · run by "..discord(BT.me or "?")..
    (s.stage=="closed" and "" or " · session still open"))
  local kinds,uncredited={},{}
  for _,p in pairs(s.people) do
    if p.attendance then
      kinds[p.attendance]=kinds[p.attendance] or {}
      table.insert(kinds[p.attendance],discord(p.name))
    elseif p.guid then uncredited[#uncredited+1]=discord(p.name) end
  end
  for _,kind in ipairs({"present","standby"}) do
    local names=kinds[kind]
    if names then
      table.sort(names)
      add("**"..(kind=="present" and "Attendance" or "Standby").." ("..#names..")**: "..table.concat(names,", "))
    end
  end
  if #uncredited>0 then
    table.sort(uncredited)
    add("**In the raid, not credited ("..#uncredited..")**: "..table.concat(uncredited,", "))
  end
  local loot,rolls,used,spent,won={},{},{},{},0
  for _,r in ipairs(s.audit) do
    local item=itemName(r.item)
    if r.winners=="PASS" then loot[#loot+1]="- "..item..": everyone passed"
    elseif r.delivered then
      won=won+1
      local mine
      for _,x in ipairs(r.rolled or {}) do if x.name==r.to then mine=x end end
      loot[#loot+1]="- "..item.." to **"..discord(r.to).."** ("..(TIER[r.tier] or "roll")..
        (mine and (r.tiebreak and (", won the tie-break with "..mine.roll)
          or (", rolled "..mine.roll..(mine.bonus>0 and (" +"..mine.bonus) or ""))) or "")..")"..
        ((r.debit or 0)>0 and (" · Dad KP used "..r.debit) or "")
      if (r.debit or 0)>0 then
        if not used[r.to] then used[r.to]=0;spent[#spent+1]=r.to end
        used[r.to]=used[r.to]+r.debit
      end
    end
    if r.rolled and #r.rolled>0 then
      local parts={}
      for _,x in ipairs(r.rolled) do
        parts[#parts+1]=discord(x.name).." "..x.roll..(x.bonus>0 and ("+"..x.bonus) or "").." ("..(TIER[x.tier] or x.tier)..")"
      end
      table.sort(parts)
      rolls[#rolls+1]="- "..item..(r.tiebreak and " (tie-break)" or "")..": "..table.concat(parts,", ")
    end
  end
  add("**Loot won ("..won..")**")
  if #loot==0 then add("- none") end
  for _,line in ipairs(loot) do add(line) end
  table.sort(spent)
  local kp={}
  for _,name in ipairs(spent) do kp[#kp+1]=discord(name).." "..used[name] end
  add("**Dad KP used**: "..(#kp>0 and table.concat(kp,", ") or "none"))
  if #rolls>0 then
    add("**Rolls**")
    for _,line in ipairs(rolls) do add(line) end
  end
  -- whole lines into as few messages as hold them
  local bodies,body={},nil
  for _,line in ipairs(lines) do
    if body and #body+1+#line>max then bodies[#bodies+1]=body;body=nil end
    body=body and (body.."\n"..line) or line
  end
  bodies[#bodies+1]=body
  local out={}
  for i,text in ipairs(bodies) do
    out[i]=title..(#bodies>1 and (" ("..i.."/"..#bodies..")") or "").."\n"..text
  end
  return out
end
function S.Abort() session=nil end
function S.View()
  local s=current()
  if not s then return nil end
  local v={stage=s.stage,title=s.title,sourceId=s.sourceId,phase=s.phase,crew=s.crew,people={},receipts=#s.receipts,wishlistImported=s.wishlistImported}
  local r=s.round
  if r then
    v.round={state=r.state,item=r.item,score=r.score,winners={},pending=0,tiebreak=r.restricted~=nil}
    if r.state=="rolling" then
      v.round.seconds=math.max(0,120-(BT.Now()-r.started))
      for id,tier in pairs(r.tiers) do
        if tier~="pass" and not r.rolls[id] and (not r.restricted or r.restricted[id]) then
          v.round.pending=v.round.pending+1
        end
      end
    end
    for _,id in ipairs(r.winners or {}) do v.round.winners[#v.round.winners+1]=s.people[id].name end
  end
  for id,p in pairs(s.people) do
    v.people[#v.people+1]={id=id,name=p.name,balance=p.balance,active=p.active,spent=p.balance==0,
      delivered=p.delivered,present=p.guid~=nil,spec=p.spec,attendance=p.attendance,tier=r and (not r.restricted or r.restricted[id]) and r.tiers[id],
      roll=r and r.rolls[id],wish=r and p.wishlist and p.wishlist[r.item] or false}
  end
  if r then
    local wishes=0
    for _,p in ipairs(v.people) do if p.roll and p.tier=="wish" then wishes=wishes+1 end end
    for _,p in ipairs(v.people) do
      if p.roll then
        p.bonus=(not r.restricted and wishes>1 and s.phase==2 and p.active and p.tier=="wish") and p.balance or 0
        p.total=p.roll+p.bonus
      end
    end
  end
  table.sort(v.people,function(a,b)return a.name<b.name end)
  return v
end
BT.On("PLAYER_GUILD_UPDATE",function() current() end)

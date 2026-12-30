local ADDON,BT=...
local P={revision=0}
BT.RaidProgress=P
local active,lastWin
-- Personal observations used by export stay separate from shared history.
-- RaidHistory persists a read-only projection for members.
local observations={}
local function persistent()
  return BT.RealOfficerSelf and BT.RealOfficerSelf()
end

-- Observations belong to one character. They never authorize points or attendance.
local function scope()
  if not BT.db or not BT.ExperimentalVisible("spoils") then return end
  local guid=UnitGUID("player")
  local guild=BT.GuildName()
  if guild and guid then return BT.Identity()..":"..guid end
end

function P.Data()
  local key=scope()
  if not persistent() then return key and observations[key] or {} end
  return key and BT.db.raidProgress and BT.db.raidProgress[key] or {}
end

local function roster(capacity,raid)
  local people,company={},0
  local guild=BT.GuildName()
  local total=GetNumGroupMembers()
  for i=1,total do
    local unit="raid"..i
    local name,_,group,_,class,_,zone,online=GetRaidRosterInfo(i)
    if name and online and group and (capacity==0 or (group-1)*5<capacity)
      and (not UnitIsConnected or UnitIsConnected(unit))
      and (not zone or zone=="" or zone==raid or (GetRealZoneText and zone==GetRealZoneText())) then
      local g=GetGuildInfo(unit)
      local member=g and (BT.SameGuild(g,guild) or BT.IsSisterGuild(g))
      if member then company=company+1 end
      local role=UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit)
      people[#people+1]={name=name,class=class,role=role,guest=not member}
    end
  end
  if #people>=2 and company>#people/2 then return people end
end

-- A crew label needs a majority of unambiguous matches in the verified list.
local function crewOf(people)
  local function majority(byName)
    local counts={}
    for _,m in ipairs(people) do
      local crew=not m.guest and byName[(BT.Short and BT.Short(m.name) or m.name):lower()]
      if crew then
        counts[crew]=(counts[crew] or 0)+1
        if counts[crew]>#people/2 then return crew end
      end
    end
  end
  local function assign(index,name,crew)
    if not name or not crew or crew=="" then return end
    local key=(BT.Short and BT.Short(name) or name):lower()
    if index[key]==nil then index[key]=crew
    elseif index[key]~=crew then index[key]=false end
  end
  local ok,view=pcall(BT.RaidPoints.View)
  local ledger={}
  for _,m in ipairs(ok and view and view.members or {}) do assign(ledger,m.main,m.crew) end
  local crew=majority(ledger)
  if crew then return crew end
  local gow=BT.GoWBridge
  if not gow or not gow.Teams or not gow.Members then return end
  local linked={}
  local loaded,teams=pcall(gow.Teams)
  for _,team in ipairs(loaded and teams or {}) do
    local found,members=pcall(gow.Members,team.id)
    for _,m in ipairs(found and members or {}) do assign(linked,m.name,team.name) end
  end
  return majority(linked)
end

-- Cosmetic only. Never infer team leadership from master loot or raid rank.
function P.VictoryTeam(raid)
  if not IsInRaid() or not BT.ExperimentalVisible("spoils") or
    (BT.RaidLedger and BT.RaidLedger.Practicing and BT.RaidLedger.Practicing()) then return end
  local name,kind,_,_,cap=GetInstanceInfo()
  if kind~="raid" or name~=raid then return end
  local people=roster(cap or 0,raid)
  if not people then return end
  local crew=crewOf(people)
  if not crew then return end
  local info=BT.RaidTeams and BT.RaidTeams.Info(crew)
  if info and info.confirmed and info.leader then
    for _,person in ipairs(people) do
      if not person.guest and person.name:lower()==info.leader:lower() then return crew,info.leader end
    end
  end
  return crew
end

local function start(id,name,difficulty,size)
  active=nil
  local key=scope()
  if BT.RaidLedger and BT.RaidLedger.Practicing and BT.RaidLedger.Practicing() then return end
  if not key or not IsInRaid or not IsInRaid() or not id or not name then return end
  local raid,kind,diff,label,cap,_,_,map=GetInstanceInfo()
  if kind~="raid" or not map or not raid then return end
  local ok,people=pcall(roster,cap or size or 0,raid)
  if not ok or not people then return end
  active={scope=key,officer=persistent(),id=id,name=name,raid=raid,diff=difficulty or diff,label=label,
    key=map..":"..(difficulty or diff or 0),people=people,started=GetTime(),crew=crewOf(people)}
end

local function sample()
  if not active or not UnitHealthMax then return end
  local hp,max=UnitHealth("boss1"),UnitHealthMax("boss1")
  if max and max>0 and hp and hp>0 and hp<=max then
    active.low=math.min(active.low or 100,hp*100/max)
  end
end

local function bossCount(a)
  if not GetNumSavedInstances or not GetSavedInstanceInfo then return end
  for i=1,GetNumSavedInstances() do
    local name,_,_,diff,_,_,_,raid,_,_,total=GetSavedInstanceInfo(i)
    if raid and name==a.raid and diff==a.diff and total and total>0 then return total end
  end
end

local function updateCount(r)
  local ok,count=pcall(bossCount,{raid=r.name,diff=r.diff})
  if ok and count then r.total=count end
  if not r.total or r.clear then return end
  local n,last=0,nil
  for id,b in pairs(r.bosses) do
    local first=b.first[""]
    if first then
      n=n+1
      if not last or last.time<first.time then last={time=first.time,id=id} end
    end
  end
  if n==r.total then r.clear=last end
end

local function finish(id,name,diff,size,success)
  local a=active
  if not a or id~=a.id or diff~=a.diff then return end
  active=nil
  if scope()~=a.scope or persistent()~=a.officer or (success~=0 and success~=1) then return end
  local now=BT.Now()
  local seconds=math.max(0,math.floor(GetTime()-a.started+.5))
  local records=observations
  if persistent() then
    BT.db.raidProgress=BT.db.raidProgress or {}
    records=BT.db.raidProgress
  end
  local raids=records[a.scope] or {}
  records[a.scope]=raids
  local raid=raids[a.key] or {name=a.raid,label=a.label,bosses={}}
  raids[a.key]=raid
  raid.time=now
  raid.diff=a.diff
  local b=raid.bosses[id] or {tries={},first={},fastest={},counts={},best={}}
  raid.bosses[id]=b
  b.name=a.name
  local t={time=now,seconds=seconds,win=success==1,low=a.low,crew=a.crew,people=a.people}
  table.insert(b.tries,1,t)
  if #b.tries>100 then table.remove(b.tries) end
  for _,k in ipairs({"",t.crew}) do
    b.counts[k]=(b.counts[k] or 0)+1
    if t.win then
      b.first[k]=b.first[k] or t
      b.fastest[k]=math.min(b.fastest[k] or seconds,seconds)
    elseif t.low and (not b.best[k] or t.low<b.best[k].low) then
      b.best[k]={low=t.low,time=t.time}
    end
  end
  if t.win then
    lastWin={id=id,at=now}
    updateCount(raid)
    if not raid.total and RequestRaidInfo then pcall(RequestRaidInfo) end
  end
  if P.RecordHistory then P.RecordHistory(a.key,raid,id,b,t) end
  P.revision=P.revision+1
  if BT.Roleplay and BT.Roleplay.RefreshHub then BT.Roleplay.RefreshHub() end
end

local events=CreateFrame("Frame")
for _,event in ipairs({"ENCOUNTER_START","ENCOUNTER_END","BOSS_KILL","UNIT_HEALTH","PLAYER_ENTERING_WORLD","PLAYER_GUILD_UPDATE","UPDATE_INSTANCE_INFO"}) do
  pcall(events.RegisterEvent,events,event)
end
events:SetScript("OnEvent",function(_,event,...)
  if event=="ENCOUNTER_START" then start(...)
  elseif event=="ENCOUNTER_END" then finish(...)
  elseif event=="BOSS_KILL" then
    local id,name=...
    if not active and name and (not lastWin or id~=lastWin.id or BT.Now()-lastWin.at>15) then start(id,name) end
    if active and active.id==id then finish(id,active.name,active.diff,nil,1) end
  elseif event=="UNIT_HEALTH" then
    if active and (...)=="boss1" then pcall(sample) end
  elseif event=="UPDATE_INSTANCE_INFO" then
    for _,r in pairs(P.Data()) do
      updateCount(r)
    end
    P.revision=P.revision+1
    if BT.Roleplay and BT.Roleplay.RefreshHub then BT.Roleplay.RefreshHub() end
  elseif event=="PLAYER_ENTERING_WORLD" or (active and active.scope~=scope()) then active=nil end
end)

local function newest(a,b) return a.time>b.time end
local function stamp(t) return date("%d/%m/%y %H:%M",t) end
local function duration(s) if s==0 then return "—" end return ("%d:%02d"):format(math.floor(s/60),s%60) end
local function title(r) return r.name..(r.label and r.label~="" and " · "..r.label or "") end

local function history() return P.PublicData and P.PublicData() or P.Data() end
function P.Firsts()
  local rows={}
  for key,r in pairs(history()) do
    local function add(id,name,t)
      rows[#rows+1]={raid=key,id=id,name=name,zone=title(r),time=t.time,stamp=stamp(t.time)}
    end
    if r.clear then add(r.clear.id,BT.L.rp_clear,r.clear) end
    for id,b in pairs(r.bosses) do
      if b.first[""] then add(id,b.name,b.first[""]) end
    end
  end
  table.sort(rows,function(a,b)
    if a.time==b.time then return a.name<b.name end
    return newest(a,b)
  end)
  return rows
end

function P.NextCrew(current)
  local names,seen={},{}
  for _,r in pairs(history()) do
    for _,b in pairs(r.bosses) do
      for crew in pairs(b.counts) do
        if crew~="" and not seen[crew] then
          names[#names+1]=crew
          seen[crew]=true
        end
      end
    end
  end
  table.sort(names)
  if current=="" then return names[1] or "" end
  for i,name in ipairs(names) do if name==current then return names[i+1] or "" end end
  return ""
end

function P.Week()
  local reset=C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset
  local remaining=reset and reset()
  if remaining and remaining>0 and remaining<=604800 then
    return BT.Now()+remaining-604800,BT.L.rp_week
  end
  return BT.Now()-604800,BT.L.rp_days
end

local roles={TANK="tank",HEALER="healer",DAMAGER="dps"}
function P.Rows(state)
  local L=BT.L
  local since=state.week and P.Week() or 0
  local crew=state.crew
  local raids,rows={},{}
  for key,r in pairs(history()) do
    local bosses,kills={},0
    for id,b in pairs(r.bosses) do
      local tries,low,win,record={},nil,false,nil
      for _,t in ipairs(b.tries) do
        if t.time>=since and (crew=="" or crew==t.crew) then
          tries[#tries+1]=t
          if t.win then win=true;record=math.min(record or t.seconds,t.seconds)
          elseif t.low then low=math.min(low or 100,t.low) end
        end
      end
      local first=not state.week and b.first[crew]
      if first then win=true;record=b.fastest[crew] end
      if win then kills=kills+1 end
      local best=not state.week and b.best[crew]
      if best then low=best.low end
      local count=state.week and #tries or b.counts[crew] or 0
      if first or best or #tries>0 then
        bosses[#bosses+1]={id=id,name=b.name,tries=tries,first=first,record=record,
          count=count,low=low,time=(tries[1] or first or best).time}
      end
    end
    table.sort(bosses,newest)
    if bosses[1] then
      raids[#raids+1]={key=key,name=r.name,title=title(r),bosses=bosses,time=bosses[1].time,
        score=kills.."/"..(r.total or "?")}
    end
  end
  table.sort(raids,newest)
  if state.raid==nil and raids[1] then state.raid=raids[1].key end
  local function add(main,crewText,balance,action)
    rows[#rows+1]={main=main,crew=crewText,balance=balance,action=action}
  end
  for _,r in ipairs(raids) do
    local open=state.raid==r.key
    add((open and "− " or "+ ")..r.title,stamp(r.time),r.score,function()
      if open then state.raid=false else state.raid=r.key end
      state.boss=nil;state.at=nil
    end)
    local header=rows[#rows]
    header.raidName,header.title,header.open=r.name,r.title,open
    header.attempts=0
    for _,b in ipairs(r.bosses) do header.attempts=header.attempts+b.count end
    if open then
      for _,b in ipairs(r.bosses) do
        local selected=state.boss==b.id
        local best=b.record and BT.Lf("rp_record",duration(b.record))
          or (b.low and ("%.1f%%"):format(b.low) or L.rp_wipe)
        add("    "..(selected and "− " or "+ ")..b.name,BT.Lf("rp_tries",b.count),best,function()
          if selected then state.boss=nil else state.boss=b.id end
          state.at=nil
        end)
        if not b.record then rows[#rows].health=b.low end
        if selected then
          rows[#rows].focus=true
          local function attempt(t,first)
            local result=t.win and L.rp_kill or L.rp_wipe
            if not t.win and t.low then result=result..(" %.1f%%"):format(t.low) end
            add("        "..(first and L.rp_first or result).." · "..stamp(t.time),
              t.crew or L.rp_company,duration(t.seconds),function()
                if state.at==t.time then state.at=nil else state.at=t.time end
              end)
            if state.at==t.time then
              for _,m in ipairs(t.people) do
                add("            "..m.name..(m.guest and " *" or ""),m.class or "",
                  m.role and L["raid_crew_"..(roles[m.role] or "unknown")] or "")
              end
            end
          end
          if b.first then attempt(b.first,true) end
          for _,t in ipairs(b.tries) do
            if not b.first or t.time~=b.first.time then attempt(t,false) end
          end
        end
      end
    end
  end
  return rows
end

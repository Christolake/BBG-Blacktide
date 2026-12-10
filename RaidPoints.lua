local ADDON, BT = ...
local R = {}
BT.RaidPoints = R

-- Versioned, append-only accounting engine. No addon message or local balance
-- can authorize a credit. V1 accepts only complete GM-attested journals.
local MAX_BYTES, MAX_ROWS = 131072, 4096
R.MaxBytes = MAX_BYTES
-- Pure rules shared by the signed journal, live session and isolated demo.
function R.AwardCost(balance) return math.min(20,balance) end
function R.AttendanceBalance(phase,balance)
  return math.min(phase==1 and 40 or 60,balance+(phase==1 and 5 or 10))
end
local function token(s)
  return type(s) == "string" and #s <= 40 and s:match("^[a-z0-9][a-z0-9_-]*$") ~= nil
end
local function number(s, limit)
  if type(s) ~= "string" or #s > 12 or not s:match("^%d+$") then return nil end
  local n = tonumber(s)
  if n > limit or tostring(n) ~= s then return nil end
  return n
end
local function name(s)
  return type(s) == "string" and #s <= 60 and #s > 0 and not s:find("[|%c]")
    and not s:find("^%s") and not s:find("%s$") and not s:find("  ",1,true)
end

-- All totals are derived from canonical operations; no balance field is accepted.
-- M = approved member identity, R = scheduled raid, L = contested activated
-- award confirmed delivered, A = attendance/standby, E = atomic end, P = phase II.
function R.Replay(raw, domain, epoch)
  if type(raw) ~= "string" or #raw > MAX_BYTES or raw:find("\r",1,true)
    or raw:sub(-1) == "\n" or raw:find("\n\n",1,true) then return nil,"format" end
  local head, body = raw:match("^([^\n]+)\n?(.*)$")
  if not head then return nil,"format" end
  local d, ep, seq = head:match("^RAIDPOINTS1|([^|]+)|(%d+)|(%d+)$")
  ep,seq = number(ep,999),number(seq,999999)
  if d ~= domain or not ep or ep ~= epoch or not seq or seq < 1 then return nil,"domain" end
  if raw ~= head .. (body ~= "" and "\n"..body or "") then return nil,"format" end
  local state = { sequence=seq, body=body, phase=1, bonusRules=1, members={}, raids={}, history={}, phaseOneRaids=0 }
  local memberNames, active, rows = {},nil,0
  for line in body:gmatch("[^\n]+") do
    rows=rows+1
    if rows>MAX_ROWS then return nil,"size" end
    local id, crew, main = line:match("^M|([^|]+)|([^|]+)|([^|]+)$")
    if id then
      if active or not token(id) or not token(crew) or not name(main)
        or state.members[id] or memberNames[main:lower()] then return nil,"member" end
      state.members[id]={id=id,crew=crew,main=main,balance=0}
      memberNames[main:lower()]=true
    elseif line=="P|2" then
      if active or state.phase~=1 then return nil,"phase" end
      state.phase=2
    elseif line=="B|2" then
      -- Explicit append-only rule change. Historical raids keep their original
      -- one-win limit; old clients reject this marker rather than misaccount.
      if active or state.phase~=2 or state.bonusRules~=1 then return nil,"bonus_rules" end
      state.bonusRules=2
    else
      local raid, raidCrew=line:match("^R|([^|]+)|([^|]+)$")
      if raid then
        if active or not (token(raid) or (#raid==64 and raid:match("^[0-9a-f]+$"))) or not token(raidCrew) or state.raids[raid] then return nil,"raid" end
        if state.phase==1 and state.phaseOneRaids>=8 then return nil,"phase" end
        active={id=raid,crew=raidCrew,attendance={},awards={},delivered={},spent={},creditStarted=false}
      elseif line=="E" then
        if not active or not next(active.attendance) then return nil,"raid" end
        for who in pairs(active.delivered) do
          if active.attendance[who]~="present" then return nil,"attendance" end
        end
        local attendees={}
        for who in pairs(active.attendance) do attendees[#attendees+1]=who end
        table.sort(attendees)
        for _,who in ipairs(attendees) do
          local kind=active.attendance[who]
          local m=state.members[who]
          local before=m.balance
          m.balance=R.AttendanceBalance(state.phase,before)
          state.history[#state.history+1]={raid=active.id,member=who,kind=kind,delta=m.balance-before}
        end
        state.raids[active.id]=true
        if state.phase==1 then state.phaseOneRaids=state.phaseOneRaids+1 end
        active=nil
      else
        local who, kind = line:match("^A|([^|]+)|([^|]+)$")
        if who then
          local m=state.members[who]
          if not active or not m or m.crew~=active.crew or active.attendance[who]
            or (kind~="present" and (kind~="standby" or state.phase~=2)) then return nil,"attendance" end
          active.attendance[who]=kind
          active.creditStarted=true
        elseif line:sub(1,2)=="W|" then
          -- A delivered no-charge receipt: Phase I, or Phase II outside a
          -- contested wishlist. No balance field or implicit debit accepted.
          local who,item,award,reason=line:match("^W|([^|]+)|([^|]+)|([^|]+)|([^|]+)$")
          local m=state.members[who]
          if not active or active.creditStarted or not m or m.crew~=active.crew
            or not number(item,99999999) or item=="0" or not token(award)
            or active.spent[award] or (reason~="other" and reason~="uncontested"
              and (reason~="phase1" or state.phase~=1) and (reason~="zero" or state.phase~=2 or m.balance~=0)
              and (reason~="inactive" or state.phase~=2 or state.bonusRules~=2)) then return nil,"receipt" end
          active.delivered[who]=true
          active.spent[award]=true
          state.history[#state.history+1]={raid=active.id,member=who,kind="loot",item=tonumber(item),award=award,delta=0}
        else
          local winner, item, award = line:match("^L|([^|]+)|([^|]+)|([^|]+)$")
          local m=state.members[winner]
          if not winner or not active or active.creditStarted or state.phase~=2 or not m
            or m.crew~=active.crew or not number(item,99999999) or item=="0"
            or not token(award) or active.spent[award] or (state.bonusRules==1 and active.awards[winner])
            or m.balance==0 then return nil,"award" end
          local debit=R.AwardCost(m.balance)
          m.balance=m.balance-debit
          active.awards[winner]=true
          active.delivered[winner]=true
          active.spent[award]=true
          state.history[#state.history+1]={raid=active.id,member=winner,kind="loot",item=tonumber(item),award=award,delta=-debit}
        end
      end
    end
  end
  if active then return nil,"incomplete" end
  return state
end

-- Pure candidate calculator: eligibility/priority and genuine game rolls must
-- be established by the session controller, not by the player sending a number.
-- Does not grant loot or change the accounting journal.
function R.Resolve(candidates)
  if type(candidates)~="table" or #candidates<1 or #candidates>40 then return nil,"candidates" end
  local count=0
  for k in pairs(candidates) do
    if type(k)~="number" or k~=math.floor(k) or k<1 or k>#candidates then return nil,"candidates" end
    count=count+1
  end
  if count~=#candidates then return nil,"candidates" end
  local seen, winners, high, best = {},{},nil,nil
  for _,c in ipairs(candidates) do
    if type(c)~="table" or not token(c.member) or seen[c.member] or type(c.roll)~="number"
      or c.roll~=math.floor(c.roll) or c.roll<1 or c.roll>100
      or type(c.priority)~="number" or c.priority~=math.floor(c.priority) or c.priority<1 or c.priority>5
      or type(c.balance)~="number" or c.balance~=math.floor(c.balance) or c.balance<0 or c.balance>60
      or type(c.activated)~="boolean" or type(c.spent)~="boolean" then return nil,"candidate" end
    seen[c.member]=true
    local score=c.roll+((c.activated and not c.spent) and c.balance or 0)
    if not best or c.priority<best or (c.priority==best and score>high) then
      best,high,winners=c.priority,score,{c.member}
    elseif c.priority==best and score==high then winners[#winners+1]=c.member end
  end
  table.sort(winners)
  return winners,high
end

local cached
local function context()
  local t=BT.Trust
  if not BT.db or not t or not t.RaidPointsContext then return nil end
  return t.RaidPointsContext()
end
local function verified(raw,sig,domain,epoch)
  local state,err=R.Replay(raw,domain,epoch)
  if not state then return nil,err end
  if not BT.Trust.VerifyRaidPoints(raw,sig) then return nil,"signature" end
  return state
end
local function journal(domain)
  local all=BT.db and BT.db.raidPoints
  return type(all)=="table" and all[domain] or nil
end
local function read(domain,epoch,key)
  local old=journal(domain)
  if not old then return nil,"missing" end
  if type(old)~="table" then return nil,"invalid" end
  if old.conflict then return nil,"conflict" end
  if cached and cached.domain==domain and cached.epoch==epoch and cached.key==key and cached.raw==old.raw and cached.sig==old.sig then
    return cached.state
  end
  local state,err=verified(old.raw,old.sig,domain,epoch)
  if not state then return nil,err end
  cached={domain=domain,epoch=epoch,key=key,raw=old.raw,sig=old.sig,state=state}
  return state
end
local function prefix(old,new)
  return old=="" or new==old or new:sub(1,#old+1)==old.."\n"
end
function R.Import(raw,sig)
  local domain,epoch,key=context()
  if not domain then return false,"inactive" end
  local state,err=verified(raw,sig,domain,epoch)
  if not state then return false,err end
  local old=journal(domain)
  if old then
    local previous,why=read(domain,epoch,key)
    if not previous then return false,why end
    if state.sequence==previous.sequence and raw==old.raw then return true,"unchanged" end
    if state.sequence<previous.sequence and prefix(state.body,previous.body) then return false,"older" end
    if state.sequence<=previous.sequence or not prefix(previous.body,state.body) then
      old.conflict=true;cached=nil
      return false,"conflict"
    end
    if state.body==previous.body then return false,"unchanged" end
  end
  if type(BT.db.raidPoints)~="table" then BT.db.raidPoints={} end
  BT.db.raidPoints[domain]={raw=raw,sig=sig}
  cached={domain=domain,epoch=epoch,key=key,raw=raw,sig=sig,state=state}
  return true
end
function R.ImportPasted(text)
  if type(text)~="string" or #text>(MAX_BYTES+514)*2+10 then return false,"size" end
  if text:sub(1,10)=="RP-SIGNED:" then
    local hex=text:sub(11)
    if #hex%2~=0 or not hex:match("^[0-9a-f]+$") then return false,"format" end
    text=(hex:gsub("..",function(c) return string.char(tonumber(c,16)) end))
  end
  if #text>MAX_BYTES+514 then return false,"size" end
  local sig,raw=text:match("^([0-9a-f]+)\n(.+)$")
  if not sig or #sig~=512 then return false,"format" end
  return R.Import(raw,sig)
end
function R.View()
  local domain,epoch,key=context()
  if not domain then return nil,"inactive" end
  local state,err=read(domain,epoch,key)
  if not state then return nil,err end
  -- Return a fresh view; never expose the verification cache to UI callers.
  local rows={}
  for _,m in pairs(state.members) do
    rows[#rows+1]={id=m.id,main=m.main,crew=m.crew,balance=m.balance}
  end
  table.sort(rows,function(a,b) return a.main:lower()<b.main:lower() end)
  local history={}
  for i,h in ipairs(state.history) do
    history[i]={raid=h.raid,member=h.member,kind=h.kind,delta=h.delta,item=h.item,award=h.award}
  end
  local raids={}
  for id in pairs(state.raids) do raids[id]=true end
  return {phase=state.phase,bonusRules=state.bonusRules,sequence=state.sequence,members=rows,history=history,raids=raids,phaseOneRaids=state.phaseOneRaids}
end

-- Drafts are deliberately unsigned, never imported or broadcast. The signer
-- validates the entire extension with the same parser.
function R.Draft(sequence,lines)
  local domain,epoch,key=context()
  if not domain then return nil,"inactive" end
  local state,err=read(domain,epoch,key)
  if not state or state.sequence~=sequence then return nil,err or "stale" end
  local raw="RAIDPOINTS1|"..domain.."|"..epoch.."|"..(sequence+1).."\n"..
    (state.body~="" and state.body.."\n" or "")..table.concat(lines,"\n")
  if not R.Replay(raw,domain,epoch) then return nil,"invalid" end
  return raw
end

-- Public GM-signed journal only. The existing bounded BST transport can
-- distribute small revisions; larger journals must be imported manually.
R.SyncMax=25024
function R.SyncDocument()
  local domain,epoch,key=context()
  if not domain then return nil end
  local state=read(domain,epoch,key)
  if not state then return nil end
  local old=journal(domain)
  local raw=old.sig.."\n"..old.raw
  if #raw>R.SyncMax then return nil end
  return {kind="D",guild="-",policy=BT.Trust.Status().version,sequence=state.sequence,raw=raw}
end
function R.WantsDocument(guild,policy,sequence,hash)
  local domain,epoch,key=context()
  if not domain or guild~="-" or policy~=BT.Trust.Status().version
    or type(sequence)~="number" or sequence<1 or sequence>999999 or sequence~=math.floor(sequence) then return false end
  local state=read(domain,epoch,key)
  -- Verify same-revision offers too, to detect signed forks. Never accept a
  -- malformed or conflicted local journal by silently overwriting it.
  if not journal(domain) then return true end
  if not state or sequence<state.sequence then return false end
  if sequence==state.sequence and hash then
    if not cached.wireHash then
      local old=journal(domain)
      cached.wireHash=BT.Security.SHA256(old.sig.."\n"..old.raw)
    end
    if cached.wireHash==hash then return false end
  end
  return true
end
function R.ImportDocument(raw,guild,policy,sequence)
  if type(raw)~="string" or #raw>R.SyncMax or not R.WantsDocument(guild,policy,sequence) then return false end
  local sig,body=raw:match("^([0-9a-f]+)\n(.+)$")
  local seq=body and body:match("^RAIDPOINTS1|[^|]+|%d+|(%d+)")
  if not sig or #sig~=512 or tonumber(seq)~=sequence then return false end
  return R.Import(body,sig)
end

local _, real = ...
-- Pure, isolated test contexts: no live DB, roster, network, or credentials.
local E = {}
real.DevTestEngine = E
local factories, fixtures = real.DevTestFactories, real.DevTestFixtures
local F = fixtures.bst_governance_fixture
local function env(clock)
  return {GetTime=clock or function() return 0 end, Realm=function() return nil end}
end
local function loadModule(name, bt, clock)
  factories[name]("BlacktideDev", bt, env(clock))
end
local guildNames = {"Blacktide","The Tide Rises","Prospective guild","Artissanus Gherræ"}
local function context(guild)
  local wall = F.now
  local b={db={},roster={},Now=function() return wall end,Trim=function(s) return s:match("^%s*(.-)%s*$") end,
    GuildName=function() return guild end,Identity=function() return "US:RPPVP:Horde:blacktide" end,
    On=function() end,After=function() end,Comms={On=function() end}}
  loadModule("Config",b)
  b.Config.guilds.future={key="future",displayName=guildNames[3],company="blacktide",officerMaxRank=2}
  b.Config.authority.keys={{name="GM",role="gm",n=F.root},{name="Backup",role="recovery",n=F.backup},{name="Officer",role="officer",n=F.officer}}
  b.Config.trust.rootKeys.gm=F.root
  b.Config.trust.recoveryKey=F.backup
  b.Config.trust.enabled=true
  function b.GuildCfgByName(g) for _,c in pairs(b.Config.guilds) do if c.displayName==g then return c end end end
  function b.MyGuildCfg() return b.GuildCfgByName(guild) end
  function b.ConfiguredCompanyOf(g) local c=b.GuildCfgByName(g);return c and c.company end
  function b.CompanyOf(g)
    if not b.Trust.IsAdmitted(guild) or not b.Trust.IsAdmitted(g) then return nil end
    return b.ConfiguredCompanyOf(g)
  end
  function b.SameGuild(a,c) return a==c end
  function b.IsSisterGuild(g) return g~=guild and b.CompanyOf(g)=="blacktide" end
  function b.IsOfficerName(name)
    local max=b.CompanyOfficerMaxRank(b.MyGuildCfg())
    return max~=nil and b.roster[name]~=nil and b.roster[name].rank>=0 and b.roster[name].rank<=max
  end
  loadModule("Security",b);loadModule("Trust",b);loadModule("Officers",b)
  return b,function(t) wall=t end
end
E.Guilds=guildNames
function E.InspectRank(index,rank,skipAdmission)
  assert(type(index)=="number" and guildNames[index] and type(rank)=="number" and rank%1==0 and rank>=0 and rank<=9)
  local b=context(guildNames[index])
  local bound=b.CompanyOfficerMaxRank(b.MyGuildCfg())
  b.roster.TestMember={rank=rank}
  return {limit=bound,officer=bound~=nil and b.IsOfficerName("TestMember"),gm=index==1 and rank<=1,
    admittedByFixture=not skipAdmission and index<=2 and b.Trust.ImportSigned(F.p1.envelope) and b.Trust.IsAdmitted(guildNames[index]) or false}
end
-- Independent signed fixture state, never the live Trust instance.
function E.SimulateTrust(action)
  local b,setTime=context("Blacktide")
  local t=b.Trust
  if not t.ImportSigned(F.p1.envelope) or not t.ImportSigned(F.roster) then return end
  if action=="EXPIRE" then setTime(F.now+301)
  elseif action=="REVOKE" then
    if not t.ImportSigned(F.p2.envelope) then return end
  elseif action=="RECOVER" then
    if not t.ImportSigned(F.p2.envelope) or not t.ImportSigned(F.recovery.envelope)
      or not t.ImportSigned(F.newPolicy.envelope) or not t.ImportSigned(F.newRoster) then return end
  elseif action~="RESET" then return end
  return {action=action,primary=t.IsAdmitted("Blacktide") and true or false,
    ttr=t.IsAdmitted("The Tide Rises") and true or false,
    roster=t.RosterNames("The Tide Rises")~=nil,version=t.Status().version}
end
-- Stateful, signed public fixtures for the native-channel pilot.
-- The fixture private keys were discarded; the game never signs a real policy.
function E.NewPilotTrust()
  local b=context("Blacktide")
  local t=b.Trust
  if not t.ImportSigned(F.p1.envelope) or not t.ImportSigned(F.roster) then return nil end
  local stage="active"
  local P={}
  function P.Admitted() return t.IsAdmitted("The Tide Rises") and t.RosterNames("The Tide Rises")~=nil end
  function P.DenyOfficer()
    return stage=="active" and not t.ImportSigned(F.officerPolicy.envelope) and P.Admitted()
  end
  function P.Revoke()
    if stage~="active" or not t.ImportSigned(F.p2.envelope) or P.Admitted() then return false end
    stage="revoked";return true
  end
  function P.Recover()
    if stage~="revoked" or not t.ImportSigned(F.recovery.envelope) or t.Status().active
      or not t.ImportSigned(F.newPolicy.envelope) or not t.ImportSigned(F.newRoster)
      or not P.Admitted() or t.ImportSigned(F.p1.envelope) then return false end
    stage="recovered";return true
  end
  return P
end
local groups={}
E.Groups={"ranks","credentials","sync"}
local function result(results,id,label,ok)
  results[#results+1]={id=id,label=label,status=ok and "PASS" or "FAIL"}
end
groups.ranks=function(check)
  for i=1,4 do
    for rank=0,9 do
      local r=E.InspectRank(i,rank,true)
      local expected=i==1 and 3 or (i==2 or i==3) and 2 or nil
      check(r.limit==expected and r.officer==(expected~=nil and rank<=expected),"Rank matrix "..i.."/"..rank)
    end
  end
  local b=context("Blacktide")
  b.Trust.ImportSigned(F.p1.envelope)
  b.Trust.ImportSigned(F.roster)
  check(b.Officers.CompanyOfficerGuild("Officer")=="The Tide Rises","Signed remote officer")
  b.roster.Officer={rank=4}
  check(not b.Officers.CompanyOfficerGuild("Officer"),"Local roster overrides remote claim")
end
groups.credentials=function(check)
  local b,setTime=context("Blacktide")
  local t=b.Trust
  local function p(k) return t.ImportSigned(F[k].envelope) end
  check(not p("legacy"),"Legacy policy rejected")
  check(not p("backupPolicy") and not p("officerPolicy"),"Root-only policy signing")
  check(not p("badPrimary") and not p("badSandbox"),"Primary protection / standalone exclusion")
  check(p("p1") and t.IsAdmitted("Blacktide") and t.IsAdmitted("The Tide Rises"),"Valid membership policy")
  check(not t.IsAdmitted(guildNames[3]),"Prospective guild requires admission")
  check(not p("sharedDelegate"),"Shared credential cannot issue delegated roster")
  check(not t.ImportSigned(F.officerRoster) and t.ImportSigned(F.roster),"Root-signed roster")
  check(t.RosterNames("The Tide Rises")~=nil,"Current roster accepted")
  setTime(F.now+301)
  check(not t.RosterNames("The Tide Rises"),"Credential expiry")
  setTime(F.now)
  check(p("p2") and not t.IsAdmitted("The Tide Rises") and not t.RosterNames("The Tide Rises"),"Secondary removal / revocation")
  check(not p("p1"),"Old policy replay refused")
  check(p("high") and not p("fakeRecovery") and not p("wrongEpoch"),"Recovery authority separation")
  check(p("recovery") and not t.Status().active,"Recovery invalidates old authority")
  check(not p("high") and p("newPolicy") and t.ImportSigned(F.newRoster),"Replacement authority")
  check(not p("recovery") and not t.ImportSigned(F.roster),"Retired documents cannot replay")
  local outside=context(guildNames[4])
  check(not outside.Trust.ImportSigned(F.p1.envelope),"Standalone has no trust domain")
end
groups.sync=function(check)
  local allowed={Config=true,Security=true,Trust=true,Officers=true,TrustSync=true}
  local function loader(path,clock)
    local name=path:match("^(%a+)%.lua$")
    assert(allowed[name])
    return function(_,b) loadModule(name,b,clock) end
  end
  local function fixture(path)
    assert(path=="tests/bst_roster_fixture.lua")
    return fixtures.bst_roster_fixture
  end
  real.DevSyncSuite(loader,fixture,check,function() return 0 end)
end
function E.Run(group)
  local results={}
  if not groups[group] then return results end
  local function check(ok,label) result(results,group.."-"..(#results+1),label,ok) end
  local ok=pcall(groups[group],check)
  if not ok then result(results,group.."-runtime","Scenario execution error (details withheld)",false) end
  return results
end
-- Yield between groups, as in the interactive Test Center; the game
-- can impose a per-callback execution budget. The caller owns cancellation.
function E.RunAsync(groups,after,active,onGroup,done)
  local results={}
  local function step(i)
    if not active() then return end
    local group=groups[i]
    if not group then done(results);return end
    local rows=E.Run(group)
    for _,row in ipairs(rows) do results[#results+1]=row end
    if onGroup then onGroup(group,rows,results) end
    after(.05,function() step(i+1) end)
  end
  after(.05,function() step(1) end)
end
function E.Report(results)
  local passed,failed=0,0
  local lines={"BlacktideDev | Security Test Center","Synthetic local fixtures only | No live validation"}
  for _,r in ipairs(results) do
    if r.status=="PASS" then passed=passed+1 else failed=failed+1 end
    -- Only allow generated IDs, never include exception text or raw documents.
    if r.id:match("^%a+%-%d+$") or r.id:match("^%a+%-runtime$") then
      lines[#lines+1]=r.id.." "..(r.status=="PASS" and "PASS" or "FAIL")
    end
  end
  table.insert(lines,3,string.format("Passed: %d | Failed: %d",passed,failed))
  return table.concat(lines,"\n"),passed,failed
end

local F=dofile("tests/bst_governance_fixture.lua")
local domain,guild="US:RPPVP:Horde:blacktide","Blacktide"
local BT={db={},roster={},Now=function() return F.now end,Trim=function(s)return s:match("^%s*(.-)%s*$") end,
  GuildName=function()return guild end,Identity=function()return domain end,On=function()end,After=function()end,
  Comms={On=function()end}}
assert(loadfile("Config.lua"))("Blacktide",BT)
local ring=BT.Config.authority.keys
check(BT.Config.trust.rootKeys.gm==ring[1].n and BT.Config.trust.recoveryKey==ring[2].n,"existing public keys retained with distinct roles")
check(BT.Config.trust.enabled==true,"BST enabled for 1.3.0 live validation")
BT.Config.authority.keys={{name="GM",role="gm",n=F.root},{name="Backup",role="recovery",n=F.backup},{name="Officer",role="officer",n=F.officer}}
BT.Config.trust.rootKeys.gm=F.root;BT.Config.trust.recoveryKey=F.backup;BT.Config.trust.enabled=true
function BT.GuildCfgByName(g) for _,c in pairs(BT.Config.guilds) do if c.displayName==g then return c end end end
BT.MyGuildCfg=function()return BT.GuildCfgByName(guild)end
local frame=CreateFrame
CreateFrame=function() return {SetScript=function()end,RegisterEvent=function()end} end
assert(loadfile("Core.lua"))("Blacktide",BT)
CreateFrame=frame
BT.GuildName=function()return guild end
BT.Identity=function()return domain end
BT.Now=function()return F.now end
BT.MyGuildCfg=function()return BT.GuildCfgByName(guild)end
BT.ConfiguredCompanyOf=function(g)local c=BT.GuildCfgByName(g);return c and c.company end
BT.SameGuild=function(a,b)return a==b end
BT.IsSisterGuild=function(g)return g~=guild and BT.CompanyOf(g)=="blacktide" end
BT.IsOfficerName=function()return false end
assert(loadfile("Security.lua"))("Blacktide",BT)
assert(loadfile("Trust.lua"))("Blacktide",BT)
assert(loadfile("Officers.lua"))("Blacktide",BT)
local T=BT.Trust
local function p(k)return T.ImportSigned(F[k].envelope) end
check(not p("legacy"),"production demands signed membership")
check(not p("backupPolicy") and not p("officerPolicy"),"backup and shared officer keys cannot sign policies")
check(not p("badPrimary") and not p("badSandbox"),"primary permanent and standalone excluded")
check(p("p1") and T.IsAdmitted("Blacktide") and T.IsAdmitted("The Tide Rises") and BT.CompanyOf("The Tide Rises")=="blacktide","GM admits configured guilds")
check(not p("sharedDelegate"),"shared officer key cannot become delegated roster issuer")
check(not T.ImportSigned(F.officerRoster) and T.ImportSigned(F.roster),"only root may sign roster directly with existing keys")
check(T.RosterNames("The Tide Rises")[2]=="Officer","root-signed roster grants current authorization")
check(p("p2") and not T.IsAdmitted("The Tide Rises") and not BT.CompanyOf("The Tide Rises") and not T.RosterNames("The Tide Rises"),"root can remove secondary")
guild="The Tide Rises"
check(not T.Status().active,"removed guild cannot use active Company")
guild="Blacktide"
check(p("high"),"high old-epoch revision can be valid")
check(not p("fakeRecovery") and not p("wrongEpoch"),"GM cannot issue recovery or cross epoch")
check(p("recovery") and not T.Status().active,"backup recovery invalidates previous authority")
check(#T.SyncDocuments()==1 and T.SyncDocuments()[1].kind=="K","recovery propagates without active policy")
check(not p("high") and not p("wrongEpoch"),"retired root cannot reclaim authority")
check(p("newPolicy") and T.ImportSigned(F.newRoster),"replacement root and roster accepted")
check(not p("recovery") and not T.ImportSigned(F.roster),"no recovery replay or old roster")
assert(loadfile("Trust.lua"))("Blacktide",BT);T=BT.Trust
check(T.Status().active and T.Status().version==1000000001,"recovery survives reload")
local saved=BT.db;BT.db={}
BT.Config.trust.recoveryMinEpoch[domain]=1
check(not p("p1") and p("recovery") and p("newPolicy"),"compiled recovery floor protects fresh installs")
BT.db=saved
check(not BT.Security.CanRule() and not BT.Security.CanSignOfficers(),"legacy signing disabled in BST")
BT.db.devMode=true;BT.devOfficer=true
check(not BT.DevOfficer() and not BT.ToggleDevOfficer(),"production has no development override")

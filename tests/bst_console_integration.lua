-- Python console -> actual addon verifier. All inputs are synthetic and temporary.
bit=bit or bit32 or require("bit")
unpack=unpack or table.unpack
local root=arg[1]
local function read(p)
  local f=assert(io.open(root.."/"..p,"rb"));local v=f:read("*a");f:close();return v
end
local g="Blacktide"
local BT={db={},roster={},Now=function()return 1800000000 end,
  Trim=function(s)return s:match("^%s*(.-)%s*$") end,
  GuildName=function()return g end,Identity=function()return "US:RPPVP:Horde:blacktide" end,
  On=function()end,After=function()end,Comms={On=function()end}}
assert(loadfile("Config.lua"))("Blacktide",BT)
BT.Config.authority.keys={{name="Guild Master",role="gm",n=read("gm.txt")},{name="Backup (offline)",role="recovery",n=read("backup.txt")}}
BT.Config.trust.rootKeys.gm=read("gm.txt")
BT.Config.trust.recoveryKey=read("backup.txt")
BT.Config.trust.enabled=true
function BT.GuildCfgByName(name)
  for _,c in pairs(BT.Config.guilds) do if c.displayName==name then return c end end
end
BT.MyGuildCfg=function()return BT.GuildCfgByName(g)end
assert(loadfile("Security.lua"))("Blacktide",BT)
assert(loadfile("Trust.lua"))("Blacktide",BT)
assert(loadfile("Officers.lua"))("Blacktide",BT)
local T=BT.Trust
assert(T.ImportSigned(read("initial/01-company-policy.txt")))
assert(T.ImportSigned(read("initial/02-blacktide-officers.txt")))
assert(T.ImportSigned(read("initial/03-tiderises-officers.txt")))
assert(T.Status().active and T.RosterStatus("The Tide Rises").active)
BT.RealOfficerSelf=function()return true end
BT.me="Example Warchief"
BT.rosterGuild=g
BT.rosterCount=2
BT.roster={["Example Warchief"]={rankIndex=0},["Example Guard"]={rankIndex=3}}
assert(T.LocalDelegation().subject==BT.me)
assert(T.LocalRosterChange()=="current")
BT.roster["Example Guard"]=nil;BT.rosterCount=1
assert(T.LocalRosterChange()=="revocation")
local delayed
BT.Security.SignAsync=function(_,_,_,done) delayed=done end
local stale
assert(T.SignOwnRoster(read("delegate-test-only.txt"),function(ok)stale=ok end))
BT.roster["New Officer"]={rankIndex=2};BT.rosterCount=2
delayed("invalid")
assert(stale==false and #T.RosterNames("Blacktide")==2)
BT.roster["New Officer"]=nil;BT.rosterCount=1
local realSign=BT.Security.Sign
BT.Security.SignAsync=function(msg,d,n,done) done(realSign(msg,d,n)) end
local accepted
assert(T.SignOwnRoster(read("delegate-test-only.txt"),function(ok)accepted=ok end))
assert(accepted and #T.RosterNames("Blacktide")==1 and T.LocalRosterChange()=="current")
assert(not T.ImportSigned(read("initial/02-blacktide-officers.txt")))
BT.me="Other Officer"
assert(not T.LocalDelegation())
BT.me="Example Warchief";BT.RealOfficerSelf=function()return false end
assert(not T.LocalDelegation())
assert(T.ImportSigned(read("recovery/00-recovery.txt")))
assert(not T.Status().active)
assert(not T.ImportSigned(read("initial/01-company-policy.txt")))
assert(T.ImportSigned(read("replacement/01-company-policy.txt")))
assert(T.ImportSigned(read("replacement/02-blacktide-officers.txt")))
assert(T.ImportSigned(read("replacement/03-tiderises-officers.txt")))
assert(T.Status().active and T.RosterStatus("Blacktide").active)
print("Console documents accepted by actual BST verifier")

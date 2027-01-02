-- Real signature fixtures, with the production officer authorization boundary.
local F=dofile("tests/bst_roster_fixture.lua")
local now,guild=F.now,"Blacktide"
local handlers={}
local BT={db={},roster={},Now=function() return now end,Trim=function(s) return s:match("^%s*(.-)%s*$") end,
  GuildName=function() return guild end,Identity=function() return "US:RPPVP:Horde:blacktide" end,
  On=function() end,After=function() end,Comms={On=function(k,f) handlers[k]=f end}}
assert(loadfile("Config.lua"))("Blacktide",BT)
  BT.Config.trust.requireMembership=false
BT.Config.guilds.future={key="future",displayName="Tides Still Rises",company="blacktide",officerMaxRank=9}
function BT.GuildCfgByName(g)
  for _,c in pairs(BT.Config.guilds) do if c.displayName==g then return c end end
end
BT.MyGuildCfg=function() return BT.GuildCfgByName(guild) end
BT.CompanyOf=function(g) local c=BT.GuildCfgByName(g);return c and c.company end
BT.SameGuild=function(a,b) return a==b end
BT.IsSisterGuild=function(g) return g~=guild and BT.CompanyOf(g)=="blacktide" end
BT.IsOfficerName=function(name) return BT.roster[name] and BT.roster[name].rankIndex<=BT.CompanyOfficerMaxRank(BT.MyGuildCfg()) end
assert(loadfile("Security.lua"))("Blacktide",BT)
assert(loadfile("Trust.lua"))("Blacktide",BT)
assert(loadfile("Officers.lua"))("Blacktide",BT)
local T,O=BT.Trust,BT.Officers
local function policy(k) return T.InstallPolicy(F[k].raw,F[k].sig,"gm") end
local function install(k) return T.InstallOfficerRoster(F[k].record,F[k].sig) end
-- Provisioning is read-only and available before activation.
local exporter=true
BT.RealOfficerSelf=function() return exporter end
BT.rosterGuild=guild;BT.rosterCount=3
BT.roster={["GM Test"]={rankIndex=0},["Officer Test"]={rankIndex=3},["Member Test"]={rankIndex=4}}
check(T.ExportOwnRoster()=="ROSTER1\n0|GM Test\n3|Officer Test","primary can prepare unsigned roster before activation")
guild="The Tide Rises"
check(not T.ExportOwnRoster(),"stale guild roster cannot be exported")
BT.rosterGuild=guild
check(T.ExportOwnRoster()=="ROSTER1\n0|GM Test","secondary uses its own rank ceiling")
exporter=false
check(not T.ExportOwnRoster(),"member cannot prepare officer roster")
exporter=true;guild="Artissanus Gherræ"
check(not T.ExportOwnRoster(),"outside guild cannot prepare Company roster")
guild="Blacktide";BT.rosterGuild=guild;BT.roster["GM Test"]=nil
check(not T.ExportOwnRoster(),"incomplete roster cannot be exported")
BT.roster={}
-- Simulate a valid legacy document, independently of the actual BST RSA checks.
BT.Security.VerifyAuthority=function() return true end
BT.db.officerDoc={version=now,guilds={{g="The Tide Rises",names={"OldOfficer"}}},sig="legacy"}
check(T.Enabled() and not O.IsOfficer("The Tide Rises","OldOfficer"),"default enabled refuses legacy officer before provisioning")
BT.Config.trust.enabled=false
check(O.IsOfficer("The Tide Rises","OldOfficer"),"BST disabled preserves legacy behavior")
BT.Config.trust.enabled=true
check(not O.IsOfficer("The Tide Rises","OldOfficer"),"BST enabled has no legacy fallback")
check(not install("first"),"no roster without policy")
BT.Config.trust.rootKeys.gm=F.root
check(policy("v1"),"signed roster policy installed")
check(install("first") and install("first"),"valid roster and idempotent retransmission")
check(O.IsOfficer("The Tide Rises","Officer") and O.CompanyOfficerGuild("Officer")=="The Tide Rises","BST integrated officer authorization")
check(not O.IsOfficer("Blacktide","Officer"),"guild-specific permissions")
check(not O.IsOfficer("The Tide Rises","OldOfficer"),"legacy officer never authorized")
check(not install("badRank") and not install("duplicate") and not install("noGM") and not install("twoGM"),"signed but invalid roster schema rejected")
check(install("primary"),"primary rank three allowed")
check(not install("futureBad") and install("future"),"future guild rank ceiling is always two")
check(not O.CompanyOfficerGuild("Officer"),"ambiguous cross-guild officer denied")
BT.roster.Officer={rankIndex=4}
check(not O.CompanyOfficerGuild("Officer"),"local nonofficer overrides remote list")
BT.roster.Officer.rankIndex=3
check(O.CompanyOfficerGuild("Officer")=="Blacktide","local roster allows real primary officer")
BT.roster.Officer=nil
check(install("second"),"new roster replaces old")
check(not install("first") and not install("conflict") and not install("backdated"),"old, conflicting and backdated records rejected")
check(not O.IsOfficer("The Tide Rises","Officer"),"removed officer no longer authorized")
local copy=T.RosterNames("The Tide Rises");copy[1]="Fake"
check(T.RosterNames("The Tide Rises")[1]=="Dora","returned list cannot modify saved roster")
local hash, calls = BT.Security.SHA256, 0
BT.Security.SHA256 = function(s) calls=calls+1; return hash(s) end
for i=1,20 do
  check(T.RosterNames("The Tide Rises")[1]=="Dora","cached roster still returns verified names")
  check(T.RosterContains("The Tide Rises","dora"),"cached roster index contains verified name")
end
check(calls==0,"identical verified roster does not repeat SHA256")
local saved=BT.db.bstRosters[T.Domain()].tiderises.record
local payload=saved.payload
saved.payload=payload:gsub("Dora","Xora")
check(#saved.payload==#payload and not T.RosterNames("The Tide Rises"),"same-length payload tampering cannot hit signature cache")
saved.payload=payload
check(T.RosterContains("The Tide Rises","dora"),"restoring exact verified bytes works")
BT.Security.SHA256=hash
BT.roster.Dora={rankIndex=4}
do
  local saved=O.CanonicalRealm
  O.CanonicalRealm=function()return "one" end
  local first=O.RosterNormalizer()
  O.CanonicalRealm=function()return "two" end
  local second=O.RosterNormalizer()
  check(first("Scout-One")=="Scout" and second("Scout-One")=="Scout-One","roster normalization keeps realm boundaries")
  O.CanonicalRealm=saved
end
BT.rosterOfficerIndex=O.IndexLocalRoster(BT.roster)
BT.rosterOfficerSource=BT.roster
BT.rosterOfficerRealm=O.CanonicalRealm()
check(not O.GuildOf("Dora"),"indexed local member overrides remote authority")
BT.roster.Dora.rankIndex=3
check(O.GuildOf("Dora")=="Blacktide","indexed local rank promotion is immediately visible")
BT.roster.Dora.rankIndex=4
check(not O.GuildOf("Dora"),"indexed local rank demotion is immediately visible")
BT.roster={}
check(O.GuildOf("Dora")=="The Tide Rises","replaced local roster cannot reuse stale index")
now=F.now+101
check(not T.RosterNames("The Tide Rises") and not install("first"),"expired newest roster cannot roll back")
assert(loadfile("Trust.lua"))("Blacktide",BT);T=BT.Trust
check(not install("first"),"replay barrier survives reload")
now=F.now
check(policy("v2") and not T.RosterNames("The Tide Rises"),"policy revision revokes prior roster")
check(not install("second"),"revoked delegate record refused")
check(policy("v3") and install("renewed"),"new policy permits new sequence")
check(O.IsOfficer("The Tide Rises","Officer"),"new policy authorizes only new roster")
guild="Artissanus Gherræ"
check(not O.IsOfficer("The Tide Rises","Officer") and not install("renewed"),"test guild isolated")

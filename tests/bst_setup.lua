-- Officer setup is a presentation layer, not an authority grant.
local guild,rank,enabled,combat,policy,channel,rosters="Blacktide",0,false,false,false,false,{}
local imported,announced=0,0
local configs={blacktide={key="blacktide",company="blacktide",displayName="Blacktide"},
  ttr={key="ttr",company="blacktide",displayName="The Tide Rises"},
  future={key="future",company="blacktide",displayName="Future Guild"}}
local cfgs={Blacktide=configs.blacktide,["The Tide Rises"]=configs.ttr,["Future Guild"]=configs.future}
local function noop() end
GetGuildInfo=function() return guild,"rank",rank end
InCombatLockdown=function() return combat end
local b={Config={guilds=configs},db={},me="Two Names",On=noop,ResolveLang=function()return "en" end,
  GuildName=function()return guild end,MyGuildCfg=function()return cfgs[guild] end,
  RealOfficerSelf=function()return cfgs[guild] and rank<=(guild=="Blacktide" and 3 or 2) end,
  Trust={Domain=function()return cfgs[guild] and "domain" end,Enabled=function()return enabled end,
    Status=function()return {active=policy} end,
    IsAdmitted=function(g)return policy and (g~="Future Guild" or rosters[g]) end,
    RosterStatus=function(g)return {active=rosters[g]} end,
    RosterNames=function(g)return rosters[g] and {"Two Names"} or nil end,
    ImportPasted=function(raw,allowRecovery)
      if raw:sub(1,2)~="P\n" and raw:sub(1,2)~="R\n" and not (allowRecovery and raw:sub(1,2)=="K\n") then return false end
      imported=imported+1;return true end},
  Officers={Full=function(n)return n end},
  TrustSync={Announce=function()announced=announced+1 end},
  Fleet={TrustStamp=function()return channel and "stamp" or nil end,Id=function()return channel and 1 or nil end}}
assert(loadfile("TrustSetup.lua"))("Blacktide",b)
local w=b.TrustSetup
assert(w.Role()=="primary" and not w.ShouldAuto())
rank=1;assert(w.Role()=="primary")
rank=2;assert(w.Role()=="officer")
rank=4;assert(not w.Role())
guild="The Tide Rises";rank=0;assert(w.Role()=="officer")
rank=1;assert(w.Role()=="officer")
rank=2;assert(w.Role()=="officer")
rank=3;assert(not w.Role())
guild="Artissanus";rank=0;assert(not w.Role() and not w.ShouldAuto())
assert(not w.ImportPublic("P\npublic"))
guild="Blacktide";rank=0
assert(not w.ImportPublic("P\npublic"))
enabled=true;assert(w.ShouldAuto())
combat=true;assert(not w.ShouldAuto());combat=false
b.db.bstSetupSeen={["domain|Blacktide|Two Names"]=true};assert(not w.ShouldAuto())
guild="The Tide Rises";assert(w.ShouldAuto())
assert(not w.ImportPublic("private key") and not w.ImportPublic("K\nrecovery") and imported==0 and announced==0)
assert(w.ImportPublic("P\npublic") and w.ImportPublic("R\npublic") and imported==2 and announced==2)
assert(not w.State().ready)
policy=true;rosters.Blacktide=true;assert(not w.State().ready)
rosters["The Tide Rises"]=true;assert(not w.State().ready)
channel=true;assert(w.State().ready and #w.State().guilds==2)
b.me="Unlisted Officer";assert(not w.State().ready);b.me="Two Names"
rosters["Future Guild"]=true;assert(w.State().ready and #w.State().guilds==3)
enabled=false;assert(not w.State().ready)
print("BST setup role, reminder, import and readiness smoke OK")

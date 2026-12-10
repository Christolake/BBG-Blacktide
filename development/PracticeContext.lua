local _,real=...
-- Private instance of the real BST modules. Only fictitious names and
-- per-kit public anchors are available. No live roster or transport.
local P={}
real.DevPracticeContext=P
P.Roles={
  primary={guild="Blacktide",me="QA Warchief",rank=1,master="QA Blacktide Master",guard="QA Blacktide Guard",guardRank=3},
  officer={guild="The Tide Rises",me="QA Tide Officer",rank=2,master="QA Tide Master",guard="QA Tide Guard",guardRank=1}
}
function P.New(role,store,anchors,clock,elapsed,after,send,printMessage,signAsync)
  local r=assert(P.Roles[role])
  local b={db=store,me=r.me,roster={},rosterGuild=r.guild,L={},On=function()end,
    Now=function()return clock()+(store.offset or 0)end,After=after,Print=printMessage,
    GuildName=function()return r.guild end,Identity=function()return "US:RPPVP:Horde:blacktide"end,
    Trim=function(s)return s:match("^%s*(.-)%s*$")end,SameGuild=function(a,c)return a==c end,
    IsMe=function(s)return s==r.me end}
  local handlers={}
  local f=real.DevTestFactories
  local env={GetTime=elapsed,Realm=function()return nil end}
  f.Config("BlacktideDev",b,env)
  b.Config.authority.keys={{name="Guild Master",role="gm",n=anchors.gm},{name="Backup (offline)",role="recovery",n=anchors.backup}}
  b.Config.trust.rootKeys.gm=anchors.gm
  b.Config.trust.recoveryKey=anchors.backup
  b.Config.trust.enabled=true
  function b.GuildCfgByName(g) for _,c in pairs(b.Config.guilds) do if c.displayName==g then return c end end end
  function b.MyGuildCfg()return b.GuildCfgByName(r.guild)end
  function b.ConfiguredCompanyOf(g)local c=b.GuildCfgByName(g);return c and c.company end
  function b.CompanyOf(g)
    return b.Trust.IsAdmitted(r.guild) and b.Trust.IsAdmitted(g) and b.ConfiguredCompanyOf(g) or nil
  end
  function b.IsSisterGuild(g)return g~=r.guild and b.CompanyOf(g)=="blacktide"end
  function b.IsOfficerName(name)
    local m=b.roster[name];return m and m.rankIndex<=b.CompanyOfficerMaxRank(b.MyGuildCfg()) or false
  end
  function b.RealOfficerSelf()return b.IsOfficerName(b.me)end
  function b.UpdateRoster()
    b.roster={[r.master]={rankIndex=0,rank=0},[r.me]={rankIndex=store.demoted and 5 or r.rank,rank=store.demoted and 5 or r.rank}}
    if not store.revoked then b.roster[r.guard]={rankIndex=r.guardRank,rank=r.guardRank}end
    b.rosterCount=store.revoked and 2 or 3
  end
  b.UpdateRoster()
  -- Only the explicitly paired QA transport may carry signed public documents.
  -- Model the existing recovery/discovery route, not the live Company channel.
  b.Comms={On=function(k,fn)handlers[k]=fn end,Broadcast=function()end,
    Fleet=function()return false end,Community=send}
  f.Security("BlacktideDev",b,env)
  if signAsync then b.Security.SignAsync=signAsync end
  f.Trust("BlacktideDev",b,env);f.Officers("BlacktideDev",b,env);f.TrustSync("BlacktideDev",b,env)
  function b.Receive(other,kind,...)
    local p=P.Roles[other]
    if not p or other==role or not handlers[kind] then return end
    b.Comms.fromChannel,b.Comms.fromGuild="community",p.guild
    handlers[kind](p.me,"CHANNEL",nil,...)
    b.Comms.fromChannel,b.Comms.fromGuild=nil,nil
  end
  return b
end

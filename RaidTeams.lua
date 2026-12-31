local ADDON,BT=...
local T={}
BT.RaidTeams=T

-- ============================================================================
--  Spoils of War teams: crest, Iron Lord, raid roles and team change requests.
--
--  A team is a Crew of the signed Dad KP journal (or a Guilds of WoW team).
--  Its crest is the guild shield with the border in the team's colour
--  (Media/spoils/team_*: base, a grey rim tinted at run time, an outline for
--  dark colours). Config.spoilsTeams names the Iron Lord and may fix a colour;
--  otherwise the colour comes from a colour word in the team's name.
--
--  Change request (wire, guild channel only, Comms.lua):
--    SWT  team  target      a member asks to move (target "" = any team)
--    SWA  requester         an officer's client confirms it got it (whisper)
--  Only real officers act on SWT; nothing changes Crew or points: officers
--  decide and sign as usual. Provisional rules (T.CanRequest): not inside a
--  raid, only from a team, not to the same team, one request a week.
-- ============================================================================
local L=BT.L
local WEEK=7*86400
local MEDIA="Interface\\AddOns\\"..ADDON.."\\Media\\spoils\\"
local WORDS={
  {"black",{.20,.20,.23},{.86,.80,.68}},{"negro",{.20,.20,.23},{.86,.80,.68}},
  {"red",{.78,.12,.14}},{"rojo",{.78,.12,.14}},{"crimson",{.70,.08,.12}},
  {"blue",{.16,.38,.80}},{"azul",{.16,.38,.80}},
  {"green",{.20,.62,.26}},{"verde",{.20,.62,.26}},
  {"gold",{.85,.66,.20}},{"yellow",{.88,.76,.20}},{"white",{.88,.86,.80}},
  {"purple",{.52,.26,.72}},{"orange",{.90,.50,.12}},{"silver",{.66,.68,.72}},{"grey",{.48,.48,.50}},{"gray",{.48,.48,.50}},
}

local function config(name)
  for _,t in ipairs(BT.Config.spoilsTeams or {}) do
    if t.name and name and t.name:lower()==name:lower() then return t end
  end
end
-- do I lead a team? the leader in Config.spoilsTeams, or one an officer confirmed
-- (Set Leader...) while the game shows Iron Lord or a higher rank. The rank alone
-- is not enough, and a leader acts only on their own team (RaidLedger.InScope).
function T.IsIronLord()
  local same=BT.GoWShare and BT.GoWShare.SameCharacter
  for _,t in ipairs(BT.Config and BT.Config.spoilsTeams or {}) do
    if t.leader and BT.me and ((same and same(t.leader,BT.me)) or t.leader==BT.me) then return true end
  end
  if BT.me and T.LeadsAny and T.LeadsAny(BT.me) then return true end
  return false
end
-- Spoils of War's Administration: officers and Iron Lords
-- BETA ONLY - remove before the release (the developer asked for it during
-- the 1.3.14 betas): the developer's character sees Spoils of War's raid
-- leader sections to test them. View only: never an officer's authority
-- (RealOfficerSelf is untouched; raid sessions and signing stay officers').
-- It switches itself off on any version without "-beta" in its number.
local BETA_TESTERS = { ["lakhae sunblight"] = "Blacktide" }
function T.BetaTester()
  local version = BT.Config and BT.Config.version or ""
  if not version:find("%-beta") then return false end
  local me = (BT.me or ""):lower()
  local guild = BETA_TESTERS[me]
  return guild ~= nil and BT.GuildName and BT.GuildName() == guild or false
end
function T.CanAdminister() return BT.RealOfficerSelf() or T.IsIronLord() or T.BetaTester() end

-- Can lead a team: Iron Lord or a higher rank, by the game's roster (mine, or
-- the sister guild's), by rank name - the order differs between the guilds.
local LEAD_RANKS={["guild master"]=true,gm=true,warchief=true,warlord=true,["blood guard"]=true,
  ["stone guard"]=true,["iron lord"]=true}
function T.IsLeaderRank(rank,index)
  return index==0 or (type(rank)=="string" and LEAD_RANKS[rank:lower()] or false)
end
function T.LeaderRank(name)
  if type(name)~="string" then return false end
  local same=BT.GoWShare and BT.GoWShare.SameCharacter
  local function rankOK(m)
    return T.IsLeaderRank(m.rank,m.rankIndex)
  end
  local function check(roster)
    if type(roster)~="table" then return nil end
    if type(roster[name])=="table" then return rankOK(roster[name]) end
    -- the same character written otherwise (with / without the realm, first name)
    local found
    for who,m in pairs(roster) do
      if type(m)=="table" and same and same(who,name) then
        if found then return false end            -- (ambiguous: nobody)
        found=m
      end
    end
    if found then return rankOK(found) end
  end
  local r=check(BT.roster)
  if r~=nil then return r end
  for other in pairs(BT.db and BT.db.crewRoster or {}) do
    local members=BT.Fleet and BT.Fleet.MentionMembers and BT.Fleet.MentionMembers(other)
    r=check(members)
    if r~=nil then return r end
  end
  return false
end
-- { name, leader, second, leaders, color = {r,g,b}, outline = {r,g,b} or nil }
-- The leader: Config.spoilsTeams' (the only one with any authority), the one
-- given, or the ones the team's Guilds of WoW description names (display only).
function T.Info(name,leader)
  if type(name)~="string" or name=="" then return nil end
  local cfg=config(name) or {}
  local color,outline=cfg.color,cfg.outline
  if not color then
    local lower=name:lower()
    for _,w in ipairs(WORDS) do
      if lower:find(w[1],1,true) then color,outline=w[2],w[3];break end
    end
  end
  if not color and BT.RaidPointsDemo and BT.RaidPointsDemo.TeamColor then color=BT.RaidPointsDemo.TeamColor(name) end
  if not color then color={BT.UI and BT.UI.ArtAccent and BT.UI.ArtAccent() or .7,.2,.2} end
  local leaders,confirmed,pending
  if cfg.leader then leaders={cfg.leader};confirmed=true
  elseif type(leader)=="table" then leaders=leader
  elseif type(leader)=="string" then leaders={leader}
  end
  -- a practice raid's team: whoever started the practice leads it
  local G=BT.RaidLedger
  if not leaders and G and G.PracticeTeam and G.PracticeTeam()==name and BT.me then leaders={BT.me};confirmed=true end
  local set=not leaders and T.SetBy(name)
  if set then
    -- an officer's choice (Set Leader...): the leader and the second it names
    for _,n in ipairs({set.l,set.s}) do
      if T.LeaderRank(n) then leaders=leaders or {};leaders[#leaders+1]=n end
    end
    confirmed=leaders~=nil
  elseif not leaders and BT.GoWBridge and BT.GoWBridge.Leaders then
    local ok,list=pcall(BT.GoWBridge.Leaders,name)
    -- (and only who holds Iron Lord or a higher rank in the game, and no officer rejected)
    if ok and type(list)=="table" then
      for _,n in ipairs(list) do
        if T.LeaderRank(n) and not (T.Rejected and T.Rejected(name,n)) then leaders=leaders or {};leaders[#leaders+1]=n end
      end
    end
    -- an officer named there needs no approval (officers act on every team anyway);
    -- anyone else is a leader waiting for an officer's approval
    if leaders then
      confirmed=true
      for _,n in ipairs(leaders) do
        if not (BT.IsOfficerName and BT.IsOfficerName(n)) then confirmed=nil end
      end
      pending=not confirmed
    end
  end
  return {name=name,leader=leaders and leaders[1],second=leaders and leaders[2],leaders=leaders,confirmed=confirmed,
    pending=pending,color=color,outline=outline}
end

-- ---------------------------------------------------------------------------
--  Team leaders an officer sets (Spoils of War > Teams > Set Leader...).
--  Kept per guild and shared with it; only an officer's word is taken (by the
--  server's roster), and a leader counts only while the game shows them as
--  Iron Lord or higher. They lead with the Iron Lord's tools (Dad KP).
--  Guilds of WoW's description is only a suggestion until an officer confirms.
--  The newest choice wins; an empty leader clears it (back to GoW's text).
--    TL   team leader second at
--    TLQ  (someone just came online: an officer resends what they have)
-- ---------------------------------------------------------------------------
local function leaderStore()
  local g=BT.GuildName and BT.GuildName()
  if not BT.db or not g then return nil end
  BT.db.teamLeaders=type(BT.db.teamLeaders)=="table" and BT.db.teamLeaders or {}
  BT.db.teamLeaders[g]=type(BT.db.teamLeaders[g])=="table" and BT.db.teamLeaders[g] or {}
  return BT.db.teamLeaders[g]
end
local function cleanName(s,n)
  return type(s)=="string" and s~="" and s~="-" and #s<=n and not s:find("[%c|%^]") and s or nil
end
-- the officer's choice for a team: { team, l, s, at, by }, or nil (also when cleared)
function T.SetBy(team)
  local s=leaderStore()
  local e=s and type(team)=="string" and s[team:lower()]
  return type(e)=="table" and e.l and e or nil
end
local requests={}
local function applyLeader(team,leader,second,at,by,no)
  local s=leaderStore()
  if not s then return false end
  local key=team:lower()
  local old=s[key]
  if type(old)=="table" and (tonumber(old.at) or 0)>=at then return false end
  s[key]={team=team,l=leader,s=leader and second or nil,no=not leader and no or nil,at=at,by=by}
  requests[key]=nil
  if BT.RaidPoints and BT.RaidPoints.RefreshOpen then pcall(BT.RaidPoints.RefreshOpen) end
  -- my changes waiting for this: saved now (approved) or dropped (rejected)
  local G=BT.RaidLedger
  if G and G.Pending and G.Pending() then
    local p=G.Pending()
    if p.team and p.team:lower()==key then
      if leader and BT.me and T.LeadsAny(BT.me) and T.TeamsLedBy(BT.me)[key] then BT.After(1,function() G.FlushPending() end)
      elseif no and BT.me and (no:lower()==BT.me:lower() or (BT.Short and BT.Short(no):lower()==BT.Short(BT.me):lower())) then G.DropPending() end
    end
  end
  return true
end
-- did an officer turn this character down as that team's leader?
function T.Rejected(team,name)
  local s=leaderStore()
  local e=s and type(team)=="string" and s[team:lower()]
  if type(e)~="table" or e.l or type(e.no)~="string" or type(name)~="string" then return false end
  local short=BT.Short or function(x) return x end
  return short(e.no):lower()==short(name):lower()
end
function T.SetLeader(team,leader,second,no)
  if not BT.RealOfficerSelf() then BT.Print(BT.L.observer_no_rank) return false end
  team=cleanName(team,120)
  if not team then return false end
  leader=cleanName(leader,60)
  second=leader and cleanName(second,60) or nil
  if second==leader then second=nil end
  no=not leader and cleanName(no,60) or nil
  local at=BT.Now()
  applyLeader(team,leader,second,at,BT.me,no)
  BT.Comms.Broadcast("TL",team,leader or "-",second or "-",at,no or "-")
  return true
end
-- is this character a team's leader (or second) with authority: the settings'
-- leader, or an officer's choice while their rank allows it
local function sameName(a,b)
  local short=BT.Short or function(x) return x end
  return type(a)=="string" and type(b)=="string" and short(a):lower()==short(b):lower()
end
-- the teams this character leads with authority: { ["team name lower"] = true }, or nil
function T.TeamsLedBy(name)
  if type(name)~="string" then return nil end
  local out
  for _,t in ipairs(BT.Config and BT.Config.spoilsTeams or {}) do
    if type(t.name)=="string" and t.leader and sameName(t.leader,name) then out=out or {};out[t.name:lower()]=true end
  end
  if T.LeaderRank(name) then
    for key,e in pairs(leaderStore() or {}) do
      if type(e)=="table" and e.l and (sameName(e.l,name) or sameName(e.s,name)) then out=out or {};out[key]=true end
    end
  end
  return out
end
function T.LeadsAny(name) return T.TeamsLedBy(name)~=nil end

local heardLeaders={}
if BT.Comms and BT.Comms.On then
  BT.Comms.On("TL",function(sender,dist,gk,team,leader,second,at,no)
    if dist~="GUILD" or BT.IsMe(sender) or not BT.IsOfficerName(sender) then return end
    if BT.Security and BT.Security.Budget and not BT.Security.Budget("tl:"..sender,30,60) then return end
    team,at=cleanName(team,120),tonumber(at)
    if not team or not at or at>BT.Now()+300 then return end
    leader=cleanName(leader,60)
    heardLeaders[team:lower()]=true
    applyLeader(team,leader,leader and cleanName(second,60) or nil,at,sender,not leader and cleanName(no,60) or nil)
  end)
  local answering=false
  BT.Comms.On("TLQ",function(sender,dist)
    if dist~="GUILD" or BT.IsMe(sender) or answering or not BT.RealOfficerSelf() then return end
    if BT.Security and BT.Security.Budget and not BT.Security.Budget("tlq",4,60) then return end
    answering,heardLeaders=true,{}
    -- after a moment, only what no other officer resent meanwhile
    BT.After(2+math.random()*6,function()
      answering=false
      for key,e in pairs(leaderStore() or {}) do
        if type(e)=="table" and not heardLeaders[key] then
          BT.Comms.Broadcast("TL",e.team,e.l or "-",e.s or "-",e.at,e.no or "-")
        end
      end
    end)
  end)
end
if BT.On then
  BT.On("PLAYER_LOGIN",function()
    if BT.After then BT.After(40,function() if BT.InGuild and BT.InGuild() then BT.Comms.Broadcast("TLQ","1") end end) end
  end)
end

-- ---------------------------------------------------------------------------
--  Leaders waiting for an officer: Guilds of WoW's description names them (a
--  member of Iron Lord or a higher rank), and no officer has confirmed a leader
--  for that team nor rejected them. Their Dad KP changes wait on their own
--  client (RaidLedger: pending) until an officer approves or rejects them.
--    TLR  team leader second waiting   (asks the officers to decide)
-- ---------------------------------------------------------------------------
function T.PotentialTeams(name)
  if type(name)~="string" or (BT.IsOfficerName and BT.IsOfficerName(name)) or not T.LeaderRank(name) then return nil end
  local out
  local s=leaderStore() or {}
  for _,team in ipairs(T.KnownTeams()) do
    local key=team:lower()
    local e=s[key]
    local cfg=config(team)
    if not (cfg and cfg.leader) and not (type(e)=="table" and e.l) and not T.Rejected(team,name) then
      local ok,list=pcall(function() return BT.GoWBridge and BT.GoWBridge.Leaders and BT.GoWBridge.Leaders(team) end)
      for _,n in ipairs(ok and type(list)=="table" and list or {}) do
        if sameName(n,name) then out=out or {};out[key]=team end
      end
    end
  end
  return out
end
-- ask the officers (my own client, named by GoW): with how many changes wait
function T.RequestApproval(team,waiting)
  local mine=BT.me and T.PotentialTeams(BT.me)
  if not mine or type(team)~="string" or not mine[team:lower()] then return false end
  local ok,list=pcall(BT.GoWBridge.Leaders,team)
  list=ok and type(list)=="table" and list or {}
  BT.Comms.Broadcast("TLR",team,list[1] or BT.me,list[2] or "-",tonumber(waiting) or 0)
  return true
end
-- the requests an officer has heard (and, with Guilds of WoW here, what it names)
function T.Requests()
  local out={}
  for key,r in pairs(requests) do out[#out+1]=r end
  local s=leaderStore() or {}
  for _,team in ipairs(T.KnownTeams()) do
    local key=team:lower()
    local cfg=config(team)
    if not requests[key] and not (cfg and cfg.leader) and not (type(s[key])=="table" and s[key].l) then
      local info=T.Info(team)
      if info and info.pending and info.leader then
        out[#out+1]={team=team,leader=info.leader,second=info.second,waiting=0}
      end
    end
  end
  table.sort(out,function(a,b) return a.team<b.team end)
  return out
end
if BT.Comms and BT.Comms.On then
  BT.Comms.On("TLR",function(sender,dist,gk,team,leader,second,waiting)
    if dist~="GUILD" or BT.IsMe(sender) or not BT.RealOfficerSelf() then return end
    if BT.Security and BT.Security.Budget and not BT.Security.Budget("tlr:"..sender,6,300) then return end
    team,leader,second,waiting=cleanName(team,120),cleanName(leader,60),cleanName(second,60),tonumber(waiting) or 0
    -- (only from the leader or the second themselves, of the rank to lead)
    if not team or not leader or not (sameName(sender,leader) or sameName(sender,second)) or not T.LeaderRank(sender) then return end
    if T.Rejected(team,sender) then return end
    local e=(leaderStore() or {})[team:lower()]
    if type(e)=="table" and e.l then return end
    local key=team:lower()
    local old=requests[key]
    waiting=math.max(0,math.min(99,math.floor(waiting)))
    requests[key]={team=team,leader=leader,second=second,waiting=waiting}
    if not old or (old.waiting or 0)<waiting then
      local text=BT.Lf("team_approve_text",leader,team,waiting)
      if BT.Alerts and BT.Alerts.Push then BT.Alerts.Push({title=BT.L.team_approve_title,text=text,chat=text,kind="help"})
      else BT.Print(text) end
    end
  end)
end
if BT.On then
  BT.On("PLAYER_LOGIN",function()
    if not BT.After then return end
    BT.After(60,function()
      local G=BT.RaidLedger
      local p=G and G.Pending and G.Pending()
      -- approved while I was away: save what waited; still waiting: remind the officers
      if p and p.team and BT.me and T.LeadsAny(BT.me) and (T.TeamsLedBy(BT.me) or {})[p.team:lower()] then G.FlushPending()
      elseif BT.me then
        for _,team in pairs(T.PotentialTeams(BT.me) or {}) do T.RequestApproval(team,p and p.team==team and #p.deltas or 0) end
      end
    end)
  end)
end

-- the teams there are: the settings', Guilds of WoW's, and those with a leader set
function T.KnownTeams()
  local out,seen={},{}
  local function add(n)
    if type(n)=="string" and n~="" and not seen[n:lower()] then seen[n:lower()]=true;out[#out+1]=n end
  end
  for _,t in ipairs(BT.Config and BT.Config.spoilsTeams or {}) do add(t.name) end
  local ok,teams=pcall(function() return BT.GoWBridge and BT.GoWBridge.Teams() or {} end)
  for _,t in ipairs(ok and type(teams)=="table" and teams or {}) do add(t.name) end
  for _,e in pairs(leaderStore() or {}) do if type(e)=="table" then add(e.team) end end
  table.sort(out)
  return out
end
-- who may lead: my guild's members of Iron Lord or a higher rank
function T.LeaderCandidates()
  local out={}
  for name,m in pairs(BT.roster or {}) do
    if type(m)=="table" and T.LeaderRank(name) then out[#out+1]={name=name,rank=m.rank,index=m.rankIndex or 99} end
  end
  table.sort(out,function(a,b) if a.index~=b.index then return a.index<b.index end return a.name<b.name end)
  return out
end
-- Set Leader...: the team, then its leader, then the second (officers only)
function T.LeaderMenu()
  local L=BT.L
  if not BT.RealOfficerSelf() then BT.Print(L.observer_no_rank) return end
  local UI=BT.UI
  local function label(c) return BT.PlayerTag(c.name,{noLevel=true}).."  "..(UI.RankLabel and UI.RankLabel(c.rank,c.index) or "") end
  local function pickSecond(team,leader)
    local items={}
    for _,c in ipairs(T.LeaderCandidates()) do
      if c.name~=leader then
        items[#items+1]={text=label(c),onClick=function() T.SetLeader(team,leader,c.name);BT.Print(BT.Lf("team_leader_done",team)) end}
      end
    end
    table.insert(items,1,{text=L.team_no_second,onClick=function() T.SetLeader(team,leader,nil);BT.Print(BT.Lf("team_leader_done",team)) end})
    UI.Menu(BT.Lf("team_pick_second",team),items)
  end
  local function pickLeader(team)
    local items={}
    for _,c in ipairs(T.LeaderCandidates()) do
      items[#items+1]={text=label(c),onClick=function() pickSecond(team,c.name) end}
    end
    if T.SetBy(team) then
      items[#items+1]={text=L.team_leader_clear,onClick=function() T.SetLeader(team,nil);BT.Print(BT.Lf("team_leader_cleared",team)) end}
    end
    items[#items+1]={text=L.cancel}
    UI.Menu(BT.Lf("team_pick_leader",team),items)
  end
  local teams=T.KnownTeams()
  if #teams==0 then BT.Print(L.team_none_known) return end
  local items={}
  for _,r in ipairs(T.Requests()) do
    items[#items+1]={text=BT.Lf("team_approve_item",r.leader,r.team,r.waiting or 0),onClick=function()
      UI.Menu(BT.Lf("team_approve_item",r.leader,r.team,r.waiting or 0),{
        {text=L.team_approve,onClick=function()
          T.SetLeader(r.team,r.leader,r.second and T.LeaderRank(r.second) and r.second or nil)
          BT.Print(BT.Lf("team_leader_done",r.team))
        end},
        {text=L.team_reject,onClick=function()
          T.SetLeader(r.team,nil,nil,r.leader)
          BT.Print(BT.Lf("team_rejected",r.team,r.leader))
        end},
        {text=L.cancel}})
    end}
  end
  for _,team in ipairs(teams) do
    local info=T.Info(team)
    local who=info and info.leader and ("  ·  "..info.leader..(info.second and (" & "..info.second) or "")) or ""
    items[#items+1]={text=T.Hex(team)..team.."|r"..who,onClick=function() pickLeader(team) end}
  end
  items[#items+1]={text=L.cancel}
  UI.Menu(L.team_set_leader,items)
end
-- "Iron Lord:  Leader & Second", or nil
function T.LeaderText(info)
  if not info or not info.leader then return nil end
  local text=BT.L.team_leader.."  "..BT.PlayerTag(info.leader,{noLevel=true})
  if info.second then text=text.." & "..BT.PlayerTag(info.second,{noLevel=true}) end
  if info.pending then text=text.."  |cff978f9a"..BT.L.team_leader_pending.."|r" end
  return text
end

-- A crest frame: three layers, retinted with :SetTeam(name).
function T.Crest(parent,size)
  local f=CreateFrame("Frame",nil,parent)
  f:SetSize(size,size)
  local edge=f:CreateTexture(nil,"BACKGROUND");edge:SetAllPoints();edge:SetTexture(MEDIA.."team_outline")
  local base=f:CreateTexture(nil,"ARTWORK");base:SetAllPoints();base:SetTexture(MEDIA.."team_base")
  local rim=f:CreateTexture(nil,"ARTWORK",nil,1);rim:SetAllPoints();rim:SetTexture(MEDIA.."team_rim")
  function f:SetTeam(name,leader)
    local info=T.Info(name,leader)
    self:SetShown(info~=nil)
    if not info then return end
    rim:SetVertexColor(info.color[1],info.color[2],info.color[3])
    edge:SetShown(info.outline~=nil)
    if info.outline then edge:SetVertexColor(info.outline[1],info.outline[2],info.outline[3]) end
  end
  return f
end
-- Inline crest for text: only the rim colour shows here, so the text gets the colour.
function T.Hex(name)
  local info=T.Info(name)
  if not info then return "|cffb89a62" end
  local c=info.outline or info.color
  return string.format("|cff%02x%02x%02x",c[1]*255,c[2]*255,c[3]*255)
end

-- Raid roles: the roles a member picked in the Roster (first = main, second = off),
-- the classic four: Tank, Healer, DPS, Hybrid. (Older codes - melee, ranged,
-- two-role pairs - read as DPS or Hybrid.)
function T.Roles(name,class,codes)
  codes=codes or (BT.db and BT.db.roles and BT.db.roles[name]) or ""
  local list={}
  for code in codes:gmatch("[THDY]") do list[#list+1]=code end
  return list[1],list[2]
end
local ROLE_KEY={T="tank",H="healer",D="dps",Y="hybrid",M="dps",R="dps",DT="hybrid",DH="hybrid",TH="hybrid"}
function T.RoleLabel(code) return code and L[ROLE_KEY[code] or "dps"] or "—" end
function T.RoleInline(code,size)
  if not code then return "—" end
  return "|T"..BT.RoleTexture(code)..":"..(size or 14)..":"..(size or 14).."|t "..T.RoleLabel(code)
end

-- ---------------------------------------------------------------------------
--  Team change requests
-- ---------------------------------------------------------------------------
local function store()
  BT.db.teamRequests=BT.db.teamRequests or {}
  return BT.db.teamRequests
end
local function now() return (GetServerTime and GetServerTime()) or time() end
function T.Pending()
  local r=BT.me and store()[BT.me]
  if r and now()-r.at>=WEEK then store()[BT.me]=nil;return nil end
  return r
end
-- When I joined my current team (as this client saw it; 0 = before it kept
-- track, which never blocks). The guide: after a move, stay at least 4 raid
-- weeks, unless leadership approves an exception (ask an officer).
local STAY=4*WEEK
function T.TeamSince(team)
  if type(team)~="string" or team=="" or not BT.db or not BT.me then return nil end
  BT.db.myTeams=type(BT.db.myTeams)=="table" and BT.db.myTeams or {}
  local e=BT.db.myTeams[BT.me]
  if type(e)~="table" or type(e.team)~="string" then
    BT.db.myTeams[BT.me]={team=team,since=0}
  elseif e.team:lower()~=team:lower() then
    BT.db.myTeams[BT.me]={team=team,since=now()}
  end
  return BT.db.myTeams[BT.me].since
end
-- true, or false and the reason (a Locale key) the button says.
function T.CanRequest(team,target,example)
  if not team or team=="" then return false,"team_change_noTeam" end
  local since=T.TeamSince(team)
  if not example and since and since>0 and now()-since<STAY then return false,"team_change_recent" end
  if target and target:lower()==team:lower() then return false,"team_change_same" end
  if IsInInstance then
    local inside,kind=IsInInstance()
    if inside and kind=="raid" then return false,"team_change_inRaid" end
  end
  if not example and T.Pending() then return false,"team_change_pending" end
  return true
end
function T.Request(team,target,example)
  local ok,why=T.CanRequest(team,target,example)
  if not ok then BT.Print(L[why]);return false end
  if example then BT.Print(L.team_change_example);return true end
  store()[BT.me]={at=now(),team=team,target=target or "",acked=false}
  BT.Comms.Broadcast("SWT",team,target or "")
  BT.Print(L.team_change_sent)
  return true
end
-- Resend once per login until an officer's client has confirmed it.
BT.On("PLAYER_ENTERING_WORLD",function(_,login)
  if not login or not BT.db then return end
  BT.After(30,function()
    local r=T.Pending()
    if r and not r.acked and BT.InGuild() then BT.Comms.Broadcast("SWT",r.team,r.target or "") end
  end)
end)

local inbox={}
function T.Inbox() return inbox end
BT.Comms.On("SWT",function(sender,dist,gk,team,target)
  if dist~="GUILD" or BT.IsMe(sender) or not BT.roster[BT.Short(sender)] then return end
  if not BT.RealOfficerSelf() then return end
  if not BT.Security.Budget("swt:"..sender,2,600) then return end
  team=BT.Security.CleanName(team or "",40);target=BT.Security.CleanName(target or "",40)
  if team=="" then return end
  local key=BT.Short(sender)
  local seen=inbox[key]
  inbox[key]={name=key,team=team,target=target,at=now()}
  BT.Comms.Whisper(sender,"SWA",BT.me or "")
  if seen and seen.team==team and seen.target==target then return end
  local who=BT.PlayerTag(key,{noLevel=true})
  local text=BT.Lf(target~="" and "team_change_notice_to" or "team_change_notice",who,team,target)
  BT.Alerts.Push({title=L.team_change_title,text=text,kind="help",sound="help"})
  BT.Print(text)
end)
BT.Comms.On("SWA",function(sender,dist)
  if dist~="WHISPER" or not BT.IsOfficerName(BT.Short(sender)) then return end
  local r=T.Pending()
  if not r or r.acked then return end
  r.acked=true
  BT.Print(BT.Lf("team_change_received",BT.PlayerTag(BT.Short(sender),{noLevel=true})))
end)

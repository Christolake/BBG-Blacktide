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
-- am I an Iron Lord? the guild rank of that name, or a team's leader in Config.spoilsTeams
function T.IsIronLord()
  local rank
  if GetGuildInfo then local _,name=GetGuildInfo("player");rank=name end   -- ("a and f()" keeps only f's first result)
  if type(rank)=="string" and not (issecretvalue and issecretvalue(rank)) and rank:lower()=="iron lord" then return true end
  local same=BT.GoWShare and BT.GoWShare.SameCharacter
  for _,t in ipairs(BT.Config and BT.Config.spoilsTeams or {}) do
    if t.leader and BT.me and ((same and same(t.leader,BT.me)) or t.leader==BT.me) then return true end
  end
  return false
end
-- a rank above the Iron Lord's in the guild's own order (Stone Guard, say): whatever
-- an Iron Lord may do in Spoils of War, the ranks above may too
local function aboveIronLord()
  if not GetGuildInfo or not GuildControlGetNumRanks or not GuildControlGetRankName then return false end
  local _,_,mine=GetGuildInfo("player")
  if (issecretvalue and issecretvalue(mine)) or type(mine)~="number" or mine<0 or mine%1~=0 then return false end
  local n=GuildControlGetNumRanks() or 0
  if type(n)~="number" or n>20 then return false end
  for i=1,n do
    local name=GuildControlGetRankName(i)
    if type(name)=="string" and not (issecretvalue and issecretvalue(name)) and name:lower()=="iron lord" then return mine<=i-1 end
  end
  return false
end
-- Spoils of War's Administration, the planner and a raid session: officers, Iron
-- Lords and every rank above the Iron Lord's. Read from the game's own rank each
-- time, never from a message. The points a session drafts still need the GM's
-- signature before they count.
function T.CanAdminister()
  if not BT.InGuild or BT.InGuild()~=true then return false end       -- (a rank only counts in the guild)
  return BT.RealOfficerSelf()==true or T.IsIronLord() or aboveIronLord()
end
function BT.RaidOperatorSelf() return T.CanAdminister() end

-- { name, leader, color = {r,g,b}, outline = {r,g,b} or nil }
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
  if not color then color={BT.UI and BT.UI.ArtAccent and BT.UI.ArtAccent() or .7,.2,.2} end
  return {name=name,leader=cfg.leader or leader,color=color,outline=outline}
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

-- Raid roles: the roles a member picked in the Roster (first = main, second = off).
-- DPS is told apart as melee (sword) or ranged (bow) by class where it is clear.
local RANGED={HUNTER=true,MAGE=true,WARLOCK=true,PRIEST=true}
local MELEE={ROGUE=true,WARRIOR=true}
function T.Roles(name,class,codes)
  codes=codes or (BT.db and BT.db.roles and BT.db.roles[name]) or ""
  local list={}
  for code in codes:gmatch("[THDY]") do
    if code=="D" and RANGED[class] then code="R" elseif code=="D" and MELEE[class] then code="M" end
    list[#list+1]=code
  end
  return list[1],list[2]
end
local ROLE_KEY={T="tank",H="healer",D="dps",Y="hybrid",M="role_melee",R="role_ranged",
  DT="role_dps_tank",DH="role_dps_heal",TH="role_tank_heal"}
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
-- true, or false and the reason (a Locale key) the button says.
function T.CanRequest(team,target,example)
  if not team or team=="" then return false,"team_change_noTeam" end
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

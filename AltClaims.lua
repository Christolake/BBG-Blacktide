local ADDON,BT=...
local A,B,L={},BT.Bounty,BT.L
BT.AltClaims=A

-- Local evidence survives switching characters. Only the player can choose
-- to disclose the alt to a specific officer, never to the guild channel.
local function reports()
  BT.db.altReports=BT.db.altReports or {}
  return BT.db.altReports
end
local function valid(r)
  local b=r and B.Get(r.id)
  if not b or b.from or not B.IsActive(b) or b.r1~=r.rev or b.target~=r.target
    or not b.boardGuild or b.boardGuild~=r.guild or r.at<(b.r1 or 0)-300 or r.at<(b.posted or 0)
    or r.at<=(b.reopenedAt or 0) or r.at>BT.Now()+60 then return end
  return b
end
local function here(r)
  return BT.InGuild() and BT.roster[BT.me] and valid(r) and r.guild==BT.Identity()
end
function A.Record(b,zone)
  if BT.GuildLoading() or not b.boardGuild or not BT.me then return end
  if BT.InGuild() and b.boardGuild==BT.Identity() then return end
  local world=BT.Identity("")
  if b.boardGuild:sub(1,#world)~=world then return end
  local r={id=b.id,rev=b.r1,at=BT.Now(),target=b.target,guild=b.boardGuild,
    alt=BT.me,zone=BT.Clip(zone or "",50)}
  if not valid(r) or valid(reports()[b.id]) then return end
  BT.Security.Cap(reports(),49,"at")
  reports()[b.id]=r
  BT.Print(BT.Lf("alt_saved",b.target))
end
local function independent(a,b)
  return a~=b and not (BT.Rivals and BT.Rivals.SamePlayer and BT.Rivals.SamePlayer(a,b))
end
local function eligible(r,name)
  return here(r) and BT.roster[name] and BT.IsOfficerName(name) and BT.roster[name].online
    and not (BT.Comms.IsGone and BT.Comms.IsGone(BT.WhisperTarget(name)))
    and independent(name,BT.me) and independent(name,r.alt)
end
function A.CanSend(target,id,rev,at)
  local r=reports()[id]
  return r and r.rev==rev and r.at==at and r.officer and eligible(r,r.officer)
    and BT.WhisperTarget(r.officer)==target
end
local function submit(r,name)
  if reports()[r.id]~=r or not eligible(r,name) then return end
  if r.sent and BT.Now()-r.sent<60 then BT.Print(L.alt_wait); return end
  r.officer,r.sent=name,BT.Now()
  BT.Comms.Whisper(BT.WhisperTarget(name),"BAC",r.id,r.rev,r.at,r.target,r.alt,r.zone)
  BT.Print(BT.Lf("alt_sent",name))
end

-- An incoming report is a request, not a BK/B3 or a verified killing blow.
-- The authenticated guild character receives credit after manual review.
local inbox={}
local function reviewable(r)
  return here(r) and BT.RealOfficerSelf() and BT.roster[r.by]
    and not BT.IsMe(r.by) and not BT.IsMe(r.alt) and independent(BT.me,r.by) and independent(BT.me,r.alt)
end
BT.Comms.On("BAC",function(sender,dist,_,id,rev,at,target,alt,zone,extra)
  if dist~="WHISPER" or extra or not BT.RealOfficerSelf() or not BT.roster[sender]
    or not BT.Security.Budget("alt_claim:"..sender,5,600) then return end
  rev,at=tonumber(rev),tonumber(at)
  if not rev or not at or at%1~=0 or type(alt)~="string" or #alt>40
    or not alt:match("^[%a\128-\255][%a\128-\255' %-]*$") or type(zone)~="string"
    or #zone>50 or zone:find("[|%c]") then return end
  local r={by=sender,id=id,rev=rev,at=at,target=target,alt=alt,zone=zone,guild=BT.Identity()}
  if not reviewable(r) then return end
  local key=sender..":"..id
  if inbox[key] and inbox[key].at>=at then return end
  BT.Security.Cap(inbox,49,"at")
  inbox[key]=r
  BT.Print(BT.Lf("alt_received",sender,target))
end)

local function describe(r)
  return r.target.." · "..r.alt.."\n"..r.zone.." · "..date("%d/%m %H:%M",r.at)
end
local function review(key,r)
  if not reviewable(r) then return end
  BT.UI.Menu(describe(r).."\n"..L.alt_check,{
    {text=BT.Lf("bounty_claim_confirm",r.by),onClick=function()
      if inbox[key]~=r or not reviewable(r) then return end
      local b=B.Get(r.id)
      if b.claim or not B.CanManage(b) then BT.Print(L.alt_conflict); return end
      if B.Claim(b,r.by,r.zone,true) then inbox[key]=nil end
    end},
    {text=L.bounty_claim_reject,onClick=function() if inbox[key]==r then inbox[key]=nil end end},
    {text=L.cancel},
  })
end
local function choose(r)
  local items={}
  for name in pairs(BT.roster) do
    if eligible(r,name) then
      items[#items+1]={text=name,onClick=function() submit(r,name) end}
    end
  end
  if #items==0 then BT.Print(L.alt_offline) end
  items[#items+1]={text=L.alt_discard,onClick=function()
    if reports()[r.id]==r then reports()[r.id]=nil end
  end}
  items[#items+1]={text=L.cancel}
  BT.UI.Menu(describe(r).."\n"..L.alt_choose,items)
end
function A.Open()
  if not BT.InGuild() then BT.Print(L.alt_empty); return end
  local items={}
  for key,r in pairs(inbox) do
    if reviewable(r) then
      items[#items+1]={text=r.by.." → "..r.target,onClick=function() review(key,r) end}
    end
  end
  for id,r in pairs(reports()) do
    if not valid(r) then reports()[id]=nil
    elseif here(r) then
      items[#items+1]={text=r.alt.." → "..r.target,onClick=function() choose(r) end}
    end
  end
  if #items==0 then BT.Print(L.alt_empty); return end
  BT.UI.Menu(L.alt_title,items)
end
local reminded=false
local function index()
  if not BT.db or not BT.InGuild() or not BT.roster[BT.me] then return end
  for _,b in pairs(BT.db.bounties) do
    if not b.boardGuild and not b.from and BT.roster[b.by] then b.boardGuild=BT.Identity() end
  end
  if reminded then return end
  for _,r in pairs(reports()) do
    if here(r) then reminded=true; BT.Print(L.alt_ready); return end
  end
end
BT.On("PLAYER_LOGIN",function() BT.After(15,index) end)
BT.On("GUILD_ROSTER_UPDATE",index)

local ADDON,BT=...
local D={}
BT.LoreDrafts=D
local MAX=50
function D.CanCreate()
  if not BT.db or not BT.RealOfficerSelf() then return false end
  local cfg=BT.MyGuildCfg()
  local _,_,rank=GetGuildInfo("player")
  return cfg~=nil and cfg.key=="blacktide" and type(rank)=="number" and rank>=0 and rank<=BT.OfficerMaxRank()
end
local function owner()
  if not D.CanCreate() then return nil end
  return BT.Identity() and BT.Officers.Full(BT.me)
end
local function records()
  local who=owner()
  if not who then return nil end
  BT.db.loreDrafts=type(BT.db.loreDrafts)=="table" and BT.db.loreDrafts or {}
  local id=BT.Identity()..":"..who
  if type(BT.db.loreDrafts[id])~="table" then BT.db.loreDrafts[id]={} end
  return BT.db.loreDrafts[id],who
end
local function valid(s,max)
  return type(s)=="string" and #s>0 and #s<=max and not s:find("[%c|]")
end
function D.Save(title,story)
  local list,who=records()
  if not list or not valid(title,180) or not valid(story,6000) or #list>=MAX then return false end
  list[#list+1]={title=title,story=story,author=who,created=BT.Now(),state="draft"}
  return true,#list
end
function D.List()
  local list=records()
  local out={}
  for i,r in ipairs(list or {}) do out[i]={title=r.title,story=r.story,author=r.author,created=r.created,state=r.state} end
  return out
end
function D.Update(i,title,story)
  local list=records()
  local r=list and list[i]
  if not r or r.state~="draft" or not valid(title,180) or not valid(story,6000) then return false end
  r.title,r.story=title,story
  return true
end
function D.Submit(i)
  local list=records()
  local r=list and list[i]
  if not r or r.state~="draft" then return false end
  r.state="pending"
  -- Export only. Unsigned, untrusted, not a publication. Manual delivery.
  return "DEEDS-DRAFT1|"..r.author.."|"..r.created.."|"..r.title.."|"..r.story
end
function D.Export(i)
  local list=records()
  local r=list and list[i]
  if not r or r.state~="pending" then return nil end
  return "DEEDS-DRAFT1|"..r.author.."|"..r.created.."|"..r.title.."|"..r.story
end

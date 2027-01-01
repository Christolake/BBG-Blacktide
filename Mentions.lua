local ADDON,BT=...
local M={}
BT.Mentions=M

-- Only index names available on this client. Never query every RP provider
-- from a chat filter. First names and surnames share one ambiguity check.
local index,expires,guild,own,ranks,firstWords
local function lower(s) return (strlower or string.lower)(s) end
local function names()
  local now,g=GetTime(),BT.GuildName()
  if index and now<expires and g==guild then return index end
  local timer=BT.PerfStart and BT.PerfStart()
  local exact,short={},{}
  own,firstWords={},{}
  ranks={}
  local function add(map,key,m)
    key=lower(key)
    if map[key]==nil then map[key]=m
    elseif map[key] and map[key]~=m then map[key]=false end
  end
  local function member(name,class,rank,rankIndex,source)
    if type(name)~="string" or name=="" or name:find("[|%c:%[%]]") then return end
    local m={name=name,class=class,badge=rank,rankIndex=rankIndex,guild=source}
    local function alias(s)
      if not s or s=="" then return end
      add(exact,s,m)
      local first=s:match("^(%S+) ")
      if first then firstWords[lower(first)]=true;add(short,first,m) end
      -- Only our own name can trigger a personal notice without @.
      if BT.IsMe(name) then
        own[lower(s)]=true
        own[lower(first or s)]=true
      end
      local surname=s:match(" (%S+)$")
      if surname then add(short,surname,m) end
    end
    alias(name)
    alias(BT.CachedRPName(name))
    if type(rank)=="string" and rank~="" and not rank:find("[|%c]") then
      local r={rank=rank,rankIndex=rankIndex,guild=source}
      local key=lower(rank)
      if exact[key]==nil then exact[key]=r;ranks[#ranks+1]=r end
      local compact=key:gsub("%s+","")
      if exact[compact]==nil then exact[compact]=r end
    end
  end
  if BT.me then
    BT.DisplayProfile(BT.me)
    if not BT.roster[BT.me] then member(BT.me,select(2,UnitClass("player"))) end
  end
  for name,m in pairs(BT.roster) do member(name,m.class,m.rank,m.rankIndex,g) end
  for other in pairs(BT.db.crewRoster or {}) do
    local members=BT.Fleet.MentionMembers(other)
    if members then for name,m in pairs(members) do member(name,m.class,m.rank,m.rankIndex,other) end end
  end
  -- the longest rank names first ("Stone Guard" before a "Stone")
  table.sort(ranks,function(a,b) return #a.rank>#b.rank end)
  index,expires,guild=setmetatable(exact,{__index=short}),now+5,g
  if timer then BT.PerfEnd("Chat.Names",timer) end
  return index
end
-- a rank named without the @: only written as the game writes it ("Warsworn",
-- "Stone Guard"), so a lower-case word like "initiate" stays plain text
local function bareRank(text,i)
  for _,r in ipairs(ranks) do
    local stop=i+#r.rank-1
    if text:sub(i,stop)==r.rank and BT.UI.RankKit(r.rank,r.rankIndex,r.guild) and not text:sub(stop+1,stop+1):match("[%w_\128-\255'%-]") then return r,stop end
  end
end
function M.Invalidate() index=nil end
BT.On("GUILD_ROSTER_UPDATE",M.Invalidate)
BT.On("PLAYER_GUILD_UPDATE",M.Invalidate)

local function link(m,written)
  local label=written
  if not label then
    local rp=BT.DisplayProfile(m.name)
    label="@"..(rp and not rp:find("[|%c%[%]]") and rp or m.name)
  end
  local icon=m.badge and BT.UI.RankInline(m.badge,m.rankIndex,m.guild) or ""
  return (icon~="" and icon.." " or "")..BT.ClassHex(m.class).."|Hplayer:"..m.name.."|h"..label.."|h|r"
end

local endings={H="|h",T="|t",A="|a",K="|k"}
local function format(text,plain,scan)
  local lookup=names()
  local out,pos,start,count,personal={},1,1,0,false
  local pattern=scan and "[@|%w_\128-\255]" or "[@|]"
  while count<6 do
    local i=text:find(pattern,pos)
    if not i then break end
    if text:sub(i,i+1)=="¡" or text:sub(i,i+1)=="¿" then i=i+2 end
    local token=text:sub(i,i)
    local bare=token~="@" and token~="|"
    pos=i+1
    if token=="|" then
      -- Skip the entire link, including its visible label, and inline art.
      local code=text:sub(pos,pos)
      local ending=endings[code]
      if ending then
        local j=text:find(ending,pos+1,true)
        if j and code=="H" then j=text:find(ending,j+2,true) end
        if not j then break end
        pos=j+2
      elseif code=="|" or code=="r" then pos=pos+1
      elseif code=="c" and text:sub(pos+1,pos+8):match("^%x%x%x%x%x%x%x%x$") then pos=pos+9 end
    else
      local boundary=i==1 or text:sub(i-1,i-1):match("[%s%(%[%{,;:!%?]")
      or text:sub(i-2,i-1)=="¡" or text:sub(i-2,i-1)=="¿"
      local m,last
      local begin=bare and i or pos
      local at=begin
      local rank,rankEnd
      if bare and plain then
        local edge=boundary or text:sub(i-2,i-1)=="|r" or text:sub(math.max(1,i-10),i-1):match("^|c%x%x%x%x%x%x%x%x$")
        if edge then rank,rankEnd=bareRank(text,i) end
      end
      for _=1,5 do
        local word=text:sub(at,at+80):match("^([%w_\128-\255']+)")
        if not word then break end
        local stop=at+#word-1
        if bare and at==begin then
          pos=stop+1
          if text:sub(i-2,i-1)=="|r" or text:sub(math.max(1,i-10),i-1):match("^|c%x%x%x%x%x%x%x%x$") then boundary=true end
        end
        if not boundary then break end
        local key=lower(text:sub(begin,stop))
        local candidate=lookup[key]
        local after=text:sub(stop+1,stop+1)
        if candidate and after~="-" then
          if not bare then m,last=candidate,stop
          elseif candidate.name and (at>begin or (plain and own[key] and BT.IsMe(candidate.name)))
            and not after:match("[@/]")
            and not text:sub(stop+1,stop+2):match("^%.%w") then
            m,last=candidate,stop
          elseif candidate.name then m=nil end
        elseif bare and at>begin and candidate==false then
          m=nil
        end
        if bare and at==begin and not firstWords[key] then break end
        if text:sub(stop+1,stop+1)~=" " then break end
        at=stop+2
      end
      if not m and rank then m,last=rank,rankEnd end
      if m then
        out[#out+1]=text:sub(start,i-1)
        if bare and m.rank then
          -- (no @: the icon and the rank's colour, but nobody is called)
          out[#out+1]=BT.UI.RankInline(m.rank,m.rankIndex,m.guild).." "..BT.UI.RankLabel(m.rank,m.rankIndex,m.guild)
        elseif bare then
          out[#out+1]=link(m,text:sub(i,last))
          personal=personal or (plain and BT.IsMe(m.name))
        elseif m.rank then
          local me=BT.roster[BT.me]
          local icon=BT.UI.RankInline(m.rank,m.rankIndex,m.guild)
          out[#out+1]=(icon~="" and icon.." " or "").."@"..BT.UI.RankLabel(m.rank,m.rankIndex,m.guild)
          if me and me.rank and lower(me.rank)==lower(m.rank) then personal=true end
        else
          out[#out+1]=link(m)
          personal=personal or BT.IsMe(m.name)
        end
        start=last+1
        pos=start
        count=count+1
      end
    end
  end
  if count==0 then return text,false end
  out[#out+1]=text:sub(start)
  local marker=personal and "|cffffff00[@]|r " or ""
  return marker..table.concat(out),personal
end

-- Rendering history, refreshing items and filtering multiple chat windows
-- are silent. Only the original live event can play the notification.
local notice
local function showNotice(author)
  if not CreateFrame or not UIParent or not BT.Lf then return end
  if not notice then
    notice=CreateFrame("Frame",nil,UIParent)
    notice:SetFrameStrata("HIGH")
    notice:SetSize(380,38)
    notice:SetPoint("TOP",UIParent,"TOP",0,-130)
    notice:EnableMouse(false)
    local bg=notice:CreateTexture(nil,"BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(.07,.04,.03,.93)
    local edge=notice:CreateTexture(nil,"ARTWORK")
    edge:SetPoint("BOTTOMLEFT")
    edge:SetPoint("BOTTOMRIGHT")
    edge:SetHeight(2)
    edge:SetColorTexture(1,.82,0,.9)
    local label=notice:CreateFontString(nil,"OVERLAY",BT.Font("GameFontNormalLarge"))
    label:SetPoint("LEFT",10,0)
    label:SetPoint("RIGHT",-10,0)
    label:SetWordWrap(false)
    notice.message=label
    notice:SetScript("OnUpdate",function(self,dt)
      self.remaining=self.remaining-dt
      if self.remaining<=0 then self:Hide()
      elseif self.remaining<1 then self:SetAlpha(self.remaining) end
    end)
  end
  notice.message:SetText(BT.Lf("mention_notice",author:gsub("[|%c]",""):sub(1,80)))
  notice.remaining=5
  notice:SetAlpha(1)
  notice:Show()
end

local last=-math.huge
function M.Render(text,author,live)
  if not BT.db or (issecretvalue and (issecretvalue(text) or issecretvalue(author)))
    or type(text)~="string" then return text,false end
  local plain=BT.db.mentionPlain~=false and BT.me and not (author and BT.IsMe(BT.Short and BT.Short(author) or author))
  -- Full names are visual links even in my own messages. Plain-name
  -- notifications still follow the personal preference and author check.
  local scan=plain or (BT.db.mentionHighlight~=false and text:find(" ",1,true))
  if not scan and not text:find("@",1,true) then return text,false end
  local ok,result,personal=pcall(format,text,plain,scan)
  if not ok then return text,false end
  if live and personal and BT.db.mentionNotice~=false and type(author)=="string" then
    pcall(showNotice,author)
  end
  if live and personal and BT.db.mentionSound~=false and PlaySound then
    local now=GetTime()
    if now-last>=3 then
      last=now
      pcall(PlaySound,SOUNDKIT and SOUNDKIT.TELL_MESSAGE or 3081,BT.AlertChannel and BT.AlertChannel() or "Master")
    end
  end
  if BT.db.mentionHighlight==false then return text,false,personal end
  return result,personal,personal
end

-- Exercise the local notification path without sending guild or addon traffic.
function M.Preview(rank)
  local me=BT.roster[BT.me]
  local target=BT.me
  if rank then target=me and me.rank end
  if not target or target=="" then return BT.Print(BT.L.wm_rank_pending) end
  index=nil
  local text=BT.L.wm_mention_test.." @"..target
  local rendered=M.Render(text,BT.me,true)
  BT.Print(rendered)
  BT.Network.AddFleetLine(BT.GuildName(),BT.me,me and me.class,text,false,nil,nil,nil,nil,true)
end

BT.On("PLAYER_LOGIN",function()
  local register=(ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
  if not register then return end
  register("CHAT_MSG_GUILD",function(_,_,text,...)
    if issecretvalue and issecretvalue(text) then return false end
    local result=M.Render(text,(...))
    if result~=text then return false,result,... end
    return false
  end)
end)

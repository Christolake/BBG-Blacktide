local ADDON, BT = ...

-- ============================================================================
--  Comms: all addon-to-addon traffic goes through here.
--
--  Wire format:  KIND ^ GUILDKEY ^ field ^ field ...
--
--  Channels(): the list of places a guild broadcast is sent to (the guild channel).
--  Traffic between guilds (the BBG Armada) uses the shared hidden community channel
--  and the public lobby: Comms.Community / Comms.Lobby, further down.
-- ============================================================================
local Comms = {}
BT.Comms = Comms

local PREFIX = BT.Config.addonPrefix
local SEP = "^"
local handlers = {}
local RETIRED_RECRUIT={JR=true,JA=true,JQ=true,JD=true,JS=true}
local queue = {}
local ticker

function Comms.On(kind, fn)
  assert(type(kind) == "string" and type(fn) == "function", "invalid message handler")
  assert(not handlers[kind], "duplicate Blacktide message handler: " .. kind)
  handlers[kind] = fn
end

function Comms.Init()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
  elseif RegisterAddonMessagePrefix then
    RegisterAddonMessagePrefix(PREFIX)
  end
end

function Comms.Channels()
  return { { dist = "GUILD" } }
end

local function rawSend(dist, target, msg)
  local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
  if not send then return false end
  local ok, result = pcall(send, PREFIX, msg, dist, target)
  if not ok or result==false then return false end
  local enum=Enum and Enum.SendAddonMessageResult
  if type(result)=="number" and enum and enum.Success~=nil then
    local throttled=(enum.AddonMessageThrottle~=nil and result==enum.AddonMessageThrottle)
      or (enum.ChannelThrottle~=nil and result==enum.ChannelThrottle)
    return result==enum.Success, true, throttled
  end
  -- Older clients return nil: submitted, not a delivery confirmation.
  return true, result==true
end
local bstPriority={BTQ=true,BTQ2=true,BTA=true,BTA2=true,BTR=true,BTR2=true,BTD=true,BTD2=true,BTK=true}
Comms.BSTTransportStats={submitted=0,confirmed=0,errors=0,retries=0,dropped=0}
local bstBackoff=0
local companyLines={GP=true,GP2=true,GP3=true,GH3=true,GR3=true}
local function suspended(kind)
  return companyLines[kind] and BT.CompanyChatPaused and BT.CompanyChatPaused()
end
local function outboundPaused(kind)
  return suspended(kind) or (companyLines[kind] and type(BT.Links)=="table"
    and BT.Links.RelayAllowed and not BT.Links.RelayAllowed())
end
local chatPriority={GP=true,GP2=true,GP3=true,GH3=true,GR3=true,CG2=true,CR2=true,FC2=true,FH2=true,FQ2=true,FS2=true}
-- Guild banners (level, first epic, mount, member count, profession, exalted)
-- and officer announcements (A guild, AP Company, AC allies): rare, small, rate
-- limited, and meant to show for everyone at the same moment. They go ahead of
-- bulk syncs (bank ledger, crew roster, alt links), behind chat and trust.
local alertPriority={RV1=true,L=true,LR=true,E=true,M=true,S=true,PM=true,XF=true,A=true,AP=true,AC=true}
-- Interactive table traffic shares the announcement queue. Background
-- presence (GPH) stays with bulk syncs. Chat and trust still go first.
local pitPriority={GPO=true,GPQ=true,GPC=true,GPI=true,GPA=true,GPV=true,GPJ=true,GPL=true,GPM=true,GPS=true}
-- queue priority: 0 chat, 1 trust, 2 banners and announcements, 3 everything else
local function priorityOf(kind)
  return chatPriority[kind] and 0 or bstPriority[kind] and 1 or (alertPriority[kind] or pitPriority[kind]) and 2 or 3
end
Comms.PriorityOf=priorityOf
local wireStats={submitted=0,confirmed=0,errors=0,retries=0,dropped=0,compressed=0,saved=0,decoded=0}
Comms.DroppedKinds={}
Comms.TransportStats=wireStats
local codecPeers={}
local urgentRun=0
local function codecPeer(target)
  local peer=codecPeers[BT.Officers and BT.Officers.Full and BT.Officers.Full(target) or target]
  return peer and peer.guild==BT.GuildName() and GetTime()-peer.at<240
end
function Comms.TransportStatus()
  BT.Print(string.format("Network | queued %d | submitted %d | API accepted %d | errors %d | retries %d | dropped %d",
    #queue,wireStats.submitted,wireStats.confirmed,wireStats.errors,wireStats.retries,wireStats.dropped))
  BT.Print(string.format("Network | compact whispers %d | bytes saved %d | decoded %d",wireStats.compressed,wireStats.saved,wireStats.decoded))
end

-- Whispers to someone who went offline: the game answers each one with "No
-- player named X is currently playing" (an officers' sync can have hundreds
-- waiting). The first such answer drops what is still queued for them, nothing
-- more goes to them for a minute, and the answers to OUR whispers are hidden.
local whisperedAt, goneAt = {}, {}
local GONE_FOR, OURS_FOR = 60, 30
local function lname(n) return type(n) == "string" and n:lower() or "" end
local function isGone(target) local t = goneAt[lname(target)]; return t ~= nil and GetTime() - t < GONE_FOR end
Comms.IsGone = isGone

-- BST queues cannot outlive policy, guild membership, or officer privileges.
local officerWire={FC2=true,FH2=true,LS=true,LD=true,LS2=true,LD2=true,LKR=true,XR=true,XM=true,FIA=true,AP=true,XB=true,LH=true}
local function bstEnabled() return type(BT.Trust)=="table" and BT.Trust.Enabled() end
local legacyRecovery={CK=true,KQ=true,CQ=true,FK=true,FKQ=true,FKS=true}
local legacyOfficerWhisper={FK=true,LS=true,LD=true,LS2=true,LD2=true,LKR=true,XR=true,XM=true}
local function officerPeer(target)
  if type(target)~="string" or type(BT.Officers)~="table" then return nil end
  local who=(type(BT.rosterFull)=="table" and BT.rosterFull[target:lower()]) or BT.Officers.Full(target)
  return who and BT.Officers.CompanyOfficerGuild(who)
end
local function guardFor(dist,target,msg)
  local kind=msg:match("^([^%^]+)")
  if kind=="RP14" then
    if dist=="WHISPER" and target and BT.Alerts then return BT.Alerts.RavagerGuard(target) end
    return function() return false end
  end
  if kind=="CIQ1" or kind=="CIA1" then
    if dist=="WHISPER" and target and BT.Crew and BT.Crew.InviteGuard then return BT.Crew.InviteGuard(target,kind,msg) end
    return function() return false end
  end
  if kind=="NPQ1" or kind=="NPD1" or kind=="NGQ1" or kind=="NGD1" then
    if dist~="WHISPER" or not BT.NativeRP then return function() return false end end
    return BT.NativeRP.Guard(target,kind)
  end
  if kind=="GIQ1" or kind=="GID1" then
    if dist~="WHISPER" or not BT.GuildLog then return function() return false end end
    return BT.GuildLog.Guard(target)
  end
  if kind=="RHQ1" or kind=="RHD1" then
    if dist~="WHISPER" or not BT.RaidProgress or not BT.RaidProgress.HistoryGuard then return function() return false end end
    return BT.RaidProgress.HistoryGuard(target,kind)
  end
  if kind and kind:match("^Y[QORD]3$") then
    if dist~="WHISPER" or not BT.Vault then return function() return false end end
    return BT.Vault.AltGuard(target,kind,msg)
  end
  if kind and kind:match("^X[QORD]2$") then
    if dist~="WHISPER" or not BT.Vault then return function() return false end end
    return BT.Vault.CrossGuard(target,kind,msg)
  end
  if kind=="VQ1" or kind=="VO1" or kind=="VR1" or kind=="VD1" then
    local tab=msg:match("^[^^]+%^[^^]+%^([1-8])%^")
    if not BT.Vault or (kind=="VQ1")~=(dist=="GUILD") then return function() return false end end
    return BT.Vault.Guard(dist,target,tab)
  end
  if kind=="BAC" then
    local guild,actor=BT.GuildName(),BT.me
    local id,rev,at=msg:match("^BAC%^[^^]*%^([^^]+)%^(%d+)%^(%d+)%^")
    return function()
      return dist=="WHISPER" and guild==BT.GuildName() and actor==BT.me
        and BT.AltClaims.CanSend(target,id,tonumber(rev),tonumber(at))
    end
  end
  if kind=="VCH" then
    local voice=BT.Voice
    local choice=voice and voice.choice
    return function() return voice and choice and voice.choice==choice and voice.CanSend(dist) end
  end
  if kind=="RLG" then
    local team=msg:match("^RLG%^[^^]*%^([^^]+)%^")
    local guild=BT.GuildName()
    return function()
      return dist=="WHISPER" and guild==BT.GuildName() and BT.RaidLog and BT.RaidLog.CanSend(team,target)
    end
  end
  if kind=="LDF" then
    local domain=BT.Trust.Domain()
    local version=BT.Trust.Status().version
    return function()
      return dist=="WHISPER" and domain~=nil and BT.Trust.Domain()==domain and BT.Trust.Status().version==version
        and BT.LoreInbox and BT.LoreInbox.CanSend(target)
    end
  end
  if kind=="RPA" or kind=="RPR" or kind=="RPD" or kind=="RPA2" or kind=="RPR2" or kind=="RPD2" then
    local domain,epoch,key=BT.Trust.RaidPointsContext()
    local guild=BT.GuildName()
    local version=BT.Trust.Status().version
    local channel=dist=="CHANNEL" and BT.Fleet and BT.Fleet.Id()==target
    local stamp=channel and BT.Fleet.TrustStamp()
    return function()
      local d,e,k=BT.Trust.RaidPointsContext()
      return domain~=nil and d==domain and e==epoch and k==key
        and BT.GuildName()==guild and BT.Trust.Status().version==version
        and (dist=="GUILD" or (channel and stamp and BT.Fleet.Id()==target and BT.Fleet.TrustStamp()==stamp))
    end
  end
  if dist == "GUILD" and kind == "RLP" then
    local identity = BT.Identity()
    return function()
      return BT.Identity() == identity and BT.ChatRelay and BT.ChatRelay.CanSet()
    end
  end
  -- GUILD delivery goes to the guild at send time, not enqueue time. Never
  -- deliver an old guild's queued channel credentials after a membership change.
  if dist=="GUILD" and legacyRecovery[kind] then
    local guild=BT.GuildName()
    local fleet=kind=="FK" or kind=="FKQ" or kind=="FKS"
    local officer=kind=="CK" or kind=="FK"
    return function()
      return guild~=nil and BT.GuildName()==guild and BT.InGuild()
        and (not fleet or (not bstEnabled() and BT.HasSisterGuild()))
        and (not officer or BT.RealOfficerSelf())
    end
  end
  if not bstEnabled() then
    -- The legacy Company also has private officer exchanges. Revalidate both
    -- ends at each queue stage; a long sync must not outlive authorization.
    if dist=="WHISPER" and legacyOfficerWhisper[kind] then
      local guild,peerGuild=BT.GuildName(),officerPeer(target)
      local authorized=BT.RealOfficerSelf()
      return function()
        return authorized and not bstEnabled() and guild~=nil and BT.GuildName()==guild
          and BT.InGuild() and BT.RealOfficerSelf() and peerGuild~=nil
          and BT.SameGuild(officerPeer(target),peerGuild)
          and (kind~="FK" or BT.IsSisterGuild(peerGuild))
      end
    end
    return nil
  end
  local domain=BT.Trust.Domain()
  if not domain then return nil end
  local guild=BT.GuildName()
  local state=BT.Trust.Status()
  local channel=dist=="CHANNEL" and BT.Fleet and BT.Fleet.Id()==target
  local credential=bstPriority[kind]
  local officer=officerWire[kind] and (dist=="WHISPER" or kind=="FC2" or kind=="AP" or kind=="XB" or kind=="LH")
  local needStamp=(channel and not credential) or kind=="FC2"
  local stamp=needStamp and BT.Fleet.TrustStamp()
  return function()
    if not bstEnabled() or not domain or BT.Trust.Domain()~=domain or BT.GuildName()~=guild then return false end
    if channel and BT.Fleet.Id()~=target then return false end
    if needStamp and (not stamp or BT.Fleet.TrustStamp()~=stamp) then return false end
    if officer then
      local current=BT.Trust.Status()
      if not state.active or not current.active or current.version~=state.version or not BT.RealOfficerSelf() then return false end
      if dist=="WHISPER" and not BT.Officers.CompanyOfficerGuild(BT.Officers.Full(target) or target) then return false end
    end
    return true
  end
end

-- The Company's channel is paced far below the guild: the game throttles a
-- chat channel much sooner (and says so in chat, "The number of messages that
-- can be sent is limited"). One channel message a CHANNEL_GAP; when the game
-- answers "throttled", everything waits THROTTLE_WAIT before trying again.
local CHANNEL_GAP, THROTTLE_WAIT = 1.2, 3
local channelNext,loginUntil=0,0
BT.On("PLAYER_LOGIN",function() loginUntil=GetTime()+20 end)
local function pump()
  local n=0
  -- Leave room for the other addons that announce themselves at login.
  local limit=GetTime()<loginUntil and 1 or 2
  while #queue>0 and n<limit do
    if GetTime()<bstBackoff then break end
    local index,best,normal
    local channelBusy=GetTime()<channelNext
    -- normal: the best non-urgent item (guild banners before bulk syncs), which
    -- gets every 9th slot while chat and trust traffic keep the queue busy
    for i,m in ipairs(queue) do
      if not (channelBusy and m.dist=="CHANNEL") then
        if m.priority>=2 and (not normal or m.priority<queue[normal].priority) then normal=i end
        if not index or m.priority<best then index,best=i,m.priority end
      end
    end
    if not index then break end                       -- (only channel messages, still waiting their turn)
    if urgentRun>=8 and normal then index=normal end
    local item=table.remove(queue,index)
    if item.priority<2 then urgentRun=urgentRun+1 else urgentRun=0 end
    local stats=Comms.BSTTransportStats
    local function bump(k)
      wireStats[k]=wireStats[k]+1
      if item.bst then stats[k]=stats[k]+1 end
      -- per kind, for diagnostics (the Company roster refresh report)
      if k=="dropped" and item.kind then Comms.DroppedKinds[item.kind]=(Comms.DroppedKinds[item.kind] or 0)+1 end
    end
    -- A roster is useless without its tail: its parts wait longer than other bulk.
    local life=item.chat and 115 or (item.kind=="XB" or item.kind=="XR") and 900 or 300
    if outboundPaused(item.kind) or GetTime()-item.at>life or (item.guard and not item.guard())
      or (item.dist=="WHISPER" and isGone(item.target)) then
      bump("dropped")
    else
      if item.dist=="WHISPER" then whisperedAt[lname(item.target)]=GetTime() end
      if item.dist=="CHANNEL" then channelNext=GetTime()+CHANNEL_GAP end
      local ok,known,throttled=rawSend(item.dist,item.target,item.msg)
      if ok then
        bump("submitted")
        if known then bump("confirmed") end
      elseif throttled then
        -- the game asked to slow down: wait, and send it again then (no retry spent)
        bstBackoff=GetTime()+THROTTLE_WAIT
        table.insert(queue,1,item)
        break
      else
        bump("errors")
        item.retries=(item.retries or 0)+1
        bstBackoff=GetTime()+math.min(8,2^item.retries)
        if item.retries<=4 then bump("retries");table.insert(queue,1,item)
        else bump("dropped") end
      end
      if item.priority<2 then n=2 end
    end
    n=n+1
  end
  if #queue==0 and ticker then ticker:Cancel();ticker=nil end
end

-- The game accepts at most 250 bytes here. Never cut blindly (that lost the last
-- fields and could split a UTF-8 character): shrink the longest text fields,
-- skipping the first `protected` parts (kind, guild key, and the guild name on
-- channels) and the numeric ones. Warn once per kind when something is cut.
local MAX_MSG = 250
local function fit(msg, protected)
  if #msg <= MAX_MSG then return msg end
  local kind = msg:match("^([^%^]*)") or "?"
  local parts = {}
  for p in (msg .. SEP):gmatch("(.-)%^") do parts[#parts + 1] = p end
  local guard = 0
  while #msg > MAX_MSG and guard < 200 do
    guard = guard + 1
    local idx, longest = nil, 1
    for i = protected + 1, #parts do
      local p = parts[i]
      if #p > longest and not p:match("^%-?[%d%.]+$") then idx, longest = i, #p end
    end
    if not idx then break end
    local over = #msg - MAX_MSG
    local keep = math.max(1, longest - over)
    local shorter = BT.Clip(parts[idx], keep)
    if #shorter >= longest then shorter = BT.Clip(parts[idx], longest - 1) end
    parts[idx] = shorter
    msg = table.concat(parts, SEP)
  end
  if #msg > MAX_MSG then            -- still too long: drop whole fields from the end
    local cut = msg:sub(1, MAX_MSG)
    local pos = cut:match("^.*()%^")
    msg = pos and cut:sub(1, pos - 1) or BT.Clip(msg, MAX_MSG)
  end
  BT.Err("comms", "message " .. kind .. " was over " .. MAX_MSG .. " bytes and its longest fields were shortened", true)
  return msg
end

local function enqueue(dist,target,msg,protected,guard)
  guard=guard or guardFor(dist,target,msg)
  local kind=msg:match("^([^%^]+)")
  if RETIRED_RECRUIT[kind] then return end
  -- A host has only one table. Collapse pending snapshots for the same
  -- destination, including a retry still waiting for a channel slot.
  if kind=="GPO" or kind=="GPC" or kind=="GPQ" then
    for i=#queue,1,-1 do
      local old=queue[i]
      if old.dist==dist and old.target==target then
        if kind=="GPQ" and old.msg==msg then return end
        if kind~="GPQ" and old.pitSnapshot then table.remove(queue,i) end
      end
    end
  end
  -- Signed/strict protocol fragments must be delivered intact or not at all.
  if #msg>MAX_MSG and (kind=="LDF" or kind=="LS2" or kind=="LD2" or (bstEnabled() and (chatPriority[kind] or bstPriority[kind] or kind=="RPA" or kind=="RPR" or kind=="RPD" or kind=="RPA2" or kind=="RPR2" or kind=="RPD2" or kind=="FC2" or kind=="FH2"))) then return end
  msg=fit(msg,protected or 2)
  if dist=="WHISPER" and #msg>=70 and type(BT.Compression)=="table" and codecPeer(target) then
    local packed=BT.Compression.Pack(msg,true)
    local gk=msg:match("^[^^]+%^([^%^]+)")
    if packed and gk then
      local candidate="Z1^"..gk.."^"..#msg.."^"..packed
      if #candidate<#msg then
        wireStats.compressed=wireStats.compressed+1
        wireStats.saved=wireStats.saved+#msg-#candidate
        msg=candidate
      end
    end
  end
  if #queue>=6000 then wireStats.dropped=wireStats.dropped+1;return end
  queue[#queue+1]={kind=kind,dist=dist,target=target,msg=msg,guard=guard,bst=bstPriority[kind],chat=chatPriority[kind],
    pitSnapshot=kind=="GPO",priority=priorityOf(kind),at=GetTime()}
  if not ticker then
    ticker = C_Timer.NewTicker(0.25, pump)
  end
end

local pitWhispers = { GPI=true, GPA=true, GPJ=true, GPL=true, GPM=true, GPS=true, GPC=true, GPO=true }
local function build(kind, ...)
  local cfg = BT.MyGuildCfg()
  local parts = { kind, not pitWhispers[kind] and cfg and cfg.key or "-" }
  local n = select("#", ...)
  for i = 1, n do
    local v = select(i, ...)
    if v == nil then v = "" end
    v = tostring(v):gsub("%" .. SEP, " ")
    parts[#parts + 1] = v
  end
  return table.concat(parts, SEP)
end

-- Pinned notes belong only to the actual guild. Never fan out to Company channels.
function Comms.NoteGuild(identity,kind,...)
  if not BT.InGuild() or BT.Identity()~=identity then return end
  local msg=build(kind,...)
  if #msg>MAX_MSG then return end
  enqueue("GUILD",nil,msg,nil,function()
    return BT.InGuild() and BT.Identity()==identity and BT.PlacedNotes.Enabled()
  end)
end

function Comms.Broadcast(kind, ...)
  if not BT.InGuild() then return end
  local msg = build(kind, ...)
  for _, ch in ipairs(Comms.Channels()) do
    enqueue(ch.dist, ch.target, msg)
  end
end

-- My raid, or my party (master loot rolls, LootRoll.lua). Works without a
-- guild: groups may include players of any guild.
function Comms.Group(kind, ...)
  local dist = (IsInRaid and IsInRaid()) and "RAID" or ((IsInGroup and IsInGroup()) and "PARTY" or nil)
  if not dist then return false end
  enqueue(dist, nil, build(kind, ...))
  return true
end

-- A credential response must remain authorized at actual send time.
function Comms.PrivateChannelReply(target, guard, ...)
  if not target or isGone(target) or not guard() then return end
  local msg = build(bstEnabled() and "FC3" or "FM3", ...)
  if #msg <= MAX_MSG then enqueue("WHISPER", target, msg, nil, guard) end
end

function Comms.Whisper(target, kind, ...)
  if not target or isGone(target) then return end
  enqueue("WHISPER", target, build(kind, ...))
end

-- ---------------------------------------------------------------------------
--  Paced whispers (officer to officer syncs: the Fleet channel, crew roster,
--  alt links, bank ledger). ONE queue at a fixed pace - 150 a minute in all,
--  under the 200 a minute a receiver takes from one sender - so nothing is
--  dropped on arrival. Lower prio goes first (1 = the Fleet channel and the
--  crew roster, 2 = alt links, 3 = the bank ledger).
-- ---------------------------------------------------------------------------
local PACE, MAX_PACED = 0.4, 3000
local paced, pacedSeq, pacedTicker = {}, 0, nil
local function pacedPump()
  local best
  for i, m in ipairs(paced) do
    if not best or m.prio < paced[best].prio or (m.prio == paced[best].prio and m.seq < paced[best].seq) then best = i end
  end
  if best then
    local m = table.remove(paced, best)
    if not m.guard or m.guard() then enqueue("WHISPER",m.to,m.msg,2,m.guard)
    else Comms.DroppedKinds[m.msg:match("^([^%^]+)") or "?"]=(Comms.DroppedKinds[m.msg:match("^([^%^]+)") or "?"] or 0)+1 end
  end
  if #paced == 0 and pacedTicker then pacedTicker:Cancel(); pacedTicker = nil end
end
function Comms.Paced(target, prio, kind, ...)
  if RETIRED_RECRUIT[kind] or not target or #paced >= MAX_PACED or isGone(target) then return false end
  pacedSeq = pacedSeq + 1
  local msg=build(kind,...)
  paced[#paced+1]={to=target,prio=prio or 3,seq=pacedSeq,msg=msg,guard=guardFor("WHISPER",target,msg)}
  if not pacedTicker then pacedTicker = C_Timer.NewTicker(PACE, pacedPump) end
  return true
end
function Comms.PacedCount() return #paced end

-- the game said this player is not online: drop what waits for them
function Comms.Gone(target)
  local k = lname(target)
  if k == "" then return end
  goneAt[k] = GetTime()
  for i = #paced, 1, -1 do if lname(paced[i].to) == k then table.remove(paced, i) end end
  for i = #queue, 1, -1 do if queue[i].dist == "WHISPER" and lname(queue[i].target) == k then table.remove(queue, i) end end
end

-- "No player named '%s' is currently playing." (the game's own text, any language)
local notFound
local function notFoundName(msg)
  if not notFound then
    local fmt = _G.ERR_CHAT_PLAYER_NOT_FOUND_S
    if type(fmt) == "string" and fmt:find("%s", 1, true) then
      local a, b = fmt:match("^(.-)%%s(.*)$")
      local esc = function(s) return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end
      notFound = "^" .. esc(a) .. "(.-)" .. esc(b) .. "$"
    end
  end
  local name = notFound and msg:match(notFound)
  if name then return name end
  -- Forever can report the target directly instead of using the localized template.
  return msg:match('^"([^"]+)" is not currently playing%.?$')
    or msg:match("^'([^']+)' is not currently playing%.?$")
end

local function recentAddonWhisper(msg)
  if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
  local name = notFoundName(msg)
  local at = name and whisperedAt[lname(name)]
  if at and GetTime() - at <= OURS_FOR then return name end
end

-- True when the reply matches a recently sent addon whisper.
function Comms.OnNotFound(msg)
  local name = recentAddonWhisper(msg)
  if not name then return false end
  Comms.Gone(name)
  return true
end
BT.On("CHAT_MSG_SYSTEM", function(_, msg) Comms.OnNotFound(msg) end)
if ChatFrame_AddMessageEventFilter then
  pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_SYSTEM", function(_, _, msg)
    return recentAddonWhisper(msg) ~= nil
  end)
end
-- messages of that kind (and first field) still waiting for that target
function Comms.PacedTo(target, kind, first)
  local n, head = 0, kind .. SEP
  for _, m in ipairs(paced) do
    if m.to == target and m.msg:sub(1, #head) == head then
      if first == nil or select(2, m.msg:match("^([^%^]*%^[^%^]*)%^([^%^]*)")) == tostring(first) then n = n + 1 end
    end
  end
  return n
end

-- ---------------------------------------------------------------------------
--  Channels (credit: the two-channel design is CyberM00's)
--    * LOBBY (public, Config.community.lobby): everybody joins, even players
--      without a guild. Carries only what may be public: the signed community
--      list, "may my guild join?" and join requests.
--    * COMMUNITY (private): its name and password are set by officers in game
--      (/bt channel, Network.lua), never written in the addon. Carries allied
--      chat, bounties, announcements, online lists.
--  Wire format on both:  KIND ^ GUILDKEY ^ GUILDNAME ^ field ...
-- ---------------------------------------------------------------------------
local LOBBY_KINDS = {
  GPH = true, -- Game Pit presence only, no guild or table data
  RV = true, RD = true,        -- the community list (signed, Registry.lua)
  OV = true, OD = true,        -- the company officers list (signed, Officers.lua)
}
local COMMUNITY_KINDS = {
  BTA = true, BTR = true, BTD = true, BTA2=true,BTR2=true,BTD2=true, -- BST signed public documents for policy/channel recovery
  -- (GP, AP, LK - the Fleet's own traffic - travel on the Fleet channel since 1.3.0-beta3)
  -- Two exceptions, on purpose: how the Fleet gets started. LH carries no data
  -- (only "an officer is here"): it is how officers of the two ships meet
  -- when they do not hold the same Fleet channel (none yet, or one ship missed
  -- a replacement), and the Fleet channel is then passed by whisper
  -- (Fleet.OfficerMet). OV / OD is the signed officer list: signed,
  -- so it does not matter who passes it on, and guilds need it to tell who the
  -- other ship's officers are.
  LH = true,                                                  -- "an officer is here": bank ledger (no data, 1.3)
  OV = true, OD = true,                                       -- the signed officer list (Officers.lua)
}
-- addon messages accepted by whisper (one-to-one answers); everything else
-- must come on the guild channel or one of the two channels above
local WHISPER_KINDS = {
  LA1 = true, LA2 = true, LA3 = true, -- link a character of another account (Links.lua, confirmed by hand)
  RP14 = true,
  CIQ1=true,CIA1=true,
  GIQ1=true, GID1=true,
  NPQ1=true, NPD1=true, NGQ1=true, NGD1=true,
  RHQ1=true, RHD1=true,
  YQ3=true, YO3=true, YR3=true, YD3=true,
  VO1=true, VR1=true, VD1=true, XQ2=true, XO2=true, XR2=true, XD2=true,
  BAC = true, -- private request for officer review
  RLG = true, -- read-only raid log for team leaders
  LDF = true, -- private draft delivery, never a publication
  FIA = true,                  -- aggregate activity history (CompanyIntelligence.lua)
  Q = true, G = true,          -- gear request / answer
  P = true, N = true,          -- professions / note sent to whoever asked (PS)
  X = true, Y = true,          -- recipe materials request / answer
  -- (CK - the Armada channel - is GUILD only since 1.3.0-beta3: never by whisper)
  LS = true, LD = true, LS2 = true, LD2 = true,        -- the officers' bank ledger: summary / entries (Ledger.lua)
  LKR = true,                  -- main / alt claims passed on between officers (Links.lua)
  XM = true,                   -- "these parts of your roster didn't arrive" (Crew.lua)
  XR = true,                   -- a guild's roster, officer to officer of the company's other guild (Crew.lua)
  RK = true, RDE = true,        -- my own kills / deaths, answering a guildmate's login (Rivals.lua, RQ)
  FK = true,                   -- the Fleet channel, officer to officer of the other ship (Company.lua checks the signed list)
  FM3 = true, FC2 = true, FH2 = true, FC3 = true, -- policy-bound recovery
}
for kind in pairs(pitWhispers) do WHISPER_KINDS[kind] = true end
-- the Fleet's own channel (Company.lua): only the Fleet's traffic
local BST_KINDS = { FC3=true,FQ3=true,FN3=true,CR2=true,BTK=true,BTM=true,BTQ=true,BTQ2=true,BTA2=true,BTR2=true,BTD2=true,LDF=true,RPA=true,RPR=true,RPD=true,RPA2=true,RPR2=true,RPD2=true,BTA=true, BTR=true, BTD=true, FC2=true, FH2=true, FQ2=true, FS2=true, GP2=true,GP3=true,GH3=true,GR3=true }
local FLEET_KINDS = {
  CLG=true, -- observed guild login, never a membership credential
  CHP=true, -- officer presence only; no credentials or authority
  BTM = true, -- non-authoritative status reports
  RPA=true,RPR=true,RPD=true,RPA2=true,RPR2=true,RPD2=true, -- Signed public raid and lore documents, never bootstrap routes
  BTA = true, BTR = true, BTD = true, BTA2=true,BTR2=true,BTD2=true, -- signed BST public credential synchronization
  FIA = true, FIQ = true,      -- aggregate activity only; handler checks real officers
  GP2 = true, GP3=true,GH3=true,GR3=true,CZ1=true, -- BST chat and compact capability
  GP = true,                   -- guild chat shared across the Fleet
  PM = true,                   -- verified member profession milestone (not officer authority)
  RBK = true,                  -- raid victory, display only (BossKills.lua)
  E = true, -- first epic or legendary, quality only
  L = true, M = true, XF = true, -- a member's own level milestone / riding / exalted, shown in the other guild (Alerts.lua)
  RV1 = true,
  LR = true,                   -- a level milestone of a member without the addon, passed on by the guild's chat relay (Alerts.lua)
  PS = true,                   -- "who crafts what?": the other guild's members answer me by whisper (Professions.lua)
  AP = true,                   -- officer announcement to the rest of the Fleet
  LK = true,                   -- a character's main / alt claim (Links.lua)
  LH = true,                   -- "an officer is here" (Ledger.lua)
  OV = true, OD = true,        -- the signed officer list (Officers.lua)
  RK = true, RDE = true,        -- a member's own kill / death of an enemy player (Rivals.lua)
  RW = true, RX = true,        -- a witness for one of them; an officer voiding a member's (Rivals.lua)
  HLP = true,                  -- a member's call for help after a PvP death (HelpCall.lua)
  GRC = true,                  -- a member's own totals (fishing, gathering, crafting) and biggest catches (Records.lua)
  WBG = true,                  -- short-lived, opt-in group availability
  GPO = true, GPC = true, GPQ = true, -- Game Pit tables, announced to the whole Company (GamePit.lua)
  GPV = true, -- addressed invitation, receipt or join request, never hands or moves
  GWS = true, GWQ = true,      -- a member's own Guilds of WoW wishlist, and "send me yours" (GoWShare.lua)
  GRS = true, GRQ = true,      -- a member's own equipped gear (item, enchant, suffix), and "send me yours" (Gear.lua)
  GTH = true, GTT = true, GTQ = true, -- an officer's Guilds of WoW teams (GoWShare.lua checks the officer)
}
-- the group's own addon channel (RAID / PARTY): only master loot rolls
-- (LootRoll.lua). The game guarantees the sender is in my group; the master
-- looter's kinds are checked against the game's master looter there.
local GROUP_KINDS = {
  VCH = true,                           -- leader's Discord channel suggestion
  MLT = true,                           -- personal die display only
  MLO = true, MLR = true, MLW = true,   -- master looter: roll open / roll now / result
  MLC = true,                           -- a member's Need / Greed / Pass
  MLD = true,                           -- a member's Main Spec and Dad KP for a quick raid
  MLQ = true,                           -- master looter: the raid's Dad KP started (declare now)
  MLH = true,                           -- member requests their own declaration status
  MLA = true,                           -- master looter: a raider's declaration window (ask / what stands)
}
-- per sender, per minute (received)
local LIMITS = { lobby = 10, community = 300, fleet = 300, WHISPER = 200, GUILD = 600, GROUP = 120 }

local function channelId(name)
  if not name or name == "" or not GetChannelName then return nil end
  local id = GetChannelName(name)
  if type(id) == "number" and id > 0 then return id end
  return nil
end

function Comms.CommunityId() return channelId(BT.Network and BT.Network.ChannelName()) end
function Comms.LobbyId() return channelId(BT.Config.community.lobby) end
function Comms.PitPresence()
  local id = Comms.LobbyId()
  if id then enqueue("CHANNEL", id, "GPH^-^-", 3) end
end
function Comms.FleetId() return BT.Fleet and BT.Fleet.Id() or nil end

local function sendOn(id, kind, relayGuard, ...)
  local g = BT.SafeName(((BT.GuildName() or "-"):gsub("%" .. SEP, " ")))
  if g == "" then g = "-" end
  local msg = build(kind, ...)
  local k, rest = msg:match("^([^%^]*%^[^%^]*)(.*)$")
  msg = k .. SEP .. g .. rest
  local guard
  if relayGuard then
    local transportGuard = guardFor("CHANNEL", id, msg)
    guard = function() return relayGuard() and (not transportGuard or transportGuard()) end
  end
  enqueue("CHANNEL", id, msg, 3, guard)
end

-- private community channel (members of community guilds only)
local function credentialKind(kind) return kind=="BTA" or kind=="BTR" or kind=="BTD" or kind=="BTA2" or kind=="BTR2" or kind=="BTD2" end
local function bootstrap(kind)
  return credentialKind(kind) and bstEnabled() and BT.Trust.Domain()~=nil
end
function Comms.Community(kind, ...)
  if not COMMUNITY_KINDS[kind] or (not BT.HasSisterGuild() and not bootstrap(kind)) then return false end
  if not BT.InGuild() or not BT.db then return false end
  local id = Comms.CommunityId()
  if not id then return false end
  sendOn(id, kind, nil, ...)
  return true
end

-- the Fleet's own channel (members of the Fleet's guilds only)
local function fleet(kind, relayGuard, ...)
  if outboundPaused(kind) then return end
  if not BT.InGuild() or not BT.db or not BT.HasSisterGuild() then return false end
  local id = Comms.FleetId()
  if not id then return false end
  sendOn(id, kind, relayGuard, ...)
  return true
end

function Comms.Company(kind, ...) return fleet(kind, nil, ...) end
Comms.Fleet = Comms.Company
function Comms.RelaySender(author)
  return function(kind, ...)
    local guard = BT.ChatRelay and BT.ChatRelay.Guard()
    if not guard then return false end
    return fleet(kind, function()
      return guard() and not BT.ChatAuthorBlocked(BT.GuildName(), author)
    end, ...)
  end
end
function Comms.FleetRelayed(kind, ...)
  local guard = BT.ChatRelay and BT.ChatRelay.Guard()
  if guard then return fleet(kind, guard, ...) end
  return false
end

-- public lobby (works without a guild too)
function Comms.Lobby(kind, ...)
  if not BT.db then return false end
  local id = Comms.LobbyId()
  if not id then return false end
  sendOn(id, kind, nil, ...)
  return true
end
Comms.CommunityAny = Comms.Lobby      -- (older name)

-- ---------------------------------------------------------------------------
--  Diagnostics (/bt armada): what arrives on the two channels, and why a
--  message was dropped. Counters only (this session), nothing is sent.
-- ---------------------------------------------------------------------------
Comms.stats = { community = { ok = 0, drop = {} }, lobby = { ok = 0, drop = {} }, fleet = { ok = 0, drop = {} }, other = { ok = 0, drop = {} }, heard = {} }
-- Who is behind a discard (names and message kinds, a few each). Diagnostics
-- only: shown by /bt chat, never used for a decision.
Comms.dropWho = {}
function Comms.NoteWho(reason, who, kind)
  local d = Comms.dropWho[reason]
  if not d then d = { names = {}, order = {}, kinds = {} }; Comms.dropWho[reason] = d end
  if type(who) == "string" and not d.names[who] and #d.order < 12 then d.names[who] = true; d.order[#d.order + 1] = who end
  if type(kind) == "string" then d.kinds[kind] = (d.kinds[kind] or 0) + 1 end
end
function Comms.Note(which, reason, guild)
  local s = Comms.stats[which]
  if not s then return end
  if reason then
    s.drop[reason] = (s.drop[reason] or 0) + 1
  else
    s.ok = s.ok + 1
    if guild then Comms.stats.heard[guild] = GetTime() end
  end
end

-- which of our two channels a CHANNEL message came from (number and / or name)
local function channelKind(localID, chName)
  local cid, lid, fid = Comms.CommunityId(), Comms.LobbyId(), Comms.FleetId()
  localID = tonumber(localID)
  if localID and localID > 0 then
    if cid and localID == cid then return "community" end
    if lid and localID == lid then return "lobby" end
    if fid and localID == fid then return "fleet" end
  end
  if type(chName) == "string" and chName ~= "" then
    local n = chName:gsub("^%d+%.%s*", ""):lower()
    local cn = BT.Network and BT.Network.ChannelName()
    if cn and n == cn:lower() then return "community" end
    local fn = BT.Fleet and BT.Fleet.ChannelName()
    if fn and n == fn:lower() then return "fleet" end
    if n == BT.Config.community.lobby:lower() then return "lobby" end
  end
  return nil
end

local function myRealm()
  local r = GetNormalizedRealmName and GetNormalizedRealmName()
  if (not r or r == "") and GetRealmName then r = (GetRealmName() or ""):gsub("[%s%-]", "") end
  return r
end

-- true when the sender name carries a realm that is not mine
local function foreignRealm(name)
  local realm = type(name) == "string" and name:match("%-([^%s%-]+)$")
  if not realm then return false end
  local mine = myRealm()
  if not mine or mine == "" then return true end    -- can't tell: treat as foreign
  return realm:lower() ~= mine:lower()
end

-- ---------------------------------------------------------------------------
--  Receiving
--  Handlers get (sender, dist, gk, fields...). For channel messages:
--    Comms.fromChannel  "community" or "lobby"
--    Comms.fromGuild    the sender's guild (authenticated on the community
--                       channel, only a claim on the lobby)
--    Comms.fromOwn      true only when the sender is on my guild roster
-- ---------------------------------------------------------------------------
local function reset() Comms.fromGuild, Comms.fromOwn, Comms.fromChannel, Comms.fromVerified = nil, true, nil, true end
reset()

BT.On("CHAT_MSG_ADDON", function(_, prefix, text, dist, sender, target, zoneChannelID, localID, chName)
  if prefix ~= PREFIX or type(text) ~= "string" or type(sender) ~= "string" then return end
  if issecretvalue and (issecretvalue(text) or issecretvalue(sender)) then return end
  if not BT.db then return end
  local who = BT.Short(sender)
  if BT.IsMe(who) then return end
  -- A player from ANOTHER realm keeps the realm in the name, so "Bob-Other"
  -- never passes as guildmate / officer "Bob" (credit: CyberM00). Guildmates
  -- on a connected realm are recognised through the roster.
  if foreignRealm(sender) then
    who = (BT.rosterFull and BT.rosterFull[sender:lower()]) or BT.SenderKey(sender)
  end
  local kind, gk, rest = text:match("^([^%^]*)%^([^%^]*)%^?(.*)$")
  if not kind or kind == "" then return end
  -- Compact whispers unwrap to the original packet BEFORE ordinary routing,
  -- rate limits and handler authorization. No nested envelopes or cross-route data.
  if kind=="Z1" then
    if dist~="WHISPER" or #text>250 or type(BT.Compression)~="table"
      or not BT.Security.Budget("zip:"..who,200,60) then return end
    local size,packed=rest:match("^(%d+)%^([DU][a-zA-Z0-9()]+)$")
    size=tonumber(size)
    if not size or size<1 or size>250 then return end
    local original=BT.Compression.Unpack(packed,size)
    if not original then return end
    local k,g,v=original:match("^([^%^]*)%^([^%^]*)%^?(.*)$")
    if not k or k=="Z1" or g~=gk or not WHISPER_KINDS[k] then return end
    kind,gk,rest=k,g,v
    wireStats.decoded=wireStats.decoded+1
  end
  if RETIRED_RECRUIT[kind] then return end
  local fn = handlers[kind]
  if suspended(kind) then return end
  if not fn then return end
  if BST_KINDS[kind] and (not bstEnabled() or not BT.Trust.Domain()) then return end
  if bstEnabled() and (kind=="FK" or kind=="FKQ" or kind=="FKS" or kind=="GP") then return end

  local gname, own, which, vouched = nil, true, nil, true
  if dist == "CHANNEL" then
    which = channelKind(localID, chName) or channelKind(nil, target)
    if which == "community" then
      if not COMMUNITY_KINDS[kind] or (not BT.HasSisterGuild() and not bootstrap(kind)) then Comms.Note("community", "kind not allowed: " .. kind) return end
      if not BT.InGuild() then Comms.Note("community", "I am not in a community guild") return end
    elseif which == "fleet" then
      if not FLEET_KINDS[kind] then Comms.Note("fleet", "kind not allowed: " .. kind) return end
      if not BT.HasSisterGuild() then Comms.Note("fleet", "my guild has no linked guild") return end
    elseif which == "lobby" then
      if not LOBBY_KINDS[kind] then Comms.Note("lobby", "kind not allowed: " .. kind) return end
    else
      Comms.Note("other", "a channel that is neither ours: " .. tostring(chName or target))
      return
    end
    if not BT.Security.Budget(which .. ":" .. who, LIMITS[which], 60) then Comms.Note(which, "too many from one sender") return end
    gname, rest = rest:match("^([^%^]*)%^?(.*)$")
    gname = BT.SafeName(gname)
    if gname == "" then Comms.Note(which, "no guild name") return end
    if which == "community" then
      if bootstrap(kind) and type(BT.ConfiguredCompanyOf)=="function" and BT.Trust.RequiresMembership and BT.Trust.RequiresMembership() then
        if BT.ConfiguredCompanyOf(gname)~="blacktide" then return end
        own=BT.SameGuild(gname,BT.GuildName())
        if own and not BT.roster[who] then return end
        if not own and BT.roster[who] then return end
        vouched=false -- only signed documents, never authority from this route
      else
        if not BT.SameGuild(gname,BT.GuildName()) and not BT.IsSisterGuild(gname) then return end
        local ok,isOwn,verified=BT.Network.Authenticate(who,gname)
        if not ok then Comms.Note("community","sender not confirmed as "..gname) return end
        own,vouched=isOwn,verified~=false
      end
      Comms.Note("community", nil, gname)
    elseif which == "fleet" then
      -- the Fleet: my roster, the other ship's roster from the signed officers,
      -- the signed officer list - never the guild a message claims (Fleet.Vouch)
      -- (a guildmate's addon sending its own chat: evidence for my relay only,
      -- taken before Vouch so that a name the roster spells differently counts)
      if (kind == "GP2" or kind == "GP3") and BT.SameGuild(gname, BT.GuildName())
        and BT.Network and BT.Network.HeardDirect then BT.Network.HeardDirect(who) end
      local g, verified = BT.Fleet.Vouch(who, gname)
      if not g then
        local why = "sender not of the Company (" .. tostring(gname) .. ")"
        Comms.Note("fleet", why); Comms.NoteWho(why, who, kind)
        return
      end
      gname, own, vouched = g, BT.SameGuild(g, BT.GuildName()), verified
      Comms.Note("fleet", nil, g)
    else
      own = BT.SameGuild(gname, BT.GuildName()) and BT.roster[who] ~= nil
      Comms.Note("lobby")
    end
  elseif dist == "WHISPER" then
    if not WHISPER_KINDS[kind] then return end
    if not BT.Security.Budget("w:" .. who, LIMITS.WHISPER, 60) then return end
  elseif dist == "GUILD" then
    -- guildmates too: an honest addon never sends more than 480 a minute
    -- (8 a second, see pump), so this only stops a flood from a modified one
    if not BT.Security.Budget("g:" .. who, LIMITS.GUILD, 60) then return end
  elseif dist == "RAID" or dist == "PARTY" then
    if not GROUP_KINDS[kind] then return end
    if not BT.Security.Budget("grp:" .. who, LIMITS.GROUP, 60) then return end
  else
    return
  end

  local fields = {}
  if rest ~= "" then
    local pos = 1
    while #fields < 32 do
      local s = rest:find(SEP, pos, true)
      if not s then
        fields[#fields + 1] = rest:sub(pos)
        break
      end
      fields[#fields + 1] = rest:sub(pos, s - 1)
      pos = s + 1
    end
  end
  if own and which=="fleet" and BT.Network and BT.Network.DirectFrame and (kind=="GP2" or kind=="GP3") then
    BT.Network.DirectFrame(who,fields[1],fields[2],fields[3],fields[kind=="GP3" and 5 or 4],kind=="GP3" and fields[4] or nil)
  end
  Comms.fromGuild, Comms.fromOwn, Comms.fromChannel, Comms.fromVerified = gname, own, which, vouched
  local ok, err = pcall(fn, who, dist, gk, unpack(fields))
  reset()
  if not ok then BT.Err("comm " .. kind, err) end
end)

-- ---------------------------------------------------------------------------
--  Hello / version
-- ---------------------------------------------------------------------------
-- "1.1.2" or "1.1.2-beta1". A beta is older than the final release with the same numbers.
local versionNewer
function Comms.VersionAtLeast(v, min) return v ~= nil and (v == min or versionNewer(v, min)) end
function versionNewer(a, b)
  local function parts(v)
    local core, suffix = tostring(v):match("^([%d%.]+)(.*)$")
    local t = {}
    for n in (core or ""):gmatch("%d+") do t[#t + 1] = tonumber(n) end
    return t, (suffix or "") ~= "", tonumber((suffix or ""):match("(%d+)$")) or 0
  end
  local pa, betaA, nA = parts(a)
  local pb, betaB, nB = parts(b)
  for i = 1, math.max(#pa, #pb) do
    local x, y = pa[i] or 0, pb[i] or 0
    if x ~= y then return x > y end
  end
  if betaA and betaB then return nA > nB end       -- "1.3.0-beta5" is newer than "1.3.0-beta4"
  return betaB and not betaA
end

Comms.On("CZ1",function(sender,dist,gk,version,...)
  if version~="1" or select("#",...)~=0 then return end
  if (dist=="GUILD" and BT.roster[sender]) or (dist=="CHANNEL" and Comms.fromChannel=="fleet" and Comms.fromVerified==true) then
    codecPeers[sender]={at=GetTime(),guild=BT.GuildName()}
    BT.Security.Cap(codecPeers,1000,"at")
  end
end)
local function announceCodec()
  if type(BT.Compression)~="table" or not BT.InGuild() then return end
  Comms.Broadcast("CZ1","1")
  if BT.HasSisterGuild() then Comms.Fleet("CZ1","1") end
end
BT.On("PLAYER_LOGIN",function()
  BT.After(18,announceCodec)
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(90,announceCodec) end
end)

local warned,exactWarned = false,false
-- guildmates who reported a newer stable version this session (roster members only)
local newerFrom, UPDATE_REPORTERS = {}, 2
local heardThisSession, answerPending, lastAnswer = {}, false, 0
-- What this build can do that its version number does not say (a build in
-- development keeps the number of the release it becomes): one capital
-- letter each, sent after the version in the same message. Older versions
-- ignore the extra field.
--   S  compares spell and recipe links in guild chat by ID (Network.lua)
Comms.CAPS = "S"
function Comms.PeerCan(name, cap)
  local caps = BT.db and BT.db.versionCaps and BT.db.versionCaps[name]
  return type(caps) == "string" and caps:find(cap, 1, true) ~= nil
end
Comms.On("H", function(sender, dist, gk, version, caps)
  if dist ~= "GUILD" or not BT.roster[sender] then return end
  version = tostring(version or "")
  if #version > 16 or not version:match("^%d+%.%d+%.%d+%-?%a*%d*$") then return end   -- "1.2.3" or "1.2.3-beta1"
  BT.db.versions[sender] = version
  -- (replaced every time: a build without the field loses what an earlier one said)
  BT.db.versionCaps = BT.db.versionCaps or {}
  BT.db.versionCaps[sender] = type(caps) == "string" and #caps <= 8 and caps:match("^%u+$") or nil
  BT.db.versionAt = BT.db.versionAt or {}
  BT.db.versionAt[sender] = BT.Now()
  -- a guildmate I had not heard yet this session: answer once with my own
  -- version (one pending answer, at most every 5 minutes), so players who log
  -- in later still learn who has the addon
  if not heardThisSession[sender] then
    heardThisSession[sender] = true
    if not answerPending and GetTime() - lastAnswer > 300 then
      answerPending = true
      BT.After(3 + math.random() * 7, function()
        answerPending = false
        lastAnswer = GetTime()
        Comms.Broadcast("H", BT.Config.version, Comms.CAPS)
      end)
    end
  end
  -- Peer hints are not signed releases. Like DBM and BigWigs, wait until two
  -- different guildmates report a newer stable version, so one tester on an
  -- unreleased build doesn't alert the whole guild. Ordinary members can
  -- trigger only a generic notice; the exact version comes from a
  -- roster-confirmed officer among the reporters.
  if version:match("^%d+%.%d+%.%d+$") and versionNewer(version, BT.Config.version) then
    local officer=BT.IsOfficerName and BT.IsOfficerName(sender)==true
    newerFrom[sender]={version=version,officer=officer}
    local count,exact=0,nil
    for _,r in pairs(newerFrom) do
      count=count+1
      if r.officer and (not exact or versionNewer(r.version,exact)) then exact=r.version end
    end
    if count<UPDATE_REPORTERS then return end
    local notice=type(BT.Alerts)=="table" and type(BT.Alerts.UpdateNotice)=="function" and BT.Alerts.UpdateNotice
    if exact and not exactWarned and notice then
      warned,exactWarned=true,true
      notice(exact)
    elseif not warned then
      warned=true
      if notice then notice() else BT.Print(BT.L.update_available) end
    end
  end
end)

BT.On("PLAYER_LOGIN", function()
  BT.After(6, function()
    lastAnswer = GetTime()
    Comms.Broadcast("H", BT.Config.version, Comms.CAPS)
  end)
end)

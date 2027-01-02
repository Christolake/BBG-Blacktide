local ADDON, BT = ...

-- ============================================================================
--  The Fleet's own channel (1.3.0-beta3). The Fleet (Blacktide and The Tide
--  Rises) shares guild chat, alt claims and officer traffic; none of it goes
--  on the BBG Armada channel, which every allied guild shares (but the
--  officers' hello, which carries no data: Ledger.lua). It travels on a
--  channel of its own, with its own name and password:
--    * made by an officer of the Fleet (automatically by a Blacktide officer
--      when the Fleet has none yet, or /bt fleet new to replace it);
--    * private generations advertise only a revision to the guild. Officers
--      answer eligible members by whisper. Inter-guild recovery also requires
--      an officer on the signed list. Older generations use FK or FC2.
--    * newest wins; at the same revision the name that sorts first, so two
--      made at once settle on one.
--  A shared password cannot revoke an existing reader. Replace the generation
--  after a known disclosure. Legacy clients can still use their old channel.
--
--  Who is speaking on it (Fleet.Vouch): a guildmate by my roster; someone of
--  the other ship by its roster as the signed officers passed it (Crew.lua)
--  or by the signed officer list; never by what a message says. Until the
--  other ship's roster has arrived, its members are "unverified".
--
--    FK   rev name password   (GUILD from an officer / whisper between Fleet officers)
--    FKQ  rev mark            (GUILD) "send me the Fleet channel" (mark: a short
--                             number made from the name of the one I hold)
--    FKS  rev                 (GUILD, 1.3.0-beta4) a guildmate's signal: "a newer one
--                             exists" - never the details, only a notice (see F.Ask)
-- ============================================================================
local F = {}
BT.Company = F
BT.Fleet = F -- Compatibility for existing callers and extensions.
local L = BT.L
local Sec = BT.Security

local ROSTER_KEEP = 14 * 86400        -- the other ship's roster counts for membership this long
local heardAt, heardMates = nil, {}   -- (heard on the Fleet channel this session: anyone / guildmates)
-- asking for the channel (F.Ask): when, still waiting, told, a newer one exists, retrying
local askedAt, waiting, warned, newerSeen, retrying = nil, false, false, false, false

local function bst() return type(BT.Trust)=="table" and BT.Trust.Enabled() end
local function trustContext()
  if not bst() then return nil end
  local domain=BT.Trust.Domain()
  local state=BT.Trust.Status()
  if domain and state.active then return domain,state.version end
end
-- Private generations never use the legacy password broadcast or fallback.
-- FQ3 requests carry a nonce, FN3 announces a revision, FC3 is whisper only.
local function access(g, name)
  if not BT.ChannelAccess then return nil end
  return BT.ChannelAccess(g, name)
end
local function admitted() return access(BT.GuildName(), BT.me) == true end
local function altGuild()
  local cfg = BT.GuildCfgByName(BT.GuildName())
  return cfg and cfg.altGuild == true
end
local function saved()
  if not BT.db then return nil end
  if not bst() then return BT.db.fleetChan end
  local domain,policy=trustContext()
  local private = domain and BT.db.privateFleet and BT.db.privateFleet[domain]
  if private then
    if private.policy == policy then return private end
    -- A new signed policy invalidates the key, never the delivery restriction.
    return nil
  end
  local all=BT.db.bstFleetChannels
  local d=domain and type(all)=="table" and all[domain]
  if type(d)=="table" and d.policy==policy then return d end
end
local function data()
  if admitted() then return saved() end
end
-- Bind deferred traffic to the active signed-policy and channel generation.
function F.TrustStamp()
  local domain,policy=trustContext()
  local d=data()
  if domain and d and d.name and not d.due then return domain..":"..policy..":"..d.rev..":"..d.name end
end
local function contextMatches(domain,p)
  local actual,v=trustContext()
  return actual~=nil and domain==actual and tostring(v)==tostring(p)
end
function F.ChannelName() local d=data(); return d and (not bst() or not d.due) and d.name or nil end

function F.RelayStamp()
  if not F.Id() then return end
  if bst() then return F.TrustStamp() end
  local d = data()
  if d and not d.due then return d.name .. ":" .. d.rev end
end

function F.Id()
  local n = F.ChannelName()
  if not n or not GetChannelName then return nil end
  local id = GetChannelName(n)
  if type(id) == "number" and id > 0 then return id end
  return nil
end

-- Roster changes and the BST monitor can observe the same outage.
local disconnected = false
function F.ChatNotice(connected)
  if connected then
    if not disconnected or not F.Id() or (BT.CompanyChatPaused and BT.CompanyChatPaused()) then return end
    disconnected, warned = false, false
    BT.Print(L.fleet_restored)
  elseif not disconnected then
    disconnected = true
    BT.Print(L.fleet_reconnecting)
  end
end

local function validName(n) return type(n) == "string" and #n >= 6 and #n <= 24 and n:match("^BBGF%w+$") ~= nil end
local function validPw(p) return type(p) == "string" and #p >= 8 and #p <= 24 and p:match("^%w+$") ~= nil end

-- ---------------------------------------------------------------------------
--  Joining (hidden from the chat windows like the Armada channels)
-- ---------------------------------------------------------------------------
local joined
-- A retired channel must never route traffic. Keep just its name briefly
-- for chat notices that the game emits after rotation or loss of access.
local leaving={}
function F.IsNoticeChannel(name)
  if not name then return false end
  return (joined and joined:lower()==name) or (leaving[name] or -1)>GetTime()
end
local function leave(name)
  local now=GetTime()
  for key,untilAt in pairs(leaving) do if untilAt<=now then leaving[key]=nil end end
  leaving[name:lower()]=now+60
  if name and LeaveChannelByName and GetChannelName and (tonumber((GetChannelName(name))) or 0) > 0 then
    pcall(LeaveChannelByName, name)
  end
end

function F.Join()
  if not BT.db then return end
  local d = data()
  if not d then
    local old = saved()
    if old and old.name and old.name ~= joined then leave(old.name) end
    if old and old.name and access(BT.GuildName(), BT.me) == false then
      -- Keep only the generation floor. Another character on the same
      -- account must request its own copy on the next login.
      old.name,old.pw,old.confirmed,old.issued=nil,nil,nil,nil
      old.forgotten=true
    end
  end
  local want=(BT.HasSisterGuild() and d and d.name and d.pw and (not bst() or not d.due)) and d.name or nil
  if joined and joined ~= want then leave(joined) end
  joined = want
  if want and JoinTemporaryChannel and not F.Id() then
    if BT.Network and BT.Network.TryJoin then
      BT.Network.TryJoin(want, d.pw, function()
        return joined==want and data()==d and F.ChannelName()==want and BT.HasSisterGuild()
      end)
    else pcall(JoinTemporaryChannel, want, d.pw) end
  end
  if BT.Network and BT.Network.HideChannels then BT.After(3, BT.Network.HideChannels) end
end

local function store(name, pw, rev, by, private)
  if not admitted() then return false end
  local old = data()
  local d = { name = name, pw = pw, rev = rev, by = by, seen = old and old.seen, confirmed = BT.Now() }
  if bst() then
    local domain,policy=trustContext()
    if not domain then return false end
    d.policy=policy
    BT.db.bstFleetChannels=BT.db.bstFleetChannels or {}
    if private or (BT.db.privateFleet and BT.db.privateFleet[domain]) then
      d.private = true
      BT.db.privateFleet = BT.db.privateFleet or {}
      BT.db.privateFleet[domain] = d
      BT.db.bstFleetChannels[domain] = nil
    else
      BT.db.bstFleetChannels[domain]=d
    end
  else
    BT.db.fleetChan=d
  end
  F.Join()
end

-- ---------------------------------------------------------------------------
--  Passing it on
-- ---------------------------------------------------------------------------
local fkSeen, mineSeen = -math.huge, -math.huge
local fkSerial, guildEpoch, lastGuild = 0, 0, nil
local function markFK()
  fkSeen = GetTime()
  fkSerial = fkSerial + 1
end
local function canDistribute()
  return not altGuild() or not BT.Links.UsesLocalMain()
end
local function broadcast()
  if not canDistribute() then return end
  local d = data()
  if d and d.name and BT.InGuild() and BT.HasSisterGuild() and BT.RealOfficerSelf() and (not bst() or not d.due) then
    if bst() then
      local domain,p=trustContext()
      if not domain then return end
      markFK()
      if d.private or altGuild() then
        BT.Comms.Broadcast("FN3",domain,p,d.rev,d.private and "1" or "0")
        -- Members on 1.3.x only take the channel from a guild broadcast (FC2).
        -- Send it only while EVERY guildmate online with the addon may have it
        -- (a confirmed main still in the main guild), and one of them needs it.
        -- Addon messages reach only who is online now, so nobody else gets it.
        if not d.private and altGuild() then
          local older, everyone = false, true
          for who, m in pairs(BT.roster) do
            if m.online and not BT.IsMe(who) and BT.HasAddon(who) then
              if access(BT.GuildName(), who) ~= true then everyone = false; break end
              local v = BT.db.versions and BT.db.versions[who]
              if not v or not BT.Comms.VersionAtLeast(v, "1.14.0-beta1") then older = true end
            end
          end
          if older and everyone then BT.Comms.Broadcast("FC2",domain,p,d.rev or 0,d.name,d.pw,"") end
        end
      else
        BT.Comms.Broadcast("FC2",domain,p,d.rev or 0,d.name,d.pw,"")
      end
    else
      markFK()
      if not altGuild() then
        BT.Comms.Broadcast("FK", d.rev or 0, d.name, d.pw)
      else
        -- Older policy-free installations also avoid guild-wide TTR secrets.
        for who,m in pairs(BT.roster) do
          if m.online and not BT.IsMe(who) and BT.HasAddon(who) then
            local recipient,target=who,BT.WhisperTarget(who)
            BT.Comms.PrivateChannelReply(target,function()
              return not bst() and data()==d and not d.due and BT.RealOfficerSelf()
                and BT.roster[recipient] and BT.WhisperTarget(recipient)==target
                and access(BT.GuildName(),recipient)==true
            end,d.rev,d.name,d.pw)
          end
        end
      end
    end
  end
end

-- an officer of the other ship met (Ledger's hello): it gets the channel too
function F.OfficerMet(target)
  if bst() then if F.Probe then F.Probe(target) end;return end
  if not altGuild() and access("The Tide Rises",target) ~= true then return end
  local d = data()
  if not d or not d.name or not BT.RealOfficerSelf() then return end
  if not Sec.Allow("fleet_fk", target, 300) then return end
  BT.Comms.Paced(target, 1, "FK", d.rev or 0, d.name, d.pw)
end

-- a new channel (any officer of the Fleet; the Blacktide officer does it on
-- their own when the Fleet has none)
function F.New(private)
  if not admitted() or not canDistribute() then BT.Print(L.fleet_officers_only) return false end
  if private and (not bst() or altGuild() or not BT.SameGuild(BT.GuildName(),"Blacktide")) then
    BT.Print(L.fleet_officers_only)
    return false
  end
  if not BT.HasSisterGuild() or not BT.RealOfficerSelf() or (bst() and not trustContext()) then BT.Print(L.fleet_officers_only) return false end
  local rnd = BT.Network.RandomString
  local old = data()
  store("BBGF" .. rnd(9), rnd(14), math.max(BT.Now(), ((old and old.rev) or 0) + 1), BT.me, private)
  broadcast()
  BT.Print(L.fleet_new_done)
  return true
end

-- my Fleet channel's state, for everyone (never its name or password for a
-- member): confirmed by an officer and when, or not - and ask again
function F.Reconnect()
  if not BT.db or not BT.HasSisterGuild() then return end
  BT.RequestRoster(true)
  BT.Links.RecordMe()
  BT.Links.Announce()
  BT.Links.Ask()
  BT.Crew.Ask(true, true)
  F.ReviewAccess()
  F.Join()
  if admitted() then
    F.Ask(true)
    if BT.RealOfficerSelf() then F.Discover() end
  end
  BT.Print(BT.Links.ChatSummary())
end

function F.Status()
  local d = data()
  if not d or not d.name then
    BT.Print(L.fleet_status_none)
  elseif waiting or not d.confirmed or (bst() and d.due) then
    BT.Print(L.fleet_status_wait)
  else
    BT.Print(BT.Lf("fleet_status_ok", BT.FullName and BT.FullName(d.by or "?") or (d.by or "?"), BT.Bounty.Ago(d.confirmed)))
  end
  if not BT.RealOfficerSelf() then
    if not F.Ask(true) then BT.Print(L.fleet_status_soon) end
  end
end

function F.Show()
  if not BT.RealOfficerSelf() then F.Status() return end
  F.ReviewAccess()
  if data() and data().private then BT.Print(L.fleet_private_active) end
  local d = data()
  if not d or not d.name then BT.Print(L.fleet_none) return end
  BT.Print(BT.Lf("fleet_show", d.name, F.Id() and L.fleet_joined or L.fleet_not_joined))
  local n = 0
  for _ in pairs(heardMates) do n = n + 1 end
  BT.Print(BT.Lf("fleet_heard", n))                       -- (few: a replacement left guildmates behind)
end

-- a revision: a whole positive number (never "nan", "inf" or a fraction)
local function wholeRev(rev)
  rev = tonumber(rev)
  if not rev or rev ~= rev or rev <= 0 or rev >= 1e12 or rev ~= math.floor(rev) then return nil end
  return rev
end
F.WholeRev = wholeRev

-- of two channels, which one stands: the higher revision; at the same
-- revision (two officers made one in the same second) the name that sorts
-- lower, so everyone settles on the same one without another message
local function newer(rev, name, thanRev, thanName)
  if rev ~= thanRev then return rev > thanRev end
  return type(name) == "string" and type(thanName) == "string" and name < thanName
end

-- a short mark of a channel's name (FKQ: "is yours the one I hold?" at the
-- same revision); not the name, and of no use without the password anyway
local function tag(name)
  local h = 0
  if type(name) ~= "string" then return h end
  for i = 1, #name do h = (h * 31 + name:byte(i)) % 65521 end
  return h
end

local function accept(rev, name, pw)
  rev = wholeRev(rev)
  if not rev then return false end
  if not validName(name) or not validPw(pw) then return false end
  local d = data()
  if rev > BT.Now() + 300 then return false end
  if d and d.name then
    if not newer(rev, name, d.rev or 0, d.name) then return false end
  elseif rev < ((d and d.rev) or 0) or (d and rev==d.rev and not d.forgotten) then
    return false
  end
  return rev
end

local function receiveChannel(sender,dist,rev,name,pw)
  if not admitted() then return end
  if bst() and BT.db.privateFleet and BT.db.privateFleet[BT.Trust.Domain()] then return end
  -- Reject malformed confirmations too (not only replacements).
  if not validName(name) or not validPw(pw) or not wholeRev(rev) then return end
  if not BT.HasSisterGuild() then return end
  if dist == "GUILD" then
    if not BT.IsOfficerName(sender) or access(BT.GuildName(),sender)~=true then return end
    local r = accept(rev, name, pw)
    if r then
      markFK()
      store(name, pw, r, sender)
      F.Updated()
    else
      local d, theirs = data(), wholeRev(rev)
      if d and d.name == name and d.rev == theirs and d.pw == pw and (not bst() or not d.due) then
        -- the very channel I hold, from an officer: confirmed
        d.confirmed = BT.Now(); mineSeen = GetTime(); markFK(); F.Updated()
      elseif d and d.name and theirs and validName(name) and BT.RealOfficerSelf() and newer(d.rev or 0, d.name, theirs, name) then
        -- an officer of my guild holds one that does not stand (older, or the
        -- one that lost at the same revision): the guild hears the one that
        -- does - from one officer, at most every 30 seconds
        local heard = GetTime()
        BT.After(1 + math.random() * 4, function()
          local now = data()
          if mineSeen >= heard or not now or now.name ~= d.name or now.rev ~= d.rev or not BT.RealOfficerSelf() then return end
          if not Sec.Allow("fleet_mend", "me", 30) then return end
          mineSeen = GetTime()
          broadcast()
        end)
      end
    end
  elseif dist == "WHISPER" then
    -- an officer of the other ship on the signed list, to me (an officer)
    if not BT.RealOfficerSelf() then return end
    local g = BT.Officers.CompanyOfficerGuild(sender)
    if not g or not BT.IsSisterGuild(g) then return end
    if not Sec.Budget("fleet_fk_in:" .. sender, 5, 600) then return end
    local r = accept(rev, name, pw)
    if r then
      store(name, pw, r, sender)
      F.Updated()
      broadcast()                                         -- (my guild gets it from me)
    else
      -- theirs does not stand: they get mine - only an officer I am in touch
      -- with (their hello or mine, Officers.Expected: never to a whisper out
      -- of nowhere), and once per officer in 5 minutes (F.OfficerMet)
      local d, theirs = data(), wholeRev(rev)
      if d and d.name and theirs and validName(name) and newer(d.rev or 0, d.name, theirs, name)
        and BT.Officers.Expected(sender) then
        F.OfficerMet(BT.WhisperTarget(sender))
      end
    end
  end
end
BT.Comms.On("FM3",function(sender,dist,gk,rev,name,pw)
  if bst() or dist~="WHISPER" or not altGuild() or not BT.IsOfficerName(sender) or not admitted() then return end
  local r=accept(rev,name,pw)
  if r then store(name,pw,r,sender); markFK(); F.Updated() end
end)

BT.Comms.On("FK", function(sender,dist,gk,rev,name,pw,left)
  if bst() then return end
  -- (from the other ship's officer: who left, so I never pass them the new one)
  if dist == "WHISPER" and type(left) == "string" and BT.RealOfficerSelf() then
    local g = BT.Officers.CompanyOfficerGuild(sender)
    local d = data()
    if g and BT.IsSisterGuild(g) and d then
      d.leavers = d.leavers or {}
      local n = 0
      for who in left:gmatch("[^,]+") do
        n = n + 1
        if n > 20 then break end
        if #who <= 60 then d.leavers[who:lower()] = BT.Now() end
      end
    end
  end
  receiveChannel(sender,dist,rev,name,pw)
end)

-- Policy-bound direct discovery: only a currently authorized remote officer
-- can request a channel, and only a solicited reply may install it.
local pending,probeAt={},{}
local nonceSeq,scan=0,0
local function officerTarget(target)
  local g=BT.Officers.CompanyOfficerGuild(target)
  return g and BT.IsSisterGuild(g)
end
function F.Probe(target)
  if not admitted() then return false end
  target=BT.Officers.Full(target)
  if not target then return false end
  local domain,p=trustContext()
  if not domain or not BT.RealOfficerSelf() or not officerTarget(target) then return false end
  local now=GetTime()
  for k,t in pairs(probeAt) do if now-t>120 then probeAt[k]=nil;pending[k]=nil end end
  if probeAt[target] and now-probeAt[target]<45 then return false end
  if not Sec.Budget("bst_recovery_out",8,60) then return false end
  nonceSeq=nonceSeq+1
  local nonce=tostring(BT.Now()).."-"..tostring(nonceSeq).."-"..tostring(math.random(100000,999999))
  probeAt[target]=now
  pending[target]={nonce=nonce,at=now,domain=domain,policy=p}
  local d=data()
  BT.Comms.Whisper(BT.WhisperTarget(target),"FH2",domain,p,nonce,d and d.rev or 0,"3")
  return true
end
function F.Discover()
  if not trustContext() or not BT.RealOfficerSelf() then return end
  local names={}
  for _,g in ipairs(BT.Crew.SisterGuilds()) do
    for _,n in ipairs(BT.Officers.NamesOf(g)) do names[#names+1]=n end
  end
  table.sort(names)
  if #names==0 then return end
  for _=1,math.min(6,#names) do
    scan=scan%#names+1
    F.Probe(names[scan])
  end
end
-- No conversation is copied to an older generation. Requests and replies
-- use guild metadata and directed addon whispers, independent of either channel.
local request
local function askPrivate(domain, p)
  nonceSeq = nonceSeq + 1
  local nonce = tostring(BT.Now()).."-"..nonceSeq.."-"..math.random(100000,999999)
  request = { nonce=nonce, guild=BT.GuildName(), at=GetTime(), domain=domain, policy=p }
  BT.Comms.Broadcast("FQ3",domain,p,nonce)
end

local function reply(sender, domain, p, nonce, remote)
  local d, guild = data(), BT.GuildName()
  if not d or not d.name or d.due or not BT.RealOfficerSelf() then return end
  local peer = remote and BT.Officers.CompanyOfficerGuild(sender) or guild
  local issuedAt=GetTime()
  local target = BT.WhisperTarget(sender)
  local function authorized()
    if not canDistribute() or GetTime()-issuedAt>90 or BT.GuildName()~=guild or data()~=d or d.due or not d.name or not BT.RealOfficerSelf()
      or not contextMatches(domain,p) or access(peer,sender)~=true then return false end
    if remote then
      return BT.IsSisterGuild(peer) and BT.Officers.CompanyOfficerGuild(sender)==peer
        and BT.Officers.Full(target)==BT.Officers.Full(sender)
    end
    return BT.roster[sender] and BT.WhisperTarget(sender)==target
  end
  if not authorized() then return end
  if not Sec.Budget("fleet_private_out",40,60) then return end
  if BT.GuildCfgByName(peer).altGuild then
    d.issued=d.issued or {}
    d.issued[sender]=true
  end
  BT.Comms.PrivateChannelReply(target,authorized,domain,p,d.rev,d.name,d.pw,nonce,d.private and "1" or "0")
end

BT.Comms.On("FQ3",function(sender,dist,gk,domain,p,nonce)
  if dist~="GUILD" or not contextMatches(domain,p) or not BT.RealOfficerSelf()
    or BT.IsMe(sender) or not BT.roster[sender] or type(nonce)~="string" or #nonce>40
    or not nonce:match("^%d+%-%d+%-%d+$") or not Sec.Allow("fleet_request3",sender,12) then return end
  local d=data()
  if d and (d.private or altGuild()) then reply(sender,domain,p,nonce,false) end
end)

BT.Comms.On("FN3",function(sender,dist,gk,domain,p,rev,private)
  if dist~="GUILD" or not contextMatches(domain,p) or not BT.IsOfficerName(sender)
    or BT.IsMe(sender) or not admitted() or access(BT.GuildName(),sender)~=true
    or (private~="1" and private~="0") then return end
  local r,d=wholeRev(rev),data()
  if not r or r>BT.Now()+300 or (d and (d.rev>r or (d.rev==r and d.name and (d.private or private=="0")))) then return end
  if BT.db.privateFleet and BT.db.privateFleet[domain] and private~="1" then return end
  if private=="1" and (not d or not d.private or r>d.rev) then
    BT.db.privateFleet=BT.db.privateFleet or {}
    BT.db.privateFleet[domain]={private=true,policy=tonumber(p),rev=r,forgotten=true}
    if BT.db.bstFleetChannels then BT.db.bstFleetChannels[domain]=nil end
    F.Join()
  end
  if Sec.Allow("fleet_hint3","me",5) then
    BT.After(1+math.random()*8,function()
      if admitted() and contextMatches(domain,p) and BT.IsOfficerName(sender) then askPrivate(domain,p) end
    end)
  end
end)

BT.Comms.On("FC3",function(sender,dist,gk,domain,p,rev,name,pw,nonce,private,...)
  if dist~="WHISPER" or select("#",...)~=0 or not contextMatches(domain,p)
    or not admitted() or not validName(name) or not validPw(pw)
    or (private~="1" and private~="0") then return end
  local q=request
  local localReply=q and q.guild==BT.GuildName() and q.nonce==nonce and BT.IsOfficerName(sender)
  if not localReply then
    q=pending[sender]
    if not BT.RealOfficerSelf() or not officerTarget(sender)
      or access(BT.Officers.CompanyOfficerGuild(sender),sender)~=true then return end
  end
  if not q or q.nonce~=nonce or q.domain~=domain or tostring(q.policy)~=tostring(p)
    or GetTime()-q.at>120 then return end
  local d=data()
  if BT.db.privateFleet and BT.db.privateFleet[domain] and private~="1" then return end
  if localReply and access(BT.GuildName(),sender)~=true then return end
  local r=accept(rev,name,pw)
  if not r and not (d and d.name==name and d.pw==pw and d.rev==wholeRev(rev) and not d.due) then return end
  if localReply then request=nil else pending[sender]=nil; BT.Officers.Met(sender) end
  if r then store(name,pw,r,sender,private=="1") else d.confirmed=BT.Now() end
  markFK()
  F.Updated()
  if r and not localReply then broadcast() end
end)

BT.Comms.On("FH2",function(sender,dist,gk,domain,p,nonce,rev,protocol)
  if dist~="WHISPER" or not contextMatches(domain,p) or not BT.RealOfficerSelf() or not officerTarget(sender) then return end
  if type(nonce)~="string" or #nonce>40 or not nonce:match("^%d+%-%d+%-%d+$") then return end
  local r=wholeRev(rev)
  if not r and tostring(rev)~="0" then return end
  if not Sec.Allow("bst_recovery_in",sender,45) or not Sec.Budget("bst_recovery_in_all",12,60) then return end
  BT.Officers.Met(sender)
  local d=data()
  if d and d.name and not d.due and access(BT.Officers.CompanyOfficerGuild(sender),sender)==true then
    if not canDistribute() then return end
    if protocol=="3" then
      reply(sender,domain,p,nonce,true)
    elseif not d.private and altGuild() then
      BT.Comms.Whisper(BT.WhisperTarget(sender),"FC2",domain,p,d.rev,d.name,d.pw,nonce)
    end
  end
  if r and (not d or r>=(d.rev or 0)) then F.Probe(sender) end
end)
BT.Comms.On("FC2",function(sender,dist,gk,domain,p,rev,name,pw,nonce)
  if not contextMatches(domain,p) then return end
  if dist=="GUILD" then
    if nonce~="" or not BT.IsOfficerName(sender) then return end
  elseif dist=="WHISPER" then
    local q=pending[sender]
    if access(BT.Officers.CompanyOfficerGuild(sender),sender)~=true then return end
    if not BT.RealOfficerSelf() or not officerTarget(sender) or not q or q.nonce~=nonce
      or q.domain~=domain or tostring(q.policy)~=tostring(p) or GetTime()-q.at>120 then return end
    if not validName(name) or not validPw(pw) or not wholeRev(rev) then return end
    pending[sender]=nil
    BT.Officers.Met(sender)
  else return end
  receiveChannel(sender,dist,rev,name,pw)
end)

local function needsReply(d, rev, mark)
  if not d or not d.name or (bst() and d.due) then return false end
  local other = rev == (d.rev or 0) and tonumber(mark) ~= nil and tonumber(mark) ~= tag(d.name)
  return (d.rev or 0) > rev or other or (bst() and d.rev == rev)
end

local function receiveAsk(sender,dist,rev,mark)
  if dist ~= "GUILD" or not BT.HasSisterGuild() or not BT.roster[sender] then return end
  if not BT.RealOfficerSelf() then F.Signal(sender, rev) return end
  rev = wholeRev(rev) or 0
  if not needsReply(data(), rev, mark) then return end
  local guild, epoch, asked, serial = BT.GuildName(), guildEpoch, GetTime(), fkSerial
  local secure, domain, policy = bst(), trustContext()
  if secure and not domain then return end
  if not Sec.Allow("fleet_fkq_request", guild .. ":" .. sender, 60) then return end
  -- A broadcast BEFORE this request cannot satisfy a newly logged-in member.
  -- Wait out the cooldown, but coalesce any valid answer AFTER the request.
  local wait = math.max(1 + math.random() * 4, 30 - (asked - fkSeen))
  BT.After(wait, function()
    if guildEpoch ~= epoch or BT.GuildName() ~= guild or bst() ~= secure
      or (secure and not contextMatches(domain, policy)) or fkSerial ~= serial
      or not BT.HasSisterGuild() or not BT.RealOfficerSelf() or not BT.roster[sender] then return end
    if not needsReply(data(), rev, mark) then return end
    broadcast()
  end)
end
BT.Comms.On("FKQ",function(sender,dist,gk,rev,mark) if not bst() then receiveAsk(sender,dist,rev,mark) end end)
BT.Comms.On("FQ2",function(sender,dist,gk,domain,p,rev,mark)
  if contextMatches(domain,p) then receiveAsk(sender,dist,rev,mark) end
end)

-- ---------------------------------------------------------------------------
--  Who is speaking on the Fleet channel: guild, verified
--    my guild by my roster; the other ship by its roster as signed officers
--    passed it (Crew.lua) or the signed officer list; a claim of the other
--    ship while its roster has not arrived yet: unverified. Else: nil.
-- ---------------------------------------------------------------------------
local function sisterRoster(g)
  for k, r in pairs((BT.db and BT.db.crewRoster) or {}) do
    if k:lower()==g:lower() and r.members and (BT.Now()-(r.t or 0))<=ROSTER_KEEP then
      if not bst() then return r end
      local domain,p=trustContext()
      if domain and r.bstDomain==domain and r.bstPolicy==p and r.t<=BT.Now()+300
        and BT.Now()-r.t<=86400 then
        -- Treat officer reports as time-bounded evidence, not server proof.
        if r.via and BT.IsOfficerName(r.via) then return r end
        if not r.via and r.by and BT.Officers.IsOfficer(g,r.by) then return r end
      end
    end
  end
end


-- ---------------------------------------------------------------------------
--  No officer of my guild online for a new channel: the other ship's officers
--  pass it to a member who asks, when their copy of my guild's roster is recent
--  (7 days) and has me, and I'm not who left (whose leaving made the new one).
--    FKM  rev tag           a member to the other ship's signed officers (whisper)
--    FKR  rev name pw       that officer's answer (whisper, only to who asked)
-- ---------------------------------------------------------------------------
local MEMBER_ROSTER_MAX = 7 * 86400
local LEAVER_KEEP = 30 * 86400
function F.LeaversText()
  local d = data()
  local out, now = {}, BT.Now()
  for who, at in pairs(d and d.leavers or {}) do
    if now - (tonumber(at) or 0) > LEAVER_KEEP then d.leavers[who] = nil
    elseif #out < 20 then out[#out + 1] = who end
  end
  return table.concat(out, ",")
end
local memberAsked = {}
local quietUntil = {}
-- (an officer offline: the game's "no player named" line is not shown for these asks)
if ChatFrame_AddMessageEventFilter then
  pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_SYSTEM", function(_, _, msg)
    if type(msg) ~= "string" or not ERR_CHAT_PLAYER_NOT_FOUND_S or (issecretvalue and issecretvalue(msg)) then return false end
    local pattern = "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)") .. "$"
    local who = msg:match(pattern)
    return who ~= nil and (quietUntil[who:lower()] or 0) > GetTime()
  end)
end
function F.AskOtherShip()
  if not admitted() then return 0 end
  if bst() or BT.RealOfficerSelf() or not BT.HasSisterGuild() or not BT.InGuild() then return 0 end
  if not Sec.Allow("fleet_member_ask", "me", 240) then return 0 end
  local d = data()
  local n = 0
  for _, g in ipairs(BT.Crew and BT.Crew.SisterGuilds and BT.Crew.SisterGuilds() or {}) do
    for _, name in ipairs(BT.Officers and BT.Officers.NamesOf and BT.Officers.NamesOf(g) or {}) do
      if n >= 8 then break end
      local target = BT.WhisperTarget(name)
      memberAsked[BT.Short(name):lower()] = GetTime()
      quietUntil[target:lower()] = GetTime() + 15
      quietUntil[BT.Short(name):lower()] = GetTime() + 15
      BT.Comms.Whisper(target, "FKM", (d and d.rev) or 0, (d and d.name) and tag(d.name) or 0)
      n = n + 1
    end
  end
  return n
end
BT.Comms.On("FKM", function(sender, dist, gk, rev)
  if bst() or dist ~= "WHISPER" or not BT.RealOfficerSelf() or not BT.HasSisterGuild() then return end
  local d = data()
  if not d or not d.name or d.due then return end
  if not Sec.Budget("fleet_fkm:" .. sender, 3, 600) then return end
  local who = BT.Short(sender)
  -- a member of the other ship by my recent copy of its roster, and not who left
  if d.leavers and d.leavers[who:lower()] then return end
  local member = false
  for _, g in ipairs(BT.Crew and BT.Crew.SisterGuilds and BT.Crew.SisterGuilds() or {}) do
    local r = sisterRoster(g)
    if r and BT.Now() - (r.t or 0) <= MEMBER_ROSTER_MAX and r.members and (r.members[who] or r.members[sender]) then member = true end
  end
  if not member then return end
  if not altGuild() and access("The Tide Rises",sender) ~= true then return end
  if (tonumber(rev) or 0) >= (d.rev or 0) then return end            -- (they have it already)
  BT.Comms.Whisper(BT.WhisperTarget(sender), "FKR", d.rev, d.name, d.pw)
end)
BT.Comms.On("FKR", function(sender, dist, gk, rev, name, pw)
  if bst() or dist ~= "WHISPER" or BT.RealOfficerSelf() then return end
  local asked = memberAsked[BT.Short(sender):lower()]
  if not asked or GetTime() - asked > 120 then return end            -- (only an answer I asked for)
  local g = BT.Officers.CompanyOfficerGuild(sender)
  if not g or not BT.IsSisterGuild(g) then return end
  local r = accept(rev, name, pw)
  if not r then return end
  memberAsked = {}
  store(name, pw, r, sender)
  F.Updated()
  BT.Print(L.fleet_back)
end)

function F.MentionMembers(g)
  if not BT.IsSisterGuild(g) then return end
  local r=sisterRoster(g)
  return r and r.members
end

function F.Vouch(who, claimed)
  if type(who) ~= "string" then return nil end
  if BT.roster[who] then
    if claimed and not BT.SameGuild(claimed, BT.GuildName()) then return nil end   -- (a guildmate posing as the other ship)
    heardAt, heardMates[who] = GetTime(), true
    return BT.GuildName(), true
  end
  if not bst() then heardAt=GetTime() end
  local og = BT.Officers and BT.Officers.GuildOf(who)
  if og and BT.IsSisterGuild(og) then
    if bst() and claimed and not BT.SameGuild(og,claimed) then return nil end
    heardAt=GetTime();return og,true
  end
  local seen = BT.Network and BT.Network.SeenGuildOf and BT.Network.SeenGuildOf(who)   -- (the game showed it: seen in the world)
  if seen then
    if BT.IsSisterGuild(seen) then
      if bst() and claimed and not BT.SameGuild(seen,claimed) then return nil end
      heardAt=GetTime();return seen,true
    end
    return nil                                          -- (the game says another guild)
  end
  for _, g in ipairs(BT.Crew and BT.Crew.SisterGuilds() or {}) do
    local r = sisterRoster(g)
    local name=bst() and who or BT.Short(who)
    if r and r.members[name] then
      if bst() and claimed and not BT.SameGuild(g,claimed) then return nil end
      heardAt=GetTime();return g,true
    end
  end
  if claimed and BT.IsSisterGuild(claimed) then
    if sisterRoster(claimed) then return nil end        -- (its roster is known and you are not on it)
    return claimed, false
  end
  return nil
end

-- the author of a relayed line (a guildmate of the relayer without the addon):
-- Cosmetic only. Reuse the same freshness and trust checks as Member.
function F.ChatRank(g, name)
  local member
  if BT.SameGuild(g, BT.GuildName()) then
    member = BT.roster[name]
  elseif BT.IsSisterGuild(g) then
    local r = sisterRoster(g)
    member = r and r.members[bst() and name or BT.Short(name)]
  end
  if type(member) == "table" then return member.rank, member.rankIndex end
end

-- on that ship's roster when it is known
-- the other guild's shared roster: name -> member (online, class...), or nil
function F.SisterMembers(g) local r = sisterRoster(g); return r and r.members or nil end

function F.Member(g, name)
  if BT.SameGuild(g, BT.GuildName()) then return BT.roster[name] ~= nil end
  local r = sisterRoster(g)
  if not r then return nil end                            -- (can't tell yet)
  return r.members[bst() and name or BT.Short(name)] ~= nil
end

-- ---------------------------------------------------------------------------
--  Someone left: a new channel. Each officer's addon remembers who was in its
--  guild while the current channel was in use; when one of them is no longer
--  on the roster, ONE officer replaces the channel: the online officer with a
--  version that does this whose name sorts first (as the chat relay is
--  chosen). It goes to the guild (FK) and by whisper to the other ship's
--  signed officers who are online; the rest get it as usual (FKQ at login, an
--  officers' hello). If nobody can do it now, the next officer who logs in
--  does (the mark is kept in the saved data). After 10 minutes with the mark
--  still there, any officer does it.
-- ---------------------------------------------------------------------------
local ROTATE_MIN = "1.3.0-beta4"      -- the first version that replaces the channel when someone leaves
local ROTATE_ANYONE = 600
local LOCAL_PAIR_AFTER, SOLO_AFTER = 600, 1800
local ROTATE_WAIT_MAX = 24 * 3600     -- the other ship never reachable: replaced anyway after a day
local TOUCH_FOR = 300                 -- an officer of the other ship heard this recently = reachable
local loginAt = 0

local function canRotate(name)
  if BT.IsMe(name) then return true end
  if bst() then return BT.Network and BT.Network.CompanyCapable and BT.Network.CompanyCapable(name) or false end
  local v = (BT.db.versions or {})[BT.Short(name)]
  return v ~= nil and BT.HasAddon(name) and BT.Comms.VersionAtLeast(v, ROTATE_MIN)
end

function F.Rotator()
  local best
  for name, m in pairs(BT.roster or {}) do
    if (m.online or BT.IsMe(name)) and BT.IsOfficerName(name) and canRotate(name) and (not best or name < best) then best = name end
  end
  return best
end

-- the other ship's signed officers that its roster shows online
local sisterOfficersOnline
function F.SisterOfficersOnline() return sisterOfficersOnline and sisterOfficersOnline() or {} end
function sisterOfficersOnline()
  local out = {}
  for _, g in ipairs(BT.Crew and BT.Crew.SisterGuilds() or {}) do
    local r = sisterRoster(g)
    local fresh = r and BT.Crew.FRESH and (BT.Now() - (r.t or 0)) <= BT.Crew.FRESH
    for _, n in ipairs(BT.Officers and BT.Officers.NamesOf and BT.Officers.NamesOf(g) or {}) do
      local m = fresh and r.members[BT.Short(n)]
      if m and m.online then out[#out + 1] = n end
    end
  end
  return out
end

F.SisterOfficersOnline = sisterOfficersOnline

function F.Rotate()
  if not canDistribute() then return false end
  local d = data()
  if not d or not d.due or not BT.RealOfficerSelf() or not BT.HasSisterGuild() then return false end
  local rnd = BT.Network.RandomString
  store("BBGF" .. rnd(9), rnd(14), math.max(BT.Now(), (d.rev or 0) + 1), BT.me)
  broadcast()
  local nd = data()
  -- the other ship's officers: those I was just in touch with, and those its roster shows online
  local sent = {}
  local touch = BT.Officers and BT.Officers.SisterInTouch and BT.Officers.SisterInTouch(TOUCH_FOR) or {}
  for _, list in ipairs({ touch, sisterOfficersOnline() }) do
    for _, n in ipairs(list) do
      local k = BT.WhisperTarget(n)
      if not sent[k:lower()] then
        sent[k:lower()] = true
        if bst() then F.Probe(n)
        elseif altGuild() or access("The Tide Rises",n)==true then BT.Comms.Paced(k, 1, "FK", nd.rev, nd.name, nd.pw, F.LeaversText()) end
      end
    end
  end
  if not bst() then BT.Print(L.fleet_rotated) end
  return true
end

-- Replace the channel only when the new one can reach the OTHER ship right
-- away: an officer of theirs was in touch lately. Else the two ships would be
-- left on different channels until two officers happen to meet. Waiting, the
-- officer says hello (the other ship's officers online answer it), and looks
-- again in a couple of minutes; after a day it is replaced anyway.
-- The local officer counts as one. Remote presence must come from recent
-- contact with a signed officer, not a cached roster or a claimed rank.
local function pairReady(age)
  if age >= SOLO_AFTER then return true end
  if #BT.Officers.SisterInTouch(75) > 0 then return true end
  if age >= LOCAL_PAIR_AFTER then
    for name,m in pairs(BT.roster) do
      if m.online and not BT.IsMe(name) and BT.IsOfficerName(name) and canRotate(name) then return true end
    end
  end
  return false
end

local waitingTimer = false
local function maybeRotate()
  local d = data()
  if not d or not BT.RealOfficerSelf() or not BT.HasSisterGuild() then return end
  if bst() and not d.due and d.rotationRequested then
    local age=BT.Now()-d.rotationRequested
    if not pairReady(age) then return end
    local elected=F.Rotator()
    -- Do not let a peer that missed the departure block the deadline.
    if elected and not BT.IsMe(elected) and age<SOLO_AFTER then return end
    if age>=SOLO_AFTER then d.due=d.rotationRequested end
    d.due=d.due or BT.Now()
  end
  if not d.due then return end
  local best = F.Rotator()
  if not (best == nil or BT.IsMe(best) or BT.Now() - d.due >= ROTATE_ANYONE) then return end
  if bst() then F.Rotate();return end
  local touch = BT.Officers and BT.Officers.SisterInTouch and BT.Officers.SisterInTouch(TOUCH_FOR) or {}
  -- Require recent verified contact with EVERY linked guild, not merely one.
  -- The existing deadline still prevents an offline guild blocking rotation forever.
  local reached = {}
  for _, n in ipairs(touch) do
    local g = BT.Officers.CompanyOfficerGuild(n)
    local cfg = g and BT.GuildCfgByName(g)
    if cfg then reached[cfg.key] = true end
  end
  local allReached = true
  for _, g in ipairs(BT.Crew.SisterGuilds()) do
    local cfg = BT.GuildCfgByName(g)
    if not cfg or not reached[cfg.key] then allReached = false; break end
  end
  if not allReached and BT.Now() - d.due < ROTATE_WAIT_MAX then
    d.waitingOther = true
    if BT.Ledger and BT.Ledger.Hello then pcall(BT.Ledger.Hello) end
    if not waitingTimer then
      waitingTimer = true
      BT.After(150, function() waitingTimer = false; maybeRotate() end)
    end
    return
  end
  d.waitingOther = nil
  F.Rotate()
end
F.MaybeRotate = maybeRotate

-- a replacement waiting for an officer of the other ship (/bt bridge, /bt fleet)
function F.WaitingOther() local d = data(); return d ~= nil and d.due ~= nil and d.waitingOther == true end

-- who is on my guild's roster now (nil while the roster is not loaded: no Guild Master in it)
local function rosterSet()
  local set, master = {}, false
  local secure=bst()
  local limit=secure and BT.OfficerLimit and BT.OfficerLimit()
  for name, m in pairs(BT.roster or {}) do
    -- Old saves use true for everyone. Only an observed non-officer rank
    -- qualifies for a delayed change.
    set[name] = secure and type(m.rankIndex)=="number" and m.rankIndex>=0
      and ((limit and m.rankIndex>limit) or (not limit and not BT.IsOfficerName(name))) and "member" or true
    if m.rankIndex == 0 then master = true end
  end
  if not master then return nil end
  return set
end

-- Could whoever left hold the Fleet channel? Only the addon ever receives
-- it, so: someone my guild ever heard with the addon - and who did not just
-- move to the other ship (still in the Fleet: the other ship's roster shows them).
function F.HeldChannel(name)
  if bst() then return true end -- do not assume an absent addon version means no credentials
  local s = BT.Short(name)
  if not (BT.db.versions or {})[s] then return false end
  for _, g in ipairs(BT.Crew and BT.Crew.SisterGuilds and BT.Crew.SisterGuilds() or {}) do
    if F.Member(g, s) then return false end
  end
  return true
end

-- Only an explicit recent voluntary leave can delay a rotation. Missing
-- events (including offline departures), kicks and unknown ranks fail closed.
local voluntary = {}
local scheduledRotation
local function scheduleRotation(d)
  if scheduledRotation==d then return end
  scheduledRotation=d
  BT.After(3,function()
    if scheduledRotation~=d then return end
    scheduledRotation=nil
    if data()==d then maybeRotate() end
  end)
end
BT.On("CHAT_MSG_SYSTEM",function(_,msg)
  local fmt=ERR_GUILD_LEAVE_S
  if not bst() or type(fmt)~="string" or type(msg)~="string" or (issecretvalue and issecretvalue(msg)) then return end
  local pattern=fmt:gsub("%%1%$s","%%s"):gsub("([%(%)%.%+%-%*%?%[%]%^%$])","%%%1"):gsub("%%s","(.+)")
  local name=msg:match("^"..pattern.."$")
  if not name then return end
  name=name:match("|Hplayer:([^:|]+)") or name
  local key=BT.Short(name)
  local entry={at=GetTime(),guild=BT.GuildName()}
  voluntary[key]=entry
  BT.After(30,function() if voluntary[key]==entry then voluntary[key]=nil end end)
end)

function F.CheckCrew()
  local d, g = data(), BT.GuildName()
  if not d or not d.name or not g or not BT.HasSisterGuild() or not BT.InGuild() then return end
  local now = rosterSet()
  if not now then return end
  d.seen = d.seen or {}
  local key = g:lower()
  local seen = d.seen[key]
  if seen then
    for name,role in pairs(seen) do
      if not now[name] and F.HeldChannel(name) then
        d.leavers = d.leavers or {}
        d.leavers[BT.Short(name):lower()] = BT.Now()
        local event=voluntary[name]
        voluntary[name]=nil
        if bst() and role=="member" and event and event.guild==g and GetTime()-event.at<=30 then
          d.rotationRequested=d.rotationRequested or BT.Now()
        else
          d.due=d.due or BT.Now()
        end
      end
    end
  end
  d.seen[key] = now                                 -- (newcomers count from now on)
  if bst() and d.rotationRequested and not d.due and BT.RealOfficerSelf() then
    if not d.rotationNotified and not pairReady(BT.Now()-d.rotationRequested) then
      d.rotationNotified=true
      BT.Print(L.fleet_rotation_pending)
    end
    scheduleRotation(d)
  end
  -- (just logged in: first let FKQ bring a channel someone else already replaced)
  if d.due then
    if bst() then
      F.Join()
      F.ChatNotice(false)
      if not BT.RealOfficerSelf() then
        waiting=true
        F.Ask()
      end
    end
    BT.After(bst() and (2+math.random()*6) or math.max(2+math.random()*6,loginAt+60-GetTime()),maybeRotate)
  end
end

-- A missing snapshot suspends access without treating a transient outage
-- as revocation. Never rotate on another player's report.
-- Only warn a local officer about a recognizable copy actually seen in
-- guild chat. A quotation cannot trigger a rotation or revoke anyone.
function F.CheckPublicCopy(who,text)
  if not BT.roster[who] or not BT.RealOfficerSelf() or not altGuild()
    or not BT.Network.IsRelayCopy(text,who) or not BT.Network.LooksBridged(text) then return end
  if not BT.Links.PublicCopyAllowed() and Sec.Allow("fleet_public_copy","me",300) then
    BT.Print(BT.Lf("fleet_public_copy",who))
  end
end

local lastReview, lastWarning
function F.ReviewAccess()
  if not BT.db or not BT.HasSisterGuild() then return end
  local current=access(BT.GuildName(),BT.me)
  local previous=lastReview
  lastReview=current==true
  if previous~=lastReview and type(BT.WhisperLink)=="table" and BT.WhisperLink.AccessChanged then
    BT.WhisperLink.AccessChanged()
  end
  if not current then
    request=nil
    F.Join()
    return
  end
  if previous==false then
    F.Join()
    F.Ask(true)
    if BT.RealOfficerSelf() then F.Discover() end
  end
  local d=data()
  if not d or not d.name or not BT.RealOfficerSelf() or not BT.Links or not BT.Links.ChatAudit then return end
  local rows,status=BT.Links.ChatAudit(false,true)
  if status~="blocked" or lastWarning==d then return end
  for _,row in ipairs(rows) do
    if not d.private or (d.issued and d.issued[row.short]) then
      lastWarning=d
      BT.Print(L.fleet_access_review)
      return
    end
  end
end

local crewCheckPending, rosterCheckPending = false, false
BT.On("GUILD_ROSTER_UPDATE", function()
  if not crewCheckPending then
    crewCheckPending = true
    BT.After(4, function() crewCheckPending=false; F.ReviewAccess(); F.CheckCrew() end,"Company.CheckCrew")
  end
  if not rosterCheckPending then
    rosterCheckPending = true
    BT.After(5, function() rosterCheckPending=false; F.RosterChanged() end)
  end
end)

-- ---------------------------------------------------------------------------
--  A member whose officers are offline. Only an officer of my guild hands the
--  channel out (FK on the guild channel), so after a replacement a member who
--  was offline holds the old one until an officer answers their request:
--    * ask at login, and again when an officer of my guild comes online
--      (at most every 3 minutes) - not only once;
--    * guildmates who hold a newer channel say so (FKS) - only that: the
--      details still come from an officer, never from a guildmate;
--    * no answer: one line says the shared chat may be out of date, and
--      another when an officer's channel arrives.
-- ---------------------------------------------------------------------------
local ANSWERS_MIN = "1.3.0-beta3"        -- (the first version whose officers answer FKQ)
local fksHeard = {}                      -- asker -> when a guildmate already said it

local function officerOnline(answering)
  for name, m in pairs(BT.roster or {}) do
    if m.online and not BT.IsMe(name) and BT.IsOfficerName(name) then
      if not answering then return true end
      if bst() then
        if BT.Network and BT.Network.CompanyCapable and BT.Network.CompanyCapable(name) then return true end
      else
        local v = (BT.db.versions or {})[BT.Short(name)]
        if v and BT.HasAddon(name) and BT.Comms.VersionAtLeast(v, ANSWERS_MIN) then return true end
      end
    end
  end
  return false
end

function F.Ask(manual)
  if not admitted() then return false end
  if not BT.db or not BT.HasSisterGuild() or not BT.InGuild() then return false end
  local guild = BT.GuildName()
  if not guild or not Sec.Allow(manual and "fleet_ask_manual" or "fleet_ask", guild .. ":" .. guildEpoch, manual and 30 or 180) then return false end
  local d = data()
  local asked, epoch = GetTime(), guildEpoch
  askedAt, newerSeen = asked, false
  if bst() then
    local domain,p=trustContext()
    if not domain then return false end
    if (BT.db.privateFleet and BT.db.privateFleet[domain]) or altGuild() then
      askPrivate(domain,p)
    else
      BT.Comms.Broadcast("FQ2",domain,p,(d and d.rev) or 0,(d and d.name) and tag(d.name) or nil)
    end
  else
    BT.Comms.Broadcast("FKQ",(d and d.rev) or 0,(d and d.name) and tag(d.name) or nil)
  end
  BT.After(30, function()
    if guildEpoch ~= epoch or BT.GuildName() ~= guild or askedAt ~= asked or fkSeen >= asked or BT.RealOfficerSelf() then return end
    waiting = true                                          -- (ask again when an officer comes online)
    if F.AskOtherShip then F.AskOtherShip() end              -- (and the other ship's officers meanwhile)
    if not retrying then                                    -- (and every 5 minutes or so meanwhile)
      retrying = true
      local function again()
        if not waiting then retrying = false return end
        F.Ask()
        if F.AskOtherShip then F.AskOtherShip() end
        BT.After(300 + math.random() * 60, again)
      end
      BT.After(300 + math.random() * 60, again)
    end
    if warned or disconnected then return end
    if newerSeen then
      warned = true
      BT.Print(L.fleet_stale_known)
    elseif not officerOnline() and not (heardAt and heardAt >= loginAt) then
      warned = true
      BT.Print(L.fleet_stale_maybe)
    end
  end)
  return true
end

-- an officer's channel arrived
function F.Updated()
  waiting = false
  if disconnected then return end
  if warned then warned = false; BT.Print(L.fleet_back) end
end

function F.Waiting() return waiting end

function F.RosterChanged()
  if waiting and not BT.RealOfficerSelf() and officerOnline(true) then F.Ask() end
end

-- a guildmate asked: if I hold a newer channel (from an officer: the only
-- kind there is), say so - once per asker, unless an officer or another
-- guildmate already answered
function F.Signal(asker, rev)
  local d = data()
  if not d or not d.name or BT.IsMe(asker) then return end
  rev = wholeRev(rev) or 0
  if (d.rev or 0) <= rev then return end
  local asked, guild, epoch, secure = GetTime(), BT.GuildName(), guildEpoch, bst()
  BT.After(3 + math.random() * 9, function()
    if guildEpoch ~= epoch or BT.GuildName() ~= guild or bst() ~= secure or data() ~= d or not BT.roster[asker] then return end
    if fkSeen >= asked or (fksHeard[asker] or -1e9) >= asked then return end
    if not Sec.Allow("fleet_fks", asker, 600) or not Sec.Allow("fleet_fks_me", "me", 20) then return end
    if bst() then
      local domain,p=trustContext()
      if domain and data()==d then BT.Comms.Broadcast("FS2",domain,p,d.rev,asker) end
    else BT.Comms.Broadcast("FKS",d.rev,asker) end
  end)
end

local function receiveSignal(sender,dist,rev,asker)
  if dist ~= "GUILD" or not BT.roster[sender] or BT.IsMe(sender) then return end
  if type(asker) == "string" then fksHeard[asker] = GetTime() end
  if not askedAt or not BT.IsMe(asker or "") then return end
  rev = wholeRev(rev)
  local d = data()
  if rev and rev > ((d and d.rev) or 0) and rev <= BT.Now() + 300 then newerSeen = true end
end
BT.Comms.On("FKS",function(sender,dist,gk,rev,asker) if not bst() then receiveSignal(sender,dist,rev,asker) end end)
BT.Comms.On("FS2",function(sender,dist,gk,domain,p,rev,asker)
  if contextMatches(domain,p) then receiveSignal(sender,dist,rev,asker) end
end)

-- ---------------------------------------------------------------------------
--  Lifecycle: join; ask my guild for it; a Blacktide officer makes one when
--  the Fleet has none after a while
-- ---------------------------------------------------------------------------
BT.On("PLAYER_LOGIN", function()
  loginAt = GetTime()
  lastGuild = BT.GuildName()
  if type(BT.Links)=="table" and BT.Links.OnChange then
    local scheduled
    BT.Links.OnChange(function()
      if scheduled then return end
      scheduled=true
      BT.After(1,function() scheduled=false; F.ReviewAccess() end)
    end)
  end
  local epoch = guildEpoch
  BT.After(9, F.Join)
  BT.After(22, function() if epoch == guildEpoch then F.Ask() end end)
  BT.After(35,F.Discover)
  BT.After(95, function()
    if not BT.db or data() or not BT.HasSisterGuild() or not BT.RealOfficerSelf() then return end
    if BT.Links and BT.Links.IsAltGuild(BT.GuildName()) then return end     -- (the main guild's officers make it)
    F.New()
  end)
end)
BT.On("PLAYER_GUILD_UPDATE", function()
  local guild = BT.GuildName()
  if guild ~= lastGuild then
    lastGuild = guild
    lastReview,request,lastWarning=nil,nil,nil
    guildEpoch = guildEpoch + 1
    disconnected = false
    voluntary = {}
    askedAt, waiting, warned, newerSeen = nil, false, false, false
    fkSeen, mineSeen = -math.huge, -math.huge
    BT.After(3, F.Join) -- also leave when membership no longer permits the channel
    local epoch = guildEpoch
    if guild then
      BT.After(22, function()
        if epoch == guildEpoch and BT.GuildName() == guild then F.Ask() end
      end)
    end
  elseif not F.Id() then BT.After(3, F.Join) end
end)
-- not in the channel (a try that didn't take): try again now and then (TryJoin waits longer each time)
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(60,function()
  if bst() then
    F.ReviewAccess()
    F.Join() -- also leaves a stale generation when policy expires
    if trustContext() then
      F.Discover()
      local current=data()
      if current and (current.rotationRequested or current.due) then maybeRotate() end
      if not data() or not data().name then
        F.Ask()
        if not data() and BT.RealOfficerSelf() and BT.GuildCfgByName(BT.GuildName()).key=="blacktide"
          and BT.IsMe(F.Rotator()) then F.New() end
      end
    end
  elseif BT.db and data() and not F.Id() then F.Join() end
end) end

local ADDON, BT = ...

-- ============================================================================
--  The officers' ledger (1.3): one bank history for the officers, whoever
--  opened the bank, for BOTH banks of the company; and Top donors for
--  everybody.
--
--  WHO: an entry is accepted only from an officer -
--    * of my guild: the game's roster says so (never what a message says);
--    * of my company's other guild: the signed officers list (Officers.lua),
--      since my client cannot see that guild's ranks.
--  Only officers ask and only officers answer. Entries travel ONE TO ONE
--  (whisper): never on the guild channel (every member's addon reads it) nor
--  on the Armada channel (other guilds read it).
--
--  HOW (both sides end with what either had):
--    1. An officer says "I'm here" (LH: no data) on the guild channel and,
--       in a company, on the Armada channel.
--    2. Every officer who hears it whispers back a summary of each bank:
--       entries per week (LS).
--    3. The first one answers with what the other lacks (LD) and its own
--       summary; the other then sends what the first lacks.
--  Entries are checked one by one and merged like a read of the game's log
--  (the same entry seen by two officers stays one).
--
--  TOP DONORS: names and totals only (decided by the officers: a bragging
--  table). Officers publish it on the guild channel (TD); members accept it
--  only from a sender the roster shows as an officer, and ask for it (TQ).
--
--    LH                                  (guild / Armada channel)
--    LS  reply bank part total weeks     (whisper)  weeks: "m2970=12,i2970=3"
--    LD  bank log entries                (whisper)  entries ";"-separated
--    TD  rev days part total rows        (guild)    rows: "name:gold:items,..."
--    TQ  rev                             (guild)
-- ============================================================================
local Lg = {}
BT.Ledger = Lg
local Sec = BT.Security
local K = BT.Bank

local WEEK, HOUR = 604800, 3600
local PAYLOAD = 190                 -- characters of data per message
local MAX_SEND = 600                -- entries to one officer in one exchange (the rest next time)
local TOP = 20                      -- names in each Top donors list

local KINDS = {
  money = { deposit = true, withdraw = true, repair = true, withdrawForTab = true, buyTab = true, depositSummary = true },
  items = { deposit = true, withdraw = true, move = true },
}
local LOGS = { m = "money", i = "items" }

local stats = { got = 0, sent = 0, peers = {}, last = nil }

-- ---------------------------------------------------------------------------
--  Who may take part
-- ---------------------------------------------------------------------------
local function iAmOfficer() return BT.RealOfficerSelf() end

-- the guild of a company officer (my roster / the signed list), else nil
-- (Officers.lua: the roster for my guild, the signed list for the other one)
function Lg.OfficerGuildOf(name) return BT.Officers.CompanyOfficerGuild(name) end

local function target(name) return BT.WhisperTarget(name) end

-- the bank ledger goes last in the officers' paced queue (Comms.Paced)
local function queue(to, kind, ...) BT.Comms.Paced(to, 3, kind, ...) end

-- ---------------------------------------------------------------------------
--  Summaries: entries per week, per log
-- ---------------------------------------------------------------------------
-- entries per week; older than 20 days, per 30 days: an old entry only has an
-- approximate date ("3 months ago"), so two PCs put it in different weeks and
-- the same weeks were re-sent at every meeting
local MONTH, RECENT = 30 * 86400, 20 * 86400
local function weekKey(log, t, now)
  t = t or 0
  if (now or BT.Now()) - t > RECENT then return (log == "money" and "M" or "I") .. math.floor(t / MONTH) end
  return (log == "money" and "m" or "i") .. math.floor(t / WEEK)
end

local function summary(bank)
  local w = {}
  local d = K.Data(bank)
  if d then
    for _, log in ipairs({ "money", "items" }) do
      for _, r in ipairs(d[log] or {}) do
        local k = weekKey(log, r.t)
        w[k] = (w[k] or 0) + 1
      end
    end
  end
  return w
end

-- pieces of at most PAYLOAD characters joined by sep
local function pack(tokens, sep)
  local chunks, cur = {}, ""
  for _, t in ipairs(tokens) do
    if cur ~= "" and #cur + #t + 1 > PAYLOAD then chunks[#chunks + 1] = cur; cur = "" end
    cur = (cur == "") and t or (cur .. sep .. t)
  end
  if cur ~= "" or #chunks == 0 then chunks[#chunks + 1] = cur end
  return chunks
end

local function sendSummary(to, bank, reply)
  local tokens = {}
  for k, n in pairs(summary(bank)) do tokens[#tokens + 1] = k .. "=" .. n end
  table.sort(tokens)
  local chunks = pack(tokens, ",")
  for i, c in ipairs(chunks) do queue(to, "LS", reply, bank, i, #chunks, c) end
end

-- ---------------------------------------------------------------------------
--  Entries on the wire
--    money: hour,kind,who,amount,reader      items: hour,kind,who,itemID,count,tab,reader
--    reader: the officer whose client read it from the game's log (kept as it
--    travels: who passed it on is "by", who read it is "src")
-- ---------------------------------------------------------------------------
local function okName(s) return type(s) == "string" and #s >= 1 and #s <= 40 and not s:find("[%c,;=:|%^]") end

local function encode(log, r)
  if not okName(r.who) then return nil end
  local h = math.floor((r.t or 0) / HOUR)
  local src = okName(r.src) and r.src or ""
  if log == "money" then return h .. "," .. r.k .. "," .. r.who .. "," .. math.floor(r.amt or 0) .. "," .. src end
  local id = type(r.item) == "string" and r.item:match("item:(%d+)")
  if not id then return nil end
  return h .. "," .. r.k .. "," .. r.who .. "," .. id .. "," .. math.floor(r.cnt or 1) .. "," .. math.floor(r.tab or 1) .. "," .. src
end

local function int(s, lo, hi)
  local n = tonumber(s)
  if not n or n ~= math.floor(n) or n < lo or n > hi then return nil end
  return n
end

-- one entry from the wire, checked field by field (nil when anything is off)
local function decode(log, s, by)
  local f = {}
  for p in (s .. ","):gmatch("([^,]*),") do f[#f + 1] = p end
  local now = BT.Now()
  local h = int(f[1], 0, math.floor(now / HOUR))            -- (never a date ahead of now)
  if not h or h * HOUR < now - 3 * 365 * 86400 then return nil end
  local k, who = f[2], f[3]
  if not KINDS[log][k] or not okName(who) then return nil end
  local t = h * HOUR
  if log == "money" then
    if #f ~= 4 and #f ~= 5 then return nil end
    local amt = int(f[4], 0, 1e13)
    if not amt then return nil end
    local src = (f[5] and f[5] ~= "" and okName(f[5])) and f[5] or nil
    return { t = t, age = now - t, k = k, who = who, amt = amt, by = by, src = src, sig = k .. "|" .. who .. "|" .. amt }
  end
  if #f ~= 6 and #f ~= 7 then return nil end
  local isrc = (f[7] and f[7] ~= "" and okName(f[7])) and f[7] or nil
  local id, cnt, tab = int(f[4], 1, 1e8), int(f[5], 1, 100000), int(f[6], 1, 20)
  if not id or not cnt or not tab then return nil end
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local ok, _, link = pcall(get, id)
  return { t = t, age = now - t, k = k, who = who, item = (ok and type(link) == "string") and link or ("item:" .. id),
           cnt = cnt, tab = tab, by = by, src = isrc, sig = k .. "|" .. who .. "|" .. id .. "|" .. cnt .. "|" .. tab }
end
Lg.Decode, Lg.Encode = decode, encode     -- (tests)

-- what they lack: every entry of a week where I have more than they do
local function sendMissing(to, bank, theirs)
  local d = K.Data(bank)
  if not d then return end
  if BT.Comms.PacedTo(to, "LD", bank) > 0 then return end        -- (the last ones for them are still on their way)
  local mine = summary(bank)
  local n = 0
  for _, log in ipairs({ "money", "items" }) do
    local tokens = {}
    for _, r in ipairs(d[log] or {}) do
      local wk = weekKey(log, r.t)
      if (mine[wk] or 0) > (theirs[wk] or 0) and n < MAX_SEND then
        local e = encode(log, r)
        if e then tokens[#tokens + 1] = e; n = n + 1 end
      end
    end
    if #tokens > 0 then
      for _, c in ipairs(pack(tokens, ";")) do queue(to, "LD", bank, log == "money" and "m" or "i", c) end
    end
  end
  stats.sent = stats.sent + n
end

-- ---------------------------------------------------------------------------
--  Receiving
-- ---------------------------------------------------------------------------
-- Reconcile content, including multiplicity, rather than only period totals.
-- The canonical fingerprint excludes observer/provenance fields.
-- One bounded cooperative worker for all peers, with per-period exact-content
-- hash reuse. No synchronous SHA over a large bank in a receive callback.
local jobs, pending, active, scheduled = {}, {}, nil, false
local cache, cursors = {}, {}
local function authorized(j)
  return iAmOfficer() and BT.SameGuild(BT.GuildName(),j.guild)
    and K.IsCompanyBank(j.bank) and BT.SameGuild(Lg.OfficerGuildOf(j.sender),j.peerGuild)
    and BT.Officers.Expected(j.sender)
end
local function checkpoint() coroutine.yield() end
local function grouped(bank, now)
  local buckets={}
  local d=K.Data(bank)
  local n=0
  for _,log in ipairs({"money","items"}) do
    for _,r in ipairs(d and d[log] or {}) do
      local wire=encode(log,r)
      if wire then
        local canonical=wire:gsub(",[^,]*$","")
        local wk=weekKey(log,r.t,now)
        local b=buckets[wk] or {};buckets[wk]=b
        local item=b[canonical]
        if item then item.n=item.n+1
        else b[canonical]={n=1,wire=wire,log=log} end
      end
      n=n+1
      if n%100==0 then checkpoint() end
    end
  end
  local hashes, nextCache={},{}
  local key=bank:lower()
  local old=cache[key] or {}
  for wk,b in pairs(buckets) do
    local keys={}
    for k,v in pairs(b) do
      keys[#keys+1]=k..":"..v.n
      if #keys%100==0 then checkpoint() end
    end
    table.sort(keys)
    local canonical=table.concat(keys,";")
    local previous=old[wk]
    local hash=previous and previous.text==canonical and previous.hash
    if not hash then hash=Sec.SHA256(canonical,checkpoint) end
    hashes[wk]=hash
    nextCache[wk]={text=canonical,hash=hash}
    checkpoint()
  end
  return buckets,hashes,nextCache
end
local function summary2(to,bank,reply,hashes)
  local tokens={}
  for k,h in pairs(hashes) do tokens[#tokens+1]=k.."="..h end
  table.sort(tokens)
  local chunks=pack(tokens,",")
  for i,c in ipairs(chunks) do queue(to,"LS2",reply,bank,i,#chunks,c) end
end
local function missingRows(buckets,hashes,theirs)
  local rows={}
  for wk,b in pairs(buckets) do
    if hashes[wk]~=theirs[wk] then
      for k,v in pairs(b) do
        rows[#rows+1]={key=wk..":"..k,v=v}
        if #rows%100==0 then checkpoint() end
      end
    end
  end
  table.sort(rows,function(a,b) return a.key<b.key end)
  return rows
end
local function sendRows(to,bank,rows)
  if #rows==0 or BT.Comms.PacedTo(to,"LD2",bank)>0 then return end
  local id=to.."|"..bank
  local cursor=cursors[id] or 0
  if cursor>=#rows then cursor=0 end
  local last=math.min(cursor+MAX_SEND,#rows)
  for i=cursor+1,last do
    local v=rows[i].v
    queue(to,"LD2",bank,v.log=="money" and "m" or "i",v.n,v.wire)
  end
  cursors[id]=last<#rows and last or nil
  stats.sent=stats.sent+last-cursor
end
local function work(j)
  local buckets,hashes,nextCache=grouped(j.bank,j.now)
  local rows=j.theirs and missingRows(buckets,hashes,j.theirs)
  return {rows=rows,hashes=hashes,cache=nextCache}
end
local function schedule()
  if scheduled then return end
  scheduled=true
  BT.After(0.01,function()
    scheduled=false
    if not active then
      active=table.remove(jobs,1)
      if active then
        active.data,active.rev=K.Revision(active.bank)
        active.now=BT.Now()
        active.co=coroutine.create(work)
      end
    end
    local j=active
    if j then
      local d,rev=K.Revision(j.bank)
      if not authorized(j) or GetTime()-j.at>180 then
        pending[j.key]=nil;active=nil
      elseif d~=j.data or rev~=j.rev then
        -- No mixed snapshot: restart at most twice, then let the next hello retry.
        j.retries=(j.retries or 0)+1
        active=nil
        if j.retries<=2 then jobs[#jobs+1]=j else pending[j.key]=nil end
      else
        local ok,result=coroutine.resume(j.co,j)
        if not ok then
          pending[j.key]=nil;active=nil
          BT.Err("ledger snapshot",result)
        elseif coroutine.status(j.co)=="dead" then
          pending[j.key]=nil;active=nil
          if authorized(j) then
            cache[j.bank:lower()]=result.cache
            local to=target(j.sender)
            if result.rows then sendRows(to,j.bank,result.rows) end
            if j.reply then summary2(to,j.bank,j.reply,result.hashes) end
          end
        end
      end
    end
    if active or #jobs>0 then schedule() end
  end)
end
local function submit(sender,bank,reply,theirs)
  local peerGuild=Lg.OfficerGuildOf(sender)
  if not peerGuild or #jobs>=20 then return end
  local key=sender.."|"..bank:lower().."|"..(theirs and "receive" or "hello")
  if pending[key] then return end
  local j={key=key,sender=sender,bank=bank,reply=reply,theirs=theirs,
    guild=BT.GuildName(),peerGuild=peerGuild,at=GetTime()}
  if not authorized(j) then return end
  pending[key]=true;jobs[#jobs+1]=j;schedule()
end
local ls2Buf,ld2Quota={},{}
local function bstLedger() return type(BT.Trust)=="table" and BT.Trust.Enabled() end
BT.Comms.On("LS2",function(sender,dist,gk,reply,bank,part,total,payload)
  if dist~="WHISPER" or not iAmOfficer() or not Lg.OfficerGuildOf(sender)
    or not BT.Officers.Expected(sender) or not K.IsCompanyBank(bank)
    or (reply~="0" and reply~="1") or type(payload)~="string" or #payload>PAYLOAD then return end
  part,total=int(part,1,120),int(total,1,120)
  if not part or not total or part>total then return end
  local key=sender.."|"..bank:lower().."|"..reply
  local b=ls2Buf[key]
  if not b or GetTime()-b.t>120 then
    b={parts={},n=0,total=total,t=GetTime()};ls2Buf[key]=b;Sec.Cap(ls2Buf,20,"t")
  end
  if b.total~=total or b.parts[part] then return end
  b.parts[part]=payload;b.n=b.n+1
  if b.n~=total then return end
  ls2Buf[key]=nil
  if not Sec.Budget("ledger_ls2:"..sender,8,600) then return end
  local theirs={}
  for k,h in table.concat(b.parts,","):gmatch("([miMI]%d+)=([0-9a-f]+)") do
    if #h==64 then theirs[k]=h end
  end
  stats.peers[sender]=GetTime()
  submit(sender,bank,reply=="0" and "1" or nil,theirs)
end)
BT.Comms.On("LD2",function(sender,dist,gk,bank,log,count,payload)
  if dist~="WHISPER" or not iAmOfficer() or not Lg.OfficerGuildOf(sender)
    or not BT.Officers.Expected(sender) or not K.IsCompanyBank(bank)
    or type(payload)~="string" or #payload>PAYLOAD then return end
  log=LOGS[log or ""];count=int(count,1,3000)
  if not log or not count or not Sec.Budget("ledger_ld2:"..sender,1500,600) then return end
  local e=decode(log,payload,BT.Short(sender))
  if not e then return end
  local q=ld2Quota[sender]
  if not q or GetTime()-q.t>=600 then
    q={t=GetTime(),n=0};ld2Quota[sender]=q;Sec.Cap(ld2Quota,100,"t")
  end
  local added=K.MergeCount(bank,log,e,count,6000-q.n)
  q.n=q.n+added
  stats.got,stats.last=stats.got+added,BT.Now()
  if added>0 then Lg.BoardDirty() end
end)

local function hello()
  if not iAmOfficer() or not BT.db then return end
  if not Sec.Allow("ledger_hello", "me", 60) then return end
  BT.Officers.SaidHello()                          -- (officers answering it may whisper me now)
  BT.Comms.Broadcast("LH","2")
  -- the rest of the Fleet: on the Fleet channel AND the Armada channel (no data
  -- in LH - it is how officers of two ships meet and pass the Fleet channel
  -- on, Fleet.OfficerMet). Both, always: after a replacement one ship missed,
  -- the two hold different Fleet channels and would never hear each other there.
  if BT.HasSisterGuild() then
    BT.Comms.Fleet("LH","2")
    BT.Comms.Community("LH","2")
  end
end
Lg.Hello = hello

BT.Comms.On("LH", function(sender, dist, gk, capability)
  if not iAmOfficer() then return end
  local g = Lg.OfficerGuildOf(sender)
  if not g then return end
  if dist == "GUILD" then
    if not BT.SameGuild(g, BT.GuildName()) then return end
  elseif dist == "CHANNEL" then
    local ch = BT.Comms.fromChannel
    if (ch ~= "community" and ch ~= "fleet") or not BT.SameGuild(g, BT.Comms.fromGuild) then return end
  else
    return
  end
  BT.Officers.Met(sender)                          -- (its whispers are expected now)
  if not Sec.Allow("ledger_peer", sender, 300) then return end
  BT.After(1 + math.random() * 5, function()
    if not iAmOfficer() or not BT.SameGuild(Lg.OfficerGuildOf(sender),g) then return end
    for _, bank in ipairs(K.CompanyBanks()) do
      if capability=="2" then submit(sender,bank,"0")
      elseif not bstLedger() then sendSummary(target(sender),bank,"0") end
    end
    -- officers of the two guilds also swap the main / alt claims they heard (Links.lua)
    if not BT.SameGuild(g, BT.GuildName()) and BT.Links then BT.Links.OfficerMet(target(sender)) end
    -- and their guilds' rosters, for the company crew list (Crew.lua)
    if not BT.SameGuild(g, BT.GuildName()) and BT.Crew then BT.Crew.OfficerMet(target(sender)) end
    -- and the Fleet channel itself (Company.lua)
    if not BT.SameGuild(g, BT.GuildName()) and BT.Fleet then BT.Fleet.OfficerMet(target(sender)) end
  end)
end)

local lsBuf = {}
BT.Comms.On("LS", function(sender, dist, gk, reply, bank, part, total, payload)
  if bstLedger() then return end
  if dist ~= "WHISPER" or not iAmOfficer() or not Lg.OfficerGuildOf(sender) then return end
  if not BT.Officers.Expected(sender) then return end            -- (only after a hello)
  if not K.IsCompanyBank(bank) then return end
  part, total = tonumber(part) or 1, math.min(tonumber(total) or 1, 60)
  local key = sender .. "|" .. bank:lower()
  local b = lsBuf[key]
  if not b or part == 1 or b.total ~= total then
    b = { parts = {}, n = 0, total = total, t = GetTime() }
    lsBuf[key] = b
    Sec.Cap(lsBuf, 20, "t")
  end
  if part < 1 or part > total or b.parts[part] then return end
  b.parts[part] = payload or ""
  b.n = b.n + 1
  if b.n < total then return end
  lsBuf[key] = nil
  if not Sec.Budget("ledger_ls:" .. sender, 8, 600) then return end   -- (a meeting is 2 banks, both ways)
  local theirs = {}
  for k, n in table.concat(b.parts, ",", 1, total):gmatch("([miMI]%d+)=(%d+)") do theirs[k] = tonumber(n) end
  stats.peers[sender] = GetTime()
  sendMissing(target(sender), bank, theirs)
  if reply == "0" then sendSummary(target(sender), bank, "1") end
end)

-- entries taken from one officer, per 10 minutes
local taken = {}
local function entryQuota(sender)
  local q = taken[sender]
  if not q or GetTime() - q.t > 600 then return 2000 end
  return math.max(0, 2000 - q.n)
end
local function useQuota(sender, n)
  local q = taken[sender]
  if not q or GetTime() - q.t > 600 then q = { t = GetTime(), n = 0 }; taken[sender] = q end
  q.n = q.n + n
end

local refreshPending = false
BT.Comms.On("LD", function(sender, dist, gk, bank, log, payload)
  if bstLedger() then return end
  if dist ~= "WHISPER" or not iAmOfficer() or not Lg.OfficerGuildOf(sender) then return end
  if not BT.Officers.Expected(sender) then return end
  log = LOGS[log or ""]
  if not log or not K.IsCompanyBank(bank) or type(payload) ~= "string" then return end
  if not Sec.Budget("ledger_in:" .. sender, 1500, 600) then return end
  -- (also by entries: at most 2000 from one officer every 10 minutes)
  local quota = entryQuota(sender)
  local read = {}
  for s in payload:gmatch("[^;]+") do
    if #read >= quota then break end
    local e = decode(log, s, BT.Short(sender))
    if e then read[#read + 1] = e end
  end
  useQuota(sender, #read)
  if #read == 0 then return end
  local added = K.Merge(bank, log, read)
  stats.got, stats.last = stats.got + added, BT.Now()
  if added > 0 then Lg.BoardDirty() end
end)

-- ---------------------------------------------------------------------------
--  Top donors (names and totals, for everybody)
-- ---------------------------------------------------------------------------
local tdSeen, boardAt, boardTimer = 0, 0, false

function Lg.Board()
  local g = BT.GuildName()
  local b = g and BT.db and BT.db.donorBoard and BT.db.donorBoard[g]
  if type(b) == "table" and type(b.periods) == "table" then return b end
  return nil
end

function Lg.PublishBoard()
  if not iAmOfficer() or not BT.InGuild() then return end
  local rev = math.max(BT.Now(), ((Lg.Board() or {}).rev or 0) + 1)
  boardAt, tdSeen = GetTime(), GetTime()
  for _, days in ipairs(K.PERIODS) do
    local tokens = {}
    for i, r in ipairs(K.Leaderboard(days, K.CompanyBanks())) do
      if i > TOP then break end
      if okName(r.name) then tokens[#tokens + 1] = r.name .. ":" .. math.floor(r.gold) .. ":" .. math.floor(r.items) end
    end
    local chunks = pack(tokens, ",")
    for i, c in ipairs(chunks) do BT.Comms.Broadcast("TD", rev, days, i, #chunks, c) end
  end
end

-- my records changed: publish again, at most every 10 minutes
function Lg.BoardDirty()
  if not iAmOfficer() or boardTimer then return end
  boardTimer = true
  local wait = math.max(60, 600 - (GetTime() - boardAt))
  BT.After(wait, function()
    boardTimer = false
    Lg.PublishBoard()
  end)
end

-- a local read added entries: the other officers and the members get them
function Lg.Changed()
  Lg.BoardDirty()
  BT.After(5, hello)
end

local tdBuf = {}
BT.Comms.On("TD", function(sender, dist, gk, rev, days, part, total, payload)
  if dist ~= "GUILD" or not BT.IsOfficerName(sender) then return end   -- the roster decides
  rev, days = tonumber(rev), tonumber(days)
  part, total = tonumber(part) or 1, math.min(tonumber(total) or 1, 10)
  if not rev or rev > BT.Now() + 300 or not days then return end
  local okDays = false
  for _, p in ipairs(K.PERIODS) do if p == days then okDays = true end end
  if not okDays then return end
  tdSeen = GetTime()
  local g = BT.GuildName()
  BT.db.donorBoard = BT.db.donorBoard or {}
  local b = BT.db.donorBoard[g]
  if b and (rev < (b.rev or 0) or (rev == b.rev and b.by ~= BT.Short(sender))) then return end
  local key = sender .. "|" .. rev .. "|" .. days
  local buf = tdBuf[key]
  if not buf then buf = { parts = {}, n = 0, t = GetTime() }; tdBuf[key] = buf; Sec.Cap(tdBuf, 20, "t") end
  if part < 1 or part > total or buf.parts[part] then return end
  buf.parts[part] = payload or ""
  buf.n = buf.n + 1
  if buf.n < total then return end
  tdBuf[key] = nil
  local rows = {}
  for name, gold, items in table.concat(buf.parts, ",", 1, total):gmatch("([^,:]+):(%d+):(%d+)") do
    if #rows < TOP and okName(name) then
      rows[#rows + 1] = { name = name, gold = math.min(tonumber(gold) or 0, 1e13), items = math.min(tonumber(items) or 0, 1e7) }
    end
  end
  if not b or rev > (b.rev or 0) then
    b = { rev = rev, by = BT.Short(sender), periods = {} }
    BT.db.donorBoard[g] = b
  end
  b.periods[days] = rows
  if K.RefreshBoard then K.RefreshBoard() end
end)

-- a member asks for the newest list (login, opening Top donors)
function Lg.AskBoard()
  if iAmOfficer() or not BT.InGuild() then return end
  if not Sec.Allow("td_ask", "me", 120) then return end
  BT.Comms.Broadcast("TQ", (Lg.Board() or {}).rev or 0)
end

BT.Comms.On("TQ", function(sender, dist, gk, rev)
  if dist ~= "GUILD" or not iAmOfficer() or not BT.roster[sender] then return end
  local asked = GetTime()
  BT.After(2 + math.random() * 8, function()
    if tdSeen >= asked then return end                   -- another officer already sent it
    if not Sec.Allow("td_publish", "me", 60) then return end
    Lg.PublishBoard()
  end)
end)

-- ---------------------------------------------------------------------------
--  Lifecycle
-- ---------------------------------------------------------------------------
BT.On("PLAYER_LOGIN", function()
  BT.After(45, function() hello(); Lg.AskBoard() end)
  C_Timer.NewTicker(900, function() pcall(hello) end)
end)

function Lg.Debug()
  local n = 0
  for _ in pairs(stats.peers) do n = n + 1 end
  BT.Print(BT.Lf("ledger_debug", stats.got, stats.sent, n, stats.last and BT.Bounty.Ago(stats.last) or "-"))
end

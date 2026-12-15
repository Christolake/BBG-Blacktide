local ADDON, BT = ...

-- ============================================================================
--  Working with Grudgekeeper (by vebjorn, MIT) - guildmates who use it and
--  guildmates who use Blacktide see each other's kills on wanted players.
--
--  Grudgekeeper speaks on the GUILD channel, prefix "Grudgekeeper", fields
--  split by ";" (AceComm cuts long ones in parts). We use four of its messages:
--    C;1;id;name;class;race;level;guid;reward;created;expires;state;doneBy;...
--                                       a guildmate's kill order (the sender posted it)
--    O;1;poster;<C's fields from id>    an order passed on while its poster is away
--    T;1;poster;id;copper               a guildmate's share of an order's pot
--    F;1;poster;id;zone;helpers         "I fulfilled that order"
--    K;1;name;class;race;level;zone;... "I killed that player"
--
--  What we do:
--    1. READ their orders, to show them (read-only) and to know their targets.
--    2. A member of OURS without Grudgekeeper kills an order's target (the
--       game's own PARTY_KILL, my blow or my pet's, open world): we send the F
--       their addon would have sent, in our member's name - so Grudgekeeper's
--       users see the order fulfilled and who is owed the bounty.
--    3. A guildmate's K (Grudgekeeper's "I killed") on a target of one of OUR
--       guild's bounties: an UNCONFIRMED claim - shown, never closes the bounty
--       by itself: a witness (Bounty.lua) or the poster / an officer confirms.
--
--  Security (what can and can't happen):
--    * Only the GUILD channel is read: the game says who sent it, and the
--      sender must be on my guild's roster (exact name). Nothing from the
--      Armada, the Fleet channel, whispers or the lobby.
--    * Their orders live in a table of their own, are never sent anywhere,
--      never become our bounties, never pay or close anything of ours.
--      Text is cleaned (no escapes), sizes capped (200 orders, 10 per poster,
--      14 days at most, rewards capped), a budget per sender.
--    * We send ONE kind of message, F, only for: an open order we heard,
--      a kill the GAME reported as mine (PARTY_KILL, not a message, not a
--      claim), on that order's target (by GUID when the order has one, else
--      the exact whole name), outside instances, once per order, and only
--      while our player does not run Grudgekeeper (it sends its own) and its
--      message format is the one we know (version 1, heard lately). It names
--      only us - never anyone else. Grudgekeeper already takes an F from any
--      guildmate, so this gives nobody a power they did not have.
--    * Our members are never made to owe anything: we never post, back or
--      pay a Grudgekeeper order (no C, T, Y). No zone is sent (their privacy
--      modes keep it to themselves).
--    * A K can at worst put an unconfirmed claim on one of our bounties - the
--      same a guildmate's word does today, but weaker: it never closes it.
--    * Settings > Bounty board: "Work with Grudgekeeper" turns all of it off.
-- ============================================================================
local G = {}
BT.GrudgeLink = G
local L = BT.L
local Sec = BT.Security

local PREFIX = "Grudgekeeper"
local PROTO = "1"
local MAX_ORDERS, PER_POSTER, MAX_DAYS, MAX_REWARD = 200, 10, 14, 100000000   -- (10000 gold)
local PROTO_FRESH = 7 * 86400          -- we write F only if we heard their format this recently
local STATES = { o = true, d = true, p = true, x = true, e = true }

local function on() return BT.db and BT.db.grudgeLink == true end
-- (1.3.0-beta4 had it on by default: off once for everybody; Rigging turns it back on)
BT.On("PLAYER_LOGIN", function()
  if BT.db and not BT.db.grudgeLinkReset then BT.db.grudgeLinkReset, BT.db.grudgeLink = true, false end
end)
function G.Enabled() return on() end

local function db()
  BT.db.gkOrders = BT.db.gkOrders or {}
  return BT.db.gkOrders
end

local function gkLoaded()
  local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  if not f then return false end
  local ok, loaded = pcall(f, "Grudgekeeper")
  return ok and loaded and true or false
end
G.GkLoaded = gkLoaded

local function int(v, lo, hi)
  v = tonumber(v)
  if not v or v ~= v or v ~= math.floor(v) or v < lo or v > hi then return nil end
  return v
end

local function name(v) local n = BT.Short(Sec.CleanName(v or "", 64)); return (n ~= "" and n ~= "?") and n or nil end

-- ---------------------------------------------------------------------------
--  Their orders (read only)
-- ---------------------------------------------------------------------------
local function trim()
  local now, orders = BT.Now(), db()
  local list = {}
  for k, o in pairs(orders) do
    -- closed ones are kept two days, open ones until they run out
    if type(o) ~= "table" or (o.state == "o" and (o.exp or 0) < now) or (o.state ~= "o" and now - (o.doneAt or o.t or 0) > 2 * 86400) then
      orders[k] = nil
    else
      list[#list + 1] = { k = k, t = o.t or 0 }
    end
  end
  if #list <= MAX_ORDERS then return end
  table.sort(list, function(a, b) return a.t < b.t end)
  for i = 1, #list - MAX_ORDERS do orders[list[i].k] = nil end
end

local listeners = {}
function G.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do pcall(fn) end end

local function applyOrder(poster, f, base)
  local function F(i) return f[base + i] end
  local id = int(F(3), 1, 2 ^ 31)
  local target = name(F(4))
  local state = STATES[F(12) or ""] and F(12) or nil
  if not (id and target and state) or BT.roster[target] then return end
  local now = BT.Now()
  local key = poster:lower() .. "#" .. id
  local orders = db()
  local o = orders[key]
  if not o then
    if state ~= "o" then return end                       -- (only open orders are new to us)
    local mine = 0
    for _, x in pairs(orders) do if x.poster == poster and x.state == "o" then mine = mine + 1 end end
    if mine >= PER_POSTER then return end
    o = { poster = poster, id = id }
    orders[key] = o
  end
  o.target = target
  local guid = F(8)
  o.guid = (type(guid) == "string" and guid:match("^Player%-%d+%-%x+$")) and guid or o.guid
  o.class = (F(5) or ""):match("^%u+$")
  local rf = (F(16) or ""):match("^%a+$")
  o.race = rf and #rf <= 20 and rf or o.race
  o.sex = int(F(17), 2, 3) or o.sex
  o.level = int(F(7), 0, 100) or o.level
  o.reward = int(F(9), 0, MAX_REWARD) or 0
  o.t = math.min(int(F(10), 0, 2 ^ 31) or now, now)
  o.exp = math.min(int(F(11), 0, 2 ^ 31) or (now + 3 * 86400), now + MAX_DAYS * 86400)
  o.note = Sec.CleanText(F(14) or "", 80)
  if o.state ~= "d" and o.state ~= "p" then o.state = state end     -- (never back to open)
  local doneBy = name(F(13))
  if doneBy and o.state ~= "o" then o.doneBy, o.doneAt = doneBy, o.doneAt or now end
  trim()
  changed()
end

-- every share of the pot (T) is the backer's own word
local function applyShare(backer, poster, id, copper)
  local o = db()[(poster or ""):lower() .. "#" .. tostring(id)]
  if not o then return end
  o.pot = o.pot or {}
  local n = 0
  for _ in pairs(o.pot) do n = n + 1 end
  if not o.pot[backer] and n >= 20 then return end
  o.pot[backer] = copper > 0 and copper or nil
  changed()
end

function G.Total(o)
  local t = o.reward or 0
  for _, c in pairs(o.pot or {}) do t = t + c end
  return t
end

-- the open orders, biggest first
function G.Orders()
  local out, now = {}, BT.Now()
  for _, o in pairs(db()) do
    if o.state == "o" and (o.exp or 0) >= now then out[#out + 1] = o end
  end
  table.sort(out, function(a, b) return G.Total(a) > G.Total(b) end)
  return out
end

-- the open orders on this player (by GUID when known, else the whole name)
function G.OrdersOn(target, guid)
  local out, now = {}, BT.Now()
  for _, o in pairs(db()) do
    if o.state == "o" and (o.exp or 0) >= now then
      local match
      if o.guid and guid then match = (o.guid == guid) else match = o.target and target and o.target:lower() == target:lower() end
      if match then out[#out + 1] = o end
    end
  end
  return out
end

-- ---------------------------------------------------------------------------
--  Receiving (GUILD only, from a guildmate on the roster)
-- ---------------------------------------------------------------------------
local protoSeen = 0                -- (BT.Now() when we last heard their format)
local parts = {}                   -- sender -> text so far (AceComm cuts a long message in parts)

local function split(text)
  local f, start = {}, 1
  while #f < 24 do
    local i = text:find(";", start, true)
    if not i then f[#f + 1] = text:sub(start) break end
    f[#f + 1] = text:sub(start, i - 1)
    start = i + 1
  end
  return f
end

function G.OnMessage(text, dist, sender)
  if not on() or dist ~= "GUILD" or type(text) ~= "string" or type(sender) ~= "string" then return end
  if issecretvalue and (issecretvalue(text) or issecretvalue(sender)) then return end
  local who = BT.Short(sender)
  if BT.IsMe(who) or not BT.roster[who] then return end
  -- AceComm's parts: \001 first, \002 middle, \003 last; \004 escapes a single one
  local c = text:byte(1)
  if c == 1 then parts[who] = text:sub(2) return
  elseif c == 2 then
    if parts[who] then parts[who] = parts[who] .. text:sub(2) end
    if parts[who] and #parts[who] > 600 then parts[who] = nil end     -- (no endless message)
    return
  elseif c == 3 then
    if not parts[who] then return end
    text = parts[who] .. text:sub(2)
    parts[who] = nil
  elseif c == 4 then text = text:sub(2) end
  if #text > 600 then return end
  local f = split(text)
  if f[2] ~= PROTO then return end
  if not Sec.Budget("gk:" .. who, 60, 600) then return end
  protoSeen = BT.Now()
  local kind = f[1]
  if kind == "C" then
    applyOrder(who, f, 0)
  elseif kind == "O" then
    local poster = name(f[3])
    if poster and poster ~= who and BT.roster[poster] then applyOrder(poster, f, 1) end
  elseif kind == "T" then
    local poster, id, copper = name(f[3]), int(f[4], 1, 2 ^ 31), int(f[5], 0, MAX_REWARD)
    if poster and id and copper then applyShare(who, poster, id, copper) end
  elseif kind == "F" then
    local poster, id = name(f[3]), int(f[4], 1, 2 ^ 31)
    local o = poster and id and db()[poster:lower() .. "#" .. id]
    if o and o.state == "o" then o.state, o.doneBy, o.doneAt = "d", who, BT.Now(); changed() end
  elseif kind == "K" then
    G.OnTheirKill(who, name(f[3]), Sec.CleanText(f[7] or "", 40))
  end
end

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
elseif RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix, PREFIX) end
BT.On("CHAT_MSG_ADDON", function(_, prefix, text, dist, sender)
  if prefix == PREFIX then G.OnMessage(text, dist, sender) end
end)

-- ---------------------------------------------------------------------------
--  3. A Grudgekeeper user's kill on one of OUR guild's bounties: unconfirmed claim
-- ---------------------------------------------------------------------------
function G.OnTheirKill(who, target, zone)
  if not target or not BT.Bounty or not BT.Bounty.ClaimUnconfirmed then return end
  local b = BT.Bounty.ForTarget(target)
  if not b or b.from or not b.target or b.target:lower() ~= target:lower() then return end   -- (ours only, whole name)
  if not Sec.Budget("gk_claim:" .. who, 5, 600) then return end
  BT.Bounty.ClaimUnconfirmed(b, who, zone, "Grudgekeeper")
end

-- ---------------------------------------------------------------------------
--  2. My kill on their order's target: the F their addon would have sent
-- ---------------------------------------------------------------------------
local sent = {}
function G.OnMyKill(target, guid)
  if not on() or gkLoaded() or not BT.InGuild() then return end      -- (their addon speaks for itself)
  if BT.Now() - protoSeen > PROTO_FRESH then return end              -- (their format, heard lately)
  if BT.Rivals and BT.Rivals.InWorld and not BT.Rivals.InWorld() then return end
  local n = 0
  for _, o in ipairs(G.OrdersOn(target, guid)) do
    local key = o.poster:lower() .. "#" .. o.id
    if not sent[key] and n < 5 then
      sent[key], n = true, n + 1
      local msg = "F;" .. PROTO .. ";" .. o.poster .. ";" .. o.id .. ";;"
      local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
      if send and #msg <= 250 then pcall(send, PREFIX, msg, "GUILD") end
      o.state, o.doneBy, o.doneAt = "d", BT.me, BT.Now()
      BT.Print(BT.Lf("gk_fulfilled", o.poster, o.target, BT.Bounty and BT.Bounty.Money and BT.Bounty.Money(G.Total(o)) or tostring(G.Total(o))))
    end
  end
  if n > 0 then changed() end
end

-- (tests)
function G.SetProtoSeen(t) protoSeen = t end

-- Their open orders as the Bounty Board draws a bounty (Roleplay.lua): a COPY,
-- marked gk - read only (no edit, remove or claim: nothing of ours acts on it),
-- never stored with our bounties, never sent anywhere.
-- Manual, session-only projection of Grudgekeeper 1.17's guild store.
-- Never feed these rows to the wire listener, claim handler or payment ledger.
local LOCAL_LIMIT=1000 -- Grudgekeeper 1.17 MAX_OPEN, separate from the saved wire cache
local importedGuild
local function guildStore()
  if not gkLoaded() then return nil,"gk_missing" end
  local guild=BT.GuildName()
  local guilds=type(GrudgekeeperDB)=="table" and GrudgekeeperDB.guilds
  local store=type(guilds)=="table" and guild and guilds[guild]
  if not guild or guild=="" or type(store)~="table" or type(store.orders)~="table"
    or not BT.roster or not next(BT.roster) then return nil,"gk_wait" end
  return store.orders,guild
end

function G.Imported()
  return importedGuild~=nil and importedGuild==BT.GuildName()
end

local function localCard(o,now)
  if type(o)~="table" or (o.state~="o" and o.state~="p") or type(o.by)~="string" or type(o.n)~="string" then return end
  local done=o.state=="p"         -- fulfilled, waiting for its poster to pay
  local poster,target=name(o.by),name(o.n)
  if not poster or not target or poster~=o.by or target~=o.n or not BT.roster[poster]
    or BT.roster[target] or BT.IsMe(target) then return end
  local id,posted=int(o.id,1,2^31),int(o.t,1,now)
  -- an open order must not have expired; a fulfilled one may have, while it waits to be paid
  local expires=done and int(o.exp,1,now+MAX_DAYS*86400) or int(o.exp,now+1,now+MAX_DAYS*86400)
  if done and posted and posted<now-2*MAX_DAYS*86400 then return end
  local total=int(o.reward or 0,0,MAX_REWARD)
  if not (id and posted and expires and total) then return end
  if type(o.pot)=="table" then
    local count=0
    for _,copper in pairs(o.pot) do
      count=count+1
      if count>20 then return end
      local amount=int(copper,0,MAX_REWARD)
      if not amount then return end
      total=total+amount
    end
  end
  return {
    id="gk:"..poster:lower().."#"..id, gk=true, gkLocal=true, status=done and "slain" or "active",
    gkPaid=done or nil, slainBy=done and name(o.doneBy) or nil, slainAt=done and int(o.doneAt,1,now) or nil,
    target=target,by=poster,payer=poster,posted=posted,expires=expires,reward=total,
    class=type(o.c)=="string" and o.c:match("^%u+$") or nil,
    race=type(o.r)=="string" and #o.r<=20 and o.r:match("^%a+$") or nil,
    level=int(o.l,0,100) or 0,sex=int(o.sex,2,3),guild="",rank="",
    reason=Sec.CleanText(type(o.note)=="string" and o.note or "",80),
  }
end

local function localCards(orders)
  local rows,seen,counts,now={},{},{},BT.Now()
  for _,o in pairs(orders) do
    local card=localCard(o,now)
    if card and not seen[card.id] and (counts[card.by] or 0)<PER_POSTER then
      seen[card.id]=true
      counts[card.by]=(counts[card.by] or 0)+1
      rows[#rows+1]=card
      if #rows>=LOCAL_LIMIT then break end
    end
  end
  table.sort(rows,function(a,b)
    if a.reward~=b.reward then return a.reward>b.reward end
    return a.id<b.id
  end)
  return rows
end

function G.ToggleImport()
  if G.Imported() then importedGuild=nil;BT.db.gkAutoImport=false;return false end
  BT.db.gkAutoImport=true
  local orders,guild=guildStore()
  if not orders then BT.Print(L[guild]);return false end
  importedGuild=guild
  local n=#localCards(orders)
  BT.Print(n>0 and BT.Lf("gk_loaded",n) or L.gk_empty)
  return true
end

-- At login (and when the roster arrives): their saved guild orders show on the
-- board by themselves while Grudgekeeper runs, unless the player turned it off.
local function autoImport()
  if not BT.db or BT.db.gkAutoImport==false or G.Imported() then return end
  local orders,guild=guildStore()
  if not orders then return end
  importedGuild=guild
  if BT.Roleplay and BT.Roleplay.RefreshBoard then pcall(BT.Roleplay.RefreshBoard) end
end
BT.On("PLAYER_LOGIN",function() BT.After(8,autoImport) end)
BT.On("GUILD_ROSTER_UPDATE",function() if not G.Imported() then autoImport() end end)

-- ---------------------------------------------------------------------------
--  My own Grudgekeeper orders as MY Blacktide bounties. Only the poster can do
--  this (a bounty is always posted by its author, never in another's name):
--  each player with both addons moves their own. I pay, as in Grudgekeeper.
--  Asked first; each order moves once (gkAdopted), the Grudgekeeper order
--  itself is left as it is.
-- ---------------------------------------------------------------------------
function G.MineToAdopt()
  local orders=guildStore()
  local out,now={},BT.Now()
  if not orders or not BT.Bounty then return out end
  BT.db.gkAdopted=BT.db.gkAdopted or {}
  for _,o in pairs(orders) do
    if type(o)=="table" and o.state=="o" and type(o.by)=="string" and BT.IsMe(o.by) and type(o.n)=="string" then
      local key=o.by.."#"..tostring(o.id)
      local days=math.ceil(((tonumber(o.exp) or 0)-now)/86400)
      if not BT.db.gkAdopted[key] and days>=1 and not BT.Bounty.ForTarget(o.n) and not BT.roster[BT.Short(o.n)] then
        out[#out+1]={key=key,o=o,days=math.min(days,MAX_DAYS)}
      end
    end
  end
  table.sort(out,function(a,b) return a.key<b.key end)
  return out
end
function G.AdoptMine()
  local list=G.MineToAdopt()
  if #list==0 then BT.Print(L.gk_adopt_none) return 0 end
  local n=0
  for _,it in ipairs(list) do
    local o=it.o
    local b,err=BT.Bounty.Save({target=o.n,race=type(o.r)=="string" and o.r or "",class=type(o.c)=="string" and o.c or "",
      level=tonumber(o.l) or 0,sex=tonumber(o.sex) or 0,guild="",rank="",
      reason=(type(o.note)=="string" and o.note~="") and Sec.CleanText(o.note,150) or L.gk_adopt_reason,
      days=it.days,reward=math.max(1,math.min(tonumber(o.reward) or 0,MAX_REWARD)),payer=BT.me})
    if b then BT.db.gkAdopted[it.key]=b.id;n=n+1
    else BT.Print(BT.Lf("gk_adopt_failed",o.n,L[err] or tostring(err))) end
  end
  BT.Print(BT.Lf("gk_adopted",n))
  return n
end
function G.AskAdopt()
  local list=G.MineToAdopt()
  if #list==0 then BT.Print(L.gk_adopt_none) return end
  BT.UI.Menu(BT.Lf("gk_adopt_q",#list),{
    {text=L.yes,onClick=function() G.AdoptMine();if BT.Roleplay and BT.Roleplay.RefreshBoard then BT.Roleplay.RefreshBoard() end end},
    {text=L.no},
  })
end
-- a reminder at login, once per session, when there is something to move
BT.On("PLAYER_LOGIN",function()
  BT.After(20,function()
    local n=#G.MineToAdopt()
    if n>0 then BT.Print(BT.Lf("gk_adopt_hint",n)) end
  end)
end)

-- Grudgekeeper's "wanted": enemies who killed guildmates (/bt grudges wanted)
function G.ShowWanted()
  if not gkLoaded() then BT.Print(L.gk_missing) return end
  local guild=BT.GuildName()
  local guilds=type(GrudgekeeperDB)=="table" and GrudgekeeperDB.guilds
  local store=type(guilds)=="table" and guild and guilds[guild]
  local list={}
  for who,w in pairs(type(store)=="table" and type(store.wanted)=="table" and store.wanted or {}) do
    local n=name(who)
    if n and type(w)=="table" then
      local victims=0
      for _ in pairs(type(w.victims)=="table" and w.victims or {}) do victims=victims+1 end
      list[#list+1]={n=n,c=type(w.c)=="string" and w.c:match("^%u+$") or nil,l=int(w.l,0,100) or 0,last=int(w.last,0,2^31) or 0,v=victims}
    end
  end
  if #list==0 then BT.Print(L.gk_wanted_none) return end
  table.sort(list,function(a,b) return a.last>b.last end)
  BT.Print(BT.Lf("gk_wanted_head",#list))
  for i=1,math.min(15,#list) do
    local w=list[i]
    BT.Print(BT.Lf("gk_wanted_line",(w.c and BT.ClassHex and BT.ClassHex(w.c) or "")..w.n.."|r",w.l,w.v,
      BT.Bounty and BT.Bounty.Ago and BT.Bounty.Ago(w.last) or ""))
  end
end

function G.BoardItems()
  if G.Imported() then
    local orders=guildStore()
    return orders and localCards(orders) or {}
  end
  if not on() then return {} end
  local out = {}
  for _, o in ipairs(G.Orders()) do
    if not (BT.Bounty and BT.Bounty.ForTarget and BT.Bounty.ForTarget(o.target)) then   -- (one of ours on them: ours shows)
      out[#out + 1] = {
        id = "gk:" .. o.poster:lower() .. "#" .. o.id, gk = true, status = "active",
        target = o.target, class = o.class, race = o.race, sex = o.sex, level = o.level or 0,
        reward = G.Total(o), payer = o.poster, by = o.poster, reason = o.note or "",
        posted = o.t or 0, expires = o.exp or 0, guild = "", rank = "",
      }
    end
  end
  return out
end

-- ---------------------------------------------------------------------------
--  Their orders on screen (read only): /bt grudges, or the Bounty Board's button
-- ---------------------------------------------------------------------------
function G.Show()
  if not on() then BT.Print(L.gk_off) return end
  local orders = G.Orders()
  if #orders == 0 then BT.Print(L.gk_none) return end
  BT.Print(BT.Lf("gk_head", #orders))
  for i, o in ipairs(orders) do
    if i > 15 then break end
    local money = BT.Bounty and BT.Bounty.Money and BT.Bounty.Money(G.Total(o)) or tostring(G.Total(o))
    BT.Print(BT.Lf("gk_line", (BT.ClassHex and o.class and BT.ClassHex(o.class) or "") .. o.target .. "|r", money, o.poster,
      o.note ~= "" and (" - \"" .. o.note .. "\"") or ""))
  end
end

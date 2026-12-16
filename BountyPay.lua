local ADDON, BT = ...

-- ============================================================================
--  Bounty payments: the pot, who owes whom, and who doesn't pay.
--
--  * The POT: any member adds gold to one of the guild's open bounties. Each
--    share is its backer's own word (BP), kept with the bounty.
--  * DEBTS: once a kill is VERIFIED (a witness, or the poster / an officer
--    confirmed it), the poster's reward and every share are owed to the
--    hunter. The game can't move gold for an addon: the payer mails it (the
--    mailbox fills the name and amount in, and a mail sent marks it paid),
--    the hunter confirms it came (taking the money from the mail marks it).
--    A guild-bank reward is the officers' to pay, never a member's debt.
--  * The LOCK: a member who owes for more than 3 days, with no word of paying
--    and nothing received, can't post a new bounty nor back one - on their own
--    client and on everybody else's (a new bounty of theirs is not taken).
--  * UNPAID: the list of those debts. Officers can settle (forgive) one; there
--    is no free-for-all "shame" list - only what the debts say.
--
--  Wire (GUILD channel, my guild's own bounties, guildmates on the roster):
--    BPC id rev target poster posted copper  direct consent to the base reward
--    BP id copper rev      my share of that bounty's pot (0 = taken out)
--    BY id                 I paid what I owed for that bounty
--    BI id payer state     (the hunter) from that payer: "r" came, "n" didn't
--    BF id payer           (an officer) that debt is settled
--  Each says only its sender's own part (a share, a payment, a receipt), so
--  nobody can make someone else owe, or say someone else paid. Members say
--  theirs again when a guildmate asks for the board (login).
-- ============================================================================
local P = {}
BT.BountyPay = P
local L = BT.L
local Sec = BT.Security

local MAX_SHARE = 100000000          -- 10000 gold
local MAX_BACKERS = 20
local LOCK_AFTER = 3 * 86400
local KEEP = 30 * 86400               -- debts of kills older than this are not chased

local function B() return BT.Bounty end
local function me() return BT.me or "" end
local function ours(b) return b and b.target and not b.from and not b.gk end

local function int(v, lo, hi)
  v = tonumber(v)
  if not v or v ~= v or v ~= math.floor(v) or v < lo or v > hi then return nil end
  return v
end

local listeners = {}
function P.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do pcall(fn) end end

-- ---------------------------------------------------------------------------
--  The pot
-- ---------------------------------------------------------------------------
function P.Pot(b)
  local sum, n = 0, 0
  for _, s in pairs(b and b.pot or {}) do
    if (s.c or 0) > 0 then sum, n = sum + s.c, n + 1 end
  end
  return sum, n
end

-- A relayed bounty description is not evidence that the proposed payer agreed.
-- The payer must personally assent to these exact terms. Never infer consent
-- from a legacy saved record or from a poster name on a B1 packet.
local function payerOf(b)
  return b and ((b.payer and b.payer ~= "") and b.payer or b.by)
end
local function personal(b)
  local who = payerOf(b)
  return ours(b) and who and who ~= "" and who ~= B().GUILDBANK and who ~= B().DECIDE
end
function P.RewardAuthorized(b)
  if not personal(b) then return true end
  local c = b.rewardConsent
  return type(c) == "table" and c.who == payerOf(b) and c.rev == b.r1
    and c.target == b.target and c.by == b.by and c.posted == b.posted and c.amount == b.reward
end
local function acceptConsent(b, who, rev, target, poster, posted, amount)
  if not personal(b) or payerOf(b) ~= who or rev ~= b.r1 or target ~= b.target
    or poster ~= b.by or posted ~= b.posted or amount ~= b.reward or amount <= 0 then return false end
  b.rewardConsent = { who=who, rev=rev, target=target, by=poster, posted=posted, amount=amount }
  return true
end
local function sendConsent(b)
  BT.Comms.Broadcast("BPC", b.id, b.r1, b.target, b.by, b.posted, b.reward)
end
function P.CanConsent(b)
  return personal(b) and B().IsActive(b) and payerOf(b) == me()
    and not P.RewardAuthorized(b) and not P.Locked(me())
end
function P.Consent(id, revision, amount)
  local b = B().Get(id)
  if not P.CanConsent(b) or b.r1 ~= revision or b.reward ~= amount then return false end
  if not acceptConsent(b,me(),b.r1,b.target,b.by,b.posted,b.reward) then return false end
  sendConsent(b); changed()
  return true
end

-- the whole bounty: the poster's reward and the pot
function P.Total(b)
  if not b then return 0 end
  return (P.RewardAuthorized(b) and (b.reward or 0) or 0) + (P.Pot(b))
end

-- store a share (mine or a guildmate's); false when refused
local function setShare(b, who, copper, rev)
  if not ours(b) or not B().IsActive(b) then return false end            -- (only while it's open)
  b.pot = b.pot or {}
  local old = b.pot[who]
  if old and (old.rev or 0) >= rev then return false end
  if not old and copper > 0 then
    local n = 0
    for _ in pairs(b.pot) do n = n + 1 end
    if n >= MAX_BACKERS then return false end
  end
  b.pot[who] = { c = copper, rev = rev }
  return true
end

-- I add (or change, or take out with 0) my share
function P.Back(id, copper)
  local b = B().Get(id)
  copper = int(copper, 0, MAX_SHARE)
  if not b or not copper or not ours(b) then return false, "bounty_err_perm" end
  if not B().IsActive(b) then return false, "pot_err_closed" end
  if copper > 0 and P.Locked(me()) then return false, "bounty_err_debt" end
  local rev = math.max(BT.Now(), ((b.pot and b.pot[me()] and b.pot[me()].rev) or 0) + 1)
  if not setShare(b, me(), copper, rev) then return false, "pot_err_full" end
  BT.Comms.Broadcast("BP", b.id, copper, rev)
  changed()
  return true
end

-- ---------------------------------------------------------------------------
--  Debts: { payer, to, amount, kind ("reward" | "share"), state }
--    state: "received", "paid", "forgiven", "owed"
-- ---------------------------------------------------------------------------
-- The board can offer voluntary payment for the hunter's own detection.
-- Keep those offers out of debt reminders, penalties and automatic mail matching.
function P.Debts(b,includeOffers)
  local out = {}
  if not ours(b) or b.status ~= "slain" or not b.slainBy then return out end
  if not b.verified and not (includeOffers and b.evidence=="D") then return out end
  local hunter = BT.Short(b.slainBy)
  local function add(payer, amount, kind)
    if not payer or payer == "" or amount <= 0 or payer:lower() == hunter:lower() then return end
    local st = b.verified and "owed" or "offer"
    if b.got and b.got[payer] == "r" then st = "received"
    elseif b.forgiven and b.forgiven[payer] then st = "forgiven"
    elseif b.paid and b.paid[payer] then st = "paid" end
    out[#out + 1] = { payer = payer, to = hunter, amount = amount, kind = kind, state = st, b = b }
  end
  local payer = b.payer
  if payer ~= B().GUILDBANK and payer ~= B().DECIDE and P.RewardAuthorized(b) then
    add((payer and payer ~= "") and payer or (b.by or ""), b.reward or 0, "reward")
  end
  for who, s in pairs(b.pot or {}) do add(who, s.c or 0, "share") end
  return out
end

-- every debt of the board (optionally only a payer's, or only a hunter's)
function P.AllDebts(filter)
  local out, now = {}, BT.Now()
  for _, b in pairs(BT.db and BT.db.bounties or {}) do
    if type(b) == "table" and now - (b.slainAt or 0) <= KEEP then
      for _, d in ipairs(P.Debts(b)) do
        if not filter or filter(d) then out[#out + 1] = d end
      end
    end
  end
  table.sort(out, function(a, c) return (a.b.slainAt or 0) < (c.b.slainAt or 0) end)
  return out
end

local function overdue(d) return d.state == "owed" and BT.Now() - (d.b.slainAt or 0) > LOCK_AFTER end

-- owes for more than 3 days with no word of paying and nothing received
function P.Locked(name)
  if not name or name == "" then return false end
  name = BT.Short(name):lower()
  for _, d in ipairs(P.AllDebts(function(d) return d.payer:lower() == name end)) do
    if overdue(d) then return true end
  end
  return false
end

-- the "unpaid" list: one row per payer, overdue debts only
function P.Unpaid()
  local by = {}
  for _, d in ipairs(P.AllDebts(overdue)) do
    local k = d.payer:lower()
    by[k] = by[k] or { name = d.payer, amount = 0, debts = {} }
    by[k].amount = by[k].amount + d.amount
    by[k].debts[#by[k].debts + 1] = d
  end
  local out = {}
  for _, r in pairs(by) do out[#out + 1] = r end
  table.sort(out, function(a, c) return a.amount > c.amount end)
  return out
end

function P.IOwe() return P.AllDebts(function(d) return d.state == "owed" and d.payer:lower() == me():lower() end) end
function P.OwedToMe() return P.AllDebts(function(d) return (d.state == "owed" or d.state == "paid") and d.to:lower() == me():lower() end) end

-- I paid my part of that bounty
function P.SayPaid(id)
  local b = B().Get(id)
  if not ours(b) then return false end
  b.paid = b.paid or {}
  b.paid[me()] = BT.Now()
  BT.Comms.Broadcast("BY", b.id, b.slainAt)
  changed()
  return true
end

-- (the hunter) what came from that payer
function P.SayGot(id, payer, came)
  local b = B().Get(id)
  if not ours(b) or not b.slainBy or BT.Short(b.slainBy):lower() ~= me():lower() then return false end
  payer = BT.Short(payer or "")
  b.got = b.got or {}
  b.got[payer] = came and "r" or "n"
  BT.Comms.Broadcast("BI", b.id, payer, came and "r" or "n", b.slainAt)
  changed()
  return true
end

-- (an officer) a debt settled
function P.Forgive(id, payer)
  local b = B().Get(id)
  if not ours(b) or not BT.IsOfficerSelf() then return false end
  payer = BT.Short(payer or "")
  b.forgiven = b.forgiven or {}
  b.forgiven[payer] = BT.me
  BT.Comms.Broadcast("BF", b.id, payer, b.slainAt)
  changed()
  return true
end

-- ---------------------------------------------------------------------------
--  Receiving
-- ---------------------------------------------------------------------------
local function guildmate(sender, dist)
  if dist ~= "GUILD" then return nil end
  local who = sender
  if not BT.roster[who] or BT.IsMe(who) then return nil end
  return who
end

BT.Comms.On("BPC", function(sender, dist, gk, id, rev, target, poster, posted, amount)
  local who = guildmate(sender, dist)
  if not who or not Sec.Budget("bounty_consent:" .. who, 30, 600) then return end
  rev, posted, amount = int(rev,0,BT.Now()+300), int(posted,0,BT.Now()+300), int(amount,1,MAX_SHARE)
  local b = B().Get(tostring(id or ""))
  if not rev or not posted or not amount or not b then return end
  if acceptConsent(b,who,rev,target,poster,posted,amount) then changed() end
end)

BT.Comms.On("BP", function(sender, dist, gk, id, copper, rev)
  local who = guildmate(sender, dist)
  if not who or not Sec.Budget("bounty_pot:" .. who, 20, 600) then return end
  local b = B().Get(tostring(id or ""))
  copper, rev = int(copper, 0, MAX_SHARE), int(rev, 1, BT.Now() + 300)
  if not b or not copper or not rev then return end
  if copper > 0 and P.Locked(who) then return end                         -- (owes: can't back)
  if setShare(b, who, copper, rev) then changed() end
end)

-- New senders append the claim time. Legacy payments are safe only
-- before an order has been reopened.
local function paymentMatches(b,at)
  if not ours(b) or b.status~="slain" or not b.slainBy then return false end
  if at==nil then return not b.reopenedAt end
  return b.slainAt~=nil and tonumber(at)==b.slainAt
end

BT.Comms.On("BY", function(sender, dist, gk, id, at)
  local who = guildmate(sender, dist)
  if not who or not Sec.Budget("bounty_pay:" .. who, 20, 600) then return end
  local b = B().Get(tostring(id or ""))
  if not paymentMatches(b,at) then return end
  b.paid = b.paid or {}
  if not b.paid[who] then b.paid[who] = BT.Now(); changed() end
end)

BT.Comms.On("BI", function(sender, dist, gk, id, payer, state, at)
  local who = guildmate(sender, dist)
  if not who or not Sec.Budget("bounty_pay:" .. who, 20, 600) then return end
  local b = B().Get(tostring(id or ""))
  if not paymentMatches(b,at) or BT.Short(b.slainBy):lower() ~= who:lower() then return end   -- (the hunter only)
  if state ~= "r" and state ~= "n" then return end
  payer = BT.Short(Sec.CleanName(payer or "", 40))
  if payer == "" or payer == "?" then return end
  b.got = b.got or {}
  b.got[payer] = state
  changed()
end)

BT.Comms.On("BF", function(sender, dist, gk, id, payer, at)
  local who = guildmate(sender, dist)
  if not who or not BT.IsOfficerName(who) then return end                -- (a real officer)
  local b = B().Get(tostring(id or ""))
  if not paymentMatches(b,at) then return end
  payer = BT.Short(Sec.CleanName(payer or "", 40))
  if payer == "" or payer == "?" then return end
  b.forgiven = b.forgiven or {}
  b.forgiven[payer] = who
  changed()
end)

-- a guildmate asked for the board (Bounty.lua's BQ): my own parts again
function P.SayMine()
  local now, n = BT.Now(), 0
  for _, b in pairs(BT.db and BT.db.bounties or {}) do
    if type(b) == "table" and ours(b) and now - (b.posted or 0) <= KEEP and n < 30 then
      if personal(b) and payerOf(b) == me() and P.RewardAuthorized(b) then n=n+1; sendConsent(b) end
      local s = b.pot and b.pot[me()]
      if s and (s.c or 0) > 0 and B().IsActive(b) then n = n + 1; BT.Comms.Broadcast("BP", b.id, s.c, s.rev or now) end
      if b.paid and b.paid[me()] then n = n + 1; BT.Comms.Broadcast("BY", b.id, b.slainAt) end
      if b.slainBy and BT.IsMe(BT.Short(b.slainBy)) then
        for payer, st in pairs(b.got or {}) do n = n + 1; BT.Comms.Broadcast("BI", b.id, payer, st, b.slainAt) end
      end
    end
  end
end

-- ---------------------------------------------------------------------------
--  The mailbox: fill in a debt; a mail sent marks it paid, money taken marks it received
-- ---------------------------------------------------------------------------
local prepared
function P.FillMail(d)
  prepared=nil
  if not d or not SendMailNameEditBox then return false end
  local b=B().Get(d.b.id)
  local valid=false
  for _,current in ipairs(P.Debts(b,true)) do
    if current.payer==me() and current.to==d.to and current.amount==d.amount
       and (current.state=="owed" or current.state=="offer") then valid=true;break end
  end
  if not valid then return false end
  local subject=BT.Lf("pay_mail_subject", B().Display(b))
  local ok=pcall(function()
    if MailFrameTab_OnClick and MailFrameTab2 then MailFrameTab_OnClick(nil, 2) end
    SendMailNameEditBox:SetText(d.to)
    if SendMailSubjectEditBox then SendMailSubjectEditBox:SetText(subject) end
    if SetSendMailMoney then SetSendMailMoney(d.amount) end
  end)
  if ok then prepared={id=b.id,at=b.slainAt,subject=subject,to=d.to,amount=d.amount} end
  return ok
end

BT.On("MAIL_CLOSED",function() prepared=nil end)
local lastMail
if hooksecurefunc and SendMail then
  hooksecurefunc("SendMail", function(name,subject)
    local money = GetSendMailMoney and GetSendMailMoney() or 0
    lastMail = { to = BT.Short(tostring(name or "")), money = money or 0 }
    if prepared and prepared.subject==subject and prepared.to==lastMail.to and prepared.amount==money then
      lastMail.prepared=prepared
    end
    prepared=nil
  end)
end
BT.On("MAIL_SEND_SUCCESS", function()
  local m = lastMail
  lastMail = nil
  if not m or m.money <= 0 then return end
  if m.prepared then
    local b=B().Get(m.prepared.id)
    if b and b.slainAt==m.prepared.at then
      for _,d in ipairs(P.Debts(b,true)) do
        if d.payer==me() and d.to==m.to and d.amount==m.money and (d.state=="owed" or d.state=="offer") then
          P.SayPaid(b.id)
          BT.Print(BT.Lf("pay_marked_paid", B().Money(d.amount), d.to, B().Display(b)))
          break
        end
      end
    end
    return
  end
  local left = m.money
  for _, d in ipairs(P.IOwe()) do
    if d.to:lower() == m.to:lower() and d.amount <= left then
      left = left - d.amount
      P.SayPaid(d.b.id)
      BT.Print(BT.Lf("pay_marked_paid", B().Money(d.amount), d.to, B().Display(d.b)))
    end
  end
end)
if hooksecurefunc and TakeInboxMoney then
  hooksecurefunc("TakeInboxMoney", function(index)
    local ok, _, _, sender, _, money = pcall(GetInboxHeaderInfo, index)
    if not ok or type(sender) ~= "string" or (tonumber(money) or 0) <= 0 then return end
    local left = money
    for _, d in ipairs(P.OwedToMe()) do
      if d.payer:lower() == BT.Short(sender):lower() and d.amount <= left then
        left = left - d.amount
        P.SayGot(d.b.id, d.payer, true)
        BT.Print(BT.Lf("pay_marked_got", B().Money(d.amount), d.payer, B().Display(d.b)))
      end
    end
  end)
end

-- at the mailbox: a line for each debt of mine
BT.On("MAIL_SHOW", function()
  local owe = P.IOwe()
  if #owe == 0 then return end
  BT.Print(BT.Lf("pay_you_owe", #owe))
  for i, d in ipairs(owe) do
    if i > 5 then break end
    BT.Print("  " .. BT.Lf("pay_owe_line", B().Money(d.amount), d.to, B().Display(d.b)))
  end
end)

BT.On("PLAYER_LOGIN", function()
  BT.After(45, function()
    if not BT.db then return end
    local owe = P.IOwe()
    if #owe > 0 then BT.Print(BT.Lf("pay_you_owe", #owe)) end
    if P.Locked(me()) then BT.Print(L.pay_locked) end
  end)
end)

-- Bounty payments: the pot, debts, the lock and the unpaid list (stand-alone: the real Bounty.lua + BountyPay.lua)
local noop = function() end
CreateFrame = function() return setmetatable({}, { __index = function() return noop end }) end
C_Timer = { After = noop, NewTicker = function() return setmetatable({}, { __index = function() return noop end }) end }
GetTime = function() return 0 end
GetNormalizedRealmName = function() if SIM_REALM then return "Realm" end end
GetRealmName = function() return SIM_REALM and "Realm" or "" end
local now = 1800000000
local officerSelf = false
BT = setmetatable({
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,   -- (Core.lua: a unit call, no secrets here)
  db = { bounties = {} },
  roster = { Me = { rankIndex = 7 }, Dale = { rankIndex = 7 }, Zed = { rankIndex = 7 }, Hunter = { rankIndex = 7 }, Boss = { rankIndex = 0 } },
  me = "Me",
  Config = { bounty = {} },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k) return k end,
  Now = function() return now end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  Short = function(n) return (tostring(n):gsub("%-[^%-]*$", "")) end,
  IsMe = function(n) return n == "Me" end,
  IsOfficerName = function(n) return n == "Boss" end,
  IsOfficerSelf = function() return officerSelf end,
  GuildName = function() return "Blacktide" end,
  Err = function(w, e) print("ERR", w, e) end,
  UI = setmetatable({}, { __index = function() return noop end }),
  Network = { ShowsBanners = function() return true end },
}, { __index = function() return noop end })
local handlers, sent = {}, {}
BT.Comms = { On = function(k, fn) handlers[k] = fn end, Community = noop, Broadcast = function(k, ...) sent[#sent + 1] = { k, ... } end, fromOwn = true }
assert(loadfile("Security.lua"))("Blacktide", BT)
assert(loadfile("Bounty.lua"))("Blacktide", BT)
local events,hooks={},{}
BT.On=function(k,fn) events[k]=fn end
local oldHook,oldSend,oldMoney=hooksecurefunc,SendMail,GetSendMailMoney
hooksecurefunc=function(k,fn) hooks[k]=fn end
SendMail=noop
assert(loadfile("BountyPay.lua"))("Blacktide", BT)
hooksecurefunc,SendMail=oldHook,oldSend
local B, P = BT.Bounty, BT.BountyPay
local function bounty(id, by, reward, payer)
  BT.db.bounties[id] = { id = id, target = "Victim" .. id, by = by, reward = reward, payer = payer or by, status = "active", posted = now - 100, r1 = now - 100 }
  return BT.db.bounties[id]
end

-- the pot
local b = bounty("p1", "Dale", 500000)
check(P.Total(b)==0,"unconfirmed base reward is not advertised as funded")
handlers.BPC("Zed","GUILD","x",b.id,b.r1,b.target,b.by,b.posted,b.reward)
check(not P.RewardAuthorized(b),"third party cannot consent on payer's behalf")
handlers.BPC("Dale","GUILD","x",b.id,b.r1,b.target,b.by,b.posted,b.reward+1)
check(not P.RewardAuthorized(b),"consent is bound to exact amount")
handlers.BPC("Dale","GUILD","x",b.id,b.r1,b.target,b.by,b.posted,b.reward)
check(P.RewardAuthorized(b),"direct payer consent accepted")
local proposal=bounty("third","Dale",1000,"Me")
check(P.CanConsent(proposal),"named payer can personally accept")
check(P.Consent(proposal.id,proposal.r1,proposal.reward),"explicit third party consent")
proposal.reward=2000
check(not P.RewardAuthorized(proposal),"changed reward requires new consent")
proposal.status,proposal.slainBy,proposal.slainAt,proposal.verified="slain","Hunter",now-3600,true
check(#P.Debts(proposal)==0,"unconsented reward never creates a debt, even after a verified kill")
check(P.Back("p1", 200000) == true and sent[#sent][1] == "BP" and P.Total(b) == 700000, "pot: I add 20g to a 50g bounty: 70g in all, said to the guild")
handlers.BP("Zed", "GUILD", "x", "p1", 100000, now)
handlers.BP("Stranger", "GUILD", "x", "p1", 999999, now)
handlers.BP("Zed", "WHISPER", "x", "p1", 999999, now + 1)
check(P.Total(b) == 800000, "pot: a guildmate's share counts; a stranger's or a whisper doesn't")
handlers.BP("Zed", "GUILD", "x", "p1", 5, now - 10)
check(b.pot.Zed.c == 100000, "pot: an older share never replaces a newer one")
handlers.BP("Zed", "GUILD", "x", "p1", 999999999999, now + 2)
check(b.pot.Zed.c == 100000, "pot: a share is capped at 10000 gold")
local full = bounty("p2", "Dale", 1)
for i = 1, 25 do BT.roster["M" .. i] = { rankIndex = 7 }; handlers.BP("M" .. i, "GUILD", "x", "p2", 100, now) end
local n = 0
for _ in pairs(full.pot) do n = n + 1 end
check(n == 20, "pot: at most 20 backers (" .. n .. ")")

-- Only a direct detection by the rostered hunter enables voluntary payment.
do
  BT.Alerts={Push=noop}
  local own=bounty("direct","Dale",0)
  B.Reindex()
  B.KillDetected(own.target)
  check(own.evidence=="D" and not own.verified and B.ClaimLabel(own)=="bounty_detected","direct kill detected without a witness")
  check(sent[#sent][1]=="BK" and sent[#sent][6]=="D" and sent[#sent-1][11]=="D","both claim messages include detection")
  officerSelf=true
  check(not B.ConfirmKill(own.id),"hunter cannot confirm own detection")
  officerSelf=false
  handlers.BV("Me","GUILD","x",own.id,now,"Me")
  check(not own.verified,"hunter cannot witness own detection")
  handlers.BV("Zed","GUILD","x",own.id,now,"Me")
  check(own.verified and own.evidence=="V" and B.ClaimLabel(own)=="detail_verified","independent witness verifies detection")
  local remote=bounty("remote","Me",0)
  remote.pot={Me={c=1200}}
  handlers.B3("Hunter","GUILD","x",remote.id,"slain","Hunter",now,"Zone","",0,"","","D")
  local offers=P.Debts(remote,true)
  check(#offers==1 and offers[1].state=="offer" and #P.Debts(remote)==0 and not remote.verified,"detection enables payment without debt")
  local oldName=SendMailNameEditBox
  SendMailNameEditBox={SetText=noop}
  GetSendMailMoney=function() return 1200 end
  check(P.FillMail(offers[1]),"voluntary payment can prepare mail")
  hooks.SendMail("Hunter","pay_mail_subject")
  events.MAIL_SEND_SUCCESS()
  check(P.Debts(remote,true)[1].state=="paid","matching successful mail marks voluntary payment")
  SendMailNameEditBox,GetSendMailMoney=oldName,oldMoney
  check(B.ConfirmKill(remote.id) and remote.evidence=="C" and B.ClaimLabel(remote)=="detail_confirmed","poster confirmation has a distinct label")
  check(P.Debts(remote)[1].state=="paid","confirmation preserves payment")
  check(B.Reopen(remote.id) and not remote.evidence,"reopen clears evidence")
  handlers.BK("Hunter","GUILD","x",remote.id,"Hunter","Zone",now,"D")
  check(remote.status=="active","late BK cannot reclaim reopened order")
  handlers.BK("Hunter","GUILD","x",remote.id,"Hunter","Zone",now+1,"D")
  remote.pot={Zed={c=1200}}
  handlers.BY("Zed","GUILD","x",remote.id,now)
  handlers.BY("Zed","GUILD","x",remote.id)
  check(remote.evidence=="D" and P.Debts(remote,true)[1].state=="offer","new hunter never inherits prior payment")
  handlers.BY("Zed","GUILD","x",remote.id,now+1)
  check(P.Debts(remote,true)[1].state=="paid","matching voluntary payment syncs")
  local relay=bounty("relay","Dale",0)
  handlers.B3("Dale","GUILD","x",relay.id,"slain","Hunter",now,"Zone","",0,"","","D")
  check(not relay.evidence,"poster cannot assert a hunter detection")
  handlers.B3("Dale","GUILD","x",relay.id,"slain","Hunter",now,"Zone","",0,"","Dale","C")
  check(relay.verified and relay.evidence=="C","authorized manual confirmation syncs")
  local foreign=bounty("foreign","Me",0)
  BT.Comms.fromOwn=false
  handlers.BK("Visitor","CHANNEL","x",foreign.id,"Visitor","Zone",now,"D")
  BT.Comms.fromOwn=true
  check(foreign.status=="active" and foreign.claim and not foreign.evidence,"outside reports stay pending")
  check(B.ConfirmClaim(foreign.id) and foreign.evidence=="C","poster can confirm pending report")
  local delayed=bounty("delayed","Dale",0)
  B.Claim(delayed,"Me","Zone")
  check(not delayed.evidence,"honor line alone does not authorize payment")
  B.KillDetected(delayed.target)
  check(delayed.evidence=="D" and not delayed.verified,"direct event can follow the honor line")
  local legacy=bounty("legacy","Dale",0)
  handlers.BK("Hunter","GUILD","x",legacy.id,"Hunter","Zone")
  check(legacy.status=="slain" and not legacy.evidence,"legacy messages do not imply direct detection")
end

-- the kill: nothing owed until it is verified
b.status, b.slainBy, b.slainAt = "slain", "Hunter", now - 3600
check(#P.Debts(b) == 0, "debts: none while the kill is not verified")
b.verified = true
local debts = P.Debts(b)
local owed = {}
for _, d in ipairs(debts) do owed[d.payer] = d.amount end
check(owed.Dale == 500000 and owed.Me == 200000 and owed.Zed == 100000 and debts[1].to == "Hunter", "debts: the poster's reward and every share are owed to the hunter")
check(P.Back("p1", 300000) == false, "pot: no gold added once it is closed")
-- a guild-bank reward is never a member's debt
local gb = bounty("p3", "Boss", 900000, B.GUILDBANK)
gb.status, gb.slainBy, gb.slainAt, gb.verified = "slain", "Hunter", now - 3600, true
check(#P.Debts(gb) == 0, "debts: a guild-bank reward is the officers' to pay, never a member's debt")

-- paying
handlers.BY("Zed", "GUILD", "x", "p1")
check(b.paid.Zed ~= nil, "pay: a guildmate says they paid their part")
handlers.BI("Dale", "GUILD", "x", "p1", "Zed", "r")
check(not (b.got and b.got.Zed), "pay: only the hunter says what came")
handlers.BI("Hunter", "GUILD", "x", "p1", "Zed", "r")
check(b.got.Zed == "r", "pay: the hunter says it came")
handlers.BF("Dale", "GUILD", "x", "p1", "Dale")
check(not (b.forgiven and b.forgiven.Dale), "pay: only an officer settles a debt")

-- the lock: owed for more than 3 days, no word of paying, nothing received
check(not P.Locked("Dale"), "lock: not before 3 days")
now = now + 4 * 86400
check(P.Locked("Dale") and P.Locked("Me") and not P.Locked("Zed"), "lock: after 3 days, those who neither paid nor got it received are locked")
local _, err = B.Save({ target = "Somebody", reason = "x", reward = 100, payer = "Me", days = 1 })
check(err == "bounty_err_debt", "lock: I can't post a new bounty while I owe")
check(P.Back("p2", 100) == false, "lock: nor back one")
-- a locked poster's new bounty is not taken by the others
BT.Comms.fromOwn = true
handlers.B1("Dale", "GUILD", "x", "new1", 1, "Someone Else", "Orc", "ROGUE", 30, 2, "", "", "Dale", now, 0, 100, "Dale")
check(B.Get("new1") == nil, "lock: a new bounty from someone locked is not taken by the guild")
local unpaid = P.Unpaid()
local names = {}
for _, r in ipairs(unpaid) do names[r.name] = r.amount end
check(names.Dale == 500000 and names.Me == 200000 and not names.Zed, "unpaid: the list is built from overdue debts only")
officerSelf = true
P.Forgive("p1", "Dale")
check(not P.Locked("Dale"), "unpaid: an officer settles it, the lock goes")
officerSelf = false
P.SayPaid("p1")
check(not P.Locked("Me") and sent[#sent][1] == "BY", "lock: saying I paid lifts my lock")
BT = nil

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
  InGuild = function() return true end,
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
local LARGE = B.LARGE
B.LARGE = -1     -- (these checks: the officer path, as for a bounty over 50g)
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
  check(own.evidence=="D" and not own.verified and B.ClaimLabel(own)=="bounty_detected","direct kill is detected, not verified")
  check(sent[#sent][1]=="BK" and sent[#sent][6]=="D" and sent[#sent-1][11]=="D","both claim messages include detection")
  officerSelf=true
  check(not B.ConfirmKill(own.id),"hunter cannot confirm own detection")
  officerSelf=false
  -- No witnesses: an older client's vouch (BV) verifies nothing, whoever sends it.
  local said=#sent
  handlers.BV("Me","GUILD","x",own.id,now,"Me")
  handlers.BV("Zed","GUILD","x",own.id,now,"Me")
  handlers.BV("Boss","GUILD","x",own.id,now,"Me")
  handlers.BV("Dale","GUILD","x",own.id,now,"Me")
  check(not own.verified and own.evidence=="D" and #sent==said,"a received vouch never verifies and is never answered")
  for _,m in ipairs(sent) do check(m[1]~="BV","no vouch is ever sent") end
  check(#P.Debts(own)==0,"a vouched detection is still no debt")
  -- "Verified" over the wire: only a confirmation by hand, from the confirmer's own client.
  local function says(sender,by,evidence,b) b=b or own;handlers.B3(sender,"GUILD","x",b.id,"slain",b.slainBy,b.slainAt,"Zone","",0,"",by,evidence) end
  says("Boss","Boss","V")
  check(not own.verified,"an officer's vouch (V) is not a confirmation")
  says("Zed","Zed","C")
  check(not own.verified,"a member who is neither poster nor officer cannot confirm")
  says("Me","Me","C");says("Me","Boss","C");says("Zed","Boss","C");says("Me","Dale","C")
  check(not own.verified,"the hunter cannot confirm, nor name someone who can; nobody confirms in another's name")
  BT.Comms.fromOwn=false
  handlers.B3("Boss","CHANNEL","x",own.id,"slain",own.slainBy,own.slainAt,"Zone","",0,"","Boss","C")
  BT.Comms.fromOwn=true
  handlers.B3("Boss","WHISPER","x",own.id,"slain",own.slainBy,own.slainAt,"Zone","",0,"","Boss","C")
  check(not own.verified,"a confirmation from outside my guild's channel is not taken")
  BT.Rivals={SamePlayer=function(a,b) return (a=="Boss" and b=="Me") or (a=="Me" and b=="Boss") end}
  says("Boss","Boss","C")
  check(not own.verified,"a linked character of the hunter cannot confirm, officer or not")
  BT.Rivals=nil
  says("Boss","Boss","C")
  check(own.verified and own.verifiedBy=="Boss" and own.evidence=="C" and B.ClaimLabel(own)=="detail_confirmed","an officer's confirmation verifies")
  local byOfficer=bounty("byofficer","Dale",0)
  handlers.BK("Boss","GUILD","x",byOfficer.id,"Boss","Zone",now,"D")
  says("Boss","Boss","C",byOfficer)
  check(byOfficer.slainBy=="Boss" and not byOfficer.verified,"an officer cannot confirm their own kill")
  says("Dale","Dale","C",byOfficer)
  check(not byOfficer.verified,"the poster, not an officer, cannot confirm a kill")
  -- 1.3.12 and older send no evidence with a confirmation: taken from an officer only.
  local old=bounty("oldconfirm","Dale",0)
  handlers.BK("Hunter","GUILD","x",old.id,"Hunter","Zone",now)
  says("Zed","Zed","",old);says("Hunter","Hunter",nil,old)
  check(not old.verified,"an older client's 'verified' is not taken from a member or from the hunter")
  says("Boss","Boss",nil,old)
  check(old.verified and old.evidence==nil and B.ClaimLabel(old)=="detail_verified","an older client's confirmation by an officer is taken")
  -- A kill saved as verified by a witness (V) before this version stays verified: debts and locks do not move.
  local kept=bounty("savedv","Dale",700)
  kept.pot={Zed={c=300}}
  kept.status,kept.slainBy,kept.slainAt,kept.verified,kept.verifiedBy,kept.evidence="slain","Hunter",now,true,"Zed","V"
  handlers.B3("Hunter","GUILD","x",kept.id,"slain","Hunter",now,"Zone","",0,"","","D")
  handlers.B3("Dale","GUILD","x",kept.id,"slain","Hunter",now,"Zone","",0,"","","")
  check(kept.verified and kept.evidence=="V" and B.ClaimLabel(kept)=="detail_verified","a saved witnessed kill stays verified")
  check(#P.Debts(kept)==1 and P.Debts(kept)[1].state=="owed","and its debt stays owed")
  kept.status="removed"                                   -- (keeps the lock test below as it was)
  -- Another guild's bounty (a saved record): an officer of my guild confirms it, for my guild's board only.
  local theirs=bounty("theirs","Stranger",900)
  theirs.from="Other Guild"
  handlers.BK("Hunter","GUILD","x",theirs.id,"Hunter","Zone",now,"D")
  check(theirs.status=="slain" and not theirs.evidence,"another guild's bounty: a guildmate's kill is a claim")
  says("Zed","Zed","C",theirs);says("Hunter","Hunter","C",theirs)
  check(not theirs.verified,"another guild's bounty: not confirmed by a member or the hunter")
  says("Boss","Boss","C",theirs)
  check(theirs.verified and theirs.evidence=="C" and #P.Debts(theirs)==0,"another guild's bounty: my officer confirms it, and nothing is owed here")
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
  local wasOfficer=officerSelf
  officerSelf=false
  check(not B.ConfirmKill(remote.id) and not remote.verified,"the poster, not an officer, cannot confirm")
  officerSelf=true
  check(B.ConfirmKill(remote.id) and remote.evidence=="C" and B.ClaimLabel(remote)=="detail_confirmed","an officer's confirmation has a distinct label")
  officerSelf=wasOfficer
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
  check(not relay.verified,"the poster's confirmation is not believed")
  handlers.B3("Boss","GUILD","x",relay.id,"slain","Hunter",now,"Zone","",0,"","Boss","C")
  check(relay.verified and relay.evidence=="C","an officer's manual confirmation syncs")
  local foreign=bounty("foreign","Me",0)
  BT.Comms.fromOwn=false
  handlers.BK("Visitor","CHANNEL","x",foreign.id,"Visitor","Zone",now,"D")
  BT.Comms.fromOwn=true
  check(foreign.status=="active" and foreign.claim and not foreign.evidence,"outside reports stay pending")
  check(B.ConfirmClaim(foreign.id) and foreign.status=="slain" and not foreign.verified and foreign.evidence==nil,"the poster accepts a pending report; the kill still waits for an officer")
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
-- up to 50g the hunter's own detected killing blow confirms the kill; over 50g an officer does
B.LARGE = LARGE
do
  BT.Alerts = { Push = noop }
  local small = bounty("small", "Dale", 500000)       -- 50g: still small
  local large = bounty("large", "Dale", 500001)       -- just over 50g
  B.Reindex()
  B.KillDetected(small.target)
  check(small.evidence == "D" and small.verified and small.verifiedBy == "Me", "50g: my detected kill confirms itself")
  B.KillDetected(large.target)
  check(large.evidence == "D" and not large.verified, "over 50g: my detected kill waits for an officer")
  -- a guildmate's detected kill, as it arrives
  BT.roster.Rook = { rankIndex = 7 }
  local mate = bounty("mate", "Dale", 10000)
  handlers.BK("Rook", "GUILD", "x", "mate", "Rook", "Zone", now, "D")
  check(mate.status == "slain" and mate.verified and mate.verifiedBy == "Rook", "a guildmate's detected kill on a small bounty is confirmed")
  local big = bounty("big", "Dale", 900000)
  handlers.BK("Rook", "GUILD", "x", "big", "Rook", "Zone", now, "D")
  check(big.status == "slain" and not big.verified, "on a large one it waits for an officer")
end
B.LARGE = -1
BT = nil

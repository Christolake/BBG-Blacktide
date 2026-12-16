-- Real accounting parser/signatures; simulated game and GoW interfaces.
local F=dofile("tests/raid_points_fixture.lua")
local now=1800000000
local domain="US:RPPVP:Horde:blacktide"
local officer=true
local events={}
local BT={db={},Config={},Now=function()return now end,Identity=function()return domain end,
  Trim=function(s)return s:match("^%s*(.-)%s*$")end,On=function(k,f)events[k]=f end,After=function()end,
  GuildName=function()return "Blacktide" end,RealOfficerSelf=function()return officer end}
assert(loadfile("Config.lua"))("Blacktide",BT)
BT.Config.trust.enabled=true;BT.Config.trust.rootKeys.gm=F.n
BT.GuildCfgByName=function(g)for _,c in pairs(BT.Config.guilds)do if c.displayName==g then return c end end end
BT.MyGuildCfg=function()return BT.GuildCfgByName("Blacktide")end
assert(loadfile("Security.lua"))("Blacktide",BT)
assert(loadfile("Trust.lua"))("Blacktide",BT)
assert(loadfile("RaidPoints.lua"))("Blacktide",BT)
assert(loadfile("RaidPointsSession.lua"))("Blacktide",BT)
local R,S,T=BT.RaidPoints,BT.RaidPointsSession,BT.Trust
local function test(ok,label)check(ok,"raid session: "..label)end
local previous={}
for _,k in ipairs({"IsInRaid","GetNumGroupMembers","UnitGUID","UnitName","UnitIsConnected","GetGuildInfo","GetLootMethod","RANDOM_ROLL_RESULT","GuildsOfWow"}) do previous[k]={_G[k]} end
local units={raid1="Demo One",raid2="Demo Two",player="Demo One"}
IsInRaid=function()return true end
GetNumGroupMembers=function()return 2 end
UnitGUID=function(u)return units[u] and "Player-"..units[u] end
UnitName=function(u)return units[u],"Realm" end
UnitIsConnected=function()return true end
GetGuildInfo=function()return "Blacktide" end
BT.UnitFullName=function(u)return units[u] end
GetLootMethod=function()return "master",nil,1 end
RANDOM_ROLL_RESULT="%s rolls %d (%d-%d)"
local eventID=string.rep("a",64)
BT.Voyages={RaidEvents=function()return {{id=eventID,sourceId="abc-long",title="Demo raid",t=now+60,guild="Blacktide",realm="Realm",region=1}} end}
-- Fixed scheduled time ensures Start rechecks the actual occurrence.
local event=BT.Voyages.RaidEvents()[1];BT.Voyages.RaidEvents=function()return {event}end
local d={guild="Blacktide",guildRealmNormalized="Realm",guildRegionId=1,wishlists={
  {name="Demo One",realmNameNormalized="Realm",wishlist={{itemId=123,isObtained=false}}},
  {name="Demo Two",realmNameNormalized="Realm",wishlist={{itemId=123,isObtained=false}}}}}
GuildsOfWow={Wishlists={state={guildWishlistData=d},IsWishlistDataStale=function()return false end}}
test(T.InstallPolicy(F.policy.raw,F.policy.sig,"gm") and R.Import(F.one.raw,F.one.sig),"verified source")
officer=false;test(not S.Prepare(eventID,"crew-a"),"non-officer cannot prepare");officer=true
test(S.Prepare(eventID,"crew-a"),"current signed crew and scoped occurrence")
test(not S.Start(true),"no undeclared specs")
test(S.Declare("one","tank",false) and S.Declare("two","dps",false),"phase I declarations")
test(not S.Declare("one","tank",true),"phase I activation refused")
test(not S.Start(false),"explicit approval required")
d.guild="Other";test(not S.Start(true),"wrong guild wishlist rejected");d.guild="Blacktide"
local first=d.wishlists[1]
d.wishlists[1]=d.wishlists[2];test(not S.Start(true),"duplicate and missing wishlist rejected");d.wishlists[1]=first
-- no current list in this client's own GoW: the import an officer pasted here, and only that
local liveGoW=GuildsOfWow
local pasted={["demo one"]={123},["demo two"]={123,456}}
local importAt=now-3600
GuildsOfWow=nil
test(not S.Start(true),"no GoW list and no pasted import: refused")
BT.GoWShare={Imported=function() return importAt and {at=importAt,guild="Blacktide"} or nil end,
  ImportedItems=function(name) return importAt and pasted[name:lower()] or nil end}
pasted["demo two"]=nil;test(not S.Start(true),"a raider missing from the pasted import: refused");pasted["demo two"]={123,456}
importAt=nil;test(not S.Start(true),"an import that is too old is not used");importAt=now-3600
GuildsOfWow=liveGoW
test(S.Start(true) and not S.View().wishlistImported,"this client's own GoW list comes first: approved wishlists frozen")
BT.GoWShare=nil
d.wishlists[1].wishlist[1].itemId=999
test(not S.Declare("one","healer",false),"spec immutable during raid")
test(not S.Draft() and S.View().stage=="running","empty raid cannot be closed")
test(S.OpenRound(321) and S.Classify("one","main") and S.Classify("two","pass"),"classify before attendance")
local allowed,reason=S.BeginRoll()
test(not allowed and reason=="attendance" and S.View().round.state=="classify","missing attendance cannot trap a winner")
test(S.Attendance("one","present",true) and S.BeginRoll(),"approve attendance during classification")
test(S.View().round.pending==1 and S.View().round.seconds==120,"pending count and timer")
test(not S.CloseRoll(),"silence is not a pass")
test(S.Pass("one") and S.CloseRoll() and S.View().receipts==0 and not S.View().round,"all-pass round closes with no debit")
test(not S.ApprovePresent(false) and S.ApprovePresent(true) and S.View().people[2].attendance=="present","reviewed attendance for matching roster")
test(S.Attendance("one","present",true) and S.Attendance("two","present",true),"manual present approvals")
test(not S.Attendance("one","standby",true),"phase I standby refused")
test(S.OpenRound(123),"prepare item")
test(not S.Classify("one","main") and S.Classify("one","wish") and S.Classify("two","wish"),"frozen original wishlist priority")
test(S.BeginRoll(),"round opens")
events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo One rolls 90 (1-100)")
events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo One rolls 100 (1-100)")
events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo Two rolls 100 (1-150)")
test(not S.CloseRoll(),"wrong range does not count")
events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo Two rolls 90 (1-100)")
units.raid2="Foreign Player";test(not S.CloseRoll(),"roster changes cannot silently alter ranking");units.raid2="Demo Two"
test(S.CloseRoll() and S.View().round.state=="tie","duplicates ignored, genuine tie")
test(S.Reroll(),"phase I reroll")
events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo One rolls 80 (1-100)")
events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo Two rolls 70 (1-100)")
test(S.CloseRoll() and S.View().round.winners[1]=="Demo One","winner determined")
test(not S.ConfirmDelivery(false),"delivery requires confirmation")
test(S.ConfirmDelivery(true),"no-charge receipt")
test(not S.Attendance("one","clear",true),"delivered receipts retain approved attendance")
-- the raid report for the Discord log channel
BT.me="Demo One"
local keepInfo=GetItemInfo
GetItemInfo=function(id) return id==123 and "Blade of *Tests* |cffff0000@everyone http://x.example" or nil end
local before=S.View().people[1].balance
local function reportText() local r=S.Report();return r and table.concat(r,"\n"),r end
local report,parts=reportText()
test(report and #parts==1 and report:find("**Raid report: Demo raid**",1,true) and report:find("run by Demo One",1,true)
  and report:find("session still open",1,true),"report names the raid and who ran it")
test(report:find("**Attendance (2)**: Demo One, Demo Two",1,true),"report lists attendance")
test(report:find("to **Demo One** (wishlist, won the tie-break with 80)",1,true),"report lists the loot won and how it was won")
test(report:find("**Loot won (1)**",1,true) and report:find("everyone passed",1,true),"passed rounds are listed and not counted as loot")
test(report:find("(tie-break)",1,true) and report:find("Demo Two 70",1,true),"report keeps tie-breaks and every roll")
test(report:find("**Dad KP used**: none",1,true),"report says when no Dad KP was used")
test(not report:find("|",1,true) and not report:find("@everyone",1,true) and not report:find("://",1,true)
  and report:find("\\*Tests\\*",1,true),"report carries no markup, pipes, mentions or links from names")
test(S.View().people[1].balance==before and S.View().stage=="running","report changes nothing")
GetItemInfo=nil
test(reportText():find("item #123",1,true),"report falls back to the item number")
GetItemInfo=keepInfo
local raw=S.Draft()
local parsed=raw and R.Replay(raw,domain,0)
test(parsed and parsed.history[#parsed.history].at==now and parsed.history[#parsed.history].balance==parsed.members[parsed.history[#parsed.history].member].balance and parsed.history[#parsed.history-2].at==now,"signed attendance records closing time and resulting balance")
test(not R.Replay((raw:gsub("|@%d+","|@9999999999")),domain,0),"reject malformed receipt dates")
test(parsed and #parsed.rolls==4 and parsed.rolls[1].result=="tie" and parsed.rolls[3].tiebreak and parsed.rolls[3].bonus==0,"signed record includes original and tie rolls")
test(not R.Replay((raw:gsub(":90:0",":101:0",1)),domain,0),"reject out-of-range signed roll evidence")
test(parsed and parsed.members.one.balance==10 and parsed.raids[eventID],"valid extension and full occurrence hash")
test(R.View().members[1].balance==5 and R.View().sequence==1,"unsigned draft never changes signed balance")
test(not S.OpenRound(123),"closed draft immutable")
test(reportText() and not reportText():find("session still open",1,true),"report after closing")
test(S.Review():find("PASS",1,true),"operator can audit no-award rounds")
test(S.Review() and S.Review():find("abc%-long") and S.Review():find("Demo One",1,true),"review retains event provenance and rolls")
test(not R.Import(raw,string.rep("0",512)),"draft cannot bypass signature")
S.Abort()
-- Phase II true contested winner pays; activation and bonus survive losing.
test(R.Import(F.two.raw,F.two.sig),"phase II signed baseline")
d.wishlists[1].wishlist[1].itemId=123
test(S.Prepare(eventID,"crew-a") and S.Declare("one","tank",true) and S.Declare("two","dps",false) and S.Start(true),"phase II activation frozen")
test(S.Attendance("one","present",true) and S.Attendance("two","present",true),"phase II attendance")
test(S.OpenRound(123) and S.Classify("one","wish") and S.Classify("two","wish") and S.BeginRoll(),"contested wishlist")
events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo One rolls 85 (1-100)")
events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo Two rolls 90 (1-100)")
test(S.CloseRoll() and S.View().round.winners[1]=="Demo One","activated balance beats raw roll")
test(S.ConfirmDelivery(true),"confirmed contested award consumes remaining points")
test(S.View().people[1].balance==0 and S.View().people[1].active,"activation persists after partial debit")
test(S.OpenRound(123) and S.Classify("one","wish") and S.Classify("two","wish") and S.BeginRoll(),"another contested wishlist after debit")
events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo One rolls 95 (1-100)")
events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo Two rolls 90 (1-100)")
test(S.CloseRoll() and S.View().round.score==95,"next roll uses remaining zero balance")
test(S.ConfirmDelivery(true),"zero-balance activated win still delivered")
raw=S.Draft();parsed=raw and R.Replay(raw,domain,0)
test(parsed and parsed.members.one.balance==10 and parsed.members.two.balance==20,"debit before credits")
test(R.View().members[2].balance==10,"not applied until signed")
S.Abort()
test(S.Prepare(eventID,"crew-a") and S.Declare("one","tank",true) and S.Declare("two","dps",false) and S.Start(true),"phase II tiebreak session")
test(S.Attendance("one","present",true) and S.Attendance("two","present",true),"tiebreak attendance")
test(S.OpenRound(123) and S.Classify("one","wish") and S.Classify("two","wish") and S.BeginRoll(),"tiebreak item")
local function pair(a,b)
  events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo One rolls "..a.." (1-100)")
  events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo Two rolls "..b.." (1-100)")
  return S.CloseRoll()
end
test(pair(80,90) and S.View().round.state=="tie" and S.View().round.score==90,"original bonus produces tie")
test(S.Reroll() and not S.Pass("one") and S.View().round.pending==2,"only tied participants may reroll")
test(pair(70,70) and S.View().round.state=="tie" and S.View().round.score==70,"raw reroll ties again despite different points")
test(S.Reroll() and pair(80,81) and S.View().round.winners[1]=="Demo Two","no extra bonus on repeated tiebreak")
test(S.ConfirmDelivery(true) and S.View().people[1].balance==10,"loser retained activated points")
test(S.OpenRound(123) and S.Classify("one","wish") and S.Classify("two","wish") and S.BeginRoll(),"another tied item")
test(pair(70,80) and S.Reroll() and pair(50,49) and S.View().round.score==50,"activated winner wins by raw roll")
test(S.ConfirmDelivery(true) and not S.ConfirmDelivery(true) and S.View().people[1].balance==0,"contested delivery charged exactly once")
test(S.OpenRound(123) and S.Classify("one","wish") and S.Classify("two","wish") and S.BeginRoll(),"another equal roll")
test(pair(60,60) and S.Reroll() and not S.ResumeTiebreak(),"cannot extend active window")
events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo One rolls 30 (1-100)")
now=now+121
events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo Two rolls 90 (1-100)")
test(S.View().round.pending==1 and S.ResumeTiebreak(),"expired tie can collect missing rolls")
test(pair(100,40) and S.View().round.winners[1]=="Demo Two" and S.ConfirmDelivery(true),"previous tied player's roll remains locked")
now=now-121
test(reportText():find("Dad KP used 10",1,true) and reportText():find("**Dad KP used**: Demo One 10",1,true),"report gives the Dad KP used, by raider")
do
  -- too long for one message: several, each whole lines under the limit, nothing left out
  local whole=reportText()
  local keep=S.ReportMax;S.ReportMax=260
  local joined,several=reportText()
  local fits,numbered,lines=true,true,0
  for i,m in ipairs(several) do
    fits=fits and #m<=S.ReportMax
    numbered=numbered and m:find("**Raid report: Demo raid** ("..i.."/"..#several..")",1,true)==1
  end
  for line in whole:gmatch("[^\n]+") do
    if not line:find("**Raid report",1,true) then
      lines=lines+1
      if not joined:find(line,1,true) then fits=false end
    end
  end
  test(#several>1 and fits and numbered and lines>5,"a long report is split into numbered messages that each fit, with every line kept")
  S.ReportMax=keep
end
test(S.Draft() and S.Review():find("reroll",1,true) and R.View().members[1].balance==10,"tiebreak audit is provisional")
S.Abort()
test(S.Prepare(eventID,"crew-a"),"session can be prepared anew before signing")
test(S.Declare("one","tank",true) and S.Declare("two","dps",false) and S.Start(true),"second test session")
test(S.Attendance("one","present",true) and S.Attendance("two","present",true),"approve second attendance")
test(S.OpenRound(123) and S.Classify("one","wish") and S.Classify("two","wish") and S.BeginRoll(),"second contested round")
events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo One rolls 1 (1-100)")
events.CHAT_MSG_SYSTEM("CHAT_MSG_SYSTEM","Demo Two rolls 100 (1-100)")
test(S.CloseRoll() and S.ConfirmDelivery(true),"inactive winner confirmed without deduction")
test(S.View().people[1].balance==10 and S.View().people[2].balance==10,"loser and inactive winner retain points")
raw=S.Draft();parsed=raw and R.Replay(raw,domain,0)
test(parsed and parsed.members.one.balance==20 and parsed.members.two.balance==20,"no debit for inactive winner in signed draft")
officer=false;test(not S.View() and not S.Report(),"rank revocation invalidates session")
local parse=S.RollParser("%2$d (%3$d-%4$d) : %1$s")
local name,roll=parse("75 (1-100) : Demo One")
test(name=="Demo One" and roll==75 and not parse("75 (1-99) : Demo One"),"localized positional format")
-- Same revision transport: unchanged digest ignored, tamper and mismatch refused.
local doc=R.SyncDocument()
test(doc and not R.WantsDocument("-",doc.policy,doc.sequence,BT.Security.SHA256(doc.raw)),"identical sync offer ignored")
test(not R.ImportDocument(doc.raw,"-",doc.policy,doc.sequence+1),"sequence mismatch")
test(not R.ImportDocument(doc.raw:gsub("drop1","drop2"),"-",doc.policy,doc.sequence),"tampered relay rejected")
test(R.ImportDocument(doc.raw,"-",doc.policy,doc.sequence),"authentic public document idempotent")
-- a whole session on the pasted import
officer=true;GuildsOfWow=nil
BT.GoWShare={Imported=function() return {at=now-3600,guild="Blacktide"} end,ImportedItems=function(name) return pasted[name:lower()] end}
local again=S.Prepare(eventID,"crew-a") and S.Declare("one","tank",false) and S.Declare("two","dps",false) and S.Start(true)
test(again and S.View().wishlistImported==now-3600,"a session starts on the pasted import and says so")
test(again and S.OpenRound(456) and not S.Classify("one","wish") and S.Classify("two","wish") and S.Classify("one","main"),"its items decide who may roll as a wish")
BT.GoWShare=nil;officer=false
-- an Iron Lord (or a rank above) runs a session; anyone else still cannot
test(not S.View(),"(the officer's session ended with the rank)")
BT.RaidOperatorSelf=function() return true end
test(S.Prepare(eventID,"crew-a") and S.View() and S.View().stage=="prepare","an Iron Lord can prepare a session")
BT.RaidOperatorSelf=function() return false end
test(not S.View() and not S.Prepare(eventID,"crew-a"),"losing the rank ends it, and a member cannot prepare one")
BT.RaidOperatorSelf=nil
for k,v in pairs(previous) do _G[k]=v[1] end

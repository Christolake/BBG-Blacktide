local F=dofile("tests/raid_points_fixture.lua")
local domain,guild,now="US:RPPVP:Horde:blacktide","Blacktide",1800000000
local BT={db={},Config={},Now=function()return now end,Identity=function()return domain end,
  Trim=function(s)return s:match("^%s*(.-)%s*$")end,On=function()end,After=function()end}
assert(loadfile("Config.lua"))("Blacktide",BT)
BT.Config.trust.enabled=true
BT.Config.trust.rootKeys.gm=F.n
BT.GuildCfgByName=function(g)for _,c in pairs(BT.Config.guilds)do if c.displayName==g then return c end end end
BT.MyGuildCfg=function()return BT.GuildCfgByName(guild)end
assert(loadfile("Security.lua"))("Blacktide",BT)
assert(loadfile("Trust.lua"))("Blacktide",BT)
assert(loadfile("RaidPoints.lua"))("Blacktide",BT)
local R,T=BT.RaidPoints,BT.Trust
local function test(ok,label)check(ok,"raid points: "..label)end
local function replay(body)return R.Replay("RAIDPOINTS1|"..domain.."|0|1\n"..body,domain,0)end
local member="M|one|crew-a|Demo One"
local raid="\nR|r1|crew-a\nA|one|present\nE"
test(not R.View(),"inactive until signed policy")
test(T.InstallPolicy(F.policy.raw,F.policy.sig,"gm"),"test GM policy accepted")
test(not R.Import(F.one.raw,string.rep("0",512)),"invalid signature rejected")
test(R.Import(F.one.raw,F.one.sig),"GM ledger accepted")
test(R.View().members[1].balance==5,"Phase I attendance")
local view=R.View();view.members[1].balance=60
test(R.View().members[1].balance==5,"returned view cannot corrupt cached balance")
test(R.Import(F.one.raw,F.one.sig),"same revision idempotent")
test(R.Import(F.two.raw,F.two.sig),"valid appended revision")
test(R.View().members[1].balance==10 and R.View().members[2].balance==10,"cost before credit, standby credited")
test(not R.Import(F.one.raw,F.one.sig) and R.View().sequence==2,"older replay rejected without poisoning")
test(not R.Import(F.other.raw,F.other.sig) and R.View().sequence==2,"different key cannot authorize ledger")
test(not R.Import(F.two.raw:gsub("drop1","drop2"),F.two.sig),"tampered signed row rejected")
guild="Artissanus Gherræ";test(not R.View(),"unadmitted guild no balance");guild="Blacktide"
now=1800001001;test(not R.View(),"expired trust no balance");now=1800000000
test(not R.Import(F.fork.raw,F.fork.sig) and not R.View(),"signed conflicting branch freezes ledger")
BT.db.raidPoints=nil
test(R.ImportPasted(F.two.sig.."\n"..F.two.raw),"pasted journal import")
BT.db.raidPoints[domain].raw=F.two.raw:gsub("drop1","drop2")
test(not R.View(),"saved journal tampering rejected")
test(not replay(member.."\nM|one|crew-b|Another"),"duplicate id")
test(not replay(member.."\nM|two|crew-b|demo one"),"duplicate main")
test(not replay(member..raid..raid),"duplicate raid")
test(not replay(member.."\nR|r1|crew-a\nA|one|present\nA|one|present\nE"),"duplicate attendance")
test(not replay(member.."\nR|r1|crew-b\nA|one|present\nE"),"cross crew attendance")
test(not replay(member.."\nR|r1|crew-a\nA|one|standby\nE"),"standby unavailable phase I")
test(not replay(member.."\nR|r1|crew-a\nA|one|present"),"partial close rejected")
test(not replay(member.."\nP|2\nP|2"),"duplicate transition")
test(not replay(member.."\nP|2\nR|r1|crew-a\nL|one|123|drop\nA|one|present\nE"),"cannot debit zero")
local body=member
for i=1,8 do body=body.."\nR|p"..i.."|crew-a\nA|one|present\nE" end
test(replay(body).members.one.balance==40,"phase I maximum")
test(not replay(body..raid),"ninth phase I raid rejected")
body=body.."\nP|2"
for i=1,4 do body=body.."\nR|q"..i.."|crew-a\nA|one|present\nE" end
test(replay(body).members.one.balance==60,"phase II cap")
test(not replay(body.."\nR|r1|crew-a\nL|one|123|drop1\nL|one|124|drop2\nA|one|present\nE"),"historical second bonus win rejected")
local repeatBody=body.."\nB|2\nR|r1|crew-a\nL|one|123|drop1\nL|one|124|drop2\nL|one|125|drop3\nW|one|126|drop4|zero\nA|one|present\nE"
local repeatState=replay(repeatBody)
test(repeatState and repeatState.members.one.balance==10 and repeatState.bonusRules==2,"three full debits, zero floor, attendance after awards")
test(not replay(body.."\nB|2\nR|r1|crew-a\nL|one|123|drop1\nL|one|124|drop1\nA|one|present\nE"),"duplicate drop still rejected")
test(not replay(body.."\nB|2\nB|2"),"duplicate rule transition rejected")
test(not replay(member.."\nB|2"),"rule transition requires phase II")
local noDebit=replay(body.."\nB|2\nR|r1|crew-a\nW|one|123|drop1|inactive\nA|one|present\nE")
test(noDebit and noDebit.members.one.balance==60,"inactive winner keeps balance")
local low=replay(member.."\nP|2\nR|q1|crew-a\nA|one|present\nE\nB|2\nR|q2|crew-a\nL|one|123|drop1\nA|one|present\nE")
test(low and low.members.one.balance==10,"partial debit cannot go negative")
test(not replay(body.."\nR|r1|crew-a\nL|one|123|drop1\nA|one|standby\nE"),"standby cannot win")
test(replay(body.."\nR|r1|crew-a\nL|one|123|drop1\nA|one|present\nE").members.one.balance==50,"deduction then attendance")
local function candidate(id,roll,balance,priority,activated,spent)
 return {member=id,roll=roll,balance=balance,priority=priority,activated=activated,spent=spent}
end
local a,b=candidate("one",72,50,1,true,false),candidate("two",96,0,1,false,false)
local winners,score=R.Resolve({a,b})
test(winners[1]=="one" and score==122,"full activated bonus")
a.spent=true;winners=R.Resolve({a,b});test(winners[1]=="two","bonus consumed")
a.priority=1;b.priority=2;winners=R.Resolve({a,b});test(winners[1]=="one","priority first")
a.priority=1;b.priority=1;a.roll=96;winners=R.Resolve({a,b});test(#winners==2,"tie requires reroll")
test(not R.Resolve({a,a}),"duplicate member roll rejected")
a.roll=101;test(not R.Resolve({a,b}),"invalid roll rejected")
test(not R.Resolve({[1]=b,[3]=a}),"sparse list rejected")

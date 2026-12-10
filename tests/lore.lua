local F=dofile("tests/lore_fixture.lua")
local now=1800000000
local guild="Blacktide"
local BT={db={},Config={},Now=function()return now end,Identity=function()return "US:RPPVP:Horde:blacktide" end,
  Trim=function(s)return s:match("^%s*(.-)%s*$")end,On=function()end,After=function()end}
assert(loadfile("Config.lua"))("Blacktide",BT)
BT.Config.trust.enabled=true;BT.Config.trust.rootKeys.gm=F.root
BT.GuildCfgByName=function(g)for _,c in pairs(BT.Config.guilds)do if c.displayName==g then return c end end end
BT.MyGuildCfg=function()return BT.GuildCfgByName(guild)end
assert(loadfile("Security.lua"))("Blacktide",BT)
assert(loadfile("Trust.lua"))("Blacktide",BT)
assert(loadfile("Lore.lua"))("Blacktide",BT)
local L,T=BT.Lore,BT.Trust
local function test(ok,label)check(ok,"lore: "..label)end
test(not L.Import(F.first),"inactive until current policy")
test(T.InstallPolicy(F.policy,F.policySig,"gm"),"disposable GM policy")
test(not L.Import(F.rootReuse),"administrative key cannot become Lorekeeper")
test(not L.Import(F.forged),"unrelated key cannot publish")
test(not L.Import(F.first:gsub("First fictional","Modified")),"tampered story rejected")
test(L.Import(F.first) and L.View().revision==1,"verified grant and editor signature")
local v=L.View();v.entries[1].story="altered"
test(L.View().entries[1].story=="First fictional tale.","immutable view copy")
test(L.Import(F.second) and L.View().entries[1].id=="second","higher complete edition sorted")
test(not L.Import(F.first) and L.View().revision==2,"outdated genuine edition not counterfeit")
test(not L.Import(F.second:gsub("Later tale","wrong")) and L.View().revision==2,"invalid content cannot poison")
local doc=L.SyncDocument()
test(doc.kind=="J" and not L.WantsDocument("-",doc.policy,doc.sequence,BT.Security.SHA256(doc.raw)),"unchanged offer ignored")
test(not L.ImportDocument(doc.raw,"-",doc.policy,doc.sequence+1),"wire metadata bound")
test(not L.Import(F.fork) and not L.View(),"same-revision authentic conflict frozen")
test(L.Import(F.revoke) and not L.View(),"new GM revocation resolves conflict")
test(not L.Import(F.second),"revoked editor cannot restore history")
test(L.Import(F.newEdition) and L.View().grant==4,"new grant rotates editorial authority")
local raw="LORE1:"..F.newEdition:gsub(".",function(c)return string.format("%02x",c:byte())end)
test(L.ImportPasted(raw),"clipboard envelope")
now=1800000501;test(not L.View() and L.SyncDocument(),"expired grant not read but replay barrier relays");now=1800000000
guild="Other";test(not L.View() and not L.SyncDocument(),"nonadmitted guild has no lore context");guild="Blacktide"
local domain="US:RPPVP:Horde:blacktide"
local head="DEEDS1|"..domain.."|0|1|1\n"
test(not L.Parse(head.."x|25|2|31|Title|Text",domain,0,1),"invalid day")
test(not L.Parse(head.."x|25|2|0|Title|Text\nx|25|2|0|Title|Text",domain,0,1),"duplicate story id")
test(not L.Parse(head.."x|25|2|0|Title|Text|markup",domain,0,1),"invalid delimiter")
test(L.Parse(head.."x|25|0|0|Title|Text",domain,0,1),"year-only date supported")
local h2="DEEDS2|"..domain.."|0|1|1\n"
local r2="x|25|0|0|Title|Text|1440|123:Enemy;456:Boss"
local art=L.Parse(h2..r2,domain,0,1)
test(art and art.entries[1].mapID==1440 and #art.entries[1].objectives==2 and art.entries[1].objectives[2].displayID==456,"illustrations decoded")
for _,suffix in ipairs({"|1440|0:enemy","|1440|12:bad:label","|1440|12:enemy;","|1440|12:enemy;;13:boss","|1000001|-","|1440|01:enemy","|1440|1:a;2:b;3:c;4:d;5:e","|1440|12:|Hbad","|1440|../file:enemy"}) do
  test(not L.Parse(h2.."x|25|0|0|Title|Text"..suffix,domain,0,1),"malformed art rejected")
end
test(not L.Import(F.newEdition:gsub("DEEDS1","DEEDS2"):gsub("fictional tale%.","fictional tale.|1440|123:Enemy")),"cannot alter signed format or art")

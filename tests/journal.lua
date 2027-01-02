local events,who,zone,now={}, "one","Crossroads",100
local b={db={personalJournal={one={goal="Scout"}}},
  U=function(fn,...) if fn then return fn(...) end end,
  Now=function()return now end,
  On=function(name,fn)events[name]=fn end,
  Lf=function(k,v)return k.." "..tostring(v) end,
  PlacedNotes={api={PlayerMapPosition=function()return 1413,.521,.263 end}}}
local env=setmetatable({
  UnitGUID=function()return who end,
  GetSubZoneText=function()return zone end,
  date=function(fmt)return fmt=="%H:%M" and "12:00" or "2026-12-29" end,
  C_Map={GetBestMapForUnit=function()return 1413 end},
  C_QuestLog={GetTitleForQuestID=function()return "A journey" end},
  issecretvalue=function(v)return v=="hidden" end
},{__index=_G})
setfenv(assert(loadfile("Journal.lua")),env)("Blacktide",b)
local j=b.Journal
do
  local function drop(at,item)
    return {kind="loot",mapID=1,place="Camp",at=at,item=item}
  end
  local a,b,c=drop(1,"Ring"),drop(8,"Boots"),drop(30,"Shield")
  local panel=j.Pages({events={a,b,c}},function()return 20 end)[1].panels[1]
  check(#panel.notes==2 and panel.notes[1].events[2]==b and panel.events[3]==c,"nearby loot shares a card and preserves both events")
  b.at=12
  check(#j.Pages({events={a,b}},function()return 20 end)[1].panels[1].notes==2,"separate loot after ten seconds")
end
local function fire(k,...)events[k](k,...) end
fire("PLAYER_ENTERING_WORLD");fire("ZONE_CHANGED")
fire("PLAYER_LEVEL_UP",12);fire("QUEST_TURNED_IN",42);fire("QUEST_TURNED_IN",42)
fire("BOSS_KILL",1,"hidden");fire("BOSS_KILL",1,"Example");fire("PLAYER_DEAD")
local e=j.View().entries[1].events
check(#e==5 and e[1].x==.521 and e[1].y==.263,"journal records five events with trail precision")
check(j.Line(e[3]):find("A journey",1,true),"journal resolves quest title")
j.Toggle();zone="Ratchet";fire("ZONE_CHANGED")
check(j.View().paused and #e==5,"pause stops new memories")
j.Toggle();check(#e==6,"resume records new location")
j.Toggle();local w=j.Write("  The road |cffff0000home|r\n")
check(w and #e==7 and j.View().paused and j.Line(w):find('"The road  cffff0000home r"',1,true),"a written line is kept while paused, quoted and without escapes")
check(not j.Write("   ") and #e==7,"an empty line is not written")
j.Toggle()
who="two";check(#j.View().entries==0,"journals are per character")
fire("PLAYER_ENTERING_WORLD");who="one";j.Clear()
check(#j.View().entries==0 and b.db.personalJournal.one.goal=="Scout","clearing memories preserves notes")
who="two";check(#j.View().entries==1,"clearing preserves other characters")
for i=1,120 do fire("QUEST_TURNED_IN",i) end
check(#j.View().entries[1].events==100,"bounded daily memories")
who="three"
local tick
env.C_Timer={NewTicker=function(_,fn) tick=fn end}
env.COMBATLOG_XPGAIN_FIRSTPERSON="%s dies, you gain %d experience."
env.UnitGUID=function(unit) return unit=="target" and "Creature-0-1-2-3-987-001" or who end
env.UnitName=function(unit) return unit=="target" and "Wolf" or "Scout" end
fire("PLAYER_LOGIN");fire("PLAYER_ENTERING_WORLD")
fire("PLAYER_TARGET_CHANGED")
for i=1,2 do fire("CHAT_MSG_COMBAT_XP_GAIN","Wolf dies, you gain 12 experience.") end
fire("QUEST_TURNED_IN",42,100,50)
local r=j.View().entries[1]
check(r.events[2].npc==987 and r.events[2].count==2,"repeated encounters share one illustration")
check(r.events[3].money==50 and r.events[3].npcName=="Scout","quest context saved")
local x=.53
b.PlacedNotes.api.PlayerMapPosition=function() return 1413,x,.26 end
for i=1,25 do
  now=now+3;x=x+.004;tick()
  zone="Road "..i;fire("ZONE_CHANGED")
end
local pages=j.Pages(r,function()return 40 end)
local count=0
for _,leaf in ipairs(pages) do
  for _,panel in ipairs(leaf.panels) do count=count+#panel.events end
end
check(#pages<5 and count==#r.events,"subzones share pages without losing events")
local path,marks=j.Points(pages[1].panels[1],true)
check(#path==26 and #marks==28 and path[1].move and not path[2].move,"whole zone trajectory and event pins")
j.Toggle();x=.8;tick()
check(#r.day.trail==26,"paused trail stops sampling")
j.Toggle();tick()
check(r.day.trail[27]<0,"resume starts a separate stroke")
for i=1,1300 do x=i%2==0 and .4 or .41;tick() end
check(#r.day.trail==1200,"bounded trail")
who="four"
env.GetInstanceInfo=function()return "Test Vault","party",1,"",5,nil,nil,900 end
fire("PLAYER_ENTERING_WORLD")
local inside=j.View().entries[1].events[1]
check(inside.mapID==-900 and inside.instance=="Test Vault" and not inside.x,"instance does not inherit outdoor coordinates")
env.GetInstanceInfo=function()return "Test Raid","raid",1,"",40,nil,nil,901 end
b.LoreArt={InstancePosition=function(id) if id==901 then return .3,.6 end end}
fire("BOSS_KILL",12,"Watcher")
local boss=j.View().entries[1].events[2]
check(boss.mapID==-901 and boss.x==.3 and boss.y==.6,"raid uses live locator coordinates")
env.GetInstanceInfo=nil
who="five"
env.GetNumLootItems=function()return 1 end
env.GetLootSlotLink=function()return "item:777" end
env.GetLootSourceInfo=function()return "Creature-0-1-2-3-987-001" end
env.GetItemInfo=function()return "Dagger",nil,2,nil,nil,nil,nil,nil,nil,123 end
fire("PLAYER_TARGET_CHANGED")
for i=1,7 do fire("CHAT_MSG_COMBAT_XP_GAIN","Wolf dies, you gain 12 experience.") end
fire("LOOT_READY")
check(#j.View().entries[1].events==1,"opening loot is not acquisition")
j.Loot(777,"")
local loot=j.View().entries[1].events[2]
check(loot.first and loot.kills==7 and loot.foe=="Wolf" and loot.icon==123,"first quality drop with verified creature and marks")
now=now+15
fire("CHAT_MSG_COMBAT_XP_GAIN","Wolf dies, you gain 12 experience.")
fire("LOOT_OPENED")
j.Loot(777,"")
loot=j.View().entries[1].events[4]
check(not loot.first and loot.kills==1,"repeat drop starts a new count")
j.Loot(778,"")
check(not j.View().entries[1].events[5].foe,"no invented source for personal loot")

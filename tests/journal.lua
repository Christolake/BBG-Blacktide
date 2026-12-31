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
local function fire(k,...)events[k](k,...) end
fire("PLAYER_ENTERING_WORLD");fire("ZONE_CHANGED")
fire("PLAYER_LEVEL_UP",12);fire("QUEST_TURNED_IN",42);fire("QUEST_TURNED_IN",42)
fire("BOSS_KILL",1,"hidden");fire("BOSS_KILL",1,"Example");fire("PLAYER_DEAD")
local e=j.View().entries[1].events
check(#e==5 and e[1].x==.52 and e[1].y==.26,"journal records five events with approximate position")
check(j.Line(e[3]):find("A journey",1,true),"journal resolves quest title")
j.Toggle();zone="Ratchet";fire("ZONE_CHANGED")
check(j.View().paused and #e==5,"pause stops new memories")
j.Toggle();check(#e==6,"resume records new location")
who="two";check(#j.View().entries==0,"journals are per character")
fire("PLAYER_ENTERING_WORLD");who="one";j.Clear()
check(#j.View().entries==0 and b.db.personalJournal.one.goal=="Scout","clearing memories preserves notes")
who="two";check(#j.View().entries==1,"clearing preserves other characters")
for i=1,120 do fire("QUEST_TURNED_IN",i) end
check(#j.View().entries[1].events==100,"bounded daily memories")

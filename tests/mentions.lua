local events,filter,now,sounds={},nil,100,0
local oldTime,oldSound,oldChat=GetTime,PlaySound,ChatFrameUtil
GetTime=function() return now end
PlaySound=function() sounds=sounds+1 end
ChatFrameUtil={AddMessageEventFilter=function(event,f) assert(event=="CHAT_MSG_GUILD");filter=f end}
local me="Demo Light"
local sister={Moon={class="MAGE"}}
local b={
  me=me,roster={[me]={class="PALADIN"},["Sol One"]={},["Sol Two"]={}},
  db={crewRoster={Sister={}},roles={[me]="H"}},
  Fleet={MentionMembers=function() return sister end},
  On=function(k,f) events[k]=f end,GuildName=function() return "Home" end,
  IsMe=function(n) return n==me end,
  CachedRPName=function(n) if n==me then return "Nova Bright" end end,
  DisplayProfile=function(n) if n==me then return "Lady Nova Bright","abcdef" end end,
  ChatIcons=function(c) return c or "" end,ClassHex=function() return "|cff112233" end,
}
assert(loadfile("Mentions.lua"))("Blacktide",b)
local render=b.Mentions.Render
events.PLAYER_LOGIN()
assert(select(2,render("@LIGHT!")) and select(2,render("@Bright")))
sister["Other Light"]={class="MAGE"}
b.Mentions.Invalidate()
assert(render("@Light","Other",true)=="@Light" and sounds==0)
assert(select(2,render("@Demo Light")))
assert(render("@Other Light"):find("|Hplayer:Other Light",1,true))
b.roster["Bright Star"]={}
events.GUILD_ROSTER_UPDATE()
assert(render("@Bright")=="@Bright")
assert(select(2,render("@Nova Bright")))
sister["Other Light"],b.roster["Bright Star"]=nil,nil
events.GUILD_ROSTER_UPDATE()
assert(select(2,render("@Light")))
local line="¿@demo, @Nova Bright? @moon!"
local skip,text,author,id=filter(nil,nil,line,"Other",42)
assert(not skip and author=="Other" and id==42 and sounds==0)
assert(text:find("|cff112233|Hplayer:Demo Light|h@Lady Nova Bright|h|r",1,true))
assert(not text:find("roles",1,true) and text:find(" |cff112233|Hplayer:Moon",1,true))
local marked,personal=render(line,"Other",true)
assert(personal and marked==text and sounds==1)
render(line,"Other",true);assert(sounds==1)
now=110
render(line);assert(sounds==1)
for _,s in ipairs({"@Sol","@unknown","@demo-realm","a@demo.com","@@Demo","|Hitem:1|h[ @Demo ]|h","|Tart @demo|t","@Demo123"}) do
  assert(render(s,"Other",true)==s,s)
end
assert(render("@Sol Two"):find("|Hplayer:Sol Two",1,true))
assert(sounds==1)
b.db.mentionSound=false
assert(render("@demo","Other",true):find("[@]",1,true) and sounds==1)
b.db.mentionSound=true
render("@Nova","Other",true);assert(sounds==2)
b.db.mentionHighlight=false
now=120
assert(render("@Nova","Other",true)=="@Nova" and sounds==3)
now=130
local _,highlight,hit=render(line,me,true)
assert(not highlight and hit and sounds==4)
b.db.mentionHighlight=true
b.roster[me].rank="Blood Guard"
b.roster["Sol One"].rank="Iron Lord"
b.UI={RankLabel=function(r) return "["..r.."]" end,RankInline=function(r) return "<"..r..">" end,
  RankKit=function(r) return (r=="Blood Guard" or r=="Iron Lord") and {} or nil end}
sister["River Frost"]={class="MAGE",rank="Iron Lord",rankIndex=3}
b.roster["River Vale"]={class="PALADIN",rank="Blood Guard",rankIndex=4}
events.GUILD_ROSTER_UPDATE()
do
  local oldInline=b.UI.RankInline
  b.UI.RankInline=function(rank,idx,guild) return "<"..rank..":"..idx..":"..guild..">" end
  local prev=sounds
  local line="I gotchu River Vale, asks RIVER FROST!"
  local skip,body,author,n=filter(nil,nil,line,"Other",19)
  assert(not skip and author=="Other" and n==19)
  assert(body=="I gotchu <Blood Guard:4:Home> |cff112233|Hplayer:River Vale|hRiver Vale|h|r, asks <Iron Lord:3:Sister> |cff112233|Hplayer:River Frost|hRIVER FROST|h|r!",body)
  assert(render(line,me,true)==body and not select(3,render(line,"Other",true)) and sounds==prev)
  assert(render("@River Frost","Other")=="<Iron Lord:3:Sister> |cff112233|Hplayer:River Frost|h@River Frost|h|r")
  for _,str in ipairs({"River","Vale","River Valex","River Frost-Realm","River Vale.com","River Frost@test","|Hitem:1|h[River Vale]|h","|Tart River Vale|t"}) do
    assert(render(str,"Other")==str,str)
  end
  sister["River Vale"]={class="MAGE"}
  b.Mentions.Invalidate()
  assert(render("River Vale","Other")=="River Vale","duplicate across rosters")
  sister["River Vale"]=nil
  b.UI.RankInline=oldInline
  b.Mentions.Invalidate()
end
assert(render("@Blood Guard!"):find("<Blood Guard> @[Blood Guard]!",1,true))
assert(select(3,render("@bloodguard")))
assert(not select(3,render("@Iron Lord")))
assert(not select(3,render("@Blood Guards")))
local preview
b.L={wm_mention_test="Test"}
b.Print=function() end
b.Network={AddFleetLine=function(...) preview={...} end}
b.Mentions.Preview(true)
assert(preview[4]=="Test @Blood Guard" and preview[10])
b.Mentions.Preview(false)
assert(preview[4]=="Test @Demo Light" and preview[10])
local oldCreate,oldParent=CreateFrame,UIParent
local notice,updates
local function noop() end
UIParent={}
CreateFrame=function()
  notice=setmetatable({
    CreateTexture=function(self) return self end,CreateFontString=function(self) return self end,
    SetScript=function(_,event,fn) assert(event=="OnUpdate");updates=fn end,
    SetText=function(self,s) self.text=s end,Show=function(self) self.visible=true end,
    Hide=function(self) self.visible=false end,
  },{__index=function() return noop end})
  return notice
end
b.Font=function(n) return n end
b.Lf=function(key,who) assert(key=="mention_notice");return who end
now=150
local before=sounds
local _,gold,sender,num=filter(nil,nil,"Grats Demo, well done!","Other",7)
assert(gold:find("|Hplayer:Demo Light|hDemo|h",1,true) and sender=="Other" and num==7)
assert(sounds==before and not notice)
local live,lit,match=render("Grats Demo, well done!","Other",true)
assert(live==gold and lit and match and sounds==before+1)
assert(notice.visible and notice.text=="Other" and notice.remaining==5)
updates(notice,5);assert(not notice.visible)
for _,s in ipairs({"DEMO!","¿Demo?","Demo Light","Nova Bright","grats nova."}) do
  assert(select(3,render(s,"Other")),s)
end
for _,s in ipairs({"Demo123","MyDemo","demo-realm","Demo@example.com","demo.com","Light","blood guard","Blood Guards","Iron Lords",
    "Other Demo123","|Hitem:1|h[Demo]|h","|Tart Demo|t","|Aart Demo|a","|KDemo|k","@@Demo"}) do
  assert(render(s,"Other",true)==s,s)
end
assert(render("Grats Demo",me,true)=="Grats Demo")
-- a rank named without the @, as the game writes it: its icon and colour, nobody called
local ranked,_,called=render("Ask a Blood Guard, or Iron Lord.","Other",true)
assert(ranked=="Ask a <Blood Guard> [Blood Guard], or <Iron Lord> [Iron Lord]." and not called,ranked)
assert(not notice.visible and sounds==before+1)
sister["Demo Two"]={}
b.Mentions.Invalidate()
assert(render("Grats Demo","Other")=="Grats Demo")
assert(select(3,render("Grats Demo Light","Other")))
sister["Demo Two"]=nil
b.Mentions.Invalidate()
b.db.mentionPlain=false
local silent,_,alerted=render("Demo Light","Other",true)
assert(silent=="<Blood Guard> |cff112233|Hplayer:Demo Light|hDemo Light|h|r" and not alerted)
assert(render("Grats Demo","Other")=="Grats Demo" and select(3,render("@demo","Other")))
b.db.mentionPlain=true
b.db.mentionNotice=false
b.db.mentionHighlight=false
now=160
local original,markedAgain,badge=render("Grats Demo","Other",true)
assert(original=="Grats Demo" and not markedAgain and badge and not notice.visible and sounds==before+2)
CreateFrame,UIParent=oldCreate,oldParent
GetTime,PlaySound,ChatFrameUtil=oldTime,oldSound,oldChat
print("Individual mention rendering, links, ambiguity and live sound OK")

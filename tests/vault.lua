local function verify(ok)
  assert(ok)
  passed=passed+1
end
local now=1000
local function client(name,other)
  local e,h,out={},{},{}
  local b={db={},me=name,roster={[other]={index=1,full=other,online=true,rankIndex=1}},
    Security={Budget=function() return true end},Comms={}}
  b.On=function(k,f) e[k]=f end
  b.Comms.On=function(k,f) h[k]=f end
  b.Now=function() return now end
  b.Short=function(s) return s end
  b.Identity=function() return "Guild" end
  b.InGuild=function() return true end
  b.After=function(_,f) f() end
  local function send(kind,...)
    local p={kind}
    for i=1,select("#",...) do p[i+1]=tostring((select(i,...))) end
    out[#out+1]=p
  end
  b.Comms.Broadcast=send
  b.Comms.Whisper=function(to,...) assert(to==other) send(...) end
  b.Comms.Paced=function(to,_,...) b.Comms.Whisper(to,...) end
  local env=setmetatable({visible=true,rank=1,size=98},{__index=_G})
  env.GetTime=b.Now
  env.UnitGUID=function() return name end
  env.GetGuildInfo=function() return "Guild","Member",1 end
  env.GetGuildRosterInfo=function() return other,"Member",env.rank end
  env.GetGuildBankTabInfo=function() return "Trade",1,env.visible end
  env.GetNumGuildBankTabs=function() return 1 end
  env.QueryGuildBankTab=function(t) e.GUILDBANKBAGSLOTS_CHANGED(nil,t) end
  env.GetGuildBankItemInfo=function(_,i) if i<=env.size then return 1,i,false end end
  env.GetGuildBankItemLink=function(_,i) if i<=env.size and not env.busy then return "item:"..(100+i) end end
  b.UI={}
  b.L={}
  local fn=assert(loadfile("Vault.lua"))
  setfenv(fn,env)
  fn("Blacktide",b)
  env.events,env.out,env.v,env.bt=e,out,b.Vault,b
  env.receive=function(p) h[p[1]](other,p[1]=="VQ1" and "GUILD" or "WHISPER",env.remoteKey or "g",unpack(p,2)) end
  return env
end
local a,b=client("Alice","Bob"),client("Bob","Alice")
a.events.GUILDBANKFRAME_OPENED()
verify(#a.v.Latest(1).slots==98)
b.v.Request(1)
a.rank=2
a.receive(b.out[1])
verify(#a.out==0)
a.rank=1
a.receive(b.out[1])
b.receive(a.out[1])
a.receive(b.out[2])
verify(#a.out>2)
for i=#a.out,3,-1 do b.receive(a.out[i]) end
verify(not b.v.Latest(1))
b.receive(a.out[2])
local data=b.v.Latest(1)
verify(data.by=="Alice" and data.slots[98].id==198 and data.slots[98].count==98)
local guard=a.v.Guard("WHISPER","Bob","1")
verify(guard())
a.visible=false
verify(not guard() and not a.v.Latest(1))
a.visible=true
now=1020
a.busy=true
a.events.GUILDBANKBAGSLOTS_CHANGED(nil,1)
verify(a.v.Latest(1).at==1000)
a.busy=false
a.size=0
a.events.GUILDBANKBAGSLOTS_CHANGED(nil,1)
verify(#a.v.Latest(1).slots==0)
a.events.GUILDBANKFRAME_CLOSED()
a.size=3
a.events.GUILDBANKBAGSLOTS_CHANGED(nil,1)
verify(#a.v.Latest(1).slots==0)

local guilds={
  blacktide={key="blacktide",ruleset="RPPVP",displayName="Blacktide"},
  tiderises={key="tiderises",ruleset="RPPVP",displayName="The Tide Rises"},
}
local function company(c,own,remote,who)
  local bt=c.bt
  bt.roster={}
  c.remoteKey=remote
  c.officer=true
  c.rules="RPPVP"
  bt.Config={guilds=guilds}
  bt.RealOfficerSelf=function() return c.officer end
  bt.MyGuildCfg=function() return guilds[own] end
  bt.Ruleset=function() return c.rules end
  bt.IsSisterGuild=function(g) return g==guilds[remote].displayName end
  bt.GuildCfgByName=function(g) if bt.IsSisterGuild(g) then return guilds[remote] end end
  bt.Officers={
    InTouch=function(n) return n==who end,
    CompanyOfficerGuild=function() return guilds[remote].displayName end,
    SisterInTouch=function() return {who} end,
  }
  bt.Fleet={SisterOfficersOnline=function() return {who} end}
end
local x,y=client("Alice","Bob"),client("Bob","Alice")
company(x,"blacktide","tiderises","Bob")
company(y,"tiderises","blacktide","Alice")
x.events.GUILDBANKFRAME_OPENED()
y.v.Request(1,true)
verify(#y.out==1 and y.out[1][1]=="XQ2")
x.rules="HC"
x.receive(y.out[1])
verify(#x.out==0)
x.rules="RPPVP"
x.receive(y.out[1])
verify(#x.out==1)
y.receive(x.out[1])
x.receive(y.out[2])
local queued=x.v.CrossGuard("Bob","XD2","XD2^blacktide^1^RPPVP^1")
verify(queued())
for i=2,#x.out do y.receive(x.out[i]) end
verify(y.v.Remote(1).slots[98].id==198 and not y.v.Latest(1))
y.officer=false
verify(not y.v.Remote(1))
x.events.GUILDBANKBAGSLOTS_CHANGED(nil,1)
verify(not queued())
x.receive(y.out[1])
verify(x.out[#x.out][1]=="XO2")
local function iron(c,other)
  local b=c.bt
  c.officer=false
  c.GetGuildInfo=function() return "Guild","Iron Lord",4 end
  b.RaidTeams={IsLeaderRank=function(rank) return rank=="Iron Lord" end}
  b.Officers.InTouch=function() return false end
  b.Officers.SisterInTouch=function() return {} end
  b.Crew={FRESH=1800,SyncedAt=function() return now-(c.age or 0),nil,"Chief" end}
  b.IsOfficerName=function(n) return n=="Chief" end
  b.Fleet.SisterMembers=function() return {[other]={rank=c.remoteRank or "Iron Lord",online=true}} end
end
local u,v=client("Alice","Bob"),client("Bob","Alice")
company(u,"blacktide","tiderises","Bob")
company(v,"tiderises","blacktide","Alice")
iron(u,"Bob")
iron(v,"Alice")
u.events.GUILDBANKFRAME_OPENED()
v.v.Request(1,true)
verify(#v.out==1)
u.age=1801
u.receive(v.out[1])
verify(#u.out==0)
u.age=0
u.remoteRank="Member"
u.receive(v.out[1])
verify(#u.out==0)
u.remoteRank="Iron Lord"
u.receive(v.out[1])
v.receive(u.out[1])
u.receive(v.out[2])
for i=2,#u.out do v.receive(u.out[i]) end
verify(v.v.Remote(1).by=="Alice")
v.rules="HC"
verify(not v.v.Remote(1) and not v.v.Sister())
v.rules="RPPVP"
verify(v.v.Remote(1).by=="Alice")
v.GetGuildInfo=function() return "Guild","Member",5 end
verify(not v.v.Remote(1))
u.bt.roster.Bob={index=1,full="Bob",online=true,rankIndex=3}
u.GetGuildRosterInfo=function() return "Bob","Iron Lord",3 end
local localGuard=u.v.Guard("WHISPER","Bob","1")
verify(localGuard())
u.GetGuildRosterInfo=function() return "Bob","Member",3 end
verify(not localGuard())
u.visible=false
verify(not localGuard())

-- Render sparse slots and navigate by column, including a cached sister tab.
local cells,window={},nil
local function noop() end
local function widget()
  return setmetatable({
    SetText=function(self,v) self.text=v end,
    SetShown=function(self,v) self.visible=v end,
    IsShown=function(self) return self.visible~=false end,
    CreateTexture=function() return widget() end,
  },{__index=function(_,key) if key~="item" then return noop end end})
end
y.officer=true
y.bt.Main={OpenTab=function(key)
  verify(key=="vault")
  window.OnShowTab()
end}
local searchBox
y.bt.UI.EditBox=function()
  searchBox=widget()
  searchBox.text=""
  searchBox.GetText=function(self) return self.text end
  return searchBox
end
local filters,clearFilters
y.bt.UI.Placeholder=function(_,_,menu,_,clear) filters,clearFilters=menu,clear end
setmetatable(y.bt.L,{__index=function(_,key) return key end})
y.GetItemInfoInstant=function(id)
  if id==108 then return id,nil,nil,nil,nil,0,1 end
  if id==109 then return id,nil,nil,nil,nil,7,12 end
  if id==110 then return id,nil,nil,nil,nil,0,6 end
  return id,nil,nil,nil,nil,12,0
end
y.bt.UI.Button=widget
y.bt.UI.Text=widget
y.bt.Lf=function(k) return k end
y.bt.Font=noop
y.bt.GuildName=function() return "The Tide Rises" end
y.CreateFrame=function(kind)
  if kind=="Frame" then return widget() end
  local cell=widget()
  cells[#cells+1]=cell
  return cell
end
y.GameTooltip={IsOwned=function() return false end,Hide=noop,SetOwner=noop,
  SetHyperlink=function(_,link) y.tip=link end}
y.date=function() return "today" end
y.v.Remote(1).slots={{slot=8,id=108,count=12},{slot=9,id=109,count=2},{slot=10,id=110,count=4}}
window=y.v.Build()
verify(#cells==0)
y.v.Open()
y.v.Open()
verify(#cells==98 and not cells[8].item)
window.onAction("ALT")
verify(not cells[7].item and cells[8].count.text=="12" and cells[8].item.id==108)
window.onAction("RIGHT")
verify(y.tip=="item:108")
local options=filters()
verify(#options==8 and options[1].isChecked() and options[2].keepOpen)
options[2].onClick()
verify(cells[1].item and cells[1].item.id==108 and not cells[2].item)
options[4].onClick()
verify(options[2].isChecked() and options[4].isChecked() and not options[1].isChecked())
verify(cells[3].item and not cells[4].item)
options[2].onClick()
verify(not options[2].isChecked() and cells[1].item.count+cells[2].item.count==6)
options[3].onClick()
verify(not cells[1].item or cells[1].item.id~=108)
options[1].onClick()
verify(options[1].isChecked() and cells[8].item.id==108)
clearFilters()
verify(cells[8].item.id==108)
verify(#y.v.Search("108","consumables")==1 and #y.v.Search("108","quests")==0)
searchBox:SetText("108")
y.v.Refresh(true)
verify(cells[1].item.count==12 and cells[1].item.sources[1].location:find("Blacktide"))
y.rules="HC"
y.v.Refresh()
verify(not cells[1].item)
y.rules="RPPVP"
y.v.Refresh()
verify(cells[1].item.count==12)
y.officer=false
y.v.Refresh()
verify(not cells[1].item and not cells[8].item and not cells[8].icon.visible)

-- Two characters share only account SavedVariables. No source-guild
-- character is online when the receiving guild requests the snapshot.
local source=client("Source","Offline")
local carrier=client("Carrier","Raider")
local raider=client("Raider","Carrier")
company(source,"blacktide","tiderises","Offline")
company(carrier,"tiderises","blacktide","Raider")
company(raider,"tiderises","blacktide","Carrier")
local function account(c,own)
  c.bt.Identity=function(g) return "US:"..c.rules..":Horde:"..(g or own):lower() end
  c.bt.RaidTeams={IsLeaderRank=function(r) return r=="Iron Lord" end}
  c.bt.IsOfficerName=function() return false end
  c.bt.Security.CleanName=function(s) return s end
  c.bt.Officers.SisterInTouch=function() return {} end
end
account(source,"Blacktide")
account(carrier,"The Tide Rises")
account(raider,"The Tide Rises")
source.events.GUILDBANKFRAME_OPENED()
carrier.bt.db=source.bt.db
verify(carrier.v.Remote(1).by=="Source" and not carrier.v.Latest(1))
carrier.officer=false
verify(not carrier.v.Remote(1))
carrier.officer=true
carrier.rules="HC"
verify(not carrier.v.Remote(1))
carrier.rules="RPPVP"
carrier.GetGuildInfo=function() return "The Tide Rises","Iron Lord",1 end
carrier.bt.Lf=function(_,i) return "Tab "..i end
carrier.events.GUILDBANKFRAME_OPENED()
local both=carrier.v.Search("101")
verify(#both==1 and both[1].count==2 and #both[1].sources==2)
verify(both[1].bankTotals["The Tide Rises"]==1 and both[1].bankTotals.Blacktide==1)
carrier.rules="HC"
verify(#carrier.v.Search("101")==0)
carrier.rules="RPPVP"
local function localRoster(c,who)
  c.remoteKey="tiderises"
  c.bt.roster[who]={full=who,index=1,rank="Iron Lord",rankIndex=1,online=true}
  c.GetGuildRosterInfo=function() return who,c.title or "Iron Lord",1 end
end
localRoster(carrier,"Raider")
localRoster(raider,"Carrier")
raider.v.Request(1,true)
verify(#raider.out==1 and raider.out[1][1]=="YQ3")
carrier.title="Member"
carrier.receive(raider.out[1])
verify(#carrier.out==0)
carrier.title="Iron Lord"
carrier.receive(raider.out[1])
raider.receive(carrier.out[1])
carrier.receive(raider.out[2])
local checkAlt=carrier.v.AltGuard("Raider","YD3","YD3^tiderises^1^RPPVP^blacktide^1")
verify(checkAlt())
for i=#carrier.out,2,-1 do raider.receive(carrier.out[i]) end
local copy=raider.v.Remote(1)
verify(copy.by=="Source" and copy.at==now and copy.via=="Carrier" and #copy.slots==98)
raider.receive(raider.out[1])
verify(#raider.out==2)
carrier.title="Member"
verify(not checkAlt())
carrier.title="Iron Lord"
now=now+10
source.size=0
source.events.GUILDBANKBAGSLOTS_CHANGED(nil,1)
verify(not checkAlt() and #carrier.v.Remote(1).slots==0)

-- Regression cases from Hack Hellfury's PR #74, including Forever's
-- unnumbered bank callbacks and different links for the same consumable.
do
  local c=client("Alice","Bob")
  local order={}
  c.GetNumGuildBankTabs=function() return 4 end
  c.GetCurrentGuildBankTab=function() return 3 end
  c.GetGuildBankTabInfo=function(t) return "Raid",1,t~=2 and c.visible end
  c.bt.Lf=function(_,i) return "Tab "..i end
  c.GetItemInfo=function() return "Greater Flask" end
  c.GetGuildBankItemInfo=function(t,i) if i<=2 then return 1,t,false end end
  c.GetGuildBankItemLink=function(t,i)
    if i>2 then return end
    return "|Hitem:400:0:0:0:0:0:0:"..i..":60:1:0:0|h[Greater Flask]|h"
  end
  c.QueryGuildBankTab=function(t)
    order[#order+1]=t
    c.events.GUILDBANKBAGSLOTS_CHANGED()
  end
  c.events.GUILDBANKFRAME_OPENED()
  verify(table.concat(order,",")=="3,1,4")
  verify(c.v.Latest(1) and c.v.Latest(3) and c.v.Latest(4) and not c.v.Latest(2))
  local rows=c.v.Search("FLASK raid")
  verify(#rows==1 and rows[1].count==16 and #rows[1].sources==3)
  verify(#c.v.Search("400")==1 and #c.v.Search("flask ore")==0)
  c.visible=false
  verify(#c.v.Search("flask")==0)
  c.visible=true
  local key=c.v.ItemKey
  verify(key("item:3:1")~=key("item:3:2") and key("item:3:0:1")~=key("item:3:0:2"))
  verify(key("item:3::::::5:1")~=key("item:3::::::5:2"))
  local old=c.v.Latest(4)
  c.events.GUILDBANKFRAME_CLOSED()
  c.QueryGuildBankTab=function() end
  c.events.GUILDBANKFRAME_OPENED()
  verify(c.v.Latest(4)==old)
  local links=c.GetGuildBankItemLink
  local reads=0
  c.GetGuildBankItemLink=function(t,i) if reads>1 then return links(t,i) end end
  c.GetGuildBankItemInfo=function(_,i)
    if i==1 then reads=reads+1 end
    if reads>1 and i<=2 then return 1,2,false end
  end
  c.events.GUILDBANKBAGSLOTS_CHANGED(nil,4)
  verify(reads==2 and c.v.Latest(4).slots[1].count==2)
  c.events.GUILDBANKFRAME_CLOSED()
  local later={}
  c.bt.After=function(_,fn) later[#later+1]=fn end
  c.events.GUILDBANKFRAME_OPENED()
  c.events.GUILDBANKFRAME_CLOSED()
  c.QueryGuildBankTab=function() error("closed bank") end
  later[1]()
  verify(#later==1)
end

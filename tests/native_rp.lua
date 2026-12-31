local function verify(value)
  assert(value)
  passed=passed+1
end
local function client(me,other)
  local handlers,out,boxes={},{},{}
  local guid=me
  local function noop() end
  local function widget()
    return setmetatable({shown=false,text="",ctx={},
      Show=function(s) s.shown=true end,
      Hide=function(s) s.shown=false;s.hide() end,
      HookScript=function(s,k,f) if k=="OnHide" then s.hide=f end end,
      IsShown=function(s) return s.shown end,
      SetText=function(s,t) s.text=t end,GetText=function(s) return s.text end},
      {__index=function() return noop end})
  end
  local b={me=me,db={personalJournal={private="secret"}},UI={},L={native_glance="At first glance"},Comms={},Players={ShowProfile=noop},
    roster={[other]={full=other,index=1,online=true}},Font=noop,Security={Budget=function() return true end},
    Clip=function(s,n) return s:sub(1,n) end,Trim=function(s) return (s:gsub("^%s+",""):gsub("%s+$","")) end,
    InGuild=function() return true end,Identity=function() return "A" end,IsMe=function(n) return n==me end,
    U=function(fn,...) return fn(...) end,Short=function(n) return n end}
  local env=setmetatable({UnitGUID=function() return guid end,GetGuildRosterInfo=function() return other end,
    GetTime=function() return 15 end},{__index=_G})
  b.UI.Window=function() b.win=widget();return b.win end
  b.UI.Button,b.UI.Text=widget,widget
  b.UI.EditBox=function() local w=widget();boxes[#boxes+1]=w;return w end
  b.UI.ScrollEditBox=function() return b.UI.EditBox(),widget() end
  b.Comms.On=function(k,f) handlers[k]=f end
  b.Comms.Whisper=function(to,k,...)
    assert(to==other)
    local v={k}
    for i=1,select("#",...) do v[i+1]=tostring((select(i,...))) end
    out[#out+1]=v
  end
  b.Comms.Paced=function(to,_,...) b.Comms.Whisper(to,...) return true end
  b.receive=function(p,dist) handlers[p[1]](other,dist or "WHISPER","A",unpack(p,2)) end
  b.out,b.boxes,b.env=out,boxes,env
  b.switch=function(n) guid=n end
  local hooks={}
  b.tip={lines={},HookScript=function(_,event,fn) hooks[event]=fn end,GetUnit=function() return other,"mouseover" end,
    AddLine=function(t,s) t.lines[#t.lines+1]=s end,Show=noop,IsShown=function() return true end}
  b.hover=function() hooks.OnTooltipSetUnit(b.tip) end
  b.reset=function() hooks.OnHide(b.tip) end
  b.roster[other].guid=other
  b.After=function(_,f) f() end
  b.UnitFullName=function() return other end
  b.RPFields=function() return {} end
  b.Security.CleanText=function(s,len) return (s or ""):sub(1,len) end
  env.GameTooltip=b.tip
  env.TooltipDataProcessor=false
  env.UnitIsPlayer=function() return true end
  env.UnitGUID=function(unit) if unit=="mouseover" then return other end return guid end
  for _,file in ipairs({"LibDeflate.lua","Compression.lua","NativeRP.lua"}) do
    setfenv(assert(loadfile(file)),env)("Test",b)
  end
  return b
end
local a,b=client("Alice","Bob"),client("Bob","Alice")
a.NativeRP.Open()
a.boxes[1]:SetText("River")
a.boxes[2]:SetText(" |Tfake|t ")
a.boxes[7]:SetText("Chapter one\n"..table.concat((function()
  local t={} for i=1,250 do t[i]=tostring(i*i) end return t
end)(),","))
a.win.ctx.onAction("ACCEPT")
verify(not a.NativeRP.Read("Alice").shared and a.NativeRP.Read("Alice").NT=="/Tfake/t")
a.switch("Alt")
verify(not a.NativeRP.Read("Alice"))
a.switch("Alice")
local refresh=0
b.NativeRP.Request("Alice",function() refresh=refresh+1 end)
a.receive(b.out[1])
verify(#a.out==0)
a.NativeRP.Open()
verify(a.boxes[1].text=="River")
a.win.ctx.onAction("ALT")
a.win.ctx.onAction("ACCEPT")
a.receive(b.out[1],"GUILD")
verify(#a.out==0)
a.receive(b.out[1])
verify(#a.out>1)
local guard=a.NativeRP.Guard("Bob","NPD1")
verify(guard())
a.Identity=function() return "B" end
a.receive(b.out[1])
verify(not guard() and #a.out==tonumber(a.out[1][5]))
a.Identity=function() return "A" end
for i=#a.out,2,-1 do b.receive(a.out[i]) end
verify(not b.NativeRP.Read("Alice") and refresh==0)
b.receive(a.out[1])
local d=b.NativeRP.Read("Alice")
verify(d.NA=="River" and d.HI==a.boxes[7].text and refresh==1)
verify(not b.db.nativeProfiles and not d.private and not d.shared)
b.NativeRP.Close()
verify(not b.NativeRP.Read("Alice"))
a.env.GetGuildRosterInfo=function() return "Other" end
verify(not guard())
a.env.GetGuildRosterInfo=function() return "Bob" end
a.NativeRP.Open()
a.win.ctx.onAction("ALT")
a.win.ctx.onAction("ACCEPT")
verify(not guard() and not a.NativeRP.Read("Alice").shared)

local z=client("Writer","Visitor")
z.NativeRP.Open()
z.boxes[1]:SetText("Original")
z.win.ctx.onAction("ALT")
z.win.ctx.onAction("ACCEPT")
local queued=z.NativeRP.Guard("Visitor","NPD1")
verify(queued())
z.RPFields=function() return {NA="Captain",HI="External",AE="Amber",unrelated="ignored"} end
verify(z.NativeRP.Import() and not z.NativeRP.Read("Writer") and not queued())
local copy=z.db.nativeImports.Writer
verify(copy.NA=="Captain" and copy.HI=="External" and copy.AE=="Amber" and not copy.shared and not copy.unrelated)
z.receive({"NGQ1","1"})
z.receive({"NPQ1","2"})
verify(#z.out==0 and z.db.nativeProfiles.Writer.NA=="Original")
z.switch("Other")
z.RPFields=function() return {NA="Writer",NH="Surname"} end
verify(not z.NativeRP.Import() and not z.db.nativeImports.Other)
z.switch("Writer")
verify(z.NativeRP.Read("Writer").NA=="Original")

local x,y=client("Writer","Visitor"),client("Visitor","Writer")
x.NativeRP.Open()
x.boxes[1]:SetText("Navigator")
x.boxes[5]:SetText("Looking for the shore")
x.boxes[7]:SetText("Private long story")
x.win.ctx.onAction("ACCEPT")
y.hover()
x.receive(y.out[1])
verify(#x.out==0)
x.NativeRP.Open()
x.win.ctx.onAction("ALT")
x.win.ctx.onAction("ACCEPT")
x.receive(y.out[1])
verify(#x.out==1 and x.out[1][1]=="NGD1" and not table.concat(x.out[1]):find("story"))
y.reset()
y.receive(x.out[1])
verify(#y.tip.lines==0)
y.hover()
x.receive(y.out[2])
y.receive(x.out[2])
verify(#y.tip.lines==2 and y.tip.lines[1]=="Navigator" and y.tip.lines[2]=="Looking for the shore")
y.hover()
verify(#y.out==2 and #y.tip.lines==2)
y.reset()
y.RPFields=function() return {PE="Copper ring",HI="Private long story"} end
y.hover()
verify(#y.out==2 and y.tip.lines[4]=="Copper ring")

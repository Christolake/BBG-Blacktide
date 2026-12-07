local addon = ... or "BlacktideDev"
local BT={}
assert(loadfile("Heraldry.lua"))(addon,BT)
local H=BT.Heraldry
local n=0
local function eq(a,b) assert(a==b,tostring(a).." != "..tostring(b));n=n+1 end
eq(H.Color("#abcDEF"),"ABCDEF")
eq(H.Color("bad"),nil);eq(H.Color("AABBCC|"),nil)
eq(H.Text("Artissanus Gherræ"),"Artissanus Gherræ")
eq(H.Text("|a\nBlacktide"),"aBlacktide")
eq(#H.Text(string.rep("a",28)),24)
eq(H.Text(string.rep("æ",28)),string.rep("æ",24))
eq(H.Tabard({style=0}).style,0);eq(H.Tabard({style=256}),nil);eq(H.Tabard({style=1.5}),nil)
local t={style=42,bg="123456",bd="ABCDEF",ec="999999"}
local d=H.Resolve({shape="round",bg="#AA0000",rivets=false,relief=false},t)
eq(d.style,42);eq(d.bg,"AA0000");eq(d.bd,"ABCDEF");eq(d.ec,"999999");eq(d.fallback,false)
eq(d.rivets,false);eq(d.relief,false)
eq(H.Resolve({source="sun"},t).style,nil)
eq(H.Resolve({},nil).fallback,true)
eq(H.Normalize({shape="../bad",material="oops",font="no"}).shape,"shield")
eq(H.Normalize({shape="../bad",material="oops",font="no"}).material,"iron")
-- Renderer mock: verify layers use only whitelisted paths, correct atlas crop,
-- tint, visibility, and reset of texcoords when switching back to a sample.
local function region()
  local r={}
  local methods={"SetAllPoints","SetSize","SetPoint","SetColorTexture","SetWidth","SetWordWrap","SetShadowColor","SetShadowOffset","SetTextColor","ClearAllPoints"}
  for _,m in ipairs(methods) do r[m]=function()end end
  function r:SetTexture(v)self.texture=v end
  function r:SetVertexColor(...) self.color={...} end
  function r:SetTexCoord(...) self.coords={...} end
  function r:SetShown(v) self.shown=v end
  function r:SetText(v)self.text=v end
  function r:SetFont()return true end
  r.CreateTexture=region;r.CreateFontString=region
  return r
end
CreateFrame=region
local f=H.Create({},256)
local resolved=H.Render(f,{shape="diamond",material="oak",text="TTR",relief=false},t)
eq(f.body.texture,"Interface\\AddOns\\"..addon.."\\Media\\Heraldry\\diamond_oak")
eq(f.emblem.coords[1],10/16);eq(f.emblem.coords[3],2/16)
eq(f.label.text,"TTR");eq(f.shadow.shown,false)
H.Render(f,{source="sun",label=false,rivets=false},t)
eq(f.emblem.coords[1],0);eq(f.emblem.coords[2],1);eq(f.rivets.shown,false);eq(f.label.shown,false)
eq(f.emblem.texture,"Interface\\AddOns\\"..addon.."\\Media\\pins\\inti")
print("Heraldry: "..n.." checks passed")

-- Exercise the editor against addon-owned widget stand-ins. No production
-- storage, credentials, transport or authority APIs are present.
local win,buttons,events
buttons,events={},{}
local function widget()
  local w=region()
  w.scripts={}
  function w:SetText(v) self.text=v;if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end end
  function w:GetText() return self.text or "" end
  function w:SetLabel(v) self.value=v end
  function w:SetScript(k,v) self.scripts[k]=v end
  w.HookScript=w.SetScript
  function w:SetFocus()self.focus=true end
  function w:HasFocus()return self.focus end
  function w:ClearFocus()
    local focused=self.focus;self.focus=false
    if focused and self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
  end
  function w:Hide()self.shown=false;if self.scripts.OnHide then self.scripts.OnHide(self) end end
  function w:Show()self.shown=true end
  function w:IsShown()return self.shown end
  for _,m in ipairs({"SetJustifyH","SetBackdropBorderColor","SetBackdropColor","SetMaxLetters","HighlightText"})do w[m]=function()end end
  return w
end
local guild="Artissanus Gherræ"
BT.db={unchanged=true}
BT.GuildName=function()return guild end
BT.Identity=function()return "sample-realm"end
BT.Plates={MyTabard=function()return t end}
BT.Print=function()end
BT.On=function(event,fn)events[event]=fn end
BT.UI={Box=widget,Text=widget,EditBox=widget,Button=function(_,_,_,_,fn)
  local b=widget();b.click=fn;buttons[#buttons+1]=b;return b
end,Window=function()
  win=widget();win.title=widget();win.content=widget();win.ctx={};return win
end}
assert(loadfile("HeraldryUI.lua"))(addon,BT)
BT.HeraldryPreview.Open()
eq(win:IsShown(),true);eq(win.title.text,"Warcrest Forge | LOCAL PREVIEW")
win.ctx.onAction("DOWN");win.ctx.onAction("RIGHT")
win.ctx.onAction("ALT")
eq(BT.db.heraldryPreview["sample-realm:Artissanus Gherræ"].shape,"round")
eq(BT.db.unchanged,true)
win.ctx.onAction("BACK");eq(win:IsShown(),false)
BT.HeraldryPreview.Open();win.ctx.onAction("ALT")
eq(BT.db.heraldryPreview["sample-realm:Artissanus Gherræ"].shape,"round")
win.ctx.onAction("ALT2");win.ctx.onAction("ALT")
eq(BT.db.heraldryPreview["sample-realm:Artissanus Gherræ"].shape,"shield")
guild="Blacktide";events.PLAYER_GUILD_UPDATE();eq(win:IsShown(),false)
BT.HeraldryPreview.Open();win.ctx.onAction("ALT")
eq(BT.db.heraldryPreview["sample-realm:Blacktide"].text,"Blacktide")
eq(BT.db.heraldryPreview["sample-realm:Artissanus Gherræ"].text,"Artissanus Gherræ")
print("Heraldry engine + editor: "..n.." checks passed")

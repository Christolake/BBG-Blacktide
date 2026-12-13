-- UI wiring test. Frame stubs only; no credentials, network or real guild.
local function noop() end
local frames,events,windows={}, {}, {}
local M={}
local function widget(kind)
  local w=setmetatable({kind=kind,shown=true,enabled=true,text="",points={}}, {__index=M})
  frames[#frames+1]=w
  return w
end
function M:SetPoint(...) self.points={...} end
function M:SetWidth(n) self.width=n end
function M:SetJustifyH() end
function M:SetText(v) self.text=v end
function M:GetText() return self.text end
function M:SetLabel(v) self.text=v end
function M:SetEnabled(v) self.enabled=v end
function M:IsEnabled() return self.enabled end
function M:SetShown(v) self.shown=v end
function M:IsShown() return self.shown end
function M:Show() self.shown=true end
function M:Hide() self.shown=false;if self.onHide then self.onHide() end end
function M:HookScript(event,fn) if event=="OnHide" then self.onHide=fn end end
function M:SetScript() end
function M:SetMaxLetters() end
function M:SetPassword() end
function M:SetMultiLine() end
function M:ClearFocus() end
function M:SetFocus() end
function M:HighlightText() end
function M:SetPadKey(v) self.pad=v end
local UI={
  Window=function(name,w,h,title,opts)
    local f=widget("Window");f.title=widget("Title");f.content=widget("Content");f.ctx={};f.opts=opts;f.w=w;f.h=h
    windows[name]=f;return f
  end,
  Text=function() return widget("Text") end,
  EditBox=function() return widget("EditBox") end,
  ScrollEditBox=function() return widget("EditBox"),widget("ScrollFrame") end,
  Button=function(_,w,h,_,fn) local f=widget("Button");f.width=w;f.click=fn;return f end,
}
local cfg={key="blacktide",company="blacktide",displayName="Blacktide"}
local change="renewal"
local requests,signed=0,0
local lang="en"
local b={DevAuthenticated=function()return true end,UI=UI,db={},me="Example Officer",Config={guilds={blacktide=cfg}},
  ResolveLang=function()return lang end,RealOfficerSelf=function()return true end,
  On=function(name,fn)events[name]=fn end,After=noop,Print=noop,Now=function()return 1 end,
  GuildName=function()return "Blacktide" end,MyGuildCfg=function()return cfg end,
  RequestRoster=function()requests=requests+1 end,
  Officers={Full=function(n)return n end},Fleet={TrustStamp=noop,Id=noop},
  Trust={Domain=function()return "domain" end,Enabled=function()return true end,
    Status=function()return {active=true,expires=100000} end,
    IsAdmitted=function()return true end,RosterStatus=function()return {active=true,expires=100000} end,
    RosterNames=function()return {"Example Officer"} end,LocalRosterChange=function()return change end,
    LocalDelegation=function()return {} end,SignOwnRoster=function(_,done)signed=signed+1;change="current";done(true) end}}
GetGuildInfo=function()return "Blacktide","Officer",1 end
InCombatLockdown=function()return false end
local base=arg and arg[1] and arg[1].."/" or ""
assert(loadfile(base.."Fonts.lua"))("Blacktide",b)
assert(loadfile(base.."TrustSetup.lua"))("Blacktide",b)
assert(loadfile(base.."TrustRenewal.lua"))("Blacktide",b)
local function find(kind,text)
  for _,f in ipairs(frames) do if f.kind==kind and f.text==text then return f end end
end
local function contains(text)
  for _,f in ipairs(frames) do if f.kind=="Text" and f.text:find(text,1,true) then return true end end
end
if base~="" then
  b.TrustSetup.Preview("officer")
  assert(windows.BlacktideTrustSetup.opts.contentTop>=86)
  windows.BlacktideTrustSetup.ctx.onAction("BACK")
  b.TrustRenewal.Preview("broken")
  assert(contains("An officer lost access"))
  find("Button","Check Again").click()
  assert(contains("Checked. This is a sample list.") and requests==0)
  find("Button","Sign & Share Officer List").click()
  assert(contains("All up to date.") and not find("Button","Sign & Share Officer List").enabled and signed==0)
  assert(contains("The Tide Rises: 90"))
  find("Button","Close").click()
  assert(not windows.BlacktideTrustRenewal:IsShown())
  print("BST preview buttons and no real actions smoke OK")
  return
end
-- The large crest extends 76 px below the window's top edge: content begins below it.
b.TrustSetup.Open()
assert(windows.BlacktideTrustSetup.opts.contentTop>=86)
assert(contains("Welcome to the Company"))
windows.BlacktideTrustSetup.ctx.onAction("BACK")
b.TrustRenewal.Open()
local win=windows.BlacktideTrustRenewal
assert(win.opts.contentTop>=86)
assert(find("Button","Close").pad=="PAD2")
local refresh=find("Button","Check Again")
assert(refresh and refresh.pad=="PAD3")
refresh.click()
assert(requests==1 and contains("Status checked.") and signed==0)
win.ctx.onAction("ALT")
assert(requests==2 and signed==0)
find("Button","Sign & Share Officer List").click()
assert(signed==1 and contains("All up to date.") and not find("Button","Sign & Share Officer List").enabled)
find("Button","Close").click()
assert(not win:IsShown())
change=nil
b.TrustRenewal.Open()
assert(contains("Not ready.") and not find("Button","Sign & Share Officer List").enabled)
lang="es";b.TrustRenewal.Open()
assert(find("Button","Cerrar") and find("Button","Comprobar"))
win.ctx.onAction("BACK")
assert(not win:IsShown())
print("BST windows layout, refresh, close and gamepad smoke OK")

-- The native UI is read-only; Blacktide's own bindings must follow its mode.
-- This mock checks our code, not Blizzard's secure execution or taint.
local frames,events,bindings={}, {}, {}
local nativeOn,combat,activeFrame=false,false,nil
local driverCount,dispatches,notices,nativeWrites=0,0,0,0
local function noop() end
local function forbid() nativeWrites=nativeWrites+1;error("native focus mutation") end
local region={GetAlpha=function() return 1 end,SetAlpha=forbid}
SmartNavigation={Pointer=region}
local nativeFrame={FrameGlow=region,GetCenter=function() return 100,0 end,
  GetEffectiveScale=function() return 1 end,IsShown=function() return true end,
  GetFocusFrameRoot=function(self) return self end,GetChildren=function() return {} end}
GamepadMode={FrameControlsManager={GetActiveFrame=function() return activeFrame end,
  SetUIFocusState=forbid,ToggleUIFocus=forbid}}
InputUtil={IsGamepadUIEnabled=function() return nativeOn end}
C_GamePad=nil
InCombatLockdown=function() return combat end
GetTime=function() return 1 end
CreateFrame=function(_,name)
  local f={scripts={},SetAttribute=noop,RegisterEvent=noop,RegisterForClicks=noop,
    EnableGamePadStick=function(self,on) self.sticks=on end}
  f.SetScript=function(self,event,fn) self.scripts[event]=fn end
  frames[#frames+1]=f
  if name=="BlacktideGPDriver" then driverCount=driverCount+1 end
  return f
end
RegisterStateDriver=noop
ClearOverrideBindings=function() assert(not combat);bindings={} end
SetOverrideBindingClick=function(_,_,key,button) assert(not combat);bindings[key]=button end
local b={db={gamepad="auto"},UI={PadChanged=noop,PadScroll=noop},On=function(e,fn) events[e]=fn end,
  L={gp_blizzard_bug="notice"},Print=function() notices=notices+1 end,Err=function(_,err) error(err) end}
assert(loadfile("GamePad.lua"))("BlacktideDev",b)
local gp=b.GamePad
local ctx={frame={GetCenter=function() return 0,0 end,GetEffectiveScale=function() return 1 end},
  onAction=function() dispatches=dispatches+1 end}
local function update()
  for _,f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f,.2) end end
end
-- Desktop / inactive gamepad: no secure driver and no overrides.
gp.Push(ctx);assert(driverCount==0 and next(bindings)==nil and not gp.HasFocus(ctx.frame))
gp.Dispatch("ACCEPT");assert(dispatches==0)
update()
-- UI switches on while a window is already open.
nativeOn=true;update();assert(driverCount==1 and bindings.PAD1 and gp.HasFocus(ctx.frame))
gp.Dispatch("ACCEPT");assert(dispatches==1)
local focused,filtered=false,false
local field={HasFocus=function() return focused end,ClearFocus=function() focused=false end}
b.UI.ActiveSearch=function(frame)
  assert(frame==ctx.frame)
  return {edit=field,focus=function() focused=true end,filter=function() filtered=true end}
end
update();assert(bindings.PADFORWARD=="BlacktideGP_SEARCH_FILTER")
gp.Dispatch("SEARCH_FILTER");assert(filtered)
gp.Dispatch("VIEW");assert(focused and not gp.Yielded())
update();assert(not bindings.PADFORWARD)
gp.Dispatch("BACK");assert(not focused)
b.UI.ActiveSearch=nil
update();assert(not bindings.PADFORWARD)
-- Native focus takes priority, then View returns to the addon's own bindings.
activeFrame=nativeFrame;update();assert(gp.Yielded() and not bindings.PAD1 and bindings.PADBACK)
gp.Dispatch("VIEW");assert(not gp.Yielded() and bindings.PAD1)
local oldBag=ContainerFrameCombinedBags
ContainerFrameCombinedBags=setmetatable({IsVisible=function() return true end},{__index=nativeFrame})
activeFrame=nil;update()
assert(gp.Yielded() and not bindings.PAD1 and gp.ReturnKey()=="PADLTRIGGER")
gp.Pop(ctx);gp.Push(ctx)
assert(gp.Yielded() and not gp.HasFocus(ctx.frame))
gp.Dispatch("VIEW");update();assert(gp.HasFocus(ctx.frame))
ContainerFrameCombinedBags=oldBag;activeFrame=nativeFrame;update()
assert(gp.Yielded())
gp.Dispatch("VIEW")
-- Never change the native pointer, glow or legend (forbid() would fail apply).
-- A combat transition drops our bindings using the secure state driver in-game.
combat=true;bindings={};events.PLAYER_REGEN_DISABLED();gp.Dispatch("ACCEPT");assert(dispatches==1)
combat=false;events.PLAYER_REGEN_ENABLED();assert(bindings.PAD1)
nativeOn=false;update();assert(next(bindings)==nil and not gp.HasFocus(ctx.frame))
-- Forced off, even if native gamepad is on.
nativeOn=true;b.db.gamepad="off";gp.Reapply();assert(next(bindings)==nil)
b.db.gamepad="auto";gp.Reapply();assert(bindings.PAD1)
gp.Pop(ctx);assert(next(bindings)==nil)
-- A passive window (the call for help after a death) never takes the
-- controller by itself: A stays the game's, View stays the game's popup's.
local popup=true
StaticPopup1={IsShown=function() return popup end}
activeFrame=nil
local pctx={passive=true,frame={GetCenter=function() return 0,0 end,GetEffectiveScale=function() return 1 end},
  onAction=function() dispatches=dispatches+1 end}
gp.Push(pctx);update()
assert(gp.Yielded() and not bindings.PAD1 and not bindings.PADBACK and not gp.HasFocus(pctx.frame))
assert(gp.ReturnKey()==nil)
activeFrame=nativeFrame;update()
assert(gp.Yielded() and bindings.PADLTRIGGER=="BlacktideGP_VIEW" and not bindings.PADBACK and gp.ReturnKey()=="PADLTRIGGER")
activeFrame=nil;popup=false;update()
assert(gp.Yielded() and bindings.PADBACK=="BlacktideGP_VIEW" and not bindings.PAD1 and gp.ReturnKey()=="PADBACK")
gp.Dispatch("VIEW");assert(not gp.Yielded() and bindings.PAD1 and gp.HasFocus(pctx.frame))
gp.Dispatch("VIEW");assert(gp.Yielded() and not bindings.PAD1 and bindings.PADBACK)
gp.Pop(pctx);assert(next(bindings)==nil)
StaticPopup1=nil
local reader={frame=pctx.frame,passive=true,waitForView=true}
gp.Push(ctx);gp.Push(reader)
assert(gp.Top()==ctx and gp.HasFocus(ctx.frame))
gp.Pop(ctx)
assert(gp.Top()==reader and gp.Yielded() and not bindings.PAD1)
gp.Dispatch("VIEW");assert(gp.HasFocus(reader.frame))
gp.Pop(reader);assert(next(bindings)==nil)
-- Error diagnosis is informational only; unrelated errors not swallowed.
for _,f in ipairs(frames) do
  local fn=f.scripts.OnEvent
  if fn then
    fn(f,"ADDON_ACTION_FORBIDDEN","OtherAddon","SetPreferredGamepadInteractTarget")
    fn(f,"ADDON_ACTION_FORBIDDEN","BlacktideDev","SpellStopCasting")
    fn(f,"ADDON_ACTION_FORBIDDEN","BlacktideDev","SetPreferredGamepadInteractTarget")
    fn(f,"ADDON_ACTION_FORBIDDEN","BlacktideDev","SetPreferredGamepadInteractTarget")
  end
end
assert(notices==1 and nativeWrites==0)
-- Simulate the third-page capture without modifying the native indicators.
local oldRadial,oldSlash,oldCreate=GamepadRadial,SlashCmdList,CreateFrame
local listener,labels,opened,queue=nil,{}, {},{}
local function toggle(self,on) self.visible=on end
local function shown(self) return self.visible end
CreateFrame=function()
  listener={SetFrameStrata=function(self,s) self.strata=s end,SetPropagateKeyboardInput=function(_,on) assert(on) end,
    EnableGamePadButton=noop,SetScript=function(self,k,v) self[k]=v end,
    Show=function(self) toggle(self,true) end, Hide=function(self) toggle(self,false) end,IsShown=shown,
    CreateFontString=function()
      local t={SetPoint=noop,SetWidth=noop,SetShown=toggle,SetText=function(self,s) labels[s]=self end}
      return t
    end}
  return listener
end
local function indicator()
  return {IsShown=function() return true end,Label={GetText=function(self) return self.text end}}
end
local selector={IndicatorLeft=indicator(),IndicatorRight=indicator()}
local r={visible=true,IsShown=shown,Hide=function(self) toggle(self,false) end,
  ContextActionSelector=selector,PageIndicatorRight={GetAtlas=function(self) return self.atlas end}}
for i=1,8 do r["Segment"..i]={IsShown=shown,visible=i==1 or i==2 or i==5} end
GamepadRadial=r
b.Main={Open=function() assert(not r.visible);opened.left=true end}
b.After=function(_,fn) queue[#queue+1]=fn end
SlashCmdList={}
update();assert(not listener)
r.PageIndicatorRight.atlas="gamepad-radialgamemenu-cursorbg-neutral"
update();assert(listener.visible and labels.Blacktide.visible and not labels["Whisper Messenger"].visible)
assert(listener.strata=="FULLSCREEN_DIALOG")
local function press(key)
  listener:OnGamePadButtonDown(key)
  while #queue>0 do table.remove(queue,1)() end
  update()
end
press("PADDRIGHT");press("PADDUP");assert(r.visible)
press("PADDLEFT");assert(opened.left and not listener.visible)
SlashCmdList.WHISPERMESSENGER=function() assert(not r.visible);opened.right=true end
r.visible=true;selector.IndicatorRight.Label.text="Reserved"
update();press("PADDRIGHT");assert(r.visible and not labels["Whisper Messenger"].visible)
selector.IndicatorRight.Label.text=nil
combat=true;update();assert(not listener.visible)
combat=false;update();assert(labels["Whisper Messenger"].visible)
listener:OnGamePadButtonDown("PADDRIGHT")
r.Segment3.visible=true
table.remove(queue,1)();update();assert(not opened.right and not listener.visible)
r.Segment3.visible=false;update();press("PADDRIGHT")
assert(opened.right and not listener.visible and next(bindings)==nil)
GamepadRadial,SlashCmdList,CreateFrame=oldRadial,oldSlash,oldCreate
print("Gamepad isolation smoke OK")

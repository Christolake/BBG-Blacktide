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
-- Native focus takes priority, then View returns to the addon's own bindings.
activeFrame=nativeFrame;update();assert(gp.Yielded() and not bindings.PAD1 and bindings.PADBACK)
gp.Dispatch("VIEW");assert(not gp.Yielded() and bindings.PAD1)
-- Never change the native pointer, glow or legend (forbid() would fail apply).
-- A combat transition drops our bindings using the secure state driver in-game.
combat=true;bindings={};events.PLAYER_REGEN_DISABLED();gp.Dispatch("ACCEPT");assert(dispatches==1)
combat=false;events.PLAYER_REGEN_ENABLED();assert(bindings.PAD1)
nativeOn=false;update();assert(next(bindings)==nil and not gp.HasFocus(ctx.frame))
-- Forced off, even if native gamepad is on.
nativeOn=true;b.db.gamepad="off";gp.Reapply();assert(next(bindings)==nil)
b.db.gamepad="auto";gp.Reapply();assert(bindings.PAD1)
gp.Pop(ctx);assert(next(bindings)==nil)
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
print("Gamepad isolation smoke OK")

local ADDON, BT = ...

-- ============================================================================
--  GamePad: navigation for every Blacktide window.
--
--  While a Blacktide window has the controller, the D-pad / left stick / face
--  buttons / shoulder buttons are temporarily bound ("override bindings") to
--  invisible buttons that forward the press as an ACTION to the top window:
--
--     UP DOWN LEFT RIGHT   D-pad or left stick (the right stick scrolls: UP / DOWN)
--     ACCEPT  (A / Cross)  BACK (B / Circle)  ALT (X / Square)  ALT2 (Y / Triangle)
--     PREV NEXT            left / right shoulder  -> switch tabs
--     View                 hand the controller to the game's windows and back
--
--  WoW Forever's own gamepad interface keeps a list of the GAME's windows (bags,
--  character...). Our windows are NOT put in that list: calling its manager
--  from addon code taints the game's window closing (ADDON_ACTION_FORBIDDEN
--  SetPreferredGamepadInteractTarget, as Improved Forever notes too). It is
--  only READ: when one of the game's windows takes the controller, ours gives
--  it up; View takes it back. Our windows draw a focus glow like the game's (in our own shape) and
--  cursor art themselves (UI.lua).
--
--  Safety: a secure state driver clears all our bindings the moment combat
--  starts, so the gamepad is never left hijacked while you are fighting.
-- ============================================================================
local GP = {}
BT.GamePad = GP

local KEYS = {
  UP = { "PADDUP" },          -- (the sticks: captured while ours has the controller, see below)
  DOWN = { "PADDDOWN" },
  LEFT = { "PADDLEFT" },
  RIGHT = { "PADDRIGHT" },
  ACCEPT = { "PAD1" },
  BACK = { "PAD2" },
  ALT = { "PAD3" },
  ALT2 = { "PAD4" },
  PREV = { "PADLSHOULDER" },
  NEXT = { "PADRSHOULDER" },
  LTRIG = { "PADLTRIGGER" },  -- (a window's own sections: Campfire's; the one towards an open game window stays its hand-over)
  RTRIG = { "PADRTRIGGER" },
  VIEW = { "PADBACK" },
  SEARCH_FILTER = { "PADFORWARD" },
  MENU = { "PADRSTICK" },     -- right stick click (R3): a view's extra menu (filters...)
}

local stack = {}
local driver
local applied = false
local yielded = false        -- the game's windows have the controller (only View is ours)

-- the game's own gamepad interface (WoW Forever) is the style in use
local function nativeAvailable()
  return InputUtil ~= nil and InputUtil.IsGamepadUIEnabled ~= nil
end
function GP.NativeOn()
  if not nativeAvailable() or (BT.db and BT.db.gamepad == "off") then return false end
  local ok, on = pcall(InputUtil.IsGamepadUIEnabled)
  return ok and on == true
end

function GP.UIActive()
  local mode = BT.db and BT.db.gamepad or "auto"
  if mode == "on" then return true end
  if mode == "off" then return false end
  if nativeAvailable() then return GP.NativeOn() end
  if C_GamePad and C_GamePad.IsEnabled then
    local ok, enabled = pcall(C_GamePad.IsEnabled)
    if ok and enabled then return true end
  end
  if GetCVar then
    local ok, v = pcall(GetCVar, "GamePadEnable")
    if ok and (v == "1" or v == 1 or v == true) then return true end
  end
  return false
end

-- the window (ctx) that has the controller
function GP.Top() return stack[#stack] end
-- the game's windows have the controller (ours waits: View / LT / RT)
function GP.Yielded() return yielded end

-- does this window have the controller right now? (glow, cursor, hint bar)
function GP.HasFocus(frame)
  if yielded or #stack == 0 or not applied or not GP.UIActive() then return false end
  local top = stack[#stack]
  return frame == nil or (top and top.frame == frame) or false
end

local function changed()
  if BT.UI and BT.UI.PadChanged then BT.UI.PadChanged() end
end

local apply, clear, gameFocus, hadGame
local searchBound=false
local function activeSearch()
  local top=GP.Top()
  return top and BT.UI and BT.UI.ActiveSearch and BT.UI.ActiveSearch(top.frame)
end

-- View: give the controller to the game's windows, or take it back
local function toggleView()
  if InCombatLockdown() or not applied or not GP.UIActive() then return end
  yielded = not yielded
  apply()
  changed()
end

function GP.Dispatch(action)
  if (action=="LEFT" or action=="RIGHT") and GamepadRadial and GamepadRadial:IsShown() then return end
  if not applied or not GP.UIActive() or InCombatLockdown() or #stack == 0 then return end
  if not yielded and not (action=="VIEW" and gameFocus()) and (action=="VIEW" or action=="SEARCH_FILTER" or action=="BACK") then
    local s=activeSearch()
    if s then
      if action=="VIEW" then s.focus();return end
      if action=="SEARCH_FILTER" then s.filter();return end
      if s.edit:HasFocus() then s.edit:ClearFocus();return end
    end
  end
  if action == "VIEW" then toggleView() return end
  if yielded then return end
  local top = stack[#stack]
  if top and top.onAction then
    local ok, err = pcall(top.onAction, action)
    if not ok then BT.Err("gamepad " .. action, err) end
  end
end

local function ensureDriver()
  if driver then return end
  driver = CreateFrame("Frame", "BlacktideGPDriver", UIParent, "SecureHandlerStateTemplate")
  driver:SetAttribute("_onstate-btcombat", [[
    if newstate == "c" then self:ClearBindings() end
  ]])
  RegisterStateDriver(driver, "btcombat", "[combat] c; n")
  for action in pairs(KEYS) do
    local b = CreateFrame("Button", "BlacktideGP_" .. action, UIParent)
    b:RegisterForClicks("AnyUp")
    b:SetScript("OnClick", function() GP.Dispatch(action) end)
  end
end

-- the game window that has the game's focus (read only), when one is open
gameFocus=function()
  if not GP.NativeOn() then return nil end
  local m = GamepadMode and GamepadMode.FrameControlsManager
  if m and m.GetActiveFrame then
    local ok, f = pcall(m.GetActiveFrame, m)
    if ok and f and f.GetCenter and f.IsShown and f:IsShown()
      and (not f.IsVisible or f:IsVisible()) then return f end
  end
  -- The combined backpack can be visible before the focus manager reports it.
  local bag=ContainerFrameCombinedBags
  if bag and bag.GetCenter and bag.IsVisible and bag:IsVisible() then return bag end
  bag=ContainerFrame1
  if bag and bag.GetCenter and bag.IsVisible and bag:IsVisible() then return bag end
  return nil
end

-- Which side the game's focused window is on, seen from ours: "left" /
-- "right" (the game's own windows switch with LT / RT that way), or nil.
local function gameSide()
  local g = gameFocus()
  local top = stack[#stack]
  local w = top and top.frame
  if not (g and w and w.GetCenter) then return nil end
  local gx = g:GetCenter()
  local wx = w:GetCenter()
  if not gx or not wx then return nil end
  gx = gx * g:GetEffectiveScale()
  wx = wx * w:GetEffectiveScale()
  return (gx < wx) and "left" or "right"
end

-- The button that brings the controller back to our window while the game's
-- windows have it (shown on our window): the trigger towards ours, or View.
function GP.ReturnKey()
  local side = gameFocus() and gameSide()
  if side == "left" then return "PADRTRIGGER" end      -- the game's window is on the left: RT comes back right
  if side == "right" then return "PADLTRIGGER" end
  local top = stack[#stack]
  if top and top.passive and not GP.PassiveBack() then return nil end
  return "PADBACK"
end

-- A PASSIVE window (ctx.passive: the call-for-help window after a death)
-- appears without the controller, like the game's own popups: a press meant
-- for the game (A to jump) never lands on it by surprise. View takes it -
-- unless one of the game's popups (Release Spirit) is up: View is the game's
-- focus button for that one, and from there LT / RT reaches ours.
local function popupShown()
  for i = 1, 4 do
    local p = _G["StaticPopup" .. i]
    if p and p.IsShown and p:IsShown() then return true end
  end
  return false
end
function GP.PassiveBack()
  local top = stack[#stack]
  return (top and top.passive and yielded and not gameFocus() and not popupShown()) and true or false
end

-- Never change the native pointer, glow or input legend, even temporarily.
-- They belong to Blizzard's focus/binding machinery. Our own cursor and
-- window glow are independent; both can be visible while switching focus.
-- The right stick, while ours has the controller: a frame of ours takes it
-- (OnGamePadStick), so the camera doesn't turn while it scrolls our list.
-- The LEFT stick is never ours: the handler says "not handled" (returns
-- true, as the game's own InputAxisBinding does), so the character still
-- walks with it.
local sticks = { lx = 0, ly = 0, ry = 0, t = 0 }
local stickFrame = CreateFrame("Frame", "BlacktideGPSticks", UIParent)
stickFrame:SetScript("OnGamePadStick", function(_, stick, x, y)
  if stick == "Right" or stick == "Camera" then
    sticks.t = GetTime()
    sticks.ry = tonumber(y) or 0
    return false                                   -- handled: the camera stays still
  end
  return true                                      -- the left stick: the character's
end)
-- (setting the handler switches the capture on: off until it is wanted)
if stickFrame.EnableGamePadStick then pcall(stickFrame.EnableGamePadStick, stickFrame, false) end
local stickOn = false
local function captureSticks(on)
  on = on and true or false
  if on == stickOn or not stickFrame.EnableGamePadStick then return end
  if on and InCombatLockdown() then return end          -- (letting go always works: never stuck in a fight)
  stickOn = on
  pcall(stickFrame.EnableGamePadStick, stickFrame, on)
  if not on then sticks.lx, sticks.ly, sticks.ry = 0, 0, 0 end
end

function apply()
  if InCombatLockdown() then return end
  if #stack == 0 or not GP.UIActive() then clear(); return end
  ensureDriver()
  ClearOverrideBindings(driver)
  local side = gameFocus() and gameSide()
  captureSticks(not yielded and GP.UIActive())
  -- given to the game's windows: only View and the trigger towards ours stay
  -- ours (to take it back)
  if yielded then
    local top = stack[#stack]
    if not (top and top.passive) or GP.PassiveBack() then
      pcall(SetOverrideBindingClick, driver, true, "PADBACK", "BlacktideGP_VIEW")
    end
    if side then
      pcall(SetOverrideBindingClick, driver, true, side == "left" and "PADRTRIGGER" or "PADLTRIGGER", "BlacktideGP_VIEW")
    end
    applied = true
    return
  end
  -- ours has it: the trigger towards the game's window hands it over
  if side then
    pcall(SetOverrideBindingClick, driver, true, side == "left" and "PADLTRIGGER" or "PADRTRIGGER", "BlacktideGP_VIEW")
  end
  -- the top window may send a button straight to one of its secure buttons
  -- (protected actions such as guild invites need a real button press)
  local top = stack[#stack]
  local secure = (top and top.secure) or {}
  local search=activeSearch()
  searchBound=not not (search and not search.edit:HasFocus())
  local handOver = side and (side == "left" and "PADLTRIGGER" or "PADRTRIGGER")
  for action, keys in pairs(KEYS) do
    for _, key in ipairs(keys) do
      if key ~= handOver and (action~="SEARCH_FILTER" or searchBound) then
        pcall(SetOverrideBindingClick, driver, true, key, secure[action] or ("BlacktideGP_" .. action))
      end
    end
  end
  applied = true
end

function clear()
  if driver and not InCombatLockdown() then ClearOverrideBindings(driver) end
  applied = false
  captureSticks(false)
end

function GP.Push(ctx)
  for i = #stack, 1, -1 do
    if stack[i] == ctx then table.remove(stack, i) end
  end
  -- A proximity reader must never take focus from an open addon window.
  if ctx.waitForView and #stack>0 then
    table.insert(stack,1,ctx)
    changed()
    return
  end
  local native=gameFocus()
  local keepNative=native and (#stack==0 or yielded or native~=hadGame)
  stack[#stack + 1] = ctx
  hadGame=native
  yielded = not not (ctx.passive or keepNative)
  apply()
  changed()
end

function GP.Pop(ctx)
  local wasTop=GP.Top()==ctx
  for i = #stack, 1, -1 do
    if stack[i] == ctx then table.remove(stack, i) end
  end
  if #stack == 0 then
    clear()
    hadGame = nil
    yielded = false
  else
    if wasTop and GP.Top().waitForView then yielded=true end
    apply()
  end
  changed()
end

-- A change of the "gamepad" setting takes effect immediately.
function GP.Reapply()
  if #stack > 0 then
    clear()
    apply()
  end
  changed()
end

BT.On("PLAYER_REGEN_DISABLED", function() applied = false; captureSticks(false) end)
BT.On("PLAYER_REGEN_ENABLED", function()
  if #stack > 0 and not applied then apply() end
end)

-- ---------------------------------------------------------------------------
--  Watching (only while a Blacktide window is open):
--   * a game window takes the controller (bags opened with the pad...):
--     ours gives it up; when the game has none any more, ours takes it back
--   * the right stick: scrolls (UP / DOWN), held = repeats
-- ---------------------------------------------------------------------------
-- The sticks are READ every frame from the controller's state
-- (C_GamePad.GetDeviceMappedState: what the game's own InputAxisBinding uses).
-- OnGamePadStick only fires when a stick MOVES: a stick held still at the same
-- tilt sends nothing, so events alone can't tell "held" from "let go". The
-- event frame above is still on while ours has the controller: that is what
-- keeps the sticks away from the camera. Stick names: "Movement" / "Camera"
-- (also "Left" / "Right" on some clients).
local stickIndex = { left = 1, right = 2 }
local function findStickIndexes()
  if not (C_GamePad and C_GamePad.StickIndexToConfigName) then return end
  for i = 0, 3 do
    local ok, name = pcall(C_GamePad.StickIndexToConfigName, i)
    if ok and type(name) == "string" and not (issecretvalue and issecretvalue(name)) then
      if name == "Movement" or name == "Left" then stickIndex.left = i + 1 end
      if name == "Camera" or name == "Right" then stickIndex.right = i + 1 end
    end
  end
end
pcall(findStickIndexes)

local function pollSticks()
  if not (C_GamePad and C_GamePad.GetDeviceMappedState) then return false end
  local ok, st = pcall(C_GamePad.GetDeviceMappedState)
  if not ok or type(st) ~= "table" or type(st.sticks) ~= "table" then return false end
  local r = st.sticks[stickIndex.right]
  if type(r) == "table" then sticks.ry = tonumber(r.y) or 0 end
  sticks.t = GetTime()
  return true
end

local function rightStickY() return sticks.ry end


local lastActive = nil
local lastSide = nil
local lastBack = false
local scrollAcc = 0          -- rows the right stick has "earned" but not scrolled yet
GP.debug = false
local since = 0
-- Forever reuses its eight segments on every page. Match both the active
-- page dot and the Clock / Calendar / PvP layout without reading translated text.
local radialHints, leftHint, rightHint, held
local function thirdPage(r)
  if not (r and r:IsShown() and r.PageIndicatorRight and r.PageIndicatorRight.GetAtlas
      and r.PageIndicatorRight:GetAtlas()=="gamepad-radialgamemenu-cursorbg-neutral") then return end
  for i=1,8 do
    local segment=r["Segment"..i]
    if not segment or segment:IsShown()~=(i==1 or i==2 or i==5) then return end
  end
  return r.ContextActionSelector
end
local function vacant(indicator)
  local label=indicator and indicator.Label
  if not label or not indicator:IsShown() then return false end
  local text=label:GetText()
  return not (issecretvalue and issecretvalue(text)) and (text==nil or text=="")
end
local function hint(anchor,text)
  local label=radialHints:CreateFontString(nil,"OVERLAY","GameFontNormal")
  label:SetPoint("CENTER",anchor,"CENTER")
  label:SetWidth(146)
  label:SetText(text)
  return label
end
local function shortcuts(r)
  if not BT.db or InCombatLockdown() or not GP.UIActive() then return end
  local c=thirdPage(r)
  if not c or not c.IndicatorLeft or not c.IndicatorRight then return end
  local wm=SlashCmdList and SlashCmdList.WHISPERMESSENGER
  return c,vacant(c.IndicatorLeft) and BT.Main and BT.Main.Open,
    vacant(c.IndicatorRight) and type(wm)=="function" and wm
end
local function press(_,button)
  if held or (button~="PADDLEFT" and button~="PADDRIGHT") then return end
  local r=GamepadRadial
  local _,left,right=shortcuts(r)
  local open
  if button=="PADDLEFT" then open=left else open=right end
  if not open then return end
  held=true
  -- Let the current input finish before opening another controller window.
  BT.After(0,function()
    if GamepadRadial~=r then return end
    local _,l,h=shortcuts(r)
    if (button=="PADDLEFT" and l~=open) or (button=="PADDRIGHT" and h~=open) then return end
    radialHints:Hide()
    r:Hide()
    BT.After(0,function()
      if not InCombatLockdown() and not r:IsShown() then open() end
    end)
  end)
end
local function radialUpdate()
  local c,left,right=shortcuts(GamepadRadial)
  if not left and not right then
    if radialHints then radialHints:Hide() end
    held=nil
    return
  end
  if not radialHints then
    -- Own the prompts and listener. Do not change the game's labels,
    -- register an input group or install any override bindings.
    radialHints=CreateFrame("Frame",nil,UIParent)
    -- The native DIALOG backdrop fades to black over lower-level labels.
    radialHints:SetFrameStrata("FULLSCREEN_DIALOG")
    radialHints:SetPropagateKeyboardInput(true)
    radialHints:EnableGamePadButton(true)
    radialHints:SetScript("OnGamePadButtonDown",press)
    radialHints:SetScript("OnGamePadButtonUp",function() held=nil end)
    leftHint=hint(c.IndicatorLeft,"Blacktide")
    rightHint=hint(c.IndicatorRight,"Whisper Messenger")
  end
  leftHint:SetShown(not not left)
  rightHint:SetShown(not not right)
  radialHints:Show()
end
local watch = CreateFrame("Frame")
watch:SetScript("OnUpdate", function(_, elapsed)
  if (GamepadRadial and GamepadRadial:IsShown()) or (radialHints and radialHints:IsShown()) then radialUpdate() end
  if #stack == 0 or InCombatLockdown() then return end
  since = since + elapsed
  if since >= 0.15 then
    since = 0
    -- the game's "Gamepad UI" option switched on / off: legend, glow and icons follow
    local active = GP.UIActive()
    if active ~= lastActive then
      lastActive = active
      if not active then yielded = false end
      apply()
      changed()
    end
    local game = gameFocus()
    if game and game~=hadGame and not yielded then        -- a game window just took it
      yielded = true
      apply()
      changed()
    elseif not game and yielded and hadGame and not (stack[#stack] and stack[#stack].passive) then   -- the game's windows closed
      yielded = false
      apply()
      changed()
    end
    local back = GP.PassiveBack()                       -- (a passive window: View free or the game's popup's)
    if back ~= lastBack then
      lastBack = back
      apply()
      changed()
    end
    local side = game and gameSide() or nil
    local search=active and not yielded and activeSearch()
    local bindFilter=not not (search and not search.edit:HasFocus())
    if game~=hadGame or side ~= lastSide or (not yielded and bindFilter~=searchBound) then                             -- re-aim LT / RT
      lastSide = side
      apply()
      changed()
    end
    hadGame = game

  end
  -- The right stick SCROLLS (the scroll bar moves, like the mouse wheel); it
  -- never moves the selection - that is the D-pad's job. Analog: 20 % dead
  -- zone, speed with the square of the tilt, from ~3 to ~45 rows a second,
  -- times the frame's time. Back to the centre = stops at once.
  if yielded or not GP.UIActive() then scrollAcc = 0 return end
  local now = GetTime()
  if not pollSticks() and now - sticks.t > 0.3 then sticks.ry = 0 end    -- (events only: no news = centred)
  local DEAD = 0.20
  local ry = sticks.ry
  if math.abs(ry) <= DEAD then scrollAcc = 0 return end
  local s = (math.abs(ry) - DEAD) / (1 - DEAD)
  local speed = 3 + 42 * s * s                                             -- rows a second
  scrollAcc = scrollAcc + (ry > 0 and -1 or 1) * speed * elapsed          -- (stick up = scroll up)
  local rows = scrollAcc > 0 and math.floor(scrollAcc) or -math.floor(-scrollAcc)
  if rows ~= 0 then
    scrollAcc = scrollAcc - rows
    local top = stack[#stack]
    local done = top and top.frame and BT.UI.PadScroll(top.frame, rows)
    if GP.debug then BT.Print(string.format("[pad] right stick y=%.2f -> scroll %d row(s) %s", ry, rows, done and "" or "(nothing to scroll)")) end
  end
end)

do
  local ev = CreateFrame("Frame")
  pcall(ev.RegisterEvent, ev, "INPUT_DEVICE_INTERFACE_TRANSITION")
  ev:SetScript("OnEvent", function()
    if not GP.NativeOn() then yielded = false end
    GP.Reapply()
  end)
end

-- one line for /bt gamepad status (what the controller support sees)
function GP.Status()
  local g = gameFocus()
  local top = stack[#stack]
  return string.format("gamepad UI: %s | native style: %s | game window focused: %s | our windows open: %d (top: %s) | our bindings: %s%s | right stick y: %.2f",
    tostring(GP.UIActive()), tostring(GP.NativeOn()),
    g and (g.GetName and g:GetName() or "?") or "none",
    #stack, top and top.frame and top.frame.GetName and (top.frame:GetName() or "?") or "none",
    tostring(applied), yielded and " (given to the game: View takes it back)" or "", rightStickY())
end

-- ---------------------------------------------------------------------------
--  WoW Forever's own gamepad bug (Stanzilla/WoWUIBugs #896, open): after an
--  addon has run anything at all (even a slash command), closing a menu or a
--  panel with the gamepad UI on can make the game's action bar call a
--  protected function "from" that addon (SetPreferredGamepadInteractTarget).
--  The game can attribute the block to an addon absent from the stack; it happens with dozens of addons
--  and the face buttons / D-pad may stop until a /reload. We can't prevent it
--  from an addon: we say what it is, once per session.
-- ---------------------------------------------------------------------------
do
  local told = false
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("ADDON_ACTION_FORBIDDEN")
  ev:SetScript("OnEvent", function(_, _, addon, fn)
    if told or addon ~= ADDON or type(fn) ~= "string" or not fn:find("SetPreferredGamepadInteractTarget", 1, true) then return end
    told = true
    BT.Print(BT.L.gp_blizzard_bug)
  end)
end

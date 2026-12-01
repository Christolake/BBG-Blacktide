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
--  it up; View takes it back. Our windows draw the game's own focus glow and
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
  VIEW = { "PADBACK" },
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
  if yielded or #stack == 0 then return false end
  local top = stack[#stack]
  return frame == nil or (top and top.frame == frame) or false
end

local function changed()
  if BT.UI and BT.UI.PadChanged then BT.UI.PadChanged() end
end

local apply, clear

-- View: give the controller to the game's windows, or take it back
local function toggleView()
  if InCombatLockdown() then return end
  yielded = not yielded
  apply()
  changed()
end

function GP.Dispatch(action)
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
local function gameFocus()
  local m = GamepadMode and GamepadMode.FrameControlsManager
  if not (m and m.GetActiveFrame) then return nil end
  local ok, f = pcall(m.GetActiveFrame, m)
  if ok and f and f.IsShown and f:IsShown() and f.GetCenter then return f end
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
  return "PADBACK"
end

-- While ours has the controller, the game's own focus (its yellow cursor, the
-- focused window's glow and button legend) is made invisible, so only ours
-- shows; it comes back as soon as the controller goes back. Only their
-- transparency is changed: the game's focus manager is never called.
local dimmed = {}            -- region -> its alpha before
local function dimOne(f)
  if not (f and f.GetAlpha and f.SetAlpha) or dimmed[f] ~= nil then return end
  local ok, a = pcall(f.GetAlpha, f)
  if ok and type(a) == "number" and a > 0 then
    dimmed[f] = a
    pcall(f.SetAlpha, f, 0)
  end
end
local function undim()
  for f, a in pairs(dimmed) do pcall(f.SetAlpha, f, a) end
  wipe(dimmed)
end
local function dimGame()
  undim()
  local nav = _G.SmartNavigation
  dimOne(nav and nav.Pointer)
  local g = gameFocus()
  if not g then return end
  local ok, root = pcall(function() return g.GetFocusFrameRoot and g:GetFocusFrameRoot() end)
  root = (ok and root) or g
  dimOne(root.FrameGlow)
  if root ~= g then dimOne(g.FrameGlow) end
  for _, w in ipairs({ g, root }) do
    for _, child in ipairs({ w:GetChildren() }) do
      local name = child.GetName and child:GetName()
      if name and name:find("inputLegend$") and child:IsShown() then dimOne(child) end
    end
  end
end

-- The sticks, while ours has the controller: a frame of ours takes them
-- (OnGamePadStick), so the game's windows and the camera don't get them.
-- Right stick: scroll (Up / Down); left stick: move like the D-pad.
local sticks = { lx = 0, ly = 0, ry = 0, t = 0 }
local stickFrame = CreateFrame("Frame", "BlacktideGPSticks", UIParent)
stickFrame:SetScript("OnGamePadStick", function(_, stick, x, y)
  sticks.t = GetTime()
  if stick == "Right" or stick == "Camera" then
    sticks.ry = tonumber(y) or 0
  elseif stick == "Left" or stick == "Movement" then
    sticks.lx, sticks.ly = tonumber(x) or 0, tonumber(y) or 0
  end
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
  ensureDriver()
  if InCombatLockdown() then return end
  ClearOverrideBindings(driver)
  if BT.db and BT.db.gamepad == "off" then
    applied = false
    captureSticks(false)
    return
  end
  local side = gameFocus() and gameSide()
  captureSticks(not yielded and GP.UIActive())
  -- given to the game's windows: only View and the trigger towards ours stay
  -- ours (to take it back)
  if yielded then
    undim()
    pcall(SetOverrideBindingClick, driver, true, "PADBACK", "BlacktideGP_VIEW")
    if side then
      pcall(SetOverrideBindingClick, driver, true, side == "left" and "PADRTRIGGER" or "PADLTRIGGER", "BlacktideGP_VIEW")
    end
    applied = true
    return
  end
  -- ours has it: the trigger towards the game's window hands it over, and
  -- the game's focus is dimmed
  if side then
    pcall(SetOverrideBindingClick, driver, true, side == "left" and "PADLTRIGGER" or "PADRTRIGGER", "BlacktideGP_VIEW")
    dimGame()
  else
    undim()
  end
  -- the top window may send a button straight to one of its secure buttons
  -- (protected actions such as guild invites need a real button press)
  local top = stack[#stack]
  local secure = (top and top.secure) or {}
  for action, keys in pairs(KEYS) do
    for _, key in ipairs(keys) do
      pcall(SetOverrideBindingClick, driver, true, key, secure[action] or ("BlacktideGP_" .. action))
    end
  end
  applied = true
end

function clear()
  if driver and not InCombatLockdown() then ClearOverrideBindings(driver) end
  applied = false
  undim()
  captureSticks(false)
end

function GP.Push(ctx)
  for i = #stack, 1, -1 do
    if stack[i] == ctx then table.remove(stack, i) end
  end
  stack[#stack + 1] = ctx
  yielded = false                     -- a window just opened: it takes the controller
  apply()
  changed()
end

function GP.Pop(ctx)
  for i = #stack, 1, -1 do
    if stack[i] == ctx then table.remove(stack, i) end
  end
  if #stack == 0 then
    clear()
    yielded = false
  else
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
local function rightStickY() return sticks.ry end

local hadGame = false
local lastSide = nil
local stickDir, stickNext = nil, 0
local since = 0
local watch = CreateFrame("Frame")
watch:SetScript("OnUpdate", function(_, elapsed)
  if #stack == 0 or InCombatLockdown() then return end
  since = since + elapsed
  if since >= 0.15 then
    since = 0
    local game = GP.NativeOn() and gameFocus() ~= nil
    if game and not hadGame and not yielded then        -- a game window just took it
      yielded = true
      apply()
      changed()
    elseif not game and yielded and hadGame then        -- the game's windows closed
      yielded = false
      apply()
      changed()
    end
    local side = game and gameSide() or nil
    if side ~= lastSide then                             -- re-aim LT / RT
      lastSide = side
      apply()
      changed()
    end
    hadGame = game
    -- (the game may show its glow / cursor again: keep them hidden while ours has it)
    if not yielded then
      for f in pairs(dimmed) do
        local ok, a = pcall(f.GetAlpha, f)
        if ok and type(a) == "number" and a > 0 then pcall(f.SetAlpha, f, 0) end
      end
    end
  end
  -- the sticks (only while ours has the controller): right = scroll, left =
  -- like the D-pad; held = repeats
  if yielded or not GP.UIActive() then stickDir = nil return end
  local now = GetTime()
  if now - sticks.t > 0.3 then sticks.lx, sticks.ly, sticks.ry = 0, 0, 0 end   -- (no news: centred)
  local dir
  if math.abs(sticks.ry) > 0.45 then
    dir = sticks.ry > 0 and "UP" or "DOWN"
  elseif math.max(math.abs(sticks.lx), math.abs(sticks.ly)) > 0.55 then
    if math.abs(sticks.ly) >= math.abs(sticks.lx) then dir = sticks.ly > 0 and "UP" or "DOWN"
    else dir = sticks.lx > 0 and "RIGHT" or "LEFT" end
  end
  if dir ~= stickDir then
    stickDir = dir
    stickNext = now + 0.35
    if dir then GP.Dispatch(dir) end
  elseif dir and now >= stickNext then
    stickNext = now + 0.08
    GP.Dispatch(dir)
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

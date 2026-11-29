local ADDON, BT = ...

-- ============================================================================
--  GamePad: navigation for every Blacktide window.
--
--  While a Blacktide window is open, the D-pad / left stick / face buttons /
--  shoulder buttons are temporarily bound ("override bindings") to invisible
--  buttons that forward the press as an ACTION to the top-most window:
--
--     UP DOWN LEFT RIGHT   D-pad or left stick
--     ACCEPT  (A / Cross)  BACK (B / Circle)  ALT (X / Square)  ALT2 (Y / Triangle)
--     PREV NEXT            left / right shoulder  -> switch tabs
--     PAGEUP PAGEDOWN      right stick up / down  -> scroll a page
--
--  Safety: a secure state driver clears all our bindings the moment combat
--  starts, so the gamepad is never left hijacked while you are fighting.
--  The addon never touches Blizzard's context menus (only its own windows),
--  which keeps it compatible with gamepad UI addons.
-- ============================================================================
local GP = {}
BT.GamePad = GP

local KEYS = {
  UP = { "PADDUP", "PADLSTICKUP" },
  DOWN = { "PADDDOWN", "PADLSTICKDOWN" },
  LEFT = { "PADDLEFT", "PADLSTICKLEFT" },
  RIGHT = { "PADDRIGHT", "PADLSTICKRIGHT" },
  ACCEPT = { "PAD1" },
  BACK = { "PAD2" },
  ALT = { "PAD3" },
  ALT2 = { "PAD4" },
  PREV = { "PADLSHOULDER" },
  NEXT = { "PADRSHOULDER" },
  PAGEUP = { "PADRSTICKUP" },
  PAGEDOWN = { "PADRSTICKDOWN" },
}

local stack = {}
local driver
local applied = false
local yielded = false        -- (native UI) another window has the game's focus

function GP.UIActive()
  local mode = BT.db and BT.db.gamepad or "auto"
  if mode == "on" then return true end
  if mode == "off" then return false end
  if GP.NativeOn and GP.NativeOn() then return true end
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

function GP.Dispatch(action)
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

local function apply()
  ensureDriver()
  if InCombatLockdown() then return end
  ClearOverrideBindings(driver)
  if BT.db and BT.db.gamepad == "off" then
    applied = false
    return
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

local function clear()
  if driver and not InCombatLockdown() then ClearOverrideBindings(driver) end
  applied = false
end

function GP.Push(ctx)
  for i = #stack, 1, -1 do
    if stack[i] == ctx then table.remove(stack, i) end
  end
  stack[#stack + 1] = ctx
  if not applied or ctx.secure or (stack[#stack - 1] and stack[#stack - 1].secure) then apply() end
end

function GP.Pop(ctx)
  for i = #stack, 1, -1 do
    if stack[i] == ctx then table.remove(stack, i) end
  end
  if #stack == 0 then clear(); yielded = false elseif ctx.secure or stack[#stack].secure then apply() end
end

-- A change of the "gamepad" setting takes effect immediately.
function GP.Reapply()
  if #stack > 0 then
    clear()
    apply()
  end
end

BT.On("PLAYER_REGEN_DISABLED", function() applied = false end)
BT.On("PLAYER_REGEN_ENABLED", function()
  if #stack > 0 and not applied then apply() end
end)

-- ============================================================================
--  The game's own gamepad interface (WoW Forever: Options > Gamepad interface)
--
--  The game keeps a list of open windows: the one it focuses glows gold, and
--  the View button moves the focus to the next window (bags, character...).
--  An addon window has to announce itself (FrameShown / FrameHidden), which
--  the game allows out of combat only (since build 70707). So, like
--  Goldwright / Kinship RP:
--   * every Blacktide window joins the list a frame after it shows and leaves
--     it a frame after it hides (from an OnUpdate of our own, never C_Timer);
--     all of them leave as combat starts and open ones join again after it;
--   * our button bindings above are only active while the game's focus is on
--     a Blacktide window: View to the bags and the controller is the game's
--     again; View back and the window takes it again;
--   * B on the window goes to SmartNavigationCloseHandler (we hide it
--     ourselves; the game must never click our close button: taint).
--  Nothing here runs with mouse and keyboard, or on clients without it.
-- ============================================================================
local N = { windows = {}, ctxOf = {} }
GP.native = N

local function nativeAvailable()
  return GamepadMode ~= nil and GamepadMode.FrameControlsManager ~= nil
    and InputUtil ~= nil and InputUtil.IsGamepadUIEnabled ~= nil
end

-- the game's gamepad interface style is the one in use
function GP.NativeOn()
  if not nativeAvailable() or (BT.db and BT.db.gamepad == "off") then return false end
  local ok, on = pcall(InputUtil.IsGamepadUIEnabled)
  return ok and on == true
end

-- the game refuses an addon's calls to its gamepad interface right now
local function restricted()
  if C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive and Enum and Enum.AddOnRestrictionType then
    local ok, on = pcall(C_RestrictedActions.IsAddOnRestrictionActive, Enum.AddOnRestrictionType.Combat)
    if ok and on then return true end
  end
  return InCombatLockdown() and true or false
end

local function manager() return GamepadMode.FrameControlsManager end

function N.Update()
  if not nativeAvailable() then return end
  local m = manager()
  local blocked = restricted()
  local on = GP.NativeOn()
  for frame, listed in pairs(N.windows) do
    local want = on and frame:IsShown()
    if want and not listed and not blocked then
      N.windows[frame] = true
      pcall(m.FrameShown, m, frame)
    elseif not want and listed and not blocked then
      N.windows[frame] = false
      pcall(m.FrameHidden, m, frame)
    end
  end
end

local nextFrame = CreateFrame("Frame")
nextFrame:Hide()
nextFrame:SetScript("OnUpdate", function(self)
  self:Hide()
  local ok, err = pcall(N.Update)
  if not ok then BT.Err("gamepad native", err) end
end)
function N.Schedule() nextFrame:Show() end

-- every window leaves the list before the combat restriction comes
function N.LeaveForCombat()
  if not nativeAvailable() then return end
  local m = manager()
  for frame, listed in pairs(N.windows) do
    if listed then
      N.windows[frame] = false
      pcall(m.FrameHidden, m, frame)
      if SmartNavigation and SmartNavigation.RemovePanelInfo then pcall(SmartNavigation.RemovePanelInfo, SmartNavigation, frame) end
    end
  end
end

-- A Blacktide window (UI.Window, the menu): joins the game's list while open.
function GP.Native(frame, ctx)
  if not nativeAvailable() or N.ctxOf[frame] then return end
  N.windows[frame] = false
  N.ctxOf[frame] = ctx
  frame:HookScript("OnShow", N.Schedule)
  frame:HookScript("OnHide", N.Schedule)
  frame.SmartNavigationCloseHandler = function()
    frame:Hide()
    return true
  end
  frame.UnfocusGamepad = function() N.Schedule() end
  N.Schedule()
end

-- the window the game's gamepad focus is on (nil: none)
local function activeFrame()
  local m = nativeAvailable() and manager()
  if not (m and m.GetActiveFrame) then return nil end
  local ok, f = pcall(m.GetActiveFrame, m)
  return ok and f or nil
end

-- our buttons still get the keys (the game may bind its own over ours)
local function allOurs()
  for _, key in ipairs({ "PAD1", "PAD2", "PADDDOWN" }) do
    local action = GetBindingAction(key, true) or ""
    if not action:find("Blacktide", 1, true) then return false end
  end
  return true
end

-- Watch the game's focus while a Blacktide window is open.
local watch = CreateFrame("Frame")
local since = 0
watch:SetScript("OnUpdate", function(_, elapsed)
  since = since + elapsed
  if since < 0.15 then return end
  since = 0
  if #stack == 0 or InCombatLockdown() or not GP.NativeOn() then return end
  local act = activeFrame()
  local mine = act and N.ctxOf[act]
  if act and not mine then
    if not yielded then          -- View moved the focus to another window
      yielded = true
      clear()
      if BT.UI and BT.UI.PadChanged then BT.UI.PadChanged() end
    end
    return
  end
  if mine and stack[#stack] ~= mine then
    GP.Push(mine)                -- View moved between two Blacktide windows
    if BT.UI and BT.UI.PadChanged then BT.UI.PadChanged() end
  end
  if yielded or not applied or not allOurs() then
    yielded = false
    apply()
    if BT.UI and BT.UI.PadChanged then BT.UI.PadChanged() end
  end
end)

-- is the controller ours right now? (hint bars show only then)
function GP.HasFocus(frame)
  if yielded then return false end
  if not GP.NativeOn() then return true end
  local act = activeFrame()
  return act == nil or act == frame or (N.ctxOf[act] ~= nil and frame == nil)
end

do
  local ev = CreateFrame("Frame")
  for _, e in ipairs({ "INPUT_DEVICE_INTERFACE_TRANSITION", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
                       "ADDON_RESTRICTION_STATE_CHANGED", "PLAYER_ENTERING_WORLD" }) do
    pcall(ev.RegisterEvent, ev, e)
  end
  ev:SetScript("OnEvent", function(_, event, a1, a2)
    if event == "PLAYER_REGEN_DISABLED" then
      N.LeaveForCombat()
    elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
      local E = Enum or {}
      local combat = E.AddOnRestrictionType and E.AddOnRestrictionType.Combat
      local activating = E.AddOnRestrictionState and E.AddOnRestrictionState.Activating
      if combat ~= nil and a1 == combat and a2 == activating then N.LeaveForCombat() else N.Schedule() end
    elseif event == "INPUT_DEVICE_INTERFACE_TRANSITION" then
      -- leaving the gamepad style, the game forgets its window list itself
      if not GP.NativeOn() then
        for frame in pairs(N.windows) do N.windows[frame] = false end
        yielded = false
      end
      N.Schedule()
      GP.Reapply()
      if BT.UI and BT.UI.PadChanged then BT.UI.PadChanged() end
    else
      N.Schedule()
    end
  end)
end

-- one line for /bt gamepad (what the controller support sees)
function GP.Status()
  if not nativeAvailable() then return "native gamepad UI: not on this client | our bindings: " .. tostring(applied) end
  local mine = {}
  for frame, listed in pairs(N.windows) do
    if frame:IsShown() then mine[#mine + 1] = (frame:GetName() or "?") .. (listed and " (listed)" or " (not listed)") end
  end
  local act = activeFrame()
  return string.format("native UI: %s | combat: %s | focus: %s | our windows: %s | our bindings: %s%s",
    GP.NativeOn() and "on" or "off", restricted() and "yes" or "no",
    act and (act.GetName and act:GetName() or "?") or "none",
    #mine > 0 and table.concat(mine, ", ") or "none", tostring(applied), yielded and " (yielded)" or "")
end

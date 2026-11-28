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

function GP.UIActive()
  local mode = BT.db and BT.db.gamepad or "auto"
  if mode == "on" then return true end
  if mode == "off" then return false end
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
  if #stack == 0 then clear() elseif ctx.secure or stack[#stack].secure then apply() end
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

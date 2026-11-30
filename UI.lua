local ADDON, BT = ...

-- ============================================================================
--  UI toolkit (red Blacktide skin)
--  Everything is built from plain frames (no Blizzard dropdowns or templates
--  that gamepad users can't navigate). Lists, tabs and menus are driven by
--  BT.GamePad through the same "actions" the mouse uses.
-- ============================================================================
local UI = { refreshers = {} }
BT.UI = UI

local WHITE = "Interface\\Buttons\\WHITE8x8"
-- the game's own window pieces (tinted with the guild colors)
local DIALOG_BG = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark"
local DIALOG_EDGE = "Interface\\DialogFrame\\UI-DialogBox-Border"
local TIP_EDGE = "Interface\\Tooltips\\UI-Tooltip-Border"
local HEADER = "Interface\\DialogFrame\\UI-DialogBox-Header"
local HILITE = "Interface\\Buttons\\ButtonHilight-Square"
local C = {
  bg = { 0.035, 0.02, 0.02, 0.97 },
  panel = { 0.07, 0.035, 0.035, 0.92 },
  border = { 0.80, 0.14, 0.14, 1 },
  borderDim = { 0.42, 0.07, 0.07, 1 },
  accent = { 0.98, 0.86, 0.60 },
  text = { 0.95, 0.92, 0.86 },
  dim = { 0.66, 0.58, 0.55 },
  sel = { 0.75, 0.12, 0.12, 0.38 },
  hover = { 1, 1, 1, 0.07 },
  btn = { 0.22, 0.05, 0.05, 1 },
  btnHover = { 0.40, 0.08, 0.08, 1 },
  btnActive = { 0.55, 0.10, 0.10, 1 },
  plaque = { 0.13, 0.035, 0.035, 1 },
  tint = { 0.80, 0.60, 0.60, 0.78 }, -- multiplies the game's dark dialog background (alpha: see-through)
  head = { 0.45, 0.06, 0.06, 0.55 },
  thumb = { 0.85, 0.15, 0.15, 0.85 },
  tabOn = { 0.35, 0.06, 0.06, 1 }, tabOnBorder = { 1, 0.25, 0.2, 1 },
  tabOff = { 0.09, 0.03, 0.03, 1 }, tabOffBorder = { 0.55, 0.09, 0.09, 1 },
  edge = { 0.85, 0.16, 0.14 },        -- banner lines / glow
}
UI.colors = C
UI.WHITE = WHITE

-- ---------------------------------------------------------------------------
--  Controller button icons (the game's own art: Xbox / PlayStation / Switch,
--  whichever controller the game shows). Hint texts keep their "[A] Send"
--  form in Locale.lua; UI.PadText turns the [..] parts into icons.
-- ---------------------------------------------------------------------------
local PAD_FALLBACK = {
  PAD1 = "gamepad-xbox1-buttona-normal", PAD2 = "gamepad-xbox1-buttonb-normal",
  PAD3 = "gamepad-xbox1-buttonx-normal", PAD4 = "gamepad-xbox1-buttony-normal",
  PADLSHOULDER = "gamepad-xbox1-trigger-lb-normal", PADRSHOULDER = "gamepad-xbox1-trigger-rb-normal",
  PADDUP = "gamepad-xbox1-dpadup-normal", PADDDOWN = "gamepad-xbox1-dpaddown-normal",
  PADDLEFT = "gamepad-xbox1-dpadleft-normal", PADDRIGHT = "gamepad-xbox1-dpadright-normal",
  PADRSTICK = "gamepad-xbox1-stick-r3-normal", DPAD = "gamepad-xbox1-dpadall-normal",
  PADLTRIGGER = "gamepad-xbox1-trigger-lt-normal", PADRTRIGGER = "gamepad-xbox1-trigger-rt-normal",
  PADBACK = "gamepad-xbox1-view-normal",
}
local function atlasExists(a)
  if type(a) ~= "string" or a == "" then return false end
  if not (C_Texture and C_Texture.GetAtlasInfo) then return true end
  local ok, info = pcall(C_Texture.GetAtlasInfo, a)
  return ok and info ~= nil
end
local atlasCache = {}
function UI.PadAtlas(token)
  if atlasCache[token] ~= nil then return atlasCache[token] or nil end
  local a
  local U = InputIconTextureSetUtility
  if token ~= "DPAD" and U and U.GetNormalActiveInputIconButtonTexture then
    local ok, r = pcall(U.GetNormalActiveInputIconButtonTexture, token)
    if ok and atlasExists(r) then a = r end
  end
  if not a and atlasExists(PAD_FALLBACK[token]) then a = PAD_FALLBACK[token] end
  atlasCache[token] = a or false
  return a
end
function UI.PadIcon(token, size, label)
  local a = UI.PadAtlas(token)
  if not a then return "[" .. (label or token) .. "]" end
  size = size or 20
  if CreateAtlasMarkup then
    local ok, m = pcall(CreateAtlasMarkup, a, size, size)
    if ok and m then return m end
  end
  return "|A:" .. a .. ":" .. size .. ":" .. size .. "|a"
end
-- the right stick (up / down) icon for scrollable lists, in the controller's style
local stickAtlas
function UI.StickAtlas()
  if stickAtlas ~= nil then return stickAtlas or nil end
  local face = UI.PadAtlas("PAD1") or ""
  local list
  if face:find("gamepad%-ps%-") then
    list = { "gamepad-ps-stickr-updown-normal", "gamepad-ps-stickr3-normal" }
  elseif face:find("gamepad%-switch") then
    list = { "gamepad-switch-128x-stick-r-updown-normal", "gamepad-switch-128x-stick-r3-normal" }
  else
    list = { "gamepad-xbox1-stick-r-updown-normal", "gamepad-xbox1-stickr-updown-normal", "gamepad-xbox1-stick-updown-normal" }
  end
  for _, a in ipairs(list) do if atlasExists(a) then stickAtlas = a return a end end
  stickAtlas = UI.PadAtlas("PADRSTICK") or false
  return stickAtlas or nil
end

local PAD_TOKENS = {
  ["A"] = { "PAD1" }, ["B"] = { "PAD2" }, ["X"] = { "PAD3" }, ["Y"] = { "PAD4" },
  ["LB"] = { "PADLSHOULDER" }, ["RB"] = { "PADRSHOULDER" }, ["LB/RB"] = { "PADLSHOULDER", "PADRSHOULDER" },
  ["Up/Down"] = { "PADDUP", "PADDDOWN" }, ["Arriba/Abajo"] = { "PADDUP", "PADDDOWN" },
  ["Left/Right"] = { "PADDLEFT", "PADDRIGHT" }, ["Izq/Der"] = { "PADDLEFT", "PADDRIGHT" },
  ["Down"] = { "PADDDOWN" }, ["Abajo"] = { "PADDDOWN" }, ["Up"] = { "PADDUP" }, ["Arriba"] = { "PADDUP" },
  ["D-pad"] = { "DPAD" }, ["Cruceta"] = { "DPAD" },
}
function UI.PadText(text, size)
  return (tostring(text or ""):gsub("%[([^%]]+)%]", function(key)
    local tokens = PAD_TOKENS[key]
    if not tokens then return nil end
    local out = {}
    for _, t in ipairs(tokens) do out[#out + 1] = UI.PadIcon(t, size, key) end
    return table.concat(out, "")
  end))
end

-- things that change when the controller comes or goes, or the game's
-- focus moves to / from our windows (hint bars, R icons)
UI.padWatchers = {}
function UI.PadChanged()
  for _, fn in ipairs(UI.padWatchers) do pcall(fn) end
end

-- ---------------------------------------------------------------------------
--  The controller's cursor: the game's own yellow arrow (its art, its colour
--  from the controller options, a slow bob), left of what is selected in the
--  window that has the controller. Lists and focus boxes tell it where with
--  UI.PadPoint(target); each window remembers its own target.
-- ---------------------------------------------------------------------------
local function topWindow(f)
  while f and f.GetParent and f:GetParent() and f:GetParent() ~= UIParent do f = f:GetParent() end
  return f
end

function UI.PadPoint(target, win)
  win = win or (target and topWindow(target))
  if win then win.padTarget = target end
end

local cursor
local function cursorAtlas()
  local nav = _G.SmartNavigation
  local native = nav and nav.Pointer and nav.Pointer.Icon and nav.Pointer.Icon.Cursor
  local a = native and native.GetAtlas and native:GetAtlas()
  if type(a) == "string" and a ~= "" then return a end
  return "gamepad-largecursor"
end
local function buildCursor()
  cursor = CreateFrame("Frame", nil, UIParent)
  cursor:SetFrameStrata("FULLSCREEN_DIALOG")
  cursor:SetFrameLevel(200)
  do
    local nav = _G.SmartNavigation
    local native = nav and nav.Pointer and nav.Pointer.Icon and nav.Pointer.Icon.Cursor
    local w, h = native and native.GetWidth and native:GetWidth(), native and native.GetHeight and native:GetHeight()
    if w and h and w > 8 and h > 8 then
      local k = (native:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
      cursor:SetSize(w * k, h * k)
    else
      cursor:SetSize(28, 44)
    end
  end
  cursor.tex = cursor:CreateTexture(nil, "OVERLAY")
  cursor.tex:SetAllPoints()
  local ok = pcall(cursor.tex.SetAtlas, cursor.tex, cursorAtlas())
  if not ok then cursor.tex:SetColorTexture(1, 0.82, 0.2, 1) end
  local c = _G.GAMEPAD_SMARTNAV_CURSOR_COLOR
  if c and c.GetRGBA then cursor.tex:SetVertexColor(c:GetRGBA()) end
  local bob = cursor.tex:CreateAnimationGroup()
  bob:SetLooping("REPEAT")
  for i, dx in ipairs({ 4, -4 }) do
    local t = bob:CreateAnimation("Translation")
    t:SetOffset(dx, 0)
    t:SetDuration(0.6)
    t:SetSmoothing("IN_OUT")
    t:SetOrder(i)
  end
  cursor.bob = bob
  cursor:Hide()
  local where
  local driver = CreateFrame("Frame")
  driver:SetScript("OnUpdate", function()
    local top = BT.GamePad and BT.GamePad.Top()
    local win = top and top.frame
    local target = win and win.padTarget
    local show = target and target.IsVisible and target:IsVisible() and BT.GamePad.UIActive() and BT.GamePad.HasFocus(win)
    if show then
      if where ~= target then
        where = target
        cursor:ClearAllPoints()
        cursor:SetPoint("RIGHT", target, "LEFT", 4, 0)
      end
      if not cursor:IsShown() then cursor:Show(); cursor.bob:Play() end
    elseif cursor:IsShown() then
      cursor:Hide(); cursor.bob:Stop(); where = nil
    end
  end)
end

-- The game's own window focus glow (the FrameGlow of its panel template),
-- shown around a window of ours while it has the controller.
UI.windows = {}
local function addGlow(f)
  local ok, host = pcall(CreateFrame, "Frame", nil, f, "DefaultPanelFlatTemplate")
  if ok and host and host.FrameGlow then
    for _, r in ipairs({ host:GetRegions() }) do r:Hide() end
    for _, ch in ipairs({ host:GetChildren() }) do if ch ~= host.FrameGlow then ch:Hide() end end
    host:ClearAllPoints()
    host:SetPoint("TOPLEFT", 0, 0)                       -- (the carved border's outer edge)
    host:SetPoint("BOTTOMRIGHT", 0, 0)
    host:EnableMouse(false)
    local lvl = math.max(0, f:GetFrameLevel() - 1)       -- behind the window, its crest and tabs
    host:SetFrameLevel(lvl)
    if host.FrameGlow.SetFrameLevel then host.FrameGlow:SetFrameLevel(lvl) end
    f.glow = host.FrameGlow
  else
    -- (no template on this client: a gold edge of our own)
    local g = CreateFrame("Frame", nil, f, "BackdropTemplate")
    g:SetPoint("TOPLEFT", -6, 6)
    g:SetPoint("BOTTOMRIGHT", 6, -6)
    g:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16 })
    g:SetBackdropBorderColor(1, 0.82, 0.2, 0.9)
    f.glow = g
  end
  f.glow:Hide()
  UI.windows[#UI.windows + 1] = f
end
function UI.UpdateGlows()
  local pad = BT.GamePad and BT.GamePad.UIActive()
  for _, w in ipairs(UI.windows) do
    if w.glow then w.glow:SetShown(pad and w:IsShown() and BT.GamePad.HasFocus(w) or false) end
  end
end
UI.padWatchers[#UI.padWatchers + 1] = UI.UpdateGlows

-- ---------------------------------------------------------------------------
--  Theme: every color of the skin comes from two colors (the guild tabard's
--  background = main, and its border = edge). Colors are changed in place,
--  so windows built afterwards use them. Already open windows keep the old
--  ones until /reload.
-- ---------------------------------------------------------------------------
local function set(t, r, g, b, a)
  t[1], t[2], t[3] = math.min(1, r), math.min(1, g), math.min(1, b)
  if a then t[4] = a end
end

-- keep very dark or very pale tabard colors usable
local function normalize(c, minL, maxL)
  local r, g, b = c[1] or 0, c[2] or 0, c[3] or 0
  local l = 0.3 * r + 0.59 * g + 0.11 * b
  if l < minL then
    if l < 0.02 then return { minL, minL, minL } end
    local k = minL / l
    return { r * k, g * k, b * k }
  end
  if l > maxL then
    local k = maxL / l
    return { r * k, g * k, b * k }
  end
  return { r, g, b }
end

function UI.ApplyTheme(main, edge)
  if type(main) ~= "table" or type(edge) ~= "table" then return end
  local m = normalize(main, 0.18, 0.6)
  local e = normalize(edge, 0.35, 0.85)
  local mr, mg, mb = m[1], m[2], m[3]
  local er, eg, eb = e[1], e[2], e[3]
  -- background opacity (Rigging): 78 % is the original look; the panels behind the lists follow it
  local op = tonumber(BT.db and BT.db.bgOpacity) or 78
  local k = math.max(0.1, math.min(100, op)) / 78
  set(C.bg, mr * 0.07 + 0.01, mg * 0.07 + 0.01, mb * 0.07 + 0.01, math.min(1, 0.97 * k))
  set(C.panel, mr * 0.14 + 0.01, mg * 0.14 + 0.01, mb * 0.14 + 0.01, math.min(1, 0.92 * k))
  set(C.border, er, eg, eb, 1)
  set(C.borderDim, er * 0.5, eg * 0.5, eb * 0.5, 1)
  set(C.sel, mr * 1.2, mg * 1.2, mb * 1.2, 0.38)
  set(C.btn, mr * 0.4, mg * 0.4, mb * 0.4, 1)
  set(C.btnHover, mr * 0.75, mg * 0.75, mb * 0.75, 1)
  set(C.btnActive, mr, mg, mb, 1)
  set(C.plaque, mr * 0.24, mg * 0.24, mb * 0.24, 1)
  set(C.tint, 0.55 + mr * 0.45, 0.55 + mg * 0.45, 0.55 + mb * 0.45, math.min(1, op / 100))
  set(C.head, mr * 0.8, mg * 0.8, mb * 0.8, 0.55)
  set(C.thumb, er, eg, eb, 0.85)
  set(C.tabOn, mr * 0.65, mg * 0.65, mb * 0.65, 1)
  set(C.tabOnBorder, er * 1.15, eg * 1.15, eb * 1.15, 1)
  set(C.tabOff, mr * 0.17, mg * 0.17, mb * 0.17, 1)
  set(C.tabOffBorder, er * 0.65, eg * 0.65, eb * 0.65, 1)
  set(C.edge, er, eg, eb)
end

-- Tabard colors of the player's guild, when the client can tell them.
local function tabardColors()
  if C_GuildInfo and C_GuildInfo.GetGuildTabardInfo then
    local ok, t = pcall(C_GuildInfo.GetGuildTabardInfo, "player")
    if ok and type(t) == "table" and t.backgroundColor and t.borderColor and t.backgroundColor.GetRGB then
      return { t.backgroundColor:GetRGB() }, { t.borderColor:GetRGB() }
    end
  end
  return nil
end

-- The windows' colors: my guild's own color (its officers choose it in the
-- Quarterdeck; Config.lua guildColors until then). A guild with neither:
-- its tabard, else the guild default theme.
local function hexRGB(h)
  if type(h) ~= "string" or not h:match("^%x%x%x%x%x%x$") then return nil end
  return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 }
end

function UI.RefreshTheme()
  if not BT.db then return end
  local main, edge
  local own = BT.Network and BT.Network.OwnColor and hexRGB(BT.Network.OwnColor())
  if own then
    edge = own
    main = { own[1] * 0.75, own[2] * 0.75, own[3] * 0.75 }
  end
  if not main then main, edge = tabardColors() end
  if not main then
    local cfg = BT.MyGuildCfg()
    local th = (cfg and cfg.theme) or BT.Config.guilds.blacktide.theme
    main, edge = th.main, th.edge
  end
  UI.ApplyTheme(main, edge)
  BT.db.theme = { main = main, edge = edge }
  -- open windows follow at once (smaller widgets as they redraw)
  for _, w in ipairs(UI.windows or {}) do
    if w.SetBackdropColor and w.backdropInfo then
      w:SetBackdropColor(unpack(C.tint))
      w:SetBackdropBorderColor(unpack(C.border))
    end
    if w.plaque and w.plaque.tex then
      w.plaque.tex:SetVertexColor(C.border[1] * 0.6 + 0.4, C.border[2] * 0.6 + 0.4, C.border[3] * 0.6 + 0.4)
    end
  end
  UI.RefreshLabels()
end

UI.TabardAvailable = function() return tabardColors() ~= nil end

BT.On("PLAYER_LOGIN", function() BT.After(4, UI.RefreshTheme) end)
BT.On("PLAYER_GUILD_UPDATE", function() BT.After(1, UI.RefreshTheme) end)

-- ---------------------------------------------------------------------------
--  Localized labels
-- ---------------------------------------------------------------------------
local labels = {}

function UI.Text(parent, font, key, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY", font or "GameFontHighlight")
  if key then
    fs.labelKey = key
    fs:SetText(BT.L[key])
    labels[#labels + 1] = fs
  end
  return fs
end

function UI.OnRefresh(fn)
  UI.refreshers[#UI.refreshers + 1] = fn
end

function UI.RefreshLabels()
  for _, fs in ipairs(labels) do
    if fs.labelKey then fs:SetText(BT.L[fs.labelKey]) end
  end
  for _, fn in ipairs(UI.refreshers) do
    local ok, err = pcall(fn)
    if not ok then BT.Err("refresh", err) end
  end
end

-- ---------------------------------------------------------------------------
--  Basic widgets
-- ---------------------------------------------------------------------------
-- Panel / "card": dark fill with the game's tooltip edge, tinted.
function UI.Box(parent, bg, border)
  local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  f:SetBackdrop({ bgFile = WHITE, edgeFile = TIP_EDGE, tile = true, tileSize = 16, edgeSize = 12,
                  insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  f:SetBackdropColor(unpack(bg or C.panel))
  f:SetBackdropBorderColor(unpack(border or C.border))
  return f
end

function UI.Button(parent, w, h, key, onClick)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(w, h)
  b:SetBackdrop({ bgFile = WHITE, edgeFile = TIP_EDGE, tile = true, tileSize = 16, edgeSize = 10,
                  insets = { left = 2, right = 2, top = 2, bottom = 2 } })
  b.bgColor = C.btn
  b:SetBackdropColor(unpack(b.bgColor))
  b:SetBackdropBorderColor(unpack(C.border))
  b:SetHighlightTexture(HILITE, "ADD")
  local hl = b:GetHighlightTexture()
  if hl then
    hl:ClearAllPoints()
    hl:SetPoint("TOPLEFT", 3, -3)
    hl:SetPoint("BOTTOMRIGHT", -3, 3)
    hl:SetAlpha(0.35)
  end
  b.label = UI.Text(b, "GameFontHighlight", key)
  b.label:SetPoint("CENTER")
  b.label:SetTextColor(C.text[1], C.text[2], C.text[3])
  b:SetScript("OnEnter", function(s) s:SetBackdropColor(unpack(C.btnHover)) end)
  b:SetScript("OnLeave", function(s) s:SetBackdropColor(unpack(s.bgColor)) end)
  b:SetScript("OnClick", function(s, btn) if onClick then onClick(s, btn) end end)
  function b:SetLabel(t) self.label:SetText(t) end
  function b:SetActive(on)
    self.bgColor = on and C.btnActive or C.btn
    self:SetBackdropColor(unpack(self.bgColor))
  end
  return b
end

function UI.EditBox(parent, w, h)
  local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
  e:SetSize(w, h)
  e:SetBackdrop({ bgFile = WHITE, edgeFile = TIP_EDGE, tile = true, tileSize = 16, edgeSize = 10,
                  insets = { left = 2, right = 2, top = 2, bottom = 2 } })
  e:SetBackdropColor(0.02, 0.012, 0.012, 0.9)
  e:SetBackdropBorderColor(unpack(C.borderDim))
  e:SetFontObject("GameFontHighlight")
  e:SetAutoFocus(false)
  e:SetTextInsets(8, 8, 0, 0)
  e:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
  return e
end

-- Placeholder text for an EditBox (disappears when there is text).
function UI.Placeholder(edit, key)
  local fs = UI.Text(edit, "GameFontDisableSmall", key)
  fs:SetPoint("LEFT", 6, 0)
  fs:SetPoint("RIGHT", -6, 0)
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  local function upd(s) fs:SetShown((s:GetText() or "") == "" and not s:HasFocus()) end
  edit:HookScript("OnTextChanged", upd)
  edit:HookScript("OnEditFocusGained", upd)
  edit:HookScript("OnEditFocusLost", upd)
  upd(edit)
  return fs
end

-- Gamepad focus frame: a gold outline drawn around any frame.
function UI.AddFocus(f, pad)
  pad = pad or 3
  local fr = CreateFrame("Frame", nil, f, "BackdropTemplate")
  fr:SetPoint("TOPLEFT", -pad, pad)
  fr:SetPoint("BOTTOMRIGHT", pad, -pad)
  fr:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 })
  fr:SetBackdropBorderColor(1, 0.82, 0.2, 1)
  fr:SetFrameLevel(f:GetFrameLevel() + 5)
  fr:Hide()
  f.focusFrame = fr
  function f:SetFocused(on)
    self.focusFrame:SetShown(on and true or false)
    local win = topWindow(self)
    if on then UI.PadPoint(self, win) elseif win and win.padTarget == self then UI.PadPoint(nil, win) end
  end
  return fr
end

-- Check box: [x] [icon] label
-- The whole thing (box + icon + label) is one button of exactly `width`
-- pixels, so check boxes placed side by side never steal each other's clicks.
function UI.Check(parent, labelKey, icon, onChange, width)
  local x = icon and 48 or 26
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(width or (x + 96), 22)

  b.box = CreateFrame("Frame", nil, b, "BackdropTemplate")
  b.box:SetSize(20, 20)
  b.box:SetPoint("LEFT", 0, 0)
  b.box:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  b.box:SetBackdropColor(0.02, 0.012, 0.012, 1)
  b.box:SetBackdropBorderColor(unpack(C.border))
  b.box:EnableMouse(false)
  b.mark = b.box:CreateTexture(nil, "OVERLAY")
  b.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  b.mark:SetPoint("CENTER")
  b.mark:SetSize(24, 24)
  b.mark:Hide()
  if icon then
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("LEFT", 26, 0)
    b.icon:SetTexture(icon)
  end
  b.label = UI.Text(b, "GameFontHighlight", labelKey)
  b.label:SetPoint("LEFT", x, 0)
  b.label:SetPoint("RIGHT", 0, 0)
  b.label:SetJustifyH("LEFT")
  b.label:SetWordWrap(false)
  b.label:SetTextColor(C.text[1], C.text[2], C.text[3])
  b.hl = b:CreateTexture(nil, "HIGHLIGHT")
  b.hl:SetAllPoints()
  b.hl:SetColorTexture(unpack(C.hover))
  UI.AddFocus(b, 2)
  b.checked = false
  function b:SetChecked(v)
    self.checked = v and true or false
    self.mark:SetShown(self.checked)
  end
  function b:GetChecked() return self.checked end
  b:SetScript("OnClick", function(s)
    s:SetChecked(not s.checked)
    if onChange then onChange(s.checked) end
  end)
  return b
end

-- Square icon that toggles on/off (role and class filters).
function UI.IconToggle(parent, size, icon, onClick, tipText)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(size, size)
  b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  b:SetBackdropColor(0.02, 0.012, 0.012, 1)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 2, -2)
  b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  if icon then b.icon:SetTexture(icon) end
  function b:SetOn(v)
    self.on = v and true or false
    self.icon:SetAlpha(self.on and 1 or 0.3)
    self:SetBackdropBorderColor(unpack(self.on and C.border or C.borderDim))
  end
  b:SetOn(false)
  b:SetScript("OnClick", function(s) if onClick then onClick(s) end end)
  b:SetScript("OnEnter", function(s)
    local t = type(tipText) == "function" and tipText() or tipText
    if t and t ~= "" then
      GameTooltip:SetOwner(s, "ANCHOR_TOP")
      GameTooltip:SetText(t, 1, 1, 1)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

-- ---------------------------------------------------------------------------
--  Virtual list
--  opt = { rows, rowH, width, cols = { {x=, w=, justify=, font=}, ... },
--          buildRow = function(row, list) ... end }   -- add custom widgets per row
--  callbacks: render(row, item, index), onActivate(item), onAlt(item), onAlt2(item),
--             onClick(item, index, button), onEnter(row, item), onLeave(row)
-- ---------------------------------------------------------------------------
local VList = {}
VList.__index = VList

function UI.VList(parent, opt)
  local self = setmetatable({}, VList)
  self.rowH = opt.rowH or 24
  self.nRows = opt.rows or 12
  self.cols = opt.cols or {}
  self.data = {}
  self.offset = 0
  self.sel = 1
  self.showSel = true

  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(opt.width or 600, self.rowH * self.nRows)
  self.frame = f
  self.rows = {}

  for i = 1, self.nRows do
    local r = CreateFrame("Button", nil, f)
    r:SetHeight(self.rowH)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * self.rowH)
    r:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0)
    r.headBg = r:CreateTexture(nil, "BACKGROUND", nil, 1)
    r.headBg:SetAllPoints()
    r.headBg:SetColorTexture(unpack(C.head))
    r.headBg:Hide()
    r.selTex = r:CreateTexture(nil, "BORDER")
    r.selTex:SetAllPoints()
    r.selTex:SetColorTexture(unpack(C.sel))
    r.selTex:Hide()
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(unpack(C.hover))
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(self.rowH - 4, self.rowH - 4)
    r.icon:SetPoint("LEFT", 2, 0)
    r.icon:Hide()
    r.cols = {}
    for c, def in ipairs(self.cols) do
      local fs = r:CreateFontString(nil, "OVERLAY", def.font or "GameFontHighlight")
      fs:SetPoint("LEFT", def.x, 0)
      fs:SetWidth(def.w)
      fs:SetJustifyH(def.justify or "LEFT")
      fs:SetWordWrap(false)
      r.cols[c] = fs
    end
    if opt.buildRow then opt.buildRow(r, self) end
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnClick", function(s, btn) self:OnRowClick(s, btn) end)
    r:SetScript("OnEnter", function(s) if self.onEnter and s.item then self.onEnter(s, s.item) end end)
    r:SetScript("OnLeave", function(s) if self.onLeave then self.onLeave(s) end end)
    self.rows[i] = r
  end

  -- thin scrollbar
  local track = f:CreateTexture(nil, "BACKGROUND")
  track:SetPoint("TOPRIGHT", 0, 0)
  track:SetPoint("BOTTOMRIGHT", 0, 0)
  track:SetWidth(5)
  track:SetColorTexture(1, 1, 1, 0.05)
  local thumb = f:CreateTexture(nil, "ARTWORK")
  thumb:SetWidth(5)
  thumb:SetColorTexture(unpack(C.thumb))
  self.track, self.thumb = track, thumb
  -- controller: the right stick scrolls (the game's "R" mark on the bar)
  self.padR = f:CreateTexture(nil, "OVERLAY")
  self.padR:SetSize(26, 26)
  self.padR:SetPoint("CENTER", thumb, "CENTER", 0, 0)
  self.padR:Hide()
  UI.padWatchers[#UI.padWatchers + 1] = function() if self.frame:IsVisible() then self:Refresh() end end

  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(_, d) self:Scroll(-d * 3) end)
  return self
end

function VList:ClampOffset()
  local n = #self.data
  local maxOff = math.max(0, n - self.nRows)
  if self.offset > maxOff then self.offset = maxOff end
  if self.offset < 0 then self.offset = 0 end
end

function VList:EnsureVisible()
  local n = #self.data
  if self.sel > n then self.sel = n end
  if self.sel < 1 then self.sel = 1 end
  if self.sel <= self.offset then self.offset = self.sel - 1 end
  if self.sel > self.offset + self.nRows then self.offset = self.sel - self.nRows end
  self:ClampOffset()
end

function VList:SetData(data, keepPosition)
  self.data = data or {}
  if not keepPosition then
    self.sel = 1
    self.offset = 0
  end
  if #self.data > 0 and not self:Selectable(math.max(1, math.min(#self.data, self.sel))) then
    self.sel = self:NearestSelectable(self.sel, 1) or self.sel
  end
  self:EnsureVisible()
  self:Refresh()
end

function VList:GetSelected()
  return self.data[self.sel], self.sel
end

function VList:Refresh()
  for i, r in ipairs(self.rows) do
    local idx = self.offset + i
    local item = self.data[idx]
    r.item = item
    r.dataIndex = idx
    if item then
      r:Show()
      r.icon:Hide()
      r.headBg:Hide()
      for _, fs in ipairs(r.cols) do
        fs:SetText("")
        fs:SetAlpha(1)
        fs:SetTextColor(C.text[1], C.text[2], C.text[3])
      end
      if self.render then
        local ok, err = pcall(self.render, r, item, idx)
        if not ok then BT.Err("list render", err) end
      end
      if self.showSel and idx == self.sel then
        r.selTex:Show()
        if self.frame:IsVisible() then UI.PadPoint(r) end
      else
        r.selTex:Hide()
      end
    else
      r:Hide()
    end
  end
  local n = #self.data
  if n > self.nRows then
    local h = self.rowH * self.nRows
    local th = math.max(16, h * self.nRows / n)
    local maxOff = n - self.nRows
    local y = (h - th) * (self.offset / maxOff)
    self.thumb:ClearAllPoints()
    self.thumb:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", 0, -y)
    self.thumb:SetHeight(th)
    self.thumb:Show()
    self.track:Show()
    local ratlas = BT.GamePad and BT.GamePad.UIActive() and UI.StickAtlas()
    if ratlas then
      self.padR:SetAtlas(ratlas)
      self.padR:Show()
    else
      self.padR:Hide()
    end
  else
    self.thumb:Hide()
    self.track:Hide()
    self.padR:Hide()
  end
  if self.onRefresh then self.onRefresh(self) end
end

function VList:OnRowClick(row, btn)
  if not row.item then return end
  self.sel = row.dataIndex
  self:Refresh()
  if self.onClick then self.onClick(row.item, row.dataIndex, btn) end
end

-- list.canSelect(item) (optional): false for rows the cursor skips (headings, notes)
function VList:Selectable(i)
  local it = self.data[i]
  return it ~= nil and (not self.canSelect or self.canSelect(it) and true or false)
end

-- the nearest selectable row from i, going dir first (then the other way)
function VList:NearestSelectable(i, dir)
  local n = #self.data
  i = math.max(1, math.min(n, i))
  local j = i
  while j >= 1 and j <= n and not self:Selectable(j) do j = j + dir end
  if j >= 1 and j <= n then return j end
  j = i
  while j >= 1 and j <= n and not self:Selectable(j) do j = j - dir end
  if j >= 1 and j <= n then return j end
  return nil
end

function VList:Move(delta)
  if #self.data == 0 then return end
  local dir = (delta < 0) and -1 or 1
  local j = self:NearestSelectable(self.sel + delta, dir)
  if j then self.sel = j end
  self:EnsureVisible()
  -- going up: keep the headings just above the selection in sight
  if dir < 0 then
    local top = self.sel
    while top > 1 and not self:Selectable(top - 1) do top = top - 1 end
    if top <= self.offset then self.offset = top - 1; self:ClampOffset() end
  end
  self:Refresh()
  if self.onSelect then self.onSelect(self.data[self.sel], self.sel) end
end

function VList:Scroll(delta)
  self.offset = self.offset + delta
  self:ClampOffset()
  self:Refresh()
end

function VList:Activate() local it = self.data[self.sel]; if it and self.onActivate then self.onActivate(it, self.sel) end end
function VList:Alt()      local it = self.data[self.sel]; if it and self.onAlt then self.onAlt(it, self.sel) end end
function VList:Alt2()     local it = self.data[self.sel]; if it and self.onAlt2 then self.onAlt2(it, self.sel) end end

-- Standard mapping of gamepad actions onto a list. Returns true when handled.
function VList:HandleAction(action)
  if action == "UP" then self:Move(-1)
  elseif action == "DOWN" then self:Move(1)
  elseif action == "PAGEUP" then self:Move(-self.nRows)
  elseif action == "PAGEDOWN" then self:Move(self.nRows)
  elseif action == "ACCEPT" then self:Activate()
  elseif action == "ALT" then self:Alt()
  elseif action == "ALT2" then self:Alt2()
  elseif action == "LEFT" and self.onLeft then self.onLeft(self:GetSelected())
  elseif action == "RIGHT" and self.onRight then self.onRight(self:GetSelected())
  else return false end
  return true
end

-- ---------------------------------------------------------------------------
--  Window
--  opts: crest = true       big crest at the top-left (main window only)
--        contentTop = n     distance from the top edge to the content (default 36)
--        plaqueW = n        width of the title plaque
-- ---------------------------------------------------------------------------
function UI.Window(name, w, h, titleKey, opts)
  opts = opts or {}
  local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
  f:SetSize(w, h)
  f:SetPoint("CENTER")
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  -- the game's classic dialog frame (thick carved border), tinted with the
  -- guild colors: border = tabard border color, background = tabard color
  f:SetBackdrop({
    bgFile = DIALOG_BG,
    edgeFile = DIALOG_EDGE,
    tile = true, tileSize = 32, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
  })
  f:SetBackdropColor(unpack(C.tint))
  f:SetBackdropBorderColor(unpack(C.border))
  f:Hide()

  -- title on the game's header plaque (overlaps the top edge)
  local plaque = CreateFrame("Frame", nil, f)
  plaque:SetSize((opts.plaqueW or 280) + 140, 64)
  plaque:SetPoint("TOP", 0, 12)
  plaque:SetFrameLevel(f:GetFrameLevel() + 6)
  plaque.tex = plaque:CreateTexture(nil, "ARTWORK")
  plaque.tex:SetAllPoints()
  plaque.tex:SetTexture(HEADER)
  plaque.tex:SetVertexColor(C.border[1] * 0.6 + 0.4, C.border[2] * 0.6 + 0.4, C.border[3] * 0.6 + 0.4)
  f.plaque = plaque
  f.title = UI.Text(plaque, "GameFontNormal", titleKey)
  f.title:SetPoint("TOP", plaque, "TOP", 0, -14)
  f.title:SetTextColor(C.accent[1], C.accent[2], C.accent[3])

  if opts.crest then
    local crestFrame = CreateFrame("Frame", nil, f)
    crestFrame:SetAllPoints()
    crestFrame:SetFrameLevel(f:GetFrameLevel() + 8)
    f.crest = crestFrame:CreateTexture(nil, "OVERLAY")
    f.crest:SetSize(118, 118)
    f.crest:SetPoint("TOPLEFT", -36, 42)
    f.crest:SetTexture(BT.GuildEmblem(BT.GuildName()))   -- my guild's emblem (Blacktide's if none)
  end

  -- the game's own red close button
  f.closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  f.closeBtn:SetPoint("TOPRIGHT", -5, -5)
  f.closeBtn:SetFrameLevel(f:GetFrameLevel() + 8)
  f.closeBtn:SetScript("OnClick", function() f:Hide() end)

  local drag = CreateFrame("Frame", nil, f)
  drag:SetPoint("TOPLEFT", 90, 0)
  drag:SetPoint("TOPRIGHT", -34, 0)
  drag:SetHeight(26)
  drag:EnableMouse(true)
  drag:RegisterForDrag("LeftButton")
  drag:SetScript("OnDragStart", function() f:StartMoving() end)
  drag:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)

  f.content = CreateFrame("Frame", nil, f)
  f.content:SetPoint("TOPLEFT", 20, -(opts.contentTop or 36))
  f.content:SetPoint("BOTTOMRIGHT", -20, 34)

  f.hint = UI.Text(f, "GameFontHighlightSmall")
  f.hint:SetPoint("BOTTOMLEFT", 22, 14)
  f.hint:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  -- controller: what the buttons do, with the buttons' own icons, on a strip
  -- under the window (like the game's gamepad windows); only while this
  -- window has the controller
  f.padBar = CreateFrame("Frame", nil, f, "BackdropTemplate")
  f.padBar:SetHeight(36)
  f.padBar:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 10, 2)
  f.padBar:SetBackdrop({ bgFile = WHITE, edgeFile = TIP_EDGE, tile = true, tileSize = 16, edgeSize = 12,
                         insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  f.padBar:SetBackdropColor(0.03, 0.025, 0.02, 0.92)
  f.padBar:SetBackdropBorderColor(0.55, 0.50, 0.42, 1)
  f.padBar.text = f.padBar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.padBar.text:SetPoint("LEFT", 12, 0)
  f.padBar:Hide()

  f.ctx = {
    onAction = function(action)
      if action == "BACK" then f:Hide() end
    end,
  }

  function f:UpdateHint()
    local txt = ""
    local pad = BT.GamePad and BT.GamePad.UIActive()
    if pad and self.hintFn then txt = self.hintFn() or "" end
    self.hint:SetText("")
    if txt ~= "" and (not BT.GamePad.HasFocus or BT.GamePad.HasFocus(self)) then
      local spaced = txt:gsub("%s%s+", "      ")
      self.padBar.text:SetText(UI.PadText(spaced, 22))
      self.padBar:SetWidth(self.padBar.text:GetStringWidth() + 26)
      -- wider than the window (small windows): centred under it
      self.padBar:ClearAllPoints()
      if self.padBar:GetWidth() > self:GetWidth() - 20 then
        self.padBar:SetPoint("TOP", self, "BOTTOM", 0, 2)
      else
        self.padBar:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 10, 2)
      end
      self.padBar:Show()
    else
      self.padBar:Hide()
    end
  end
  UI.padWatchers[#UI.padWatchers + 1] = function() if f:IsShown() then f:UpdateHint() end end
  f.ctx.frame = f

  -- controller elsewhere (the game's windows): the button that brings it back
  -- (LT / RT / View), on the bottom edge like the game's own windows
  f.padBack = CreateFrame("Frame", nil, f, "BackdropTemplate")
  f.padBack:SetSize(40, 28)
  f.padBack:SetPoint("CENTER", f, "BOTTOM", 0, 4)
  f.padBack:SetFrameLevel(f:GetFrameLevel() + 12)
  f.padBack:SetBackdrop({ bgFile = WHITE, edgeFile = TIP_EDGE, tile = true, tileSize = 16, edgeSize = 10,
                          insets = { left = 2, right = 2, top = 2, bottom = 2 } })
  f.padBack:SetBackdropColor(0.04, 0.035, 0.03, 0.95)
  f.padBack:SetBackdropBorderColor(0.62, 0.56, 0.44, 1)
  f.padBack.icon = f.padBack:CreateTexture(nil, "ARTWORK")
  f.padBack.icon:SetPoint("CENTER")
  f.padBack.icon:SetSize(22, 22)
  f.padBack:Hide()
  UI.padWatchers[#UI.padWatchers + 1] = function()
    local top = BT.GamePad.Top()
    local show = f:IsShown() and BT.GamePad.UIActive() and BT.GamePad.Yielded() and top and top.frame == f
    local a = show and UI.PadAtlas(BT.GamePad.ReturnKey())
    if a then f.padBack.icon:SetAtlas(a); f.padBack:Show() else f.padBack:Hide() end
  end
  addGlow(f)
  if not cursor then buildCursor() end

  f:SetScript("OnShow", function(s)
    s:SetScale((BT.GamePad and BT.GamePad.UIActive()) and 1.1 or 1)
    BT.GamePad.Push(s.ctx)
    s:UpdateHint()
    if s.OnWindowShow then s:OnWindowShow() end
  end)
  f:SetScript("OnHide", function(s)
    BT.GamePad.Pop(s.ctx)
  end)

  tinsert(UISpecialFrames, name)
  return f
end

-- Vertical block tab attached to the RIGHT edge of a window.
-- tipTitleKey / tipTextKey are locale keys (looked up on hover).
function UI.SideTab(win, index, icon, tipTitleKey, tipTextKey, onClick)
  local b = CreateFrame("Button", nil, win, "BackdropTemplate")
  b:SetSize(48, 48)
  b.baseY = -54 - (index - 1) * 52
  b:SetPoint("TOPLEFT", win, "TOPRIGHT", -3, b.baseY)
  b:SetFrameLevel(win:GetFrameLevel() + 2)
  b:SetBackdrop({ bgFile = WHITE, edgeFile = TIP_EDGE, tile = true, tileSize = 16, edgeSize = 14,
                  insets = { left = 3, right = 3, top = 3, bottom = 3 } })
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 6, -6)
  b.icon:SetPoint("BOTTOMRIGHT", -6, 6)
  b.icon:SetTexture(icon)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)       -- crop the icon's own frame
  b:SetHighlightTexture(HILITE, "ADD")
  -- the active tab: the game's gold inner glow (as the character window's tabs)
  b.glow = b:CreateTexture(nil, "OVERLAY")
  b.glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
  b.glow:SetBlendMode("ADD")
  b.glow:SetPoint("TOPLEFT", 3, -3)
  b.glow:SetPoint("BOTTOMRIGHT", -3, 3)
  b.glow:Hide()
  function b:SetLocked(on)
    self.locked = on and true or false
    self.icon:SetDesaturated(self.locked)
    self.icon:SetVertexColor(self.locked and 0.5 or 1, self.locked and 0.5 or 1, self.locked and 0.5 or 1)
  end
  function b:SetActive(on)
    self.active = on and true or false
    self:ClearAllPoints()
    if self.active then
      self:SetBackdropColor(unpack(C.tabOn))
      self:SetBackdropBorderColor(1, 0.82, 0.25, 1)
      self.icon:SetAlpha(1)
      self.glow:SetVertexColor(1, 0.85, 0.35)
      self.glow:SetAlpha(0.9)
      self.glow:Show()
      self:SetPoint("TOPLEFT", win, "TOPRIGHT", -4, self.baseY)
    else
      self:SetBackdropColor(unpack(C.tabOff))
      self:SetBackdropBorderColor(unpack(C.tabOffBorder))
      self.icon:SetAlpha(0.7)
      self.glow:Hide()
      self:SetPoint("TOPLEFT", win, "TOPRIGHT", -10, self.baseY)
    end
  end
  b:SetActive(false)
  b:SetScript("OnClick", function() if onClick then onClick() end end)
  b:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_LEFT")
    GameTooltip:SetText(BT.L[tipTitleKey], 1, 0.82, 0)
    if tipTextKey then GameTooltip:AddLine(BT.L[tipTextKey], 0.9, 0.8, 0.7, true) end
    if s.locked then GameTooltip:AddLine(BT.L.tab_locked_officers, 1, 0.3, 0.3, true) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

-- ---------------------------------------------------------------------------
--  Popup menu (own implementation: fully gamepad navigable)
--  items = { { text = "...", getText = fn, onClick = fn, keepOpen = bool }, ... }
-- ---------------------------------------------------------------------------
local menu

local function buildMenu()
  menu = CreateFrame("Frame", "BlacktideMenu", UIParent, "BackdropTemplate")
  menu:SetBackdrop({ bgFile = WHITE, edgeFile = TIP_EDGE, tile = true, tileSize = 16, edgeSize = 16,
                     insets = { left = 4, right = 4, top = 4, bottom = 4 } })
  menu:SetBackdropColor(unpack(C.bg))
  menu:SetBackdropBorderColor(unpack(C.border))
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetToplevel(true)
  menu:SetSize(340, 100)
  menu:SetPoint("CENTER", 0, 40)
  menu:EnableMouse(true)
  menu:Hide()

  menu.title = UI.Text(menu, "GameFontNormal")
  menu.title:SetPoint("TOPLEFT", 14, -12)
  menu.title:SetPoint("RIGHT", -14, 0)
  menu.title:SetJustifyH("LEFT")
  menu.title:SetTextColor(C.accent[1], C.accent[2], C.accent[3])

  menu.list = UI.VList(menu, { rows = 10, rowH = 28, width = 316, cols = { { x = 8, w = 290 } } })
  menu.list.frame:SetPoint("TOPLEFT", 12, -36)
  menu.list.render = function(row, item)
    local t = item.getText and item.getText() or item.text or ""
    row.cols[1]:SetText(t)
  end
  local function choose(item)
    if not item then return end
    if item.keepOpen then
      if item.onClick then item.onClick() end
      menu.list:Refresh()
    else
      menu:Hide()
      if item.onClick then item.onClick() end
    end
  end
  menu.list.onActivate = choose
  menu.list.onClick = function(item) choose(item) end

  menu.hint = UI.Text(menu, "GameFontHighlightSmall")
  menu.hint:SetPoint("BOTTOMLEFT", 14, 8)
  menu.hint:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  menu.ctx = {
    onAction = function(action)
      if action == "BACK" then menu:Hide() return end
      menu.list:HandleAction(action)
    end,
  }
  menu:SetScript("OnShow", function(s)
    s:SetScale((BT.GamePad and BT.GamePad.UIActive()) and 1.1 or 1)
    BT.GamePad.Push(s.ctx)
    s.hint:SetText((BT.GamePad.UIActive()) and UI.PadText(BT.L.hint_menu, 16) or "")
  end)
  menu:SetScript("OnHide", function(s) BT.GamePad.Pop(s.ctx) end)
  menu.ctx.frame = menu
  addGlow(menu)
  if not cursor then buildCursor() end
  tinsert(UISpecialFrames, "BlacktideMenu")
end

function UI.Menu(titleText, items)
  if not menu then buildMenu() end
  if menu:IsShown() then menu:Hide() end
  menu.title:SetText(titleText or "")
  local n = math.min(#items, 10)
  menu:SetHeight(36 + n * 28 + 28)
  menu.list:SetData(items)
  menu:Show()
  menu:Raise()
end

function UI.CloseMenu()
  if menu and menu:IsShown() then menu:Hide() end
end

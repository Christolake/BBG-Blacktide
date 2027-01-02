local ADDON, BT = ...

-- ============================================================================
--  UI toolkit (the guild website's skin: bbgblacktide.com)
--  Everything is built from plain frames (no Blizzard dropdowns or templates
--  that gamepad users can't navigate). Lists, tabs and menus are driven by
--  BT.GamePad through the same "actions" the mouse uses.
-- ============================================================================
local UI = { refreshers = {} }
BT.UI = UI

local WHITE = "Interface\\Buttons\\WHITE8x8"
-- the game's own window pieces (tinted with the guild colors)
local HILITE = "Interface\\Buttons\\ButtonHilight-Square"
-- edges are a single fine line, as on the website: one physical pixel, so
-- they stay crisp at any UI scale
local function px()
  local h = GetPhysicalScreenSize and select(2, GetPhysicalScreenSize())
  local sc = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
  if not h or not sc or h <= 0 or sc <= 0 then return 1 end
  return math.max(0.5, 768 / h / sc)
end
local function edge(inset, size)
  local skin = BT.Skins.Current()
  if skin.chrome == "classic" then
    local i = inset or 3
    return { bgFile = WHITE, edgeFile = skin.widgetBorder, tile = true, tileSize = 16,
      edgeSize = size or 12, insets = { left=i, right=i, top=i, bottom=i } }
  end
  local e = px()
  local i = e
  return { bgFile = WHITE, edgeFile = WHITE, edgeSize = e, insets = { left = i, right = i, top = i, bottom = i } }
end
UI.EdgeBackdrop = edge
-- The website's palette: a near-black ground, panels with a violet cast,
-- bone for anything that matters, and blood red kept to small marks (the
-- selected tab, the main button, a selection, a warning). The neutrals are
-- fixed; only the accent follows the guild colour the officers chose
-- (UI.ApplyTheme), blood red until they choose one.
local function hex(h, a)
  return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, a }
end
UI.BLOOD = "b3141a"

-- Presentation only. Roster records, permission checks and rules keep the
-- game's unformatted rank names and guild-specific indices.
-- The colours are the rank kit's (Media/ranks), the same in both guilds.
-- hex tints the insignia and label. The optional text tint keeps a dark
-- metal legible in chat. A second tone is either a gradient or a reflection.
local RANK_KIT = {
  ["guild master"] = { id = "guild_master", bars = 1, emblem = "helmet_horned", hex = "4caed0", shine = "b4faff", text = "afdbe5" },
  warchief = { id = "warchief", bars = 0, emblem = "helmet_horned", hex = "f7d978", shine = "fff1c1" },
  warlord = { id = "warlord", bars = 1, emblem = "helmet_plain", hex = "c389ff", shine = "e7ccff" },
  ["blood guard"] = { id = "blood_guard", bars = 0, emblem = "helmet_plain", hex = "ff5900", gradient = "f20c0c", text = "f78b6b" },
  ["stone guard"] = { id = "stone_guard", bars = 1, emblem = "fist", hex = "906a50", gradient = "ffd0c6", text = "d5bcae" },
  ["iron lord"] = { id = "iron_lord", bars = 0, emblem = "fist", hex = "899bb0", gradient = "f1f7ff", text = "d0d5db" },
  warsworn = { id = "warsworn", bars = 0, emblem = "greataxe", hex = "58cc78" },
  ravager = { id = "ravager", bars = 0, emblem = "shield", hex = "397be5", gradient = "84bcff", text = "9ebdec" },
  grunt = { id = "grunt", bars = 2, hex = "749471", labelOnly = true },
  initiate = { id = "initiate", bars = 1, hex = "69a948", labelOnly = true },
}
RANK_KIT.gm = RANK_KIT["guild master"]
local officerRanks = {
  blacktide = { "warchief", "warlord", "blood guard" },
  tiderises = { "warlord", "blood guard" },
}
function UI.RankColor(rank,index,guildKey)
  local key=(rank or ""):lower()
  local order=officerRanks[guildKey]
  local chief=guildKey=="tiderises" and key=="warchief"
  local k = index==0 and not chief and RANK_KIT.gm or RANK_KIT[key] or (order and RANK_KIT[order[index]])
  if k and not k.labelOnly then return k.hex, true, k end
  return nil, false
end

-- ---------------------------------------------------------------------------
--  Rank icons (Media/ranks: the Blacktide rank kit). Each icon is a few layers
--  on one 16 px canvas, drawn back to front - the bars, then the rank's emblem -
--  all in the rank's colour; Media/ranks/flat holds them already coloured, for
--  chat text. By the rank's name: names are the same in both guilds, numbers
--  are not. Presentation only: an icon never grants anything.
-- ---------------------------------------------------------------------------
local RANK_MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\ranks\\"
-- a rank's icon: { id, bars, emblem, hex }, or nil
function UI.RankKit(rank, index, guild)
  if type(rank) ~= "string" or rank == "" then return nil end
  local key=rank:lower()
  local cfg=index==0 and key=="warchief" and BT.GuildCfgByName and BT.GuildCfgByName(guild or BT.GuildName())
  local k = RANK_KIT[index == 0 and not (cfg and cfg.key=="tiderises") and "guild master" or key]
  -- my own guild: its last rank (the game says how many it has)
  if not k and type(index) == "number" and (guild == nil or guild == BT.GuildName()) and GuildControlGetNumRanks then
    local ok, count = pcall(GuildControlGetNumRanks)
    if ok and type(count) == "number" and index == count - 1 then k = RANK_KIT.initiate end
  end
  return k
end
-- its layers' files, back to front
function UI.RankLayers(rank, index, guild)
  local k = UI.RankKit(rank, index, guild)
  if not k then return nil end
  local out, prefix = {}, k.emblem and "titled_bar_" or "regular_bar_"
  for i = 1, k.bars do out[#out + 1] = prefix .. i end
  if k.emblem then out[#out + 1] = k.emblem end
  return out, k
end
-- a holder for one (12 px: the kit's canvas shown pixel for pixel)
-- The Dad KP donut: 60 beads around a ring, filled clockwise from the top.
-- d:SetValue(value, cap, caption): the number in the middle, the caption under it.
function UI.Donut(parent, size, bead)
  size, bead = size or 72, bead or 7
  local d = CreateFrame("Frame", nil, parent)
  d:SetSize(size, size)
  local ring, beads = size / 2 - bead / 2 - 1, {}
  for i = 1, 60 do
    local a = math.pi / 2 - (i - .5) / 60 * 2 * math.pi
    local t = d:CreateTexture(nil, "ARTWORK")
    t:SetSize(bead, bead)
    t:SetPoint("CENTER", d, "CENTER", math.cos(a) * ring, math.sin(a) * ring)
    beads[i] = t
  end
  d.value = UI.Text(d, BT.Font("GameFontHighlightLarge"))
  d.value:SetPoint("CENTER", 0, 5)
  d.caption = UI.Text(d, BT.Font("GameFontDisableSmall"))
  d.caption:SetPoint("TOP", d.value, "BOTTOM", 0, -1)
  function d:SetValue(value, cap, caption)
    value = tonumber(value) or 0
    local lit = cap and cap > 0 and math.floor(60 * math.min(1, math.max(0, value) / cap) + .5) or 0
    for i, t in ipairs(beads) do
      if i <= lit then t:SetColorTexture(.86, .62, .30, 1) else t:SetColorTexture(.22, .18, .16, 1) end
    end
    self.value:SetText(tostring(value))
    self.caption:SetText(caption or (cap and ("/ " .. cap)) or "")
  end
  return d
end

-- Two fading halves of a reflection. Only the visible part of the original
-- texture is sampled, so a moving highlight never spills beyond its frame.
function UI.RankReflection(parent, tint, file, layer)
  local c = hex(tint, file and 1 or .115)
  local clear, peak = CreateColor(c[1],c[2],c[3],0), CreateColor(unpack(c))
  local parts = {}
  for i=1,2 do
    local t=parent:CreateTexture(nil,file and "ARTWORK" or "BACKGROUND",nil,layer)
    if file then t:SetTexture(file) else t:SetColorTexture(1,1,1,1) end
    t:SetGradient("HORIZONTAL",i==1 and clear or peak,i==1 and peak or clear)
    t:Hide()
    parts[i]=t
  end
  local half = file and .25 or .19
  local active=false
  return function(time, reverse)
    if time>=1.2 then
      if active then parts[1]:Hide(); parts[2]:Hide(); active=false end
      return
    end
    active=true
    local center=(time/1.2)*(1+2*half)-half
    if reverse then center=1-center end
    local width=parent:GetWidth()
    for i,t in ipairs(parts) do
      local left=center+(i-2)*half
      local a,b=math.max(0,left),math.min(1,left+half)
      if a>=b then t:Hide() else
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT",parent,"TOPLEFT",a*width,0)
        t:SetPoint("BOTTOMRIGHT",parent,"BOTTOMRIGHT",(b-1)*width,0)
        if file then t:SetTexCoord(a,b,0,1) end
        t:SetAlpha(math.min(1,(b-a)/half))
        t:Show()
      end
    end
  end
end

function UI.RankIconFrame(parent, size, standalone)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(size or 12, size or 12)
  f.large = (size or 12) > 20                        -- (the 128 px art: Media/ranks/large)
  f.standalone = standalone or false
  if f.large and not standalone then
    -- The Kraken carries a smaller rank seal. Keep the inline kit at full size.
    f.kraken = f:CreateTexture(nil,"BACKGROUND")
    f.kraken:SetTexture("Interface\\AddOns\\"..ADDON.."\\Media\\pins\\kraken")
    f.kraken:SetSize(size*.86,size*.86)
    f.kraken:SetPoint("TOPLEFT")
    local seal = CreateFrame("Frame",nil,f)
    seal:SetSize(size*.54,size*.54)
    seal:SetPoint("BOTTOMRIGHT")
    local disc = seal:CreateTexture(nil,"BACKGROUND")
    disc:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    disc:SetAllPoints(seal)
    disc:SetVertexColor(.045,.035,.05)
    f.seal = seal
  end
  f.layers = {}
  f.reflections = {}
  f:Hide()
  return f
end
function UI.SetRankIcon(f, rank, index, guild)
  local files, k = UI.RankLayers(rank, index, guild)
  if f.large then f:SetScript("OnUpdate",nil) end
  for _,effect in pairs(f.reflections) do effect(8) end
  if not files then f:Hide(); return false end
  local base = hex(k.hex,1)
  local edge = k.gradient and hex(k.gradient,1)
  local canvas = f.large and not f.standalone and f.seal or f
  if f.large and not f.standalone then f.kraken:SetVertexColor(unpack(base)) end
  local shine=k.shine or (f.standalone and k.id=="ravager" and "e3f5ff")
  for i, file in ipairs(files) do
    local t = f.layers[i]
    if not t then
      t = canvas:CreateTexture(nil, "ARTWORK", nil, i - 1)
      t:SetAllPoints(canvas)
      f.layers[i] = t
    end
    if f.large then
      t:SetTexture(RANK_MEDIA .. "large\\" .. file)
      t:SetTexCoord(0, 1, 0, 1)
    else
      t:SetTexture(RANK_MEDIA .. file)
      t:SetTexCoord(0.125, 0.875, 0.125, 0.875)
    end
    if edge and CreateColor and t.SetGradient then
      t:SetGradient("HORIZONTAL",CreateColor(unpack(base)),CreateColor(unpack(edge)))
    else
      t:SetVertexColor(unpack(base))
    end
    if f.large and shine and CreateColor and t.SetGradient then
      local key=k.id..i
      if not f.reflections[key] then
        f.reflections[key]=UI.RankReflection(canvas,shine,RANK_MEDIA.."large\\"..file,i+1)
      end
    end
    t:Show()
  end
  for i = #files + 1, #f.layers do f.layers[i]:Hide() end
  if f.large and shine and f.reflections[k.id..1] then
    local first,second=f.reflections[k.id..1],f.reflections[k.id..2]
    local clock=0
    f:SetScript("OnUpdate",function(_,dt)
      clock=(clock+dt)%(f.standalone and 3 or 8)
      first(clock)
      if second then second(clock) end
    end)
  end
  f:Show()
  return true
end
-- the icon inside a line of text (already coloured), or ""
function UI.RankInline(rank, index, guild, size)
  local k = UI.RankKit(rank, index, guild)
  if not k then return "" end
  size = size or 12
  return "|T" .. RANK_MEDIA .. "flat\\" .. k.id .. ":" .. size .. ":" .. size .. ":0:0:16:16:2:14:2:14|t"
end

-- the hex colour of a rank (as UI.RankLabel colours it), or nil
function UI.RankHex(rank,index,guild)
  if type(rank)~="string" or rank=="" then return nil end
  local k=RANK_KIT[rank:lower()]
  if k and k.labelOnly and index~=0 then return k.hex end
  local cfg=BT.GuildCfgByName and BT.GuildCfgByName(guild or BT.GuildName())
  return (UI.RankColor(rank,index,cfg and cfg.key))
end
function UI.RankLabel(rank,index,guild)
  if type(rank)~="string" or rank=="" then return "" end
  local color=UI.RankHex(rank,index,guild)
  return color and ("|cff"..color..rank.."|r") or rank
end
local C = BT.Skins.Palette()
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
  PADBACK = "gamepad-xbox1-view-normal", PADFORWARD = "gamepad-xbox1-menu-normal",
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
-- Attach once to a centered Blizzard hold prompt. Play is idempotent
-- until release. The prompt itself still owns the radial animation.
function UI.HoldFeedback(icon)
  local fx=CreateFrame("Frame",nil,icon)
  fx:SetAllPoints(icon.NormalTexture or icon)
  fx:EnableMouse(false)
  local function layer(atlas)
    local t=fx:CreateTexture(nil,"OVERLAY")
    t:SetAtlas("gamepad-press&hold-"..atlas)
    t:SetBlendMode("ADD")
    t:SetPoint("CENTER")
    return t
  end
  local wave=layer("loadBar")
  local glow=layer("loadBar-glw-BG")
  glow:SetAllPoints(fx)
  local elapsed,scale,size
  local function update(_,dt)
    elapsed=elapsed+dt
    local p=math.min(1,elapsed/.25)
    if wave:IsShown() then
      icon:SetScale(scale*(1+.10*(1-p)^2))
      local width=size*(1+.32*p)
      wave:SetSize(width,width)
      wave:SetAlpha(.85*(1-p)^2)
      if p==1 then wave:Hide() end
    end
    glow:SetAlpha(.12+.06*math.sin(elapsed*4)+.72*math.max(0,1-elapsed/.1))
  end
  function fx:Reset()
    if not elapsed then return end
    elapsed=nil
    self:SetScript("OnUpdate",nil)
    icon:SetScale(scale)
    self:Hide()
  end
  function fx:Play()
    if elapsed then return end
    elapsed,scale,size=0,icon:GetScale() or 1,self:GetWidth()
    if size<=0 then size=24 end
    wave:Show()
    self:Show()
    update(self,0)
    self:SetScript("OnUpdate",update)
    if BT.db.alertSound and BT.PlaySound then BT.PlaySound("hold_complete") end
  end
  fx:Hide()
  icon:HookScript("OnHide",function() fx:Reset() end)
  return fx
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
  ["LT/RT"] = { "PADLTRIGGER", "PADRTRIGGER" },
  ["Up/Down"] = { "PADDUP", "PADDDOWN" }, ["Arriba/Abajo"] = { "PADDUP", "PADDDOWN" },
  ["Left/Right"] = { "PADDLEFT", "PADDRIGHT" }, ["Izq/Der"] = { "PADDLEFT", "PADDRIGHT" },
  ["Down"] = { "PADDDOWN" }, ["Abajo"] = { "PADDDOWN" }, ["Up"] = { "PADDUP" }, ["Arriba"] = { "PADDUP" },
  ["Left"] = { "PADDLEFT" }, ["Izq"] = { "PADDLEFT" }, ["Right"] = { "PADDRIGHT" }, ["Der"] = { "PADDRIGHT" },
  ["D-pad"] = { "DPAD" }, ["Cruceta"] = { "DPAD" },
  ["R3"] = { "PADRSTICK" },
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

-- buttons that show their controller button (b:SetPadKey)
UI.padButtons = {}
function UI.UpdatePadKey(b)
  local on = BT.GamePad and BT.GamePad.UIActive()
  local size = math.min(22, (b:GetHeight() or 24) - 4)
  local n = 0
  for i, t in ipairs(b.padTokens or {}) do
    local tex = b.padIcons[i]
    if not tex then
      tex = b:CreateTexture(nil, "OVERLAY")
      b.padIcons[i] = tex
    end
    local a = on and UI.PadAtlas(t)
    if a then
      tex:SetAtlas(a)
      tex:SetSize(size, size)
      tex:ClearAllPoints()
      tex:SetPoint("LEFT", 5 + n * (size - 2), 0)
      tex:Show()
      n = n + 1
    else
      tex:Hide()
    end
  end
  for i = #(b.padTokens or {}) + 1, #b.padIcons do b.padIcons[i]:Hide() end
  b.label:ClearAllPoints()
  b.label:SetWordWrap(false)                     -- (one line: a long label is cut, never broken in two)
  if n > 0 then
    b.label:SetPoint("LEFT", 8 + n * (size - 2), 0)
    b.label:SetPoint("RIGHT", -6, 0)
  else
    b.label:SetPoint("LEFT", 6, 0)
    b.label:SetPoint("RIGHT", -6, 0)
  end
end
UI.padWatchers[#UI.padWatchers + 1] = function()
  for _, b in ipairs(UI.padButtons) do UI.UpdatePadKey(b) end
end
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

-- ---------------------------------------------------------------------------
--  Things the right stick scrolls: every list (UI.VList) and any other
--  scrolling area that registers itself. UI.PadScroll(window, rows) scrolls
--  the biggest one in sight in that window - its scroll bar moves, the
--  selection stays where it is (the D-pad moves the selection).
-- ---------------------------------------------------------------------------
UI.scrollers = {}
function UI.RegisterScroller(frame, scrollFn, canFn)
  UI.scrollers[#UI.scrollers + 1] = { frame = frame, scroll = scrollFn, can = canFn }
end
local function inside(f, root)
  while f do
    if f == root then return true end
    f = f.GetParent and f:GetParent()
  end
  return false
end
function UI.PadScroll(root, rows)
  if not root or rows == 0 then return false end
  local best, area = nil, 0
  for _, s in ipairs(UI.scrollers) do
    local f = s.frame
    if f:IsVisible() and inside(f, root) and (not s.can or s.can()) then
      local a = (f:GetWidth() or 0) * (f:GetHeight() or 0)
      if a > area then best, area = s, a end
    end
  end
  if not best then return false end
  best.scroll(rows)
  return true
end

-- Split panels own a focus scope. Background refreshes from the other
-- column must not steal the controller cursor.
local padScopes = setmetatable({}, { __mode = "k" })
function UI.SetPadScope(owner, scope)
  padScopes[owner] = scope
  local win = topWindow(owner)
  if win and scope and not inside(win.padTarget, scope) then win.padTarget = nil end
end
function UI.EnsurePadScope(owner, scope)
  local win = topWindow(owner)
  if win and not inside(win.padTarget, scope) and scope:IsVisible() then UI.PadPoint(scope, win) end
end
function UI.PadPoint(target, win)
  local ancestor = target
  while ancestor do
    local scope = padScopes[ancestor]
    if scope and not inside(target, scope) then return end
    ancestor = ancestor:GetParent()
  end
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
function UI.CursorAtlas() return cursorAtlas() end
-- no controller cursor in this window for now (a view that shows its own)
function UI.PadClear(frame)
  local win = frame and topWindow(frame)
  if win then win.padTarget = nil end
end
local function buildCursor()
  cursor = CreateFrame("Frame", nil, UIParent)
  cursor:SetFrameStrata("TOOLTIP")          -- above everything: windows, menus, tooltips
  cursor:SetFrameLevel(9000)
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

-- The controller's focus glow around a window of ours, the way the game's
-- gamepad interface glows its focused window (gold rim, soft halo, slow
-- pulse) but drawn in OUR shape: a rounded rim that follows the window's
-- carved border (or the menu's thin one), curves included. Built from two
-- pieces of art (Media\glowCorner / glowEdgeV / glowEdgeH), mirrored for
-- each corner and side.
--   inset = where the rim sits, from the frame's edge
--   k     = size of the art (1 = 22 px corner radius, 34 px halo)
UI.windows = {}
local GLOW = "Interface\\AddOns\\Blacktide\\Media\\"
local GLOW_S, GLOW_OUT = 64, 34                      -- (the art: size, halo width)
function UI.ShapeGlow(f, inset, k)
  local g = CreateFrame("Frame", nil, f)
  g:SetAllPoints()
  g:EnableMouse(false)
  g:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1))   -- behind the window, its crest and tabs
  local s, off = GLOW_S * k, inset - GLOW_OUT * k        -- piece size, where the pieces start
  local function piece(file, l, r, t, b)
    local tex = g:CreateTexture(nil, "BACKGROUND")
    tex:SetTexture(GLOW .. file)
    tex:SetTexCoord(l, r, t, b)
    return tex
  end
  local tl = piece("glowCorner", 0, 1, 0, 1)
  local tr = piece("glowCorner", 1, 0, 0, 1)
  local bl = piece("glowCorner", 0, 1, 1, 0)
  local br = piece("glowCorner", 1, 0, 1, 0)
  for _, c in ipairs({ tl, tr, bl, br }) do c:SetSize(s, s) end
  tl:SetPoint("TOPLEFT", off, -off)
  tr:SetPoint("TOPRIGHT", -off, -off)
  bl:SetPoint("BOTTOMLEFT", off, off)
  br:SetPoint("BOTTOMRIGHT", -off, off)
  local left = piece("glowEdgeV", 0, 1, 0, 1)
  left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
  local right = piece("glowEdgeV", 1, 0, 0, 1)
  right:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
  local top = piece("glowEdgeH", 0, 1, 0, 1)
  top:SetPoint("TOPLEFT", tl, "TOPRIGHT"); top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
  local bottom = piece("glowEdgeH", 0, 1, 1, 0)
  bottom:SetPoint("TOPLEFT", bl, "TOPRIGHT"); bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
  -- a slow breath, as the game's
  local pulse = g:CreateAnimationGroup()
  pulse:SetLooping("BOUNCE")
  local a = pulse:CreateAnimation("Alpha")
  a:SetFromAlpha(1)
  a:SetToAlpha(0.6)
  a:SetDuration(1.2)
  if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
  g:SetScript("OnShow", function() pulse:Play() end)
  g:SetScript("OnHide", function() pulse:Stop() end)
  return g
end

-- The game's OWN focus glow, as WoW Forever draws it (FocusEffects.lua,
-- FrameGlowMixin): one atlas texture around the frame, chosen by the frame's
-- style. Our windows are the game's dialog frame (carved "diamond metal"
-- border, UI-DialogBox), whose glow is "gamepad-uiframediamondmetal-focus-large"
-- 6 px outside the frame - so it follows our shape exactly, curves included.
-- Only a texture: the game's focus manager is never involved (no taint).
-- Its color and opacity follow the game's options (CVars GamepadFocusStateColor:
-- 1 gold, 2 black, 3 blue; GamepadFocusStateOpacity), as the game's do.
local nativeGlows = {}
local function cvarNum(name)
  local get = (C_CVar and C_CVar.GetCVar) or GetCVar
  if not get then return nil end
  local ok, v = pcall(get, name)
  return ok and tonumber(v) or nil
end
local function styleNative(g)
  local c = cvarNum("GamepadFocusStateColor")
  local r, gg, b = 1, 1, 1
  if c == 1 then r, gg, b = 1, 0.9, 0.4 elseif c == 2 then r, gg, b = 0, 0, 0 elseif c == 3 then r, gg, b = 0.3, 0.5, 1 end
  g.tex:SetVertexColor(r, gg, b)
  local a = cvarNum("GamepadFocusStateOpacity")
  g:SetAlpha(a and math.max(0, math.min(1, a)) or 1)
end
-- behind: the "small" dialog glow is a FILLED glow the game draws BEHIND its
-- popups (DialogFrameGlowTemplate: strata BACKGROUND, sublevel -8); drawn
-- above, it covered the menu with a wash of the focus color.
local function nativeGlow(f, atlas, out, behind)
  if not atlasExists(atlas) or not (C_Texture and C_Texture.GetAtlasInfo) then return nil end
  local g = CreateFrame("Frame", nil, f)
  g:SetPoint("TOPLEFT", -out, out)
  g:SetPoint("BOTTOMRIGHT", out, -out)
  g:EnableMouse(false)
  if behind then
    g:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1))
    g.tex = g:CreateTexture(nil, "BACKGROUND", nil, -8)
  else
    -- ABOVE the window, as the game's (FrameGlowTemplate: frameLevel 505):
    -- the art is the lit rim itself, drawn over the border; its middle is empty
    g:SetFrameLevel(math.min(9000, f:GetFrameLevel() + 40))
    g.tex = g:CreateTexture(nil, "OVERLAY")
  end
  if not pcall(g.tex.SetAtlas, g.tex, atlas) then return nil end
  g.tex:SetAllPoints()
  g.native = true
  styleNative(g)
  nativeGlows[#nativeGlows + 1] = g
  return g
end
do
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("CVAR_UPDATE")
  ev:SetScript("OnEvent", function(_, _, name)
    if name == "GamepadFocusStateColor" or name == "GamepadFocusStateOpacity" or name == nil then
      for _, g in ipairs(nativeGlows) do styleNative(g) end
    end
  end)
end

-- the game's glow when this client has it, else our own shaped one
-- (/bt gamepad glow switches between them: BT.db.padGlow = "own")
local function addGlow(f, inset, k, atlas)
  f.glowNative = nativeGlow(f, atlas or "gamepad-uiframediamondmetal-focus-large", 6, atlas ~= nil and atlas:find("small", 1, true) ~= nil)
  f.glowOwn = UI.ShapeGlow(f, inset or 2, k or 0.5)
  if f.glowNative then f.glowNative:Hide() end
  f.glowOwn:Hide()
  f.glow = f.glowNative or f.glowOwn
  UI.windows[#UI.windows + 1] = f
end
function UI.UpdateGlows()
  local pad = BT.GamePad and BT.GamePad.UIActive()
  -- ours by default (it follows our window's border); the game's with /bt gamepad glow
  local own = not (BT.db and BT.db.padGlow == "native")
  for _, w in ipairs(UI.windows) do
    if w.glowOwn then
      local on = pad and w:IsShown() and BT.GamePad.HasFocus(w) or false
      local useOwn = own or not w.glowNative
      w.glowOwn:SetShown(on and useOwn)
      if w.glowNative then w.glowNative:SetShown(on and not useOwn) end
    end
  end
end
UI.padWatchers[#UI.padWatchers + 1] = UI.UpdateGlows

-- ---------------------------------------------------------------------------
--  Theme: Blacktide is fixed. Other profiles may choose an accent or tabard
--  colour. Palette entries are
--  changed in place, so windows built afterwards use them. Already open
--  windows take the new edges at once and the rest as they redraw.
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

-- UI.ApplyTheme(main, edge): only `edge` counts now, as the accent (the
-- neutrals are the website's and never change). nil = blood red.
local function applyAccent(main, accent)
  if type(accent) ~= "table" then accent = hex(BT.Skins.Current().artFallback) end
  local a = normalize(accent, 0.12, 0.55)
  local r, g, b = a[1], a[2], a[3]
  set(C.blood, r, g, b)
  set(C.edge, r, g, b)
  set(C.sel, r, g, b, 0.22)
  set(C.btnActive, r, g, b, 1)
  set(C.tabOnBorder, r, g, b, 1)
  -- as text the accent is lifted towards white, so it reads on the dark ground
  local l = 0.3 * r + 0.59 * g + 0.11 * b
  local k = l < 0.4 and (0.4 - l) / (1 - l) or 0
  set(C.bloodText, r + (1 - r) * k + 0.15, g + (1 - g) * k + 0.07, b + (1 - b) * k + 0.07)
end

local function applyTabard(main, edge)
  if type(main) ~= "table" or type(edge) ~= "table" then return end
  local m = normalize(main, 0.18, 0.6)
  local e = normalize(edge, 0.35, 0.85)
  local mr, mg, mb = m[1], m[2], m[3]
  local er, eg, eb = e[1], e[2], e[3]
  -- (window opacity: UI.ApplyWindowOpacity, the main window only)
  set(C.bg, mr * 0.07 + 0.01, mg * 0.07 + 0.01, mb * 0.07 + 0.01, 0.97)
  set(C.panel, mr * 0.14 + 0.01, mg * 0.14 + 0.01, mb * 0.14 + 0.01, 0.92)
  set(C.border, er, eg, eb, 1)
  set(C.borderDim, er * 0.5, eg * 0.5, eb * 0.5, 1)
  set(C.sel, mr * 1.2, mg * 1.2, mb * 1.2, 0.38)
  set(C.btn, mr * 0.4, mg * 0.4, mb * 0.4, 1)
  set(C.btnHover, mr * 0.75, mg * 0.75, mb * 0.75, 1)
  set(C.btnActive, mr, mg, mb, 1)
  set(C.plaque, mr * 0.24, mg * 0.24, mb * 0.24, 1)
  set(C.tint, 0.55 + mr * 0.45, 0.55 + mg * 0.45, 0.55 + mb * 0.45, 1)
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

function UI.ApplyTheme(main, accent)
  if BT.Skins.Current().colorMode == "fixed" then
    local palette=BT.Skins.Palette()
    for key,value in pairs(palette) do
      local entry=C[key] or {}
      for i=1,4 do entry[i]=value[i] end
      C[key]=entry
    end
  elseif BT.Skins.Current().colorMode == "tabard" then
    applyTabard(main, accent)
  else
    applyAccent(main, accent)
  end
end

function UI.InitSkin()
  -- Existing modules cache C and its entries, so replace in place.
  local palette=BT.Skins.Palette()
  for key,value in pairs(palette) do
    local entry=C[key] or {}
    for i=1,4 do entry[i]=value[i] end
    C[key]=entry
  end
  local saved=BT.db and BT.db.theme
  if type(saved)=="table" and saved.skin==BT.Skins.Current().id then
    UI.ApplyTheme(saved.main, saved.accent or saved.edge)
  end
end

-- Guild accent for profiles that explicitly opt in. The fixed Blacktide
-- profile ignores the network and saved guild colour.
local function hexRGB(h)
  if type(h) ~= "string" or not h:match("^%x%x%x%x%x%x$") then return nil end
  return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 }
end

local function chosenAccent()
  local N = BT.Network
  if N and N.OwnColorChoice and N.OwnColorChoice() and N.OwnColor then
    return hexRGB(N.OwnColor())
  end
  return nil
end
UI.ChosenAccent = chosenAccent

local function guildTheme()
  local skin=BT.Skins.Current()
  if skin.colorMode=="fixed" then return nil, hexRGB(skin.artFallback) end
  if skin.colorMode=="accent" then return nil, chosenAccent() or hexRGB(skin.artFallback) end
  local own=BT.Network and BT.Network.OwnColor and hexRGB(BT.Network.OwnColor())
  if own then return {own[1]*.75,own[2]*.75,own[3]*.75}, own end
  local main, rim=tabardColors()
  if main and rim then return main,rim end
  local cfg=BT.MyGuildCfg and BT.MyGuildCfg()
  local fallback=(cfg and cfg.theme) or (BT.Config and BT.Config.guilds and BT.Config.guilds.blacktide and BT.Config.guilds.blacktide.theme)
  if fallback and fallback.main and fallback.edge then return fallback.main,fallback.edge end
  local a=hexRGB(skin.artFallback)
  return {a[1]*.75,a[2]*.75,a[3]*.75},a
end

function UI.ArtAccent()
  local _,a=guildTheme()
  return a[1],a[2],a[3]
end
UI.TabardAvailable = function() return tabardColors() ~= nil end

function UI.RefreshTheme()
  if not BT.db then return end
  local main, accent=guildTheme()
  UI.ApplyTheme(main,accent)
  BT.db.theme={skin=BT.Skins.Current().id, main=main, accent=accent}
  for _,w in ipairs(UI.windows or {}) do
    if w.SetBackdropColor and w.backdropInfo then
      UI.ApplyWindowOpacity(w)
      w:SetBackdropBorderColor(unpack(C.border))
    end
    if w.plaque and w.plaque.tex and BT.Skins.Current().chrome=="classic" then
      w.plaque.tex:SetVertexColor(C.border[1]*.6+.4,C.border[2]*.6+.4,C.border[3]*.6+.4)
    end
  end
  UI.RefreshLabels()
end

BT.On("PLAYER_LOGIN", function() BT.After(4, UI.RefreshTheme) end)
BT.On("PLAYER_GUILD_UPDATE", function() BT.After(1, UI.RefreshTheme) end)

-- ---------------------------------------------------------------------------
--  Localized labels
-- ---------------------------------------------------------------------------
local labels = {}

function UI.Text(parent, font, key, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY", font or BT.Font("GameFontHighlight"))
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
-- Panel / "card": a dark panel inside one fine edge.
function UI.Box(parent, bg, border)
  local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  f:SetBackdrop(edge())
  f:SetBackdropColor(unpack(bg or C.panel))
  f:SetBackdropBorderColor(unpack(border or C.border))
  return f
end

-- Normal buttons never participate in the secure frame hierarchy.
function UI.Button(parent, w, h, key, onClick)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(w, h)
  b:SetBackdrop(edge(2, 10))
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
  b.label = UI.Text(b, BT.Font("GameFontHighlight"), key)
  b.label:SetPoint("LEFT", 6, 0)
  b.label:SetPoint("RIGHT", -6, 0)
  b.label:SetWordWrap(false)
  b.label:SetJustifyH("CENTER")
  b.label:SetTextColor(C.text[1], C.text[2], C.text[3])
  b:SetScript("OnEnter", function(s) s:SetBackdropColor(unpack(C.btnHover)) end)
  b:SetScript("OnLeave", function(s) s:SetBackdropColor(unpack(s.bgColor)) end)
  b:SetScript("OnClick", function(s, btn)
    -- a view-only rank (BT.ObserverSelf): an officer action says why, and does nothing
    if s.officerAction and s.officerAction() then BT.Print(BT.L.observer_no_rank) return end
    if onClick then onClick(s, btn) end
  end)
  function b:SetLabel(t) self.label:SetText(t) end
  -- the controller button that does the same, shown in the button before its
  -- text (only with the Gamepad UI on): b:SetPadKey("PAD3") or {"PADDLEFT", "PADDRIGHT"}
  function b:SetPadKey(tokens)
    self.padTokens = type(tokens) == "table" and tokens or { tokens }
    if not self.padIcons then
      self.padIcons = {}
      UI.padButtons[#UI.padButtons + 1] = self
    end
    UI.UpdatePadKey(self)
  end
  function b:SetActive(on)
    self.bgColor = on and C.btnActive or C.btn
    self:SetBackdropColor(unpack(self.bgColor))
  end
  return b
end

-- ---------------------------------------------------------------------------
--  War Button: the guild website's call-to-action look on a UI.Button (it
--  keeps everything a button does: click, gamepad focus, pad key, SetActive).
--  A pointed plate with a dark red rim and rivets, dark at rest, crimson when
--  hovered or active; the label in spaced capitals in the title font.
--  Media\buttons\war_button.tga: 256x128, row 1 at rest, row 2 hovered; three
--  slices (40 px point, stretchable middle, 40 px point).
-- ---------------------------------------------------------------------------
local WAR_TEX = "Interface\\AddOns\\" .. ADDON .. "\\Media\\buttons\\war_button.tga"
local WAR_CAP = 40 / 256
local function spaced(text)
  text = tostring(text or ""):upper()
  -- one space between letters, three between words (letter spacing)
  local words = {}
  for w in text:gmatch("%S+") do
    local letters = {}
    for ch in w:gmatch("[%z\1-\127\194-\244][\128-\191]*") do letters[#letters + 1] = ch end
    words[#words + 1] = table.concat(letters, " ")
  end
  return table.concat(words, "   ")
end
UI.SpacedCaps = spaced

-- the war buttons fade between at rest and lit (one shared driver, only while
-- some button is changing)
local WAR_FADE = 0.18
local warMoving, warDriver = {}, nil
local function warStep(b, dt)
  local goal = b.warGoal or 0
  local v = b.warLit or 0
  if v < goal then v = math.min(goal, v + dt / WAR_FADE) elseif v > goal then v = math.max(goal, v - dt / WAR_FADE) end
  b.warLit = v
  for _, t in ipairs(b.warLitParts) do t:SetAlpha(v) end
  b.label:SetTextColor(0.89 + 0.11 * v, 0.85 + 0.01 * v, 0.77 + 0.09 * v)
  return v == goal
end
local function warFade(b, lit)
  b.warGoal = lit and 1 or 0
  if not CreateFrame then warStep(b, WAR_FADE) return end
  if not warDriver then
    warDriver = CreateFrame("Frame")
    warDriver:SetScript("OnUpdate", function(self, dt)
      for btn in pairs(warMoving) do if warStep(btn, dt) then warMoving[btn] = nil end end
      if not next(warMoving) then self:Hide() end
    end)
  end
  warMoving[b] = true
  warDriver:Show()
end

-- (tests: advance the fade without frames)
function UI.WarFadeStep(dt) for btn in pairs(warMoving) do if warStep(btn, dt) then warMoving[btn] = nil end end end

-- The SPECIAL BUTTON (the website's call-to-action look: pointed ends, spaced
-- capitals, a crimson fade). Kept for a special occasion; no button uses it
-- for now (it stood out too much against the rest of the interface).
function UI.SpecialStyle(b)
  if not b or b.warStyled == true then return b end
  b.warStyled = true
  b:SetBackdrop(nil)
  -- the plain button's colour changes now draw nothing
  b.SetBackdropColor, b.SetBackdropBorderColor = function() end, function() end
  local hl = b:GetHighlightTexture()
  if hl then hl:SetAlpha(0) end
  local parts = {}
  for i = 1, 3 do
    local t = b:CreateTexture(nil, "BACKGROUND")
    t:SetTexture(WAR_TEX)
    parts[i] = t
  end
  b.warParts = parts
  -- the lit row over the rest row, faded in and out
  local lit = {}
  for i = 1, 3 do
    local t = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    t:SetTexture(WAR_TEX)
    t:SetAllPoints(parts[i])
    t:SetAlpha(0)
    lit[i] = t
  end
  b.warLitParts = lit
  local function layout()
    local h = b:GetHeight() or 30
    local cap = math.floor(h * 40 / 64 + 0.5)
    parts[1]:ClearAllPoints(); parts[1]:SetPoint("TOPLEFT"); parts[1]:SetPoint("BOTTOMLEFT"); parts[1]:SetWidth(cap)
    parts[3]:ClearAllPoints(); parts[3]:SetPoint("TOPRIGHT"); parts[3]:SetPoint("BOTTOMRIGHT"); parts[3]:SetWidth(cap)
    parts[2]:ClearAllPoints(); parts[2]:SetPoint("TOPLEFT", parts[1], "TOPRIGHT"); parts[2]:SetPoint("BOTTOMRIGHT", parts[3], "BOTTOMLEFT")
  end
  for i, p in ipairs({ parts, lit }) do
    local top = i == 1 and 0 or 0.5
    p[1]:SetTexCoord(0, WAR_CAP, top, top + 0.5)
    p[2]:SetTexCoord(WAR_CAP, 1 - WAR_CAP, top, top + 0.5)
    p[3]:SetTexCoord(1 - WAR_CAP, 1, top, top + 0.5)
  end
  local function look(on) warFade(b, on) end
  b.warLook = look
  layout()
  b:HookScript("OnSizeChanged", layout)
  -- the label: spaced capitals in the title font; plain capitals when spacing
  -- would not fit the button
  local file = BT.FontFile and BT.FontFile("title", nil)
  if file then b.label:SetFont(file, 11, "") end
  b.label:SetPoint("LEFT", 14, 0)
  b.label:SetPoint("RIGHT", -14, 0)
  local key = b.label.labelKey
  b.label.labelKey = nil                       -- (UI.RefreshLabels would undo the spacing)
  local function setText(t)
    b.label:SetText(spaced(t))
    local room = (b:GetWidth() or 0) - 28
    if b.label.GetStringWidth and room > 0 and (b.label:GetStringWidth() or 0) > room then
      b.label:SetText(tostring(t or ""):upper())
    end
  end
  -- a caller's own text replaces the locale key (no longer refreshed from it)
  function b:SetLabel(t) self.warKey = nil; setText(t) end
  b.warKey = key
  setText(key and BT.L[key] or b.label:GetText())
  UI.OnRefresh(function() if b.warKey then setText(BT.L[b.warKey]) end end)
  -- hooked, so a tooltip the caller sets on the button keeps working
  b:HookScript("OnEnter", function() look(true) end)
  b:HookScript("OnLeave", function(s) look(s.warActive == true) end)
  function b:SetActive(on) self.warActive = on and true or false; look(self.warActive) end
  b.warGoal, b.warLit = 0, 0
  warStep(b, 0)
  return b
end

-- A protected frame can lock its parents AND frames it is anchored to.
-- Use an ordinary visual button and an independent, invisible secure click
-- target. The target only ever has UIParent as parent/anchor; screen geometry
-- is copied as numbers out of combat. The secure state driver hides the
-- target and clears its macro when combat starts. No protected reparenting
-- or anchoring is needed when the player closes or drags a window in combat.
local secureTargets = {}
local function syncSecure(entry)
  if InCombatLockdown() then return end
  local proxy, action = entry.proxy, entry.action
  if not action then
    action = CreateFrame("Button", entry.name, UIParent, "SecureActionButtonTemplate,SecureHandlerStateTemplate")
    action:Hide()
    action:SetAttribute("_onstate-btcombat", [[
      if newstate == "c" then
        self:SetAttribute("macrotext", "")
        self:Hide()
      end
    ]])
    RegisterStateDriver(action, "btcombat", "[combat] c; n")
    entry.configure(action, proxy)
    action:SetScript("OnEnter", function() proxy:SetBackdropColor(unpack(C.btnHover)) end)
    action:SetScript("OnLeave", function() proxy:SetBackdropColor(unpack(proxy.bgColor)) end)
    entry.action = action
  end
  if not proxy:IsVisible() then
    if action:IsShown() then action:Hide() end
    return
  end
  local left, bottom = proxy:GetLeft(), proxy:GetBottom()
  if not left or not bottom then
    if action:IsShown() then action:Hide() end
    return
  end
  local scale = proxy:GetEffectiveScale() / UIParent:GetEffectiveScale()
  local x, y, w, h = left * scale, bottom * scale, proxy:GetWidth() * scale, proxy:GetHeight() * scale
  local strata, level = proxy:GetFrameStrata(), proxy:GetFrameLevel() + 1
  if entry.x ~= x or entry.y ~= y or entry.w ~= w or entry.h ~= h then
    action:ClearAllPoints()
    action:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
    action:SetSize(w, h)
    entry.x, entry.y, entry.w, entry.h = x, y, w, h
  end
  if entry.strata ~= strata then action:SetFrameStrata(strata); entry.strata = strata end
  if entry.level ~= level then action:SetFrameLevel(level); entry.level = level end
  if not action:IsShown() then action:Show() end
end

function UI.SecureButton(parent, w, h, name, configure)
  local proxy = UI.Button(parent, w, h)
  local entry = { proxy = proxy, name = name, configure = configure }
  secureTargets[#secureTargets + 1] = entry
  proxy:HookScript("OnShow", function() syncSecure(entry) end)
  proxy:HookScript("OnHide", function() syncSecure(entry) end)
  syncSecure(entry)
  return proxy
end

do
  local driver = CreateFrame("Frame")
  driver:SetScript("OnUpdate", function()
    if InCombatLockdown() then return end
    for _, entry in ipairs(secureTargets) do syncSecure(entry) end
  end)
end

-- An officer action in War Council: greyed for a view-only rank, unless the
-- game itself lets that rank do it (perm: "invite", "promote", "demote",
-- "remove", "motd", "officernote"; nil = an addon-only officer action).
function UI.OfficerAction(b, perm)
  local function locked()
    if BT.CouncilObserver and BT.CouncilObserver() then
      return not (perm == "remove" and BT.ObserverSelf() and BT.GameCan(perm))
    end
    return false
  end
  b.officerAction = locked
  local function shade() b:SetAlpha(locked() and .4 or 1) end
  b:HookScript("OnShow", shade)
  shade()
  return b
end

function UI.EditBox(parent, w, h)
  local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
  e:SetSize(w, h)
  e:SetBackdrop(edge(2, 10))
  e:SetBackdropColor(unpack(C.field))
  e:SetBackdropBorderColor(unpack(C.borderDim))
  e:SetFontObject(BT.Font("GameFontHighlight"))
  e:SetAutoFocus(false)
  e:SetTextInsets(8, 8, 0, 0)
  e:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
  return e
end

-- Multiline edit boxes auto-grow with their text in the WoW client.
-- Constrain the visible area (not the editable text) so it cannot cover controls.
function UI.ScrollEditBox(parent, w, h)
  local viewport = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  viewport:SetSize(w - 26, h)
  if viewport.SetClipsChildren then viewport:SetClipsChildren(true) end
  local field = UI.EditBox(viewport, w - 26, h)
  field:SetMultiLine(true)
  viewport:SetScrollChild(field)
  field:HookScript("OnTextChanged", function(self)
    if self:GetText() == "" then
      self:SetHeight(h)
      viewport:SetVerticalScroll(0)
    end
  end)
  -- A multi-line box sizes itself to its text; keep the whole area writable.
  field:HookScript("OnSizeChanged", function(self, _, height)
    if type(height) == "number" and height < h - 0.5 then self:SetHeight(h) end
  end)
  field:HookScript("OnCursorChanged", function(_, _, y, _, lineHeight)
    if type(y) ~= "number" or type(lineHeight) ~= "number" then return end
    local top = viewport:GetVerticalScroll()
    local bottom = -y + lineHeight
    if -y < top then
      viewport:SetVerticalScroll(math.max(0, -y))
    elseif bottom > top + h then
      viewport:SetVerticalScroll(math.min(viewport:GetVerticalScrollRange(), math.max(0, bottom - h)))
    end
  end)
  return field, viewport
end

-- Placeholder text for an EditBox (disappears when there is text).
-- Search shortcuts belong to the visible view in the top controller context.
local searches={}
function UI.ActiveSearch(frame)
  if not frame then return end
  local focus=GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
  for i=#searches,1,-1 do
    local s=searches[i]
    local e=s.edit
    if e:IsVisible() and (not focus or focus==e) and (not s.active or s.active()) then
      local p=e
      while p and p~=frame do p=p:GetParent() end
      if p then return s end
    end
  end
end
local function searchControls(edit,fs,filter,active,clearFilter)
  local s={edit=edit,active=active}
  searches[#searches+1]=s
  local function focus()
    edit:SetFocus()
    edit:HighlightText()
  end
  local function options()
    edit:ClearFocus()
    local items=filter()
    if not items then return end
    items[#items+1]={text=BT.L.clear,onClick=function() edit:SetText("");if clearFilter then clearFilter() end end}
    UI.Menu(BT.L.menu_filters,items)
  end
  s.focus=focus;s.filter=options
  local function shortcut(side,token,fallback,callback)
    local b=CreateFrame("Button",nil,edit)
    b:SetPoint(side,side=="LEFT" and 1 or -1,0)
    b:SetSize(24,edit:GetHeight())
    local caption
    if side=="RIGHT" and edit:GetWidth()>=260 then
      caption=UI.Button(edit,90,edit:GetHeight()-2,"menu_filters",options)
      caption:SetPoint("RIGHT",-1,0)
      b:ClearAllPoints();b:SetPoint("RIGHT",caption,"LEFT",-1,0)
    end
    local glyph=UI.Text(b,BT.Font("GameFontHighlightSmall"))
    glyph:SetPoint("CENTER")
    b:SetScript("OnClick",callback)
    b:SetScript("OnEnter",function()
      if GameTooltip then
        GameTooltip:SetOwner(b,"ANCHOR_TOP")
        GameTooltip:SetText(side=="LEFT" and BT.L.search_label or BT.L.menu_filters)
      end
    end)
    b:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
    return function(on)
      b:SetShown(on)
      if caption then caption:SetShown(on or clearFilter~=nil) end
      if on then glyph:SetText(UI.PadIcon(token,21,fallback)) end
    end
  end
  local left=shortcut("LEFT","PADBACK","V",focus)
  local right=shortcut("RIGHT","PADFORWARD","≡",options)
  local lens=edit:CreateTexture(nil,"ARTWORK")
  lens:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  lens:SetPoint("LEFT",26,0);lens:SetSize(14,14)
  local function refresh()
    local gp=BT.GamePad
    local on=gp.UIActive() and (not gp.Yielded or not gp.Yielded())
    local wide=edit:GetWidth()>=180
    left(on);right(on);lens:SetShown(on and wide)
    local a=on and (wide and 43 or 27) or 8
    local b=on and (edit:GetWidth()>=260 and 117 or 27) or (clearFilter and edit:GetWidth()>=260 and 96 or 8)
    edit:SetTextInsets(a,b,0,0)
    fs:ClearAllPoints();fs:SetPoint("LEFT",a,0);fs:SetPoint("RIGHT",-b,0)
  end
  UI.padWatchers[#UI.padWatchers+1]=refresh
  refresh()
end

function UI.Placeholder(edit, key, filter, active, clearFilter)
  local fs = UI.Text(edit, BT.Font("GameFontDisableSmall"), key)
  fs:SetPoint("LEFT", 6, 0)
  fs:SetPoint("RIGHT", -6, 0)
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  local function upd(s) fs:SetShown((s:GetText() or "") == "" and not s:HasFocus()) end
  edit:HookScript("OnTextChanged", upd)
  edit:HookScript("OnEditFocusGained", upd)
  edit:HookScript("OnEditFocusLost", upd)
  -- a window that sets its own handler afterwards (SetScript drops hooks):
  -- the placeholder hooks itself in again
  edit._phUpd = upd
  if not edit._phWrapped then
    edit._phWrapped = true
    local setScript = edit.SetScript
    edit.SetScript = function(self, event, fn)
      setScript(self, event, fn)
      if self._phUpd and (event == "OnTextChanged" or event == "OnEditFocusGained" or event == "OnEditFocusLost") then
        self:HookScript(event, self._phUpd)
      end
    end
  end
  upd(edit)
  if filter then searchControls(edit,fs,filter,active,clearFilter) end
  return fs
end

-- Gamepad focus frame: a bone outline drawn around any frame.
function UI.AddFocus(f, pad)
  pad = pad or 3
  local fr = CreateFrame("Frame", nil, f, "BackdropTemplate")
  fr:SetPoint("TOPLEFT", -pad, pad)
  fr:SetPoint("BOTTOMRIGHT", pad, -pad)
  fr:SetBackdrop({ edgeFile = WHITE, edgeSize = 2 })
  fr:SetBackdropBorderColor(unpack(C.focus))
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
function UI.CheckMark(tex)
  if BT.Skins.Current().chrome == "flat" then
    tex:SetTexture("Interface\\AddOns\\Blacktide\\Media\\roles\\minimal\\check")
    tex:SetVertexColor(C.bloodText[1], C.bloodText[2], C.bloodText[3])
  else
    tex:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    tex:SetVertexColor(1, 1, 1)
  end
end

function UI.Check(parent, labelKey, icon, onChange, width)
  local x = icon and 48 or 26
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(width or (x + 96), 22)

  b.box = CreateFrame("Frame", nil, b, "BackdropTemplate")
  b.box:SetSize(20, 20)
  b.box:SetPoint("LEFT", 0, 0)
  b.box:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  b.box:SetBackdropColor(unpack(C.field))
  b.box:SetBackdropBorderColor(unpack(C.border))
  b.box:EnableMouse(false)
  b.mark = b.box:CreateTexture(nil, "OVERLAY")
  UI.CheckMark(b.mark)
  b.mark:SetPoint("CENTER")
  b.mark:SetSize(24, 24)
  b.mark:Hide()
  if icon then
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("LEFT", 26, 0)
    b.icon:SetTexture(icon)
  end
  b.label = UI.Text(b, BT.Font("GameFontHighlight"), labelKey)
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
    UI.CheckMark(self.mark)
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
  b:SetBackdropColor(unpack(C.field))
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 2, -2)
  b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  if icon then b.icon:SetTexture(icon) end
  function b:SetOn(v)
    self.on = v and true or false
    self.icon:SetAlpha(self.on and 1 or 0.3)
    self:SetBackdropBorderColor(unpack(self.on and (BT.Skins.Current().chrome == "flat" and C.tabOnBorder or C.border) or C.borderDim))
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

function UI.DismissRow(row,text)
  if not row.dismissBg then
    local bg=row:CreateTexture(nil,"BORDER",nil,1)
    bg:SetAllPoints(row)
    bg:SetColorTexture(179/255,20/255,26/255,1)
    row.dismissBg=bg
  end
  row.dismissBg:Show()
  row.cols[1]:SetTextColor(1,1,1)
  row.cols[1]:SetText(text)
end

function UI.VList(parent, opt)
  local self = setmetatable({}, VList)
  self.rowH = opt.rowH or 24
  self.nRows = opt.rows or 12
  self.cols = opt.cols or {}
  self.data = {}
  self.offset = 0
  self.sel = 1
  self.showSel = true
  self.persistentSelection = opt.persistentSelection
  local flat = BT.Skins.Current().chrome == "flat"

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
    r.bg:SetColorTexture(1, 1, 1, (not flat and i % 2 == 0) and 0.03 or 0)
    r.headBg = r:CreateTexture(nil, "BACKGROUND", nil, 1)
    r.headBg:SetAllPoints()
    r.headBg:SetColorTexture(unpack(C.head))
    r.headBg:Hide()
    r.dismissBg=false
    r.selTex = r:CreateTexture(nil, "BORDER")
    r.selTex:SetAllPoints()
    r.selTex:SetColorTexture(unpack(C.sel))
    r.selTex:Hide()
    r.selMark = false
    r.selParts = false
    if flat and opt.sidebarSelection then
      r.selMark = r:CreateTexture(nil, "BORDER", nil, 1)
      r.selMark:SetPoint("TOPLEFT", 0, 0)
      r.selMark:SetPoint("BOTTOMLEFT", 0, 0)
      r.selMark:SetWidth(3)
      r.selMark:SetColorTexture(unpack(C.tabOnBorder))
      r.selMark:Hide()
      do
        -- Match the site's rounded left edge without stretching corner art
        -- when a list uses taller rows. The right edge stays square.
        local radius = math.min(8, math.floor(self.rowH / 2))
        r.selTex:ClearAllPoints()
        r.selTex:SetPoint("TOPLEFT", radius, 0)
        r.selTex:SetPoint("BOTTOMRIGHT", 0, 0)
        r.selMark:ClearAllPoints()
        r.selMark:SetPoint("TOPLEFT", 0, -radius)
        r.selMark:SetPoint("BOTTOMLEFT", 0, radius)
        r.selParts = {}
        local function part(layer)
          local t = r:CreateTexture(nil, "BORDER", nil, layer)
          t:Hide()
          r.selParts[#r.selParts + 1] = t
          return t
        end
        local middle = part(0)
        middle:SetPoint("TOPLEFT", 0, -radius)
        middle:SetPoint("BOTTOMLEFT", 0, radius)
        middle:SetWidth(radius)
        middle:SetColorTexture(unpack(C.sel))
        for _, bottom in ipairs({false, true}) do
          for _, edge in ipairs({false, true}) do
            local t = part(edge and 1 or 0)
            t:SetSize(radius, radius)
            t:SetPoint(bottom and "BOTTOMLEFT" or "TOPLEFT", 0, 0)
            t:SetTexture(GLOW .. (edge and "selection-edge" or "selection-fill"))
            t:SetTexCoord(0, 1, bottom and 1 or 0, bottom and 0 or 1)
            t:SetVertexColor(unpack(edge and C.tabOnBorder or C.sel))
          end
        end
      end
    end
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(unpack(C.hover))
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(self.rowH - 4, self.rowH - 4)
    r.icon:SetPoint("LEFT", 2, 0)
    r.icon:Hide()
    r.cols = {}
    for c, def in ipairs(self.cols) do
      local fs = r:CreateFontString(nil, "OVERLAY", def.font or BT.Font("GameFontHighlight"))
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

  -- scrollbar: the mouse drags its thumb, or clicks the bar to jump there
  local track = CreateFrame("Frame", nil, f)
  track:SetPoint("TOPRIGHT", 0, 0)
  track:SetPoint("BOTTOMRIGHT", 0, 0)
  track:SetWidth(12)
  track:SetFrameLevel(f:GetFrameLevel() + 20)          -- (above the rows: it gets the clicks)
  track:EnableMouse(true)
  local tbg = track:CreateTexture(nil, "BACKGROUND")
  tbg:SetAllPoints()
  tbg:SetColorTexture(1, 1, 1, 0.07)
  local thumb = CreateFrame("Button", nil, track)
  thumb:SetWidth(10)
  thumb:SetFrameLevel(track:GetFrameLevel() + 1)
  local ttex = thumb:CreateTexture(nil, "ARTWORK")
  ttex:SetAllPoints()
  ttex:SetColorTexture(unpack(C.thumb))
  thumb:SetScript("OnEnter", function() ttex:SetAlpha(1) end)
  thumb:SetScript("OnLeave", function() ttex:SetAlpha(0.85) end)
  self.track, self.thumb = track, thumb
  local function cursorY()
    local _, y = GetCursorPosition()
    return y / (track:GetEffectiveScale() or 1)
  end
  -- rows per pixel of thumb travel
  local function perPixel()
    local n = #self.data
    local h = self.rowH * self.nRows
    local th = math.max(28, h * self.nRows / math.max(1, n))
    return math.max(0, n - self.nRows) / math.max(1, h - th)
  end
  thumb:SetScript("OnMouseDown", function()
    local y0, off0, k = cursorY(), self.offset, perPixel()
    thumb:SetScript("OnUpdate", function()
      if not IsMouseButtonDown or not IsMouseButtonDown("LeftButton") then thumb:SetScript("OnUpdate", nil) return end
      local off = math.floor(off0 + (y0 - cursorY()) * k + 0.5)
      if off ~= self.offset then self.offset = off; self:ClampOffset(); self:Refresh() end
    end)
  end)
  thumb:SetScript("OnMouseUp", function() thumb:SetScript("OnUpdate", nil) end)
  track:SetScript("OnMouseDown", function()
    local top = track:GetTop()
    if not top then return end
    local h = track:GetHeight()
    local frac = math.max(0, math.min(1, (top - cursorY()) / math.max(1, h)))
    self.offset = math.floor(frac * math.max(0, #self.data - self.nRows) + 0.5)
    self:ClampOffset()
    self:Refresh()
  end)
  -- controller: the right stick scrolls (the game's "R" mark on the bar)
  self.padR = thumb:CreateTexture(nil, "OVERLAY")          -- (on the thumb: above the bar)
  self.padR:SetSize(26, 26)
  self.padR:SetPoint("CENTER", thumb, "CENTER", 0, 0)
  self.padR:Hide()
  UI.padWatchers[#UI.padWatchers + 1] = function() if self.frame:IsVisible() then self:Refresh() end end

  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(_, d) self:Scroll(-d * 3) end)
  UI.RegisterScroller(f, function(rows) self:Scroll(rows) end,
    function() return #self.data > self.nRows end)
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
  if keepPosition then
    -- keep the scroll where the wheel / right stick left it: a refresh never
    -- jumps back to the selection (the D-pad brings it back into sight)
    self.sel = math.max(1, math.min(#self.data, self.sel))
    self:ClampOffset()
  else
    self:EnsureVisible()
  end
  self:Refresh()
end

function VList:GetSelected()
  return self.data[self.sel], self.sel
end

function VList:Refresh()
  for i, r in ipairs(self.rows) do
    local idx = self.offset + i
    local item = i <= self.nRows and self.data[idx] or nil
    r.item = item
    r.dataIndex = idx
    if item then
      r:Show()
      r.icon:Hide()
      r.headBg:Hide()
      if r.dismissBg then r.dismissBg:Hide() end
      for _, fs in ipairs(r.cols) do
        fs:SetText("")
        fs:SetAlpha(1)
        fs:SetTextColor(C.text[1], C.text[2], C.text[3])
      end
      if self.render then
        local ok, err = pcall(self.render, r, item, idx)
        if not ok then BT.Err("list render", err) end
      end
      local selected = idx == self.sel and not not (self.showSel or self.persistentSelection)
      r.selTex:SetShown(selected)
      if r.selMark then r.selMark:SetShown(selected) end
      if r.selParts then for _,t in ipairs(r.selParts) do t:SetShown(selected) end end
      if selected and self.showSel and self.frame:IsVisible() then UI.PadPoint(r) end
    else
      r:Hide()
    end
  end
  -- the selection scrolled out of sight (right stick / wheel): no cursor on another row
  if self.frame:IsVisible() and (self.sel <= self.offset or self.sel > self.offset + self.nRows) then
    local w = topWindow(self.frame)
    if w and w.padTarget and w.padTarget.GetParent and w.padTarget:GetParent() == self.frame then w.padTarget = nil end
  end
  local n = #self.data
  if n > self.nRows then
    local h = self.rowH * self.nRows
    local th = math.max(28, h * self.nRows / n)
    local maxOff = n - self.nRows
    local y = (h - th) * (self.offset / maxOff)
    self.thumb:ClearAllPoints()
    self.thumb:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -1, -y)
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
  -- the selection is out of sight (scrolled away with the right stick or the
  -- wheel): the D-pad picks up from what is on screen, it doesn't jump back
  if self.sel <= self.offset or self.sel > self.offset + self.nRows then
    local from = delta > 0 and (self.offset + 1) or math.min(#self.data, self.offset + self.nRows)
    local j = self:NearestSelectable(from, delta > 0 and 1 or -1)
    if j then
      self.sel = j
      self:Refresh()
      if self.onSelect then self.onSelect(self.data[self.sel], self.sel) end
      return
    end
  end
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
--  Window opacity (Rigging, 50 - 100 %): the main window only. 100 % = the
--  dialog background fully tinted AND the solid layer fully on: opaque.
--  50 %: half the background, no solid layer.
-- ---------------------------------------------------------------------------
function UI.Opacity()
  local op = tonumber(BT.db and BT.db.bgOpacity) or 90
  return math.max(50, math.min(100, op)) / 100
end

function UI.ApplyWindowOpacity(w)
  local a = w.isMain and UI.Opacity() or 1
  if w.SetBackdropColor then w:SetBackdropColor(C.tint[1], C.tint[2], C.tint[3], a) end
  if w.solid then
    w.solid:SetColorTexture(C.bg[1], C.bg[2], C.bg[3], math.max(0, math.min(1, (a - 0.5) * 2)))
  end
end

-- ---------------------------------------------------------------------------
--  Horizontal slider (Rigging, banner edit mode): drag it, click the track,
--  or Left / Right on the controller (the list steps it).
--  UI.Slider(parent, width, min, max, step, onChange(value))
--  slider:SetQuiet(value): move it without calling onChange
-- ---------------------------------------------------------------------------
function UI.Slider(parent, width, min, max, step, onChange)
  local s = CreateFrame("Slider", nil, parent, "BackdropTemplate")
  s:SetOrientation("HORIZONTAL")
  s:SetSize(width, 16)
  s:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-SliderBar-Background", edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
                  tile = true, tileSize = 8, edgeSize = 8, insets = { left = 3, right = 3, top = 6, bottom = 6 } })
  s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  s:SetMinMaxValues(min, max)
  s:SetValueStep(step or 1)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:EnableMouseWheel(true)
  s:SetScript("OnMouseWheel", function(self, d) self:SetValue(self:GetValue() + d * (step or 1)) end)
  s:SetScript("OnValueChanged", function(self, v)
    if self.quiet then return end
    v = math.floor(v / (step or 1) + 0.5) * (step or 1)
    if onChange then onChange(v) end
  end)
  function s:SetQuiet(v)
    self.quiet = true
    self:SetValue(v)
    self.quiet = false
  end
  return s
end

-- ---------------------------------------------------------------------------
--  Window
--  opts: crest = true       big crest at the top-left (main window only)
--        contentTop = n     distance from the top edge to the content (default 36)
--        plaqueW = n        width of the title plaque
-- ---------------------------------------------------------------------------
-- ---------------------------------------------------------------------------
--  Combat: the addon steps aside. Every open Blacktide window (and menu) is
--  hidden when a fight starts - before the game locks anything, so the
--  controller and the screen are the player's again - and the windows come
--  back as they were when it ends. A window opened during a fight waits for
--  the end of it.
-- ---------------------------------------------------------------------------
UI.windows = {}
local inFight = InCombatLockdown and InCombatLockdown() or false
local combatHidden = {}
local toldFight = false
local function holdForFight(f)
  for _, w in ipairs(combatHidden) do if w == f then return end end
  combatHidden[#combatHidden + 1] = f
end
function UI.InFight() return inFight end
local function stepAside()
  inFight = true
  local open = {}
  for _, f in ipairs(UI.windows) do if f:IsShown() then open[#open + 1] = f end end
  for _, f in ipairs(open) do holdForFight(f) end
  for _, f in ipairs(open) do if f:IsShown() then f:Hide() end end
  if BlacktideMenu and BlacktideMenu:IsShown() then BlacktideMenu:Hide() end   -- (a menu is not brought back)
  if #open > 0 and not toldFight then
    toldFight = true
    BT.Print(BT.L.combat_hidden)
  end
end
local function comeBack()
  inFight = false
  toldFight = false
  local list = combatHidden
  combatHidden = {}
  -- the main window first: its tabs' windows come back as its children
  table.sort(list, function(a, b) return (a == BlacktideMainFrame) and b ~= BlacktideMainFrame end)
  for _, f in ipairs(list) do if not f:IsShown() then f:Show() end end
end
UI.StepAside, UI.ComeBack = stepAside, comeBack
do
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_REGEN_DISABLED")
  ev:RegisterEvent("PLAYER_REGEN_ENABLED")
  ev:SetScript("OnEvent", function(_, e)
    if e == "PLAYER_REGEN_DISABLED" then stepAside() else comeBack() end
  end)
end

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
  local skin=BT.Skins.Current()
  f.sectionTitle = false
  if opts.paper then
    f:Hide()
    opts.paper(f)
    f.title=UI.Text(f,BT.Font("GameFontNormalLarge"),titleKey)
    f.title:SetPoint("TOPLEFT",20,-6)
  elseif skin.chrome=="classic" then
    -- the game's classic dialog frame (thick carved border), tinted with the
    -- guild colors: border = tabard border color, background = tabard color
    f:SetBackdrop({
      bgFile = skin.windowBackground,
      edgeFile = skin.windowBorder,
      tile = true, tileSize = 32, edgeSize = 32,
      insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    f:SetBackdropBorderColor(unpack(C.border))
    -- a solid layer under the game's (half see-through) dialog background, so
    -- 100 % really is opaque. Only the main window follows the opacity option;
    -- every other window (menus, recipes, forms...) is always opaque.
    f.isMain = opts.main and true or false
    f.solid = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    f.solid:SetPoint("TOPLEFT", 11, -12)
    f.solid:SetPoint("BOTTOMRIGHT", -12, 11)
    UI.ApplyWindowOpacity(f)
    f:Hide()

    -- title on the game's header plaque (overlaps the top edge)
    local plaque = CreateFrame("Frame", nil, f)
    plaque:SetSize((opts.plaqueW or 280) + 140, 64)
    plaque:SetPoint("TOP", 0, 12)
    plaque:SetFrameLevel(f:GetFrameLevel() + 6)
    plaque.tex = plaque:CreateTexture(nil, "ARTWORK")
    plaque.tex:SetAllPoints()
    plaque.tex:SetTexture(skin.headerTexture)
    plaque.tex:SetVertexColor(C.border[1] * 0.6 + 0.4, C.border[2] * 0.6 + 0.4, C.border[3] * 0.6 + 0.4)
    f.plaque = plaque
    f.title = UI.Text(plaque, BT.Font("GameFontNormal"), titleKey)
    f.title:SetPoint("TOP", plaque, "TOP", 0, -14)
    f.title:SetTextColor(C.accent[1], C.accent[2], C.accent[3])

  else
    -- the website's window: a flat near-black ground inside one fine edge
    f:SetBackdrop(edge())
    f:SetBackdropBorderColor(unpack(C.border))
    -- a solid layer under the background, so 100 % really is opaque. Only the
    -- main window follows the opacity option; every other window (menus,
    -- recipes, forms...) is always opaque.
    f.isMain = opts.main and true or false
    f.solid = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    f.solid:SetPoint("TOPLEFT", 1, -1)
    f.solid:SetPoint("BOTTOMRIGHT", -1, 1)
    UI.ApplyWindowOpacity(f)
    f:Hide()

    -- the title on a quiet strip across the top, with a fine rule under it
    local plaque = CreateFrame("Frame", nil, f)
    plaque:SetPoint("TOPLEFT", 1, -1)
    plaque:SetPoint("TOPRIGHT", -1, -1)
    plaque:SetHeight(opts.topTabs and 36 or 28)
    plaque:SetFrameLevel(f:GetFrameLevel() + 1)
    plaque.tex = plaque:CreateTexture(nil, "BACKGROUND")
    plaque.tex:SetAllPoints()
    plaque.tex:SetColorTexture(unpack(C.plaque))
    plaque.rule = plaque:CreateTexture(nil, "BORDER")
    plaque.rule:SetPoint("BOTTOMLEFT")
    plaque.rule:SetPoint("BOTTOMRIGHT")
    plaque.rule:SetHeight(px())
    plaque.rule:SetColorTexture(unpack(C.border))
    f.plaque = plaque
    f.title = UI.Text(plaque, BT.Font("GameFontNormalLarge"), titleKey)
    if opts.topTabs then
      f.crest = plaque:CreateTexture(nil, "ARTWORK")
      f.crest:SetSize(26, 26)
      f.crest:SetPoint("LEFT", 12, 0)
      f.crest:SetTexture(BT.Config and BT.Config.icon or BT.GuildEmblem(BT.GuildName()))
      f.title:SetPoint("LEFT", f.crest, "RIGHT", 10, 0)
      f.title:SetWidth(300)
      f.title:SetJustifyH("LEFT")
      f.title:SetWordWrap(false)
      f.sectionTitle = UI.Text(plaque, BT.Font("GameFontNormal"))
      f.sectionTitle:SetPoint("RIGHT", -42, 0)
      f.sectionTitle:SetWidth(365)
      f.sectionTitle:SetJustifyH("RIGHT")
      f.sectionTitle:SetWordWrap(false)
      f.sectionTitle:SetTextColor(unpack(C.dim))
    else
      f.title:SetPoint("CENTER", plaque, "CENTER", 0, 0)
    end
    f.title:SetTextColor(C.accent[1], C.accent[2], C.accent[3])

  end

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
  if opts.topTabs and skin.chrome=="flat" then
    f.closeBtn = UI.Button(f, 23, 23, nil, function() f:Hide() end)
    f.closeBtn:SetLabel("×")
    f.closeBtn:SetPoint("TOPRIGHT", -8, -7)
  else
    f.closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.closeBtn:SetPoint("TOPRIGHT", -5, -5)
  end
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

  f.hint = UI.Text(f, BT.Font("GameFontHighlightSmall"))
  f.hint:SetPoint("BOTTOMLEFT", 22, 14)
  f.hint:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  -- controller: what the buttons do, with the buttons' own icons, on a strip
  -- under the window (like the game's gamepad windows); only while this
  -- window has the controller
  f.padBar = CreateFrame("Frame", nil, f, "BackdropTemplate")
  f.padBar:SetHeight(36)
  f.padBar:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 10, 2)
  f.padBar:SetBackdrop(edge())
  f.padBar:SetBackdropColor(unpack(C.panel))
  f.padBar:SetBackdropBorderColor(unpack(C.border))
  f.padBar.text = f.padBar:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlight"))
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
  f.padBack:SetBackdrop(edge())
  f.padBack:SetBackdropColor(unpack(C.panel))
  f.padBack:SetBackdropBorderColor(unpack(C.border))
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

  UI.windows[#UI.windows + 1] = f
  f:SetScript("OnShow", function(s)
    if inFight then
      -- opened during a fight: it opens when the fight ends
      holdForFight(s)
      if not toldFight then toldFight = true; BT.Print(BT.L.combat_wait) end
      s:Hide()
      return
    end
    s:SetScale((BT.GamePad and BT.GamePad.UIActive()) and 1.1 or 1)
    BT.GamePad.Push(s.ctx)
    s:UpdateHint()
    if s.OnWindowShow then s:OnWindowShow() end
    if BT.Main and BT.Main.ChildShown then BT.Main.ChildShown(s) end      -- (opened from the main window?)
  end)
  f:SetScript("OnHide", function(s)
    BT.GamePad.Pop(s.ctx)
    if BT.Main and BT.Main.ChildHidden then BT.Main.ChildHidden(s) end
  end)

  tinsert(UISpecialFrames, name)
  return f
end

-- Vertical block tab attached to the RIGHT edge of a window.
-- tipTitleKey / tipTextKey are locale keys (looked up on hover).
-- "Something is waiting here" (join requests...): a pulsing gold glow round
-- an icon and a count in its corner. UI.AddAlert(frame, iconRegion) ->
-- frame:SetAlert(n) (0 / nil hides it).
function UI.AddAlert(f, around, pad, badgeOnly)
  pad = pad or 14                                  -- how far the glow reaches out of the icon (px)
  -- the glow: two layers (a bright gold border and an inner shine), pulsing fast
  local gf = CreateFrame("Frame", nil, f)
  gf:SetPoint("TOPLEFT", around, "TOPLEFT", -pad, pad)
  gf:SetPoint("BOTTOMRIGHT", around, "BOTTOMRIGHT", pad, -pad)
  gf:SetFrameLevel(f:GetFrameLevel() + 4)
  gf:EnableMouse(false)
  local border = gf:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
  border:SetBlendMode("ADD")
  border:SetVertexColor(C.accent[1], C.accent[2], C.accent[3])
  border:SetAllPoints()
  local border2 = gf:CreateTexture(nil, "OVERLAY")          -- (twice: stronger)
  border2:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
  border2:SetBlendMode("ADD")
  border2:SetVertexColor(C.accent[1] * 0.8, C.accent[2] * 0.8, C.accent[3] * 0.8)
  border2:SetAllPoints()
  local shine = gf:CreateTexture(nil, "OVERLAY")
  shine:SetTexture("Interface\\Buttons\\CheckButtonHilight")
  shine:SetBlendMode("ADD")
  shine:SetVertexColor(C.accent[1], C.accent[2], C.accent[3])
  shine:SetPoint("TOPLEFT", around, "TOPLEFT", -2, 2)
  shine:SetPoint("BOTTOMRIGHT", around, "BOTTOMRIGHT", 2, -2)
  gf:Hide()
  local ag = gf:CreateAnimationGroup()
  ag:SetLooping("BOUNCE")
  local a = ag:CreateAnimation("Alpha")
  a:SetFromAlpha(1)
  a:SetToAlpha(0.3)
  a:SetDuration(0.45)
  if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
  -- the count: white bold number on a black disc with a gold rim (a notification badge)
  local bf = CreateFrame("Frame", nil, f)
  bf:SetSize(22, 22)
  if badgeOnly then
    bf:SetPoint("TOPRIGHT", f, "TOPRIGHT", -7, -7)
  else
    bf:SetPoint("CENTER", around, "TOPRIGHT", -1, -1)
  end
  bf:SetFrameLevel(f:GetFrameLevel() + 8)
  bf:EnableMouse(false)
  local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
  local rim = bf:CreateTexture(nil, "ARTWORK", nil, 1)
  rim:SetTexture(DISC)
  rim:SetAllPoints()
  rim:SetVertexColor(C.accent[1], C.accent[2], C.accent[3])
  local disc = bf:CreateTexture(nil, "ARTWORK", nil, 2)
  disc:SetTexture(DISC)
  disc:SetPoint("TOPLEFT", 2, -2)
  disc:SetPoint("BOTTOMRIGHT", -2, 2)
  disc:SetVertexColor(0.04, 0.03, 0.03)
  local gloss = bf:CreateTexture(nil, "ARTWORK", nil, 3)     -- (a soft light on the top half)
  gloss:SetTexture(DISC)
  gloss:SetPoint("TOPLEFT", 4, -3)
  gloss:SetPoint("BOTTOMRIGHT", -4, 10)
  gloss:SetVertexColor(1, 1, 1, 0.12)
  local n = bf:CreateFontString(nil, "OVERLAY")
  n:SetFont(BT.FontFile("heading", STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"), 12, "OUTLINE")
  n:SetPoint("CENTER", 0, 0)
  n:SetTextColor(1, 1, 1)
  bf:Hide()
  -- red: a warning (a wanted player near) - the glow and the rim go red, "!" when no count
  function f:SetAlert(count, red)
    count = tonumber(count) or 0
    -- bone for news, the accent for a warning
    local c = red and C.bloodText or C.accent
    border:SetVertexColor(c[1], c[2], c[3])
    border2:SetVertexColor(c[1] * 0.8, c[2] * 0.8, c[3] * 0.8)
    rim:SetVertexColor(red and C.blood[1] or c[1], red and C.blood[2] or c[2], red and C.blood[3] or c[3])
    if count > 0 or red then
      if not badgeOnly and not gf:IsShown() then gf:Show(); ag:Play() end
      n:SetText(count > 9 and "9+" or (count > 0 and tostring(count) or "!"))
      bf:Show()
    else
      ag:Stop(); gf:Hide(); bf:Hide()
    end
  end
end

-- Website-style horizontal text navigation. One row, no icon boxes.
-- Keep the same activation/lock/alert interface as SideTab.
-- BETA on a section still being shaped (Spoils of War, the Game Pit). size:
-- the letters' height; anchored to the given point of `parent`.
function UI.BetaBadge(parent, point, x, y, size)
  size = size or 11
  local b = CreateFrame("Frame", nil, parent)
  b:SetFrameLevel((parent.GetFrameLevel and parent:GetFrameLevel() or 0) + 15)
  local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(.435, .608, .847, .95)
  local edge = b:CreateTexture(nil, "BORDER"); edge:SetPoint("TOPLEFT", 1, -1); edge:SetPoint("BOTTOMRIGHT", -1, 1)
  edge:SetColorTexture(.10, .14, .22, .35)
  local t = b:CreateFontString(nil, "OVERLAY", BT.Font("GameFontNormal"))
  local file, _, flags = t:GetFont()
  if file then t:SetFont(file, size, flags) end
  t:SetPoint("CENTER", 0, 0); t:SetTextColor(.06, .07, .10); t:SetText("BETA")
  b:SetSize(math.max(size * 3.2, (t:GetStringWidth() or 0) + size), size + 6)
  b:SetPoint(point or "TOPRIGHT", parent, point or "TOPRIGHT", x or 0, y or 0)
  b.text = t
  UI.betaBadges = UI.betaBadges or {}
  UI.betaBadges[#UI.betaBadges + 1] = b
  if BT.ScreenshotMode then b:SetAlpha(0) end
  return b
end
-- /bt screenshot: every BETA badge out of sight (alpha, so a badge's own Show/Hide still works)
function UI.SetBetaBadges(visible)
  for _, b in ipairs(UI.betaBadges or {}) do b:SetAlpha(visible and 1 or 0) end
end

function UI.TopTabBar(win)
  local bar = CreateFrame("Frame", nil, win)
  bar:SetPoint("TOPLEFT", 1, -37)
  bar:SetPoint("TOPRIGHT", -1, -37)
  bar:SetHeight(37)
  bar:SetFrameLevel(win:GetFrameLevel() + 2)
  local bg = bar:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(unpack(C.bg))
  local rule=bar:CreateTexture(nil,"BORDER")
  rule:SetPoint("BOTTOMLEFT")
  rule:SetPoint("BOTTOMRIGHT")
  rule:SetHeight(px())
  rule:SetColorTexture(unpack(C.border))
  -- A single indicator follows the active destination (including controller navigation).
  local overlay=CreateFrame("Frame",nil,bar)
  overlay:SetAllPoints(bar)
  overlay:SetFrameLevel(bar:GetFrameLevel()+2)
  overlay:EnableMouse(false)
  local indicator=overlay:CreateTexture(nil,"OVERLAY",nil,7)
  bar.indicator=indicator
  bar.indicatorX,bar.indicatorW,bar.selectedTab=false,false,false
  indicator:SetHeight(2)
  indicator:SetColorTexture(unpack(C.tabOnBorder))
  indicator:Hide()
  local function place(x,w)
    bar.indicatorX,bar.indicatorW=x,w
    indicator:ClearAllPoints()
    indicator:SetPoint("BOTTOMLEFT",bar,"BOTTOMLEFT",x,0)
    indicator:SetWidth(w)
    indicator:Show()
  end
  function bar:SelectTab(button)
    local x,w=button.tabX+3,button:GetWidth()-6
    if self.selectedTab==button then return end
    self.selectedTab=button
    if not self.indicatorX or not self:IsVisible() then
      self:SetScript("OnUpdate",nil)
      place(x,w)
      return
    end
    local fromX,fromW,elapsed=self.indicatorX,self.indicatorW,0
    self:SetScript("OnUpdate",function(_,dt)
      elapsed=math.min(.16,elapsed+dt)
      local t=1-(1-elapsed/.16)^3
      place(fromX+(x-fromX)*t,fromW+(w-fromW)*t)
      if elapsed>=.16 then self:SetScript("OnUpdate",nil) end
    end)
  end
  bar:SetScript("OnHide",function(self)
    self:SetScript("OnUpdate",nil)
    if self.selectedTab then place(self.selectedTab.tabX+3,self.selectedTab:GetWidth()-6) end
  end)
  UI.OnRefresh(function() indicator:SetColorTexture(unpack(C.tabOnBorder)) end)
  return bar
end

function UI.TopTab(bar, x, width, titleKey, tipTextKey, officer, onClick, icon)
  local b = CreateFrame("Button", nil, bar)
  b:SetSize(width, 37)
  b.active, b.locked, b.hovered, b.officerLabel, b.alertCount, b.alertRed = false, false, false, false, 0, false
  b:SetPoint("TOPLEFT", x, 0)
  b:SetFrameLevel(bar:GetFrameLevel() + 1)
  b.hover = b:CreateTexture(nil, "BACKGROUND")
  b.hover:SetAllPoints()
  b.hover:Hide()
  b.tabX, b.tabBar = x, bar
  b.label = UI.Text(b, BT.Font("GameFontNormal"), titleKey)
  local textInset = icon and 23 or officer and 28 or 8
  b.label:SetPoint("CENTER", icon and 8 or officer and -5 or 0, officer and 6 or 0)
  b.label:SetWidth(width - textInset)
  if icon then
    local texture = b:CreateTexture(nil, "ARTWORK")
    texture:SetSize(16, 16)
    texture:SetPoint("LEFT", 3, 0)
    texture:SetTexture(icon)
  end
  b.label:SetWordWrap(false)
  if officer then
    b.officerLabel = UI.Text(b, BT.Font("GameFontNormalSmall"), "tab_officer_badge")
    b.officerLabel:SetPoint("TOP", b.label, "BOTTOM", 0, -1)
    b.officerLabel:SetWidth(width - 28)
    b.officerLabel:SetWordWrap(false)
  end
  -- Blood-red notification marker, isolated from the animated tab underline.
  b.alertBg = b:CreateTexture(nil,"ARTWORK")
  b.alertBg:SetSize(23,19)
  b.alertBg:SetPoint("RIGHT",-4,0)
  b.alertBg:SetColorTexture(unpack(C.tabOnBorder))
  b.alertBg:Hide()
  local pulse=b.alertBg:CreateAnimationGroup()
  pulse:SetLooping("BOUNCE")
  local fade=pulse:CreateAnimation("Alpha")
  fade:SetFromAlpha(1); fade:SetToAlpha(.4); fade:SetDuration(.85)
  b.badge = UI.Text(b, BT.Font("GameFontHighlightSmall"))
  b.badge:SetPoint("CENTER", b.alertBg, "CENTER")
  b.badge:SetWidth(23)
  b.badge:SetJustifyH("CENTER")
  b.badge:Hide()
  function b:Paint()
    local color = self.active and C.accent or C.dim
    self.label:SetTextColor(color[1],color[2],color[3],self.locked and .6 or 1)
    if self.officerLabel then
      self.officerLabel:SetTextColor(C.bloodText[1],C.bloodText[2],C.bloodText[3],self.locked and .6 or 1)
    end
    self.hover:SetColorTexture(unpack(C.hover))
    self.hover:SetShown(not not self.hovered and not self.locked)
    local flagged=not self.locked and ((self.alertCount or 0)>0 or self.alertRed)
    self.badge:SetTextColor(unpack(C.accent))
    self.badge:SetShown(not not flagged)
    if flagged and not self.alertBg:IsShown() then self.alertBg:Show(); pulse:Play()
    elseif not flagged and self.alertBg:IsShown() then pulse:Stop(); self.alertBg:Hide() end
  end
  function b:SetLayout(x, width)
    self.tabX = x
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", x, 0)
    self:SetWidth(width)
    self.label:SetWidth(width - textInset)
    if self.officerLabel then self.officerLabel:SetWidth(width - 28) end
  end
  function b:SetActive(on) self.active=not not on; self:Paint(); if self.active and not self.locked then bar:SelectTab(self) end end
  function b:SetLocked(on) self.locked=not not on; self:Paint() end
  function b:SetAlert(n, red)
    self.alertCount=tonumber(n) or 0
    self.alertRed=not not red
    self.badge:SetText(self.alertCount>9 and "9+" or (self.alertCount>0 and tostring(self.alertCount) or "!"))
    self:Paint()
  end
  b:SetScript("OnClick", function(self) if not self.locked and onClick then onClick() end end)
  b:SetScript("OnEnter", function(self)
    self.hovered=true; self:Paint()
    GameTooltip:SetOwner(self,"ANCHOR_BOTTOM")
    GameTooltip:SetText(BT.ModuleLabels and BT.ModuleLabels.Get(titleKey) or BT.L[titleKey],unpack(C.accent))
    if tipTextKey then GameTooltip:AddLine(BT.L[tipTextKey],C.text[1],C.text[2],C.text[3],true) end
    if self.locked then GameTooltip:AddLine(BT.L.tab_locked_officers,C.bloodText[1],C.bloodText[2],C.bloodText[3],true) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(self) self.hovered=false; self:Paint(); GameTooltip:Hide() end)
  UI.OnRefresh(function() b:Paint() end)
  b:SetActive(false)
  return b
end

function UI.SideTab(win, index, icon, tipTitleKey, tipTextKey, onClick)
  local b = CreateFrame("Button", nil, win, "BackdropTemplate")
  b:SetSize(48, 48)
  b.baseY = -54 - (index - 1) * 52
  b:SetPoint("TOPLEFT", win, "TOPRIGHT", -3, b.baseY)
  b:SetFrameLevel(win:GetFrameLevel() + 2)
  b:SetBackdrop(edge(3, 14))
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 4, -4)
  b.icon:SetPoint("BOTTOMRIGHT", -4, 4)
  b.icon:SetTexture(icon)
  b.icon:SetTexCoord(0, 1, 0, 1)       -- preserve the illustrated forged-iron frame
  b:SetHighlightTexture(HILITE, "ADD")
  -- the active tab: a faint bone inner glow, edged in the accent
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
      self:SetBackdropBorderColor(unpack(C.tabOnBorder))
      self.icon:SetAlpha(1)
      self.glow:SetVertexColor(C.accent[1], C.accent[2], C.accent[3])
      self.glow:SetAlpha(0.35)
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
  UI.AddAlert(b, b.icon, 12)
  b:SetScript("OnClick", function() if onClick then onClick() end end)
  b:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_LEFT")
    GameTooltip:SetText(BT.ModuleLabels and BT.ModuleLabels.Get(tipTitleKey) or BT.L[tipTitleKey], 1, 0.82, 0)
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
  menu:SetBackdrop(edge(4, 16))
  menu:SetBackdropColor(unpack(C.bg))
  menu:SetBackdropBorderColor(unpack(C.border))
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetToplevel(true)
  menu:SetSize(340, 100)
  menu:SetPoint("CENTER", 0, 40)
  menu:EnableMouse(true)
  menu:Hide()

  menu.title = UI.Text(menu, BT.Font("GameFontNormal"))
  menu.title:SetPoint("TOPLEFT", 14, -12)
  menu.title:SetWidth(menu:GetWidth() - 28)
  menu.title:SetJustifyH("LEFT")
  menu.title:SetTextColor(C.accent[1], C.accent[2], C.accent[3])

  menu.list = UI.VList(menu, { rows = 10, rowH = 28, width = 316, cols = { { x = 8, w = 290 } } })
  menu.list.frame:SetPoint("TOPLEFT", 12, -36)
  menu.list.render = function(row, item)
    local t = item.getText and item.getText() or item.text or ""
    -- The row owns mouse and gamepad activation, including clicks on the box.
    local check = rawget(row, "menuCheck")
    if item.isChecked then
      if not check then
        check = UI.Check(row, nil, nil, nil, 290)
        row.menuCheck = check
        check:SetPoint("LEFT", 8, 0)
        check:EnableMouse(false)
      end
      check.label:SetText(t)
      check:SetChecked(item.isChecked())
      check:Show()
      row.cols[1]:Hide()
    else
      if check then check:Hide() end
      row.cols[1]:SetText(t)
      row.cols[1]:Show()
    end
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

  menu.hint = UI.Text(menu, BT.Font("GameFontHighlightSmall"))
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
    if BT.Main and BT.Main.ChildShown then BT.Main.ChildShown(s) end
  end)
  menu:SetScript("OnHide", function(s)
    BT.GamePad.Pop(s.ctx)
    if BT.Main and BT.Main.ChildHidden then BT.Main.ChildHidden(s) end
  end)
  menu.ctx.frame = menu
  addGlow(menu, 2, 0.4, "gamepad-uiframediamondmetal-focus-small")   -- (the thin menu border: the small glow)
  if not cursor then buildCursor() end
  tinsert(UISpecialFrames, "BlacktideMenu")
end

-- A painting behind a whole tab (Quarterdeck: the ship's deck; Tavern), faint
-- so the text on it stays readable. file: under Media; alpha 0..1.
function UI.PanelBackground(panel, file, alpha)
  local t = panel:CreateTexture(nil, "BACKGROUND", nil, -7)
  t:SetTexture("Interface\\AddOns\\Blacktide\\Media\\" .. file)
  t:SetPoint("TOPLEFT", -6, 6)
  t:SetPoint("BOTTOMRIGHT", 6, -6)
  t:SetAlpha(alpha or 0.3)
  return t
end

-- ---------------------------------------------------------------------------
--  Grid of cards (the Quarterdeck and Tavern hubs): a big icon, a title and a
--  line or two under it. Mouse: click a card. Controller: the D-pad moves
--  between cards, A opens.
--  g = UI.Grid(parent, { cols = 3, cardW = 230, cardH = 150, gap = 12 })
--  g:SetData(items)   item = { icon, title, sub, dim }
--  g.onActivate(item) ; g:HandleAction(action) -> true when handled
-- ---------------------------------------------------------------------------
local Grid = {}
Grid.__index = Grid

-- Registered emblem surfaces on a 256x256 art canvas. Each adjacent
-- column shares its boundary with the next: a single quad on the book,
-- three subtly bent strips on the cloth. Coordinates are local artwork,
-- never data received over the network.
local HERALDRY_SURFACES = {
  officersHandbook = {
    columns = {{106,62,130,157},{175,46,199,141}}, shade = { .91 },
    relief = .38,
  },
  warchiefsTent = {
    columns = {{48,53,44,87},{58,50,54,92},{69,53,65,88},{79,50,75,83}},
    shade = { .88, .71, .96 }, relief = .28,
  },
}
local EMBLEM_SHEET = "Interface\\GuildFrame\\GuildEmblemsLG_01"
local FALLBACK_EMBLEM = "Interface\\AddOns\\Blacktide\\Media\\quarterdeck\\blacktideHeraldry"
local function artTabard()
  local fallback = { .88, .88, .88 }
  if not (BT.Plates and BT.Plates.MyTabard) then return -1, fallback end
  local ok, t = pcall(BT.Plates.MyTabard)
  if not ok or type(t) ~= "table" then return -1, fallback end
  if t.emblem ~= nil and (tonumber(t.emblem) or 0) <= 0 then return -1, fallback end
  local style = tonumber(t.style)
  local color = hexRGB(t.ec)
  if not style or style < 0 or style > 255 or style ~= math.floor(style) or not color then return -1, fallback end
  return style, color
end

local function hideArtHeraldry(card)
  for _, tex in ipairs(card.artHeraldry or {}) do tex:Hide() end
end

-- Draw the same cropped guild emblem onto differently shaped surfaces.
-- Vertex offsets move the geometry rather than rotating atlas UVs, avoiding
-- sampling neighboring emblems. On a client without this API, a flat
-- rectangle within the surface still shows the correct tabard.
local function renderArtHeraldry(card, surface, style, color, dim)
  if not surface or style == nil or not color then
    hideArtHeraldry(card)
    card.artKey = false
    return
  end
  local size = card.icon:GetWidth() / 256
  local key = table.concat({tostring(surface),style,color[1],color[2],color[3],size,dim and 1 or 0},":")
  if card.artKey == key then return end
  hideArtHeraldry(card)
  card.artKey = false
  local layers = card.artHeraldry or {}
  card.artHeraldry = layers
  local function layer(i, depth)
    local tex = layers[i]
    if not tex then
      tex = card.visual:CreateTexture(nil, "ARTWORK", nil, depth)
      layers[i] = tex
      if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
      if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
    end
    return tex
  end
  local first = layer(1, 2)
  local warp = type(first.SetVertexOffset) == "function"
  local cols = surface.columns
  if not warp then
    -- A bounded, centered flat fallback; do not stretch into adjacent art.
    local a, b = cols[1], cols[#cols]
    local left, right = math.max(a[1],a[3]), math.min(b[1],b[3])
    local top, bottom = math.max(a[2],b[2]), math.min(a[4],b[4])
    cols = {{left,top,left,bottom},{right,top,right,bottom}}
  end
  local strips = #cols - 1
  local lum = color[1]*.3 + color[2]*.59 + color[3]*.11
  local edge = lum < .36 and .83 or .10
  local step = surface.relief
  -- Four close outline copies, a dark lower-right thread shadow, an
  -- upper-left thread highlight, and the actual emblem. The contour is subpixel-sized at the card's normal scale.
  local passes = {
    {step,-step,0,0,0,.69,2},
    {-step,0,edge,edge,edge,.64,3},
    {step,0,edge,edge,edge,.64,3},
    {0,step,edge,edge,edge,.64,3},
    {0,-step,edge,edge,edge,.64,3},
    {-step*.7,step*.7,.75+.25*color[1],.75+.25*color[2],.75+.25*color[3],.40,3},
    {0,0,color[1],color[2],color[3],1,4},
  }
  local x,y = (style%16)/16,math.floor(style/16)/16
  local inset, span = .5/1024,63/1024
  if style == -1 then x,y,inset,span = 0,0,0,1 end
  local i = 0
  for _, pass in ipairs(passes) do
    for j=1,strips do
      i=i+1
      local tex=layer(i,pass[7])
      local a,b=cols[j],cols[j+1]
      local minX,minY=math.min(a[1],a[3],b[1],b[3]),math.min(a[2],a[4],b[2],b[4])
      local maxX,maxY=math.max(a[1],a[3],b[1],b[3]),math.max(a[2],a[4],b[2],b[4])
      local w,h=(maxX-minX)*size,(maxY-minY)*size
      tex:ClearAllPoints()
      tex:SetPoint("TOPLEFT",card.icon,"TOPLEFT",minX*size+pass[1],-minY*size+pass[2])
      tex:SetSize(w,h)
      tex:SetTexture(style == -1 and FALLBACK_EMBLEM or EMBLEM_SHEET)
      tex:SetTexCoord(x+inset+span*(j-1)/strips,x+inset+span*j/strips,y+inset,y+inset+span)
      if warp then
        local ok=pcall(function()
          tex:SetVertexOffset(1,(a[1]-minX)*size,(minY-a[2])*size)
          tex:SetVertexOffset(2,(a[3]-minX)*size,(maxY-a[4])*size)
          tex:SetVertexOffset(3,(b[1]-maxX)*size,(minY-b[2])*size)
          tex:SetVertexOffset(4,(b[3]-maxX)*size,(maxY-b[4])*size)
        end)
        if not ok then hideArtHeraldry(card); return end
      end
      local shade=pass[7]==4 and (warp and surface.shade[j] or .9) or 1
      tex:SetVertexColor(pass[3]*shade,pass[4]*shade,pass[5]*shade,pass[6])
      tex:SetDesaturated(dim and true or false)
      tex:Show()
    end
  end
  card.artKey = key
end

-- Animate the visual only: the button hit rectangle and controller cursor
-- stay anchored, so entering the raised artwork cannot cause hover jitter.
function Grid:AnimateCards()
  if not self.artOverhang then return end
  local active = self.hovered or self.sel
  local pending = false
  for i, c in ipairs(self.cards) do
    c.motionTarget = c.item and i == active and 1 or 0
    c.visual:SetFrameLevel(c.artAnchor:GetFrameLevel() + (c.motionTarget == 1 and 3 or 1))
    if c.motion ~= c.motionTarget then pending = true end
  end
  if not pending then return end
  local skin=BT.Skins.Current()
  self.frame:SetScript("OnUpdate", function(_, elapsed)
    local moving = false
    for _, c in ipairs(self.cards) do
      local delta = c.motionTarget - c.motion
      if delta ~= 0 then
        local step = math.min(math.abs(delta), elapsed / skin.cardSeconds)
        c.motion = c.motion + (delta > 0 and step or -step)
        if step == math.abs(delta) then c.motion = c.motionTarget end
        local eased = c.motion * c.motion * (3 - 2 * c.motion)
        local scale = 1 + skin.cardScale * eased
        c.visual:SetScale(scale)
        c.visual:ClearAllPoints()
        c.visual:SetPoint("CENTER", c.artAnchor, "CENTER", 0, skin.cardLift * eased / scale)
        if c.motion ~= c.motionTarget then moving = true end
      end
    end
    if not moving then self.frame:SetScript("OnUpdate", nil) end
  end)
end

function UI.Grid(parent, opt)
  local self = setmetatable({ cols = opt.cols or 3, sel = 1, data = {}, cards = {} }, Grid)
  self.cardW, self.cardH, self.gap = opt.cardW or 230, opt.cardH or 150, opt.gap or 12
  self.maxCards = opt.max or 9
  self.gapY = opt.gapY or self.gap
  self.artOverhang = opt.artOverhang
  self.layeredArt = opt.layeredArt
  local rows = math.ceil(self.maxCards / self.cols)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(self.cols * self.cardW + (self.cols - 1) * self.gap, rows * self.cardH + (rows - 1) * self.gapY)
  self.frame = f
  for i = 1, self.maxCards do
    local c = CreateFrame("Button", nil, f, "BackdropTemplate")
    c:SetSize(self.cardW, self.cardH)
    local col, row = (i - 1) % self.cols, math.floor((i - 1) / self.cols)
    c:SetPoint("TOPLEFT", col * (self.cardW + self.gap), -row * (self.cardH + self.gapY))
    -- Illustrated hubs opt into floating, unframed art. Other grids retain
    -- the compact default layout and existing button/action semantics.
    local art = self.artOverhang
    local v = c
    c.artAnchor = false
    local iconSize = opt.iconSize or 64
    if art then
      -- The anchor is stationary. Only the illustration and its layers move;
      -- the card backdrop, hit rectangle, text and notification stay fixed.
      c.artAnchor = CreateFrame("Frame", nil, c)
      c.artAnchor:SetSize(iconSize, iconSize)
      c.artAnchor:SetPoint("TOP", 0, art)
      c.artAnchor:EnableMouse(false)
      v = CreateFrame("Frame", nil, c.artAnchor)
      v:SetSize(iconSize, iconSize)
      v:SetPoint("CENTER", c.artAnchor, "CENTER", 0, 0)
      v:EnableMouse(false)
      c.motion, c.motionTarget = 0, 0
    end
    c.visual = v
    c:SetBackdrop(edge(3, 12))
    c.icon = v:CreateTexture(nil, "ARTWORK")
    c.artHeraldry, c.artKey = false, false
    c.icon:SetSize(iconSize, iconSize)
    c.icon:SetPoint("TOP", 0, art and 0 or -10)
    if self.layeredArt then
      c.iconFill = v:CreateTexture(nil, "ARTWORK", nil, 1)
      c.iconFill:SetAllPoints(c.icon)
      c.iconFill:Hide()
    end
    c.title = c:CreateFontString(nil, "OVERLAY", art and BT.Font("GameFontNormal") or BT.Font("GameFontNormalLarge"))
    c.title:SetPoint("TOP", c.artAnchor or c.icon, "BOTTOM", 0, art and -4 or -8)
    c.title:SetWidth(self.cardW - 16)
    c.title:SetWordWrap(art ~= nil)
    c.desc = c:CreateFontString(nil, "OVERLAY", BT.Font("GameFontNormalSmall"))
    c.desc:SetPoint("TOP", c.title, "BOTTOM", 0, -2)
    c.desc:SetWidth(self.cardW - 16)
    c.desc:SetWordWrap(art ~= nil)
    c.sub = c:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlightSmall"))
    c.sub:SetPoint("TOP", c.desc, "BOTTOM", 0, art and -4 or -6)
    c.sub:SetWidth(self.cardW - 20)
    c.sub:SetJustifyV("TOP")
    if art then
      -- Two fixed lines per localized title and description prevent changing
      -- text from pushing the live counts into the next row.
      c.title:SetHeight(30)
      c.desc:SetHeight(28)
      c.title:SetJustifyV("MIDDLE")
      c.desc:SetJustifyV("MIDDLE")
      if c.title.SetMaxLines then c.title:SetMaxLines(2); c.desc:SetMaxLines(2) end
      c.sub:SetHeight(self.cardH - (iconSize - art + 4 + 30 + 2 + 28 + 4) - 6)
      c.sub:SetWordWrap(true)
      -- Mouse can also activate the protruding illustration; the row gap
      -- reserves that exact area, so neighboring cards cannot overlap.
      if c.SetHitRectInsets then c:SetHitRectInsets(0, 0, -art, 0) end
    else
      c.sub:SetHeight(self.cardH - 122)
    end
    UI.AddAlert(c, c.artAnchor or c.icon, 18, art ~= nil)
    if art and opt.alertSwirl then
      -- Draw behind the illustration, not over its icon or text.
      local anchor=c.artAnchor
      local glows={}
      for i=1,2 do
        local t=anchor:CreateTexture(nil,"BACKGROUND")
        t:SetTexture("Interface\\AddOns\\Blacktide\\Media\\swirl")
        t:SetBlendMode("ADD")
        t:SetSize(iconSize*1.36,iconSize*1.36)
        t:SetPoint("CENTER")
        t:SetVertexColor(unpack(i==1 and C.accent or C.bloodText))
        local ag=t:CreateAnimationGroup()
        ag:SetLooping("REPEAT")
        local spin=ag:CreateAnimation("Rotation")
        spin:SetDegrees(i==1 and 360 or -360);spin:SetDuration(i==1 and 3 or 5)
        glows[i]={tex=t,animation=ag}
        t:Hide()
      end
      c.alertSwirl=glows
      local badge=c.SetAlert
      function c:SetAlert(n,red)
        badge(self,n,red)
        local on=(tonumber(n) or 0)>0
        for _,g in ipairs(glows) do
          if on and not g.tex:IsShown() then g.tex:Show();g.animation:Play()
          elseif not on and g.tex:IsShown() then g.animation:Stop();g.tex:Hide() end
        end
      end
    end
    -- HIGHLIGHT is always above ARTWORK; use BORDER for illustrated cards.
    c.hl = c:CreateTexture(nil, art and "BORDER" or "HIGHLIGHT")
    c.hl:SetPoint("TOPLEFT", 3, -3)
    c.hl:SetPoint("BOTTOMRIGHT", -3, 3)
    c.hl:SetColorTexture(unpack(C.hover))
    if art then c.hl:Hide() end
    c:SetScript("OnClick", function()
      if not c.item then return end
      self.sel = c.index
      self:Refresh()
      if self.onActivate then self.onActivate(c.item) end
    end)
    c:SetScript("OnEnter", function()
      if art then self.hovered = c.index; c.hl:Show(); self:AnimateCards() end
      if self.onEnter and c.item then self.onEnter(c, c.item)
      elseif art and c.item and GameTooltip then
        GameTooltip:SetOwner(c, "ANCHOR_RIGHT")
        GameTooltip:SetText(c.item.title or "", 1, 0.82, 0.35)
        if c.item.desc and c.item.desc ~= "" then GameTooltip:AddLine(c.item.desc, 0.85, 0.78, 0.62, true) end
        if c.item.sub and c.item.sub ~= "" then GameTooltip:AddLine(c.item.sub, 1, 1, 1, true) end
        GameTooltip:Show()
      end
    end)
    c:SetScript("OnLeave", function()
      if art then
        if self.hovered == c.index then self.hovered = nil end
        c.hl:Hide(); self:AnimateCards()
      end
      if self.onLeave then self.onLeave(c)
      elseif art and GameTooltip and GameTooltip:IsOwned(c) then GameTooltip:Hide() end
    end)
    if art then c:HookScript("OnHide", function()
      if GameTooltip and GameTooltip:IsOwned(c) then GameTooltip:Hide() end
      if self.hovered == c.index then self.hovered = nil end
      c.hl:Hide()
      self:AnimateCards()
    end) end
    self.cards[i] = c
  end
  return self
end

function Grid:SetData(items)
  self.data = items or {}
  self.sel = math.max(1, math.min(#self.data, self.sel))
  self:Refresh()
end

function Grid:Refresh()
  local style, color
  if self.layeredArt then style, color = artTabard() end
  for i, c in ipairs(self.cards) do
    local it = self.data[i]
    c.item, c.index = it, i
    if not it then
      c:Hide()
    else
      c:Show()
      local selected = i == self.sel
      c:SetBackdropColor(unpack(selected and C.sel or C.panel))
      c:SetBackdropBorderColor(unpack(selected and (self.artOverhang and C.accent or C.border) or C.borderDim))
      local surface = it.heraldry and HERALDRY_SURFACES[it.heraldry]
      c.icon:SetTexture(surface and it.icon .. "Heraldry" or it.icon)
      c.icon:SetDesaturated(it.dim and true or false)
      if self.layeredArt then
        c.iconFill:SetShown(it.iconFill ~= nil)
        if it.iconFill then
          c.iconFill:SetTexture(surface and it.icon .. "HeraldryFill" or it.iconFill)
          c.iconFill:SetVertexColor(UI.ArtAccent())
          c.iconFill:SetDesaturated(it.dim and true or false)
        end
      end
      if surface or c.artHeraldry then renderArtHeraldry(c, surface, style, color, it.dim) end
      c.title:SetText(it.title or "")
      local tc = it.dim and C.dim or C.accent
      c.title:SetTextColor(tc[1], tc[2], tc[3])
      c.desc:SetText(it.desc or "")
      if BT.Skins.Current().chrome=="classic" then c.desc:SetTextColor(.85,.78,.62)
      else c.desc:SetTextColor(C.text[1], C.text[2], C.text[3]) end
      c.sub:SetText(it.sub or "")
      c.sub:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
      c:SetAlert(it.alert)
      -- a card for a section still in beta wears the badge
      local badge = rawget(c, "betaBadge")
      if it.beta and not badge then badge = UI.BetaBadge(c, "TOPRIGHT", -4, -4, 12); c.betaBadge = badge end
      if badge then badge:SetShown(it.beta and true or false) end
      if selected and self.frame:IsVisible() then UI.PadPoint(c) end
    end
  end
  self:AnimateCards()
end

function Grid:Move(dx, dy)
  local n = #self.data
  if n == 0 then return end
  local i = self.sel + dx + dy * self.cols
  if dx ~= 0 and math.floor((i - 1) / self.cols) ~= math.floor((self.sel - 1) / self.cols) then return end   -- (row ends)
  if i < 1 or i > n then
    if dy > 0 and i > n and math.floor((n - 1) / self.cols) > math.floor((self.sel - 1) / self.cols) then i = n else return end
  end
  self.sel = i
  self:Refresh()
end

function Grid:HandleAction(action)
  if action == "LEFT" then self:Move(-1, 0)
  elseif action == "RIGHT" then self:Move(1, 0)
  elseif action == "UP" then self:Move(0, -1)
  elseif action == "DOWN" then self:Move(0, 1)
  elseif action == "ACCEPT" then
    local it = self.data[self.sel]
    if it and self.onActivate then self.onActivate(it) end
  else return false end
  return true
end

-- opts.passive: a menu the player did not open (a request from someone else)
-- never takes the controller (GamePad.lua ctx.passive).
function UI.Menu(titleText, items, opts)
  if not menu then buildMenu() end
  if menu:IsShown() then menu:Hide() end
  menu.ctx.passive = (type(opts) == "table" and opts.passive) and true or nil
  menu.title:SetText(titleText or "")
  local top = math.max(36, 12 + math.ceil(menu.title:GetStringHeight() or 0) + 10)
  menu.list.frame:ClearAllPoints()
  menu.list.frame:SetPoint("TOPLEFT", 12, -top)
  local n = math.min(#items, 10)
  menu:SetHeight(top + n * 28 + 28)
  menu.list:SetData(items)
  menu:Show()
  menu:Raise()
end

-- A line of text to type, in the addon's own window. Never a StaticPopup: on
-- Forever a popup the addon defines taints the gamepad bindings when it
-- closes (ADDON_ACTION_FORBIDDEN SetPreferredGamepadInteractTarget).
-- opts: { maxLetters, text }. onAccept(text) runs on OK or Enter.
local prompt
function UI.Prompt(message, onAccept, opts)
  opts = opts or {}
  if not prompt then
    prompt = UI.Window("BlacktidePromptFrame", 440, 170, nil)
    prompt:SetFrameStrata("DIALOG")
    local c = prompt.content
    prompt.message = UI.Text(c, BT.Font("GameFontHighlight"))
    prompt.message:SetPoint("TOPLEFT", 0, -2); prompt.message:SetWidth(400)
    prompt.message:SetJustifyH("LEFT"); prompt.message:SetWordWrap(true)
    prompt.box = UI.EditBox(c, 400, 30)
    prompt.box:SetPoint("TOPLEFT", 0, -50)
    local function accept()
      local text, fn = prompt.box:GetText(), prompt.onAccept
      prompt.box:ClearFocus(); prompt:Hide()
      if fn then fn(text) end
    end
    prompt.box:SetScript("OnEnterPressed", accept)
    prompt.box:SetScript("OnEscapePressed", function(s) s:ClearFocus(); prompt:Hide() end)
    prompt.ok = UI.Button(c, 120, 26, nil, accept)
    prompt.ok:SetLabel(ACCEPT or "OK"); prompt.ok:SetPoint("BOTTOMRIGHT", 0, 0); prompt.ok:SetPadKey("PAD1")
    prompt.cancel = UI.Button(c, 120, 26, nil, function() prompt.box:ClearFocus(); prompt:Hide() end)
    prompt.cancel:SetLabel(CANCEL or "Cancel"); prompt.cancel:SetPoint("RIGHT", prompt.ok, "LEFT", -8, 0)
    prompt.cancel:SetPadKey("PAD2")
    prompt.ctx.onAction = function(action)
      if action == "ACCEPT" then accept()
      elseif action == "BACK" then prompt.box:ClearFocus(); prompt:Hide()
      elseif action == "UP" or action == "DOWN" then prompt.box:SetFocus() end
    end
    prompt.hintFn = function() return "" end
  end
  prompt.onAccept = onAccept
  prompt.message:SetText(message or "")
  prompt.box:SetMaxLetters(opts.maxLetters or 200)
  prompt.box:SetText(opts.text or "")
  prompt:Show(); prompt:Raise()
  prompt.box:SetFocus()
  return prompt
end

function UI.CloseMenu()
  if menu and menu:IsShown() then menu:Hide() end
end

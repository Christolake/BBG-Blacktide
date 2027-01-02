local ADDON, BT = ...

-- ============================================================================
--  Alerts: wide cinematic banner (crest + big title + centered text) and the
--  detectors that trigger it.
--
--  Alert fields: { title = "BIG TITLE", text = "body (may contain \n)",
--                  icon = texture or nil (guild crest), sound = kind,
--                  chat = optional shorter text for the chat echo }
-- ============================================================================
local A = {}
BT.Alerts = A

local POS = { { "TOP", 0, -120 }, { "CENTER", 0, 180 }, { "BOTTOM", 0, 240 } }
local GOLD_NAME = "|cffb89a62"         -- highlighted player name
local W, H = 780, 150                  -- banner size (height grows with the text)
local curW = W                         -- current width (Rigging: banner width / height, A.ApplySize)
local RAYS = "Interface\\Cooldown\\star4"
local BURST = "Interface\\Cooldown\\starburst"

local queue, current, f = {}, nil, nil

-- ---------------------------------------------------------------------------
--  Themes: color, sparks, size and sounds of every kind of alert.
--  GUILD uses the windows' accent (blood red, or the colour the officers
--  chose), with a bone title as on the website, so the guild's own banners
--  (welcome, officer announcements) always match the guild.
--  Sounds: a list; the first one the game agrees to play is used.
-- ---------------------------------------------------------------------------
local function snd(name, fallback)
  return (SOUNDKIT and SOUNDKIT[name]) or fallback
end

local THEMES = {
  UPDATE = { color = {216/255,66/255,63/255}, sparks = 6, big = true },
  GUILD      = { color = nil,                  sparks = 10, bone = true },
  LEVEL      = { color = { 1.00, 0.82, 0.20 }, sparks = 12 },
  MAX        = { color = { 1.00, 0.62, 0.10 }, sparks = 22, big = true },
  EPIC       = { color = { 0.78, 0.38, 1.00 }, sparks = 16 },
  LEGENDARY  = { color = { 1.00, 0.50, 0.00 }, sparks = 22, big = true },
  MOUNT      = { color = { 0.95, 0.70, 0.35 }, sparks = 14 },
  RAVAGER    = { color = { 57/255, 123/255, 229/255 }, sparks = 22, big = true },
  MILESTONE  = { color = { 0.35, 0.95, 0.60 }, sparks = 16, big = true },
  JOIN       = { color = { 0.35, 0.95, 0.60 }, sparks = 14 },
  PROFESSION = { color = { 0.30, 0.80, 1.00 }, sparks = 16 },
  EXALTED    = { color = { 0.20, 1.00, 0.65 }, sparks = 18, big = true },
  BOUNTY     = { color = { 0.95, 0.20, 0.12 }, sparks = 10 },
  CLAIMED    = { color = { 0.80, 0.06, 0.04 }, sparks = 22, big = true },
}
local THEME_OF_SOUND = {
  level = "LEVEL", level_max = "MAX", epic = "EPIC", legendary = "LEGENDARY", mount = "MOUNT",
  milestone = "MILESTONE", joined = "JOIN", profession = "PROFESSION", exalted = "EXALTED",
  bounty_new = "BOUNTY", bounty_claimed = "CLAIMED",
}
local SOUNDS = {
  hold_complete = { snd("IG_QUEST_LIST_COMPLETE", 878) },
  level = { 888 },                          -- the game's own level-up "ding"
  level_max = { 888 },                      -- the ding too, then the fanfare (FOLLOW)
  level_fanfare = { 12891, 8455 },
  epic = { snd("UI_EPICLOOT_TOAST", 31578), 8454, 878 },
  legendary = { snd("UI_LEGENDARY_LOOT_TOAST", 63971), 8455, 878 },
  mount = { snd("IG_QUEST_LIST_COMPLETE", 878) },
  ravager = { snd("PVP_THROUGH_QUEUE", 8459), 8455 },
  milestone = { 8455, snd("READY_CHECK", 8960) },
  joined = { snd("IG_PLAYER_INVITE", 880), 878 },
  profession = { 8571, 878 },
  exalted = { 8455, 878 },
  officer = { snd("RAID_WARNING", 8959) },
  welcome = { snd("IG_PLAYER_INVITE", 880) },
  bounty_new = { snd("RAID_WARNING", 8959) },
  bounty_claimed = { snd("PVP_THROUGH_QUEUE", 8459), 8455 },
  help = { snd("RAID_WARNING", 8959) },
  boss = { 8455, snd("READY_CHECK", 8960) },
}

local FOLLOW = { level_max = "level_fanfare" }   -- a second sound a moment later
-- the game's sound channel the alerts play on (Settings): its own volume slider
-- in the game's sound options; Master by default
local CHANNELS = { Master = true, SFX = true, Music = true, Ambience = true, Dialog = true }
BT.SOUND_CHANNELS = { "Master", "SFX", "Music", "Ambience", "Dialog" }
function BT.AlertChannel()
  local c = BT.db and BT.db.alertChannel
  return CHANNELS[c] and c or "Master"
end
function BT.PlaySound(kind)
  for _, id in ipairs(SOUNDS[kind or "welcome"] or SOUNDS.welcome) do
    local ok, willPlay = pcall(PlaySound, id, BT.AlertChannel())
    if ok and willPlay ~= false then break end
  end
  if FOLLOW[kind] and BT.After then BT.After(0.8, function() BT.PlaySound(FOLLOW[kind]) end) end
end

local function themeColor(theme)
  local c = theme.color or BT.UI.colors.edge
  return c[1], c[2], c[3]
end

-- ---------------------------------------------------------------------------
--  Drawing helpers
-- ---------------------------------------------------------------------------
local function gradient(tex, orientation, r, g, b, a1, a2)
  local ok = pcall(function()
    tex:SetColorTexture(1, 1, 1, 1)
    tex:SetGradient(orientation, CreateColor(r, g, b, a1), CreateColor(r, g, b, a2))
  end)
  if not ok then tex:SetColorTexture(r, g, b, (a1 + a2) / 2) end
end

local function setFont(fs, path, size, flags)
  local ok = fs:SetFont(path, size, flags or "")
  if not ok then fs:SetFont(STANDARD_TEXT_FONT, size, flags or "") end
end

local function additive(parent, layer, file)
  local t = parent:CreateTexture(nil, layer)
  t:SetTexture(file)
  t:SetBlendMode("ADD")
  t:SetAlpha(0)
  return t
end

local function rotate(tex, a) if tex.SetRotation then pcall(tex.SetRotation, tex, a) end end
local function ease(p) p = math.min(1, math.max(0, p)); return 1 - (1 - p) * (1 - p) end

-- ---------------------------------------------------------------------------
--  Banner frame
--    dark band fading to both sides; top / bottom lines that open from the
--    middle; crest with two turning light rays, a ring that expands and a
--    burst of sparks; title + divider + text that zoom in; embers rising;
--    a glint that runs along the edges every few seconds.
-- ---------------------------------------------------------------------------
local MAX_EMBERS, MAX_BURST = 22, 26

local function build()
  f = CreateFrame("Frame", "BlacktideAlertFrame", UIParent)
  f:SetSize(W, H)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:EnableMouse(false)
  f:Hide()

  local bgL = f:CreateTexture(nil, "BACKGROUND")
  bgL:SetPoint("TOPLEFT")
  bgL:SetPoint("BOTTOMRIGHT", f, "BOTTOM")
  gradient(bgL, "HORIZONTAL", 0, 0, 0, 0, 0.85)
  local bgR = f:CreateTexture(nil, "BACKGROUND")
  bgR:SetPoint("TOPLEFT", f, "TOP")
  bgR:SetPoint("BOTTOMRIGHT")
  gradient(bgR, "HORIZONTAL", 0, 0, 0, 0.85, 0)

  f.updateBg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
  f.updateBg:SetAllPoints()
  f.updateBg:SetColorTexture(0.025,0.018,0.022,0.97)
  f.updateBg:Hide()
  -- lines grow from the middle outwards
  f.lines = {}
  for _, edge in ipairs({ "TOP", "BOTTOM" }) do
    local l = f:CreateTexture(nil, "ARTWORK")
    l:SetHeight(2)
    l:SetPoint("RIGHT", f, edge, 0, 0)
    local r = f:CreateTexture(nil, "ARTWORK")
    r:SetHeight(2)
    r:SetPoint("LEFT", f, edge, 0, 0)
    f.lines[#f.lines + 1] = { l = l, r = r }
  end

  -- white flash when it appears
  f.flash = f:CreateTexture(nil, "OVERLAY", nil, 7)
  f.flash:SetAllPoints()
  f.flash:SetColorTexture(1, 1, 1, 1)
  f.flash:SetBlendMode("ADD")
  f.flash:SetAlpha(0)

  -- crest with light rays, ring and its own glow
  local crest = CreateFrame("Frame", nil, f)
  crest:SetSize(120, 120)
  crest:SetPoint("CENTER", f, "LEFT", 66, 0)
  crest:SetFrameLevel(f:GetFrameLevel() + 6)
  f.crest = crest
  f.ravager = false
  f.rays = additive(crest, "BACKGROUND", RAYS)
  f.rays:SetSize(240, 240)
  f.rays:SetPoint("CENTER")
  f.rays2 = additive(crest, "BACKGROUND", BURST)
  f.rays2:SetSize(175, 175)
  f.rays2:SetPoint("CENTER")
  f.ring = additive(crest, "BACKGROUND", BURST)
  f.ring:SetPoint("CENTER")
  f.icon = crest:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(116, 116)
  f.icon:SetPoint("CENTER")
  f.iconGlow = crest:CreateTexture(nil, "OVERLAY")
  f.iconGlow:SetBlendMode("ADD")
  f.iconGlow:SetAllPoints(f.icon)
  f.iconGlow:SetAlpha(0)

  -- War Council verified-officer seal on the crest's corner (a.verified): pressed in
  -- like a stamp a moment after the banner shows (A.OnUpdate)
  local spot = CreateFrame("Frame", nil, crest)       -- (a fixed spot: scaling the seal moves no offset)
  spot:SetSize(1, 1)
  spot:SetPoint("CENTER", crest, "BOTTOMRIGHT", -20, 19)
  local seal = CreateFrame("Frame", nil, crest)
  seal:SetSize(84, 84)
  seal:SetPoint("CENTER", spot, "CENTER", 0, 0)
  seal:SetFrameLevel(crest:GetFrameLevel() + 3)
  seal.tex = seal:CreateTexture(nil, "OVERLAY", nil, 0)
  seal.tex:SetAllPoints()
  seal.tex:SetTexture("Interface\\AddOns\\Blacktide\\Media\\VerifiedSeal")
  -- Fixed gold art; only the neutral metal substrate is tinted.
  seal.fill = seal:CreateTexture(nil, "OVERLAY", nil, 1)
  seal.fill:SetAllPoints(seal.tex)
  seal.fill:SetTexture("Interface\\AddOns\\Blacktide\\Media\\VerifiedSealFill")
  seal.shadow = seal:CreateTexture(nil, "ARTWORK")
  seal.shadow:SetSize(88, 88)
  seal.shadow:SetPoint("CENTER", 2, -3)
  seal.shadow:SetTexture("Interface\\AddOns\\Blacktide\\Media\\VerifiedSeal")
  seal.shadow:SetVertexColor(0, 0, 0, 0.6)
  seal:Hide()
  f.seal = seal

  -- texts in their own frame so they can zoom in
  local tf = CreateFrame("Frame", nil, f)
  tf:SetSize(W - 150, H)
  tf:SetPoint("CENTER", f, "CENTER", 66, 0)
  tf:SetFrameLevel(f:GetFrameLevel() + 4)
  f.textFrame = tf
  f.title = tf:CreateFontString(nil, "OVERLAY")
  setFont(f.title, BT.FontFile("title", "Fonts\\MORPHEUS.TTF"), BT.GameFonts() and 32 or 30, "OUTLINE")
  f.title:SetPoint("TOP", tf, "TOP", 0, -20)
  f.title:SetWidth(W - 170)
  f.title:SetJustifyH("CENTER")
  f.title:SetWordWrap(false)
  f.title:SetShadowColor(0, 0, 0, 1)
  f.title:SetShadowOffset(2, -2)
  f.divL = tf:CreateTexture(nil, "ARTWORK")
  f.divL:SetHeight(1)
  f.divL:SetPoint("TOPRIGHT", f.title, "BOTTOM", 0, -6)
  f.divL:SetWidth(220)
  f.divR = tf:CreateTexture(nil, "ARTWORK")
  f.divR:SetHeight(1)
  f.divR:SetPoint("TOPLEFT", f.title, "BOTTOM", 0, -6)
  f.divR:SetWidth(220)
  local function bodyText(parent)
    local fs=parent:CreateFontString(nil, "OVERLAY")
    setFont(fs, BT.FontFile("medium", STANDARD_TEXT_FONT), BT.GameFonts() and 15 or 18, "")
    fs:SetWidth(W - 190)
    fs:SetJustifyH("CENTER")
    fs:SetJustifyV("TOP")
    fs:SetTextColor(unpack(BT.UI.colors.text))
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(1, -1)
    return fs
  end
  f.text=bodyText(tf)
  f.text:SetPoint("TOP", f.title, "BOTTOM", 0, -14)
  f.bulletinLayer=CreateFrame("Frame",nil,tf)
  f.bulletinLayer:SetAllPoints(tf)
  f.bulletinLayer:SetAlpha(0)
  f.bulletin=bodyText(f.bulletinLayer)
  f.bulletin:Hide()

  -- embers rising through the band, and the burst from the crest
  f.embers, f.burst = {}, {}
  for i = 1, MAX_EMBERS do f.embers[i] = { tex = additive(f, "OVERLAY", RAYS) } end
  for i = 1, MAX_BURST do f.burst[i] = { tex = additive(f, "OVERLAY", RAYS) } end

  -- glints running along the edges (top left->right, bottom right->left)
  f.glints = {}
  for i, edge in ipairs({ "TOP", "BOTTOM" }) do
    local trail = additive(f, "OVERLAY", RAYS)
    trail:SetSize(170, 14)
    local dot = additive(f, "OVERLAY", RAYS)
    dot:SetSize(44, 44)
    f.glints[i] = { trail = trail, dot = dot, edge = edge, dir = (i == 1) and 1 or -1 }
  end

  f:SetScript("OnDragStart", function(s) if A.unlocked then s:StartMoving() end end)
  f:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local p, _, rp, x, y = s:GetPoint()
    BT.db.alertPoint = { p, rp, x, y }
  end)
  f:SetScript("OnUpdate", function(s, el) A.OnUpdate(s, el) end)
end

local function bornEmber(e, delay)
  e.life = -(delay or 0)
  e.dur = 0.9 + math.random() * 1.3
  e.x = (math.random() - 0.5) * (curW - 60)
  e.y = -f:GetHeight() / 2 + math.random() * 20
  e.vel = 25 + math.random() * 45
  local s = 8 + math.random() * 16
  e.tex:SetSize(s, s)
end

-- colors + particles for one alert
local function applyTheme(theme)
  local r, g, b = themeColor(theme)
  for _, l in ipairs(f.lines) do
    gradient(l.l, "HORIZONTAL", r, g, b, 0, 1)
    gradient(l.r, "HORIZONTAL", r, g, b, 1, 0)
  end
  gradient(f.divL, "HORIZONTAL", r, g, b, 0, 0.8)
  gradient(f.divR, "HORIZONTAL", r, g, b, 0.8, 0)
  f.rays:SetVertexColor(r, g, b)
  f.rays2:SetVertexColor(r, g, b)
  f.ring:SetVertexColor(r, g, b)
  -- title: bone for the guild's own banners (as on the website); otherwise
  -- the theme color, lifted towards white so it always reads
  if theme.bone and BT.Skins.Current().boneBanner then
    local c = BT.UI.colors.accent
    f.title:SetTextColor(c[1], c[2], c[3])
  else
    f.title:SetTextColor(r + (1 - r) * 0.45, g + (1 - g) * 0.45, b + (1 - b) * 0.45)
  end
  for i, e in ipairs(f.embers) do
    e.tex:SetVertexColor(r, g, b)
    e.tex:SetAlpha(0)
    if i <= (theme.sparks or 8) then bornEmber(e, math.random() * 1.2) else e.life = nil end
  end
  local n = theme.big and MAX_BURST or 14
  for i, p in ipairs(f.burst) do
    p.tex:SetAlpha(0)
    p.on = i <= n
    if p.on then
      local dir = math.random() * 6.28
      local force = 120 + math.random() * 260
      p.vx = math.cos(dir) * force + 110
      p.vy = math.sin(dir) * force + 60
      p.dur = 0.7 + math.random() * 0.8
      p.delay = 0.1 + math.random() * 0.12
      local s = 10 + math.random() * 18
      p.tex:SetSize(s, s)
      if i % 3 == 0 then p.tex:SetVertexColor(1, 1, 1) else p.tex:SetVertexColor(r, g, b) end
    end
  end
  for _, gl in ipairs(f.glints) do
    gl.trail:SetVertexColor(r, g, b)
    gl.dot:SetVertexColor(1, 1, 1)
  end
end

local T_IN, T_OUT = 0.45, 0.7
local SWEEP, SWEEP_EVERY = 1.1, 3.4

local function animate(t, el, dur, big)
  local h = f:GetHeight()
  -- fade in / out
  local a = 1
  if t < T_IN then a = ease(t / T_IN) elseif t > dur - T_OUT then a = math.max(0, (dur - t) / T_OUT) end
  f:SetAlpha(a)
  -- lines open from the middle
  local half = math.max(1, (curW / 2) * ease(t / 0.55))
  for _, l in ipairs(f.lines) do l.l:SetWidth(half); l.r:SetWidth(half) end
  -- texts zoom in
  local z = ease(t / 0.35)
  f.textFrame:SetScale(1.45 - 0.45 * z)
  f.textFrame:SetAlpha(z)
  -- flash + crest glow at the start
  local fl = math.max(0, 1 - t / 0.35)
  f.flash:SetAlpha(fl * (big and 0.32 or 0.2))
  f.iconGlow:SetAlpha(fl * 0.9)
  -- rays turn slowly, in opposite directions
  f.angle = (f.angle or 0) + el * 0.55
  rotate(f.rays, f.angle)
  rotate(f.rays2, -f.angle * 0.7)
  local pulse = 0.55 + 0.2 * math.sin(t * 2.4)
  f.rays:SetAlpha(pulse * a)
  f.rays2:SetAlpha(pulse * 0.8 * a)
  -- ring expanding from the crest
  local dRing = big and 0.9 or 0.65
  if t < dRing then
    local p = t / dRing
    local s = 90 + (big and 520 or 380) * ease(p)
    f.ring:SetSize(s, s)
    f.ring:SetAlpha((1 - p) * 0.85)
  else
    f.ring:SetAlpha(0)
  end
  -- burst of sparks with gravity
  for _, p in ipairs(f.burst) do
    if p.on then
      local v = t - p.delay
      if v >= p.dur then
        p.on = false
        p.tex:SetAlpha(0)
      elseif v >= 0 then
        p.tex:ClearAllPoints()
        p.tex:SetPoint("CENTER", f, "CENTER", -curW / 2 + 66 + p.vx * v, p.vy * v - 210 * v * v)
        p.tex:SetAlpha(1 - v / p.dur)
      end
    end
  end
  -- embers rising
  for _, e in ipairs(f.embers) do
    if e.life then
      e.life = e.life + el
      if e.life >= e.dur then
        if t < dur - T_OUT then bornEmber(e, 0) else e.life = nil; e.tex:SetAlpha(0) end
      elseif e.life >= 0 then
        local p = e.life / e.dur
        e.tex:ClearAllPoints()
        e.tex:SetPoint("CENTER", f, "CENTER", e.x, -h / 2 + 10 + e.vel * e.life)
        e.tex:SetAlpha(math.sin(p * math.pi) * 0.9 * a)
      end
    end
  end
  -- glint along the edges
  local phase = (t - 0.7) % SWEEP_EVERY
  if t >= 0.7 and phase < SWEEP then
    local p = phase / SWEEP
    local strength = math.sin(p * math.pi)
    for _, gl in ipairs(f.glints) do
      local x = (p - 0.5) * (W - 120) * gl.dir
      gl.trail:ClearAllPoints()
      gl.trail:SetPoint("CENTER", f, gl.edge, x, 0)
      gl.trail:SetAlpha(strength * 0.9 * a)
      gl.dot:ClearAllPoints()
      gl.dot:SetPoint("CENTER", f, gl.edge, x, 0)
      gl.dot:SetAlpha(strength * a)
      local s = (big and 52 or 42) * (0.7 + 0.3 * strength)
      gl.dot:SetSize(s, s)
    end
  else
    for _, gl in ipairs(f.glints) do gl.trail:SetAlpha(0); gl.dot:SetAlpha(0) end
  end
end

function A.OnUpdate(self, el)
  if A.unlocked then
    self:SetAlpha(1)
    return
  end
  if not current then return end
  current.t = current.t + el
  if current.t >= current.dur then
    self:Hide()
    current = nil
    A.Next()
    return
  end
  animate(current.t, el, current.dur, current.big)
  if current.write then current.write(current.t) end
  -- the verified seal: dropped in big and pressed down (0.45 s in, 0.22 s long)
  if f.seal:IsShown() then
    local p = ease((current.t - 0.45) / 0.22)
    f.seal:SetScale(1 + 1.4 * (1 - p))
    f.seal:SetAlpha(p * math.min(1, self:GetAlpha() * 1.5))
  end
end

-- Where banners show (Rigging moves it): point, relative point, x, y on UIParent.
-- Other centre-screen effects (KillStreak.lua) use the same spot, and wait
-- while a banner is up (A.Busy).
function A.BannerPoint()
  local cp = BT.db and BT.db.alertPoint
  if cp then return cp[1], cp[2], cp[3], cp[4] end
  local p = POS[BT.db and BT.db.alertPos or 1] or POS[1]
  return p[1], p[1], p[2], p[3]
end
function A.Busy() return current ~= nil end

local function place(boss)
  f:ClearAllPoints()
  local cp = BT.db.alertPoint
  local bp = boss and POS[BT.db.bossPosition]
  if bp then
    f:SetPoint(bp[1],UIParent,bp[1],bp[2],bp[3])
  elseif cp then
    f:SetPoint(cp[1], UIParent, cp[2], cp[3], cp[4])
  else
    local p = POS[BT.db.alertPos] or POS[1]
    f:SetPoint(p[1], UIParent, p[1], p[2], p[3])
  end
  A.ApplySize(boss)
end

local function themeFor(a)
  local theme = THEMES[a.theme or THEME_OF_SOUND[a.sound or ""] or "GUILD"] or THEMES.GUILD
  if not a.color and theme == THEMES.GUILD and BT.Network and BT.Network.OwnColor then
    a.color = A.GuildColor(BT.GuildName())        -- my guild's banners: the color my officers chose
  end
  if a.color then   -- a guild's banner: that guild's color
    local t = {}
    for k, v in pairs(theme) do t[k] = v end
    t.color = a.color
    theme = t
  end
  return theme
end

-- Color of a guild for its banners: the color its officers chose for it
-- (Quarterdeck; mine, or another guild's from its hello / Config.lua), else
-- its tabard border (or background), else the color my officers gave it.
-- nil = the default theme.
function A.GuildColor(gname)
  if not gname then return nil end
  if BT.Skins.Current().colorMode=="fixed" and gname == BT.GuildName() then return nil end
  local N = BT.Network
  -- my own guild with no colour chosen: nil, so the banner takes the accent
  if BT.Skins.Current().colorMode=="accent" and gname == BT.GuildName() and not (N and N.OwnColorChoice and N.OwnColorChoice()) then return nil end
  local h = N and N.GuildColorOf and N.GuildColorOf(gname)
  if not h and gname ~= BT.GuildName() then
    local t = BT.db.guildTabards and BT.db.guildTabards[gname]
    h = t and (t.bd or t.bg)
    if not h and N and N.IsAlly(gname) then h = N.AllyColor(gname) end
  end
  if type(h) ~= "string" or not h:match("^%x%x%x%x%x%x$") then return nil end
  local r, g, b = tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255
  local l = 0.3 * r + 0.59 * g + 0.11 * b
  if l < 0.35 then   -- keep very dark tabards visible
    if l < 0.02 then return { 0.6, 0.6, 0.6 } end
    local k = 0.35 / l
    r, g, b = math.min(1, r * k), math.min(1, g * k), math.min(1, b * k)
  end
  return { r, g, b }
end

-- Display only. The wire, bridge and deduplication key retain the original text.
-- White symbol and Blurple from https://discord.com/branding
local discordPath="|TInterface\\AddOns\\"..ADDON.."\\Media\\Discord:"
local chatDiscordIcon=discordPath.."0:0:0:0|t "
local function bannerDiscordIcon()
  -- Keep the square texture inside the body line and lift it to cap height.
  return discordPath..(BT.GameFonts() and "12:12:0:2" or "14:14:0:3").."|t "
end
local discordBlue,channelBlue="5865f2","a5afff"
local endCode={H="|h",T="|t",A="|a",K="|k"}
function A.DiscordText(text,banner)
  if not text or (BT.db and BT.db.discordLabels==false) then return text end
  local lower=text:lower()
  if not lower:find("discord",1,true) and not text:find("#",1,true) then return text end
  local discordIcon=banner and bannerDiscordIcon() or chatDiscordIcon
  local parts,firstChannel,branded={},nil,false
  local pos,start,color=1,1,""
  while true do
    local i=lower:find("[|#d]",pos)
    if not i then break end
    local ch=lower:sub(i,i)
    pos=i+1
    if ch=="|" then
      local code=text:sub(pos,pos)
      local ending=endCode[code]
      if ending then
        local j=text:find(ending,pos+1,true)
        if j and code=="H" then j=text:find(ending,j+2,true) end
        if not j then break end
        pos=j+2
      elseif code=="c" then
        color=text:sub(i,i+9):match("^|c%x%x%x%x%x%x%x%x") or ""
        if color~="" then pos=i+#color end
      elseif code=="r" then color="";pos=pos+1
      elseif code=="|" then pos=pos+1 end
    elseif i==1 or text:sub(i-1,i-1):match("[%s%(%[%{,;:!%?\"']")
      or (color~="" and text:sub(i-10,i-1)==color) then
      local word=lower:sub(i):match("^#%a[%w_%-]*") or lower:sub(i):match("^discord")
      if word then
        local last=i+#word-1
        local tail=text:sub(last+1)
        if not tail:match("^[%w_/%-\128-\255]") and not tail:match("^%.%w") and
          (ch=="d" or word:find("-",1,true) or lower:find("%f[%a]discord%f[%A]")) then
          parts[#parts+1]=text:sub(start,i-1)
          if ch=="d" and not branded then
            parts[#parts+1]=discordIcon
            branded=true
          elseif ch=="#" and not firstChannel then firstChannel=#parts+1 end
          parts[#parts+1]="|cff"..(ch=="d" and discordBlue or channelBlue)..text:sub(i,last).."|r"..color
          start=last+1
          pos=start
        end
      end
    end
  end
  if not branded and firstChannel then table.insert(parts,firstChannel,discordIcon) end
  parts[#parts+1]=text:sub(start)
  return table.concat(parts)
end

-- Mark paired quotes only. Keep byte offsets stable while hiding WoW links
-- and textures from the scanner, including quotes in their visible labels.
local quotePairs={['"']='"',["'"]="'",["“"]="”",["‘"]="’",["«"]="»"}
local quoteGold="|cffb89a62"
local function quotedText(text)
  if BT.db and BT.db.quoteHighlight==false then return text end
  if not text:find("[\"'“‘«]") then return text end
  local function mask(s) return string.rep(" ",#s) end
  local plain=text:gsub("|H.-|h.-|h",mask):gsub("|T.-|t",mask):gsub("|A.-|a",mask):gsub("|K.-|k",mask)
  local parts,start,active={},1,""
  local close,first
  for i,ch in plain:gmatch("()([%z\1-\127\194-\244][\128-\191]*)") do
    if ch=="|" then
      local code=plain:sub(i+1,i+1)
      if code=="c" then active=plain:sub(i,i+9):match("^|c%x%x%x%x%x%x%x%x") or ""
      elseif code=="r" then active="" end
    elseif ch=="\n" then
      close=nil
    elseif close then
      if ch==close and (ch~="'" or not plain:sub(i+1,i+1):match("[%w\128-\255]")) then
        if i>first then
          parts[#parts+1]=text:sub(start,first-1)
          parts[#parts+1]=quoteGold
          local cursor=first
          for reset in plain:sub(first,i-1):gmatch("()|r") do
            local last=first+reset
            parts[#parts+1]=text:sub(cursor,last)..quoteGold
            cursor=last+1
          end
          parts[#parts+1]=text:sub(cursor,i-1).."|r"..active
          start=i
        end
        close=nil
      end
    elseif quotePairs[ch] and (ch~="'" or not plain:sub(i-1,i-1):match("[%w\128-\255]")) then
      close,first=quotePairs[ch],i+#ch
    end
  end
  parts[#parts+1]=text:sub(start)
  return table.concat(parts)
end

function A.BannerText(text,banner)
  return A.DiscordText(quotedText(text),banner)
end

-- Keep the whole bulletin laid out. Only the alpha of the glyphs changes.
local function typewriter()
  local fs=f.bulletin
  local text=fs:GetText()
  if not text or text=="" then return nil,0 end
  local visible=text:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):gsub("|T.-|t","*")
    :gsub("|A.-|a","*"):gsub("|H.-|h(.-)|h","%1")
  local _,count=visible:gsub("[^\128-\191]","")
  local speed=math.max(65,count/2)
  local gradient=fs.SetAlphaGradient
  local last=-1
  local primed=false
  return function(t)
    if not primed then
      -- Let the client lay out the glyphs for a frame behind an invisible parent.
      fs:SetAlpha(1)
      fs:Show()
      if gradient and not pcall(gradient,fs,0,1) then gradient=nil end
      primed=true
      return
    end
    local elapsed=t-.25
    if elapsed<=0 then return end
    local done=elapsed>=math.max(.12,(count+9)/speed)
    local step=math.floor(elapsed*speed)
    if gradient and (step~=last or done) then
      last=step
      local edge=math.min(9,step+1)
      -- Finish beyond the last glyph with a positive width. A rejected
      -- gradient must never interrupt the crest or edge animation.
      local ok=pcall(gradient,fs,done and #text or step-edge+1,done and 1 or edge)
      if not ok then
        gradient=nil
        fs:SetText(text)
      end
    end
    f.bulletinLayer:SetAlpha(math.min(1,elapsed/.12))
    if done then current.write=nil end
  end,count
end

-- Only draw a native portrait from a matching non-player unit still in view.
-- Boss frames may already be gone by the time combat releases a queued alert.
local function portrait(name)
  if not name or not SetPortraitTexture then return end
  for _,unit in ipairs({"boss1","boss2","boss3","boss4","boss5","target"}) do
    if BT.U(UnitName,unit)==name and BT.U(UnitIsPlayer,unit)==false and
      (unit~="target" or BT.U(UnitClassification,unit)=="worldboss") then
      f.icon:SetTexture(nil)
      local ok,result=pcall(SetPortraitTexture,f.icon,unit)
      if ok and result~=false and f.icon:GetTexture() then return true end
    end
  end
end
-- One reusable texture. Capture while the practice target is still visible.
local samplePortrait, sampleId
function A.CaptureSample(guid)
  if not SetPortraitTexture or not guid or BT.U(UnitGUID,"target")~=guid then return end
  if not f then build() end
  if not samplePortrait then
    samplePortrait=f.crest:CreateTexture(nil,"ARTWORK")
    samplePortrait:SetAllPoints(f.icon)
  end
  samplePortrait:Hide()
  samplePortrait:SetTexture(nil)
  sampleId=nil
  local ok,result=pcall(SetPortraitTexture,samplePortrait,"target")
  if ok and result~=false and samplePortrait:GetTexture() then sampleId=guid end
end

local function layout(a)
  local theme = themeFor(a)
  local captured=a.localSample and sampleId and a.sampleId==sampleId
  if samplePortrait then samplePortrait:SetShown(not not captured) end
  local ranked=a.theme=="RAVAGER"
  if ranked then
    if not f.ravager then
      f.ravager=BT.UI.RankIconFrame(f.crest,116,true)
      f.ravager:SetPoint("CENTER")
    end
    BT.UI.SetRankIcon(f.ravager,"Ravager")
  elseif f.ravager then
    f.ravager:SetScript("OnUpdate",nil)
    f.ravager:Hide()
  end
  f.icon:SetShown(not captured and not ranked)
  local native=ranked or captured or (a.kind=="boss" and portrait(a.portraitName))
  if not native then f.icon:SetTexture(a.icon or BT.BannerIcon()) end
  f.iconGlow:SetShown(not native)
  f.iconGlow:SetTexture(a.icon or BT.BannerIcon())
  f.title:SetText(A.BannerText(a.title or "BLACKTIDE",true))
  local text=a.text or ""
  f.bulletinLayer:SetAlpha(0)
  f.bulletin:Hide()
  f.bulletin:SetAlpha(0)
  if a.typeFrom then
    f.bulletin:ClearAllPoints()
    if a.typeFrom==1 then
      f.bulletin:SetPoint("TOP",f.title,"BOTTOM",0,-14)
    else
      f.bulletin:SetPoint("TOP",f.text,"BOTTOM",0,-18)
    end
    f.bulletin:SetText(A.BannerText(text:sub(a.typeFrom),true))
    text=text:sub(1,a.typeFrom-1):gsub("\n+$","")
  end
  f.text:SetText(A.BannerText(text,true))
  f.seal:SetShown(a.verified == true)
  f.seal:SetAlpha(0)
  if a.verified == true then f.seal.fill:SetVertexColor(themeColor(theme)) end
  local bh = f.text:GetStringHeight() or 16
  if a.typeFrom then
    bh=(a.typeFrom==1 and 0 or bh+18)+(f.bulletin:GetStringHeight() or 16)
  end
  f:SetHeight(math.max(H, 20 + 34 + 14 + bh + 26))
  f.textFrame:SetHeight(f:GetHeight())
  applyTheme(theme)
  f.updateBg:SetShown(a.update == true)
  if a.kind=="boss" then
    f.text:SetTextColor(1,.96,.85)
  elseif a.update then
    f.title:SetTextColor(216/255,66/255,63/255)
    f.text:SetTextColor(1,1,0)
  else
    f.text:SetTextColor(unpack(BT.UI.colors.text))
  end
  return theme
end

-- An alert that waited too long (held back by combat, a long queue) is stale: it was
-- already in the chat line, so it is dropped instead of flashing minutes later.
local MAX_AGE = 90

-- With other banners waiting, the one showing plays for half its time, so a busy
-- moment (login welcome, a few level-ups, a bounty) doesn't push the last banner
-- a minute back. Never under SHORT_MIN seconds or the time to read its text,
-- never longer than planned, and only when that saves at least a second.
-- Officer announcements always play in full (banners behind one wait for it; they
-- are rate limited, so rarely); a test banner never cuts a real one.
local SHORT_MIN = T_IN + T_OUT + 2
local function hurry()
  if not current or current.hurried or current.keep then return end
  local waiting = false
  for _, q in ipairs(queue) do
    if current.test or not q.test then waiting = true break end
  end
  if not waiting then return end
  local short = math.max(SHORT_MIN, current.dur * 0.5, 2 + current.len / 40)
  local target = math.max(current.t + T_OUT, short)
  if target > current.dur - 1 then return end
  current.hurried = true
  current.dur = target
end

function A.Next()
  if current or A.unlocked or not BT.db then return end
  if BT.db.alertHideCombat and InCombatLockdown() then return end
  local a
  repeat
    a = table.remove(queue, 1)
  until not a or a.update or a.verified or not a.at or GetTime() - a.at <= MAX_AGE
  if not a then return end
  if not f then build() end
  f:SetAlpha(0)
  place(a.kind=="boss")
  local theme = layout(a)
  local len = #(a.text or "")
  current = { t = 0, test = a.test, localSample=a.localSample, update = a.update, big = theme.big, dur = (a.update and 9 or BT.db.alertDuration or 6) + math.min(6, math.floor(len / 70)) + (theme.big and 1 or 0),
              len = len, keep = (a.sound == "officer"), verified = a.verified and not a.test }
  if a.kind=="welcome" then
    local count=0
    if a.typeFrom then current.write,count=typewriter() end
    -- Reserve the configured time even when another alert is waiting.
    -- Count visible characters only, excluding the greeting and markup.
    current.keep=true
    current.dur=(BT.db.alertDuration or 6)+math.min(6,math.max(0,count-40)/32)
  end
  hurry()
  f:Show()
  if BT.db.alertSound then BT.PlaySound(a.sound) end
end

-- chat echo, like Por la Ñ: small crest + colored title + text (no [Blacktide] prefix)
local function chatEcho(a)
  local title = (a.title and a.title ~= "") and ("|cffe3d8c4" .. A.BannerText(a.title) .. "|r ") or ""
  -- a milestone of the Company's other guild: its tag, as on Company chat lines
  local tag = ""
  if a.guild then
    local hex = BT.Network and BT.Network.AllyColor and BT.Network.AllyColor(a.guild) or "978f9a"
    tag = "|cff" .. hex .. "[" .. a.guild .. "]|r "
    if a.unverified then tag = tag .. "|cffb89a62(?)|r " end   -- (as on their chat lines: a sender we couldn't check)
  end
  local icon = ""
  if BT.db.emblemChat~=false or (a.icon and a.sound~="officer") then
    local texture = a.icon or BT.BannerIcon()
    if texture then icon = "|T" .. texture .. ":18|t " end
  end
  local line = icon .. tag .. title .. A.BannerText(a.chat or a.text or "")
  if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(line) end
  if a.kind~="welcome" and not a.test and type(BT.WhisperLink)=="table" and BT.WhisperLink.Alert then
    -- A local display only. Never send the formatted line back through chat.
    pcall(BT.WhisperLink.Alert, line)
  end
end

-- The Company's other guild: its members' own milestones (level, gear,
-- riding, exalted) arrive on the Company channel and show as ours do (see
-- companyAlert). Only from a member of the other guild, never our own echo.
-- A sender this client can't check yet (it holds no roster of that guild and
-- hasn't met them: Fleet.Vouch) is shown like their chat lines are: one chat
-- line, never a banner. The second value says so.
local function sisterGuildOf(dist)
  if dist ~= "CHANNEL" then return nil end
  local C = BT.Comms
  if C.fromChannel ~= "fleet" or C.fromOwn ~= false then return nil end
  if C.fromVerified ~= true and C.fromVerified ~= false then return nil end
  if not BT.IsSisterGuild(C.fromGuild) then return nil end
  local cfg = BT.GuildCfgByName(C.fromGuild)
  if not (cfg and cfg.displayName) then return nil end
  return cfg.displayName, C.fromVerified ~= true     -- (our own config's name, never the wire's text)
end
-- Lines from senders we couldn't check: two per sender and six per guild in
-- ten minutes, so one of them can neither flood nor crowd out the others.
local function unverifiedBudget(guild, sender)
  return BT.Security.Budget("company_unverified_from:" .. tostring(sender):lower(), 2, 600)
    and BT.Security.Budget("company_unverified:" .. tostring(guild):lower(), 6, 600)
end
local function toCompany(kind, ...)
  if BT.HasSisterGuild() then BT.Comms.Fleet(kind, ...) end
end
-- How the other guild's milestones show here (Settings > Alert display): the
-- banner, as for our own guild (default), one chat line, or nothing. Either
-- way the chat line carries their guild's tag; the banner names it below the
-- text. The words are always ours: a name, a level, a kind, never their text.
function A.CompanyMode()
  local mode = BT.db and BT.db.companyAlerts
  return (mode == "chat" or mode == "off") and mode or "banner"
end
local function companyAlert(guild, a)
  local mode = A.CompanyMode()
  if mode == "off" then return end
  a.guild, a.chat = guild, a.chat or a.text
  -- an unchecked sender (a.unverified: their name): the chat line alone, and few of them
  if a.unverified then
    if not unverifiedBudget(guild, a.unverified) then return end
    a.chatOnly = true
  end
  -- A banner only where our officers allow that guild's banners, and at most
  -- four in ten minutes from the whole guild: past that, the chat line alone.
  local N = BT.Network
  if mode == "chat" or a.chatOnly or (N and N.ShowsBanners and not N.ShowsBanners(guild))
    or not BT.Security.Budget("company_banner:" .. guild:lower(), 4, 600) then
    a.chatOnly = true
  else
    local hex = BT.Network and BT.Network.AllyColor and BT.Network.AllyColor(guild) or "978f9a"
    a.text = a.text .. "\n|cff" .. hex .. guild .. "|r"
  end
  A.Push(a)
end

-- Only verified sister-guild reports may use the raid victory template.
function A.BossSource(dist)
  if BT.Comms.fromVerified ~= true or A.CompanyMode()=="off" then return end
  return sisterGuildOf(dist)
end
function A.CompanyBoss(guild, alert)
  companyAlert(guild, alert)
end

-- a.chatOnly: only the chat line (no full-screen banner)
-- Kinds of guild alerts, each can be turned off (Settings > Guild alerts).
A.KINDS = { "level", "gear", "milestone", "mount", "crafting", "gathering", "secondary", "exalted", "joined", "welcome", "help", "boss", "streak", "dadkp" }
local professionExamples = { crafting=164, gathering=186, secondary=185 }
function A.KindOn(kind)
  local prefs = BT.db and BT.db.alertKinds
  if not prefs then return true end
  -- Untouched categories inherit the old all-professions preference.
  if professionExamples[kind] and prefs[kind] == nil then return prefs.profession ~= false end
  return prefs[kind] ~= false
end
function A.SetKind(kind, on)
  BT.db.alertKinds = BT.db.alertKinds or {}
  if professionExamples[kind] then
    BT.db.alertKinds[kind] = not not on
    return
  end
  -- (false = switched off; nil = on. Not "(not on) and false or nil": in Lua
  -- that is always nil, so an alert could never be switched off - issue #11)
  if on then BT.db.alertKinds[kind] = nil else BT.db.alertKinds[kind] = false end
end

-- Limits against spam:
--  * the same alert (same title and text) again within DEDUPE seconds is dropped, chat
--    line included (one event can reach us over several channels);
--  * banners made by the test buttons: never more than TEST_CAP waiting or showing, and
--    none while combat holds alerts back (they would all come out after the fight).
local DEDUPE, TEST_CAP = 30, 2
local recent, nRecent = {}, 0
A.testing = 0                                   -- > 0 while a test / preview function runs

function A.Push(a)
  if not BT.db then return end
  if A.testing > 0 then a.test = true end
  if a.test then
    if BT.db.alertHideCombat and InCombatLockdown() then return end
    local n = (current and current.test) and 1 or 0
    for _, q in ipairs(queue) do if q.test then n = n + 1 end end
    if n >= TEST_CAP then return end
  else
    local key = (a.verified and "officer:" or "") .. (a.guild or "") .. "\n" .. (a.title or "") .. "\n" .. (a.text or "")
    local now = GetTime()
    if recent[key] and now - recent[key] < DEDUPE then return end
    if nRecent > 60 then recent, nRecent = {}, 0 end
    if not recent[key] then nRecent = nRecent + 1 end
    recent[key] = now
  end
  -- Personal settings only control the overlay. Never use the sound as
  -- proof of officer status: updates and allied notices share that sound.
  if not a.bannerOnly then chatEcho(a) end
  if a.chatOnly then return end
  if not (a.verified and not a.test) and (not BT.db.alerts or (a.kind and not A.KindOn(a.kind))) then return end
  if #queue >= 6 then
    local drop
    -- (another guild's milestone never pushes out a banner of our own)
    local guest = a.guild and not a.verified
    for i,q in ipairs(queue) do
      if not q.update and (not q.verified or q.test) and (not guest or q.guild) then drop=i;break end
    end
    if not drop then return end
    table.remove(queue,drop)
  end
  a.at = GetTime()
  queue[#queue + 1] = a
  A.Next()
  hurry()                                       -- (a banner already showing: cut it short)
end

function A.StopRaidSample()
  for i=#queue,1,-1 do if queue[i].localSample then table.remove(queue,i) end end
  if current and current.localSample then f:Hide(); current=nil; A.Next() end
end

function A.RaidSample(a)
  if not BT.db.alerts or not A.KindOn(a.kind) then BT.Print(BT.L.raid_test_disabled); return end
  A.StopRaidSample()
  if A.unlocked or #queue>=6 or (current and current.test) or (BT.db.alertHideCombat and InCombatLockdown()) then
    BT.Print(BT.L.raid_test_busy)
    return
  end
  for _,q in ipairs(queue) do if q.test then BT.Print(BT.L.raid_test_busy);return end end
  a.test,a.bannerOnly,a.localSample=true,true,true
  a.title=BT.L.raid_test_label.." · "..a.title
  A.Push(a)
end

function A.BalanceBanner(delta,balance)
  return {title=BT.L.spoils_dkp,text=BT.Lf("raid_balance_notice",delta,balance),
    kind="dadkp",theme="GUILD",sound="milestone",bannerOnly=true}
end

-- Maintenance notices use a fixed local template, not arbitrary remote text.
local updateShown,exactShown=false,false
function A.UpdateNotice(version,preview)
  if not BT.db then return end
  if version~=nil and (type(version)~="string" or #version>16 or not version:match("^%d+%.%d+%.%d+$")) then return end
  if not preview then
    if exactShown or (updateShown and not version) then return end
    updateShown=true
    if version then exactShown=true end
  end
  local a={title=BT.L.alert_update_title,text=version and BT.Lf("alert_update_version",version) or BT.L.alert_update_generic,
    theme="UPDATE",sound="officer",update=true,test=preview==true,at=GetTime()}
  if not preview and DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cffd8423f"..a.title.."|r |cffffff00"..a.text.."|r")
  end
  if not BT.db.alerts then return end
  if preview and BT.db.alertHideCombat and InCombatLockdown() then return end
  if preview then
    a.bannerOnly=true
    if #queue<6 then A.Push(a) end
    return
  end
  for i=#queue,1,-1 do if queue[i].update then table.remove(queue,i) end end
  if #queue>=6 then
    for i=#queue,1,-1 do
      if not queue[i].verified or queue[i].test then table.remove(queue,i);break end
    end
    if #queue>=6 then return end
  end
  table.insert(queue,1,a)
  if current and not current.verified and not current.update and not A.unlocked and not (BT.db.alertHideCombat and InCombatLockdown()) then
    f:Hide();current=nil
  end
  A.Next()
end

-- runs fn with the alerts it pushes marked as tests
function A.AsTest(fn)
  return function(...)
    A.testing = A.testing + 1
    local ok, err = pcall(fn, ...)
    A.testing = A.testing - 1
    if not ok then BT.Err("alerts", err) end
  end
end

BT.On("PLAYER_REGEN_ENABLED", function() A.Next() end)

local buildEdit                 -- (the banner edit panel, built further down)

function A.SetUnlocked(v)
  if not BT.db then return end
  if not f then build() end
  A.unlocked = v and true or false
  if A.unlocked then
    place()
    layout({ title = "BLACKTIDE", text = BT.L.alert_unlocked })
    animate(3, 0, 99, false)          -- show it settled (lines open, text in place)
    f:EnableMouse(true)
    f:SetAlpha(1)
    f:Show()
    local e = A.edit or buildEdit()
    e:ClearAllPoints()
    e:SetPoint("TOP", f, "BOTTOM", 0, -6)
    e.sync()
    e:Show()
    BT.Print(BT.L.alert_unlocked)
  else
    f:EnableMouse(false)
    f:Hide()
    if A.edit then A.edit:Hide() end
    current = nil
  end
end

-- the game's Edit Mode (HUD layout) opens / closes the banner's edit mode too
BT.On("PLAYER_LOGIN", function()
  local em = _G.EditModeManagerFrame
  if em and em.HookScript then
    em:HookScript("OnShow", function() if not A.unlocked then A.SetUnlocked(true) end end)
    em:HookScript("OnHide", function() if A.unlocked then A.SetUnlocked(false) end end)
  end
end)

function A.ResetPosition()
  BT.db.alertPoint = nil
  if f and f:IsShown() then place() end
end

-- ---------------------------------------------------------------------------
--  Login alert: "THE TIDE IS RISING" / Welcome back, Name / guild message
-- ---------------------------------------------------------------------------
-- Reload may not replay GUILD_MOTD. Read the current guild's broadcast
-- without invoking the protected legacy roster getter.
local function guildBroadcast(guild)
  if not C_Club or not guild or guild=="" then return end
  if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return end
  local function readable(v) return not issecretvalue or not issecretvalue(v) end
  local function extract(info)
    if not readable(info) or type(info)~="table" or not readable(info.name) or info.name~=guild then return end
    local msg=info.broadcast
    if readable(msg) and type(msg)=="string" then
      msg=BT.Trim(msg)
      if msg~="" then return msg end
    end
  end
  if C_Club.GetGuildClubId and C_Club.GetClubInfo then
    local ok,id=pcall(C_Club.GetGuildClubId)
    if ok and readable(id) and id then
      local found,info=pcall(C_Club.GetClubInfo,id)
      if found then return extract(info) end
    end
  end
  if C_Club.GetSubscribedClubs and Enum and Enum.ClubType then
    local ok,clubs=pcall(C_Club.GetSubscribedClubs)
    if ok and readable(clubs) and type(clubs)=="table" then
      for _,info in ipairs(clubs) do
        if readable(info) and info.clubType==Enum.ClubType.Guild then
          local msg=extract(info)
          if msg then return msg end
        end
      end
    end
  end
end
local motdGuild, motdText, pendingMotd
local starting, waitingGuild = true, nil
function A.CurrentMotd()
  local guild = BT.GuildName()
  if guild and pendingMotd and starting then
    motdGuild, motdText, pendingMotd = guild, pendingMotd, nil
  end
  if guild and motdGuild == guild then return motdText end
  return guildBroadcast(guild)
end

BT.On("GUILD_MOTD", function(_, message)
  motdGuild, motdText, pendingMotd = nil, nil, nil
  if (issecretvalue and issecretvalue(message)) or type(message) ~= "string" then return end
  message = BT.Trim(message)
  local guild = BT.GuildName()
  if message == "" then motdGuild=guild; return end
  if guild then
    motdGuild, motdText = guild, message
    if waitingGuild == guild then
      waitingGuild = nil
      local seen = BT.db and type(BT.db.welcomeSeen) == "table" and BT.db.welcomeSeen[BT.me or UnitName("player") or "?"]
      if type(seen) == "table" then seen.motd = message end
      A.Push({title=BT.L.gm_motd, text=BT.Clip(message,240), kind="welcome", bannerOnly=true, typeFrom=1})
    end
  elseif starting then pendingMotd = message end
end)

BT.On("PLAYER_GUILD_UPDATE", function()
  local guild = BT.GuildName()
  if waitingGuild ~= guild then waitingGuild = nil end
  if motdGuild ~= guild then motdGuild, motdText = nil, nil end
  if guild then A.CurrentMotd()
  elseif IsInGuild and not IsInGuild() then pendingMotd = nil end
end)

local function welcomeAlert(motd)
  local name = BT.me or UnitName("player") or "?"
  local hello = BT.Lf("alert_welcome_back", GOLD_NAME .. name .. "|r")
  local text = hello
  if motd and motd ~= "" then text = hello .. "\n\n" .. BT.Clip(motd, 240) end
  local cfg = BT.MyGuildCfg()
  local title = BT.L.alert_t_welcome
  if cfg and not cfg.welcomeTitle then title = (cfg.displayName or ""):upper() end
  return {
    title = title,
    text = text,
    chat = hello,
    typeFrom = text~=hello and #hello+3 or nil,
    sound = "welcome",
    kind = "welcome",
  }
end

function A.Test()
  A.Push(welcomeAlert(BT.L.sample_motd))
end

-- Per character, measured from the last full greeting. Older day-only
-- entries acquire a timestamp on the first login after updating.
local WELCOME_INTERVAL = 6 * 3600
local function welcomeSeen()
  if type(BT.db.welcomeSeen) ~= "table" then BT.db.welcomeSeen = {} end
  return BT.db.welcomeSeen
end
local function me() return BT.me or UnitName("player") or "?" end
local function motdBanner(motd)
  return {title=BT.L.gm_motd, text=BT.Clip(motd,240), kind="welcome", bannerOnly=true, typeFrom=1}
end

local welcomed = false
local function tryWelcome(final)
  if welcomed or not BT.db then return end
  local cfg = BT.MyGuildCfg()
  if not cfg then return end
  local motd = A.CurrentMotd()
  if not motd and not final then return end   -- give the MOTD a moment to arrive
  welcomed = true
  local seen, now = welcomeSeen(), (time or os.time)()
  local last = seen[me()]
  if type(last) == "table" and type(last.at) == "number"
    and now >= last.at and now - last.at < WELCOME_INTERVAL then
    if motd and motd ~= last.motd then
      last.motd = motd
      A.Push(motdBanner(motd))
    end
    return
  end
  seen[me()] = { at = now, motd = motd }
  if not motd then waitingGuild = BT.GuildName() end
  A.Push(welcomeAlert(motd))
end

BT.On("PLAYER_LOGIN", function()
  -- Allow the version hello exchange to precede the welcome banner.
  BT.After(18, function() tryWelcome(false) end)
  BT.After(24, function()
    tryWelcome(true)
    starting, pendingMotd = false, nil
  end)
  BT.After(90, function() waitingGuild = nil end)
end)

-- ============================================================================
--  Detectors (everything announced by the local player)
-- ============================================================================
local function myAnn()
  local t = BT.db.announced
  local me = BT.me or UnitName("player")
  t[me] = t[me] or { lvl = {} }
  t[me].lvl = t[me].lvl or {}
  return t[me]
end

local function broadcastAllowed()
  return not BT.db.alertSilent
end

-- --- Level milestones -------------------------------------------------------
-- --- Level milestones (with the guild count, e.g. "25 AT LEVEL 60!") --------
-- Three sources, one announcement per player and level:
--   * my own level up (instant),
--   * guildmates with the addon (they send "L"),
--   * the guild roster: levels are compared between roster updates, so
--     members WITHOUT the addon are celebrated too.
local lvlShown = {}       -- "name:level" -> true (this session)

local function milestoneOf(cfg, level)
  for _, l in ipairs(cfg.milestones.levels) do if l == level then return true end end
  return false
end

-- how many members are at that level or higher (the player counts even if the
-- roster has not caught up yet)
local function countAtLeast(level, name)
  local n, counted = 0, false
  for who, m in pairs(BT.roster) do
    if (m.level or 0) >= level then
      n = n + 1
      if who == name then counted = true end
    end
  end
  if name and not counted then n = n + 1 end
  return n
end

local function memberNoun(cfg)
  return (cfg and cfg.memberNoun) or BT.L.member_noun
end

function A.AnnounceLevel(name, level)
  local cfg = BT.MyGuildCfg()
  if not cfg or not name or not level or not milestoneOf(cfg, level) then return end
  local key = name .. ":" .. level
  if lvlShown[key] then return end
  lvlShown[key] = true
  local maxLvl = cfg.milestones.levels[#cfg.milestones.levels]
  local n = countAtLeast(level, name)
  local isMax = level >= maxLvl
  -- "Jaina Proudmoore reached level 60!" + "We are now 25 Blacktiders at level 60!"
  local line1 = BT.IsMe(name) and BT.Lf("alert_level_self", level)
    or BT.Lf("alert_level", BT.PlayerTag(name, { noLevel = true }), level)
  local line2 = BT.Lf(isMax and "alert_count_max" or "alert_count_n", n, memberNoun(cfg), level, cfg.displayName)
  A.Push({
    title = BT.Lf("alert_t_ding", level),          -- "DING 40!": what everyone says in chat
    text = line1 .. "\n" .. line2,
    chat = line1 .. " " .. line2,
    sound = isMax and "level_max" or "level",
    theme = isMax and "MAX" or "LEVEL",
    kind = "level",
  })
end

BT.On("PLAYER_LEVEL_UP", function(_, newLevel)
  newLevel = tonumber(newLevel)
  local cfg = BT.MyGuildCfg()
  if not cfg or not newLevel or not milestoneOf(cfg, newLevel) then return end
  local an = myAnn()
  if an.lvl[newLevel] then return end
  an.lvl[newLevel] = true
  A.AnnounceLevel(BT.me, newLevel)
  if broadcastAllowed() then
    BT.Comms.Broadcast("L", newLevel)
    toCompany("L", newLevel)
  end
end)

function A.CompanyLevel(g, cfg, who, level, chatOnly, unverified)
  if not BT.Security.Allow("company_level", who:lower() .. ":" .. level, 3600) then return end
  local isMax = level >= cfg.milestones.levels[#cfg.milestones.levels]
  companyAlert(g, { chatOnly = chatOnly, unverified = unverified, title = BT.Lf("alert_t_ding", level), text = BT.Lf("alert_level", BT.PlayerTag(who, { noLevel = true }), level),
    sound = isMax and "level_max" or "level", theme = isMax and "MAX" or "LEVEL", kind = "level" })
end

-- Members without the addon: the guild's chat relay passes their level
-- milestone to the other guild (only one client does, as for chat lines).
function A.RelayLevel(name, level)
  if not BT.HasSisterGuild() or BT.HasAddon(name) then return end
  local N = BT.Network
  local relay = N and N.CompanyChatRoles and N.CompanyChatRoles()
  if not relay or not BT.IsMe(relay) then return end
  if type(BT.ChatRelay) == "table" and BT.ChatRelay.Guard and not BT.ChatRelay.Guard() then return end   -- (as for chat lines)
  toCompany("LR", name, level)
end

BT.Comms.On("L", function(sender, dist, gk, level)
  level = tonumber(level)
  if not level or level < 1 or level > 100 or level % 1 ~= 0 then return end
  if dist == "GUILD" then A.AnnounceLevel(sender, level) return end
  -- the other guild: its own milestone levels only, one line per member and level
  local g, unverified = sisterGuildOf(dist)
  local cfg = g and BT.GuildCfgByName(g)
  if not cfg or not cfg.milestones or not milestoneOf(cfg, level) then return end
  A.CompanyLevel(g, cfg, sender, level, nil, unverified and sender)
end)

-- A level milestone of a member of the other guild WITHOUT the addon, passed
-- on by their guild's chat relay (it saw the level change on its own roster).
-- The same limits as "L", and never a name from our own roster. The name is
-- the sender's word: a banner only when the other guild's roster, as our
-- officers hold it, has that member; otherwise one chat line. A name is
-- letters, spaces, apostrophes and hyphens, and nothing else.
local function rosterHas(members, name)
  if type(members) ~= "table" then return false end
  if members[name] then return true end
  local lower = name:lower()
  for who in pairs(members) do
    if type(who) == "string" and (BT.Short(who) or who):lower() == lower then return true end
  end
  return false
end
BT.Comms.On("LR", function(sender, dist, gk, name, level)
  level = tonumber(level)
  if not level or level < 1 or level > 100 or level % 1 ~= 0 then return end
  local g, unverified = sisterGuildOf(dist)
  if unverified then return end                      -- (another member's name: only on a checked sender's word)
  local cfg = g and BT.GuildCfgByName(g)
  if not cfg or not cfg.milestones or not milestoneOf(cfg, level) then return end
  if type(name) ~= "string" or #name > 40 or not name:match("^[%a\128-\255][%a\128-\255' %-]*$") then return end
  if rosterHas(BT.roster, name) then return end
  if not BT.Security.Budget("company_level_relay:" .. sender, 6, 600) then return end
  local theirs = type(BT.Fleet) == "table" and BT.Fleet.MentionMembers and BT.Fleet.MentionMembers(BT.Comms.fromGuild)
  A.CompanyLevel(g, cfg, name, level, not rosterHas(theirs, name))
end)

-- Ravager is a guild promotion. PvP rank alone only prompts a private review.
do
  local function ravager(m)
    return m and type(m.rank)=="string" and m.rank:lower()=="ravager"
  end
  local function promoted(before,m)
    return before and type(before.rank)=="string" and before.rank~="" and before.rankIndex
      and m.rankIndex and before.rankIndex>m.rankIndex
      and not ravager(before) and ravager(m)
  end
  function A.RavagerBanner(tag)
    return {title=BT.L.alert_ravager_title,text=BT.Lf("alert_ravager",tag),
      theme="RAVAGER",sound="ravager",kind="milestone",
      icon="Interface\\AddOns\\"..ADDON.."\\Media\\ranks\\flat\\ravager"}
  end
  local function announce(name,guild)
    if not BT.Security.Allow("ravager", (guild or BT.GuildName()).."|"..name:lower(),3600) then return end
    local a=A.RavagerBanner(BT.PlayerTag(name))
    if guild then companyAlert(guild,a) else A.Push(a) end
  end
  function A.RavagerChange(name,before,m,guild)
    if not promoted(before,m) then return end
    announce(name,guild)
    if guild or not BT.HasSisterGuild() then return end
    -- The elected relay covers players without the addon. The promoted
    -- player can also report the event during a mixed-version rollout.
    if BT.IsMe(name) then toCompany("RV1",name)
    elseif BT.Network.CompanyChatRoles and BT.IsMe(BT.Network.CompanyChatRoles() or "") then
      BT.Comms.FleetRelayed("RV1",name)
    end
  end
  BT.Comms.On("RV1",function(sender,dist,_,name,...)
    local guild,unverified=sisterGuildOf(dist)
    if not guild or unverified or select("#",...)~=0 or type(name)~="string" or #name>40
      or not name:match("^[%a\128-\255][%a\128-\255' %-]*$") or BT.roster[name]
      or not BT.Security.Budget("ravager_from:"..sender,4,600) then return end
    if BT.CompanyChatPaused and BT.CompanyChatPaused() then return end
    local members=BT.Crew.ChatRoster(guild)
    if not members or not members[name] then return end
    if ravager(members[name]) or BT.Officers.CompanyOfficerGuild(sender)==guild then announce(name,guild) end
  end)

  local function reviewer(name)
    local m=BT.roster[name]
    return m and m.online and (BT.IsOfficerName(name) or BT.IsObserverName(name)
      or type(m.rank)=="string" and m.rank:lower()=="iron lord")
  end
  local function missing(m)
    return m and type(m.rank)=="string" and m.rank~="" and not ravager(m)
  end
  local function review(name,reported)
    if not BT.CanSeeWarCouncil() or not missing(BT.roster[name]) then return end
    if BT.Security.Allow("ravager_review",BT.GuildName().."|"..name,86400) then
      BT.Print(BT.Lf(reported and "alert_ravager_report" or "alert_ravager_review",BT.PlayerTag(name)))
    end
  end
  BT.Comms.On("RP14",function(sender,dist,_,...)
    if dist=="WHISPER" and select("#",...)==0 and BT.roster[sender] then review(sender,true) end
  end)
  function A.RavagerGuard(target)
    local guild,me,name=BT.GuildName(),BT.me,BT.Short(target)
    return function()
      return guild==BT.GuildName() and me==BT.me and missing(BT.roster[me])
        and reviewer(name) and BT.WhisperTarget(name)==target and BT.Plates.PvPRank("player")==14
    end
  end
  local function observe(unit)
    if not BT.db or not BT.U(UnitIsPlayer,unit) then return end
    local guid=BT.U(UnitGUID,unit)
    if not guid then return end
    local name=BT.Short(BT.U(UnitName,unit))
    local m=BT.roster[name]
    if missing(m) and m.guid==guid and BT.CanSeeWarCouncil() and BT.Plates.PvPRank(unit)==14 then review(name) end
  end
  BT.On("PLAYER_TARGET_CHANGED",function() observe("target") end)
  BT.On("NAME_PLATE_UNIT_ADDED",function(_,unit) observe(unit) end)
  function A.RavagerSelf()
    if not BT.me or not missing(BT.roster[BT.me]) or type(BT.Plates)~="table"
      or BT.Plates.PvPRank("player")~=14 then return end
    if BT.CanSeeWarCouncil() then review(BT.me) end
    local key=BT.GuildName().."|"..BT.me
    if not BT.Security.Allow("ravager_scan",key,15) then return end
    for name,m in pairs(BT.roster) do
      if m.online and name~=BT.me and reviewer(name) and BT.HasAddon(name)
        and BT.Security.Allow("ravager_sent",key.."|"..name,3600) then
        BT.Comms.Paced(BT.WhisperTarget(name),3,"RP14")
      end
    end
  end
  BT.On("PLAYER_PVP_RANK_CHANGED",A.RavagerSelf)
end

-- roster: compare each member's level with the last roster we saw
-- Core replaces the roster on rebuild. Reuse the previous snapshot for both checks.
local lastGuild,lastGuildRoster
BT.On("GUILD_ROSTER_UPDATE", function()
  local cfg = BT.MyGuildCfg()
  if not cfg or (BT.rosterCount or 0) == 0 then
    lastGuild,lastGuildRoster=nil,nil
    return
  end
  local guild=BT.GuildName()
  if lastGuildRoster and lastGuild==guild and lastGuildRoster~=BT.roster then
    for name,m in pairs(BT.roster) do
      local old=lastGuildRoster[name]
      if old then
        if m.rank=="Ravager" then A.RavagerChange(name,old,m) end
        local before,lvl=old.level or 0,m.level or 0
        if lvl>before and not BT.IsMe(name) then
          for _,l in ipairs(cfg.milestones.levels) do
            if before<l and lvl>=l then A.AnnounceLevel(name,l);A.RelayLevel(name,l) end
          end
        end
      end
    end
  end
  lastGuild,lastGuildRoster=guild,BT.roster
  A.RavagerSelf()
end)

-- --- First epic / legendary item --------------------------------------------
local function scanEquipment()
  local hasEpic, hasLeg, epicId, legId = false, false, nil, nil
  for slot = 1, 19 do
    local q = GetInventoryItemQuality and GetInventoryItemQuality("player", slot)
    if q == 4 then
      hasEpic = true
      epicId = epicId or (GetInventoryItemID and GetInventoryItemID("player", slot))
    elseif q == 5 then
      hasLeg = true
      legId = legId or (GetInventoryItemID and GetInventoryItemID("player", slot))
    end
  end
  return hasEpic, hasLeg, epicId, legId
end

local function itemIcon(id)
  if id and id > 0 and C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
end

-- the item's link (its name in its quality color), when the game knows it
local function itemLink(id)
  id = tonumber(id)
  if not id or id <= 0 then return nil end
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not get then return nil end
  local ok, name, link = pcall(get, id)
  if ok and type(link) == "string" and not (issecretvalue and issecretvalue(link)) then return link end
  return nil
end

-- The banner says it in words; its chat line adds the item, a link to click.
local function gearText(who, leg, id)
  local text = who and BT.Lf(leg and "alert_legendary" or "alert_epic", BT.PlayerTag(who))
    or (leg and BT.L.alert_legendary_self or BT.L.alert_epic_self)
  local link = itemLink(id)
  return text, link and (text .. " " .. link) or nil
end
A.GearText = gearText
-- Push a gear banner once the game knows the item (another player's item is
-- often not loaded yet): up to 3 s, then without the link.
local function pushGear(a, id, leg, who, push)
  push = push or A.Push
  local tries = 0
  local function go()
    a.text, a.chat = gearText(who, leg, id)
    if a.chat or not id or id <= 0 or tries >= 6 then push(a); return end
    tries = tries + 1
    if tries == 1 and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    BT.After(0.5, go)
  end
  go()
end
A.PushGear = pushGear

local function checkEquipment()
  if not BT.db.seeded[BT.me or ""] then return end
  if not BT.MyGuildCfg() then return end
  local an = myAnn()
  local hasEpic, hasLeg, epicId, legId = scanEquipment()
  if hasLeg and not an.legendary then
    an.legendary = true
    an.epic = true
    pushGear({ title = BT.L.alert_t_legendary, sound = "legendary", icon = itemIcon(legId), kind = "gear" }, legId, true)
    if broadcastAllowed() then BT.Comms.Broadcast("E", 5, legId or 0); toCompany("E", 5, legId or 0) end
  elseif hasEpic and not an.epic then
    an.epic = true
    pushGear({ title = BT.L.alert_t_epic, sound = "epic", icon = itemIcon(epicId), kind = "gear" }, epicId, false)
    if broadcastAllowed() then BT.Comms.Broadcast("E", 4, epicId or 0); toCompany("E", 4, epicId or 0) end
  end
end

local equipTimer
BT.On("PLAYER_EQUIPMENT_CHANGED", function()
  if equipTimer then return end
  equipTimer = true
  BT.After(1.5, function()
    equipTimer = nil
    checkEquipment()
  end)
end)

BT.Comms.On("E", function(sender, dist, gk, quality, itemId)
  local guild, unverified = sisterGuildOf(dist)
  if dist ~= "GUILD" and not guild then return end
  quality, itemId = tonumber(quality), tonumber(itemId)
  if itemId and (itemId < 1 or itemId > 99999999 or itemId ~= math.floor(itemId)) then itemId = nil end
  local leg = (quality == 5)
  if quality ~= 4 and quality ~= 5 then return end
  if guild then
    if not BT.Security.Allow("company_gear", sender .. ":" .. quality, 3600) then return end
    pushGear({ title = leg and BT.L.alert_t_legendary or BT.L.alert_t_epic,
      sound = leg and "legendary" or "epic", kind = "gear" }, itemId, leg, sender, function(a) a.unverified = unverified and sender; companyAlert(guild, a) end)
    return
  end
  if not BT.Security.Allow("gear", sender, 60) then return end
  pushGear({
    title = leg and BT.L.alert_t_legendary or BT.L.alert_t_epic,
    sound = leg and "legendary" or "epic",
    icon = itemIcon(itemId),
    kind = "gear",
  }, itemId, leg, sender)
end)

-- --- Riding skill -----------------------------------------------------------
local function knowsSpell(id)
  if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(id) end
  if IsPlayerSpell then return IsPlayerSpell(id) end
  if IsSpellKnown then return IsSpellKnown(id) end
  return false
end

local function anyKnown(list)
  for _, id in ipairs(list or {}) do
    if knowsSpell(id) then return true end
  end
  return false
end

-- The Riding skill from the game's skill list (75 = can ride, 150 = epic
-- mount): works whatever spell ids this client uses for riding (issue #3).
-- nil when the skill list can't be read or has no Riding line.
local RIDING_NAMES = { riding = true, ["equitación"] = true, ["monta"] = true, ["reiten"] = true, ["monte"] = true, ["montaria"] = true }
local function ridingSkill()
  if not (GetNumSkillLines and GetSkillLineInfo) then return nil end
  local ok, n = pcall(GetNumSkillLines)
  for i = 1, (ok and tonumber(n) or 0) do
    local ok2, name, isHeader, _, rank = pcall(GetSkillLineInfo, i)
    if ok2 and not isHeader and type(name) == "string" and RIDING_NAMES[name:lower()] then
      return tonumber(rank)
    end
  end
  return nil
end

-- /bt debug: how this client shows riding (skill line and the spell ids of Config)
function A.RidingDebug()
  BT.Print("Riding skill: " .. tostring(ridingSkill() or "not found in the skill list"))
  local cfg = BT.MyGuildCfg()
  local r = cfg and cfg.ridingSpells
  if not r then BT.Print("Riding: no spell ids configured.") return end
  for _, kind in ipairs({ "mount", "epicmount" }) do
    for _, id in ipairs(r[kind] or {}) do
      BT.Print(string.format("Riding %s: spell %d known = %s", kind, id, tostring(knowsSpell(id))))
    end
  end
end

-- Passive spell/skill refreshes are observations, not evidence of learning.
-- In particular, summoning an existing class mount may populate the spellbook
-- or skill list long after login. Never announce from a passive observation.
local function recordRiding(tier, announce)
  if not BT.db or not BT.me or not BT.MyGuildCfg() then return end
  local an=myAnn()
  if tier=="epic" then
    if an.epicmount then return end
    an.epicmount,an.mount=true,true
  elseif tier=="basic" then
    if an.mount or an.epicmount then return end
    an.mount=true
  else return end
  if announce then
    A.Push({title=BT.L.alert_t_mount,text=tier=="epic" and BT.L.alert_epicmount_self or BT.L.alert_mount_self,
      sound="mount",kind="mount"})
    if broadcastAllowed() then BT.Comms.Broadcast("M",tier); toCompany("M",tier) end
  end
end

local function checkMount()
  local cfg=BT.MyGuildCfg()
  if not BT.db or not BT.me or not cfg or not cfg.ridingSpells then return end
  local skill=ridingSkill()
  if (skill and skill>=150) or anyKnown(cfg.ridingSpells.epicmount) then
    recordRiding("epic",false)
  elseif (skill and skill>=75) or anyKnown(cfg.ridingSpells.mount) then
    recordRiding("basic",false)
  end
end

local mountTimer
local function queueMountCheck()
  if mountTimer or not BT.db or not BT.me then return end
  mountTimer=true
  BT.After(2,function() mountTimer=nil;checkMount() end)
end
BT.On("PLAYER_LOGIN",function() queueMountCheck() end)
BT.On("SPELLS_CHANGED",queueMountCheck)
BT.On("SKILL_LINES_CHANGED",queueMountCheck)
-- Explicit server learning event only. Do not mistake Felsteed/Dreadsteed
-- or Warhorse/Charger summon spell IDs for Riding training.
BT.On("LEARNED_SPELL_IN_SKILL_LINE",function(_,spellID)
  if not BT.db or not BT.me then return end
  if issecretvalue and issecretvalue(spellID) then return end
  local cfg=BT.MyGuildCfg()
  if not cfg or not cfg.ridingSpells then return end
  spellID=tonumber(spellID)
  for _,kind in ipairs({"epicmount","mount"}) do
    for _,id in ipairs(cfg.ridingSpells[kind] or {}) do
      if spellID==id then
        recordRiding(kind=="epicmount" and "epic" or "basic",BT.db.seeded[BT.me]==true)
        return
      end
    end
  end
  queueMountCheck()
end)

BT.Comms.On("M", function(sender, dist, gk, kind)
  local key = (kind == "epic") and "alert_epicmount" or "alert_mount"
  if dist == "GUILD" then
    if not BT.Security.Allow("mount", sender, 60) then return end
    A.Push({ title = BT.L.alert_t_mount, text = BT.Lf(key, BT.PlayerTag(sender)), sound = "mount", kind = "mount" })
    return
  end
  local g, unverified = sisterGuildOf(dist)
  if not g or (kind ~= "epic" and kind ~= "basic") then return end
  if not BT.Security.Allow("company_mount", sender .. ":" .. kind, 3600) then return end
  companyAlert(g, { unverified = unverified and sender, title = BT.L.alert_t_mount, text = BT.Lf(key, BT.PlayerTag(sender)), sound = "mount", kind = "mount" })
end)

-- --- Seeding (existing epics / mounts / levels are not announced on first run)
BT.On("PLAYER_LOGIN", function()
  BT.After(9, function()
    local me = BT.me
    if BT.db.seeded[me] then return end
    local an = myAnn()
    local hasEpic, hasLeg = scanEquipment()
    if hasEpic or hasLeg then an.epic = true end
    if hasLeg then an.legendary = true end
    checkMount()
    local lvl = UnitLevel("player")
    local cfg = BT.MyGuildCfg()
    if cfg then
      for _, l in ipairs(cfg.milestones.levels) do
        if lvl >= l then an.lvl[l] = true end
      end
    end
    BT.db.seeded[me] = true
  end)
end)

-- --- Guild member-count milestones ------------------------------------------
local pendingMilestone
BT.On("GUILD_ROSTER_UPDATE", function()
  local cfg = BT.MyGuildCfg()
  if not cfg or BT.rosterCount == 0 then return end
  local shown = BT.db.shownMilestones[cfg.key]
  local first = (shown == nil)
  if first then
    shown = {}
    BT.db.shownMilestones[cfg.key] = shown
  end
  local total = BT.rosterCount
  local highest
  for _, m in ipairs(cfg.milestones.members) do
    if total >= m and not shown[m] then
      shown[m] = true
      highest = m
    end
  end
  if first or not highest then return end   -- first run: only record
  local mark = highest
  pendingMilestone = mark
  BT.After(math.random() * 4, function()
    if pendingMilestone ~= mark then return end
    pendingMilestone = nil
    A.Push({ title = BT.L.alert_t_milestone, text = BT.Lf("alert_members", mark), sound = "milestone", kind = "milestone" })
    BT.Comms.Broadcast("S", mark)
  end)
end)

BT.Comms.On("S", function(sender, dist, gk, count)
  if dist ~= "GUILD" then return end
  count = tonumber(count)
  if not count then return end
  local shown = BT.db.shownMilestones[gk]
  if shown then shown[count] = true end
  if pendingMilestone == count then
    pendingMilestone = nil
    A.Push({ title = BT.L.alert_t_milestone, text = BT.Lf("alert_members", count), sound = "milestone", kind = "milestone" })
  end
end)

-- --- Officer announcements ---------------------------------------------------
local function trim(s) return ((s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

-- community = true: every allied guild of the BBG Community sees it too.
-- Sender-side limit against announcement fatigue (Config.announceLimit:
-- count per window in seconds; the officers set it). Told when the next is due.
local sentAt = {}
local function canAnnounce()
  local lim = BT.Config.announceLimit
  if not lim then return true end
  local now = BT.Now()
  for i = #sentAt, 1, -1 do if now - sentAt[i] >= (lim.window or 600) then table.remove(sentAt, i) end end
  if #sentAt >= (lim.count or 3) then
    local wait = (sentAt[1] + (lim.window or 600)) - now
    BT.Print(BT.Lf("announce_wait", math.max(1, math.ceil(wait / 60))))
    return false
  end
  return true
end

function A.SendAnnouncement(text, community)
  text = trim(text)
  if text == "" or not BT.IsOfficerSelf() then return false end
  if not canAnnounce() then return false end
  sentAt[#sentAt + 1] = BT.Now()
  text = BT.Clip(text, 180)
  BT.Comms.Broadcast("A", text)
  -- beyond my guild only as a REAL officer (the other guilds can't check my
  -- rank: they believe the signed company officers list, Officers.lua).
  -- The BBG Armada (my company's other guild included) when ticked; else
  -- always to my company's other guild alone (one banner for both guilds).
  if BT.RealOfficerSelf() then
    -- the rest of the Fleet: always, on the Fleet's own channel
    if BT.HasSisterGuild() then BT.Comms.Fleet("AP", text) end
    -- the BBG Armada: when ticked (the Fleet's other ships ignore this copy)
    if community then BT.Comms.Community("AC", text) end
  end
  A.Push({ title = BT.L.alert_t_officer, text = text, sound = "officer", verified = true })   -- (the roster says officer)
  return true
end

-- Announcement from another guild (my own guild got "A"): AC from the BBG
-- Armada, AP from my company's other guild only.
-- My client cannot see another guild's ranks, and a rank or roster SENT by a
-- member of that guild proves nothing (a modified client sends anything). So
-- the banner shows only when the sender's character name (the one thing the
-- game vouches for on a channel) is in the list of officers SIGNED with
-- Blacktide's authority key, under the guild it came from (Officers.lua), and
-- my guild shows that guild's banners (always for my company's other guild).
--   * my company's other guild: officer banner when signed, else a plain chat
--     line (no banner, no "officer");
--   * any other Armada guild: as in 1.2.2 - a chat line, or the banner when
--     my officers ticked "Show their banners" for that guild, titled as an
--     ALLIED announcement and marked "not verified" (nobody can check an
--     officer of another guild that is not on the signed list).
-- Limits on receiving too, from the same Config.announceLimit as sending:
-- its count + 2 per player (room for a release that raises it, and the two
-- clocks), and 10 per guild (several officers), per window.
local UNVERIFIED_COLOR = { 0.55, 0.55, 0.55 }
local function otherGuildAnnouncement(sender, text, companyOnly)
  if BT.Comms.fromOwn or not text or text == "" then return end
  local from = BT.Comms.fromGuild
  local sister = BT.IsSisterGuild(from)
  if companyOnly and not sister then return end
  -- the rest of the Fleet speaks on the Fleet channel only (AP), as a member
  -- the Fleet can vouch for; an AC claiming to be a ship of the Fleet is dropped
  if sister and (BT.Comms.fromChannel ~= "fleet" or not BT.Comms.fromVerified) then return end
  local lim = BT.Config.announceLimit or {}
  local window = tonumber(lim.window) or 600
  if not BT.Security.Budget("announce:" .. sender, (tonumber(lim.count) or 3) + 2, window) then return end
  if not BT.Security.Budget("announce_g:" .. tostring(from), 10, window) then return end
  text = BT.Clip(text:gsub("%c", " "):gsub("|", "/"), 180)
  local verified = BT.Officers.IsOfficer(from, sender)
  if sister and verified and BT.Network.Bridge then
    if BT.Network.MarkShown then BT.Network.MarkShown(from, sender, text) end
    BT.Network.Bridge(from, sender, text, "ann")              -- (guildmates without the addon read it too)
  end
  local banner = BT.Network.ShowsBanners(from) and (verified or not sister)
  if not banner then
    BT.Network.ShowChat(from, sender, nil, "", text)
    return
  end
  A.Push({
    title = verified and BT.Lf("alert_t_company_officer", from) or BT.L.alert_t_allied,
    verified = verified,                     -- the War Council seal (signed officer list)
    text = text .. "\n|cffddd6cc- " .. BT.Network.ColoredGuild(from) .. " |cffddd6cc(" .. sender .. ")|r"
      .. (verified and "" or ("\n|cff978f9a" .. BT.L.alert_unverified .. "|r")),
    chat = BT.Network.ColoredGuild(from) .. " " .. sender .. ": " .. text,
    sound = "officer",
    icon = BT.GuildEmblem(from),             -- that guild's emblem (Blacktide emblem if none)
    color = verified and A.GuildColor(from) or UNVERIFIED_COLOR,   -- unverified: a neutral grey, never the guild's color
  })
end

BT.Comms.On("AC", function(sender, dist, gk, text)
  if dist ~= "CHANNEL" then return end
  otherGuildAnnouncement(sender, text, false)
end)
BT.Comms.On("AP", function(sender, dist, gk, text)
  if dist ~= "CHANNEL" or BT.Comms.fromChannel ~= "fleet" then return end
  otherGuildAnnouncement(sender, text, true)
end)

BT.Comms.On("A", function(sender, dist, gk, text)
  if dist ~= "GUILD" or not BT.IsOfficerName(sender) or not text or text == "" then return end
  local lim=BT.Config.announceLimit or {}
  if not BT.Security.Budget("announce_local:"..sender,(tonumber(lim.count) or 3)+2,tonumber(lim.window) or 600) then return end
  text=BT.Clip(text:gsub("%c"," "):gsub("|","/"),180)
  A.Push({ title = BT.L.alert_t_officer, text = text, sound = "officer", verified = true })   -- (the roster says officer)
end)

-- --- New member joined the guild (from the game's own system message) -------
-- "<Name> has joined the guild." -> banner with the new member count.
local function fmtPattern(fmt)
  if type(fmt) ~= "string" or fmt == "" then return nil end
  local p = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
  p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
  return "^" .. p .. "$"
end

-- A wave of new members (many invites at once) is grouped: the first one shows
-- its banner right away; the ones that follow within WAVE seconds are collected
-- and shown in ONE banner when the group reaches the size chosen in Rigging
-- ("joinBatch": 0 off, 5 / 10 / 20 / 25) or when nobody new joined for WAVE seconds.
do -- Scope the welcome handlers for Lua 5.1 test factories.
local WAVE = 60
local BANNER_NAMES = 8                    -- names shown in the banner; the chat line lists all
local joinQueue, joinGen, waveUntil = {}, 0, 0
local joinGuild, recentJoins, pendingJoins = nil, {}, {}

local function syncJoinGuild()
  local guild = BT.GuildName()
  if guild ~= joinGuild then
    joinGuild, recentJoins, joinQueue, pendingJoins = guild, {}, {}, {}
    waveUntil, joinGen = 0, joinGen + 1
  end
  return guild
end
BT.On("PLAYER_GUILD_UPDATE", syncJoinGuild)

local function pushJoined(names)
  local cfg = BT.MyGuildCfg()
  if not cfg or #names == 0 then return end
  for _,name in ipairs(names) do pendingJoins[name] = names end
  BT.RequestRoster(true)
  BT.After(2, function()
    if not syncJoinGuild() then return end
    for i=#names,1,-1 do
      local who = names[i]
      if pendingJoins[who] == names then pendingJoins[who] = nil
      else table.remove(names,i) end
    end
    if #names == 0 then return end
    local n = math.max(GetNumGuildMembers and GetNumGuildMembers() or 0, BT.rosterCount or 0)
    if #names == 1 then
      A.Push({
        title = BT.L.alert_t_joined,
        text = BT.Lf("alert_joined", BT.PlayerTag(names[1]), cfg.displayName, n),
        chat = BT.Lf("alert_joined", BT.FullName(names[1]), cfg.displayName, n),
        sound = "joined", theme = "JOIN", kind = "joined",
      })
      return
    end
    local tags = {}
    for i, name in ipairs(names) do tags[i] = BT.PlayerTag(name, { noLevel = true }) end
    local shown = {}
    for i = 1, math.min(#tags, BANNER_NAMES) do shown[i] = tags[i] end
    local list = table.concat(shown, ", ")
    if #tags > BANNER_NAMES then list = list .. " " .. BT.Lf("alert_and_more", #tags - BANNER_NAMES) end
    A.Push({
      title = BT.L.alert_t_joined_many,
      text = BT.Lf("alert_joined_many", #names, cfg.displayName, list, n),
      chat = BT.Lf("alert_joined_many", #names, cfg.displayName, table.concat(tags, ", "), n),
      sound = "joined", theme = "JOIN", kind = "joined",
    })
  end)
end

local function flushJoins()
  syncJoinGuild()
  if #joinQueue == 0 then return end
  local names = joinQueue
  joinQueue = {}
  joinGen = joinGen + 1
  pushJoined(names)
end
A.FlushJoins = flushJoins

local function newMember(name)
  local limit = tonumber(BT.db and BT.db.joinBatch) or 0
  local now = GetTime()
  -- Include the first, immediate banner. Repeated lines must not extend a wave.
  for who, at in pairs(recentJoins) do
    if now-at >= WAVE then recentJoins[who] = nil end
  end
  if recentJoins[name] then return end
  recentJoins[name] = now
  local inWave = limit > 1 and now < waveUntil
  waveUntil = now + WAVE
  if not inWave and #joinQueue == 0 then
    pushJoined({ name })                           -- a lone join: banner right away
    return
  end
  for _, q in ipairs(joinQueue) do if q == name then return end end
  joinQueue[#joinQueue + 1] = name
  joinGen = joinGen + 1
  local mine = joinGen
  if #joinQueue >= limit then flushJoins() return end
  BT.After(WAVE, function() if joinGen == mine then flushJoins() end end)   -- nobody new: send what we have
end

local joinPattern, leavePattern
BT.On("CHAT_MSG_SYSTEM", function(_, msg)
  if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
  joinPattern = joinPattern or fmtPattern(ERR_GUILD_JOIN_S)
  local name = joinPattern and msg:match(joinPattern)
  if not name then
    leavePattern = leavePattern or fmtPattern(ERR_GUILD_LEAVE_S)
    local left = leavePattern and msg:match(leavePattern)
    if left then
      left = BT.Short(left)
      recentJoins[left], pendingJoins[left] = nil, nil
      for i=#joinQueue,1,-1 do
        if joinQueue[i]==left then table.remove(joinQueue,i) end
      end
    end
    return
  end
  if not syncJoinGuild() or not BT.MyGuildCfg() then return end
  newMember(BT.Short(name))
end)
end

-- --- Profession mastered (skill reaches the cap) ----------------------------
-- Called by Professions.lua when a member's skill goes from below the cap to
-- the cap (so old masters are never announced again).
A.PROF_MASTER = 300
local profShown = {}
local professionAlerts = {
  [186]={"gathering","alert_t_gatherer"}, [182]={"gathering","alert_t_gatherer"},
  [393]={"gathering","alert_t_gatherer"}, [356]={"secondary","alert_t_angler"},
  [185]={"secondary","alert_t_chef"}, [129]={"secondary","alert_t_medic"},
}
local function professionAlert(id)
  local spec = professionAlerts[id]
  if spec then return spec[1], spec[2] end
  return "crafting", "alert_t_profession"
end
function A.AnnounceProfession(who, profName, rank, id, guild, unverified)
  if not BT.MyGuildCfg() or not who then return end
  id=tonumber(id) or A.ProfessionId(profName)
  local key = (guild or "") .. ":" .. who .. ":" .. tostring(id or profName)
  if profShown[key] then return end
  BT.Security.Cap(profShown,1000)
  profShown[key]=GetTime()
  local kind, titleKey = professionAlert(id)
  local self = BT.IsMe(who)
  local alert = {
    title = BT.L[titleKey],
    text = BT.Lf(self and "alert_profession_self" or "alert_profession",
      self and "" or BT.PlayerTag(who), rank, profName),
    sound = "profession",
    theme = "PROFESSION",
    unverified = unverified and who or nil,
    kind = kind,
    icon = BT.ProfessionIcon and BT.ProfessionIcon(id) or nil,   -- the profession's badge, not the guild crest
  }
  if guild then companyAlert(guild, alert) else A.Push(alert) end
end

-- My own skill-up, from the game's message ("Your skill in Mining has
-- increased to 300."): works for EVERY profession, gathering ones too, without
-- opening any window. Weapon skills (they also reach 300) are left out: only
-- skills under the game's Professions / Secondary Skills headings count.
-- a profession's name (any of the addon's languages) -> the game's skill line
-- id; the name shown is always rebuilt from the id (L.prof_<id>), never the
-- text a message carried
local PROF_IDS = {
  alchemy = 171, blacksmithing = 164, enchanting = 333, engineering = 202, leatherworking = 165, tailoring = 197,
  cooking = 185, ["first aid"] = 129, mining = 186, herbalism = 182, skinning = 393, fishing = 356,
  jewelcrafting = 755, inscription = 773,
  alquimia = 171, ["herrería"] = 164, encantamiento = 333, ["ingeniería"] = 202, ["peletería"] = 165, ["sastrería"] = 197,
  cocina = 185, ["primeros auxilios"] = 129, ["minería"] = 186, ["herboristería"] = 182, desuello = 393, pesca = 356,
  ["joyería"] = 755, ["inscripción"] = 773,
  alchimie = 171, forge = 164, enchantement = 333, ["ingénierie"] = 202, ["travail du cuir"] = 165, couture = 197,
  cuisine = 185, secourisme = 129, minage = 186, herboristerie = 182, ["dépeçage"] = 393, ["pêche"] = 356,
  joaillerie = 755, calligraphie = 773,
  ferraria = 164, encantamento = 333, engenharia = 202, couraria = 165, alfaiataria = 197, ["culinária"] = 185,
  ["primeiros socorros"] = 129, ["mineração"] = 186, herborismo = 182, esfolamento = 393, joalheria = 755, escrivania = 773,
}
local PROF_ID_OK = {}
for _, id in pairs(PROF_IDS) do PROF_ID_OK[id] = true end
function A.ProfessionId(name)
  if type(name)~="string" or (issecretvalue and issecretvalue(name)) then return nil end
  local id=PROF_IDS[name:lower()]
  if id then return id end
  for candidate in pairs(PROF_ID_OK) do if BT.L["prof_"..candidate]==name then return candidate end end
end
function A.ProfessionName(id) id = tonumber(id); return id and PROF_ID_OK[id] and BT.L["prof_" .. id] or nil end
local function isProfession(skill)
  if GetNumSkillLines and GetSkillLineInfo then
    local header
    local ok, n = pcall(GetNumSkillLines)
    for i = 1, (ok and tonumber(n) or 0) do
      local ok2, name, isHeader = pcall(GetSkillLineInfo, i)
      if ok2 and name then
        if isHeader then header = name
        elseif name == skill then
          return header ~= nil and (header == _G.TRADE_SKILLS or header == _G.SECONDARY_SKILLS
            or header == "Professions" or header == "Secondary Skills")
        end
      end
    end
  end
  return A.ProfessionId(skill) ~= nil
end

-- Both local detection paths share the same persistent skill-ID milestone.
function A.ProfessionReached(id,rank)
  id=tonumber(id)
  local name=A.ProfessionName(id)
  if not name or rank~=A.PROF_MASTER or not BT.MyGuildCfg() or not BT.me then return false end
  local an=myAnn()
  an.prof=an.prof or {}
  local key=tostring(id)
  if an.prof[key] then return false end
  -- Migrate old name-keyed markers across supported languages.
  for alias,pid in pairs(PROF_IDS) do
    if pid==id then
      for old,value in pairs(an.prof) do
        if value and type(old)=="string" and old:lower()==alias then an.prof[key]=true;return false end
      end
    end
  end
  an.prof[key]=true
  A.AnnounceProfession(BT.me,name,rank,id)
  if broadcastAllowed() then
    BT.Comms.Broadcast("PM",name,rank,id)
    if BT.HasSisterGuild() then BT.Comms.Fleet("PM",name,rank,id) end
  end
  return true
end
local skillPattern, standingPattern
BT.On("CHAT_MSG_SKILL", function(_, msg)
  if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
  skillPattern = skillPattern or fmtPattern(_G.SKILL_RANK_UP or "Your skill in %s has increased to %d.")
  if not skillPattern then return end
  local skill,rank=msg:match(skillPattern)
  rank=tonumber(rank)
  if skill and RIDING_NAMES[skill:lower()] and (rank==75 or rank==150) then
    if BT.db and BT.me then recordRiding(rank==150 and "epic" or "basic",BT.db.seeded[BT.me]==true) end
    return
  end
  if not skill or rank~=A.PROF_MASTER or not isProfession(skill) then return end
  A.ProfessionReached(A.ProfessionId(skill),rank)
end)

BT.Comms.On("PM", function(sender, dist, gk, skill, rank, id)
  local guild, unverified
  if dist == "GUILD" then
    if not BT.roster[sender] then return end
  else
    guild, unverified = sisterGuildOf(dist)
    if not guild or A.CompanyMode() == "off" then return end
  end
  rank = tonumber(rank)
  if rank~=A.PROF_MASTER then return end
  -- the profession by its id (1.3.0-beta4), else by a name the addon knows;
  -- what is shown is the addon's own name for it
  id = tonumber(id)
  if not (id and PROF_ID_OK[id]) then id = A.ProfessionId(BT.Security.CleanText(skill, 40)) end
  local name = A.ProfessionName(id)
  if not name then return end
  if not BT.Security.Allow("prof_master", sender .. ":" .. id, 3600) then return end
  A.AnnounceProfession(sender, name, rank,id, guild, unverified)
end)

-- --- Exalted with a faction (the game's "You are now Exalted with X.") -------
function A.AnnounceExalted(who, faction)
  if not BT.MyGuildCfg() or not who or not faction then return end
  local self = BT.IsMe(who)
  A.Push({
    title = BT.L.alert_t_exalted,
    text = self and BT.Lf("alert_exalted_self", faction)
      or BT.Lf("alert_exalted", BT.PlayerTag(who), faction),
    sound = "exalted",
    theme = "EXALTED",
    kind = "exalted",
  })
end

BT.On("CHAT_MSG_COMBAT_FACTION_CHANGE", function(_, msg)
  if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
  standingPattern = standingPattern or fmtPattern(_G.FACTION_STANDING_CHANGED or "You are now %s with %s.")
  if not standingPattern then return end
  local standing,faction=msg:match(standingPattern)
  if not standing or standing ~= (_G.FACTION_STANDING_LABEL8 or "Exalted") or not BT.MyGuildCfg() then return end
  local an = myAnn()
  an.exalted = an.exalted or {}
  if an.exalted[faction] then return end
  an.exalted[faction] = true
  A.AnnounceExalted(BT.me, faction)
  if broadcastAllowed() then
    BT.Comms.Broadcast("XF", BT.Security.CleanText(faction, 50))
    toCompany("XF", BT.Security.CleanText(faction, 50))
  end
end)

-- Only names supplied by the local client's reputation API can appear in a
-- remote exalted banner. Unknown/undiscovered or differently localized names
-- are deliberately not displayed as authoritative free text.
local function knownFaction(name)
  local modern = C_Reputation and C_Reputation.GetNumFactions and C_Reputation.GetFactionDataByIndex
  local count = modern and C_Reputation.GetNumFactions or GetNumFactions
  if not count then return false end
  local ok,n = pcall(count)
  if not ok or type(n) ~= "number" then return false end
  for i=1,math.min(n,500) do
    if modern then
      local success,data = pcall(C_Reputation.GetFactionDataByIndex,i)
      if success and type(data)=="table" and data.name==name and (not data.isHeader or data.isHeaderWithRep) then return true end
    elseif GetFactionInfo then
      local success,nm,_,_,_,_,_,_,_,header,_,withRep = pcall(GetFactionInfo,i)
      if success and nm==name and (not header or withRep) then return true end
    end
  end
  return false
end

BT.Comms.On("XF", function(sender, dist, gk, faction)
  local g, unverified
  if dist ~= "GUILD" then g, unverified = sisterGuildOf(dist) end
  if dist ~= "GUILD" and not g then return end
  faction = BT.Security.CleanText(faction, 50)
  if not faction:match("^[%a\128-\255' %-,]+$") then return end      -- (a faction's name: letters, nothing else)
  if faction == "" or not BT.Security.Budget("exalted_sender:" .. sender, 3, 600)
    or not knownFaction(faction) or not BT.Security.Allow("exalted", sender .. ":" .. faction, 3600) then return end
  if g then
    companyAlert(g, { unverified = unverified and sender, title = BT.L.alert_t_exalted, text = BT.Lf("alert_exalted", BT.PlayerTag(sender), faction),
      sound = "exalted", theme = "EXALTED", kind = "exalted" })
    return
  end
  A.AnnounceExalted(sender, faction)
end)

-- --- Examples of each kind (Settings > Guild alerts > Show example) ----------
function A.Preview(kind)
  if kind=="discord" then
    A.Push({title=BT.L.alert_t_officer,text=BT.L.discord_sample})
    return
  end
  local cfg = BT.MyGuildCfg() or BT.Config.guilds.blacktide
  local sample = BT.PlayerTag("Krauss Elmheim", { class = "MAGE", level = 52 })
  local sampleNoLvl = BT.PlayerTag("Krauss Elmheim", { class = "MAGE", noLevel = true })
  local maxLvl = cfg.milestones.levels[#cfg.milestones.levels]
  if kind == "level" then
    local n = math.max(1, countAtLeast(maxLvl))
    A.Push({ title = BT.Lf("alert_t_ding", maxLvl),
      text = BT.Lf("alert_level", sampleNoLvl, maxLvl) .. "\n" .. BT.Lf("alert_count_max", n, memberNoun(cfg), maxLvl, cfg.displayName),
      sound = "level_max", theme = "MAX" })
  elseif kind == "gear" then
    -- (the banner in words, the chat line with a real item to click: Thunderfury)
    pushGear({ title = BT.L.alert_t_legendary, sound = "legendary", icon = itemIcon(19019) }, 19019, true)
  elseif kind == "ravager" then
    A.Push(A.RavagerBanner(sampleNoLvl))
  elseif kind == "milestone" then
    A.Push({ title = BT.L.alert_t_milestone, text = BT.Lf("alert_members", cfg.milestones.members[1] or 25), sound = "milestone" })
  elseif kind == "mount" then
    A.Push({ title = BT.L.alert_t_mount, text = BT.Lf("alert_epicmount", sample), sound = "mount" })
  elseif professionExamples[kind] or kind == "profession" then
    local id = professionExamples[kind] or professionExamples.crafting
    local _, titleKey = professionAlert(id)
    A.Push({ title = BT.L[titleKey], text = BT.Lf("alert_profession", sample, A.PROF_MASTER, A.ProfessionName(id)),
      sound = "profession", theme = "PROFESSION" })
  elseif kind == "exalted" then
    A.Push({ title = BT.L.alert_t_exalted, text = BT.Lf("alert_exalted", sample, BT.L.sample_faction),
      sound = "exalted", theme = "EXALTED" })
  elseif kind == "joined" then
    A.Push({ title = BT.L.alert_t_joined, text = BT.Lf("alert_joined", sample, cfg.displayName, math.max(1, BT.rosterCount or 0)),
      sound = "joined", theme = "JOIN" })
    local nm = math.max(1, BT.rosterCount or 0)
    A.Push({ title = BT.L.alert_t_joined_many,
      text = BT.Lf("alert_joined_many", 10, cfg.displayName, sample .. ", " .. sample .. ", " .. sample .. " " .. BT.Lf("alert_and_more", 7), nm),
      sound = "joined", theme = "JOIN" })
  elseif kind == "welcome" then
    A.Test()
  elseif kind == "help" and BT.HelpCall then
    BT.HelpCall.Preview()
  elseif kind == "boss" and BT.BossKills then
    BT.BossKills.Preview()
  elseif kind == "dadkp" then
    A.RaidSample(A.BalanceBanner(5,25))
  elseif kind == "streak" and BT.KillStreak then
    BT.KillStreak.Test()
  end
end

-- --- Previews (Settings): show the new announcements with sample data -------
function A.TestAnnouncements()
  local cfg = BT.MyGuildCfg() or BT.Config.guilds.blacktide
  local maxLvl = cfg.milestones.levels[#cfg.milestones.levels]
  local tag = BT.PlayerTag("Krauss Elmheim", { class = "MAGE", level = 52 })
  local tagNoLvl = BT.PlayerTag("Krauss Elmheim", { class = "MAGE", noLevel = true })
  local n = math.max(1, countAtLeast(maxLvl))
  -- an officer announcement, with its War Council verified-officer seal
  A.Push({ title = BT.L.alert_t_officer, text = BT.L.alert_test_officer, sound = "officer", verified = true })
  A.Push({
    title = BT.Lf("alert_t_level_max", n, maxLvl),
    text = BT.Lf("alert_level", tagNoLvl, maxLvl) .. "\n" ..
           BT.Lf("alert_count_max", n, memberNoun(cfg), maxLvl, cfg.displayName),
    sound = "level_max", theme = "MAX",
  })
  A.Push({
    title = BT.L.alert_t_joined,
    text = BT.Lf("alert_joined", tag, cfg.displayName, math.max(1, BT.rosterCount or 0)),
    sound = "joined", theme = "JOIN",
  })
  A.Push({
    title = BT.L.alert_t_profession,
    text = BT.Lf("alert_profession", tag, A.PROF_MASTER, BT.L.prof_164),
    sound = "profession", theme = "PROFESSION",
  })
end

-- the buttons / commands that show example banners (see A.Push: capped)
A.Test = A.AsTest(A.Test)
A.Preview = A.AsTest(A.Preview)
A.TestAnnouncements = A.AsTest(A.TestAnnouncements)

-- banner size: the old Small / Medium / Large choice becomes 80 / 100 / 125 %, once
BT.On("PLAYER_LOGIN", function()
  if BT.db and not BT.db.alertScale then
    BT.db.alertScale = ({ 80, 100, 125 })[BT.db.alertSize or 2] or 100
  end
end)

-- Banner size (Rigging, and the edit panel while the banner is unlocked):
--   height % = the banner's overall size (icon, letters, height) - its scale
--   width  % = its width alone (the frame is made wider / narrower under that scale)
-- A change shows on the banner that is on screen now.
function A.ApplySize(boss)
  if not f then return end
  local hp = math.max(50, math.min(150, tonumber(BT.db.alertScale) or 100))
  local wp = math.max(50, math.min(200, tonumber(BT.db.alertWidth) or 100))
  if boss==true and BT.db.bossCompact then hp=hp*.8; wp=wp*.85 end
  f:SetScale(hp / 100)
  curW = W * wp / hp
  f:SetWidth(curW)
  if f.textFrame then f.textFrame:SetWidth(curW - 150) end
  if f.title then f.title:SetWidth(curW - 170) end
  if f.text then f.text:SetWidth(curW - 190); f.bulletin:SetWidth(curW - 190) end
  if A.edit and A.edit:IsShown() then A.edit.sync() end
end
A.ApplyScale = A.ApplySize          -- (older name)

-- The edit panel under the unlocked banner: width and height sliders and Done.
function buildEdit()
  local UI, L = BT.UI, BT.L
  local e = CreateFrame("Frame", "BlacktideBannerEdit", UIParent, "BackdropTemplate")
  e:SetSize(300, 104)
  e:SetFrameStrata("DIALOG")
  e:SetBackdrop(UI.EdgeBackdrop())
  e:SetBackdropColor(unpack(UI.colors.panel))
  e:SetBackdropBorderColor(unpack(UI.colors.border))
  local function row(y, key, min, max)
    local label = e:CreateFontString(nil, "OVERLAY", BT.Font("GameFontNormalSmall"))
    label:SetPoint("TOPLEFT", 12, y)
    local value = e:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlightSmall"))
    value:SetPoint("TOPRIGHT", -12, y)
    local s = UI.Slider(e, 276, min, max, 5, function(v)
      BT.db[key] = v
      value:SetText(v .. "%")
      A.ApplySize()
    end)
    s:SetPoint("TOPLEFT", 12, y - 14)
    return { label = label, value = value, slider = s, key = key, default = 100 }
  end
  e.rows = { row(-8, "alertWidth", 50, 200), row(-46, "alertScale", 50, 150) }
  local done = UI.Button(e, 70, 20, nil, function() A.SetUnlocked(false) end)
  done:SetPoint("BOTTOMRIGHT", -8, 6)
  e.done = done
  local reset = UI.Button(e, 112, 20, nil, function()
    BT.db.alertPos, BT.db.alertPoint = 1, nil
    BT.db.alertWidth, BT.db.alertScale = 100, 100
    place()
    e.sync()
  end)
  reset:SetPoint("BOTTOMLEFT", 8, 6)
  function e.sync()
    e.rows[1].label:SetText(L.opt_alert_width)
    e.rows[2].label:SetText(L.opt_alert_height)
    done:SetLabel(L.alert_edit_done)
    reset:SetLabel(L.alert_edit_reset)
    for _, r in ipairs(e.rows) do
      local v = tonumber(BT.db[r.key]) or r.default
      r.slider:SetQuiet(v)
      r.value:SetText(v .. "%")
    end
  end
  e:Hide()
  A.edit = e
  return e
end

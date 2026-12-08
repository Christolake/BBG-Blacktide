local ADDON, BT = ...
-- Local presentation registry. Skins never change permissions, network data,
-- guild identity, or gamepad actions. Selection takes effect on /reload.
local S = { DEFAULT = "blacktide", profiles = {}, order = {} }
BT.Skins = S
local function hex(h, a)
  return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255, a }
end
local blacktide = {
  bg = hex("0b0a0e", 0.97),          -- the ground (site --bg)
  panel = hex("15131c", 0.95),       -- panels and cards (--panel)
  field = hex("0e0c13", 1),          -- edit boxes, check boxes
  border = hex("3a3444", 1),         -- edges (--rule)
  borderDim = hex("2a2533", 1),
  accent = hex("e3d8c4"),            -- bone: titles, headings (--gold on the site)
  text = hex("ddd6cc"),              -- running text (--text)
  dim = hex("978f9a"),               -- muted text (--muted)
  sel = hex("1c1925", 1),            -- site-selected row; blood red left edge
  hover = { 1, 1, 1, 0.05 },
  btn = hex("1c1925", 1),            -- buttons (--panel-2)
  btnHover = hex("262230", 1),
  btnActive = hex("b3141a", 1),      -- a pressed / chosen button: the accent
  plaque = hex("1f1b28", 1),         -- the window's title strip
  tint = hex("0b0a0e", 1),           -- the window's flat background
  head = hex("1c1925", 0.9),         -- list headings
  thumb = hex("6c625c", 0.9),        -- scroll thumbs
  tabOn = hex("1c1925", 1), tabOnBorder = hex("b3141a", 1),
  tabOff = hex("110f16", 1), tabOffBorder = hex("3a3444", 1),
  edge = hex("b3141a"),              -- banner lines / glow: the accent
  blood = hex("b3141a"),             -- the accent itself
  bloodText = hex("d8423f"),         -- the accent where it is read as text
  focus = hex("e3d8c4", 1),          -- the controller's focus outline
}
local horde = {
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
  field = { .02, .012, .012, .9 },
  blood = { .85, .16, .14 }, bloodText = { 1, .4, .3 },
  focus = { 1, .82, .2, 1 },
}

local active, activeFonts
local function copy(t)
  if type(t) ~= "table" then return t end
  local out = {}
  for k,v in pairs(t) do out[k] = copy(v) end
  return out
end
-- Register trusted, locally installed data before ADDON_LOADED.
-- A profile inherits all unspecified presentation fields from Blacktide.
function S.Register(id, profile)
  assert(not active, "skins must register before addon initialization")
  assert(type(id)=="string" and id:match("^[a-z][a-z0-9_-]*$") and #id <= 40, "invalid skin id")
  assert(type(profile)=="table" and type(profile.name)=="string" and not S.profiles[id], "invalid or duplicate skin")
  local base = S.profiles[profile.base or S.DEFAULT]
  if profile.base then assert(base, "unknown base skin") end
  local p = base and copy(base) or {}
  for k,v in pairs(profile) do
    if k=="palette" and p.palette then
      for key,color in pairs(v) do p.palette[key]=copy(color) end
    else p[k]=copy(v) end
  end
  p.id=id
  p.base=nil
  assert(p.chrome=="flat" or p.chrome=="classic", "unknown window chrome")
  assert(p.navigation=="horizontal" or p.navigation=="vertical", "unknown tab navigation")
  assert(p.colorMode=="fixed" or p.colorMode=="accent" or p.colorMode=="tabard", "unknown color mode")
  assert(p.councilLayout=="list" or p.councilLayout=="grid", "unknown council layout")
  assert(p.roleIcons=="minimal" or p.roleIcons=="illustrated", "unknown role icons")
  if id ~= S.DEFAULT and p.fontPack == "blacktide" then p.fontPack = "fallback" end
  assert(p.fontPack=="game" or p.fontPack=="blacktide" or p.fontPack=="fallback", "unknown font pack")
  assert(type(p.palette)=="table", "missing palette")
  assert(type(p.artFallback)=="string" and p.artFallback:match("^%x%x%x%x%x%x$"), "invalid accent fallback")
  if p.chrome=="classic" then
    for _,key in ipairs({"windowBackground","windowBorder","headerTexture","widgetBorder"}) do
      assert(type(p[key])=="string" and p[key]~="", "missing texture: "..key)
    end
  end
  assert(type(p.heatmap)=="table" and #p.heatmap==6, "invalid heatmap")
  assert(type(p.cardScale)=="number" and p.cardScale>=0 and p.cardScale<=.03, "invalid card scale")
  assert(type(p.cardLift)=="number" and p.cardLift>=0 and p.cardLift<=4, "invalid card lift")
  assert(type(p.cardSeconds)=="number" and p.cardSeconds>=.05 and p.cardSeconds<=1, "invalid card duration")
  for key in pairs(blacktide) do
    local c=p.palette[key]
    assert(type(c)=="table" and #c>=3 and #c<=4, "invalid palette entry: "..key)
    for i=1,#c do assert(type(c[i])=="number" and c[i]>=0 and c[i]<=1, "invalid color: "..key) end
  end
  S.profiles[id]=p
  S.order[#S.order+1]=id
end
S.Register("blacktide", {
  name="Blacktide", chrome="flat", navigation="horizontal", colorMode="fixed", councilLayout="list", roleIcons="minimal", fontPack="blacktide",
  palette=blacktide, artFallback="b3141a", boneBanner=true, heatmapLegend="fi_scale", cardScale=.03, cardLift=4, cardSeconds=.15,
  heatmap={{.055,.047,.075},{.165,.145,.200},{.227,.204,.267},{.424,.384,.361},{.659,.612,.533},{.890,.847,.769}},
})
S.Register("horde", {
  name="Horde", chrome="classic", navigation="vertical", colorMode="tabard", councilLayout="grid", roleIcons="illustrated", fontPack="fallback",
  palette=horde, artFallback="a65c4e", boneBanner=false, heatmapLegend="fi_scale_horde",
  windowBackground="Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
  windowBorder="Interface\\DialogFrame\\UI-DialogBox-Border",
  headerTexture="Interface\\DialogFrame\\UI-DialogBox-Header",
  widgetBorder="Interface\\Tooltips\\UI-Tooltip-Border",
  heatmap={{.16,.17,.19},{.20,.30,.30},{.22,.43,.38},{.32,.57,.43},{.59,.72,.42},{.85,.67,.32}},
})
function S.Resolve(id) return S.profiles[id] or S.profiles[S.DEFAULT] end
function S.Current() return active or S.Resolve(S.DEFAULT) end
function S.Ids() return copy(S.order) end
function S.Name(id) return S.Resolve(id).name end
function S.Activate(db)
  -- Horde selections made by the old Settings picker fall back to Blacktide.
  if db and db.skin == "horde" and db.hordeSkinOptIn ~= true then
    db.skin = S.DEFAULT
  end
  active=S.Resolve(db and db.skin)
  if db then db.skin=active.id end
  if db and db.fonts == "blacktide" then db.fonts = "auto" end
  activeFonts=db and db.fonts=="game" and "game" or active.fontPack
  return active
end
function S.FontPack() return activeFonts or S.Current().fontPack end
function S.Palette() return copy(S.Current().palette) end

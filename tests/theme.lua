-- The website's skin (bbgblacktide.com): fixed neutrals, one accent, the
-- bundled fonts and their fallbacks, and chat colours from the same palette.
local function near(a, b) return math.abs(a - b) < 0.0001 end
local function isHex(c, h)
  return near(c[1], tonumber(h:sub(1, 2), 16) / 255) and near(c[2], tonumber(h:sub(3, 4), 16) / 255)
     and near(c[3], tonumber(h:sub(5, 6), 16) / 255)
end
local noop = function() end

-- ---------------------------------------------------------------- fonts
local made, setOK = {}, true
local oldCreate, oldLocale = CreateFont, GetLocale
CreateFont = function(name)
  local f = { name = name }
  function f:SetFont(path, size) self.path, self.size = path, size; return setOK end
  function f:SetTextColor(...) self.color = { ... } end
  function f:SetShadowOffset() end
  function f:SetShadowColor() end
  made[name] = f
  _G[name] = f
  return f
end
GetLocale = function() return "enUS" end
local B = { db = {} }
assert(loadfile("Fonts.lua"))("Blacktide", B)
assert(B.Font("GameFontHighlight") == "BlacktideFontBody", "text takes EB Garamond")
assert(B.Font("GameFontNormalLarge") == "BlacktideFontTitle", "titles take Cinzel")
assert(made.BlacktideFontTitle.path:match("Media\\fonts\\Cinzel%-Bold%.ttf$"))
assert(made.BlacktideFontBody.path:match("Media\\fonts\\EBGaramond%-Regular%.ttf$"))
assert(isHex(made.BlacktideFontTitle.color, "e3d8c4"), "titles are bone")
assert(B.Font("ChatFontNormal") == "ChatFontNormal", "fonts outside the map stay the game's")
B.db.fonts = "game"
assert(B.Font("GameFontHighlight") == "GameFontHighlight", "the player may keep the game's fonts")
assert(B.FontFile("title", "Fonts\\MORPHEUS.TTF") == "Fonts\\MORPHEUS.TTF")
B.db.fonts = nil
assert(B.FontFile("title", "x"):match("Cinzel%-Bold%.ttf$"))
GetLocale = function() return "koKR" end
assert(B.Font("GameFontHighlight") == "GameFontHighlight", "Korean clients keep the game's fonts")
GetLocale = function() return "enUS" end
-- a font file the client cannot read: the game's font, never blank text
setOK = false
local B2 = { db = {} }
for k in pairs(made) do _G[k] = nil end
assert(loadfile("Fonts.lua"))("Blacktide", B2)
assert(B2.Font("GameFontHighlightSmall") == "GameFontHighlightSmall", "unreadable font falls back")
for k in pairs(made) do _G[k] = nil end
CreateFont, GetLocale = oldCreate, oldLocale

-- the fonts and their licences ship with the addon
for _, f in ipairs({ "Cinzel-Bold.ttf", "Cinzel-SemiBold.ttf", "EBGaramond-Regular.ttf", "EBGaramond-Medium.ttf",
                     "EBGaramond-Italic.ttf", "OFL-Cinzel.txt", "OFL-EBGaramond.txt" }) do
  local h = assert(io.open("Media/fonts/" .. f, "rb"), "missing Media/fonts/" .. f)
  local head = h:read(4); h:close()
  if f:match("%.ttf$") then assert(head == "\0\1\0\0", f .. " is a TrueType font") end
end

-- ---------------------------------------------------------------- palette
local frameMT = { __index = function() return noop end }
local oldFrame, oldParent = CreateFrame, UIParent
CreateFrame = function() return setmetatable({}, frameMT) end
UIParent = setmetatable({}, frameMT)
local chosen
local T = { db = {}, L = {}, On = noop, After = noop, Font = function(n) return n end, FontFile = function(_, f) return f end,
            Network = { OwnColorChoice = function() return chosen end, OwnColor = function() return chosen end } }
assert(loadfile("Skins.lua"))("Blacktide", T)
T.Skins.Register("forsaken_test", {base="horde",name="Forsaken test",palette={accent={.7,.9,.5}},cardLift=3})
assert(#T.Skins.Ids()==3 and T.Skins.Resolve("forsaken_test").chrome=="classic")
assert(T.Skins.Resolve("blacktide").navigation=="horizontal" and T.Skins.Resolve("horde").navigation=="vertical")
assert(T.Skins.Resolve("forsaken_test").navigation=="vertical", "new skins inherit navigation")
assert(T.Skins.Resolve("forsaken_test").palette.accent[2]==.9 and T.Skins.Resolve("horde").palette.accent[2]~=.9)
assert(loadfile("UI.lua"))("Blacktide", T)
local C = T.UI.colors
local fixed = { bg = "0b0a0e", panel = "15131c", border = "3a3444", accent = "e3d8c4", text = "ddd6cc", dim = "978f9a",
                btn = "1c1925", tabOff = "110f16", tabOffBorder = "3a3444" }
local function neutrals()
  for k, h in pairs(fixed) do assert(isHex(C[k], h), "fixed website colour: " .. k) end
end
neutrals()
assert(isHex(C.blood, "b3141a") and isHex(C.edge, "b3141a") and isHex(C.btnActive, "b3141a"), "blood red by default")

-- the officers choose Tidesage: only the accent follows
chosen = "48c7ad"
T.UI.RefreshTheme()
neutrals()
for _, k in ipairs({ "blood", "edge", "sel", "btnActive", "tabOnBorder" }) do
  assert(not isHex(C[k], "b3141a"), k .. " follows the chosen colour")
end
assert(C.blood[2] > C.blood[1], "the accent is Tidesage")
local r, g, b = T.UI.ArtAccent()
assert(near(r, 0x48 / 255) and near(g, 0xc7 / 255) and near(b, 0xad / 255), "art takes the raw chosen colour")
assert(T.db.theme and T.db.theme.accent, "the accent is saved for the next login")
-- an unreadable choice, or none: blood red again
chosen = "nonsense"
T.UI.RefreshTheme()
assert(isHex(C.blood, "b3141a"))
chosen = nil
T.UI.RefreshTheme()
assert(isHex(C.blood, "b3141a"))
r, g, b = T.UI.ArtAccent()
assert(near(r, 0xb3 / 255) and near(g, 0x14 / 255))
-- an accent read as text is lifted so it reads on the dark ground
local l = 0.3 * C.bloodText[1] + 0.59 * C.bloodText[2] + 0.11 * C.bloodText[3]
assert(l > 0.3, "accent text is readable")
-- a very dark chosen colour is lifted for the window marks
T.UI.ApplyTheme(nil, { 0.01, 0.01, 0.02 })
assert(0.3 * C.blood[1] + 0.59 * C.blood[2] + 0.11 * C.blood[3] >= 0.119)
T.UI.ApplyTheme(nil, nil)
-- edges are one fine line
local e = T.UI.EdgeBackdrop()
assert(e.edgeFile == T.UI.WHITE and e.edgeSize <= 1 and e.bgFile == T.UI.WHITE)
assert(T.UI.TabardAvailable, "tabard support is available to Horde")
assert(T.Skins.Current().id=="blacktide")
T.db.skin="horde"
assert(T.Skins.Current().id=="blacktide","settings do not change a live window before reload")
T.Skins.Activate(T.db); T.UI.InitSkin()
assert(T.Skins.Current().id=="horde" and T.Skins.FontPack()=="game")
assert(T.UI.EdgeBackdrop().edgeFile:match("UI%-Tooltip%-Border$"))
chosen="48c7ad"; T.UI.RefreshTheme()
assert(not isHex(C.bg,"0b0a0e") and C.border[2]>C.border[1])
assert(isHex({T.UI.ArtAccent()},"48c7ad"))
T.db.skin="invalid"; T.Skins.Activate(T.db); T.UI.InitSkin()
assert(T.db.skin=="blacktide" and T.Skins.Current().id=="blacktide")
T.db.skin="horde"; T.db.fonts="blacktide"; T.Skins.Activate(T.db)
assert(T.Skins.FontPack()=="blacktide")
T.db.skin="blacktide"; T.db.fonts="game"; T.Skins.Activate(T.db); T.UI.InitSkin()
assert(T.Skins.FontPack()=="game")
T.db.fonts="auto"; T.Skins.Activate(T.db); T.UI.InitSkin()
assert(T.Skins.FontPack()=="blacktide")
neutrals()
CreateFrame, UIParent = oldFrame, oldParent

-- ---------------------------------------------------------------- chat colours
-- Every chat colour comes from the website's palette. Kept apart: white names
-- (no class), the game's item and quest links, and the medals' metals.
local allowed = { e3d8c4 = 1, d8423f = 1, ["978f9a"] = 1, ["6fae8f"] = 1, ddd6cc = 1, b89a62 = 1, ["6f9bd8"] = 1,
                  ffffff = 1, ff8000 = 1, ["71d5ff"] = 1, ffff00 = 1 }
local p = io.popen("ls *.lua")
for file in p:lines() do
  local n = 0
  for line in io.lines(file) do
    n = n + 1
    if not line:find("local medal", 1, true) then
      for h in line:gmatch("|c[fF][fF](%x%x%x%x%x%x)") do
        assert(allowed[h:lower()], file .. ":" .. n .. " uses chat colour " .. h .. " outside the website's palette")
      end
    end
  end
end
p:close()
local toc = assert(io.open("Blacktide.toc")):read("*a")
assert(toc:find("|cffe3d8c4BBG Guilds|r |cffd8423fBlacktide|r", 1, true), "addon list title in bone and blood")
assert(toc:find("\nFonts.lua\n", 1, true) and toc:find("\nFonts.lua\n", 1, true) < toc:find("\nUI.lua\n", 1, true), "fonts load before the UI")

-- ---------------------------------------------------------------- words
local lang = {}
for _, f in ipairs({ "Locale.lua", "Locale_frCA.lua", "Locale_ptBR.lua" }) do
  lang[f] = assert(io.open(f, "rb")):read("*a")
end
for _, key in ipairs({ "opt_fonts", "fonts_blacktide", "fonts_game", "fonts_reload" }) do
  local _, inMain = lang["Locale.lua"]:gsub("\n%s*" .. key .. " = ", "")
  assert(inMain == 2, key .. " in English and Spanish")
  assert(lang["Locale_frCA.lua"]:find("\n%s*" .. key .. " = "), key .. " in French")
  assert(lang["Locale_ptBR.lua"]:find("\n%s*" .. key .. " = "), key .. " in Portuguese")
end
assert(lang["Locale.lua"]:find("Grey to bone",1,true) and lang["Locale.lua"]:find("Green to gold",1,true), "each skin has the matching heatmap legend")

print("Website skin: fixed neutrals, one accent, fonts and fallbacks, chat palette and words OK")

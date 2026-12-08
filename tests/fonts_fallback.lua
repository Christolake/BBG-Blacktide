-- Fonts: the fallback pack (Goodmountain / Marcellus SC / Marcellus) for skins
-- other than Blacktide; the Blacktide skin keeps Cinzel and EB Garamond.
local oldCreate, oldLocale = CreateFont, GetLocale
local made, unreadable = {}, {}
CreateFont = function(name)
  local f = { name = name }
  function f:SetFont(path, size)
    if unreadable[path:match("[^\\]+$")] then return false end
    self.path, self.size = path, size
    return true
  end
  function f:SetTextColor() end
  function f:SetShadowOffset() end
  function f:SetShadowColor() end
  made[name] = f
  _G[name] = f
  return f
end
GetLocale = function() return "enUS" end
local function clean() for k in pairs(made) do _G[k] = nil end; made = {} end

local packNow = "fallback"
local B = { db = {}, Skins = { FontPack = function() return packNow end } }
assert(loadfile("Fonts.lua"))("Blacktide", B)

-- another skin: Goodmountain for big titles, Marcellus SC for headings, Marcellus for text
assert(B.FontPackInUse() == "fallback", "a skin with its own pack uses the fallback fonts")
assert(B.Font("GameFontNormalLarge") == "BlacktideFontTitleAlt")
assert(made.BlacktideFontTitleAlt.path:match("Goodmountain%-Regular%.otf$"), "big titles take Goodmountain")
assert(B.Font("GameFontNormal") == "BlacktideFontHeadingAlt")
assert(made.BlacktideFontHeadingAlt.path:match("MarcellusSC%-Regular%.ttf$"), "headings take Marcellus SC")
assert(B.Font("GameFontHighlight") == "BlacktideFontBodyAlt")
assert(made.BlacktideFontBodyAlt.path:match("\\Marcellus%-Regular%.ttf$"), "text takes Marcellus")
assert(B.FontFile("title", "x"):match("Goodmountain%-Regular%.otf$"))

-- the Blacktide skin keeps its own pair, on separate font objects
packNow = "blacktide"
assert(B.Font("GameFontNormalLarge") == "BlacktideFontTitle")
assert(made.BlacktideFontTitle.path:match("Cinzel%-Bold%.ttf$"), "the Blacktide skin keeps Cinzel")
assert(made.BlacktideFontTitleAlt.path:match("Goodmountain"), "switching skin doesn't change the other pack's objects")
assert(B.FontFile("heading", "x"):match("Cinzel%-SemiBold%.ttf$"))

-- the game's fonts stay the game's
packNow = "game"
assert(B.Font("GameFontHighlight") == "GameFontHighlight")
assert(B.FontFile("title", "Fonts\\MORPHEUS.TTF") == "Fonts\\MORPHEUS.TTF")
GetLocale = function() return "koKR" end
packNow = "fallback"
assert(B.Font("GameFontHighlight") == "GameFontHighlight", "Korean clients keep the game's fonts")
GetLocale = function() return "enUS" end

-- Goodmountain missing (not packaged): titles fall back to Marcellus SC; nothing readable: the game's font
clean()
unreadable["Goodmountain-Regular.otf"] = true
local B2 = { db = {}, Skins = { FontPack = function() return "fallback" end } }
assert(loadfile("Fonts.lua"))("Blacktide", B2)
assert(B2.Font("GameFontNormalLarge") == "BlacktideFontTitleAlt")
assert(made.BlacktideFontTitleAlt.path:match("MarcellusSC%-Regular%.ttf$"), "no Goodmountain: Marcellus SC")
assert(B2.FontFile("title", "x"):match("MarcellusSC%-Regular%.ttf$"), "direct faces skip an unreadable file")
clean()
unreadable["Cinzel-Bold.ttf"] = true
unreadable["EBGaramond-Regular.ttf"] = true
packNow = "blacktide"
local B4 = { db = {}, Skins = { FontPack = function() return "blacktide" end } }
assert(loadfile("Fonts.lua"))("Blacktide", B4)
assert(B4.Font("GameFontNormalLarge") == "BlacktideFontTitle")
assert(made.BlacktideFontTitle.path:match("MarcellusSC%-Regular%.ttf$"), "Blacktide tries the alternate display faces")
assert(B4.FontFile("body", "x"):match("Marcellus%-Regular%.ttf$"), "Blacktide body falls back to Marcellus")
clean()
unreadable["Marcellus-Regular.ttf"] = true
local B3 = { db = {}, Skins = { FontPack = function() return "fallback" end } }
assert(loadfile("Fonts.lua"))("Blacktide", B3)
assert(B3.Font("GameFontHighlight") == "GameFontHighlight", "an unreadable face: the game's font, never blank text")
assert(B3.FontFile("body", "Fonts\\FRIZQT__.TTF") == "Fonts\\FRIZQT__.TTF")
clean()
CreateFont, GetLocale = oldCreate, oldLocale

-- the fonts and their licences are in the repository
for _, f in ipairs({ "Marcellus-Regular.ttf", "MarcellusSC-Regular.ttf", "OFL-Marcellus.txt", "OFL-MarcellusSC.txt",
                     "Goodmountain/Goodmountain-Regular.otf", "Goodmountain/LICENSE.md" }) do
  local h = assert(io.open("Media/fonts/" .. f, "rb"), "missing Media/fonts/" .. f)
  local head = h:read(4); h:close()
  if f:match("%.ttf$") then assert(head == "\0\1\0\0", f .. " is a TrueType font") end
  if f:match("%.otf$") then assert(head == "OTTO", f .. " is an OpenType font") end
end
print("ok fonts fallback")

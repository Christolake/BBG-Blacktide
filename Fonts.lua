local ADDON, BT = ...

-- ============================================================================
--  Fonts: the guild website's pair (bbgblacktide.com)
--  Cinzel for titles and headings, EB Garamond for text. Both ship in
--  Media/fonts under the SIL Open Font License (the licence files sit beside
--  them). Never change the game's own font objects (GameFontNormal...): that
--  would restyle the whole game UI. The addon asks BT.Font(name) instead,
--  which hands back one of the font objects below, or the game's own when the
--  player chose the game's fonts (Settings), or when the client's language
--  needs letters these fonts lack.
-- ============================================================================
local DIR = "Interface\\AddOns\\" .. ADDON .. "\\Media\\fonts\\"
BT.FontFiles = {
  title   = DIR .. "Cinzel-Bold.ttf",
  heading = DIR .. "Cinzel-SemiBold.ttf",
  body    = DIR .. "EBGaramond-Regular.ttf",
  medium  = DIR .. "EBGaramond-Medium.ttf",
  italic  = DIR .. "EBGaramond-Italic.ttf",
}

-- colours (bone, text, muted) match UI.lua's palette
local function hex(h) return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 } end
local BONE, TEXT, MUTED = hex("e3d8c4"), hex("ddd6cc"), hex("978f9a")

-- game font -> { object name, file, size, colour }. EB Garamond is drawn
-- smaller than the game's font at the same size, so its sizes run larger.
local MAP = {
  GameFontNormalLarge    = { "BlacktideFontTitle",      "title",   15, BONE },
  GameFontNormal         = { "BlacktideFontHeading",    "heading", 12, BONE },
  GameFontNormalSmall    = { "BlacktideFontLabel",      "medium",  13, BONE },
  GameFontHighlightLarge = { "BlacktideFontBodyLarge",  "body",    17, TEXT },
  GameFontHighlight      = { "BlacktideFontBody",       "body",    15, TEXT },
  GameFontHighlightSmall = { "BlacktideFontBodySmall",  "body",    13, TEXT },
  GameFontDisable        = { "BlacktideFontMuted",      "body",    15, MUTED },
  GameFontDisableSmall   = { "BlacktideFontMutedSmall", "body",    13, MUTED },
}
BT.FontMap = MAP

-- Korean and Chinese clients (and Russian, for Cyrillic names) keep the game's
-- fonts: Cinzel has no such letters.
local NEEDS_GAME = { koKR = true, zhCN = true, zhTW = true, ruRU = true }

local made = {}
local function make(name, def)
  if made[name] ~= nil then return made[name] end
  local ok = false
  if CreateFont then
    local f = _G[def[1]] or CreateFont(def[1])
    -- start from the game's font, then swap the face: if the file cannot be
    -- read the object keeps the game's face and nothing is drawn blank
    local base = _G[name]
    if base and f.CopyFontObject then f:CopyFontObject(base) end
    ok = f.SetFont and f:SetFont(BT.FontFiles[def[2]], def[3], "") and true or false
    if f.SetTextColor then f:SetTextColor(def[4][1], def[4][2], def[4][3]) end
    if f.SetShadowOffset then f:SetShadowOffset(1, -1) end
    if f.SetShadowColor then f:SetShadowColor(0, 0, 0, 0.9) end
  end
  made[name] = ok
  return ok
end

function BT.GameFonts()
  local loc = GetLocale and GetLocale() or "enUS"
  if NEEDS_GAME[loc] then return true end
  if BT.Skins then return BT.Skins.FontPack() == "game" end
  return BT.db ~= nil and BT.db.fonts == "game"
end

-- BT.Font("GameFontHighlight") -> "BlacktideFontBody" (or the game's name)
function BT.Font(name)
  local def = MAP[name]
  if not def or BT.GameFonts() then return name end
  if make(name, def) then return def[1] end
  return name
end

-- A font file for code that sets a face directly (banners, posters):
-- BT.FontFile("title") or the fallback the caller gives.
function BT.FontFile(kind, fallback)
  if BT.GameFonts() then return fallback end
  return BT.FontFiles[kind] or fallback
end

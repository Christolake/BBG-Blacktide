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
--
--  Font packs: "blacktide" (above: the Blacktide skin), "game" (the game's
--  own), and "fallback" for other skins and missing Blacktide faces: Goodmountain for big titles,
--  Marcellus SC for headings inside a window, Marcellus for text. A face the
--  client can't read is skipped (Goodmountain falls back to Marcellus SC),
--  and the game's font is the last resort - never blank text.
-- ============================================================================
local DIR = "Interface\\AddOns\\" .. ADDON .. "\\Media\\fonts\\"
BT.FontFiles = {
  title   = DIR .. "Cinzel-Bold.ttf",
  heading = DIR .. "Cinzel-SemiBold.ttf",
  body    = DIR .. "EBGaramond-Regular.ttf",
  medium  = DIR .. "EBGaramond-Medium.ttf",
  italic  = DIR .. "EBGaramond-Italic.ttf",
}
-- each kind: the faces to try, in order
local FALLBACK = {
  title   = { DIR .. "Goodmountain\\Goodmountain-Regular.otf", DIR .. "MarcellusSC-Regular.ttf" },
  heading = { DIR .. "MarcellusSC-Regular.ttf" },
  body    = { DIR .. "Marcellus-Regular.ttf" },
  medium  = { DIR .. "Marcellus-Regular.ttf" },
  italic  = { DIR .. "Marcellus-Regular.ttf" },
}
BT.FallbackFontFiles = FALLBACK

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
-- the fallback pack's sizes (Marcellus is drawn larger than EB Garamond)
local FALLBACK_SIZE = {
  GameFontNormalLarge = 17, GameFontNormal = 12, GameFontNormalSmall = 11,
  GameFontHighlightLarge = 15, GameFontHighlight = 13, GameFontHighlightSmall = 11,
  GameFontDisable = 13, GameFontDisableSmall = 11,
}

-- Korean and Chinese clients (and Russian, for Cyrillic names) keep the game's
-- fonts: Cinzel has no such letters.
local NEEDS_GAME = { koKR = true, zhCN = true, zhTW = true, ruRU = true }

-- the pack in use: "game", "blacktide" or "fallback" (any other skin's pack)
local function pack()
  local loc = GetLocale and GetLocale() or "enUS"
  if NEEDS_GAME[loc] then return "game" end
  local p
  if BT.Skins then p = BT.Skins.FontPack()
  else p = (BT.db ~= nil and BT.db.fonts == "game") and "game" or "blacktide" end
  if p == "game" or p == "blacktide" then return p end
  return "fallback"
end
BT.FontPackInUse = pack

-- the faces of a kind in a pack, in the order to try them
local function faces(p, kind)
  local fallback = FALLBACK[kind] or {}
  if p ~= "blacktide" or not BT.FontFiles[kind] then return fallback end
  local files = { BT.FontFiles[kind] }
  for _, path in ipairs(fallback) do files[#files + 1] = path end
  return files
end

local made = {}
local function make(name, def, p)
  local key = p .. ":" .. name
  if made[key] ~= nil then return made[key] end
  local ok = false
  local objName = (p == "fallback") and (def[1] .. "Alt") or def[1]
  if CreateFont then
    local f = _G[objName] or CreateFont(objName)
    -- start from the game's font, then swap the face: if the file cannot be
    -- read the object keeps the game's face and nothing is drawn blank
    local base = _G[name]
    if base and f.CopyFontObject then f:CopyFontObject(base) end
    for _, file in ipairs(faces(p, def[2])) do
      local size = file == BT.FontFiles[def[2]] and def[3] or (FALLBACK_SIZE[name] or def[3])
      if f.SetFont and f:SetFont(file, size, "") then ok = true break end
    end
    if f.SetTextColor then f:SetTextColor(def[4][1], def[4][2], def[4][3]) end
    if f.SetShadowOffset then f:SetShadowOffset(1, -1) end
    if f.SetShadowColor then f:SetShadowColor(0, 0, 0, 0.9) end
  end
  made[key] = ok and objName or false
  return made[key]
end

function BT.GameFonts() return pack() == "game" end

-- BT.Font("GameFontHighlight") -> "BlacktideFontBody" (or the game's name)
function BT.Font(name)
  local def = MAP[name]
  local p = pack()
  if not def or p == "game" then return name end
  return make(name, def, p) or name
end

-- the first face of a kind this client can read (tried once, on a hidden font object)
local readable = {}
local function canRead(file)
  if readable[file] == nil then
    local ok = false
    if CreateFont then
      local probe = _G.BlacktideFontProbe or CreateFont("BlacktideFontProbe")
      ok = (probe and probe.SetFont and probe:SetFont(file, 12, "")) and true or false
    end
    readable[file] = ok
  end
  return readable[file]
end

-- A font file for code that sets a face directly (banners, posters):
-- BT.FontFile("title") or the fallback the caller gives.
function BT.FontFile(kind, fallback)
  local p = pack()
  if p == "game" then return fallback end
  for _, file in ipairs(faces(p, kind)) do
    if canRead(file) then return file end
  end
  return fallback
end

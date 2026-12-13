local ADDON, BT = ...

-- ============================================================================
--  Guild tag on friendly nameplates
--
--      [emblem] Jaina Proudmoore
--               <Blacktide>
--
--  For players of my guild and of every allied guild (and guilds listed in
--  Config.guilds). The guild name uses its community color (the one our
--  officers picked; my own guild uses its theme color) and a small tabard
--  emblem sits beside the name. Works with "names only" plates and with full
--  plates.
--
--  Emblem, first that works:
--    1. the game draws that player's own tabard (SetSmallGuildTabardTextures)
--    2. the tabard the guild shares on the community channel (CH hello)
--    3. the guild logo from Config.guilds
--  Inside dungeons / raids the game locks friendly nameplates: nothing there.
-- ============================================================================
local P = {}
BT.Plates = P

-- Shared bounds for the live plates and the settings sample.
P.crestOptions = {
  {"plateCrestSize","opt_crest_size",32,200,76},
  {"plateCrestVisible","opt_crest_visible",10,100,100},
  {"plateCrestX","opt_crest_x",-60,60,0},
  {"plateCrestY","opt_crest_y",-40,24,2},
}
local function crestValue(i)
  local spec=P.crestOptions[i]
  return math.max(spec[3],math.min(spec[4],tonumber(BT.db[spec[1]]) or spec[5]))
end

local function hex(c)
  if not c then return nil end
  local r, g, b
  if type(c) == "table" and c.GetRGB then r, g, b = c:GetRGB()
  elseif type(c) == "table" then r, g, b = c[1], c[2], c[3] end
  if not r then return nil end
  return string.format("%02x%02x%02x", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

local function rgb(h)
  if type(h) ~= "string" or not h:match("^%x%x%x%x%x%x$") then return nil end
  return tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255
end

-- ---------------------------------------------------------------------------
--  Tabards
-- ---------------------------------------------------------------------------
-- My guild's tabard, shared with the community in the hello message.
function P.MyTabard()
  if C_GuildInfo and C_GuildInfo.GetGuildTabardInfo then
    local ok, t = pcall(C_GuildInfo.GetGuildTabardInfo, "player")
    if ok and type(t) == "table" and t.emblemFileID then
      return { emblem = t.emblemFileID, style = tonumber(t.emblemStyle), bg = hex(t.backgroundColor), bd = hex(t.borderColor), ec = hex(t.emblemColor) }
    end
  end
  return nil
end

-- style: the emblem's number on the game's emblem sheet (GetGuildTabardInfo
-- emblemStyle); sent by 1.2.2+ (older hellos only carry the file)
function P.StoreTabard(guild, emblem, bg, bd, ec, style)
  emblem, style = tonumber(emblem), tonumber(style)
  if not guild or not emblem or emblem <= 0 then return end
  if style and (style < 0 or style > 255 or style ~= math.floor(style)) then style = nil end
  BT.db.guildTabards[guild] = { emblem = emblem, style = style, bg = rgb(bg) and bg or nil, bd = rgb(bd) and bd or nil, ec = rgb(ec) and ec or nil, t = BT.Now() }
  BT.Security.Cap(BT.db.guildTabards, 100) -- credit: CyberM00; keep the current heraldry fields
end

BT.On("PLAYER_LOGIN", function()
  if BT.db and type(BT.db.guildTabards) == "table" then BT.Security.Cap(BT.db.guildTabards, 100) end
end)

-- The guild emblem drawn the way the guild window draws it (GuildUtil.lua,
-- SetLargeGuildTabardTextures): the sheet GuildEmblemsLG_01, 16 x 16 emblems
-- of 64 px, picked by the emblem's number, 7 : 8 wide. (The tabard's
-- "emblemFileID" is only one PIECE of the emblem the tabard is drawn with -
-- shown alone it looked cut.)
local SHEET, CELL, COLS = "Interface\\GuildFrame\\GuildEmblemsLG_01", 64 / 1024, 16
local function setSheetEmblem(tex, style)
  local x = (style % COLS) * CELL
  local y = math.floor(style / COLS) * CELL
  tex:SetTexture(SHEET)
  tex:SetTexCoord(x, x + CELL, y, y + CELL)
end

local function tabardFor(guild)
  if guild == BT.GuildName() then
    local t = P.MyTabard()
    if t then return t end
  end
  return BT.db.guildTabards[guild]
end

-- ---------------------------------------------------------------------------
--  Which guilds, which color
-- ---------------------------------------------------------------------------
local function tagColor(guild)
  if guild == BT.GuildName() then
    local e = BT.UI.colors.edge
    return hex(e) or "e2481f"
  end
  return BT.Network.AllyColor(guild)
end

-- mine and allied guilds: their color and the crest
local function ours(guild)
  if not guild or guild == "" then return false end
  if guild == BT.GuildName() then return true end
  if BT.Network.IsAlly(guild) then return true end
  return BT.GuildCfgByName(guild) ~= nil
end

-- which guild names show (Rigging: every guild / mine and allied / only mine)
local function wanted(guild)
  if not guild or guild == "" then return false end
  local mode = BT.db.plateGuilds or "allies"
  if mode == "own" then return guild == BT.GuildName() end
  if mode == "all" then return true end
  return ours(guild)
end

-- ---------------------------------------------------------------------------
--  Decoration
-- ---------------------------------------------------------------------------
local function getPlate(unit)
  if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
  local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
  if not ok or not plate then return nil end
  if plate.IsForbidden and plate:IsForbidden() then return nil end
  return plate
end

local function build(plate)
  local host = plate.UnitFrame or plate
  local d = CreateFrame("Frame", nil, host)
  d:SetAllPoints(host)
  d:SetFrameLevel(host:GetFrameLevel() + 5)
  -- Crop the window, never stretch the emblem or change its atlas region.
  d.icon = CreateFrame("Frame", nil, d)
  if d.icon.SetClipsChildren then d.icon:SetClipsChildren(true) end
  local behind = math.max(0, host:GetFrameLevel() - 1)              -- (under the name's text)
  d.icon:SetFrameLevel(behind)
  d.icon:SetAlpha(0.9)
  local full = CreateFrame("Frame", nil, d.icon)
  d.full = full
  full:SetPoint("TOP", d.icon, "TOP", 0, 0)
  full:SetFrameLevel(behind)
  d.bg = full:CreateTexture(nil, "BACKGROUND")
  d.bg:SetAllPoints()
  d.emblem = full:CreateTexture(nil, "ARTWORK")
  d.emblem:SetAllPoints()
  d.border = full:CreateTexture(nil, "OVERLAY")
  d.border:SetAllPoints()
  d.edge = full:CreateTexture(nil, "BORDER")         -- (not used for the crest)
  d.edge:Hide()
  d.tag = d:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  d.tag:SetShadowColor(0, 0, 0, 1)
  d.tag:SetShadowOffset(1, -1)
  plate.btDeco = d
  return d
end

local function anchor(d, plate)
  local host = plate.UnitFrame or plate
  local name = host.name or host.Name
  d.tag:ClearAllPoints()
  d.icon:ClearAllPoints()
  local x,y = crestValue(3),crestValue(4)
  -- the crest sits on top of the name (its bottom edge just above the letters)
  if name and name.IsShown and name:IsShown() then
    d.tag:SetPoint("TOP", name, "BOTTOM", 0, -1)
    d.icon:SetPoint("BOTTOM", name, "TOP", x, y)
  else
    d.tag:SetPoint("BOTTOM", host, "TOP", 0, 2)
    d.icon:SetPoint("BOTTOM", d.tag, "TOP", x, y)
  end
end

-- The crest is the guild's tabard, drawn large, so the sharpest version first:
--   1. the game's LARGE tabard of that unit (the guild window's)
--   2. the game's small tabard (made for ~16 px: blurry when big)
--   3. the tabard that guild shared on the channel
local function tintEmblem(d,t)
  local r,g,b=rgb(t and t.ec)
  if BT.db.plateCrestColor~="tabard" then
    d.emblem:SetVertexColor(1,1,1)
  elseif r then
    d.emblem:SetVertexColor(r,g,b)
  end
  return true
end

local function setEmblem(d, unit, guild)
  d.bg:SetTexture(nil)
  d.border:SetTexture(nil)
  d.emblem:SetTexture(nil)
  d.emblem:SetVertexColor(1, 1, 1)
  d.emblem:SetTexCoord(0, 1, 0, 1)
  -- 1. the tabard's own emblem file (GetGuildTabardInfo: the large one the guild
  --    window uses, sharp at this size), in the tabard's emblem color - mine,
  --    or the one that guild shared on the channel. The emblem alone (no
  --    square background), so it reads as a crest above the name.
  local t = tabardFor(guild)
  -- the emblem's number: mine / shared on the channel, or read from the unit
  local style = t and t.style
  if not style and unit and C_GuildInfo and C_GuildInfo.GetGuildTabardInfo then
    local ok, ti = pcall(C_GuildInfo.GetGuildTabardInfo, unit)
    if ok and type(ti) == "table" then
      style = tonumber(ti.emblemStyle)
      if not (t and t.ec) and ti.emblemColor then t = { ec = hex(ti.emblemColor) } end
    end
  end
  d.emblem:ClearAllPoints()
  local size,visible=crestValue(1),crestValue(2)
  -- Older clients showing a whole tabard originally displayed its top 60%.
  if not style and BT.db.plateCrestVisible==nil then visible=60 end
  d.full:SetSize(size,size)
  d.icon:SetSize(size,size*visible/100)
  if style then
    -- Preserve the game's 7:8 proportions even when clipped.
    setSheetEmblem(d.emblem, style)
    d.emblem:SetSize(size * 7 / 8, size)
    d.emblem:SetPoint("CENTER")
    return tintEmblem(d,t)
  end
  -- (a whole tabard, background and border: only its top part shows, as a crest)
  d.emblem:SetAllPoints()
  -- 2. the game's large tabard textures (where the client has them)
  if SetLargeGuildTabardTextures then
    local ok = pcall(SetLargeGuildTabardTextures, unit, d.emblem, d.bg, d.border)
    if ok and d.emblem:GetTexture() then return tintEmblem(d,t) end
  end
  -- 3. last resort: the small ones (made for ~16 px: blurry this big)
  if SetSmallGuildTabardTextures then
    local ok = pcall(SetSmallGuildTabardTextures, unit, d.emblem, d.bg, d.border)
    if ok and d.emblem:GetTexture() then return tintEmblem(d,t) end
  end
  return false                                       -- no tabard to show: no crest
end

function P.BuildPreview(parent)
  local sample=CreateFrame("Frame",nil,parent)
  sample:SetSize(272,116)
  sample:SetPoint("BOTTOMRIGHT",parent,"BOTTOMRIGHT",-24,2)
  local bg=sample:CreateTexture(nil,"BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(.06,.055,.075,.95)
  local plate=CreateFrame("Frame",nil,sample)
  plate:SetSize(200,10)
  -- The crest is one level below the name. Keep both above the sample backdrop.
  plate:SetFrameLevel(sample:GetFrameLevel()+3)
  plate:SetPoint("BOTTOM",sample,"BOTTOM",0,10)
  local bar=plate:CreateTexture(nil,"ARTWORK")
  bar:SetAllPoints()
  bar:SetColorTexture(.19,.59,.39,1)
  plate.name=plate:CreateFontString(nil,"OVERLAY","GameFontHighlightLarge")
  plate.name:SetPoint("BOTTOM",plate,"TOP",0,20)
  local preview={UnitFrame=plate}
  local d=build(preview)
  sample.deco=d
  function sample:Refresh()
    local guild=BT.GuildName()
    plate.name:SetText(BT.me or "?")
    d.tag:SetText(guild and ("<"..guild..">") or "")
    if guild then d.tag:SetTextColor(rgb(tagColor(guild))) end
    anchor(d,preview)
    d.icon:SetShown(guild and setEmblem(d,"player",guild) or false)
    -- Fit the complete mock plate without changing the live crest dimensions.
    local top=50+math.max(0,d.icon:GetHeight()+crestValue(4))
    plate:SetScale(math.min(.70,104/top))
  end
  sample:Hide()
  return sample
end

local function decorate(unit, retry)
  local plate = getPlate(unit)
  if not plate then return end
  local d = plate.btDeco
  if not BT.db or not BT.db.plateTags or not BT.U(UnitIsPlayer, unit) or not BT.U(UnitIsFriend, "player", unit) then
    if d then d:Hide() end
    return
  end
  local guild = GetGuildInfo and GetGuildInfo(unit)
  if type(guild) ~= "string" or (issecretvalue and issecretvalue(guild)) then
    if d then d:Hide() end
    -- guild info often arrives a moment after the plate
    if not retry then BT.After(0.6, function() decorate(unit, true) end) end
    return
  end
  if not wanted(guild) then
    if d then d:Hide() end
    return
  end
  d = d or build(plate)
  anchor(d, plate)
  if ours(guild) then
    d.tag:SetText("|cff" .. tagColor(guild) .. "<" .. guild .. ">|r")
    d.icon:SetShown(setEmblem(d, unit, guild))
  else
    -- any other guild: in the color the game gives that player's name, no crest
    local host = plate.UnitFrame or plate
    local name = host.name or host.Name
    local r, g, b = 1, 1, 1
    if name and name.GetTextColor then
      local ok, nr, ng, nb = pcall(name.GetTextColor, name)
      if ok and type(nr) == "number" and not (issecretvalue and issecretvalue(nr)) then r, g, b = nr, ng, nb end
    end
    d.tag:SetText("<" .. BT.Security.CleanText(guild, 40) .. ">")
    d.tag:SetTextColor(r, g, b)
    d.icon:Hide()
  end
  d.unit = unit
  d:Show()
end

local function undecorate(unit)
  local plate = getPlate(unit)
  if plate and plate.btDeco then plate.btDeco:Hide() end
end

function P.RefreshAll()
  for i = 1, 40 do
    local u = "nameplate" .. i
    if UnitExists(u) then decorate(u, true) end
  end
end

BT.On("NAME_PLATE_UNIT_ADDED", function(_, unit) decorate(unit) end)
BT.On("NAME_PLATE_UNIT_REMOVED", function(_, unit) undecorate(unit) end)
BT.On("UNIT_NAME_UPDATE", function(_, unit)
  if type(unit) == "string" and unit:find("^nameplate") then decorate(unit, true) end
end)
-- names-only <-> full plate (target / combat) moves the name: re-anchor
BT.On("PLAYER_TARGET_CHANGED", function() BT.After(0.05, P.RefreshAll) end)
BT.On("PLAYER_GUILD_UPDATE", function() BT.After(1, P.RefreshAll) end)

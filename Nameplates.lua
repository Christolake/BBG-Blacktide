local ADDON, BT = ...

-- ============================================================================
--  Guild tag on friendly nameplates
--
--      [emblem] Aldric Thorne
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

local SIZE = 16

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
      return { emblem = t.emblemFileID, bg = hex(t.backgroundColor), bd = hex(t.borderColor), ec = hex(t.emblemColor) }
    end
  end
  return nil
end

function P.StoreTabard(guild, emblem, bg, bd, ec)
  emblem = tonumber(emblem)
  if not guild or not emblem or emblem <= 0 then return end
  BT.db.guildTabards[guild] = { emblem = emblem, bg = rgb(bg) and bg or nil, bd = rgb(bd) and bd or nil, ec = rgb(ec) and ec or nil, t = BT.Now() }
  BT.CapTable(BT.db.guildTabards, 100)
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

local function wanted(guild)
  if not guild or guild == "" then return false end
  if guild == BT.GuildName() then return true end
  if BT.Network.IsAlly(guild) then return true end
  return BT.GuildCfgByName(guild) ~= nil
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
  d.icon = CreateFrame("Frame", nil, d)
  d.icon:SetSize(SIZE, SIZE)
  d.bg = d.icon:CreateTexture(nil, "BACKGROUND")
  d.bg:SetAllPoints()
  d.emblem = d.icon:CreateTexture(nil, "ARTWORK")
  d.emblem:SetAllPoints()
  d.border = d.icon:CreateTexture(nil, "OVERLAY")
  d.border:SetAllPoints()
  d.edge = d.icon:CreateTexture(nil, "BORDER")
  d.edge:SetPoint("TOPLEFT", -1, 1)
  d.edge:SetPoint("BOTTOMRIGHT", 1, -1)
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
  if name and name.IsShown and name:IsShown() then
    d.tag:SetPoint("TOP", name, "BOTTOM", 0, -1)
    d.icon:SetPoint("RIGHT", name, "LEFT", -3, 0)
  else
    d.tag:SetPoint("BOTTOM", host, "TOP", 0, 2)
    d.icon:SetPoint("RIGHT", d.tag, "LEFT", -3, 0)
  end
end

-- emblem: the game's own tabard for that unit, else the shared one, else the logo
local function setEmblem(d, unit, guild)
  d.bg:SetTexture(nil)
  d.border:SetTexture(nil)
  d.emblem:SetTexture(nil)
  d.emblem:SetVertexColor(1, 1, 1)
  d.emblem:SetTexCoord(0, 1, 0, 1)
  d.edge:SetColorTexture(0, 0, 0, 0.8)
  if SetSmallGuildTabardTextures then
    local ok = pcall(SetSmallGuildTabardTextures, unit, d.emblem, d.bg, d.border)
    if ok and d.emblem:GetTexture() then return true end
  end
  local t = tabardFor(guild)
  if t and t.emblem then
    local br, bgc, bb = rgb(t.bg)
    if br then d.bg:SetColorTexture(br, bgc, bb, 1) else d.bg:SetColorTexture(0.1, 0.1, 0.1, 1) end
    d.emblem:SetTexture(t.emblem)
    local er, eg, eb = rgb(t.ec)
    if er then d.emblem:SetVertexColor(er, eg, eb) end
    local dr, dg, db = rgb(t.bd)
    if dr then d.edge:SetColorTexture(dr, dg, db, 1) end
    return true
  end
  local cfg = BT.GuildCfgByName(guild)
  if cfg and cfg.logo then
    d.emblem:SetTexture(cfg.logo)
    return true
  end
  return false
end

local function decorate(unit, retry)
  local plate = getPlate(unit)
  if not plate then return end
  local d = plate.btDeco
  if not BT.db or not BT.db.plateTags or not UnitIsPlayer(unit) or not UnitIsFriend("player", unit) then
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
  d.tag:SetText("|cff" .. tagColor(guild) .. "<" .. guild .. ">|r")
  d.icon:SetShown(setEmblem(d, unit, guild))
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

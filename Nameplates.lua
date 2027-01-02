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

-- Rival guilds: their crest over their players' names like ours, friendly or
-- enemy. A rival is a guild in P.RIVAL_GUILDS, or the one our officers marked
-- in Rivals. The crest is the guild's own tabard emblem as the game gives it
-- (on a disc of its background color), or a picture of our own when there is
-- one in P.RIVAL_CRESTS (Media\rivals\<file>.tga, round, 64x64).
-- Keys: the guild's name in lower case, without spaces ("D Y N A S T Y" -> "dynasty").
P.RIVAL_GUILDS = {
  ["dynasty"] = true,
}
P.RIVAL_CRESTS = {
  ["dynasty"] = "Dynasty",
}
local function rivalKey(guild)
  if type(guild) ~= "string" then return nil end
  local k = guild:lower():gsub("%s+", "")
  return k ~= "" and k or nil
end
function P.IsRival(guild)
  local k = rivalKey(guild)
  if not k then return false end
  if P.RIVAL_GUILDS[k] or P.RIVAL_CRESTS[k] then return true end
  local marked = type(BT.Rivals) == "table" and type(BT.Rivals.Tracked) == "function" and BT.Rivals.Tracked()
  return type(marked) == "string" and rivalKey(marked) == k
end
local function rivalCrest(guild)
  local k = rivalKey(guild)
  local file = k and P.RIVAL_CRESTS[k]
  return file and ("Interface\\AddOns\\" .. ADDON .. "\\Media\\rivals\\" .. file .. ".tga") or nil
end
P.RivalCrest = rivalCrest
local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask"   -- (the game's round mask: a white disc)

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
P.TabardFor, P.SetSheetEmblem = tabardFor, setSheetEmblem

-- ---------------------------------------------------------------------------
--  Every guild's tabard, enemies too (for Rivals' banners): read from a player
--  the game shows me, kept with the others (StoreTabard), and told to my guild
--  so everyone has it. Cosmetic only: a tabard decides nothing.
--  Wire (guild channel): TB guild emblemFile bg bd ec style
-- ---------------------------------------------------------------------------
local toldTabard = {}
function P.CaptureTabard(unit, guild)
  if not BT.db or type(guild) ~= "string" or guild == "" or guild == BT.GuildName() then return end
  if not (C_GuildInfo and C_GuildInfo.GetGuildTabardInfo) then return end
  local ok, t = pcall(C_GuildInfo.GetGuildTabardInfo, unit)
  if not ok or type(t) ~= "table" or not t.emblemFileID then return end
  local style = tonumber(t.emblemStyle)
  local bg, bd, ec = hex(t.backgroundColor), hex(t.borderColor), hex(t.emblemColor)
  local had = BT.db.guildTabards[guild]
  local same = had and had.style == style and had.bg == bg and had.bd == bd and had.ec == ec
  if same and BT.Now() - (had.t or 0) < 86400 then return end
  P.StoreTabard(guild, t.emblemFileID, bg, bd, ec, style)
  -- my guild hears it (at most once an hour for one guild)
  if (not toldTabard[guild] or GetTime() - toldTabard[guild] > 3600) and BT.InGuild and BT.InGuild() then
    toldTabard[guild] = GetTime()
    BT.Comms.Broadcast("TB", BT.Security.CleanText(guild, 40), t.emblemFileID, bg or "", bd or "", ec or "", style or "")
  end
end

if type(BT.Comms) == "table" and BT.Comms.On then BT.Comms.On("TB", function(sender, dist, gk, guild, emblem, bg, bd, ec, style)
  if dist ~= "GUILD" or not BT.roster[sender] or not BT.db then return end
  guild = BT.Security.CleanText(guild, 40)
  if guild == "" or guild == BT.GuildName() then return end
  if not BT.Security.Budget("tabard:" .. sender, 20, 600) then return end
  local had = BT.db.guildTabards[guild]
  if had and BT.Now() - (had.t or 0) < 3600 then return end          -- (what I saw myself lately stands)
  P.StoreTabard(guild, emblem, bg, bd, ec, style)
end) end

-- A guild's banner from its tabard: an iron rod, the cloth in the background
-- colour, the trim in the border colour, the emblem in the emblem colour.
-- banner:SetGuild(guild) - an unknown tabard shows its faction's banner: an
-- enemy guild the other faction's (for us, Alliance), mine and allied guilds
-- my own.
local BANNER = "Interface\\AddOns\\" .. ADDON .. "\\Media\\rivals\\"
local FACTION = {
  Alliance = { cloth = { 0.13, 0.24, 0.58 }, trim = { 0.86, 0.71, 0.32 }, crest = "Interface\\TargetingFrame\\UI-PVP-Alliance" },
  Horde    = { cloth = { 0.56, 0.09, 0.07 }, trim = { 0.24, 0.20, 0.18 }, crest = "Interface\\TargetingFrame\\UI-PVP-Horde" },
}
P.FACTION_BANNERS = FACTION
-- the faction an unknown guild's banner falls back to
function P.FactionOf(guild)
  local mine = UnitFactionGroup and UnitFactionGroup("player") or "Horde"
  if mine ~= "Alliance" and mine ~= "Horde" then mine = "Horde" end
  local friendly = guild and guild ~= "" and (guild == BT.GuildName()
    or (type(BT.Network) == "table" and BT.Network.IsAlly and BT.Network.IsAlly(guild) == true)
    or (BT.GuildCfgByName and BT.GuildCfgByName(guild) ~= nil))
  if friendly then return mine end
  return mine == "Horde" and "Alliance" or "Horde"
end
function P.Banner(parent, w, h)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(w, h)
  f.cloth = f:CreateTexture(nil, "ARTWORK", nil, 1)
  f.cloth:SetTexture(BANNER .. "banner_cloth")
  f.cloth:SetAllPoints()
  f.trim = f:CreateTexture(nil, "ARTWORK", nil, 3)
  f.trim:SetTexture(BANNER .. "banner_trim")
  f.trim:SetAllPoints()
  f.rod = f:CreateTexture(nil, "ARTWORK", nil, 4)
  f.rod:SetTexture(BANNER .. "banner_rod")
  f.rod:SetAllPoints()
  f.emblem = f:CreateTexture(nil, "ARTWORK", nil, 2)
  f.emblem:SetSize(w * 0.62 * 7 / 8, w * 0.62)
  f.emblem:SetPoint("CENTER", 0, h * 0.06)
  function f:SetGuild(guild)
    local t = guild and guild ~= "" and tabardFor(guild) or nil
    local br, bgr, bb = rgb(t and t.bg)
    local dr, dg, db = rgb(t and t.bd)
    local er, eg, eb = rgb(t and t.ec)
    if not t then
      local fb = FACTION[P.FactionOf(guild)]
      self.cloth:SetVertexColor(fb.cloth[1], fb.cloth[2], fb.cloth[3])
      self.trim:SetVertexColor(fb.trim[1], fb.trim[2], fb.trim[3])
      self.emblem:SetTexture(fb.crest)
      self.emblem:SetTexCoord(0, 0.62, 0, 0.62)
      self.emblem:SetVertexColor(1, 1, 1)
      self.emblem:Show()
      self.known = false
      return false
    end
    self.cloth:SetVertexColor(br or 0.3, bgr or 0.3, bb or 0.32)
    self.trim:SetVertexColor(dr or 0.55, dg or 0.55, db or 0.58)
    if t and t.style then
      setSheetEmblem(self.emblem, t.style)
      self.emblem:SetVertexColor(er or 1, eg or 1, eb or 1)
      self.emblem:Show()
    else
      self.emblem:Hide()
    end
    self.known = t ~= nil
    return self.known
  end
  return f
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

-- The player's rank in their guild (mine and allied ones): the guild's name in
-- that rank's colour, and the rank's icon beside it (UI.RankKit: the kit's icons).
function P.GuildRank(unit)
  if not GetGuildInfo then return nil end
  local ok, guild, rankName, rankIndex = pcall(GetGuildInfo, unit)
  if not ok or type(rankName) ~= "string" or type(rankIndex) ~= "number"
    or (issecretvalue and (issecretvalue(rankName) or issecretvalue(rankIndex))) then return nil end
  return rankName, rankIndex, BT.UI.RankKit(rankName, rankIndex, guild), BT.UI.RankHex(rankName, rankIndex, guild), guild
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
  d.rank = BT.UI.RankIconFrame(d, 12)                -- the rank icon, left of the guild's name
  d.rank:SetPoint("RIGHT", d.tag, "LEFT", -2, 0)
  d.rank:Hide()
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
  if BT.db.plateCrestColor=="off" then return false end
  d.bg:SetTexture(nil)
  d.bg:SetVertexColor(1, 1, 1)                      -- (a rival's disc may have tinted it)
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
  if style and (style<0 or style>255 or style~=math.floor(style)) then style=nil end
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
  -- Keep the small fallback close to native resolution while tabard data loads.
  if SetSmallGuildTabardTextures then
    local ok = pcall(SetSmallGuildTabardTextures, unit, d.emblem, d.bg, d.border)
    if ok and d.emblem:GetTexture() then
      local small=math.min(size,24)
      d.full:SetSize(small,small)
      d.icon:SetSize(small,small*visible/100)
      return tintEmblem(d,t)
    end
  end
  return false                                       -- no tabard to show: no crest
end

function P.BuildPreview(parent)
  local sample=CreateFrame("Frame",nil,parent)
  sample:SetClipsChildren(true)
  local bg=sample:CreateTexture(nil,"BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(.06,.055,.075,.95)
  local plate=CreateFrame("Frame",nil,sample)
  plate:SetSize(200,10)
  -- The crest is one level below the name. Keep both above the sample backdrop.
  plate:SetFrameLevel(sample:GetFrameLevel()+3)
  local bar=plate:CreateTexture(nil,"ARTWORK")
  bar:SetAllPoints()
  bar:SetColorTexture(.19,.59,.39,1)
  plate.name=plate:CreateFontString(nil,"OVERLAY","GameFontHighlightLarge")
  plate.name:SetPoint("BOTTOM",plate,"TOP",0,20)
  local preview={UnitFrame=plate}
  local d=build(preview)
  sample.deco=d
  function sample:Refresh()
    local guild=BT.db.plateTags and BT.GuildName()
    plate.name:SetText(BT.me or "?")
    d.tag:SetText(guild and ("<"..guild..">") or "")
    if guild then d.tag:SetTextColor(rgb(tagColor(guild))) end
    anchor(d,preview)
    d.icon:SetShown(guild and setEmblem(d,"player",guild) or false)
    -- the PvP badges, as they'd show: beside the name when the game shows names only
    local namesOnly=GetCVar and (GetCVar("nameplateShowOnlyNames")=="1") or false
    bar:SetShown(not namesOnly)
    local low,high=P.PreviewPvP(plate,plate,namesOnly and plate.name or nil)
    -- Fit both sides of the health bar. A stacked rank can extend below it.
    local nameTop=30+plate.name:GetStringHeight()
    local center=namesOnly and (30+nameTop)/2 or plate:GetHeight()/2
    local top=math.max(nameTop,high and center+high or 0)
    if d.icon:IsShown() then top=math.max(top,nameTop+d.icon:GetHeight()+crestValue(4)) end
    local bottom=low and math.max(0,-center-low) or 0
    local height=sample:GetHeight()
    local scale=math.min(1,(height-16)/(top+bottom))
    plate:SetScale(scale)
    plate:ClearAllPoints()
    plate:SetPoint("BOTTOM",sample,"BOTTOM",0,(height/scale-top+bottom)/2)
  end
  sample:Hide()
  return sample
end

-- a rival guild's crest, round: our picture of it, or its tabard emblem from
-- the game on a disc of its background color
local function setRivalCrest(d, unit, guild)
  if BT.db.plateCrestColor=="off" then return false end
  d.bg:SetTexture(nil)
  d.bg:SetVertexColor(1, 1, 1)
  d.border:SetTexture(nil)
  d.emblem:ClearAllPoints()
  d.emblem:SetTexture(nil)
  d.emblem:SetTexCoord(0, 1, 0, 1)
  d.emblem:SetVertexColor(1, 1, 1)
  local size = math.floor(crestValue(1) * 0.6 + 0.5)    -- (a round crest reads larger than a tabard emblem)
  d.full:SetSize(size, size)
  d.icon:SetSize(size, size)
  local file = rivalCrest(guild)
  if file then
    d.emblem:SetTexture(file)
    d.emblem:SetAllPoints()
    return true
  end
  if not (unit and C_GuildInfo and C_GuildInfo.GetGuildTabardInfo) then return false end
  local ok, ti = pcall(C_GuildInfo.GetGuildTabardInfo, unit)
  local style = ok and type(ti) == "table" and tonumber(ti.emblemStyle)
  if not style or (issecretvalue and issecretvalue(style)) then return false end
  local br, bg, bb = rgb(hex(ti.backgroundColor))
  d.bg:SetTexture(DISC)
  d.bg:SetVertexColor(br or 0.1, bg or 0.1, bb or 0.15)
  setSheetEmblem(d.emblem, style)
  d.emblem:SetSize(size * 0.7 * 7 / 8, size * 0.7)
  d.emblem:SetPoint("CENTER")
  local er, eg, eb = rgb(hex(ti.emblemColor))
  if er then d.emblem:SetVertexColor(er, eg, eb) end
  return true
end

-- the color the game gives that player's name
local function nameColor(plate)
  local host = plate.UnitFrame or plate
  local name = host.name or host.Name
  if name and name.GetTextColor then
    local ok, nr, ng, nb = pcall(name.GetTextColor, name)
    if ok and type(nr) == "number" and not (issecretvalue and issecretvalue(nr)) then return nr, ng, nb end
  end
  return 1, 1, 1
end

local function decorate(unit, retry)
  local plate = getPlate(unit)
  if not plate then return end
  local d = plate.btDeco
  if not BT.db or not BT.db.plateTags or not BT.U(UnitIsPlayer, unit) then
    if d then d:Hide() end
    return
  end
  local friendly = BT.U(UnitIsFriend, "player", unit)
  local guild = GetGuildInfo and GetGuildInfo(unit)
  if type(guild) ~= "string" or (issecretvalue and issecretvalue(guild)) then
    if d then d:Hide() end
    -- guild info often arrives a moment after the plate
    if not retry then BT.After(0.6, function() decorate(unit, true) end) end
    return
  end
  P.CaptureTabard(unit, guild)                       -- (Rivals' banners)
  local rival = P.IsRival(guild)
  -- enemies: only rival guilds
  if (not friendly and not rival) or (not rival and not wanted(guild)) then
    if d then d:Hide() end
    return
  end
  d = d or build(plate)
  anchor(d, plate)
  d.rank:Hide()
  if rival then
    d.tag:SetText("<" .. BT.Security.CleanText(guild, 40) .. ">")
    d.tag:SetTextColor(nameColor(plate))
    d.icon:SetShown(setRivalCrest(d, unit, guild))
  elseif ours(guild) then
    -- the guild's name in the colour of the player's rank there, and its icon
    local rankName, rankIndex, _, rankHex = P.GuildRank(unit)
    d.tag:SetText("|cff" .. (rankHex or tagColor(guild)) .. "<" .. guild .. ">|r")
    d.icon:SetShown(setEmblem(d, unit, guild))
    BT.UI.SetRankIcon(d.rank, rankName, rankIndex, guild)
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

BT.On("NAME_PLATE_UNIT_ADDED", function(_, unit) decorate(unit); if P.UpdatePvP then P.UpdatePvP(unit) end end)
BT.On("NAME_PLATE_UNIT_REMOVED", function(_, unit) undecorate(unit) end)
BT.On("UNIT_NAME_UPDATE", function(_, unit)
  if type(unit) == "string" and unit:find("^nameplate") then decorate(unit, true) end
end)
-- names-only <-> full plate (target / combat) moves the name: re-anchor
BT.On("PLAYER_TARGET_CHANGED", function() BT.After(0.05, P.RefreshAll) end)
BT.On("PLAYER_GUILD_UPDATE", function() BT.After(1, P.RefreshAll) end)

-- ============================================================================
--  PvP on player nameplates
--
--  To the right of a player's plate: the Horde / Alliance badge, and under it
--  that player's PvP rank badge (1-14). Both show only while the player is
--  PvP flagged. In battlegrounds the plate's border takes the faction color
--  (blue / red) with a soft glow above the bar.
--  The art is the game's own (atlases); the size follows the plate's width.
-- ============================================================================
local PVP_BADGE = { Alliance = "pvpqueue-sidebar-honorbar-badge-alliance", Horde = "pvpqueue-sidebar-honorbar-badge-horde" }
local PVP_COLOR = { Alliance = { 0.1, 0.45, 1 }, Horde = { 1, 0.15, 0.15 } }
local PVP_X, PVP_Y, PVP_SIZE = -19, 14, 25    -- the badge, left edge from the plate's right edge
local RANK_GAP, RANK_SIZE = 6, 18             -- the rank badge, under the faction badge
local GLOW_HEIGHT, GLOW_ATLAS = 18, "AftLevelup-WhiteIconGlow"

-- The rank from the title in front of the name (UnitPVPName: "Corporal Milzy"),
-- when the client has no UnitPVPRank.
local RANK_TITLES = {
  Private = 1, Corporal = 2, Sergeant = 3, ["Master Sergeant"] = 4, ["Sergeant Major"] = 5,
  Knight = 6, ["Knight-Lieutenant"] = 7, ["Knight-Captain"] = 8, ["Knight-Champion"] = 9,
  ["Lieutenant Commander"] = 10, Commander = 11, Marshal = 12, ["Field Marshal"] = 13, ["Grand Marshal"] = 14,
  Scout = 1, Grunt = 2, ["Senior Sergeant"] = 4, ["First Sergeant"] = 5, ["Stone Guard"] = 6,
  ["Blood Guard"] = 7, Legionnaire = 8, Centurion = 9, Champion = 10, ["Lieutenant General"] = 11,
  General = 12, Warlord = 13, ["High Warlord"] = 14,
}

function P.PvPRank(unit)
  local id = BT.U(UnitPVPRank, unit)                  -- (classic: 5 = rank 1)
  if type(id) == "number" and id >= 5 and id <= 18 then return id - 4 end
  local full, name = BT.U(UnitPVPName, unit), BT.U(UnitName, unit)
  if type(full) ~= "string" or type(name) ~= "string" or full == name then return nil end
  local title = full:sub(-#name - 1) == " " .. name and full:sub(1, -#name - 2)
  return title and RANK_TITLES[title] or nil
end

-- Settings > Nameplates:
--   platePvPWho  "all" (every flagged player), "enemy" (the other faction only), "off"
--   platePvPShow "both" (faction and rank), "faction", "rank"
local function pvpWho() return BT.db and BT.db.platePvPWho or "all" end
local function pvpShow() return BT.db and BT.db.platePvPShow or "both" end
P.PVP_WHO, P.PVP_SHOW = { "all", "enemy", "off" }, { "both", "faction", "rank" }
-- Where the badges sit, like the crest's sliders: up / down, the space between
-- the two badges, sideways (outward from the bar or the name) and the side.
P.pvpOptions = {
  {"platePvPY","opt_pvp_y",-30,30,0},
  {"platePvPGap","opt_pvp_gap",0,20,6},
  {"platePvPX","opt_pvp_x",-30,40,0},
}
P.PVP_SIDES = { "right", "left" }
local function pvpValue(i)
  local spec = P.pvpOptions[i]
  return math.max(spec[3], math.min(spec[4], tonumber(BT.db and BT.db[spec[1]]) or spec[5]))
end
local function pvpLeft() return BT.db and BT.db.platePvPSide == "left" end

local function plateScale(plate)
  local uf = plate.UnitFrame
  local bar = uf and (uf.healthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar))
  local w = bar and bar.GetWidth and bar:GetWidth()
  return (type(w) == "number" and w > 0) and w / 160 or 1
end

-- "names only" plates (no health bar: the game's option, or friendly players)
local function namesOnly(plate)
  local uf = plate.UnitFrame
  local bar = uf and (uf.HealthBarsContainer or uf.healthBar)
  if not (bar and bar.IsVisible) then return false end
  local ok, vis = pcall(bar.IsVisible, bar)
  if ok and vis == false then return true end
  local getA = bar.GetEffectiveAlpha or bar.GetAlpha
  local okA, a = pcall(getA, bar)
  return okA and type(a) == "number" and not (issecretvalue and issecretvalue(a)) and a < 0.05 or false
end

local function inBattleground()
  return C_PvP and C_PvP.IsBattleground and BT.U(C_PvP.IsBattleground) == true or false
end

-- shown only while flagged; the flag may be a secret, which only the game can test
local function showWhileFlagged(tex, flagged)
  tex:Show()
  if tex.SetAlphaFromBoolean then
    tex:SetAlphaFromBoolean(flagged, 1, 0)
  else
    tex:SetAlpha((not (issecretvalue and issecretvalue(flagged)) and flagged) and 1 or 0)
  end
end

local function badgeRatio(atlas)
  local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
  return (info and info.width and info.height and info.height > 0) and info.width / info.height or 1
end

-- Places the badges that show (p.badge: faction, p.rank: rank; either may be
-- left out). Full plate: to the right of the bar, the faction over the rank,
-- the pair centred where it always is (one badge alone sits in the middle).
-- Names only: in a row just after the name, centred on it.
local NAME_GAP, ROW_GAP, NAME_FACTION, NAME_RANK = 4, 2, 18, 15
local function placeBadges(p, plate, name, scale, atlas, faction, rank)
  local dy, between, dx, left = pvpValue(1), pvpValue(2), pvpValue(3), pvpLeft()
  local key = table.concat({ tostring(name ~= nil), scale, atlas or "", tostring(faction), tostring(rank),
    dy, between, dx, tostring(left) }, ":")
  if p.layout == key then return end
  p.layout = key
  p.badge:ClearAllPoints()
  p.rank:ClearAllPoints()
  local ratio = atlas and badgeRatio(atlas) or 1
  local dir = left and -1 or 1          -- outward: right of the plate / name, or left
  if name then
    local x = NAME_GAP + dx
    local from, to = left and "RIGHT" or "LEFT", left and "LEFT" or "RIGHT"
    if faction then
      p.badge:SetSize(NAME_FACTION * ratio, NAME_FACTION)
      p.badge:SetPoint(from, name, to, dir * x, dy)
      x = x + NAME_FACTION * ratio + ROW_GAP + (between - RANK_GAP)
    end
    if rank then
      p.rank:SetSize(NAME_RANK, NAME_RANK)
      p.rank:SetPoint(from, name, to, dir * x, dy)
    end
    local half=(faction and NAME_FACTION or NAME_RANK)/2
    return dy-half,dy+half
  end
  local fw, fh, rs = PVP_SIZE * scale * ratio, PVP_SIZE * scale, RANK_SIZE * scale
  local gap = between * scale
  -- the pair's middle, as it has always stood (faction at PVP_Y, the rank under it)
  local mid = (PVP_Y * scale + fh / 2 + PVP_Y * scale - fh / 2 - RANK_GAP * scale - rs) / 2 + dy * scale
  local cx = dir * (PVP_X * scale + fw / 2 + dx * scale)
  local edge = left and "LEFT" or "RIGHT"
  local h = (faction and fh or 0) + (rank and rs or 0) + ((faction and rank) and gap or 0)
  local top = mid + h / 2
  if faction then
    p.badge:SetSize(fw, fh)
    p.badge:SetPoint("CENTER", plate, edge, cx, top - fh / 2)
    top = top - fh - gap
  end
  if rank then
    p.rank:SetSize(rs, rs)
    p.rank:SetPoint("CENTER", plate, edge, cx, top - rs / 2)
  end
  return mid-h/2,mid+h/2
end

local function pvpParts(plate)
  local p = rawget(plate, "btPvP")
  if p then return p end
  p = {}
  p.badge = plate:CreateTexture(nil, "OVERLAY")
  p.rank = plate:CreateTexture(nil, "OVERLAY")
  p.glow = plate:CreateTexture(nil, "BACKGROUND")
  p.glow:SetAtlas(GLOW_ATLAS)
  p.glow:SetBlendMode("ADD")
  p.glow:Hide()
  plate.btPvP = p
  return p
end

local function pvpBorder(plate, p, faction)
  local uf = plate.UnitFrame
  local bar = uf and uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
  local bg = bar and bar.bgTexture
  if not bg then p.glow:Hide(); return end
  local c = faction and inBattleground() and PVP_COLOR[faction]
  if not c then
    if p.tinted then bg:SetVertexColor(1, 1, 1, 1); p.tinted = nil end
    p.glow:Hide()
    return
  end
  bg:SetVertexColor(c[1], c[2], c[3], 1)
  p.tinted = true
  local scale, w = plateScale(plate), bar:GetWidth()
  if p.glowScale ~= scale or p.glowWidth ~= w then
    p.glow:ClearAllPoints()
    p.glow:SetPoint("BOTTOM", bar, "TOP", 0, 1)
    p.glow:SetSize(w, GLOW_HEIGHT * scale)
    p.glowScale, p.glowWidth = scale, w
  end
  if p.glow.SetGradient and CreateColor then
    p.glow:SetGradient("VERTICAL", CreateColor(c[1], c[2], c[3], 0.2), CreateColor(c[1], c[2], c[3], 1))
  else
    p.glow:SetVertexColor(c[1], c[2], c[3], 1)
  end
  p.glow:Show()
end

-- whose plates: everyone flagged, or only the other faction
local function wantedFaction(faction)
  local who = pvpWho()
  if who == "off" or not PVP_BADGE[faction] then return false end
  if who == "enemy" then
    local mine = BT.U(UnitFactionGroup, "player")
    return mine ~= faction
  end
  return true
end

local function pvpUpdate(unit)
  local plate = getPlate(unit)
  if not plate then return end
  local p = plate.btPvP
  local faction = BT.U(UnitIsPlayer, unit) and BT.U(UnitFactionGroup, unit) or nil
  if not (faction and wantedFaction(faction)) then
    if p then
      p.badge:Hide(); p.rank:Hide()
      pvpBorder(plate, p, nil)
    end
    return
  end
  p = p or pvpParts(plate)
  local show = pvpShow()
  local atlas = show ~= "rank" and PVP_BADGE[faction] or nil
  local rank = show ~= "faction" and P.PvPRank(unit) or nil
  if atlas and p.atlas ~= atlas then p.badge:SetAtlas(atlas); p.atlas = atlas end
  if rank and p.rankN ~= rank then p.rank:SetAtlas("UI-Character-Info-Honor-Icon-" .. rank); p.rankN = rank end
  local uf = plate.UnitFrame or plate
  local name = namesOnly(plate) and (uf.name or uf.Name) or nil
  placeBadges(p, plate, name, plateScale(plate), atlas or PVP_BADGE[faction], atlas ~= nil, rank)
  local ok, flagged = pcall(UnitIsPVP, unit)
  if not ok then flagged = false end
  if atlas then showWhileFlagged(p.badge, flagged) else p.badge:Hide() end
  if rank then showWhileFlagged(p.rank, flagged) else p.rank:Hide() end
  pvpBorder(plate, p, faction)
end

-- Settings' sample: the badges on the mock plate, as the options set them
-- (the other faction's badge, a sample rank; names only when the game's
-- option shows names only)
function P.PreviewPvP(host, plate, name)
  local p = rawget(host, "btPvP") or pvpParts(host)
  local mine = BT.U(UnitFactionGroup, "player")
  local faction = (pvpWho() == "enemy" and (mine == "Horde" and "Alliance" or "Horde")) or (PVP_BADGE[mine] and mine or "Horde")
  local show = pvpShow()
  if pvpWho() == "off" then p.badge:Hide(); p.rank:Hide(); return end
  local atlas = show ~= "rank" and PVP_BADGE[faction] or nil
  local rank = show ~= "faction" and 10 or nil
  if atlas then p.badge:SetAtlas(atlas); p.atlas = atlas end
  if rank then p.rank:SetAtlas("UI-Character-Info-Honor-Icon-" .. rank); p.rankN = rank end
  p.layout = nil
  local low,high=placeBadges(p, plate, name, 1, atlas or PVP_BADGE[faction], atlas ~= nil, rank)
  p.badge:SetShown(atlas ~= nil); p.badge:SetAlpha(1)
  p.rank:SetShown(rank ~= nil); p.rank:SetAlpha(1)
  return low,high
end


P.UpdatePvP = pvpUpdate
function P.RefreshPvP()
  for i = 1, 40 do
    local u = "nameplate" .. i
    if UnitExists(u) then pvpUpdate(u) end
  end
end

BT.On("UNIT_FACTION", function(_, unit)
  if type(unit) == "string" and unit:find("^nameplate") then pvpUpdate(unit) end
end)
BT.On("PLAYER_ENTERING_WORLD", function()
  BT.After(1, P.RefreshPvP)
  BT.After(3, P.RefreshAll)
end)
-- plates change size (target, settings) and flags change without an event on
-- some clients: a light pass over the visible plates
if C_Timer and C_Timer.NewTicker then
  C_Timer.NewTicker(0.25, function() if BT.db then P.RefreshPvP() end end)
end

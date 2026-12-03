local ADDON, BT = ...

-- ============================================================================
--  Guild map: guild members on the world map and the minimap, each one as the
--  guild's own pin (Config.guilds[..].pin: the Kraken, Inti...) painted in
--  their class color; a plain dot for guilds without one. Never myself (the
--  game's arrow already shows me).
--
--  The game only tells an addon where your party / raid is, so each member
--  with the addon shares where they are with the GUILD (never with allied
--  guilds): their zone map and position, only when they moved (at most every
--  5 s), else every 60 s that they are still there; "gone" when they switch it
--  off or enter a dungeon. One switch (Rigging) for both ways: off = you are
--  not on the others' maps and you see nobody.
--
--  Guildmates who share through OneForAll ("OFAGuildPos") or OpenMap
--  ("OpenMapLoc") show too. My position is also sent in OpenMap's format
--  (OneForAll reads it as well), so their users see Blacktide users: the three
--  addons see each other.
--
--  Dots are plain frames on the map's canvas and on the minimap (never the
--  map's own pin system: that taints the map in combat). Members in your
--  group are left out (the game shows them); members not heard from for
--  3 minutes are dropped.
--
--  Wire (guild channel, Comms.lua):  MP map x y class level   (x, y: 0..10000)
--                                    MX                       (stopped sharing)
-- ============================================================================
local GMP = {}
BT.GuildMap = GMP

local L = BT.L
local SEND_EVERY, ALIVE_EVERY, FORGET = 5, 60, 180
local MAP_SIZE, MAP_SIZE_CONT, MINI_SIZE = 18, 12, 14
local OFA_PREFIX, OPENMAP_PREFIX = "OFAGuildPos", "OpenMapLoc"

local members = {}            -- [name] = { map, x, y, cls, lvl, t, cont, world, src }

local function on()
  return BT.db and BT.db.guildMap ~= false and BT.InGuild and BT.InGuild() or false
end

local function onMini()
  return on() and BT.db.guildMapMini ~= false
end

local function secret(v) return issecretvalue and issecretvalue(v) end

-- ---------------------------------------------------------------------------
--  Sending (my own position)
-- ---------------------------------------------------------------------------
local last = { map = nil, x = 0, y = 0, t = -1000 }
local gone = true
-- this session's tag: my own messages coming back are always recognised
-- (whatever form my name takes in them)
local TOKEN = string.format("%06x", math.random(0, 0xffffff))
local lastOpenMap, lastOpenMapAt = nil, 0     -- (my OpenMap-format echo)

local function myPosition()
  if IsInInstance and IsInInstance() then return end
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  if not map or secret(map) then return end
  local ok, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
  if not ok or not pos then return end
  local x, y
  if pos.GetXY then x, y = pos:GetXY() else x, y = pos.x, pos.y end
  if not (x and y) or secret(x) or secret(y) or (x == 0 and y == 0) then return end
  return map, x, y
end

-- the same, in OpenMap's format (OneForAll and OpenMap users read it)
local function sendOpenMap(msg)
  lastOpenMap, lastOpenMapAt = msg, GetTime()
  if C_ChatInfo and C_ChatInfo.SendAddonMessage and BT.InGuild and BT.InGuild() then
    pcall(C_ChatInfo.SendAddonMessage, OPENMAP_PREFIX, msg, "GUILD")
  end
end

local function sendPosition(force)
  if not on() then return end
  local map, x, y = myPosition()
  if not map then
    if not gone then BT.Comms.Broadcast("MX"); sendOpenMap("L0"); gone = true; last.map = nil end
    return
  end
  local t = GetTime()
  local moved = map ~= last.map or math.abs(x - last.x) > 0.002 or math.abs(y - last.y) > 0.002
  if not (moved and t - last.t >= SEND_EVERY or force or t - last.t >= ALIVE_EVERY) then return end
  local _, cls = UnitClass("player")
  -- (a rough position only: to 1 % of the map - enough to find a guildmate,
  -- not enough to track one step by step)
  local rx, ry = math.floor(x * 100 + 0.5) / 100, math.floor(y * 100 + 0.5) / 100
  BT.Comms.Broadcast("MP", map, math.floor(rx * 10000 + 0.5), math.floor(ry * 10000 + 0.5), cls or "", UnitLevel("player") or 0, TOKEN)
  sendOpenMap(string.format("L1\t%d\t%.2f\t%.2f\t%s\t%d", map, rx, ry, cls or "", UnitLevel("player") or 0))
  last.map, last.x, last.y, last.t, gone = map, x, y, t, false
end

-- ---------------------------------------------------------------------------
--  Receiving
-- ---------------------------------------------------------------------------
local refreshMap

local function setMember(name, map, x, y, cls, lvl, src)
  if not name or BT.IsMe(name) then return end
  map, x, y = tonumber(map), tonumber(x), tonumber(y)
  if not (map and map > 0 and map < 100000 and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1) then return end
  local m = members[name]
  -- a fresh Blacktide message wins over the other addons' for the same player
  if m and m.src == "bt" and src ~= "bt" and GetTime() - m.t < 30 then return end
  m = m or {}
  members[name] = m
  m.map, m.x, m.y, m.t, m.src = map, x, y, GetTime(), src
  m.cls = (type(cls) == "string" and cls:match("^%u+$")) and cls or m.cls
  m.lvl = math.max(0, math.min(tonumber(lvl) or 0, 100))
  -- where that is in the world (for other maps: continent, neighbour zones)
  m.cont, m.world = nil, nil
  if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
    local ok, cont, world = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if ok and cont and world then m.cont, m.world = cont, world end
  end
  if refreshMap then refreshMap() end
end

local function dropMember(name)
  if members[name] then
    members[name] = nil
    if refreshMap then refreshMap() end
  end
end

BT.Comms.On("MP", function(sender, dist, gk, map, x, y, cls, lvl, tok)
  if dist ~= "GUILD" or not on() or tok == TOKEN then return end         -- (my own, come back)
  setMember(sender, map, (tonumber(x) or -1) / 10000, (tonumber(y) or -1) / 10000, cls, lvl, "bt")
end)

BT.Comms.On("MX", function(sender, dist)
  if dist ~= "GUILD" then return end
  dropMember(sender)
end)

-- OneForAll / OpenMap users in my guild (read only)
local otherPrefixes = false
local function listenToOthers()
  if otherPrefixes or not (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) then return end
  otherPrefixes = true
  pcall(C_ChatInfo.RegisterAddonMessagePrefix, OFA_PREFIX)
  pcall(C_ChatInfo.RegisterAddonMessagePrefix, OPENMAP_PREFIX)
end

BT.On("CHAT_MSG_ADDON", function(_, prefix, msg, channel, sender)
  if prefix ~= OFA_PREFIX and prefix ~= OPENMAP_PREFIX then return end
  if channel ~= "GUILD" or not on() or type(msg) ~= "string" or type(sender) ~= "string" then return end
  if secret(msg) or secret(sender) or #msg > 120 then return end
  local name = BT.Short(sender)
  if not BT.Security.Budget("gmap:" .. name, 30, 60) then return end
  if prefix == OFA_PREFIX then
    local kind = msg:sub(1, 1)
    if kind == "X" or kind == "I" then dropMember(name) return end     -- gone / inside a dungeon
    if kind ~= "P" then return end
    local map, x, y, cls, lvl = msg:match("^P\t(%d+)\t(%d+)\t(%d+)\t(%u*)\t(%d+)")
    if map then setMember(name, map, (tonumber(x) or -1) / 10000, (tonumber(y) or -1) / 10000, cls, lvl, "ofa") end
  else
    if msg == lastOpenMap and GetTime() - lastOpenMapAt < 10 then return end   -- my own echo
    if msg == "L0" then dropMember(name) return end
    local map, x, y, cls, lvl = msg:match("^L1\t(%d+)\t(%d+%.?%d*)\t(%d+%.?%d*)\t(%u*)\t(%d+)$")
    if map then setMember(name, map, x, y, cls, lvl, "openmap") end
  end
end)

-- ---------------------------------------------------------------------------
--  Drawing
-- ---------------------------------------------------------------------------
-- my guild's pin (a white shape, painted in the member's class color), or a
-- plain dot (Rigging: "Guild map pins"; also for guilds without a pin)
local function paint(tex, shadow, cls)
  local cfg = (BT.db.gmapStyle ~= "dot") and BT.MyGuildCfg and BT.MyGuildCfg()
  local pin = cfg and cfg.pin
  local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls or ""]
  local r, g, b = c and c.r or 1, c and c.g or 1, c and c.b or 1
  if pin then
    tex:SetTexture(pin)
    shadow:SetTexture(pin)
    shadow:Show()
  elseif tex.SetAtlas and pcall(tex.SetAtlas, tex, "PlayerPartyBlip") then
    shadow:Hide()
  else
    tex:SetTexture("Interface\\Minimap\\PartyRaidBlips")
    shadow:Hide()
  end
  tex:SetVertexColor(r, g, b)
  shadow:SetVertexColor(0, 0, 0, 0.85)
end

local function inGroup(name)
  if not (IsInGroup and IsInGroup()) then return false end
  return (UnitInParty and UnitInParty(name)) or (UnitInRaid and UnitInRaid(name)) and true or false
end

local function onEnter(pin)
  local m = pin.m
  if not m or not GameTooltip then return end
  GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
  local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[m.cls or ""]
  GameTooltip:SetText(BT.FullName and BT.FullName(pin.name) or pin.name, c and c.r or 1, c and c.g or 1, c and c.b or 1)
  local cname = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[m.cls or ""]) or ""
  GameTooltip:AddLine(BT.Lf("gmap_level", m.lvl or 0, cname), 1, 1, 1)
  local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m.map)
  if info and info.name then GameTooltip:AddLine(info.name, 0.8, 0.8, 0.8) end
  GameTooltip:AddLine(L.gmap_member, 0.4, 0.8, 1)
  GameTooltip:Show()
end
local function onLeave() if GameTooltip then GameTooltip:Hide() end end

local function newPin(parent)
  local pin = CreateFrame("Frame", nil, parent)
  pin.shadow = pin:CreateTexture(nil, "ARTWORK", nil, 1)
  pin.shadow:SetPoint("TOPLEFT", -1, 1)
  pin.shadow:SetPoint("BOTTOMRIGHT", 1, -1)
  pin.tex = pin:CreateTexture(nil, "ARTWORK", nil, 2)
  pin.tex:SetAllPoints()
  pin:EnableMouse(true)
  pin:SetScript("OnEnter", onEnter)
  pin:SetScript("OnLeave", onLeave)
  return pin
end

-- a member's position on another map (via the world position), or nil
local function where(m, mapID)
  if m.map == mapID then return m.x, m.y end
  if not (m.cont and m.world and C_Map.GetMapPosFromWorldPos) then return end
  local ok, _, pos = pcall(C_Map.GetMapPosFromWorldPos, m.cont, m.world, mapID)
  if not (ok and pos) then return end
  local x, y
  if pos.GetXY then x, y = pos:GetXY() else x, y = pos.x, pos.y end
  if x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
end

-- World map ------------------------------------------------------------------
local mapPool, mapUsed = {}, 0
local function hideMapPins()
  for i = 1, mapUsed do mapPool[i]:Hide(); mapPool[i].m = nil end
  mapUsed = 0
end

local CONTINENT = Enum and Enum.UIMapType and Enum.UIMapType.Continent or 2
function GMP.RefreshMap()
  hideMapPins()
  if not (on() and WorldMapFrame and WorldMapFrame:IsShown()) then return end
  local shown = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
  local info = shown and C_Map.GetMapInfo and C_Map.GetMapInfo(shown)
  if not (info and (info.mapType or 0) >= CONTINENT) then return end      -- not the world / cosmic map
  local sc = WorldMapFrame.ScrollContainer
  local child = sc and sc.Child
  if not child then return end
  local w, h = child:GetWidth(), child:GetHeight()
  if not (w and h and w > 0 and h > 0) then return end
  local scale = 1 / math.max(0.1, (sc.GetCanvasScale and sc:GetCanvasScale()) or 1)
  local level = math.min(child:GetFrameLevel() + 3000, 9000)               -- above the map's own pins
  local size = (info.mapType == CONTINENT) and MAP_SIZE_CONT or MAP_SIZE
  local now = GetTime()
  for name, m in pairs(members) do
    if now - m.t <= FORGET and not inGroup(name) then
      local x, y = where(m, shown)
      if x then
        mapUsed = mapUsed + 1
        local pin = mapPool[mapUsed] or newPin(child)
        mapPool[mapUsed] = pin
        pin.m, pin.name = m, name
        paint(pin.tex, pin.shadow, m.cls)
        pin:SetSize(size, size)
        pin:SetScale(scale)
        pin:SetFrameLevel(level)
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", child, "TOPLEFT", x * w / scale, -y * h / scale)
        pin:Show()
      end
    end
  end
end

local pending = false
refreshMap = function()
  if pending or not (WorldMapFrame and WorldMapFrame:IsShown()) then return end
  pending = true
  BT.After(0.5, function() pending = false; GMP.RefreshMap() end)
end

-- Minimap --------------------------------------------------------------------
-- How much the minimap shows, in yards, at each zoom step: these are the
-- DIAMETERS (the values HereBeDragons-Pins uses); the radius is half. (Using
-- them as the radius put every pin at half its real distance, so the pins
-- crawled along with you as you walked.)
local OUTDOOR = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 }
local INDOOR = { [0] = 300, 240, 180, 120, 80, 50 }
local function viewRadius()
  if Minimap.GetViewRadius then
    local ok, r = pcall(Minimap.GetViewRadius, Minimap)
    if ok and type(r) == "number" and r > 0 and not secret(r) then return r end
  end
  local zoom = Minimap:GetZoom() or 0
  local indoors = IsIndoors and IsIndoors()
  return ((indoors and INDOOR[zoom] or OUTDOOR[zoom]) or 300) / 2
end

local miniPool = {}
local function hideMiniPins()
  for _, p in ipairs(miniPool) do p:Hide() end
end

-- A zone's size in yards: from its corners in world coordinates (as
-- HereBeDragons does), else C_Map.GetMapWorldSize. Cached per map.
local sizeCache = {}
local function mapYards(map)
  local c = sizeCache[map]
  if c then return c[1], c[2] end
  local w, h
  if C_Map.GetWorldPosFromMapPos and CreateVector2D then
    local ok1, _, tl = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(0, 0))
    local ok2, _, br = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(1, 1))
    if ok1 and ok2 and tl and br and tl.GetXY and br.GetXY then
      local top, left = tl:GetXY()
      local bottom, right = br:GetXY()
      if top and left and bottom and right and not secret(top) and not secret(left) then
        w, h = math.abs(left - right), math.abs(top - bottom)
      end
    end
  end
  if not (w and w > 0 and h and h > 0) and C_Map.GetMapWorldSize then
    local ok, a, b = pcall(C_Map.GetMapWorldSize, map)
    if ok then w, h = a, b end
  end
  if not (type(w) == "number" and w > 0 and type(h) == "number" and h > 0) then return nil end
  sizeCache[map] = { w, h }
  return w, h
end

-- Minimap pins follow the player: placed a few times a second while visible.
function GMP.RefreshMinimap()
  if not (onMini() and Minimap and Minimap:IsVisible()) then hideMiniPins() return end
  local myMap, px, py = myPosition()
  if not myMap then hideMiniPins() return end
  local wYards, hYards = mapYards(myMap)
  if not wYards then hideMiniPins() return end
  local radius = viewRadius()
  local half = Minimap:GetWidth() / 2
  local perYard = half / radius
  local rotate = GetCVar and GetCVar("rotateMinimap") == "1"
  local facing = rotate and GetPlayerFacing and GetPlayerFacing() or 0
  if secret(facing) then facing = 0 end
  local cosF, sinF = math.cos(facing), math.sin(facing)
  local i, now = 0, GetTime()
  for name, m in pairs(members) do
    if now - m.t <= FORGET and not inGroup(name) then
      local mx, my = where(m, myMap)
      if mx then
        -- yards east / north of me (map x grows east, map y grows south)
        local east, north = (mx - px) * wYards, -(my - py) * hYards
        -- rotating minimap: the way I face is up (facing: radians, counter-clockwise from north)
        if rotate then east, north = east * cosF + north * sinF, -east * sinF + north * cosF end
        local dist = math.sqrt(east * east + north * north)
        if dist <= radius * 0.95 then
          i = i + 1
          local pin = miniPool[i] or newPin(Minimap)
          miniPool[i] = pin
          pin.m, pin.name = m, name
          paint(pin.tex, pin.shadow, m.cls)
          pin:SetSize(MINI_SIZE, MINI_SIZE)
          pin:SetFrameLevel(Minimap:GetFrameLevel() + 5)
          pin:ClearAllPoints()
          pin:SetPoint("CENTER", Minimap, "CENTER", east * perYard, north * perYard)
          pin:Show()
        end
      end
    end
  end
  for j = i + 1, #miniPool do miniPool[j]:Hide() end
end

-- ---------------------------------------------------------------------------
--  Switching and ticking
-- ---------------------------------------------------------------------------
local hooked = false
local function hookMap()
  if hooked or not WorldMapFrame then return end
  hooked = true
  WorldMapFrame:HookScript("OnShow", function() GMP.RefreshMap() end)
  WorldMapFrame:HookScript("OnHide", hideMapPins)
  if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", function() GMP.RefreshMap() end) end
  if WorldMapFrame.OnCanvasScaleChanged then hooksecurefunc(WorldMapFrame, "OnCanvasScaleChanged", function() GMP.RefreshMap() end) end
end

-- the switch (Rigging) changed, or the guild / world did
function GMP.Apply()
  if on() then
    listenToOthers()
    hookMap()
    sendPosition(true)
  else
    if not gone and BT.InGuild and BT.InGuild() then BT.Comms.Broadcast("MX"); sendOpenMap("L0") end
    gone, last.map = true, nil
    wipe(members)
    hideMapPins()
    hideMiniPins()
  end
end

local sendTick, miniTick = 0, 0
local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function(_, elapsed)
  if not on() then return end
  sendTick, miniTick = sendTick + elapsed, miniTick + elapsed
  if miniTick >= 0.2 then
    miniTick = 0
    GMP.RefreshMinimap()
  end
  if sendTick >= SEND_EVERY then
    sendTick = 0
    local now = GetTime()
    for name, m in pairs(members) do
      if now - m.t > FORGET then members[name] = nil end
    end
    sendPosition(false)
    if WorldMapFrame and WorldMapFrame:IsShown() then GMP.RefreshMap() end
  end
end)

BT.On("PLAYER_ENTERING_WORLD", function() BT.After(3, GMP.Apply) end)
BT.On("PLAYER_GUILD_UPDATE", function() BT.After(2, GMP.Apply) end)

-- ---------------------------------------------------------------------------
--  Sharing my position is asked ONCE (1.3.0-beta3): off until the player says
--  yes - existing installs too (they had it on by default). Rigging > Map
--  changes it later.
-- ---------------------------------------------------------------------------
BT.On("PLAYER_LOGIN", function()
  if not BT.db or BT.db.guildMapAsked then return end
  BT.db.guildMap = false
  BT.After(40, function()
    if not BT.db or BT.db.guildMapAsked or not (BT.InGuild and BT.InGuild()) then return end
    local function answer(yes)
      BT.db.guildMapAsked = true
      BT.db.guildMap = yes
      if GMP.Apply then pcall(GMP.Apply) end
      BT.Print(yes and BT.L.gmap_ask_yes or BT.L.gmap_ask_no)
    end
    BT.UI.Menu(BT.L.gmap_ask, {
      { text = BT.L.gmap_ask_share, onClick = function() answer(true) end },
      { text = BT.L.gmap_ask_keep, onClick = function() answer(false) end },
    })
  end)
end)

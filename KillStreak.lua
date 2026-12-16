local ADDON, BT = ...
-- ============================================================================
--  Kill streaks (world PvP), told quietly.
--
--  * A player's streak: my killing blows on enemy players in the open world
--    (not in battlegrounds or arenas), until I die.
--  * The guild in a zone: every guildmate's kills there over the last 10
--    minutes.
--  A 3-kill streak is one chat line; from 5 kills, and for the guild's zone
--  counts, an animated splash where the banners show (no sound). A streak of
--  5 or more that ends is one chat line.
--  Settings > Guild alerts turns it off ("streak").
--
--  Wire (guild channel, Comms.lua):
--    KS   streak zone          one more kill; the sender's streak now
--    KSE  streak zone          the sender died and lost that streak
--  /bt streak test shows what it looks like (nothing is sent).
-- ============================================================================
local K = {}
BT.KillStreak = K
local L = BT.L

local WINDOW = 600
local PERSONAL = { [5] = true, [10] = true, [15] = true, [20] = true, [25] = true }
local ZONE = { 10, 25, 50, 100 }

local streak = 0
local zones = {}                 -- zone -> { times = {...}, shown = highest milestone shown }

local function on() return not BT.Alerts or not BT.Alerts.KindOn or BT.Alerts.KindOn("streak") end
local function clean(v, n)
  if v == nil or (issecretvalue and issecretvalue(v)) then return "" end
  return BT.Clip((tostring(v):gsub("[%c|%^]", " ")), n or 60)
end
local function zoneName() return clean(GetRealZoneText and GetRealZoneText() or "", 60) end
function K.Streak() return streak end

-- ---------------------------------------------------------------------------
--  The splash: where the guild's banners show, one at a time (it waits while
--  a banner is up). A skull seal drops in and strikes: a flash, a ring of
--  light, sparks thrown out and falling, a short shake; the headline slams
--  down and the line under it fades in. Its colour, size and sparks grow with
--  the streak: red, orange from 10, gold from 15.
-- ---------------------------------------------------------------------------
local FX = "Interface\\AddOns\\" .. ADDON .. "\\Media\\fx\\"
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local LAND, WORD, HOLD, OUT = .26, .42, 2.6, .5
local SPARKS = 26
local TIERS = {
  { color = { .86, .24, .22 }, sparks = 14, seal = 1.00, shake = 6 },
  { color = { 1.00, .52, .14 }, sparks = 20, seal = 1.10, shake = 8 },
  { color = { 1.00, .80, .30 }, sparks = 26, seal = 1.22, shake = 11 },
}
local splash, queue, showing = nil, {}, nil

local function ease(p) p = math.max(0, math.min(1, p)); return 1 - (1 - p) * (1 - p) end

local function build()
  splash = CreateFrame("Frame", nil, UIParent)
  splash:SetSize(460, 220)
  splash:SetFrameStrata("HIGH")
  splash:EnableMouse(false)
  -- (the test reads these two: the headline and the line under it)
  splash.title = splash:CreateFontString(nil, "OVERLAY", BT.Font("GameFontNormalHuge"))
  splash.title:SetPoint("TOP", 0, -118)
  splash.title:SetShadowOffset(2, -2)
  splash.text = splash:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlightLarge"))
  splash.text:SetPoint("TOP", splash.title, "BOTTOM", 0, -6)
  splash.text:SetShadowOffset(1, -1)
  local function tex(layer, file, add)
    local t = splash:CreateTexture(nil, layer)
    t:SetTexture(file)
    if add then t:SetBlendMode("ADD") end
    t:SetPoint("CENTER", splash, "TOP", 0, -58)
    return t
  end
  splash.ring = tex("BACKGROUND", FX .. "glow", true)
  splash.disc = tex("BORDER", DISC)
  splash.seal = tex("ARTWORK", SKULL)
  splash.flash = tex("OVERLAY", FX .. "glow", true)
  splash.sparks = {}
  for i = 1, SPARKS do splash.sparks[i] = tex("OVERLAY", FX .. "spark", true) end
  splash:Hide()
  splash:SetScript("OnUpdate", function(self, dt)
    local s = showing
    if not s then self:Hide(); return end
    s.t = s.t + dt
    local t, tier = s.t, s.tier
    local r, g, b = tier.color[1], tier.color[2], tier.color[3]
    -- the whole splash fades in fast and out at the end; a shake at the blow
    local alpha = math.min(1, t / .08, (LAND + HOLD + OUT - t) / OUT)
    self:SetAlpha(math.max(0, alpha))
    local qx, qy = 0, 0
    if t > LAND and t < LAND + .5 then
      local d = math.exp(-(t - LAND) * 9) * tier.shake
      qx, qy = d * math.sin((t - LAND) * 61), d * math.cos((t - LAND) * 47) * .7
    end
    local p1, p2, x, y = s.point[1], s.point[2], s.point[3], s.point[4]
    self:ClearAllPoints()
    self:SetPoint(p1, UIParent, p2, x + qx, y + qy)
    -- the seal: falls from big and see-through, strikes, springs back
    local fall = t / LAND
    local size = 92 * tier.seal
    local scale = fall < 1 and (2.6 - 1.6 * ease(fall)) or (1 + .12 * math.exp(-(t - LAND) * 10) * math.cos((t - LAND) * 30))
    self.seal:SetSize(size * scale, size * scale)
    self.seal:SetAlpha(math.min(1, fall * 1.4))
    self.disc:SetSize(size * scale * 1.18, size * scale * 1.18)
    self.disc:SetVertexColor(r * .25, g * .2, b * .2, .9 * math.min(1, fall * 1.4))
    -- flash and ring of light at the blow
    local since = t - LAND
    self.flash:SetVertexColor(1, .95, .85)
    self.flash:SetSize(size * 2.2, size * 2.2)
    self.flash:SetAlpha(since > 0 and math.max(0, 1 - since / .25) or 0)
    local ring = since > 0 and ease(since / .7) or 0
    self.ring:SetSize(size + 330 * ring, size + 330 * ring)
    self.ring:SetVertexColor(r, g, b)
    self.ring:SetAlpha(since > 0 and (1 - ring) * .9 or 0)
    -- sparks thrown out from the seal, pulled down, fading
    for i, sp in ipairs(self.sparks) do
      local v = s.sparkData[i]
      if v and since > 0 and since < v.life then
        local u = since
        local px = v.vx * u * math.exp(-u * 1.6)
        local py = v.vy * u * math.exp(-u * 1.6) - 380 * u * u
        sp:ClearAllPoints()
        sp:SetPoint("CENTER", self, "TOP", px, -58 + py)
        sp:SetSize(v.size, v.size)
        sp:SetVertexColor(r, g, b)
        sp:SetAlpha(1 - u / v.life)
        sp:Show()
      else
        sp:Hide()
      end
    end
    -- the headline slams down after the blow; the line fades in under it
    local w = (t - WORD) / .18
    self.title:SetAlpha(math.max(0, math.min(1, w * 1.5)))
    if self.title.SetScale then self.title:SetScale(w < 1 and (1.8 - .8 * ease(w)) or 1) end
    self.title:SetTextColor(r, g, b)
    self.text:SetAlpha(math.max(0, math.min(1, (t - WORD - .2) / .3)))
    if t >= LAND + HOLD + OUT then
      showing = nil
      self:Hide()
      K.Next()
    end
  end)
end

local function start(item)
  showing = item
  item.t = 0
  item.point = { BT.Alerts.BannerPoint() }
  item.sparkData = {}
  for i = 1, item.tier.sparks do
    local a = math.random() * math.pi * 2
    local speed = 260 + math.random() * 320
    item.sparkData[i] = { vx = math.cos(a) * speed, vy = math.sin(a) * speed * .8 + 120, life = .55 + math.random() * .4,
      size = 8 + math.random() * 10 }
  end
  splash.title:SetText(item.title)
  splash.text:SetText(item.text)
  splash:SetAlpha(0)
  splash:Show()
end
-- the next one waiting, once no banner is up (checked again in a moment)
function K.Next()
  if showing or #queue == 0 then return end
  if BT.Alerts.Busy and BT.Alerts.Busy() then BT.After(.5, K.Next); return end
  start(table.remove(queue, 1))
end
function K.Splash(title, text, level)
  if not CreateFrame or not UIParent then return end
  if not splash then build() end
  local tier = TIERS[level >= 15 and 3 or level >= 10 and 2 or 1]
  if #queue >= 4 then table.remove(queue, 1) end
  queue[#queue + 1] = { title = title, text = text, tier = tier }
  K.Next()
end
-- (the old name, kept for anything that still calls it)
function K.Toast(title, text) K.Splash(title, text, 5) end
local function chat(text)
  if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffd8423f" .. L.ks_tag .. "|r " .. text) end
end

-- ---------------------------------------------------------------------------
--  What a kill means: a player's streak, the guild's count in that zone
-- ---------------------------------------------------------------------------
function K.Kill(name, count, zone, test)
  if not on() and not test then return end
  local who = BT.PlayerTag(name, { noLevel = true })
  local me = BT.IsMe(name)
  if count == 3 then
    chat(me and BT.Lf("ks_three_me", zone) or BT.Lf("ks_three", who, zone))
  elseif PERSONAL[count] or (count > 25 and count % 5 == 0) then
    K.Splash(L.ks_title, me and BT.Lf("ks_streak_me", count) or BT.Lf("ks_streak", who, count), count)
  end
  if zone == "" then return end
  local z = zones[zone] or { times = {}, shown = 0 }
  zones[zone] = z
  local t = BT.Now()
  z.times[#z.times + 1] = t
  while #z.times > 0 and t - z.times[1] > WINDOW do table.remove(z.times, 1) end
  if #z.times == 1 then z.shown = 0 end                -- a quiet spell: the count starts over
  for _, mark in ipairs(ZONE) do
    if #z.times >= mark and z.shown < mark then
      z.shown = mark
      K.Splash(L.ks_zone_title, BT.Lf("ks_zone", #z.times, zone), mark >= 50 and 15 or mark >= 25 and 10 or 5)
    end
  end
end
function K.Ended(name, count, zone, test)
  if (not on() and not test) or count < 5 then return end
  chat(BT.IsMe(name) and BT.Lf("ks_end_me", count) or BT.Lf("ks_end", BT.PlayerTag(name, { noLevel = true }), count))
end

-- ---------------------------------------------------------------------------
--  My killing blows and my death
-- ---------------------------------------------------------------------------
local HOSTILE = (COMBATLOG_OBJECT_REACTION_HOSTILE or 0x40)
local function openWorld()
  if not IsInInstance then return true end
  local inside, kind = IsInInstance()
  return not (inside and (kind == "pvp" or kind == "arena"))
end
function K.MyKill()
  if not openWorld() then return end
  streak = streak + 1
  local zone = zoneName()
  K.Kill(BT.me or UnitName("player"), streak, zone)
  if BT.InGuild() then BT.Comms.Broadcast("KS", tostring(streak), zone) end
end
function K.MyDeath()
  local lost = streak
  streak = 0
  if lost >= 5 then
    K.Ended(BT.me or UnitName("player"), lost, zoneName())
    if BT.InGuild() then BT.Comms.Broadcast("KSE", tostring(lost), zoneName()) end
  end
end

local f = CreateFrame and CreateFrame("Frame")
if f then
  -- (the combat log only where the client allows it, as in Bounty.lua)
  if CombatLogGetCurrentEventInfo and issecretvalue == nil then pcall(f.RegisterEvent, f, "COMBAT_LOG_EVENT_UNFILTERED") end
  pcall(f.RegisterEvent, f, "PLAYER_DEAD")
  f:SetScript("OnEvent", function(_, event)
    if not BT.db then return end
    if event == "PLAYER_DEAD" then K.MyDeath(); return end
    if not CombatLogGetCurrentEventInfo then return end
    local _, sub, _, src, _, _, _, dest, _, destFlags = CombatLogGetCurrentEventInfo()
    if sub ~= "PARTY_KILL" or not dest or (issecretvalue and (issecretvalue(src) or issecretvalue(dest))) then return end
    if src ~= UnitGUID("player") or not dest:find("^Player%-") then return end
    if bit and bit.band and destFlags and bit.band(destFlags, HOSTILE) == 0 then return end
    K.MyKill()
  end)
end

local function fromGuild(sender, dist)
  return dist == "GUILD" and not BT.IsMe(sender) and BT.roster[BT.Short(sender)] ~= nil
    and BT.Security.Budget("ks:" .. sender, 30, 60)
end
BT.Comms.On("KS", function(sender, dist, gk, count, zone)
  if not fromGuild(sender, dist) then return end
  count = tonumber(count)
  if not count or count < 1 or count > 999 or count % 1 ~= 0 then return end
  K.Kill(BT.Short(sender), count, clean(zone))
end)
BT.Comms.On("KSE", function(sender, dist, gk, count, zone)
  if not fromGuild(sender, dist) then return end
  count = tonumber(count)
  if not count or count < 1 or count > 999 then return end
  K.Ended(BT.Short(sender), math.floor(count), clean(zone))
end)

-- /bt streak test: what a streak looks like (nothing is sent)
function K.Test()
  local me = BT.me or "?"
  local mate = "Krauss Elmheim"
  local zone = zoneName() ~= "" and zoneName() or "Hillsbrad Foothills"
  local saved = zones
  zones = {}
  local steps = {
    function() K.Kill(mate, 3, "", true) end,
    function() K.Kill(me, 5, "", true) end,
    function() K.Kill(mate, 10, "", true) end,
    function() for _ = 1, 10 do K.Kill(mate, 1, zone, true) end end,
    function() K.Ended(mate, 31, zone, true); zones = saved end,
  }
  for i, step in ipairs(steps) do BT.After((i - 1) * 1.5, step) end
end
function K.Preview() K.Test() end

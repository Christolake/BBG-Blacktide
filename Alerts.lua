local ADDON, BT = ...

-- ============================================================================
--  Alerts: wide cinematic banner (crest + big title + centered text) and the
--  detectors that trigger it.
--
--  Alert fields: { title = "BIG TITLE", text = "body (may contain \n)",
--                  icon = texture or nil (guild crest), sound = kind,
--                  chat = optional shorter text for the chat echo }
-- ============================================================================
local A = {}
BT.Alerts = A

local SIZES = { 0.8, 1.0, 1.25 }
local POS = { { "TOP", 0, -120 }, { "CENTER", 0, 180 }, { "BOTTOM", 0, 240 } }
local RED = BT.UI.colors.edge          -- thin lines and glow (follows the guild theme)
local GOLD_NAME = "|cffffb21a"         -- highlighted player name

local queue, current, f = {}, nil, nil

-- ---------------------------------------------------------------------------
--  Sound
-- ---------------------------------------------------------------------------
local function snd(name, fallback)
  return (SOUNDKIT and SOUNDKIT[name]) or fallback
end

function BT.PlaySound(kind)
  local ids = {
    level = 888,
    epic = snd("UI_EPICLOOT_TOAST", 878),
    legendary = snd("UI_LEGENDARY_LOOT_TOAST", 878),
    mount = snd("IG_QUEST_LIST_COMPLETE", 878),
    milestone = snd("READY_CHECK", 8960),
    officer = snd("RAID_WARNING", 8959),
    welcome = snd("IG_PLAYER_INVITE", 880),
    bounty_new = snd("RAID_WARNING", 8959),
    bounty_claimed = snd("PVP_THROUGH_QUEUE", 8459),
  }
  local id = ids[kind or "welcome"] or 880
  pcall(PlaySound, id)
end

-- ---------------------------------------------------------------------------
--  Banner frame
-- ---------------------------------------------------------------------------
local function gradient(tex, orientation, r, g, b, a1, a2)
  local ok = pcall(function()
    tex:SetColorTexture(1, 1, 1, 1)
    tex:SetGradient(orientation, CreateColor(r, g, b, a1), CreateColor(r, g, b, a2))
  end)
  if not ok then tex:SetColorTexture(r, g, b, (a1 + a2) / 2) end
end

local function onUpdate(self, el)
  if A.unlocked then self:SetAlpha(1) end
  -- glow pulse
  self.pulse = (self.pulse or 0) + el
  if self.glow then self.glow:SetAlpha(0.35 + 0.2 * math.sin(self.pulse * 2.2)) end
  if A.unlocked or not current then return end
  current.t = current.t + el
  local t, dur = current.t, current.dur
  local a
  if t < 0.35 then
    a = t / 0.35
  elseif t < dur - 0.7 then
    a = 1
  elseif t < dur then
    a = (dur - t) / 0.7
  else
    self:Hide()
    current = nil
    A.Next()
    return
  end
  self:SetAlpha(a)
end

local function setFont(fs, path, size, flags)
  local ok = fs:SetFont(path, size, flags or "")
  if not ok then fs:SetFont(STANDARD_TEXT_FONT, size, flags or "") end
end

local function build()
  f = CreateFrame("Frame", "BlacktideAlertFrame", UIParent)
  f:SetSize(780, 140)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:EnableMouse(false)
  f:Hide()

  -- dark band: fades in from both sides
  f.bgL = f:CreateTexture(nil, "BACKGROUND")
  f.bgL:SetPoint("TOPLEFT")
  f.bgL:SetPoint("BOTTOMLEFT")
  f.bgL:SetWidth(390)
  gradient(f.bgL, "HORIZONTAL", 0.02, 0.01, 0.01, 0, 0.9)
  f.bgR = f:CreateTexture(nil, "BACKGROUND")
  f.bgR:SetPoint("TOPRIGHT")
  f.bgR:SetPoint("BOTTOMRIGHT")
  f.bgR:SetWidth(390)
  gradient(f.bgR, "HORIZONTAL", 0.02, 0.01, 0.01, 0.9, 0)

  -- thin top / bottom lines, also fading at the ends
  f.lines = {}
  local function line(point)
    local l = f:CreateTexture(nil, "ARTWORK")
    f.lines[#f.lines + 1] = { l, 0, 1 }
    l:SetPoint(point .. "LEFT", 0, 0)
    l:SetWidth(390)
    l:SetHeight(2)
    gradient(l, "HORIZONTAL", RED[1], RED[2], RED[3], 0, 1)
    local r = f:CreateTexture(nil, "ARTWORK")
    f.lines[#f.lines + 1] = { r, 1, 0 }
    r:SetPoint(point .. "RIGHT", 0, 0)
    r:SetWidth(390)
    r:SetHeight(2)
    gradient(r, "HORIZONTAL", RED[1], RED[2], RED[3], 1, 0)
  end
  line("TOP")
  line("BOTTOM")

  -- glow behind the crest
  f.glow = f:CreateTexture(nil, "ARTWORK", nil, 1)
  f.glow:SetTexture("Interface\\Cooldown\\star4")
  f.glow:SetBlendMode("ADD")
  f.glow:SetSize(230, 230)
  f.glow:SetVertexColor(RED[1], 0.35, 0.25)
  f.glow:SetPoint("CENTER", f, "LEFT", 112, 0)

  f.icon = f:CreateTexture(nil, "OVERLAY")
  f.icon:SetSize(112, 112)
  f.icon:SetPoint("LEFT", 54, 0)

  f.title = f:CreateFontString(nil, "OVERLAY")
  setFont(f.title, "Fonts\\MORPHEUS.TTF", 34, "")
  f.title:SetPoint("TOP", f, "TOP", 85, -20)
  f.title:SetWidth(580)
  f.title:SetJustifyH("CENTER")
  f.title:SetTextColor(0.99, 0.92, 0.74)
  f.title:SetShadowColor(0, 0, 0, 1)
  f.title:SetShadowOffset(2, -2)

  f.text = f:CreateFontString(nil, "OVERLAY")
  setFont(f.text, STANDARD_TEXT_FONT, 15, "")
  f.text:SetPoint("TOP", f.title, "BOTTOM", 0, -8)
  f.text:SetWidth(580)
  f.text:SetJustifyH("CENTER")
  f.text:SetJustifyV("TOP")
  f.text:SetTextColor(0.96, 0.93, 0.86)
  f.text:SetShadowColor(0, 0, 0, 1)
  f.text:SetShadowOffset(1, -1)

  f:SetScript("OnDragStart", function(s) if A.unlocked then s:StartMoving() end end)
  f:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local p, _, rp, x, y = s:GetPoint()
    BT.db.alertPoint = { p, rp, x, y }
  end)
  f:SetScript("OnUpdate", onUpdate)
end

local function place()
  f:ClearAllPoints()
  local cp = BT.db.alertPoint
  if cp then
    f:SetPoint(cp[1], UIParent, cp[2], cp[3], cp[4])
  else
    local p = POS[BT.db.alertPos] or POS[1]
    f:SetPoint(p[1], UIParent, p[1], p[2], p[3])
  end
  f:SetScale(SIZES[BT.db.alertSize] or 1)
end

local function layout(a)
  for _, ln in ipairs(f.lines) do gradient(ln[1], "HORIZONTAL", RED[1], RED[2], RED[3], ln[2], ln[3]) end
  f.glow:SetVertexColor(RED[1], RED[2], RED[3])
  f.icon:SetTexture(a.icon or BT.Config.logo)
  f.title:SetText(a.title or "BLACKTIDE")
  f.text:SetText(a.text or "")
  local th, bh = f.title:GetStringHeight() or 34, f.text:GetStringHeight() or 16
  f:SetHeight(math.max(140, 20 + th + 8 + bh + 26))
end

function A.Next()
  if current or A.unlocked or not BT.db then return end
  if BT.db.alertHideCombat and InCombatLockdown() then return end
  local a = table.remove(queue, 1)
  if not a then return end
  if not f then build() end
  place()
  layout(a)
  local len = #(a.text or "")
  current = { t = 0, dur = (BT.db.alertDuration or 6) + math.min(6, math.floor(len / 70)) }
  f:SetAlpha(0)
  f:Show()
  if BT.db.alertSound then BT.PlaySound(a.sound) end
end

-- chat echo, like Por la Ñ: small crest + colored title + text (no [Blacktide] prefix)
local function chatEcho(a)
  local line = "|T" .. BT.Config.logo .. ":18|t |cffe8c477" .. (a.title or "") .. "|r " .. (a.chat or a.text or "")
  if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(line) end
end

function A.Push(a)
  if not BT.db then return end
  if BT.db.alertChat then chatEcho(a) end
  if not BT.db.alerts then return end
  if #queue >= 6 then table.remove(queue, 1) end
  queue[#queue + 1] = a
  A.Next()
end

BT.On("PLAYER_REGEN_ENABLED", function() A.Next() end)

function A.SetUnlocked(v)
  if not BT.db then return end
  if not f then build() end
  A.unlocked = v and true or false
  if A.unlocked then
    place()
    layout({ title = "BLACKTIDE", text = BT.L.alert_unlocked })
    f:EnableMouse(true)
    f:SetAlpha(1)
    f:Show()
    BT.Print(BT.L.alert_unlocked)
  else
    f:EnableMouse(false)
    f:Hide()
    current = nil
  end
end

function A.ResetPosition()
  BT.db.alertPoint = nil
  if f and f:IsShown() then place() end
end

-- ---------------------------------------------------------------------------
--  Login alert: "THE TIDE IS RISING" / Welcome back, Name / guild message
-- ---------------------------------------------------------------------------
local function currentMotd()
  local m = GetGuildRosterMOTD and GetGuildRosterMOTD() or nil
  if type(m) == "string" and not (issecretvalue and issecretvalue(m)) then
    m = m:gsub("^%s+", ""):gsub("%s+$", "")
    if m ~= "" then return m end
  end
  return nil
end

local function welcomeAlert(motd)
  local name = BT.me or UnitName("player") or "?"
  local hello = BT.Lf("alert_welcome_back", GOLD_NAME .. name .. "|r")
  local text = hello
  if motd and motd ~= "" then text = hello .. "\n\n" .. motd:sub(1, 240) end
  local cfg = BT.MyGuildCfg()
  local title = BT.L.alert_t_welcome
  if cfg and not cfg.welcomeTitle then title = (cfg.displayName or ""):upper() end
  return {
    title = title,
    text = text,
    chat = hello,
    sound = "welcome",
  }
end

function A.Test()
  A.Push(welcomeAlert(BT.L.sample_motd))
end

local welcomed = false
local function tryWelcome(final)
  if welcomed or not BT.db then return end
  local cfg = BT.MyGuildCfg()
  if not cfg then return end
  local motd = currentMotd()
  if not motd and not final then return end   -- give the MOTD a moment to arrive
  welcomed = true
  A.Push(welcomeAlert(motd))
end

BT.On("PLAYER_LOGIN", function()
  BT.After(4, function() tryWelcome(false) end)
  BT.After(9, function() tryWelcome(true) end)
end)

BT.On("GUILD_MOTD", function()
  if not welcomed and BT.me then BT.After(1, function() tryWelcome(false) end) end
end)

-- ============================================================================
--  Detectors (everything announced by the local player)
-- ============================================================================
local function myAnn()
  local t = BT.db.announced
  local me = BT.me or UnitName("player")
  t[me] = t[me] or { lvl = {} }
  t[me].lvl = t[me].lvl or {}
  return t[me]
end

local function broadcastAllowed()
  return not BT.db.alertSilent
end

-- --- Level milestones -------------------------------------------------------
BT.On("PLAYER_LEVEL_UP", function(_, newLevel)
  newLevel = tonumber(newLevel)
  local cfg = BT.MyGuildCfg()
  if not cfg or not newLevel then return end
  local isMilestone = false
  for _, l in ipairs(cfg.milestones.levels) do
    if l == newLevel then isMilestone = true end
  end
  if not isMilestone then return end
  local an = myAnn()
  if an.lvl[newLevel] then return end
  an.lvl[newLevel] = true
  A.Push({ title = BT.L.alert_t_level, text = BT.Lf("alert_level_self", newLevel), sound = "level" })
  if broadcastAllowed() then BT.Comms.Broadcast("L", newLevel) end
end)

BT.Comms.On("L", function(sender, dist, gk, level)
  level = tonumber(level)
  if not level or level < 1 or level > 100 then return end
  A.Push({ title = BT.L.alert_t_level, text = BT.Lf("alert_level", sender, level), sound = "level" })
end)

-- --- First epic / legendary item --------------------------------------------
local function scanEquipment()
  local hasEpic, hasLeg, epicId, legId = false, false, nil, nil
  for slot = 1, 19 do
    local q = GetInventoryItemQuality and GetInventoryItemQuality("player", slot)
    if q == 4 then
      hasEpic = true
      epicId = epicId or (GetInventoryItemID and GetInventoryItemID("player", slot))
    elseif q == 5 then
      hasLeg = true
      legId = legId or (GetInventoryItemID and GetInventoryItemID("player", slot))
    end
  end
  return hasEpic, hasLeg, epicId, legId
end

local function itemIcon(id)
  if id and id > 0 and C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
end

local function checkEquipment()
  if not BT.db.seeded[BT.me or ""] then return end
  if not BT.MyGuildCfg() then return end
  local an = myAnn()
  local hasEpic, hasLeg, epicId, legId = scanEquipment()
  if hasLeg and not an.legendary then
    an.legendary = true
    an.epic = true
    A.Push({ title = BT.L.alert_t_legendary, text = BT.L.alert_legendary_self, sound = "legendary", icon = itemIcon(legId) })
    if broadcastAllowed() then BT.Comms.Broadcast("E", 5, legId or 0) end
  elseif hasEpic and not an.epic then
    an.epic = true
    A.Push({ title = BT.L.alert_t_epic, text = BT.L.alert_epic_self, sound = "epic", icon = itemIcon(epicId) })
    if broadcastAllowed() then BT.Comms.Broadcast("E", 4, epicId or 0) end
  end
end

local equipTimer
BT.On("PLAYER_EQUIPMENT_CHANGED", function()
  if equipTimer then return end
  equipTimer = true
  BT.After(1.5, function()
    equipTimer = nil
    checkEquipment()
  end)
end)

BT.Comms.On("E", function(sender, dist, gk, quality, itemId)
  quality, itemId = tonumber(quality), tonumber(itemId)
  local leg = (quality == 5)
  A.Push({
    title = leg and BT.L.alert_t_legendary or BT.L.alert_t_epic,
    text = BT.Lf(leg and "alert_legendary" or "alert_epic", sender),
    sound = leg and "legendary" or "epic",
    icon = itemIcon(itemId),
  })
end)

-- --- Riding skill -----------------------------------------------------------
local function knowsSpell(id)
  if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(id) end
  if IsPlayerSpell then return IsPlayerSpell(id) end
  if IsSpellKnown then return IsSpellKnown(id) end
  return false
end

local function anyKnown(list)
  for _, id in ipairs(list or {}) do
    if knowsSpell(id) then return true end
  end
  return false
end

local function checkMount(silent)
  local cfg = BT.MyGuildCfg()
  if not cfg or not cfg.ridingSpells then return end
  local an = myAnn()
  if anyKnown(cfg.ridingSpells.epicmount) and not an.epicmount then
    an.epicmount = true
    an.mount = true
    if not silent then
      A.Push({ title = BT.L.alert_t_mount, text = BT.L.alert_epicmount_self, sound = "mount" })
      if broadcastAllowed() then BT.Comms.Broadcast("M", "epic") end
    end
  elseif anyKnown(cfg.ridingSpells.mount) and not an.mount then
    an.mount = true
    if not silent then
      A.Push({ title = BT.L.alert_t_mount, text = BT.L.alert_mount_self, sound = "mount" })
      if broadcastAllowed() then BT.Comms.Broadcast("M", "basic") end
    end
  end
end

local mountTimer
local function queueMountCheck()
  if mountTimer or not BT.db or not BT.db.seeded[BT.me or ""] then return end
  mountTimer = true
  BT.After(2, function()
    mountTimer = nil
    checkMount(false)
  end)
end
BT.On("SPELLS_CHANGED", queueMountCheck)
BT.On("LEARNED_SPELL_IN_SKILL_LINE", queueMountCheck)

BT.Comms.On("M", function(sender, dist, gk, kind)
  local key = (kind == "epic") and "alert_epicmount" or "alert_mount"
  A.Push({ title = BT.L.alert_t_mount, text = BT.Lf(key, sender), sound = "mount" })
end)

-- --- Seeding (existing epics / mounts / levels are not announced on first run)
BT.On("PLAYER_LOGIN", function()
  BT.After(9, function()
    local me = BT.me
    if BT.db.seeded[me] then return end
    local an = myAnn()
    local hasEpic, hasLeg = scanEquipment()
    if hasEpic or hasLeg then an.epic = true end
    if hasLeg then an.legendary = true end
    checkMount(true)
    local lvl = UnitLevel("player")
    local cfg = BT.MyGuildCfg()
    if cfg then
      for _, l in ipairs(cfg.milestones.levels) do
        if lvl >= l then an.lvl[l] = true end
      end
    end
    BT.db.seeded[me] = true
  end)
end)

-- --- Guild member-count milestones ------------------------------------------
local pendingMilestone
BT.On("GUILD_ROSTER_UPDATE", function()
  local cfg = BT.MyGuildCfg()
  if not cfg or BT.rosterCount == 0 then return end
  local shown = BT.db.shownMilestones[cfg.key]
  local first = (shown == nil)
  if first then
    shown = {}
    BT.db.shownMilestones[cfg.key] = shown
  end
  local total = BT.rosterCount
  local highest
  for _, m in ipairs(cfg.milestones.members) do
    if total >= m and not shown[m] then
      shown[m] = true
      highest = m
    end
  end
  if first or not highest then return end   -- first run: only record
  local mark = highest
  pendingMilestone = mark
  BT.After(math.random() * 4, function()
    if pendingMilestone ~= mark then return end
    pendingMilestone = nil
    A.Push({ title = BT.L.alert_t_milestone, text = BT.Lf("alert_members", mark), sound = "milestone" })
    BT.Comms.Broadcast("S", mark)
  end)
end)

BT.Comms.On("S", function(sender, dist, gk, count)
  count = tonumber(count)
  if not count then return end
  local shown = BT.db.shownMilestones[gk]
  if shown then shown[count] = true end
  if pendingMilestone == count then
    pendingMilestone = nil
    A.Push({ title = BT.L.alert_t_milestone, text = BT.Lf("alert_members", count), sound = "milestone" })
  end
end)

-- --- Officer announcements ---------------------------------------------------
local function trim(s) return ((s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

-- community = true: every allied guild of the BBG Community sees it too.
function A.SendAnnouncement(text, community)
  text = trim(text)
  if text == "" or not BT.IsOfficerSelf() then return false end
  text = BT.Clip(text, 180)
  BT.Comms.Broadcast("A", text)
  if community then BT.Comms.Community("AC", text) end
  A.Push({ title = BT.L.alert_t_officer, text = text, sound = "officer" })
  return true
end

-- Announcement from an officer of an allied guild (own guild got "A").
-- Announcement from an allied guild (authenticated sender, see Comms.lua).
-- The banner title says it comes from an allied guild, never "officer" of
-- mine, and at most one banner per guild every 2 minutes.
BT.Comms.On("AC", function(sender, dist, gk, text)
  if BT.Comms.fromChannel ~= "community" or BT.Comms.fromOwn or not text or text == "" then return end
  local g = BT.Comms.fromGuild
  if not BT.Network or not BT.Network.ShowsBanners(g) then return end
  if not BT.Comms.Allow("AC:" .. g:lower(), 1, 120) then return end
  text = BT.Clip((text:gsub("[|%c]", "/")), 180)
  A.Push({
    title = BT.L.alert_t_ally,
    text = text .. "\n|cffbbbbbb- " .. BT.Network.ColoredGuild(g) .. " |cffbbbbbb(" .. BT.SafeName(sender) .. ")|r",
    sound = "officer",
  })
end)

BT.Comms.On("A", function(sender, dist, gk, text)
  if dist ~= "GUILD" or not BT.IsOfficerName(sender) or not text or text == "" then return end
  A.Push({ title = BT.L.alert_t_officer, text = BT.Clip((text:gsub("[|%c]", "/")), 180), sound = "officer" })
end)

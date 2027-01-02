local ADDON, BT = ...

BT.handlers = {}
BT.roster = {}
BT.rosterCount = 0

-- ============================================================================
--  Event dispatcher
-- ============================================================================
local frame = CreateFrame("Frame")
BT.eventFrame = frame

local seenErrors = {}
-- Errors are shown once, and the last ones are kept for bug reports
-- (/bt bug): session list + the last 15 in the saved data.
-- quiet: record for /bt bug only, without the chat line (non-fatal diagnostics).
BT.errors = {}
function BT.Err(where, err, quiet)
  local key = tostring(where) .. tostring(err)
  if seenErrors[key] then return end
  seenErrors[key] = true
  local line = tostring(where) .. ": " .. tostring(err)
  BT.errors[#BT.errors + 1] = line
  if BT.db then
    BT.db.errorLog = BT.db.errorLog or {}
    table.insert(BT.db.errorLog, { t = time and time() or 0, v = BT.Config.version, e = line:sub(1, 300) })
    while #BT.db.errorLog > 15 do table.remove(BT.db.errorLog, 1) end
  end
  if DEFAULT_CHAT_FRAME and not quiet then
    DEFAULT_CHAT_FRAME:AddMessage("|cffd8423fBlacktide error (" .. tostring(where) .. "):|r " .. tostring(err) ..
      "  |cffddd6cc(/bt bug)|r")
  end
end

function BT.On(event, fn)
  if not BT.handlers[event] then
    BT.handlers[event] = {}
    local ok = pcall(frame.RegisterEvent, frame, event)
    if not ok then BT.handlers[event].unknown = true end
  end
  table.insert(BT.handlers[event], fn)
end

-- Opt-in wall time, local to this session. Never retain event arguments.
local peaks,probe
function BT.PerfEnd(label,start)
  if not peaks or not start then return end
  local ms=debugprofilestop()-start
  if ms>(peaks[label] or 0) then peaks[label]=ms end
end
function BT.PerfStart()
  if peaks then return debugprofilestop() end
end
function BT.Perf()
  if not debugprofilestop then BT.Print("debugprofilestop: N/A");return end
  if peaks then
    probe:SetScript("OnUpdate",nil);probe:Hide()
    local data,keys=peaks,{}
    peaks=nil
    for k in pairs(data) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)return data[a]>data[b] end)
    BT.Print(BT.L.perf_end)
    for i,key in ipairs(keys) do
      if i<=6 or key=="Relic.Update" then
        BT.Print(("%s  %.2f ms"):format(key,data[key]))
      end
    end
    return
  end
  probe=probe or CreateFrame("Frame")
  peaks={}
  local elapsed=0
  probe:SetScript("OnUpdate",function(_,dt)
    if elapsed>0 then peaks.FRAME=math.max(peaks.FRAME or 0,dt*1000) end
    elapsed=elapsed+dt
    if elapsed>=60 then BT.Perf() end
  end)
  probe:Show()
  BT.Print(BT.L.perf_start)
end

frame:SetScript("OnEvent", function(_, event, ...)
  local list = BT.handlers[event]
  if not list then return end
  local start=peaks and debugprofilestop()
  for i = 1, #list do
    local ok, err = pcall(list[i], event, ...)
    if not ok then BT.Err(event, err) end
  end
  if start then BT.PerfEnd(event,start) end
end)

-- ============================================================================
--  Saved variables
-- ============================================================================
BT.defaults = {
  diceColor=true, diceIcons=true, diceBonus=true, diceAnimate=true, diceSound=false, diceOthers=false,
  lootRollAnnounce=true, lootRollAuto=true,   -- Master Loot: steps in raid chat (for raiders without the addon); its window opens with the loot
  lang = "auto",
  gamepad = "auto",          -- auto / on / off
  emblemChat = true,
  mentionHighlight = true,
  mentionPlain = true,
  mentionNotice = true,
  mentionSound = true,
  emblemBubbles = true,
  emblemSize = "shield",     -- logo size in chat frames: "shield" (1 line), 1 normal, 2 large, 3 huge (about 3 chat lines)
  joinBatch = 10,            -- group a wave of new members in one banner at this many (0 = off, 5 / 10 / 20 / 25)
  emblemBubbleSize = 3,      -- same choices for speech bubbles (false in older saves: starts as the chat size)
  alerts = true,
  alertSound = true,
  alertChannel = "Master",           -- the sound channel of the alerts (Settings)
  discordLabels = true,
  voiceReminders = true,
  quoteHighlight = true,
  alertSilent = false,
  companyAlerts = "banner",  -- the other guild's milestones: banner / chat / off
  alertHideCombat = true,
  alertSize = 2,             -- (old 3-step size: only used once to start alertScale)
  bgOpacity = 90,            -- window background opacity in percent (Rigging)
  alertScale = false,        -- banner HEIGHT in percent (50 .. 150): the banner's overall size
  alertWidth = 100,
  reopenLast = false,        -- open the main window where it was left (Rigging); off = from the start
  bountyBoard = true,        -- the Bounty Board module (Rigging can switch it off)
  voyagesOn = true,          -- the Voyages module          -- banner WIDTH in percent (50 .. 200), on its own        -- banner size in percent (50 .. 150); false = not chosen yet: starts from alertSize
  alertPos = 1,
  bossPosition = 0,
  bossCompact = false,
  alertDuration = 6,
  noticeEffect = "glow",
  minimap = true,
  minimapAngle = 215,
  roles = {},
  teamRequests = {},         -- the Spoils of War team change I asked for, per character (RaidTeams.lua)
  prof = {},
  recipes = {},
  favorites = {},
  favoriteCrafters = {},
  notes = {},
  collapsed = {},
  announced = {},
  seeded = {},
  shownMilestones = {},
  versions = {},
  -- bounty board
  bounties = {},
  deathsBy = {},
  seen = {},
  bountyShot = true,
  guildMap = false,
  guildMapConsent = false,
  grudgeLink = false,         -- work with Grudgekeeper (GrudgeLink.lua): off - the guild's bounties are Blacktide's own
  bountyNotices = true,       -- unread bounties and nearby-target minimap glow
  councilBookNotices = true,  -- personal: Officer Handbook badges
  inviteRecord = true,        -- officers: who invited whom is kept apart from the guild log (GuildLog.lua)
  councilDismissed = {},      -- local acknowledgement snapshots by character/guild
  bountySay = true,
  bstLiveConfirm = false,
  bstLiveProgress = false,
  bstLiveErrors = false,
  bstLiveRelay = false,
  chatCompactOnly = false, -- enable only after all Company clients update
  chatBridgeFullName = false, -- personal display preference for relay provenance
  wmNotify = false,           -- Company messages are quiet by default
  wmMentions = true,
  wmHistory = false,          -- local Company chat retention is opt-in
  wmPanel = true,             -- a "Fleet" panel in Whisper Messenger, when it is installed (WhisperLink.lua)           -- new bounties in guild chat for members without the addon (Network.lua)
  noteCompass = true,
  noteMini = true,
  noteAutoOpen = true,
  guildMapMini = true,       -- guild pins on the minimap (needs guildMap on)
  gmapStyle = "emblem",      -- guild map pins: "emblem" (guild tabard in class color) or "dot"
  plateGuilds = "allies",    -- guild names on friendly nameplates: "all", "allies" (mine + allied), "own"           -- guild members on my map / minimap (and share my position with my guild)         -- screenshot when a wanted player dies in front of me
  autoBounty = 3,            -- kills by the same player before offering a bounty (0 = off)
  bountyWarn = true,         -- chat warning when a wanted player is nearby
  bountyAlerts = true,       -- banner for new bounties / claimed bounties

  -- BBG Community
  community = { rev = 0, by = "", allies = {} },   -- set by officers, synced to the guild
  communityChat = true,      -- personal: show allied guilds' chat
  communitySeen = {},        -- guilds seen on the community channel
  guildTabards = {},         -- guild -> tabard (emblem + colors) shared on the channel
  senderGuild = {},          -- community sender -> guild (seen in game, or first claim)
  plateTags = true,          -- guild tag + emblem on friendly nameplates
  platePvPWho = "all",       -- faction + PvP rank badges on flagged players' nameplates: "all", "enemy" (other faction), "off"
  platePvPShow = "both",     -- which badges: "both", "faction", "rank"
  theme = nil,               -- last accent used ({ accent = {r,g,b} }), applied at load
  skin = "blacktide",        -- local presentation, never transmitted
}

local function merge(dst, src)
  for k, v in pairs(src) do
    if dst[k] == nil then
      if type(v) == "table" then
        dst[k] = {}
        merge(dst[k], v)
      else
        dst[k] = v
      end
    end
  end
end

BT.On("ADDON_LOADED", function(_, name)
  if name ~= ADDON then return end
  if not BlacktideDB or not next(BlacktideDB) then BlacktideDB = { setupPending = true } end
  merge(BlacktideDB, BT.defaults)
  -- Older builds persisted their tentacles default without recording
  -- whether the player picked it. Change that value once, never on reload.
  if not BlacktideDB.noticeGlowDefault then
    if BlacktideDB.noticeEffect=="tentacles" then BlacktideDB.noticeEffect="glow" end
    BlacktideDB.noticeGlowDefault=true
  end
  if BlacktideDB.guildMapConsent ~= true then BlacktideDB.guildMap = false end
  -- 1.3.13 dev: the PvP badges switch became two choices (who, which badges)
  if BlacktideDB.platePvP == false then BlacktideDB.platePvPWho = "off" end
  BlacktideDB.platePvP = nil
  BT.db = BlacktideDB
  -- Recruitment moved to Discord: discard obsolete applications and badges.
  BT.db.joinReq, BT.db.joinAskNever, BT.db.joinAskedAt, BT.db.councilJoinNotices=nil,nil,nil,nil
  for _,scope in pairs(BT.db.councilDismissed or {}) do
    if type(scope)=="table" then scope.guild=nil end
  end
  BT.db.authorityKey = nil   -- never on disk (0.8.0 - 0.8.3 saved it here): see Security.lua
  -- 90 % is the new default opacity: who still had the old default (78) moves to it, once
  if not BT.db.opacity90 then
    if BT.db.bgOpacity == 78 then BT.db.bgOpacity = 90 end
    BT.db.opacity90 = true
  end
  BT.MigrateNames()
  -- the accent last used (older saves kept tabard colours: those give way to
  -- blood red until the theme is worked out again after login)
  if BT.Skins then BT.Skins.Activate(BT.db) end
  if BT.UI and BT.UI.InitSkin then BT.UI.InitSkin() end
  BT.db.themeMode = nil
  BT.SetLanguage(BT.db.lang)
  BT.Comms.Init()
end)

-- ============================================================================
--  Helpers
-- ============================================================================
function BT.Print(msg)
  if DEFAULT_CHAT_FRAME then
    local icon = BT.db and BT.db.emblemChat==false and "" or "|T" .. BT.Config.logo .. ":16|t "
    DEFAULT_CHAT_FRAME:AddMessage(icon .. "|cffe3d8c4[Blacktide]|r " .. tostring(msg))
  end
end

-- Character names never contain "-" or spaces, so everything after them is a
-- realm. The guild lives on one realm, so the realm is always dropped: this
-- keeps "Name" and "Name-Realm" from showing up as two different players.
-- WoW Forever characters have two names ("Jaina Proudmoore"): keep every
-- word, only drop a "-Realm" suffix.
function BT.Short(name)
  if type(name) ~= "string" or name == "" then return "?" end
  local n = BT.Trim((name:gsub("%-[^%s%-]*$", "")))
  if n == "" then return name end
  return n
end

-- Name of a unit, with both names when the client gives them (UnitName may
-- return only the first one; the GUID lookup returns the full name).
function BT.UnitFullName(unit)
  local n = UnitName(unit)
  if type(n) ~= "string" or (issecretvalue and issecretvalue(n)) then return nil end
  local guid = BT.U(UnitGUID, unit)
  if guid and GetPlayerInfoByGUID then
    local ok, _, _, _, _, _, gn = pcall(GetPlayerInfoByGUID, guid)
    if ok and type(gn) == "string" and not (issecretvalue and issecretvalue(gn)) and #gn > #n then n = gn end
  end
  return BT.Short(n)
end

-- ---------------------------------------------------------------------------
--  Who am I: UnitName("player") may be only the first name. The full name is
--  found through the player GUID (or the guild roster) and saved data stored
--  under the short name is moved to the full one.
-- ---------------------------------------------------------------------------
BT.myNames = {}
local SELF_KEYED = { "prof", "notes", "roles", "favoriteCrafters", "announced", "seeded" }

function BT.IsMe(name)
  return name ~= nil and (name == BT.me or BT.myNames[name] == true)
end

function BT.SetMe(name)
  if not name or name == "" or name == "?" or name == BT.me then return end
  local old = BT.me
  BT.me = name
  BT.myNames[name] = true
  if not old or not BT.db then return end
  for _, key in ipairs(SELF_KEYED) do
    local t = BT.db[key]
    if type(t) == "table" and t[old] ~= nil and t[name] == nil then
      t[name], t[old] = t[old], nil
    end
  end
  for _, b in pairs(BT.db.bounties or {}) do
    if b.by == old then b.by = name end
    if b.payer == old then b.payer = name end
    if b.slainBy == old then b.slainBy = name end
  end
end

function BT.ResolveMe()
  local first = UnitName("player")
  if first then BT.myNames[first] = true end
  local full = BT.UnitFullName("player")
  if full and (not BT.me or #full > #BT.me) then BT.SetMe(full) end
end

-- Older versions stored some players as "Name-Realm". Merge them into "Name".
local NAME_KEYED = { "prof", "notes", "roles", "favoriteCrafters", "versions" }
function BT.MigrateNames()
  for _, key in ipairs(NAME_KEYED) do
    local t = BT.db[key]
    if type(t) == "table" then
      local moves = {}
      for k in pairs(t) do
        if type(k) == "string" and BT.Short(k) ~= k then moves[#moves + 1] = k end
      end
      for _, k in ipairs(moves) do
        local short, v = BT.Short(k), t[k]
        t[k] = nil
        if key == "prof" and type(t[short]) == "table" and type(v) == "table" then
          for pid, d in pairs(v) do
            local cur = t[short][pid]
            if not cur or (d.t or 0) > (cur.t or 0) then t[short][pid] = d end
          end
        elseif t[short] == nil then
          t[short] = v
        end
      end
    end
  end
end

-- Server time when available, so every member agrees on dates.
function BT.Now()
  if GetServerTime then
    local ok, t = pcall(GetServerTime)
    if ok and t then return t end
  end
  return time()
end

-- Cuts a string to at most n bytes without splitting a UTF-8 character.
function BT.Clip(s, n)
  s = tostring(s or "")
  if #s <= n then return s end
  local cut = n
  while cut > 0 do
    local b = s:byte(cut + 1)
    if not b or b < 0x80 or b >= 0xC0 then break end
    cut = cut - 1
  end
  return s:sub(1, cut)
end

function BT.Trim(s)
  return ((tostring(s or "")):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- WoW: Forever can hand addons "secret" values (in combat, for nameplates and
-- the like): testing or comparing one raises an error. BT.U calls a unit
-- function and returns its answer only when it is a plain value (a secret, or
-- an error, gives nil: "don't know" counts as no).
function BT.U(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, v = pcall(fn, ...)
  if not ok or (issecretvalue and issecretvalue(v)) then return nil end
  return v
end

-- Text from other players, for names: no escape codes / control characters.
function BT.SafeName(s, max)
  s = BT.Trim((tostring(s or ""):gsub("[|%c]", "")))
  return BT.Clip(s, max or 40)
end

-- Emblem image of a guild: its own (Config.guilds[..].crest, or
-- Config.crests for guilds approved through the signed list), else the
-- Blacktide emblem.
function BT.GuildEmblem(g)
  if type(g) ~= "string" or g == "" then return BT.Config.crest end
  local cfg = BT.GuildCfgByName(g)
  if cfg and cfg.crest then return cfg.crest end
  return (BT.Config.crests and BT.Config.crests[g:lower()]) or BT.Config.crest
end

-- Image on my guild's banners and chat lines: Blacktide keeps its logo;
-- every other guild shows its own emblem.
function BT.BannerIcon()
  local cfg = BT.MyGuildCfg()
  if cfg and cfg.key == "blacktide" then return BT.Config.logo end
  return BT.GuildEmblem(BT.GuildName())
end

-- nil means the evidence is incomplete. Never issue credentials in that state.
function BT.ChannelAccess(guild, name)
  if not guild or not name or not BT.HasSisterGuild() then return nil end
  if BT.Links and BT.Links.ChannelAccess then return BT.Links.ChannelAccess(guild, name) end
end

function BT.ChatAuthorBlocked(guild, name)
  return not (BT.Links and BT.Links.ChatAuthorAllowed and BT.Links.ChatAuthorAllowed(guild, name))
end

function BT.CompanyChatPaused()
  return not (BT.Links and BT.Links.ChatAllowed and BT.Links.ChatAllowed())
end

function BT.SameGuild(a, b)
  return type(a) == "string" and type(b) == "string" and a:lower() == b:lower()
end

-- Key for a player from ANOTHER realm: "Name-Realm" (realm without spaces or
-- dashes, as chat senders give it), so a cross-realm "Bob-Other" never shares
-- a key with a same-realm "Bob". (credit: CyberM00)
function BT.SenderKey(name, realm)
  if realm and realm ~= "" then
    name = tostring(name) .. "-" .. tostring(realm):gsub("[%s%-]", "")
  end
  return BT.SafeName(name, 60)
end

-- Where to whisper a guildmate: the roster's own name (keeps the realm of a
-- guildmate on a connected realm).
function BT.WhisperTarget(name)
  local r = name and BT.roster[name]
  return (r and r.full) or name
end

-- ---------------------------------------------------------------------------
--  Class and role icons
-- ---------------------------------------------------------------------------
-- Class icons: ours (Media/classes, no background); the game's class sheet
-- for anything else.
local CLASS_FILES = { WARRIOR = "warrior", PALADIN = "paladin", HUNTER = "hunter", ROGUE = "rogue", PRIEST = "priest",
                      SHAMAN = "shaman", MAGE = "mage", WARLOCK = "warlock", DRUID = "druid" }
function BT.SetClassIcon(tex, class)
  local file = class and CLASS_FILES[class]
  if file then
    tex:SetTexture("Interface\\AddOns\\Blacktide\\Media\\classes\\" .. file)
    tex:SetTexCoord(0, 1, 0, 1)
    return true
  end
  local tc = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
  if tc then
    tex:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
    tex:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
    return true
  end
  tex:SetTexCoord(0, 1, 0, 1)
  return false
end

-- Profession icons (the Discord set; development/profession_icon_assets.py):
-- the round badge for banners, or the design alone (small) for the Workshop.
-- By the game's skill line id; nil for the ones we have no art for.
local PROF_FILES = { [171] = "alchemy", [164] = "blacksmithing", [185] = "cooking", [333] = "enchanting",
  [202] = "engineering", [129] = "firstaid", [356] = "fishing", [182] = "herbalism", [165] = "leatherworking",
  [186] = "mining", [393] = "skinning", [197] = "tailoring" }
function BT.ProfessionIcon(id, small)
  local file = PROF_FILES[tonumber(id) or 0]
  return file and ("Interface\\AddOns\\" .. ADDON .. "\\Media\\professions\\" .. (small and "small\\" or "") .. file) or nil
end

-- Role icons: illustrated Horde set or original minimalist Blacktide set.
-- D is the sword (melee); R the bow (casters, hunters); DT, DH and TH are the
-- hybrid without its wings, its shield or its sword.
-- The four raid roles: Tank, Healer, DPS and Hybrid. Older codes (melee,
-- ranged, two-role pairs) read as DPS or Hybrid.
local ROLE_FILES = { T = "tank", H = "heal", D = "dps", Y = "hybrid", M = "dps", R = "dps",
  DT = "hybrid", DH = "hybrid", TH = "hybrid" }
function BT.RoleTexture(code)
  local minimal = BT.Skins and BT.Skins.Current().roleIcons == "minimal"
  return "Interface\\AddOns\\Blacktide\\Media\\roles\\" .. (minimal and "minimal\\" or "") .. (ROLE_FILES[code] or "dps")
end
function BT.SetRoleIcon(tex, code)
  tex:SetTexture(BT.RoleTexture(code))
  tex:SetTexCoord(0, 1, 0, 1)
end

-- Put a link in chat: into the open chat box, else open one with the link in
-- it (ChatEdit_InsertLink alone does nothing while no chat box is open - the
-- usual case with the mouse).
function BT.LinkToChat(link)
  if type(link) ~= "string" or link == "" then return false end
  if ChatEdit_InsertLink then
    local ok, done = pcall(ChatEdit_InsertLink, link)
    if ok and done then return true end
  end
  if ChatFrame_OpenChat then
    pcall(ChatFrame_OpenChat, link)
    return true
  end
  return false
end

function BT.ClassHex(classFile)
  local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
  if not c then return "|cffffffff" end
  return string.format("|cff%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
end

-- A player named in a banner: the name in the class colour followed by "(level)".
-- Class and level come from the guild roster; `info` supplies them for players
-- outside the guild: { class = "MAGE", level = 52, display = "name to show",
-- noLevel = true to leave the level out }. Gold when the class is not known.
function BT.PlayerTag(name, info)
  if not name then return "?" end
  info = info or {}
  local r = BT.roster and BT.roster[BT.Short(name)]
  local class = info.class or (r and r.class)
  local level = tonumber(info.level or (r and r.level))
  local known = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  local color = known and BT.ClassHex(class) or "|cffb89a62"
  -- (Spoils of War's example team: its characters in the addon's palette)
  local D = BT.RaidPointsDemo
  local example = D and D.NameColor and D.NameColor(name)
  if example then color = "|cff" .. example end
  local s = info.display and (color .. info.display .. "|r") or BT.FullName(name,color)
  if not info.noLevel and level and level > 0 then s = s .. " (" .. level .. ")" end
  return s
end

-- "December 19th" in English; the other languages keep their own order
-- ("19 de diciembre"). month is the localized month name.
-- Headings always read "December 19th"; moon=true gives "19th day of the
-- Twelfth Moon" (Settings > General rewrites dates inside chronicle text).
function BT.Ordinal(n)
  n = tonumber(n) or 0
  local style = BT.L.lore_ordinal
  if style == "en" then
    local teen = n % 100 >= 11 and n % 100 <= 13
    return n .. (not teen and ({ "st", "nd", "rd" })[n % 10] or "th")
  elseif style == "fr" then return n .. (n == 1 and "er" or "e")
  elseif style == "o" then return n .. "º" end
  return tostring(n)
end
function BT.DayMonth(day, month, monthIndex, moon)
  local n = tonumber(day) or 0
  local moonName = monthIndex and BT.L["lore_moon_" .. tonumber(monthIndex)]
  if moon and moonName then
    return BT.Lf("lore_moon_date", BT.Ordinal(n), moonName)
  end
  if BT.L.lore_day_month == "month-first" then return month .. " " .. BT.Ordinal(n) end
  return BT.Lf("lore_day_month", n, month)
end
-- Chronicle years count from the Dark Portal: "25 ADP", "3 BDP".
function BT.LoreYear(year)
  local y = tonumber(year) or 0
  if y < 0 then return BT.Lf("lore_era_before", -y) end
  return BT.Lf("lore_era_after", y)
end

function BT.After(sec, fn, label)
  C_Timer.After(sec, function()
    local start=peaks and debugprofilestop()
    local ok, err = pcall(fn)
    if start then BT.PerfEnd(type(label)=="string" and label or "BT.After("..math.floor(sec).."s)",start) end
    if not ok then BT.Err("timer", err) end
  end)
end

-- ---------------------------------------------------------------------------
--  Guild membership
-- ---------------------------------------------------------------------------
function BT.GuildName()
  local g = GetGuildInfo and GetGuildInfo("player")
  return g
end

-- The company (Config "company"): guilds that are one crew (Blacktide and The
-- Tide Rises). nil = not in a company.
local identityMatches
function BT.ConfiguredCompanyOf(g)
  local cfg = BT.GuildCfgByName(g)
  if cfg and cfg.company == "blacktide" and identityMatches(cfg) then return cfg.company end
end
function BT.CompanyOf(g)
  local c=BT.ConfiguredCompanyOf(g)
  if not c then return nil end
  local t=BT.Trust
  if type(t)=="table" and t.Enabled() and t.RequiresMembership() then
    local own=BT.GuildName()
    if not t.IsAdmitted(own) or (own~=g and not t.IsAdmitted(g)) then return nil end
  end
  return c
end
-- Another explicitly configured guild of my company, never my own identity.
function BT.IsSisterGuild(g)
  local mine, other = BT.MyGuildCfg(), BT.GuildCfgByName(g)
  -- MyGuildCfg already checks local identity. CompanyOf(other) evaluates
  -- both current admissions together, without keeping a decision across events.
  return mine ~= nil and mine.company=="blacktide" and other ~= nil and mine ~= other
    and BT.CompanyOf(g) == mine.company
end
function BT.HasSisterGuild()
  local mine=BT.MyGuildCfg()
  if not mine or mine.company~="blacktide" then return false end
  for _, cfg in pairs(BT.Config.guilds) do
    if cfg~=mine and cfg.company==mine.company and BT.IsSisterGuild(cfg.displayName) then return true end
  end
  return false
end

function BT.GuildCfgByName(g)
  if type(g) ~= "string" then return nil end
  local lg = g:lower()
  for _, cfg in pairs(BT.Config.guilds) do
    for _, m in ipairs(cfg.nameMatch) do
      if lg == m:lower() then return cfg end      -- whole name: "Blacktide Reborn" is not Blacktide
    end
  end
  return nil
end

-- Only Blacktide, the guilds in Config.guilds and the guilds approved into the
-- BBG Armada (from the game, see Network.lua) get the addon. Anyone else (no
-- guild, or another guild) only sees the "ask to join" window.
local generic = {}
-- ---------------------------------------------------------------------------
--  Identity (issue #13). WoW Forever has no realms an addon can see any more
--  (since 1.60.1 the realm's name and ID are hidden), so a guild is told apart
--  by: region, ruleset, faction and name. "US:RPPVP:Horde:blacktide"
--  The ruleset comes from the game's rules (C_GameRules), the way Goldwright
--  and AceDB read it: RP and PvP both on = Roleplay PvP.
-- ---------------------------------------------------------------------------
local REGIONS = { "US", "KR", "EU", "TW", "CN" }

-- "PVE", "PVP", "RP", "RPPVP", "HC", or nil when the client doesn't say
function BT.Ruleset()
  local rules = Enum and Enum.GameRule
  local api = C_GameRules and C_GameRules.IsGameRuleActive
  if not (rules and api and rules.PvPRuleset and rules.RPRuleset) then return nil end
  local function on(rule)
    if rule == nil then return false end
    local ok, v = pcall(api, rule)
    return ok and v == true
  end
  if on(rules.HardcoreRuleset) then return "HC" end
  local rp, pvp = on(rules.RPRuleset), on(rules.PvPRuleset)
  if rp and pvp then return "RPPVP" end
  if rp then return "RP" end
  if pvp then return "PVP" end
  return "PVE"
end

function BT.Region()
  if not GetCurrentRegion then return nil end
  local ok, r = pcall(GetCurrentRegion)
  return ok and REGIONS[tonumber(r) or 0] or nil
end

function BT.Faction()
  local f = UnitFactionGroup and UnitFactionGroup("player")
  if type(f) ~= "string" or f == "" or f == "Neutral" or (issecretvalue and issecretvalue(f)) then return nil end
  return f
end

-- my identity, or a guild's in my region / ruleset / faction: "US:RPPVP:Horde:blacktide"
function BT.Identity(guild)
  guild = guild or BT.GuildName() or ""
  return (BT.Region() or "?") .. ":" .. (BT.Ruleset() or "?") .. ":" .. (BT.Faction() or "?") .. ":" .. guild:lower()
end

-- my guild's entry also has to match my faction and ruleset when it names
-- them (a same-named guild on the other faction or another ruleset is
-- another guild, issue #13). Unknown (not loaded yet) = not refused.
identityMatches = function(cfg)
  if cfg.faction then
    local f = BT.Faction()
    if f and f ~= cfg.faction then return false end
  end
  if cfg.ruleset then
    local r = BT.Ruleset()
    if r and r ~= cfg.ruleset then return false end
  end
  return true
end

function BT.MyGuildCfg()
  local g = BT.GuildName()
  local cfg = BT.GuildCfgByName(g)
  if cfg and not identityMatches(cfg) then return nil end
  if cfg then return cfg end
  return nil
end

-- Guild info arrives a few seconds after login: true while it is still unknown.
function BT.GuildLoading()
  return IsInGuild and IsInGuild() and not BT.GuildName()
end

-- ---------------------------------------------------------------------------
--  Full names ("Jaina Proudmoore"): what the member set in the addon, else
--  their roleplay name (Total RP 3 / MRP / XRP), else the character name.
-- ---------------------------------------------------------------------------
local function stripCodes(s)
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", "")
  return BT.Trim(s)
end

-- Roleplay name from Total RP 3, or from any MSP addon (Kinship RP, MRP,
-- XRP...). Every call is protected: a roleplay addon that errors on a name
-- must never break our windows. Only cache short display data.
local rpCache = {}

local function realmSuffix()
  local r = GetNormalizedRealmName and GetNormalizedRealmName()
  if (not r or r == "") and GetRealmName then r = (GetRealmName() or ""):gsub("[%s%-]", "") end
  if r and r ~= "" then return r end
  return nil
end

-- Only public profile fields. Keep long text out of the name cache and saved data.
local RP_FIELDS = { "NA","NT","NI","AG","RA","RC","AH","AW","AE","HH","HB","MO","CU","DE","HI","NH","PN","PE" }
local longField = {DE=true,HI=true,PS=true}
local function put(out,key,value)
  if out[key] or type(value)~="string" or (issecretvalue and issecretvalue(value)) then return end
  if key=="PE" then value=value:gsub("|T.-|t",""):gsub("|A.-|a",""):gsub("^%s*#","") end
  value=BT.Clip(value,longField[key] and 12000 or 512)
  if longField[key] then
    value=value:gsub("{link%*[^*}]*%*([^}]*)}","%1"):gsub("{/?[%a%d]+:?[^{}]*}","")
  end
  value=stripCodes(value)
  if value~="" then out[key]=value end
end

local function eyeColor(out,hex)
  if not out.eyeHex and type(hex)=="string" then
    out.eyeHex=hex:match("^#?(%x%x%x%x%x%x)$")
  end
end
local function glance(out,title,body)
  local a=type(title)=="string" and title or ""
  local b=type(body)=="string" and body or ""
  put(out,"PE",a..(a~="" and b~="" and " — " or "")..b)
end

local function readTRP(out,player)
  local profile=player:GetProfile()
  if not profile then return end
  local c=profile.characteristics or {}
  for key,field in pairs({NT="FT",RA="RA",RC="CL",AE="EC",AG="AG",AH="HE",AW="WE",HH="RE",HB="BP"}) do
    put(out,key,c[field])
  end
  eyeColor(out,c.EH)
  local pe=profile.misc and profile.misc.PE
  if type(pe)=="table" then
    for i=1,5 do
      local entry=pe[tostring(i)] or pe[i]
      if type(entry)=="table" and entry.AC then glance(out,entry.TI,entry.TX) end
    end
  end
  put(out,"CU",profile.character and profile.character.CU)
  local about=profile.about or {}
  if about.TE==1 and about.T1 then
    put(out,"DE",about.T1.TX)
  elseif about.TE==2 and type(about.T2)=="table" then
    local sections,remaining={},12000
    for i=1,32 do
      local part=about.T2[i]
      if not part or remaining<=0 then break end
      if type(part.TX)=="string" then
        sections[#sections+1]=BT.Clip(part.TX,remaining)
        remaining=remaining-#sections[#sections]
      end
    end
    put(out,"DE",table.concat(sections,"\n\n"))
  elseif about.TE==3 and about.T3 then
    for key,field in pairs({DE="PH",PS="PS",HI="HI"}) do
      local part=about.T3[field]
      if part then put(out,key,part.TX) end
    end
  end
  if player.GetCurrentlyText then put(out,"CU",player:GetCurrentlyText()) end
  if player.GetCustomPronouns then put(out,"PN",player:GetCustomPronouns()) end
end

local kinshipFields = {
  NT="epithet",NI="nickname",AG="age",RA="race",RC="class",AH="height",AE="eyes",
  HH="home",HB="birthplace",MO="motto",CU="currently",DE="appearance",HI="history",
  PS="personality",NH="house",PN="pronouns",
}

local function profileID(name)
  local realm=realmSuffix()
  local id=name:find("-",1,true) and name or (realm and name.."-"..realm or name)
  pcall(function()
    local util=TRP3_NameUtil
    local m=BT.roster and BT.roster[name]
    local guid=m and m.guid
    if util and util.GetQualifiedNameByGUID and guid and not (issecretvalue and issecretvalue(guid)) then
      local ok,qualified=pcall(util.GetQualifiedNameByGUID,guid)
      if ok and qualified then id=qualified;return end
    end
    if util and util.GetQualifiedNameFromString then id=util.GetQualifiedNameFromString(name) or id end
  end)
  return id
end

-- The game identity remains the only target for links, requests and actions.
local function resolveProfile(name,out,icons)
  local id=profileID(name)
  local rp,hex,race,sex
  local mine=BT.IsMe(name)
  local title
  local function rememberTitle(value)
    if title or type(value)~="string" then return end
    local text=stripCodes(value)
    if text~="" then title=text end
  end
  -- TRP's chat formatter can omit the prefix. The active player's profile
  -- is separate from the register used for other characters.
  if mine then
    pcall(function()
      local profile=TRP3_API and TRP3_API.profile
      if not profile then return end
      local current=profile.getPlayerCurrentProfile and profile.getPlayerCurrentProfile()
      local active=current and current.player
      local c=active and active.characteristics or (profile.getData and profile.getData("player/characteristics"))
      if c then rememberTitle(c.TI) end
      if out and active then
        readTRP(out,{GetProfile=function() return active end})
        if c then
          local full=BT.Trim((c.FN or "").." "..(c.LN or ""))
          if full~=BT.Short(name) then put(out,"NA",full) end
        end
      end
    end)
  end
  pcall(function()
    local chat=TRP3_API and TRP3_API.chat
    local n=chat and chat.getFullnameForUnitUsingChatMethod and chat.getFullnameForUnitUsingChatMethod(id)
    if type(n)=="string" then rp=stripCodes(n) end
  end)
  pcall(function()
    local api=AddOn_TotalRP3 and AddOn_TotalRP3.Player
    local create=api and ((api.static and api.static.CreateFromCharacterID) or api.CreateFromCharacterID)
    local player=create and create(id)
    if not player then return end
    if mine and not title and player.GetTitle then
      local ok,value=pcall(player.GetTitle,player)
      if ok then rememberTitle(value) end
    end
    if out then pcall(readTRP,out,player) end
    if (not rp or rp=="") and player.GetRoleplayingName then
      local n=player:GetRoleplayingName()
      if type(n)=="string" then rp=stripCodes(n) end
    end
    local color=player:GetCustomColorForDisplay()
    if color then hex=color:WrapTextInColorCode("x"):match("^|c%x%x(%x%x%x%x%x%x)") end
  end)
  pcall(function()
    if not icons then return end
    local reg=TRP3_API and TRP3_API.register
    local c=reg and reg.isUnitIDKnown(id) and reg.getUnitIDCharacter(id)
    if c then race,sex=c.race,c.gender end
  end)
  pcall(function()
    local k=KinshipRP
    local hasName=rp and rp~="" and rp~=BT.Short(name)
    if not k or (hasName and not out) then return end
    local reg=not mine and k.ProfileOf and k:ProfileOf(name)
    local p=mine and k:Profile() or (reg and reg.profile)
    if mine and p and not hasName then rememberTitle(p.prefix) end
    if out and p then
      for key,field in pairs(kinshipFields) do put(out,key,p[field]) end
      put(out,"PE",p.glance)
    end
    if out and p then
      if type(p.glances)=="table" then
        for i=1,5 do
          local g=p.glances[i]
          if type(g)=="table" and g.active~=false then glance(out,g.title,g.text) end
        end
      end
      if not out.eyeHex and not (out.AE and out.AE~=p.eyes) and k.Persona and k.Persona.EyeColor then
        local r,g,b=k.Persona.EyeColor(p)
        if r and g and b then eyeColor(out,("%02x%02x%02x"):format(math.floor(r*255+.5),math.floor(g*255+.5),math.floor(b*255+.5))) end
      end
    end
    if not hasName and p and type(p.rpName)=="string" and p.rpName~="" then
      rp=stripCodes(p.rpName)
      if k.NameHexOf then hex=k.NameHexOf(p) or hex end
    end
  end)
  pcall(function()
    local c=msp and msp.char and (msp.char[id] or msp.char[name])
    local f=msp and (mine and msp.my or (c and c.field))
    if mine and f and (not rp or rp=="" or rp==BT.Short(name)) then rememberTitle(f.PX) end
    if out and type(f)=="table" then
      if not out.AE and type(f.AE)=="string" then eyeColor(out,f.AE:match("^|c%x%x(%x%x%x%x%x%x)")) end
      for _,key in ipairs(RP_FIELDS) do put(out,key,f[key]) end
    end
    if f and type(f.NA)=="string" then
      if not rp or rp=="" or rp==BT.Short(name) then rp=stripCodes(f.NA) end
      hex=hex or f.NA:match("^|c%x%x(%x%x%x%x%x%x)")
    end
    if mine and KinshipRP and not hex then
      local r,g,b=KinshipRP.NameColorOf(KinshipRP:Profile())
      if r and g and b then hex=string.format("%02x%02x%02x",r*255+.5,g*255+.5,b*255+.5) end
    end
  end)
  pcall(function()
    if not icons then return end
    local m=BT.roster and BT.roster[name]
    if BT.IsMe(name) then
      race=select(2,UnitRace("player"));sex=UnitSex("player")
    elseif m and m.guid and GetPlayerInfoByGUID then
      local _,_,_,file,gender=GetPlayerInfoByGUID(m.guid)
      race,sex=file or race,gender or sex
    end
    local seen=BT.db and BT.db.seen and BT.db.seen[name]
    if seen then race,sex=race or seen.race,sex or seen.sex end
  end)
  if rp=="" or rp==BT.Short(name) then rp=nil end
  if title then
    local base=rp or BT.Short(name)
    if base:sub(1,#title+1):lower()~=(title.." "):lower() then rp=title.." "..base end
  end
  if rp then rp=BT.Clip(rp:gsub("[%c]"," "),120) end
  if type(hex)~="string" or not hex:match("^%x%x%x%x%x%x$") then hex=nil end
  return rp,hex,race,sex,title
end

-- The client's race portrait (atlas raceicon128-<race>-<sex>) for a race file
-- token, or nil. Undead is "Scourge" to the client and "undead" to the atlas.
-- WoW Forever's Skyborne (our SkyborneAlliance / SkyborneHorde tokens, or the
-- client's "Skyborne") are drawn in Forever's own art under another name:
-- raceicon128-skyborne-<sex>-c60, the only race icon with a suffix.
local ATLAS_RACE={Scourge="undead",NightElf="nightelf",SkyborneAlliance="skyborne",SkyborneHorde="skyborne"}
local ATLAS_SUFFIX={skyborne="-c60"}
function BT.RaceAtlas(race,sex)
  if type(race)~="string" or not race:match("^%a+$") or #race>24 then return nil end
  if not (C_Texture and C_Texture.GetAtlasInfo) then return nil end
  local token=ATLAS_RACE[race] or race:lower()
  local base=token..(sex==3 and "-female" or "-male")
  local extra=ATLAS_SUFFIX[token]
  for _,prefix in ipairs({"raceicon128-","raceicon-"}) do
    if extra and BT.U(C_Texture.GetAtlasInfo,prefix..base..extra) then return prefix..base..extra end
    if BT.U(C_Texture.GetAtlasInfo,prefix..base) then return prefix..base end
  end
  return nil
end

function BT.ChatIcons(class,race,sex)
  local icons=""
  if sex==2 or sex==3 then
    local atlas=BT.RaceAtlas(race,sex)
    if atlas then icons="|A:"..atlas..":17:17|a " end
  end
  if CLASS_FILES[class] then
    icons=icons.."|TInterface\\AddOns\\Blacktide\\Media\\classes\\"..CLASS_FILES[class]..":17:17|t "
  end
  return icons
end

local function displayData(name)
  if type(name)~="string" or name=="" or name=="?" then return end
  local now=GetTime()
  local c=rpCache[name]
  if c and now-c.t<5 then return c.name,c.hex end
  local rp,hex,_,_,title=resolveProfile(name)
  rpCache[name]={t=now,name=rp,hex=hex,title=title}
  return rp,hex
end

BT.DisplayProfile=displayData
function BT.CachedRPName(name)
  local c=rpCache[name]
  if not c or not c.name then return end
  if c.title and c.name:sub(1,#c.title+1):lower()==c.title:lower().." " then
    return c.name:sub(#c.title+2)
  end
  return c.name
end

function BT.RPName(name)
  local rp=displayData(name)
  return rp
end

function BT.ChatProfile(name)
  local rp,hex,race,sex,title=resolveProfile(name,nil,true)
  if name and GetTime then rpCache[name]={t=GetTime(),name=rp,hex=hex,title=title} end
  return rp,hex,race,sex
end

function BT.RPFields(name)
  local out={}
  if type(name)~="string" or name=="" then return out end
  local rp,hex,_,_,title=resolveProfile(name,out)
  out.NA=rp or out.NA
  out.hex=hex
  rpCache[name]={t=GetTime(),name=rp,hex=hex,title=title}
  return out
end

-- Game facts are presentation defaults only. Never save them as player
-- input, announce them in chat or use an alias to resolve a unit.
function BT.RPBase(name,unit)
  local m=BT.roster and BT.roster[name]
  local out={}
  put(out,"NA",name)
  if BT.IsMe(name) then unit="player" end
  if unit then
    put(out,"RA",BT.U(UnitRace,unit))
    put(out,"RC",BT.U(UnitClass,unit))
  end
  if m and m.guid and GetPlayerInfoByGUID and not (issecretvalue and issecretvalue(m.guid)) then
    local ok,class,_,race=pcall(GetPlayerInfoByGUID,m.guid)
    if ok then put(out,"RA",race);put(out,"RC",class) end
  end
  put(out,"RC",m and m.classLoc)
  return out
end

function BT.OpenTRPProfile(name)
  if TRP3_API and TRP3_API.slash and TRP3_API.slash.openProfile then
    pcall(TRP3_API.slash.openProfile,profileID(name))
  end
end

-- Ask the player's RP addon for their profile (answer arrives a bit later).
function BT.RequestRP(name)
  if not msp or not msp.Request or BT.IsMe(name) then return end
  pcall(msp.Request, msp, profileID(name), RP_FIELDS)
end

-- Name to show: the roleplay name (Total RP 3 / Kinship RP / MRP / XRP) when there is one,
-- otherwise the character's own two names.
function BT.MyFullName()
  -- The existing Company chat field is limited to 40 bytes.
  local rp=BT.RPName(BT.me)
  return rp and BT.Clip(rp,40) or BT.me or "?"
end

function BT.FullName(name, fallbackColor)
  if not name then return "?" end
  local rp,hex=displayData(name)
  if fallbackColor then return (hex and "|cff"..hex or fallbackColor)..(rp or name).."|r" end
  return rp or name
end

function BT.InGuild()
  return BT.MyGuildCfg() ~= nil
end

-- Officer rank limit of my guild (also for guilds not approved yet, so their
-- officers can accept the community invitation).
local function maxRank()
  local cfg = BT.MyGuildCfg()
  local fixed = BT.CompanyOfficerMaxRank(cfg)
  if fixed ~= nil then return fixed end
  local own = BT.Network and BT.Network.OfficerRankChoice and BT.Network.OfficerRankChoice()
  if own then return own end                       -- what the guild's rank 0/1 chose (Quarterdeck)
  return (cfg and cfg.officerMaxRank) or 3         -- Config.lua default until then (ranks 0 - 3)
end
BT.OfficerMaxRank = maxRank

-- No development override in the production addon. An isolated local
-- sandbox build can replace these stubs; it is not included in releases.
function BT.DevOfficer() return false end
function BT.ToggleDevOfficer() return false end

-- The group's master looter as the game reports it: a unit token ("player",
-- "partyN", "raidN"), or nil when the loot method is not master loot.
-- Newer clients only have C_PartyInfo.GetLootMethod (an Enum.LootMethod
-- number); older ones the global GetLootMethod ("master"). When the game
-- gives no index, the raid roster's master looter flag is used.
function BT.MasterLooterUnit()
  local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a, b, c = pcall(f, ...)
    if ok and not (issecretvalue and (issecretvalue(a) or issecretvalue(b) or issecretvalue(c))) then return a, b, c end
  end
  local method, partyIndex, raidIndex
  if C_PartyInfo and C_PartyInfo.GetLootMethod then
    method, partyIndex, raidIndex = call(C_PartyInfo.GetLootMethod)
  end
  if method == nil then method, partyIndex, raidIndex = call(GetLootMethod) end
  local masterEnum = Enum and Enum.LootMethod and (Enum.LootMethod.Masterlooter or Enum.LootMethod.MasterLooter)
  if not (method == "master" or (masterEnum ~= nil and method == masterEnum) or (masterEnum == nil and method == 2)) then return nil end
  if call(IsInRaid) then
    raidIndex = tonumber(raidIndex)
    if raidIndex and raidIndex >= 1 and raidIndex <= 40 and raidIndex == math.floor(raidIndex) then return "raid" .. raidIndex end
    local n = tonumber(call(GetNumGroupMembers)) or 0
    if type(GetRaidRosterInfo) == "function" then
      for i = 1, math.min(n, 40) do
        local r = { pcall(GetRaidRosterInfo, i) }       -- ok, name, rank, ..., isML (11th value)
        if r[1] and (r[12] == true or r[12] == 1) then return "raid" .. i end
      end
    end
    return nil
  end
  partyIndex = tonumber(partyIndex)
  if partyIndex == 0 then return "player" end
  if partyIndex and partyIndex >= 1 and partyIndex <= 4 and partyIndex == math.floor(partyIndex) then return "party" .. partyIndex end
  return nil
end

-- Officer by the real guild rank alone (never test mode).
function BT.RealOfficerSelf()
  if not BT.InGuild() then return false end
  local _, _, rankIndex = GetGuildInfo("player")
  return rankIndex ~= nil and rankIndex >= 0 and rankIndex <= maxRank()
end

-- Officers: the real guild rank (or my own test mode, see above).
function BT.IsOfficerSelf()
  if not BT.InGuild() then return false end
  if BT.DevOfficer() then return true end
  local _, _, rankIndex = GetGuildInfo("player")
  return rankIndex ~= nil and rankIndex >= 0 and rankIndex <= maxRank()
end

-- Configured observers can review membership. Native guild permissions
-- are still required for invitations and removals.
-- Other players never trust it: they check the officer rank, as always.
function BT.ObserverSelf()
  if not BT.InGuild() or BT.IsOfficerSelf() then return false end
  local _, rankName = GetGuildInfo("player")
  local cfg = BT.MyGuildCfg and BT.MyGuildCfg()
  if type(rankName) ~= "string" or (issecretvalue and issecretvalue(rankName)) then return false end
  for _, r in ipairs(cfg and cfg.observerRanks or {}) do
    if type(r) == "string" and r:lower() == rankName:lower() then return true end
  end
  return false
end
-- War Council visibility is independent of team leadership and officer trust.
function BT.CouncilObserver()
  if not BT.InGuild() or BT.IsOfficerSelf() then return false end
  local _, rank = GetGuildInfo("player")
  if type(rank) ~= "string" or (issecretvalue and issecretvalue(rank)) then return false end
  return rank:lower() == "iron lord" or BT.ObserverSelf()
end
function BT.CanSeeWarCouncil() return BT.IsOfficerSelf() or BT.CouncilObserver() end
-- another guildmate's rank is a view-only one (by the roster the server keeps)
function BT.IsObserverName(name)
  local r = BT.roster and type(name) == "string" and BT.roster[name]
  local cfg = BT.MyGuildCfg and BT.MyGuildCfg()
  if not r or type(r.rank) ~= "string" then return false end
  for _, x in ipairs(cfg and cfg.observerRanks or {}) do
    if type(x) == "string" and x:lower() == r.rank:lower() then return true end
  end
  return false
end
-- what the game lets my rank do (its own guild permissions)
local GAME_CAN = { invite = "CanGuildInvite", promote = "CanGuildPromote", demote = "CanGuildDemote",
  remove = "CanGuildRemove", motd = "CanEditMOTD", officernote = "CanEditOfficerNote" }
function BT.GameCan(what)
  local f = GAME_CAN[what] and _G[GAME_CAN[what]]
  if type(f) ~= "function" then return false end
  local ok, yes = pcall(f)
  return ok and yes == true
end

-- Officer status of another player is taken from the server-provided roster,
-- so it cannot be faked through addon messages. The name is looked up EXACTLY
-- as Comms gives it: a guildmate is "Name" (Comms maps connected-realm
-- guildmates to their roster key), anyone else keeps "-Realm" - and
-- "Alice-OtherRealm" must never pass for our officer "Alice".
function BT.OfficerLimit()
  if BT.InGuild() then return maxRank() end
end
function BT.IsOfficerName(name)
  if not BT.InGuild() or type(name) ~= "string" then return false end
  local r = BT.roster[name]
  return r ~= nil and r.rankIndex ~= nil and r.rankIndex >= 0 and r.rankIndex <= maxRank()
end

-- ---------------------------------------------------------------------------
--  Roster cache
-- ---------------------------------------------------------------------------
local lastRosterRequest = 0
function BT.RequestRoster(force)
  local now = GetTime()
  if not force and now - lastRosterRequest < 15 then return end
  lastRosterRequest = now
  if C_GuildInfo and C_GuildInfo.GuildRoster then
    C_GuildInfo.GuildRoster()
  elseif GuildRoster then
    GuildRoster()
  end
end

local trackFirstSeen

local function plainText(s)
  if type(s) ~= "string" or (issecretvalue and issecretvalue(s)) then return "" end
  return s
end

-- hours since a roster member was last online (GetGuildRosterLastOnline)
local function offlineHours(i)
  if not GetGuildRosterLastOnline then return nil end
  local ok, y, mo, d, h = pcall(GetGuildRosterLastOnline, i)
  if not ok or not y then return nil end
  return (((tonumber(y) or 0) * 365 + (tonumber(mo) or 0) * 30 + (tonumber(d) or 0)) * 24) + (tonumber(h) or 0)
end

function BT.RebuildRoster()
  local timer=BT.PerfStart()
  local n = GetNumGuildMembers and GetNumGuildMembers() or 0
  local r, full = {}, {}
  local rows, dupes = 0, {}
  local myGuid = UnitGUID and UnitGUID("player")
  for i = 1, n do
    local name, rank, rankIndex, level, classLoc, zone, note, onote, online, status, classFile, _, _, _, _, _, guid = GetGuildRosterInfo(i)
    if name and guid and guid == myGuid then BT.SetMe(BT.Short(name)) end
    if name then
      local short = BT.Short(name)
      rows = rows + 1
      -- Two characters from connected realms can share a name once the realm
      -- is dropped. The list is still complete; only that name is ambiguous.
      if r[short] then dupes[#dupes + 1] = short end
      r[short] = {
        name = short, rank = rank, rankIndex = rankIndex, level = level or 0,
        classLoc = classLoc, class = classFile, zone = zone,
        online = online and true or false, status = status,
        full = name,   -- as the server gives it ("Name" or "Name-Realm"): whisper target
        index = i, guid = guid,
        note = plainText(note), onote = plainText(onote),          -- public / officer note ("" when not readable)
        offHours = (not online) and offlineHours(i) or 0,          -- hours since last online (0 = online)
      }
      -- guildmates from a connected realm (Comms keeps their realm): "Name-Realm" -> roster key
      if name:find("-", 1, true) then full[name:lower()] = short end
    end
  end
  if timer then BT.PerfEnd("Roster.Read",timer);timer=BT.PerfStart() end
  BT.roster = r
  BT.rosterFull = full
  if BT.Officers and BT.Officers.IndexLocalRoster then
    BT.rosterOfficerIndex = BT.Officers.IndexLocalRoster(r)
    BT.rosterOfficerRealm = BT.Officers.CanonicalRealm()
    BT.rosterOfficerSource = r
  end
  BT.rosterCount = n
  BT.rosterRows, BT.rosterDupes = rows, dupes
  BT.rosterGuild = BT.GuildName()
  trackFirstSeen(r)
  if timer then BT.PerfEnd("Roster.Index",timer) end
end

-- "Member since": the game doesn't say when someone joined, so the addon
-- remembers the first day it saw each member in the roster (per guild).
-- Members who left are forgotten (a return counts again from that day).
function trackFirstSeen(r)
  local g = BT.GuildName()
  if not g or not BT.db or not next(r) then return end
  BT.db.firstSeen = BT.db.firstSeen or {}
  local fs = BT.db.firstSeen[g]
  local fresh = fs == nil
  if fresh then fs = {}; BT.db.firstSeen[g] = fs end
  local now = BT.Now()
  for name in pairs(r) do
    -- (the first roster ever seen: those members were already there, we don't know since when)
    if not fs[name] then fs[name] = fresh and 0 or now end
  end
  for name in pairs(fs) do if not r[name] then fs[name] = nil end end
end

-- days since the addon first saw this member (nil = already there before the addon)
function BT.MemberDays(name)
  local g = BT.GuildName()
  local t = g and BT.db and BT.db.firstSeen and BT.db.firstSeen[g] and BT.db.firstSeen[g][name]
  if not t or t == 0 then return nil end
  return math.max(0, math.floor((BT.Now() - t) / 86400))
end

-- Does this guildmate have the addon? (they sent their version on the guild
-- channel in the last 60 days). I always do.
function BT.HasAddon(name)
  name = BT.Short(name)
  if BT.IsMe(name) then return true end
  if not (BT.db.versions or {})[name] then return false end
  local at = (BT.db.versionAt or {})[name]
  return not at or BT.Now() - at < 60 * 86400
end

-- How many of my guild's members have the addon: users, total members
function BT.AddonUsers()
  local users, total = 0, 0
  for name in pairs(BT.roster or {}) do
    total = total + 1
    if BT.HasAddon(name) then users = users + 1 end
  end
  return users, total
end

BT.On("GUILD_ROSTER_UPDATE", function()
  BT.RebuildRoster()
end)

-- ============================================================================
--  Login
-- ============================================================================
BT.On("PLAYER_LOGIN", function()
  BT.me = UnitName("player")
  BT.ResolveMe()
  BT.After(3, function() BT.RequestRoster(true) end)
  BT.After(2, function() BT.Print(BT.Lf("loaded", BT.Config.version)) end)
  BT.After(10, function()
    if not BT.InGuild() and not (IsInGuild and IsInGuild()) then BT.Print(BT.L.not_in_guild) end
  end)
end)

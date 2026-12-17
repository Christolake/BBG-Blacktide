-- PvP badges on nameplates (the real Nameplates.lua): who gets them, which
-- badges, and where: beside the name on "names only" plates, to the right of
-- the bar otherwise (one badge alone in the middle).
local noop = function() end
local function tex()
  local t = { shown = false, points = {} }
  return setmetatable(t, { __index = function(_, k)
    if k == "Show" then return function(s) s.shown = true end end
    if k == "Hide" then return function(s) s.shown = false end end
    if k == "SetShown" then return function(s, v) s.shown = not not v end end
    if k == "SetAtlas" then return function(s, a) s.atlas = a end end
    if k == "SetSize" then return function(s, w, h) s.w, s.h = w, h end end
    if k == "ClearAllPoints" then return function(s) s.points = {} end end
    if k == "SetPoint" then return function(s, ...) s.points[#s.points + 1] = { ... } end end
    return noop
  end })
end
local barShown = true
local name = tex()
local plate = { UnitFrame = {
  name = name,
  HealthBarsContainer = { IsVisible = function() return barShown end, GetAlpha = function() return 1 end,
    healthBar = { GetWidth = function() return 160 end } },
  healthBar = { GetWidth = function() return 160 end },
} }
plate.CreateTexture = function() return tex() end
plate.IsForbidden = function() return false end

local old = { CF = CreateFrame, NP = C_NamePlate, IP = UnitIsPlayer, FG = UnitFactionGroup, PVP = UnitIsPVP,
  RK = UnitPVPRank, UE = UnitExists, CT = C_Timer, CTX = C_Texture }
CreateFrame = function() return tex() end
C_NamePlate = { GetNamePlateForUnit = function() return plate end }
C_Timer, C_Texture = nil, nil
local unitFaction, rankId = "Horde", 13              -- (rank 9)
UnitIsPlayer = function() return true end
UnitFactionGroup = function(u) if u == "player" then return "Horde" end return unitFaction end
UnitIsPVP = function() return true end
UnitPVPRank = function() return rankId end
UnitExists = function() return true end
local events = {}
local bt = setmetatable({
  db = { guildTabards = {} },
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,
  On = function(ev, fn) events[ev] = fn end, After = noop,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
}, { __index = function() return noop end })
assert(loadfile("Security.lua"))("Blacktide", bt)
bt.Comms = { On = noop }
assert(loadfile("Nameplates.lua"))("Blacktide", bt)
local P = bt.Plates

local function update() P.UpdatePvP("nameplate1"); return plate.btPvP end

-- defaults: everyone, faction and rank; full plate: the pair right of the bar
local p = update()
assert(p.badge.shown and p.rank.shown and p.badge.atlas:find("horde") and p.rank.atlas == "UI-Character-Info-Honor-Icon-9",
  "defaults: faction and rank for every flagged player")
local fy, ry = p.badge.points[1][5], p.rank.points[1][5]
assert(p.badge.points[1][2] == plate and fy > ry, "full plate: beside the bar, the faction over the rank")
-- no rank: the faction alone, in the pair's middle
rankId = nil
p = update()
assert(p.badge.shown and not p.rank.shown and p.badge.points[1][5] < fy and p.badge.points[1][5] > ry, "no rank: the faction alone in the middle")
rankId = 13
-- names only: in a row right after the name, centred on it
barShown = false
p = update()
assert(p.badge.points[1][2] == name and p.badge.points[1][3] == "RIGHT" and p.badge.points[1][5] == 0, "names only: the faction right after the name")
assert(p.rank.points[1][2] == name and p.rank.points[1][4] > p.badge.points[1][4], "... and the rank after it")
barShown = true
-- which badges
bt.db.platePvPShow = "rank"
p = update()
assert(not p.badge.shown and p.rank.shown, "rank only")
rankId = nil
p = update()
assert(not p.badge.shown and not p.rank.shown, "rank only, no rank: nothing")
rankId = 13
bt.db.platePvPShow = "faction"
p = update()
assert(p.badge.shown and not p.rank.shown, "faction only")
bt.db.platePvPShow = nil
-- who: the enemy faction only, or off
bt.db.platePvPWho = "enemy"
p = update()
assert(not p.badge.shown and not p.rank.shown, "enemy only: my own faction gets nothing")
unitFaction = "Alliance"
p = update()
assert(p.badge.shown and p.badge.atlas:find("alliance"), "enemy only: the other faction does")
bt.db.platePvPWho = "off"
p = update()
assert(not p.badge.shown and not p.rank.shown, "off: nothing")
bt.db.platePvPWho = nil

-- the Settings sample follows the options
local host, mock, mockName = { CreateTexture = function() return tex() end }, {}, tex()
P.PreviewPvP(host, mock, nil)
assert(host.btPvP.badge.shown and host.btPvP.rank.shown and host.btPvP.badge.points[1][2] == mock, "sample: both badges beside the bar")
P.PreviewPvP(host, mock, mockName)
assert(host.btPvP.badge.points[1][2] == mockName, "sample: beside the name when the game shows names only")
-- position settings: up / down, space between, sideways, side
P.PreviewPvP(host, mock, nil)
local b0, r0 = host.btPvP.badge.points[1], host.btPvP.rank.points[1]
bt.db.platePvPY, bt.db.platePvPGap, bt.db.platePvPX = 10, 16, 8
P.PreviewPvP(host, mock, nil)
local b1, r1 = host.btPvP.badge.points[1], host.btPvP.rank.points[1]
assert(b1[3] == "RIGHT" and b1[4] == b0[4] + 8, "sideways: further out from the bar")
assert(math.abs((b1[5] + r1[5]) / 2 - ((b0[5] + r0[5]) / 2 + 10)) < 0.01, "vertical: the pair moves up, still centred")
assert((b1[5] - r1[5]) - (b0[5] - r0[5]) == 10, "space between grows by the slider's change")
bt.db.platePvPSide = "left"
P.PreviewPvP(host, mock, nil)
local b2 = host.btPvP.badge.points[1]
assert(b2[3] == "LEFT" and b2[4] == -b1[4], "left: mirrored on the plate's left edge")
P.PreviewPvP(host, mock, mockName)
local n2 = host.btPvP.badge.points[1]
assert(n2[1] == "RIGHT" and n2[3] == "LEFT" and n2[4] < 0 and n2[5] == 10, "names only, left: before the name, moved up")
bt.db.platePvPY = 99
P.PreviewPvP(host, mock, mockName)
assert(host.btPvP.badge.points[1][5] == 30, "values stay within the sliders' range")
bt.db.platePvPY, bt.db.platePvPGap, bt.db.platePvPX, bt.db.platePvPSide = nil, nil, nil, nil
bt.db.platePvPWho = "enemy"
P.PreviewPvP(host, mock, nil)
assert(host.btPvP.badge.atlas:find("alliance"), "sample: enemy only shows the other faction's badge")
bt.db.platePvPWho = "off"
P.PreviewPvP(host, mock, nil)
assert(not host.btPvP.badge.shown and not host.btPvP.rank.shown, "sample: off shows nothing")

-- guild rank icons beside the guild's name (UI.RankKit picks the kit's icon)
do
  local oldGI, oldN = GetGuildInfo, GuildControlGetNumRanks
  local asked
  bt.UI = { RankHex = function(rank) return rank == "Warlord" and "c389ff" or nil end,
    RankKit = function(rank, index, guild) asked = guild; return rank == "Warlord" and { id = "warlord" } or nil end }
  bt.GuildName = function() return "Blacktide" end
  local ranks = { u2 = { "Warlord", 2 }, ux = { "Custom", 3 } }
  GetGuildInfo = function(unit) local r = ranks[unit]; return "Blacktide", r[1], r[2] end
  local name, index, kit, hex = P.GuildRank("u2")
  assert(name == "Warlord" and index == 2 and kit.id == "warlord" and asked == "Blacktide", "the rank's icon, by its name and guild")
  assert(hex == "c389ff", "the rank's colour comes with it")
  local _, _, none = P.GuildRank("ux")
  assert(none == nil, "a rank with no icon: none")
  GetGuildInfo, GuildControlGetNumRanks = oldGI, oldN
end

CreateFrame, C_NamePlate, UnitIsPlayer, UnitFactionGroup, UnitIsPVP = old.CF, old.NP, old.IP, old.FG, old.PVP
UnitPVPRank, UnitExists, C_Timer, C_Texture = old.RK, old.UE, old.CT, old.CTX
print("PvP badges on nameplates OK")

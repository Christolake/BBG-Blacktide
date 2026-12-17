-- Rival guild crests on nameplates (the real Nameplates.lua): a known rival
-- guild shows its own crest over the name, friendly or enemy; other enemies
-- get nothing.
local noop = function() end
local frames = {}
local function frame()
  local f = { shown = true, points = {} }
  frames[#frames + 1] = f
  return setmetatable(f, { __index = function(t, k)
    if k == "Show" then return function(s) s.shown = true end end
    if k == "Hide" then return function(s) s.shown = false end end
    if k == "SetShown" then return function(s, v) s.shown = not not v end end
    if k == "IsShown" then return function(s) return s.shown end end
    if k == "SetTexture" then return function(s, v) s.texture = v end end
    if k == "GetTexture" then return function(s) return s.texture end end
    if k == "SetText" then return function(s, v) s.text = v end end
    if k == "GetText" then return function(s) return s.text end end
    if k == "SetSize" then return function(s, w, h) s.w, s.h = w, h end end
    if k == "CreateTexture" or k == "CreateFontString" then return function() return frame() end end
    if k == "GetFrameLevel" then return function() return 5 end end
    if k == "GetTextColor" then return function() return 1, 0.2, 0.2 end end
    return noop
  end })
end
local oldCF, oldNP, oldIP, oldIF, oldGI, oldUE = CreateFrame, C_NamePlate, UnitIsPlayer, UnitIsFriend, GetGuildInfo, UnitExists
CreateFrame = function() return frame() end
local plates, friendOf, guildOf = {}, {}, {}
C_NamePlate = { GetNamePlateForUnit = function(unit)
  plates[unit] = plates[unit] or { UnitFrame = setmetatable({ name = frame() }, { __index = function(t, k)
    if k == "GetFrameLevel" then return function() return 5 end end
    return noop end }) }
  return plates[unit]
end }
UnitIsPlayer = function() return true end
UnitIsFriend = function(_, unit) return friendOf[unit] end
GetGuildInfo = function(unit) return guildOf[unit] end
UnitExists = function() return false end
local events = {}
local bt = setmetatable({
  db = { plateTags = true, guildTabards = {} },
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,
  On = function(ev, fn) events[ev] = fn end, After = noop,
  GuildName = function() return "Blacktide" end,
  GuildCfgByName = function() return nil end,
  Network = { IsAlly = function() return false end, AllyColor = function() return "ffffff" end },
  UI = { colors = { edge = { 1, 0, 0 } }, RankIconFrame = function(p) return CreateFrame("Frame", nil, p) end,
    SetRankIcon = function(f) f:Hide() end, RankKit = function() return nil end, RankHex = function() return nil end },
  Now = function() return 1 end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
}, { __index = function() return noop end })
assert(loadfile("Security.lua"))("Blacktide", bt)
local tabHandlers, tabSent = {}, {}
bt.Comms = { On = function(k, fn) tabHandlers[k] = fn end, Broadcast = function(...) tabSent[#tabSent + 1] = { ... } end }
bt.InGuild = function() return true end
bt.roster = { Mate = {} }
assert(loadfile("Nameplates.lua"))("Blacktide", bt)

assert(bt.Plates.RivalCrest("D Y N A S T Y"):find("Media\\rivals\\Dynasty.tga", 1, true), "D Y N A S T Y has its picture (spaces and case ignored)")
assert(bt.Plates.IsRival("D Y N A S T Y") and bt.Plates.IsRival("Dynasty") and not bt.Plates.IsRival("Random Raiders"))
assert(bt.Plates.RivalCrest("Some Guild") == nil)

-- an enemy of Dynasty: crest and tag
friendOf.nameplate1, guildOf.nameplate1 = false, "D Y N A S T Y"
events.NAME_PLATE_UNIT_ADDED(nil, "nameplate1")
local d = plates.nameplate1.btDeco
assert(d and d.shown and d.tag.text == "<D Y N A S T Y>", "an enemy of a rival guild gets its tag")
assert(d.emblem.texture and d.emblem.texture:find("Dynasty.tga", 1, true) and d.icon.shown, "... and its crest over the name")
-- any other enemy: nothing
friendOf.nameplate2, guildOf.nameplate2 = false, "Random Raiders"
events.NAME_PLATE_UNIT_ADDED(nil, "nameplate2")
assert(not plates.nameplate2.btDeco or not plates.nameplate2.btDeco.shown, "other enemies get nothing")
-- the guild our officers marked in Rivals: its tabard emblem from the game, on a disc of its colour
bt.Rivals = { Tracked = function() return "Iron Wolves" end }
C_GuildInfo = { GetGuildTabardInfo = function() return { emblemStyle = 42, emblemColor = { 1, 0.8, 0 }, backgroundColor = { 0, 0, 0.6 } } end }
friendOf.nameplate3, guildOf.nameplate3 = false, "Iron Wolves"
events.NAME_PLATE_UNIT_ADDED(nil, "nameplate3")
local w = plates.nameplate3.btDeco
assert(w and w.shown and w.icon.shown and w.tag.text == "<Iron Wolves>", "the marked rival gets a crest")
assert(w.bg.texture and w.bg.texture:find("TempPortraitAlphaMask", 1, true), "... on a round disc")
assert(w.emblem.texture and not w.emblem.texture:find("rivals", 1, true), "... with its game emblem, no picture of ours")
C_GuildInfo = nil
-- crests switched off: the tag stays, no crest
bt.db.plateCrestColor = "off"
events.NAME_PLATE_UNIT_ADDED(nil, "nameplate1")
assert(d.shown and not d.icon.shown, "crests off: tag only")
bt.db.plateCrestColor = nil

-- the crest file ships with the addon (round, 64x64 TGA)
local h = assert(io.open("Media/rivals/Dynasty.tga", "rb"), "Media/rivals/Dynasty.tga missing")
local head = h:read(18); h:close()
assert(head:byte(13) + head:byte(14) * 256 == 64 and head:byte(15) + head:byte(16) * 256 == 64, "Dynasty crest is 64x64")

-- every guild's tabard, enemies too: kept, told to the guild, drawn as a banner
local oldGT = GetTime
GetTime = function() return 5000 end
C_GuildInfo = { GetGuildTabardInfo = function() return { emblemFileID = 123, emblemStyle = 42,
  backgroundColor = { 0, 0, 0.6 }, borderColor = { 1, 1, 1 }, emblemColor = { 1, 0.8, 0 } } end }
friendOf.nameplate5, guildOf.nameplate5 = false, "Sea Wolves"
events.NAME_PLATE_UNIT_ADDED(nil, "nameplate5")
local tab = bt.db.guildTabards["Sea Wolves"]
assert(tab and tab.style == 42 and tab.bg == "000099", "an enemy guild's tabard is kept")
assert(tabSent[#tabSent][1] == "TB" and tabSent[#tabSent][2] == "Sea Wolves", "... and told to my guild")
local n = #tabSent
events.NAME_PLATE_UNIT_ADDED(nil, "nameplate5")
assert(#tabSent == n, "told once, not at every plate")
C_GuildInfo = nil
tabHandlers.TB("Stranger", "GUILD", "x", "Iron Fist", 77, "112233", "ffffff", "ffcc00", 9)
assert(bt.db.guildTabards["Iron Fist"] == nil, "a tabard from outside my guild is ignored")
tabHandlers.TB("Mate", "GUILD", "x", "Iron Fist", 77, "112233", "ffffff", "ffcc00", 9)
assert(bt.db.guildTabards["Iron Fist"] and bt.db.guildTabards["Iron Fist"].style == 9, "a guildmate's tabard is kept")
tabHandlers.TB("Mate", "GUILD", "x", "Sea Wolves", 1, "ffffff", "000000", "000000", 1)
assert(bt.db.guildTabards["Sea Wolves"].style == 42, "what I saw myself lately stands")
local banner = bt.Plates.Banner(frame(), 70, 140)
assert(banner:SetGuild("Iron Fist") and banner.emblem.shown ~= false, "a banner from a known tabard")
assert(not banner:SetGuild("Never Seen"), "an unknown tabard: its faction's banner")
assert(banner.emblem.texture:find("UI-PVP-Alliance", 1, true), "an unknown enemy guild flies the other faction's banner (Alliance, for a Horde player)")
local oldUFG = UnitFactionGroup
UnitFactionGroup = function() return "Alliance", "Alliance" end
banner:SetGuild("Never Seen")
assert(banner.emblem.texture:find("UI-PVP-Horde", 1, true), "... and the Horde's for an Alliance player")
banner:SetGuild("Blacktide")
assert(banner.emblem.texture:find("UI-PVP-Alliance", 1, true), "my own guild without a tabard: my faction's")
UnitFactionGroup = oldUFG
-- PvP badges: the rank from the client's rank number, else from the title before the name
local oldRank, oldPN, oldUN = UnitPVPRank, UnitPVPName, UnitName
UnitPVPRank = function() return 9 end
assert(bt.Plates.PvPRank("nameplate1") == 5, "rank number 9 is rank 5 (classic numbering starts at 5)")
UnitPVPRank, UnitName = nil, function() return "Milzy" end
UnitPVPName = function() return "Knight-Lieutenant Milzy" end
assert(bt.Plates.PvPRank("nameplate1") == 7, "rank read from the title")
UnitPVPName = function() return "High Warlord Milzy" end
assert(bt.Plates.PvPRank("nameplate1") == 14, "a two-word title")
UnitPVPName = function() return "Milzy" end
assert(bt.Plates.PvPRank("nameplate1") == nil, "no title, no rank")
UnitPVPName = function() return "Duke Milzy" end
assert(bt.Plates.PvPRank("nameplate1") == nil, "a title that is not a PvP rank")
UnitPVPRank, UnitPVPName, UnitName = oldRank, oldPN, oldUN
GetTime = oldGT
CreateFrame, C_NamePlate, UnitIsPlayer, UnitIsFriend, GetGuildInfo, UnitExists = oldCF, oldNP, oldIP, oldIF, oldGI, oldUE
print("Rival guild crests on nameplates OK")

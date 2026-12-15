-- Kill streaks (the real KillStreak.lua): my killing blows in the open world,
-- a quiet chat line at 3, a small banner from 5 and for the guild's zone
-- counts, the streak lost on death, and what guildmates send.
local handlers, sent, chatLines, timers = {}, {}, {}, {}
local frames = {}
local function widget()
  return setmetatable({}, { __index = function(t, k)
    if k == "SetText" then return function(s, v) s.value = v end end
    if k == "Show" then return function(s) s.shown = true end end
    if k == "Hide" then return function(s) s.shown = false end end
    if k == "SetScript" then return function(s, name, fn) s[name] = fn end end
    if k == "CreateTexture" or k == "CreateFontString" then return function() return widget() end end
    if k == "RegisterEvent" then return function() end end
    return function() end
  end })
end
local kindOn = true
local B = {
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, ...) local t = { k }; for _, v in ipairs({ ... }) do t[#t + 1] = tostring(v) end; return table.concat(t, ":") end,
  Clip = function(s, n) return s:sub(1, n) end,
  Now = function() return 1000 end,
  After = function(_, fn) timers[#timers + 1] = fn end,
  Font = function(f) return f end,
  Comms = { On = function(k, f) handlers[k] = f end, Broadcast = function(k, ...) sent[#sent + 1] = { k, ... } end },
  Alerts = { KindOn = function() return kindOn end, BannerPoint = function() return "TOP", "TOP", 0, -120 end, Busy = function() return false end },
  Security = { Budget = function() return true end },
  PlayerTag = function(n) return n end,
  IsMe = function(n) return n == "Me" end,
  Short = function(n) return n end,
  InGuild = function() return true end,
  me = "Me", roster = { Me = {}, Mate = {} }, db = {},
}
local old = { CreateFrame, UIParent, DEFAULT_CHAT_FRAME, GetRealZoneText, IsInInstance, UnitGUID, CombatLogGetCurrentEventInfo }
CreateFrame = function() local f = widget(); frames[#frames + 1] = f; return f end
UIParent = widget()
DEFAULT_CHAT_FRAME = { AddMessage = function(_, s) chatLines[#chatLines + 1] = s end }
GetRealZoneText = function() return "Hillsbrad Foothills" end
local battleground = false
IsInInstance = function() return battleground, battleground and "pvp" or "none" end
UnitGUID = function() return "Player-1-ME" end
local cleu
CombatLogGetCurrentEventInfo = function() return unpack(cleu, 1, 10) end
assert(loadfile("KillStreak.lua"))("Blacktide", B)
local K = B.KillStreak
local events = frames[1]
local function test(ok, label) check(ok, "kill streak: " .. label) end
local function kill(dest, flags) cleu = { 0, "PARTY_KILL", false, "Player-1-ME", "Me", 0, 0, dest, "Enemy", flags or 0x548 }; events.OnEvent(events, "COMBAT_LOG_EVENT_UNFILTERED") end
local function toastText() local f = frames[2]; return f and f.text and f.text.value end

kill("Creature-0-1-1-1-1-1-1")
kill("Player-2-FRIEND", 0x510)
test(K.Streak() == 0 and #sent == 0, "creatures and friendly players don't count")
battleground = true
kill("Player-2-ENEMY")
test(K.Streak() == 0, "not in battlegrounds")
battleground = false
for _ = 1, 3 do kill("Player-2-ENEMY") end
test(K.Streak() == 3 and #sent == 3 and sent[3][1] == "KS" and sent[3][2] == "3" and sent[3][3] == "Hillsbrad Foothills", "each kill tells the guild my streak")
test(#chatLines == 1 and chatLines[1]:find("ks_three_me", 1, true) and not toastText(), "3 kills: one chat line, no banner")
kill("Player-2-ENEMY"); kill("Player-2-ENEMY")
test(toastText() and toastText():find("ks_streak_me:5", 1, true), "5 kills: the small banner")
events.OnEvent(events, "PLAYER_DEAD")
test(K.Streak() == 0 and sent[#sent][1] == "KSE" and sent[#sent][2] == "5" and chatLines[#chatLines]:find("ks_end_me:5", 1, true), "dying ends it, and says so")

-- guildmates, and the guild's count in a zone
local before = #chatLines
handlers.KS("Stranger", "GUILD", "k", "3", "Ashenvale")
handlers.KS("Mate", "WHISPER", "k", "3", "Ashenvale")
test(#chatLines == before, "only guildmates, only on the guild channel")
handlers.KS("Mate", "GUILD", "k", "3", "Ashenvale")
test(chatLines[#chatLines]:find("ks_three:Mate:Ashenvale", 1, true), "a guildmate's streak")
for _ = 1, 9 do handlers.KS("Mate", "GUILD", "k", "1", "Ashenvale") end
local queued = false
for _ = 1, 400 do frames[2].OnUpdate(frames[2], .1) if toastText() and toastText():find("ks_zone:10:Ashenvale", 1, true) then queued = true break end end
test(queued, "10 guild kills in a zone: the small banner")
handlers.KS("Mate", "GUILD", "k", "abc", "Ashenvale")
handlers.KS("Mate", "GUILD", "k", "5000", "Ashenvale")
test(true, "nonsense counts are ignored without errors")
kindOn = false
before = #chatLines
handlers.KS("Mate", "GUILD", "k", "3", "Duskwood")
test(#chatLines == before, "off in Settings: nothing")
kindOn = true

-- the splash: where banners show, and never on top of one
local busy = true
B.Alerts.Busy = function() return busy end
local splash = frames[2]
for _ = 1, 100 do splash.OnUpdate(splash, .1) end      -- (whatever was showing ends)
timers = {}
K.Splash("ks_title", "waiting", 12)
test(not (splash.text.value == "waiting"), "waits while a banner is up")
busy = false
for _, fn in ipairs(timers) do fn() end
test(splash.text.value == "waiting" and splash.shown, "then shows where the banners show")
B.Alerts.Busy = function() return false end

-- the test command sends nothing
local n = #sent
K.Test()
for _, fn in ipairs(timers) do fn() end
test(#sent == n, "/bt streak test sends nothing")

CreateFrame, UIParent, DEFAULT_CHAT_FRAME, GetRealZoneText, IsInInstance, UnitGUID, CombatLogGetCurrentEventInfo = unpack(old, 1, 7)

-- the level banner says DING, and the raid pictures are the game's loading screens
local alerts = io.open("Alerts.lua"):read("*a")
check(alerts:find('title = BT.Lf("alert_t_ding", level)', 1, true) ~= nil, "level banner: DING 40!")
check(alerts:find('level_max = { 888 }', 1, true) ~= nil, "level 60 plays the ding too")
local ui = io.open("RaidPointsUI.lua"):read("*a")
check(ui:find("Interface\\\\Glues\\\\LoadingScreens\\\\", 1, true) ~= nil and not ui:find("PorLaN", 1, true), "raid pictures from the game's loading screens, no other addon")
check(ui:find("hyjal={file=7963778", 1, true) ~= nil and ui:find("cavernas={file=7963774", 1, true) ~= nil
  and ui:find('onyxia={file=SCREENS.."LoadScreenRaid"', 1, true) ~= nil, "the screens found in game: Hyjal and Barrow Deeps by file id, Onyxia by path")

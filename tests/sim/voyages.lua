-- Voyages: members' Guilds of WoW events stay "not checked by an officer" (stand-alone: the real Voyages.lua)
local noop = function() end
local stub = function() return setmetatable({}, { __index = function() return noop end }) end
CreateFrame = stub
C_Timer = { After = noop, NewTicker = stub }
GetTime = function() return 100 end
local NOW = 1800000000
local handlers, sent = {}, {}
local officer = false
local bton = {}
BT = setmetatable({
  On = function(e, fn) bton[e] = bton[e] or {}; table.insert(bton[e], fn) end,
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,   -- (Core.lua: a unit call, no secrets here)
  db = {}, roster = { Me = {}, Mem = {}, Boss = {}, Spam = {} }, me = "Me",
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k) return k end,
  Now = function() return NOW end,
  Short = function(n) return (tostring(n):gsub("%-[^%-]*$", "")) end,
  SafeName = function(s, n) s = tostring(s or ""):gsub("|", ""); return s:sub(1, n or 60) end,
  IsMe = function(n) return n == "Me" end,
  GuildName = function() return "Blacktide" end,
  InGuild = function() return true end,
  IsOfficerName = function(n) return n == "Boss" end,
  IsOfficerSelf = function() return officer end,
  UI = setmetatable({ colors = { accent = { 1, 1, 1 }, dim = { 1, 1, 1 } } }, { __index = function() return noop end }),
  Err = function(w, e) print("ERR", w, e) end,
}, { __index = function() return noop end })
BT.Comms = setmetatable({ On = function(k, fn) handlers[k] = fn end, Broadcast = function(kind, ...) sent[#sent + 1] = { kind, ... } end },
  { __index = function() return noop end })
BT.Security = { Budget = function() return true end, Allow = function() return true end }
assert(loadfile("Voyages.lua"))("Blacktide", BT)
local V = BT.Voyages
local function ev(id) return V.Get(id) end
local T = NOW + 86400

handlers.VU("Mem", "GUILD", "x", "g123", NOW, T, 5, "Raid night", "bring flasks")
check(ev("g123") and ev("g123").unchecked and ev("g123").by == "Mem", "voyages: a member's Guilds of WoW event shows, 'not checked by an officer'")
handlers.VU("Stranger", "GUILD", "x", "g124", NOW, T, 5, "Fake", "")
handlers.VU("Mem", "WHISPER", "x", "g125", NOW, T, 5, "Fake", "")
handlers.VU("Mem", "GUILD", "x", "abc", NOW, T, 5, "Not GoW", "")
check(not ev("g124") and not ev("g125") and not ev("abc"), "voyages: never from outside the guild, by whisper, or with an id that is not Guilds of WoW's")
-- an officer's voyage is never overwritten; an officer's word checks it
handlers.VE("Boss", "GUILD", "x", "g200", NOW, T, 1, "gow", "Officer raid", "")
handlers.VU("Mem", "GUILD", "x", "g200", NOW + 10, T, 5, "Hijacked", "")
check(ev("g200").title == "Officer raid" and not ev("g200").unchecked, "voyages: a member's import never replaces an officer's voyage")
handlers.VE("Boss", "GUILD", "x", "g123", NOW + 5, T, 5, "gow", "Raid night", "bring flasks")
check(ev("g123") and not ev("g123").unchecked and ev("g123").by == "Boss", "voyages: an officer confirming it makes it checked")
-- removed by an officer: never back
handlers.VU("Mem", "GUILD", "x", "g300", NOW, T, 5, "Spam event", "")
handlers.VD("Boss", "GUILD", "x", "g300", NOW + 5)
handlers.VU("Mem", "GUILD", "x", "g300", NOW + 50, T, 5, "Spam event", "")
check(not ev("g300"), "voyages: one an officer removed never comes back from a member")
-- caps
for i = 1, 40 do handlers.VU("Spam", "GUILD", "x", "g9" .. i, NOW, T, 5, "Spam " .. i, "") end
local spam = 0
for _, e in ipairs(V.List()) do if e.by == "Spam" then spam = spam + 1 end end
check(spam == 25, "voyages: at most 25 unchecked events per member (" .. spam .. ")")
-- my own import goes out as VU, unchecked
check(V.SaveUnchecked("g777", T, 5, "My import", "") == true and sent[#sent][1] == "VU" and ev("g777").unchecked, "voyages: a member's import is sent unchecked")
check(V.SaveUnchecked("x777", T, 5, "Not GoW", "") == false, "voyages: only Guilds of WoW ids")

-- Guilds of WoW events I can add that are not in the game calendar (read only)
date = date or os.date                                -- (WoW's global)
local GOWDAY = os.time({ year = 2027, month = 1, day = 20, hour = 20 })
local calTitles = { "Raid night [K1]" }                   -- (GoW puts its event key in the title)
C_DateAndTime = { GetServerTimeLocal = function() return GOWDAY - 86400 end }
C_AddOns = { IsAddOnLoaded = function(n) return n == "GuildsOfWoW" end }
C_Calendar = {
  GetMonthInfo = function(mo) if mo == 0 then return { month = 1, year = 2027, numDays = 31 } end return { month = 1 + mo, year = 2027, numDays = 28 } end,
  GetNumDayEvents = function(mo, day) return (mo == 0 and day == 20) and #calTitles or 0 end,
  GetDayEvent = function(mo, day, i) return { title = calTitles[i] } end,
}
local opened = {}
GuildsOfWow = { AttendanceManager = { upcomingEvents = { events = {
  { title = "Raid night", eventKey = "[K1]", eventDate = GOWDAY, guild = "Blacktide", isEventManager = true },
  { title = "Fishing derby", eventKey = "[K2]", eventDate = GOWDAY, guild = "Blacktide", isEventManager = true },
  { title = "Not mine to add", eventKey = "[K3]", eventDate = GOWDAY, guild = "Blacktide", isEventManager = false },
  { title = "Other guild", eventKey = "[K4]", eventDate = GOWDAY, guild = "Someone", isEventManager = true },
  { title = "Already over", eventKey = "[K5]", eventDate = GOWDAY - 3 * 86400, guild = "Blacktide", isEventManager = true },
} } }, Core = { ToggleTabs = function(_, t) opened[#opened + 1] = t end, ToggleWindow = function() opened[#opened + 1] = "window" end } }
check(#V.GowMissing() == 0, "gow calendar: nothing is said before the calendar has loaded")
for _, fn in ipairs(bton.CALENDAR_UPDATE_EVENT_LIST or {}) do fn() end
local miss = V.GowMissing()
check(#miss == 1 and miss[1].title == "Fishing derby", "gow calendar: only my guild's coming events that I can add and that aren't in the calendar (" .. #miss .. ")")
calTitles[2] = "Fishing derby [K2]"
check(#V.GowMissing() == 0, "gow calendar: once added to the calendar, it's no longer listed")
V.OpenGoWEvents()
check(opened[1] == "events" and opened[2] == "window", "gow calendar: Guilds of WoW opens on its Events tab")
-- Accounting feed ignores the truncated display IDs and calendar title matching.
local oldGuild,oldRegion,oldRealm=GetGuildInfo,GetCurrentRegion,GetNormalizedRealmName
GetGuildInfo=function() return "Blacktide",nil,nil,"DemoRealm" end
GetCurrentRegion=function() return 1 end
GetNormalizedRealmName=function() return "DemoRealm" end
local hashBT={}
assert(loadfile("Security.lua"))("Blacktide",hashBT)
BT.Security.SHA256=hashBT.Security.SHA256
local list=GuildsOfWow.AttendanceManager.upcomingEvents.events
list[1].id="abcdefghijklmn-one";list[2].id="abcdefghijklmn-two"
for _,e in ipairs(list) do e.guildRealmNormalized="DemoRealm";e.guildRegionId=1 end
local selected=V.RaidEvents()
check(#selected==2 and selected[1].id~=selected[2].id and #selected[1].id==64,"Musters: full scoped IDs do not collide after display prefix")
local id=selected[1].id
local event=selected[1].sourceId==list[1].id and list[1] or list[2]
event.eventDate=event.eventDate+86400;event.title="Renamed"
local same=false
for _,e in ipairs(V.RaidEvents()) do if e.id==id then same=true end end
check(same,"Musters: rescheduled occurrence keeps accounting identity")
list[#list+1]=event
check(#V.RaidEvents()==1,"Musters: conflicting duplicate occurrence withheld")
event.guildRegionId=2
check(#V.RaidEvents()==1,"Musters: foreign region excluded")
GetGuildInfo,GetCurrentRegion,GetNormalizedRealmName=oldGuild,oldRegion,oldRealm
-- answers given on the Guilds of WoW website / in Discord: read, shared, counted
list[1].inviteMembers = { { name = "Ana", inviteStatus = 1 }, { name = "Bo", inviteStatus = 2 },
  { name = "Cy", inviteStatus = 8 }, { name = "Dee", inviteStatus = 0 }, { name = "Me", inviteStatus = 2 } }
officer, sent = true, {}
V.ShareWeb()
local ga
for _, m in ipairs(sent) do if m[1] == "GA" then ga = m end end
check(ga and ga[2] == "abcdefghijklmnone" and ga[3] == "[K1]" and ga[7]:find("Ana:1", 1, true) and ga[7]:find("Bo:3", 1, true)
  and ga[7]:find("Cy:2", 1, true) and not ga[7]:find("Dee", 1, true), "web answers: my Guilds of WoW data, shared as yes / maybe / no")
local musters = { id = "gabcdefghijklmn", rsvp = { Me = 1 } }
local y, mb, no, web = V.Counts(musters)
check(y == 2 and mb == 1 and no == 1 and web == 3, "web answers: counted for whoever didn't answer here (my own answer here wins)")
sent = {}
V.ShareWeb()
check(#sent == 0, "web answers: nothing sent again while nothing changed")
-- a guildmate receives them from an officer, never from just anyone
BT.db.gowAnswers = nil
handlers.GA("Spam", "GUILD", "x", "zz9", "[K9]", NOW, 1, 1, "Fake:1")
check(not next(V.WebAnswers({ id = "gzz9" })), "web answers: not from a member who isn't an officer")
handlers.GA("Boss", "GUILD", "x", "zz9", "[K9]", NOW, 1, 1, "Ana:1,Bo:2")
local got = V.WebAnswers({ id = "x", cal = { title = "Boss night [K9]" } })
check(got.ana == 1 and got.bo == 2, "web answers: from an officer, matched to the calendar event by its GoW key")

-- a GoW event passed on to the guild, now also in the game calendar (GoW titles it
-- "Name-GoW<key>", some minutes apart): listed once, the calendar's
do
  handlers.VU("Mem", "GUILD", "x", "g717650", NOW, T + 7200, 5, "Yule Tidings", "")
  local function count()
    local n = 0
    for _, e in ipairs(V.List()) do if e.title == "Yule Tidings" then n = n + 1 end end
    return n
  end
  check(count() == 1, "yule: the passed-on event, before the calendar has it")
  local oldList = V.Cal.list
  V.Cal.list = { { id = "c1", t = T + 7200 + 600, title = "Yule Tidings", cal = { title = "Yule Tidings-GoW717650" } } }
  check(count() == 1, "yule: once in the calendar, listed only once")
  V.Cal.list = oldList
  -- and an officer's own copy titled with GoW's key: still once, the officer's, named without the key
  handlers.VE("Boss", "GUILD", "x", "g999", NOW + 20, T + 7200 + 60, 5, "gow", "Yule Tidings-GoW717650", "")
  local seen, title = 0, nil
  for _, e in ipairs(V.List()) do
    if e.title and e.title:find("Yule", 1, true) then seen = seen + 1; title = e.title; check(not e.unchecked, "yule: the officer's copy is kept") end
  end
  check(seen == 1 and title == "Yule Tidings", "yule: three ways in, one event, no GoW key in its name")
  -- answers on either copy: one per character, the shown copy's first, nothing saved changed
  handlers.VR("Mem", "GUILD", "x", "g717650", 1)
  handlers.VR("Boss", "GUILD", "x", "g717650", 1)
  handlers.VR("Boss", "GUILD", "x", "g999", 3)
  local shown
  for _, e in ipairs(V.List()) do if e.title == "Yule Tidings" then shown = e end end
  local y, m, n = V.Counts(shown)
  check(shown.id == "g999" and y == 1 and n == 1 and m == 0, "yule: Mem's answer from the other copy counts; Boss once, as on the shown copy")
  local saved = V.Get("g999")
  check(saved.rsvp.Mem == nil and saved.rsvp.Boss == 3, "yule: the saved copy is unchanged")
  -- an alt is its main: Mem answers again with an alt (on the shown copy): still one player
  local oldLinks = BT.Links
  BT.roster.Alty = BT.roster.Alty or { rank = "Grunt", rankIndex = 8 }
  BT.Links = { MainOf = function(n) if n == "Alty" then return "Mem", "confirmed" end end }
  handlers.VR("Alty", "GUILD", "x", "g999", 2)
  for _, e in ipairs(V.List()) do if e.title == "Yule Tidings" then shown = e end end
  y, m, n = V.Counts(shown)
  local mem = V.Answers(shown).mem
  check(y == 0 and m == 1 and n == 1 and mem and mem.as == "Alty" and mem.state == 2, "yule: an alt counts as its main, once")
  BT.Links = oldLinks
  -- a saved copy of a calendar event (same id): my calendar's own event is the one shown
  handlers.VE("Boss", "GUILD", "x", "c7e266f94", 0, T + 20000, 5, "bt", "Night Party", "")
  local calEv = { id = "c7e266f94", t = T + 20000, title = "Night Party", rsvp = { Lakhae = 1 }, cal = { title = "Night Party" } }
  local oldList2, oldById = V.Cal.list, V.Cal.byId
  V.Cal.list, V.Cal.byId = { calEv }, { c7e266f94 = calEv }
  local nightly = 0
  for _, e in ipairs(V.List()) do if e.title == "Night Party" then nightly = nightly + 1 end end
  check(nightly == 1 and V.Get("c7e266f94") == calEv, "calendar: my calendar's event, not a saved copy with its id")
  V.Cal.list, V.Cal.byId = oldList2, oldById
end

GuildsOfWow, C_Calendar, C_AddOns, C_DateAndTime = nil, nil, nil, nil
BT = nil

-- Voyages: members' Guilds of WoW events stay "not checked by an officer" (stand-alone: the real Voyages.lua)
local noop = function() end
local stub = function() return setmetatable({}, { __index = function() return noop end }) end
CreateFrame = stub
C_Timer = { After = noop, NewTicker = stub }
GetTime = function() return 100 end
local NOW = 1800000000
local handlers, sent = {}, {}
local officer = false
BT = setmetatable({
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
BT = nil

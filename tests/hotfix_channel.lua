-- The guild's channel details (CK): who is believed, and old stored revisions (stand-alone)
local noop = function() end
local stub = function() return setmetatable({}, { __index = function() return noop end }) end
CreateFrame = stub
C_Timer = { After = noop, NewTicker = stub }
local clock = 100
local passed=0
local function check(v,msg) assert(v,msg);passed=passed+1 end
GetTime = function() return clock end
GetNormalizedRealmName = function() if SIM_REALM then return "Realm" end end
GetRealmName = function() return SIM_REALM and "Realm" or "" end
hooksecurefunc = noop
local NOW = 1800000000
local officer = "Lakynn Timesong"
BT = setmetatable({
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,   -- (Core.lua: a unit call, no secrets here)
  db = { communityByGuild = { Blacktide = { rev = 0, by = "", allies = {}, chan = { name = "BBGold", pw = "pw", rev = NOW + 999999 } } } },
  roster = { [officer] = { rankIndex = 1 }, Mem = { rankIndex = 7 } },
  Config = { community = { lobby = "BBGLobby", legacyChannels = {} } },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k) return k end,
  Now = function() return NOW end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  Short = function(n) return (tostring(n):gsub("%-[^%-]*$", "")) end,
  IsOfficerName = function(n) local r = n and BT.roster[n]; return r ~= nil and r.rankIndex <= 3 end,
  GuildName = function() return "Blacktide" end,
  InGuild = function() return true end,
  Err = function(w, e) print("ERR", w, e) end,
  UI = stub(),
}, { __index = function() return noop end })
local handlers = {}
BT.Comms = setmetatable({ On = function(k, fn) handlers[k] = fn end }, { __index = function() return noop end })
assert(loadfile("Security.lua"))("Blacktide", BT)
BT.Registry = stub()
assert(loadfile("Network.lua"))("Blacktide", BT)
local N = BT.Network
local function chan() return N.Data().chan end
check(chan() == nil, "poisoned stored credential is discarded")
-- a CK by whisper is never believed, even from our officer
handlers.CK(officer, "WHISPER", "x", NOW + 10, "BBGwhisper", "Passw0rd22")
check(chan() == nil, "channel: a whispered CK is ignored")
-- a CK far in the future is ignored on the guild channel too
handlers.CK(officer, "GUILD", "x", NOW + 99999, "BBGfuture", "Passw0rd22")
check(chan() == nil, "channel: a CK far in the future is ignored")
-- a member is not believed
handlers.CK("Mem", "GUILD", "x", NOW + 10, "BBGmember", "Passw0rd22")
check(chan() == nil, "channel: a CK from a member is ignored")
handlers.CK(officer .. "-OtherRealm", "GUILD", "x", NOW + 10, "BBGfake", "Passw0rd22")
check(chan() == nil, "channel: a CK from our officer's name on another realm is ignored")
-- the normal path: our officer on the guild channel
handlers.CK(officer, "GUILD", "x", NOW + 10, "BBGnew", "Passw0rd22")
check(chan().name == "BBGnew" and chan().rev == NOW + 10, "channel: our officer's CK on the guild channel is stored")


-- A new login just after a previous CK must get a fresh guild broadcast.
BT.IsOfficerSelf = function() return true end
local sent, delay, callback
BT.Comms.Broadcast=function(kind,rev,name,pw) sent={kind,rev,name,pw} end
BT.After=function(d,fn) delay,callback=d,fn end
clock=clock+1
handlers.KQ("Mem","GUILD","x",0)
check(type(callback)=="function" and delay>=29,"request waits out prior broadcast cooldown")
clock=clock+delay
callback()
check(sent and sent[1]=="CK" and sent[3]=="BBGnew","late login receives guild-only CK")
print("1.2.3 channel hotfix: "..passed.." checks passed")

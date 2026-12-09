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
BT.RealOfficerSelf = function() return true end
local sent, delay, callback
BT.Comms.Broadcast=function(kind,rev,name,pw) sent={kind,rev,name,pw} end
BT.After=function(d,fn) delay,callback=d,fn end
clock=clock+1
handlers.KQ("Mem","GUILD","x",0)
check(type(callback)=="function" and delay>=29,"request waits out prior broadcast cooldown")
clock=clock+delay
callback()
check(sent and sent[1]=="CK" and sent[3]=="BBGnew","late login receives guild-only CK")
-- Invalid saved records must not crash configuration access.
BT.db.communityByGuild.Blacktide.chan = true
check(chan()==nil,"non-table saved credential discarded")
BT.db.communityByGuild.Blacktide.chan = {name="BBGnew",pw="Passw0rd22",rev=NOW+10}
handlers.CK(officer,"GUILD","x",NOW+11,"","unexpected")
check(chan().name=="BBGnew","malformed clear rejected")
clock=clock+100;callback=nil
handlers.KQ("Mem","GUILD","x","malformed")
check(callback==nil,"invalid request revision refused")
handlers.KQ("Mem","GUILD","x",0)
check(type(callback)=="function","valid request queued")
BT.RealOfficerSelf=function() return false end
sent=nil;callback()
check(sent==nil,"demoted officer cannot send delayed credentials")
BT.RealOfficerSelf=function() return true end
clock=clock+100;callback=nil
handlers.KQ("Mem","GUILD","x",0)
BT.GuildName=function() return "Other Guild" end
callback()
check(sent==nil,"delayed credentials cannot cross guild boundary")
BT.GuildName=function() return "Blacktide" end
clock=clock+100;callback=nil
handlers.KQ("Mem","GUILD","x",0)
BT.roster.Mem=nil;callback()
check(sent==nil,"departed requester cannot receive delayed credentials")

-- Real transport queue: check again at delivery, not only when enqueued.
local guild, officerRank, wire, pumps = "Blacktide", true, {}, {}
BT.GuildName=function() return guild end
BT.RealOfficerSelf=function() return officerRank end
BT.MyGuildCfg=function() return {key="blacktide"} end
BT.Config.addonPrefix="BLKT"
C_ChatInfo=nil
SendAddonMessage=function(_,msg) wire[#wire+1]=msg end
C_Timer.NewTicker=function(_,fn)
  local t={fn=fn};t.Cancel=function() t.dead=true end;pumps[#pumps+1]=t;return t
end
assert(loadfile("Comms.lua"))("Blacktide",BT)
local function drain()
  for _=1,3 do for _,t in ipairs(pumps) do if not t.dead then t.fn() end end end
end
BT.Comms.Broadcast("CK",NOW+10,"BBGnew","Passw0rd22")
BT.Comms.Broadcast("KQ",0)
guild="Other Guild";drain()
check(#wire==0,"queued recovery is not sent to a different guild")
BT.Comms.Broadcast("CK",NOW+10,"BBGnew","Passw0rd22")
officerRank=false;drain()
check(#wire==0,"queued credentials discarded after demotion")
officerRank=true
BT.Comms.Broadcast("CK",NOW+10,"BBGnew","Passw0rd22");drain()
check(#wire==1,"valid authorized transmission still works")
print("1.2.3 channel hotfix: "..passed.." checks passed")

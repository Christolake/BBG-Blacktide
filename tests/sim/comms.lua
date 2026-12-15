-- What each channel may carry, and who is believed on the Fleet channel (stand-alone: the real Comms.lua)
local noop = function() end
local stub = function() return setmetatable({}, { __index = function() return noop end }) end
CreateFrame = stub
C_Timer = { After = noop, NewTicker = stub }
GetTime = function() return 0 end
GetNormalizedRealmName = function() if SIM_REALM then return "Realm" end end
GetRealmName = function() return SIM_REALM and "Realm" or "" end
local IDS = { BBGArmada = 5, BBGLobby = 6, BBGFleet1 = 7 }
GetChannelName = function(n) return IDS[n] or 0 end
local events, got = {}, {}
BT = setmetatable({
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,   -- (Core.lua: a unit call, no secrets here)
  db = { versions = {} },
  roster = { Alice = { rankIndex = 0 }, Mem = { rankIndex = 7 }, Bob = { rankIndex = 7 } },
  Config = { addonPrefix = "BLKT", version = "1.3.0-beta4", community = { lobby = "BBGLobby" } },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Short = function(n) return (tostring(n):gsub("%-[^%-]*$", "")) end,
  SafeName = function(s) return tostring(s or "") end,
  SenderKey = function(s) return s end,
  IsMe = function(n) return n == "Me" end,
  GuildName = function() return "Blacktide" end,
  InGuild = function() return true end,
  HasSisterGuild = function() return true end,
  SameGuild = function(a, b) return type(a) == "string" and type(b) == "string" and a:lower() == b:lower() end,
  IsSisterGuild = function(g) return g == "The Tide Rises" end,
  On = function(ev, fn) events[ev] = fn end,
  Err = function(w, e) print("ERR", w, e) end,
}, { __index = function() return noop end })
BT.Network = { ChannelName = function() return "BBGArmada" end, Authenticate = function(who, g) return true, g == "Blacktide" end }
assert(loadfile("Security.lua"))("Blacktide", BT)
assert(loadfile("Comms.lua"))("Blacktide", BT)
BT.Fleet = { Id = function() return 7 end, ChannelName = function() return "BBGFleet1" end }
assert(loadfile("Fleet.lua"))("Blacktide", BT)                  -- (the real Vouch)
BT.Fleet.Id, BT.Fleet.ChannelName = function() return 7 end, function() return "BBGFleet1" end
BT.Crew = { SisterGuilds = function() return { "The Tide Rises" } end }
BT.Officers = { GuildOf = function() return nil end }
local observeProvenance, verified
for _, k in ipairs({ "GP", "AP", "PM", "LK", "LH", "AC", "B1", "RV" }) do
  BT.Comms.On(k, function(sender, dist)
    if k == "GP" and observeProvenance then verified = BT.Comms.fromVerified; got[1] = BT.Comms.fromGuild
    else got[#got + 1] = k .. "@" .. tostring(BT.Comms.fromChannel) .. ":" .. tostring(BT.Comms.fromGuild) end
  end)
end
local function hear(kind, guild, sender, id)
  got = {}
  events.CHAT_MSG_ADDON(nil, "BLKT", kind .. "^x^" .. guild .. "^a^b", "CHANNEL", sender, "", 0, id, "")
  return got[1]
end
-- Retired recruitment wire is rejected even if a stale handler is registered.
for _,k in ipairs({"JR","JA","JQ","JD","JS"}) do
  BT.Comms.On(k,function() got[1]="retired" end)
  check(hear(k,"Blacktide","Alice",6)==nil,"retired recruitment lobby: "..k)
  got={}
  events.CHAT_MSG_ADDON(nil,"BLKT",k.."^x^a","GUILD","Alice","",0,0,"")
  check(not got[1],"retired recruitment guild: "..k)
  got={}
  events.CHAT_MSG_ADDON(nil,"BLKT",k.."^x^a","WHISPER","Alice","",0,0,"")
  check(not got[1],"retired recruitment whisper: "..k)
end
-- BST traffic is gated even before the normal Company channel checks.
BT.Comms.On("BTA",function() got[1]="BST" end)
check(hear("BTA","Blacktide","Alice",7)==nil,"BST transport disabled by default")
BT.Trust={Enabled=function() return true end,Domain=function() return "US:RPPVP:Horde:blacktide" end}
for _,k in ipairs({"BTA","BTR","BTD"}) do
  if k ~= "BTA" then BT.Comms.On(k,function() got[1]="BST" end) end
  check(hear(k,"Blacktide","Alice",7)=="BST","BST credential traffic uses Company channel")
  check(hear(k,"Blacktide","Alice",5)=="BST" and hear(k,"Blacktide","Alice",6)==nil,"BST signed documents use restricted recovery, never lobby")
end
BT.Trust=nil
-- the Fleet's own kinds never come over the Armada channel or the lobby
for _, k in ipairs({ "GP", "AP", "PM", "LK" }) do
  check(hear(k, "Blacktide", "Alice", 5) == nil, "comms: " .. k .. " on the Armada channel is dropped")
  check(hear(k, "Blacktide", "Alice", 6) == nil, "comms: " .. k .. " on the lobby is dropped")
  check(hear(k, "Blacktide", "Alice", 7) == k .. "@fleet:Blacktide", "comms: " .. k .. " on the Fleet channel from a guildmate is heard")
end
check(hear("LH", "Blacktide", "Alice", 6) == nil, "comms: LH on the lobby is dropped")
-- Only signed-list and officer discovery traffic remains on the recovery channel.
check(hear("LH", "Blacktide", "Alice", 5) == "LH@community:Blacktide", "recovery: local officer hello preserved")
check(hear("LH", "The Tide Rises", "Tia", 5) == "LH@community:The Tide Rises", "recovery: sister officer hello preserved")
check(hear("LH", "Sea Wolves", "Wolf", 5) == nil, "recovery: external guild rejected")
for _, k in ipairs({"AC", "B1"}) do
  check(hear(k, "Blacktide", "Alice", 5) == nil, "retired alliance reception: " .. k)
  check(not BT.Comms.Community(k, "test"), "retired alliance transmission: " .. k)
end
-- Armada traffic is not taken on the Fleet channel
check(hear("AC", "Blacktide", "Alice", 7) == nil, "comms: AC on the Fleet channel is dropped")
check(hear("B1", "Blacktide", "Alice", 7) == nil, "comms: B1 on the Fleet channel is dropped")
-- a guild outside the Fleet on the Fleet channel
check(hear("GP", "Sea Wolves", "Wolf", 7) == nil, "comms: a guild outside the Fleet on the Fleet channel is dropped")
-- a guildmate pretending to be the other ship
check(hear("GP", "The Tide Rises", "Mem", 7) == nil, "comms: a guildmate claiming the other ship is dropped")
-- the other ship before its roster has arrived: heard, but not verified
got = {}
observeProvenance = true
hear("GP", "The Tide Rises", "Tess", 7)
check(got[1] == "The Tide Rises" and verified == false, "comms: the other ship before its roster arrived: unverified")
-- once its roster is known, someone not on it is dropped; someone on it is verified
BT.db.crewRoster = { ["The Tide Rises"] = { t = 1800000000, members = { Tess = {} } } }
BT.Now = function() return 1800000000 end
verified = nil
hear("GP", "The Tide Rises", "Tess", 7)
check(got[1] == "The Tide Rises" and verified == true, "comms: on the other ship's roster: verified")
got = {}
hear("GP", "The Tide Rises", "Stranger", 7)
check(got[1] == nil, "comms: claiming the other ship but not on its roster: dropped")
-- the game showed their guild (seen in the world)
local seenAs = { Seen1 = "The Tide Rises", Wolfy = "Sea Wolves" }
BT.Network.SeenGuildOf = function(n) return seenAs[n] end
verified = nil
hear("GP", "The Tide Rises", "Seen1", 7)
check(got[1] == "The Tide Rises" and verified == true, "comms: the game showed the other ship's guild: verified, roster or not")
got = {}
hear("GP", "The Tide Rises", "Wolfy", 7)
check(got[1] == nil, "comms: the game showed another guild: dropped, whatever the message claims")
-- by whisper: the officers' exchanges reach their handlers (the Fleet channel
-- among them: it crosses to the other ship only this way); the Armada channel never
got = {}
for _, k in ipairs({ "LS", "LD", "LKR", "XR", "XM", "CK" }) do
  BT.Comms.On(k, function(sender, dist) got[#got + 1] = k .. "@" .. dist .. ":" .. sender end)
end
check(not pcall(BT.Comms.On,"GP",function() end),"duplicate registration rejected")
local function whisper(kind, sender)
  got = {}
  events.CHAT_MSG_ADDON(nil, "BLKT", kind .. "^x^a^b^c", "WHISPER", sender, "", 0, 0, "")
  return got[1]
end
for _, k in ipairs({ "LS", "LD", "LKR", "XR", "XM" }) do
  check(whisper(k, "Tia") == k .. "@WHISPER:Tia", "comms: " .. k .. " by whisper reaches its handler")
end
for _, k in ipairs({ "CK", "GP", "AP", "BTA", "BTR", "BTD" }) do
  check(whisper(k, "Tia") == nil, "comms: " .. k .. " by whisper is dropped")
end
-- versions: betas compare by number
check(BT.Comms.VersionAtLeast("1.3.0-beta5", "1.3.0-beta4") and not BT.Comms.VersionAtLeast("1.3.0-beta3", "1.3.0-beta4")
  and BT.Comms.VersionAtLeast("1.3.0", "1.3.0-beta4") and not BT.Comms.VersionAtLeast("1.2.9", "1.3.0-beta4"), "comms: versions compare (betas by number)")
-- Version notices are only peer hints, never output the claimed version.
local notices = {}
BT.Print=function(v) notices[#notices+1]=v end
BT.L.update_available="Check official release page."
BT.Now=function() return 1800000000 end
local function hello(sender, version)
  events.CHAT_MSG_ADDON(nil, "BLKT", "H^x^"..version, "GUILD", sender, "", 0, 0, "")
end
hello("Stranger", "9.9.9")
check(not BT.db.versions.Stranger and #notices==0, "version: non-roster sender rejected")
hello("Alice", "9.9.9")
check(BT.db.versions.Alice=="9.9.9" and #notices==0, "version: one guildmate alone does not trigger a notice")
hello("Alice", "9.9.9")
check(#notices==0, "version: the same guildmate twice still counts once")
hello("Stranger", "9.9.9")
check(#notices==0, "version: non-roster sender does not count as a second reporter")
hello("Bob", "9.9.9")
check(#notices==1 and notices[1]==BT.L.update_available, "version: second guildmate triggers the generic notice")
hello("Mem", "9.9.9")
check(#notices==1, "version: generic notice shown once per session")
hello("Alice", "9.9.9|Tbad")
check(BT.db.versions.Alice=="9.9.9" and #notices==1, "version: malformed payload ignored")
local updateVersions={}
BT.Alerts={UpdateNotice=function(v) updateVersions[#updateVersions+1]=v or "generic" end}
BT.IsOfficerName=function(n) return n=="Alice" end
hello("Alice","9.9.10-beta1")
check(#updateVersions==0,"version: prerelease does not trigger maintenance banner")
hello("Alice","1.3.1")
check(#updateVersions==1 and updateVersions[1]=="1.3.1","version: officer stable version reported")
hello("Alice","9.9.10")
check(#updateVersions==1,"version: exact banner deduped")
BT = nil

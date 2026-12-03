-- ============================================================================
--  Blacktide tests (issue #16): run outside the game with plain Lua 5.1
--    lua5.1 tests/run.lua          (from the repository's top folder)
--  Loads the real Security.lua and Registry.lua with small stand-ins for the
--  game, and checks SHA-256, signature checking and the signed-list rules.
--  Uses a throw-away TEST key (tests/fixtures.lua), never the real ones.
--  Exits with an error (failing the GitHub check) when any case fails.
-- ============================================================================
if not bit then                                       -- (WoW has it built in)
  local ok, bitlib = pcall(require, "bit")            -- LuaBitOp
  if not ok then error("needs the 'bit' module (LuaBitOp): apt install lua-bitop") end
  bit = bitlib
end

local F = dofile("tests/fixtures.lua")
local failed, passed = 0, 0
local function check(cond, what)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL  " .. what) end
end

-- ---------------------------------------------------------------------------
--  A minimal "game" for the two files
-- ---------------------------------------------------------------------------
local clock = 0
GetTime = function() return clock end
time = time or os.time
CreateFrame = function() return { SetScript = function() end, Hide = function() end, Show = function() end } end
C_Timer = { NewTicker = function() return {} end, After = function() end }

local handlers = {}
local BT = {
  db = {}, roster = {},
  Config = { guilds = { blacktide = { key = "blacktide", displayName = "Blacktide", nameMatch = { "blacktide" }, company = "blacktide", officerMaxRank = 3 },
                        tiderises = { key = "tiderises", displayName = "The Tide Rises", nameMatch = { "the tide rises" }, company = "blacktide", officerMaxRank = 2 } },
             authority = { guild = "Blacktide", e = "010001", minVersion = 0, keys = { { name = "Test", n = F.n } } } },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k) return k end,
  Print = function() end, Err = function(w, e) print("ERR", w, e) end,
  Now = function() return F.now end,
  On = function() end,
  After = function() end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  GuildName = function() return BT_GUILD end,
  InGuild = function() return true end,
  HasSisterGuild = function() return true end,
  CompanyOf = function() return "blacktide" end,
  IsOfficerSelf = function() return false end,
  IsOfficerName = function() return false end,
  UI = {}, Network = {},
}
BT.Comms = {
  On = function(kind, fn) handlers[kind] = fn end,
  CommunityAny = function() end, LobbyId = function() return 1 end,
  Lobby = function() end, Broadcast = function() end,
}
BT_GUILD = "Blacktide"
GetNormalizedRealmName = function() return "Realm" end
function BT.GuildCfgByName(g)
  for _, cfg in pairs(BT.Config.guilds) do
    if g and g:lower() == cfg.nameMatch[1] then return cfg end
  end
end
local function load(file)
  local chunk = assert(loadfile(file))
  chunk("Blacktide", BT)
end
load("Security.lua")
load("Registry.lua")
load("Officers.lua")
local S, R, O = BT.Security, BT.Registry, BT.Officers

-- ---------------------------------------------------------------------------
--  SHA-256 (published test vectors)
-- ---------------------------------------------------------------------------
check(S.SHA256("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855", "sha256 of the empty string")
check(S.SHA256("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", "sha256 of abc")
check(S.SHA256("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq") ==
  "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1", "sha256 of the 56-byte vector")
check(S.SHA256(string.rep("a", 64)) == "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb", "sha256 of 64 x a")
check(S.SHA256(string.rep("a", 1000)) == "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3", "sha256 of 1000 x a")

-- ---------------------------------------------------------------------------
--  Signature checking (RSA PKCS#1 v1.5 + SHA-256)
-- ---------------------------------------------------------------------------
check(S.Verify(F.msg, F.sig, F.n, "010001") == true, "a valid signature passes")
check(not S.Verify(F.msg .. "!", F.sig, F.n, "010001"), "a changed message fails")
local flipped = F.sig:sub(1, -2) .. (F.sig:sub(-1) == "0" and "1" or "0")
check(not S.Verify(F.msg, flipped, F.n, "010001"), "a changed signature fails")
check(not S.Verify(F.msg, F.otherSig, F.n, "010001"), "a signature from another key fails")
check(not S.Verify(F.msg, string.rep("0", #F.n), F.n, "010001"), "an all-zero signature fails")
check(S.VerifyAuthority(F.msg, F.sig) == true, "the key ring accepts a signature from one of its keys")

-- ---------------------------------------------------------------------------
--  The signed community list (RD messages, Registry.lua)
-- ---------------------------------------------------------------------------
local CHUNK = 170
local function send(list, sender, version, names, sig)
  local text = table.concat(names or list.names, ";") .. "|" .. (sig or list.sig)
  local chunks = {}
  for i = 1, #text, CHUNK do chunks[#chunks + 1] = text:sub(i, i + CHUNK - 1) end
  clock = clock + 100                                    -- (past the per-sender limits)
  for i, c in ipairs(chunks) do handlers.RD(sender, "CHANNEL", "x", i, #chunks, version or list.version, c) end
end
local function members() return table.concat(R.Members(), ",") end

check(not R.IsSigned(), "a fresh install has no signed list")
send(F.lists.v1, "Alice", nil, nil, string.rep("0", #F.n))
check(not R.IsMember("Old Guild"), "an unsigned (wrongly signed) list is refused")
send(F.lists.v1, "Alice", F.lists.v1.version + 5)
check(not R.IsMember("Old Guild"), "a real signature on a changed version is refused")
send(F.lists.future, "Mallory")
check(not R.IsMember("Evil Guild"), "a list more than a day in the future is refused")
send(F.lists.unclean, "Mallory")
check(not R.IsMember("Bad|cffGuild"), "a signed list with unclean names is refused")

BT.Config.authority.minVersion = F.lists.v2.version     -- (this release: v2 or newer)
send(F.lists.v1, "Bob")
check(not R.IsMember("Old Guild"), "a list older than the release's minimum is refused (issue #15)")
BT.Config.authority.minVersion = 0

send(F.lists.v2, "Carol")
check(R.IsSigned() and R.IsMember("Sea Wolves") and R.Version() == F.lists.v2.version, "a valid newer list is installed")
send(F.lists.v1, "Dave")
check(R.Version() == F.lists.v2.version and not R.IsMember("Old Guild"), "an older list never replaces a newer one")
check(R.IsMember("Blacktide"), "the authority guild is always a member: " .. members())

BT.Config.authority.minVersion = F.lists.v2.version + 1 -- (a new release raised the minimum)
check(not R.IsMember("Sea Wolves"), "a saved list below the new minimum no longer counts")
BT.Config.authority.minVersion = 0

-- ---------------------------------------------------------------------------
--  The signed company officers list (OD messages, Officers.lua): who may
--  raise an officer banner in the company's other guild
-- ---------------------------------------------------------------------------
local function sendOff(doc, sender, version, text, sig)
  local all = (text or doc.text) .. "|" .. (sig or doc.sig)
  local chunks = {}
  for i = 1, #all, CHUNK do chunks[#chunks + 1] = all:sub(i, i + CHUNK - 1) end
  clock = clock + 100
  for i, c in ipairs(chunks) do handlers.OD(sender, "GUILD", "x", i, #chunks, version or doc.version, c) end
end
local OF = F.officers

check(not O.IsOfficer("The Tide Rises", "Tia"), "no signed officer list: nobody of the other guild is an officer")
sendOff(OF.v2, "Mallory", nil, nil, string.rep("0", #F.n))
check(not O.IsOfficer("The Tide Rises", "Tia"), "a wrongly signed officer list is refused")
sendOff(OF.v2, "Mallory", nil, "The Tide Rises=Mallory-Realm,Tia-Realm")
check(not O.IsOfficer("The Tide Rises", "Mallory"), "a real signature with a name added is refused")
sendOff(OF.future, "Mallory")
check(not O.IsOfficer("The Tide Rises", "Mallory"), "an officer list more than a day in the future is refused")

sendOff(OF.v2, "Carol")
check(O.Version() == OF.v2.version, "a valid officer list is installed")
check(O.IsOfficer("The Tide Rises", "Tia"), "a signed officer (same realm, short name as the channel gives it)")
check(O.IsOfficer("the tide rises", "Tia-Realm"), "guild case and the realm in the name don't matter")
check(not O.IsOfficer("Blacktide", "Tia"), "an officer of one guild is not an officer of the other")
check(not O.IsOfficer("The Tide Rises", "Tia-OtherRealm"), "the same name on another realm is somebody else")
check(not O.IsOfficer("The Tide Rises", "Mallory"), "a name not in the list is no officer")
sendOff(OF.v1, "Dave")
check(O.Version() == OF.v2.version and not O.IsOfficer("The Tide Rises", "Oldie"), "an older officer list never replaces a newer one")
BT.Config.authority.officersMinVersion = OF.v2.version + 1
check(not O.IsOfficer("The Tide Rises", "Tia"), "a saved officer list below the release's minimum no longer counts")
BT.Config.authority.officersMinVersion = nil

-- character names: one way to write them, with or without a realm name from the game
check(O.Full("Lakynn  Timesong ") == "Lakynn Timesong", "a name with a space keeps it (one space)")
check(O.Full("Tia-Realm") == "Tia" and O.Full("Tia") == "Tia", "my realm: the name alone, written either way")
check(O.Full("Tia-Other Realm") == "Tia-OtherRealm", "another realm keeps its realm")
local savedRealm = GetNormalizedRealmName
GetNormalizedRealmName, GetRealmName = function() return nil end, function() return "" end
check(O.Full("Lakynn Timesong") == "Lakynn Timesong", "a server that gives no realm name: names still work")
GetNormalizedRealmName, GetRealmName = savedRealm, nil

-- a signature of one kind of list never counts for the other (each signs its own prefix)
local reg = F.lists.v2
check(not S.VerifyAuthority("BBG-OFFICERS-1|" .. reg.version .. "|" .. table.concat(reg.names, ";"), reg.sig),
  "an Armada list signature is no officer list signature")
check(not S.VerifyAuthority("BBG-REGISTRY-1|" .. OF.v2.version .. "|" .. OF.v2.text, OF.v2.sig),
  "an officer list signature is no Armada list signature")
sendOff(OF.v2, "Erin", OF.v2.version + 1, OF.v2.text, reg.sig)
check(O.Version() == OF.v2.version, "an Armada list signature sent as an officer list is refused")

-- expiry (Config.officersValidDays): the list stops authorizing, stays the newest
BT.Config.officersValidDays = 0.005                       -- (432 s; the list was signed 1000 s ago)
check(O.Expired() and not O.IsOfficer("The Tide Rises", "Tia"), "an expired officer list authorizes nobody")
sendOff(OF.v1, "Frank")
check(O.Version() == OF.v2.version, "an expired list still counts as the newest: an older one never replaces it")
BT.Config.officersValidDays = 0
check(not O.Expired() and O.ExpiresAt() == nil and O.IsOfficer("The Tide Rises", "Tia"), "officersValidDays = 0: never expires")
BT.Config.officersValidDays = nil
check(not O.Expired() and O.ExpiresAt() == OF.v2.version + 60 * 86400, "by default a list authorizes for 60 days")

-- capture: my guild's officers from the game's roster, by the guild's own ranks
BT_GUILD = "The Tide Rises"
BT.roster = {
  Gm = { name = "Gm", full = "Gm-Realm", rankIndex = 0 }, Two = { name = "Two", full = "Two", rankIndex = 2 },
  Three = { name = "Three", full = "Three-Realm", rankIndex = 3 }, Mem = { name = "Mem", full = "Mem-Realm", rankIndex = 7 },
}
O.Capture()
local snap = BT.db.officerSnap and BT.db.officerSnap["the tide rises"]
check(snap and table.concat(snap.names, ",") == "Gm,Two", "The Tide Rises: ranks 0-2 captured, rank 3 is not an officer there")
BT_GUILD = "Blacktide"
BT.roster.Three.rankIndex, BT.roster.Two.rankIndex = 3, 1
O.Capture()
snap = BT.db.officerSnap["blacktide"]
check(snap and table.concat(snap.names, ",") == "Gm,Three,Two", "Blacktide: ranks 0-3 captured")
BT.roster = { Mem = { name = "Mem", full = "Mem-Realm", rankIndex = 7 } }
O.Capture()
check(#BT.db.officerSnap["blacktide"].names == 3, "a roster without its Guild Master (not loaded yet) is never captured")
BT.roster = {}

-- ---------------------------------------------------------------------------
--  The Armada channel: officers' messages, and without an officer online
--  (Network.lua)
-- ---------------------------------------------------------------------------
do
  BT.UI.colors = {}
  BT.Config.community = { lobby = "BBGLobby", legacyChannels = {} }
  local sent, timers, officer, printed = {}, {}, false, {}
  BT.Comms.Broadcast = function(kind, ...) sent[#sent + 1] = { kind, ... } end
  BT.Comms.Whisper = function(to, kind, ...) sent[#sent + 1] = { "W:" .. kind, to, ... } end
  BT.Comms.CommunityId = function() return nil end
  BT.After = function(_, fn) timers[#timers + 1] = fn end
  BT.Print = function(s) printed[#printed + 1] = s end
  BT.RealOfficerSelf = function() return officer end
  BT.IsOfficerSelf = function() return officer end
  BT.DevOfficer = function() return false end
  BT.IsOfficerName = function(n) local r = BT.roster[n]; return r ~= nil and r.rankIndex <= 3 end
  BT.WhisperTarget = function(n) return n end
  BT.CompanyOf = function(g) local c = BT.GuildCfgByName(g); return c and c.company or nil end
  BT.SameGuild = function(a, b) return a ~= nil and b ~= nil and a:lower() == b:lower() end
  BT.IsSisterGuild = function(g) return g ~= BT_GUILD and BT.CompanyOf(g) ~= nil end
  BT.Short = function(n) return n end
  BT.me = "Me"
  load("Network.lua")
  local N = BT.Network
  local function run() local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end end
  local VOTERS = { "A", "B", "C", "D", "E", "F", "G" }
  local function reset(guild)
    BT_GUILD = guild or "Blacktide"
    BT.db.communityByGuild = {}
    BT.Links = nil
    sent, timers, officer, printed = {}, {}, false, {}
    clock = clock + 5000                       -- (new voices, new send allowances)
    BT.roster = { Off = { rankIndex = 1 }, Me = { rankIndex = 8 } }
    for _, v in ipairs(VOTERS) do BT.roster[v] = { rankIndex = 8 } end
  end
  local function chan() return N.Data().chan end
  local now = F.now
  local function voices(n, rev, name, pw, dist)
    for i = 1, n do handlers.CKM(VOTERS[i], dist or "GUILD", "", rev or now, name or "BBGchannel", pw or "password1") end
  end
  local function kinds() local t = {}; for i, m in ipairs(sent) do t[i] = m[1] end; return table.concat(t, ",") end

  -- an officer's message (CK)
  reset()
  handlers.CK("Off", "WHISPER", "", now, "BBGwhisper", "password1")
  check(chan() == nil, "an officer's whisper I did not ask for is ignored")
  N.AskChannel()
  check(kinds() == "KQ" and sent[1][2] == 0, "at login a member with no channel asks the officers")
  handlers.CK("Off", "WHISPER", "", now, "BBGwhisper", "password1")
  check(chan() and chan().name == "BBGwhisper" and not chan().crew, "an officer's whispered answer to my request is taken")
  clock = clock + 61
  handlers.CK("Off", "WHISPER", "", now + 5, "BBGlater", "password1")
  check(chan().name == "BBGwhisper", "a whisper long after my request is ignored")
  handlers.CK("Off", "GUILD", "", now + 5, "BBGguild", "password1")
  check(chan().name == "BBGguild", "an officer's message to the guild is taken at any time")
  handlers.CK("Off", "GUILD", "", now + 5, "BBGagain", "password1")
  check(chan().name == "BBGguild", "an officer's details are not replaced at the same revision")
  handlers.CK("Off", "GUILD", "", now + 301, "BBGfar", "password1")
  check(chan().name == "BBGguild", "a revision far ahead of the clock is refused")
  handlers.CK("Off", "GUILD", "", "nan", "BBGnan", "password1")
  handlers.CK("Off", "GUILD", "", "inf", "BBGinf", "password1")
  handlers.CK("Off", "GUILD", "", now + 6.5, "BBGhalf", "password1")
  handlers.CK("Off", "GUILD", "", -5, "BBGneg", "password1")
  check(chan().name == "BBGguild" and chan().rev == now + 5, "a revision that is not a whole positive number is refused")
  handlers.CK("A", "GUILD", "", now + 20, "BBGmember", "password1")
  handlers.CK("Stranger", "GUILD", "", now + 20, "BBGstranger", "password1")
  check(chan().name == "BBGguild", "a channel message from someone who is not an officer is ignored")
  handlers.CK("Off", "GUILD", "", now + 30, "", "")
  check(chan().name == nil and chan().rev == now + 30, "an officer can clear the channel")

  -- a broken revision in the saved data is mended when asking
  reset()
  N.Data().chan = { name = "BBGstuck", pw = "password1", rev = now + 999999, by = "Off" }
  N.CarryChannel()                             -- (the real order at login: this runs first)
  N.AskChannel()
  check(chan().rev == 0, "a saved revision far ahead of the clock is set to 'not known'")
  check(kinds() == "KQ" and sent[1][2] == 0, "and the officers are asked as if I had no channel")
  handlers.CK("Off", "WHISPER", "", now - 5000, "BBGfixed", "password1")
  check(chan().name == "BBGfixed" and chan().rev == now - 5000, "and an officer's answer replaces it, even with an older revision")
  reset()
  N.Data().chan = { name = 5, pw = "password1", rev = now, by = "Off" }
  N.AskChannel()
  check(chan() == nil, "saved details that are not text are dropped")

  reset()
  N.Data().chan = "broken"
  N.CarryChannel()
  N.AskChannel()
  check(chan() == nil and kinds() == "KQ", "saved data of the wrong shape is dropped, and the channel asked for")
  N.Data().chan = { name = "BBGtext", pw = "password1", rev = "12", by = "Off" }
  handlers.KQ("A", "GUILD", "", 0)
  handlers.CK("Off", "GUILD", "", now, "BBGfixed", "password1")
  check(chan().name == "BBGfixed", "a saved revision that is not a number does not stop an officer's message")

  -- a whisper from a namesake of an officer (another realm)
  reset()
  N.AskChannel()
  BT.Comms.fromExact = false
  handlers.CK("Off", "WHISPER", "", now, "BBGnamesake", "password1")
  check(chan() == nil, "a whisper whose whole sender name is not the officer's is ignored")
  BT.Comms.fromExact = true
  handlers.CK("Off", "WHISPER", "", now, "BBGofficer", "password1")
  check(chan() and chan().name == "BBGofficer", "the officer's own whisper is taken")
  BT.Comms.fromExact = nil

  -- guildmates' voices never set anything unasked
  reset()
  voices(7)
  check(chan() == nil, "voices nobody asked for set nothing")
  reset()
  N.Data().chan = { name = "BBGofficer", pw = "password9", rev = now - 50, by = "Off" }
  N.AskCrew()
  voices(7)
  run()
  check(#sent == 0 and chan().name == "BBGofficer", "a member whose channel an officer set never asks the guildmates, and keeps it")
  reset()
  N.Data().chan = { rev = now - 50, by = "Off" }
  N.AskCrew()
  voices(7)
  run()
  check(#sent == 0 and chan().name == nil, "a channel an officer cleared is not set again by guildmates")
  reset()
  officer = true
  N.AskCrew()
  voices(7)
  run()
  check(#sent == 0 and chan() == nil, "an officer's addon never takes the channel from guildmates")
  reset()
  BT.roster.Me = { rankIndex = 2 }             -- (my own rank says officer, whatever else does)
  N.AskCrew()
  voices(7)
  run()
  check(#sent == 0 and chan() == nil, "an officer by the roster never takes it either")
  reset()
  BT.roster.Me = nil
  N.AskCrew()
  check(#sent == 0, "nothing is asked while my own rank is not known")

  -- a member with no channel asks, and takes what enough players agree on
  reset()
  N.AskCrew()
  check(kinds() == "KQM", "a member with no channel asks the guildmates")
  voices(4)
  run()
  check(chan() == nil, "four voices are not enough")
  reset()
  N.AskCrew()
  voices(5)
  check(chan() == nil, "nothing is taken before the voices have been gathered")
  run()
  check(chan() and chan().name == "BBGchannel" and chan().pw == "password1" and chan().crew == true and not chan().carried,
    "five players who agree set the channel, marked as coming from guildmates")
  reset()
  N.AskCrew()
  voices(4)
  handlers.CKM("A", "GUILD", "", now, "BBGchannel", "password1")
  handlers.CKM("Stranger", "GUILD", "", now, "BBGchannel", "password1")
  handlers.CKM("Me", "GUILD", "", now, "BBGchannel", "password1")
  handlers.CKM("E", "WHISPER", "", now, "BBGchannel", "password1")
  run()
  check(chan() == nil, "the same voice twice, a stranger, myself and a whisper add nothing")
  reset()
  N.AskCrew()
  handlers.CKM("A", "GUILD", "", now, "BBGchannel", "password1")
  handlers.CKM("B", "GUILD", "", now, "BBGchannel", "password2")
  handlers.CKM("C", "GUILD", "", now, "BBGother", "password1")
  handlers.CKM("D", "GUILD", "", now - 1, "BBGchannel", "password1")
  handlers.CKM("E", "GUILD", "", now, "BBGchannel", "password1")
  handlers.CKM("F", "GUILD", "", now, "BBGchannel", "password1")
  run()
  check(chan() == nil, "guildmates who say different things set nothing")
  reset()
  BT.Links = { MainOf = function(n) if n == "A" or n == "B" or n == "C" then return "A", n == "A" and "main" or "confirmed" end end }
  N.AskCrew()
  voices(5)
  run()
  check(chan() == nil, "characters linked to one main count as one player")
  reset()
  voices(5)
  clock = clock + 31
  N.AskCrew()
  run()
  check(chan() == nil, "voices heard long before my request do not count")
  reset()
  N.AskCrew()
  voices(5, now + 301)
  voices(5, "nan")
  voices(5, now, "x")
  voices(5, now, "BBGchannel", "p")
  run()
  check(chan() == nil, "a bad revision, name or password is no voice")

  reset()
  N.AskCrew()
  voices(7, now - 1000, "BBGhonest", "password1")
  for i = 1, 5 do handlers.CKM("V" .. i, "GUILD", "", now + 300, "BBGother", "password1") end
  check(chan() == nil, "(not on the roster: no voice)")
  for i = 1, 5 do BT.roster["V" .. i] = { rankIndex = 8 }; handlers.CKM("V" .. i, "GUILD", "", now + 300, "BBGother", "password1") end
  run()
  check(chan() == nil, "when two different sets of details both have enough voices, nothing is taken")

  reset()
  N.AskCrew()
  voices(7)
  clock = clock + 20
  voices(7, now + 300, "BBGother", "password1")
  run()
  check(chan() == nil, "players who say one thing and then another have no voice")
  clock = clock + 121
  sent = {}
  N.AskCrew()
  voices(5)
  run()
  check(chan() and chan().name == "BBGchannel", "after staying silent long enough their voice counts again")
  reset()
  BT.Links = { MainOf = function(n) if n == "A" or n == "B" then return nil, "nomain" end end,
               Group = function(n) return { "B", "A" } end }
  N.AskCrew()
  voices(5)
  run()
  check(chan() == nil, "linked characters with no main chosen count as one player too")

  -- an officer's word replaces what guildmates gave, whatever the revision
  reset()
  N.AskCrew()
  voices(5, now + 300)
  run()
  check(chan() and chan().crew and chan().rev == now + 300, "(details from guildmates, with the highest revision they can give)")
  handlers.CK("Off", "GUILD", "", now - 5000, "BBGreal", "password7")
  check(chan().name == "BBGreal" and not chan().crew and chan().rev == now - 5000,
    "an officer's message replaces guildmates' details even at a lower revision")
  reset()
  N.Data().chan = { name = "BBGcrew", pw = "password9", rev = now, by = "crew", crew = true }
  N.AskChannel()
  check(kinds() == "KQ" and sent[1][2] == 0, "holding only guildmates' details, a member asks the officers as if it had none")

  -- details from guildmates are never passed on
  reset()
  N.Data().chan = { name = "BBGcrew", pw = "password9", rev = now, by = "crew", crew = true }
  handlers.KQM("A", "GUILD")
  handlers.KQ("A", "GUILD", "", 0)
  run()
  check(#sent == 0, "a member does not pass on details that came from guildmates")
  officer = true
  handlers.KQ("B", "GUILD", "", 0)
  handlers.KQM("B", "GUILD")
  run()
  check(#sent == 0, "an officer's addon does not either, to anyone")

  -- answering
  reset()
  N.Data().chan = { name = "BBGofficer", pw = "password9", rev = now, by = "Off" }
  handlers.KQ("A", "GUILD", "", 0)
  run()
  check(#sent == 0, "a member does not answer a request made to the officers")
  handlers.KQM("A", "GUILD")
  run()
  check(#sent == 1 and sent[1][1] == "CKM" and sent[1][2] == now and sent[1][3] == "BBGofficer" and sent[1][4] == "password9",
    "a member an officer gave the channel to answers a guildmate who got no answer")
  sent = {}
  handlers.KQM("A", "GUILD")
  run()
  check(#sent == 0, "the same asker is not answered again for a while")
  reset()
  N.Data().chan = { name = "BBGofficer", pw = "password9", rev = now, by = "Off" }
  handlers.KQM("Stranger", "GUILD")
  handlers.KQM("A", "WHISPER")
  run()
  check(#sent == 0, "a request from a stranger, or by whisper, is not answered")
  reset()
  N.Data().chan = { name = "BBGofficer", pw = "password9", rev = now, by = "Off" }
  handlers.KQM("A", "GUILD")
  voices(7, now, "BBGofficer", "password9")
  run()
  check(#sent == 0, "no answer when enough guildmates already answered")
  reset()
  N.Data().chan = { name = "BBGofficer", pw = "password9", rev = now, by = "Off" }
  handlers.KQM("A", "GUILD")
  handlers.CK("Off", "GUILD", "", now, "BBGofficer", "password9")
  run()
  check(#sent == 0, "no answer when an officer told the guild meanwhile")
  reset()
  N.Data().chan = { name = "BBGofficer", pw = "password9", rev = now, by = "Off" }
  handlers.KQM("A", "GUILD")
  handlers.CK("A", "GUILD", "", now, "BBGofficer", "password9")
  handlers.CK("Off", "GUILD", "", "nan", "BBGofficer", "password9")
  run()
  check(#sent == 1, "a message that is not a valid officer's message does not silence the guildmates")
  reset()
  officer = true
  N.Data().chan = { name = "BBGofficer", pw = "password9", rev = now, by = "Off" }
  handlers.KQ("A", "GUILD", "", 0)
  handlers.KQM("A", "GUILD")
  run()
  check(#sent == 1 and sent[1][1] == "W:CK" and sent[1][2] == "A", "an officer answers the asker alone, by whisper, once")

  -- between the guilds of the Fleet (the account's saved data)
  local function other(c) BT.db.communityByGuild["Blacktide"] = { allies = {}, chan = c } end
  reset("The Tide Rises")
  other({ name = "BBGfleet", pw = "password5", rev = now, by = "Off" })
  N.CarryChannel()
  check(chan() and chan().name == "BBGfleet" and chan().crew == true and chan().carried == true and #sent == 0,
    "a member uses the channel their account heard in the other guild, and sends nothing")
  handlers.KQM("A", "GUILD")
  run()
  check(#sent == 0, "a member does not vouch to guildmates for a channel brought from the other guild")
  N.AskCrew()
  check(#sent == 0, "and does not ask the guildmates for another")
  sent = {}
  N.AskChannel()
  check(kinds() == "KQ" and sent[1][2] == 0, "holding only the other guild's channel, a member asks its own officers as if it had none")
  handlers.CK("Off", "GUILD", "", now - 10, "BBGolder", "password5")
  check(chan().name == "BBGolder" and not chan().crew, "an officer of this guild replaces the channel brought over, whatever the revision")

  reset("The Tide Rises")
  N.Data().chan = { name = "BBGmine", pw = "password5", rev = now - 100, by = "Off" }
  other({ name = "BBGfleet", pw = "password5", rev = now, by = "Off" })
  N.CarryChannel()
  check(chan().name == "BBGmine" and #sent == 0, "a member's channel set by an officer of this guild is not replaced by the other guild's")
  N.Data().chan = { rev = now - 100, by = "Off" }
  N.CarryChannel()
  check(chan().name == nil, "nor is a channel an officer of this guild cleared")

  reset("The Tide Rises")
  officer = true
  N.Data().chan = { name = "BBGfleet", pw = "password5", rev = now - 100, by = "Off" }
  other({ name = "BBGfleet", pw = "password5", rev = now, by = "Off" })
  N.CarryChannel()
  check(#printed == 0 and N.CarryConfirm() == false and #sent == 0, "an officer is not offered a channel this guild already has")

  reset("The Tide Rises")
  officer = true
  other({ name = "BBGfleet", pw = "password5", rev = now, by = "Off" })
  N.CarryChannel()
  check(chan() == nil and #sent == 0 and #printed == 1, "an officer is only told about the other guild's newer channel")
  check(N.CarryConfirm() == true and chan().name == "BBGfleet" and not chan().crew and kinds() == "CK",
    "and publishes it to this guild on request")
  sent = {}
  check(N.CarryConfirm() == false and #sent == 0, "with nothing newer there is nothing to bring over")
  reset("The Tide Rises")
  other({ name = "BBGfleet", pw = "password5", rev = now, by = "Off" })
  check(N.CarryConfirm() == false and chan() == nil and #sent == 0, "a member cannot publish the other guild's channel")

  reset("The Tide Rises")
  BT.roster.Me = nil
  other({ name = "BBGfleet", pw = "password5", rev = now, by = "Off" })
  N.CarryChannel()
  check(chan() == nil and #sent == 0, "nothing is brought over while my own rank is not known")

  reset("The Tide Rises")
  N.Data().chan = { name = "BBGnewer", pw = "password5", rev = now + 5, by = "Off" }
  other({ name = "BBGfleet", pw = "password5", rev = now, by = "Off" })
  N.CarryChannel()
  check(chan().name == "BBGnewer" and #sent == 0, "an older channel from the other guild is never brought over")

  reset("The Tide Rises")
  other({ name = "BBGfleet", pw = "password5", rev = now, by = "crew", crew = true })
  N.CarryChannel()
  check(chan() == nil, "what the other guild only has from guildmates is not brought over")
  other({ name = "BBGfleet", pw = "password5", rev = now, by = "X", crew = true, carried = true })
  N.CarryChannel()
  check(chan() == nil, "nor what it brought over itself")
  other({ name = "BBGfleet", pw = "password5", rev = now + 999999, by = "Off" })
  N.CarryChannel()
  check(chan() == nil, "nor a channel with a revision far ahead of the clock")
  other({ name = 5, pw = {}, rev = "x" })
  N.CarryChannel()
  check(chan() == nil, "nor saved data of the wrong shape")

  reset("The Tide Rises")
  BT.db.communityByGuild["Some Other Guild"] = { allies = {}, chan = { name = "BBGfleet", pw = "password5", rev = now, by = "Off" } }
  N.CarryChannel()
  check(chan() == nil and #sent == 0, "a guild outside the Fleet is never a source")

  -- the shared guild chat: who really wrote a line
  reset()
  BT.db.senderGuild = {}
  local shown
  N.ShowChat = function(g, author, class, full, text, via, unverified) shown = { author = author, via = via, unverified = unverified, full = full } end
  local onRoster = { Sis = true, Quiet = true }
  BT.Crew = { Knows = function(g, n) return g == "The Tide Rises" and onRoster[n] == true end }
  BT.Comms.fromGuild, BT.Comms.fromOwn = "The Tide Rises", false
  local n = 0
  local function gp(sender, author, relayed)
    n = n + 1; shown = nil
    handlers.GP(sender, "CHANNEL", "", 1, 1, "MAGE", "Full Name", "line " .. n, author or "", relayed and "1" or "0")
    return shown
  end
  local s = gp("Sis")
  check(s and not s.unverified and s.author == "Sis", "a line from a member on the other guild's roster is shown as theirs")
  s = gp("Stranger")
  check(s and s.unverified == true and s.full == "", "a line from someone not on that roster is marked unverified")
  BT.db.senderGuild.Stranger = { g = "The Tide Rises", t = now }
  s = gp("Stranger")
  check(s and s.unverified == true, "a guild the sender only claimed does not lift the mark")
  BT.db.senderGuild.Stranger = { g = "The Tide Rises", v = true, t = now }
  s = gp("Stranger")
  check(s and not s.unverified, "a sender the game showed as a member of that guild is not marked")
  BT.db.senderGuild.Stranger = { g = "Blacktide", v = true, t = now }
  s = gp("Stranger")
  check(s and s.unverified == true, "a sender the game showed in another guild is marked")
  BT.db.senderGuild.Stranger = nil
  s = gp("Sis", "Quiet", true)
  check(s and not s.unverified and s.author == "Quiet", "a line passed on for a roster member by a roster member is shown as theirs")
  s = gp("Sis", "Warchief", true)
  check(s and s.unverified == true and s.via == "Sis", "a passed-on line naming someone not on the roster is marked, with who passed it on")
  s = gp("Stranger", "Quiet", true)
  check(s and s.unverified == true and s.via == "Stranger", "a line passed on by someone not on the roster is marked, with who passed it on")
  -- the older chat message (GC) gets the same check
  BT.db.communitySeen = {}
  local function gc(sender)
    n = n + 1; shown = nil
    handlers.GC(sender, "CHANNEL", "", 1, 1, "MAGE", "Full Name", "line " .. n)
    return shown
  end
  s = gc("Stranger")
  check(s and s.unverified == true and s.full == "", "an older-style line from someone not on the roster is marked too")
  s = gc("Sis")
  check(s and not s.unverified and s.full == "Full Name", "and one from a roster member is not")
  BT.Crew = nil
  BT.Comms.fromGuild = nil

  BT_GUILD = "Blacktide"
  BT.roster = {}
  BT.Print = function() end
end

-- ---------------------------------------------------------------------------
print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end

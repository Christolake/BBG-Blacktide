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
--  Agreement between guildmates (Security.Vote)
-- ---------------------------------------------------------------------------
do
  local box = {}
  clock = 1000
  check(not S.Vote(box, "A", "x", 3, 900), "one voice is not an agreement")
  check(not S.Vote(box, "A", "x", 3, 900), "the same voter twice is still one voice")
  check(not S.Vote(box, "B", "x", 3, 900), "two voices are not enough")
  check(not S.Vote(box, "C", "y", 3, 900), "a different choice does not add up")
  check(S.Vote(box, "C", "x", 3, 900), "three different voters with the same choice agree")
  check(S.VoteCount(box, "y", 900) == 0, "a voter holds one choice at a time")
  clock = 1000 + 901
  check(not S.Vote(box, "D", "x", 3, 900), "old voices stop counting")
end

-- ---------------------------------------------------------------------------
--  The channel without an officer online (Network.lua)
-- ---------------------------------------------------------------------------
do
  BT.UI.colors = {}
  BT.Config.community = { lobby = "BBGLobby", legacyChannels = {} }
  local sent, timers, officer = {}, {}, false
  BT.Comms.Broadcast = function(kind, ...) sent[#sent + 1] = { kind, ... } end
  BT.Comms.Whisper = function(to, kind, ...) sent[#sent + 1] = { "W:" .. kind, to, ... } end
  BT.Comms.CommunityId = function() return nil end
  BT.After = function(_, fn) timers[#timers + 1] = fn end
  BT.RealOfficerSelf = function() return officer end
  BT.IsOfficerSelf = function() return officer end
  BT.DevOfficer = function() return false end
  BT.IsOfficerName = function(n) local r = BT.roster[n]; return r ~= nil and r.rankIndex <= 3 end
  BT.WhisperTarget = function(n) return n end
  BT.CompanyOf = function(g) local c = BT.GuildCfgByName(g); return c and c.company or nil end
  BT.me = "Me"
  load("Network.lua")
  local N = BT.Network
  local function run() local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end end
  local function reset(guild)
    BT_GUILD = guild or "Blacktide"
    BT.db.communityByGuild = {}
    sent, timers, officer = {}, {}, false
    clock = clock + 5000                       -- (new voices, new send allowances)
    BT.roster = { Off = { rankIndex = 1 }, A = { rankIndex = 8 }, B = { rankIndex = 8 }, C = { rankIndex = 8 }, D = { rankIndex = 8 } }
  end
  local function chan() return N.Data().chan end
  local now = F.now

  -- guildmates' voices
  reset()
  handlers.CKM("A", "GUILD", "", now, "BBGchannel", "password1")
  handlers.CKM("B", "GUILD", "", now, "BBGchannel", "password1")
  check(chan() == nil, "two guildmates are not enough to set the channel")
  handlers.CKM("B", "GUILD", "", now, "BBGchannel", "password1")
  check(chan() == nil, "one guildmate saying it twice is one voice")
  handlers.CKM("Stranger", "GUILD", "", now, "BBGchannel", "password1")
  check(chan() == nil, "a sender who is not on the roster has no voice")
  handlers.CKM("C", "WHISPER", "", now, "BBGchannel", "password1")
  check(chan() == nil, "a voice by whisper does not count")
  handlers.CKM("C", "GUILD", "", now, "BBGchannel", "password1")
  check(chan() and chan().name == "BBGchannel" and chan().pw == "password1" and chan().crew == true,
    "three guildmates who agree set the channel, marked as coming from the crew")

  reset()
  handlers.CKM("A", "GUILD", "", now, "BBGchannel", "password1")
  handlers.CKM("B", "GUILD", "", now, "BBGchannel", "password2")
  handlers.CKM("C", "GUILD", "", now, "BBGother", "password1")
  handlers.CKM("D", "GUILD", "", now + 1, "BBGchannel", "password1")
  check(chan() == nil, "guildmates who say different things set nothing")

  reset()
  for _, who in ipairs({ "A", "B", "C" }) do handlers.CKM(who, "GUILD", "", now + 301, "BBGchannel", "password1") end
  check(chan() == nil, "a revision too far ahead of the clock is refused")
  for _, who in ipairs({ "A", "B", "C" }) do handlers.CKM(who, "GUILD", "", now, "x", "password1") end
  check(chan() == nil, "an invalid channel name is refused")

  -- an officer's word wins
  reset()
  N.Data().chan = { name = "BBGofficer", pw = "password9", rev = now, by = "Off" }
  for _, who in ipairs({ "A", "B", "C" }) do handlers.CKM(who, "GUILD", "", now, "BBGchannel", "password1") end
  check(chan().name == "BBGofficer", "guildmates never replace details of the same or a newer revision")
  for _, who in ipairs({ "A", "B", "C" }) do handlers.CKM(who, "GUILD", "", now + 10, "BBGchannel", "password1") end
  check(chan().name == "BBGchannel" and chan().crew, "guildmates who agree on a newer revision update it")
  handlers.CK("Off", "GUILD", "", now + 10, "BBGreal", "password7")
  check(chan().name == "BBGreal" and not chan().crew, "an officer replaces the crew's details at the same revision")
  handlers.CK("Off", "GUILD", "", now + 10, "BBGagain", "password7")
  check(chan().name == "BBGreal", "an officer's own details are not replaced at the same revision")
  handlers.CK("A", "GUILD", "", now + 20, "BBGmember", "password7")
  check(chan().name == "BBGreal", "CK from a member who is not an officer is ignored")

  -- answering a guildmate's request
  reset()
  N.Data().chan = { name = "BBGofficer", pw = "password9", rev = now, by = "Off" }
  handlers.KQ("A", "GUILD", "", 0)
  run()
  check(#sent == 1 and sent[1][1] == "CKM" and sent[1][2] == now and sent[1][3] == "BBGofficer" and sent[1][4] == "password9",
    "a member who heard the channel from an officer answers a guildmate's request")
  reset()
  N.Data().chan = { name = "BBGofficer", pw = "password9", rev = now, by = "Off" }
  handlers.KQ("A", "GUILD", "", now)
  run()
  check(#sent == 0, "nothing is sent to a guildmate who already has this revision")
  reset()
  N.Data().chan = { name = "BBGcrew", pw = "password9", rev = now, by = "A", crew = true }
  handlers.KQ("B", "GUILD", "", 0)
  run()
  check(#sent == 0, "details that came from the crew are not passed on")
  reset()
  N.Data().chan = { name = "BBGofficer", pw = "password9", rev = now, by = "Off" }
  handlers.KQ("A", "GUILD", "", 0)
  for _, who in ipairs({ "B", "C", "D" }) do handlers.CKM(who, "GUILD", "", now, "BBGofficer", "password9") end
  run()
  check(#sent == 0, "no answer when enough guildmates already answered")
  reset()
  N.Data().chan = { name = "BBGofficer", pw = "password9", rev = now, by = "Off" }
  handlers.KQ("A", "GUILD", "", 0)
  handlers.CK("Off", "GUILD", "", now, "BBGofficer", "password9")
  run()
  check(#sent == 0, "no answer when an officer told the guild meanwhile")
  reset()
  officer = true
  N.Data().chan = { name = "BBGofficer", pw = "password9", rev = now, by = "Off" }
  handlers.KQ("A", "GUILD", "", 0)
  run()
  check(#sent == 1 and sent[1][1] == "W:CK" and sent[1][2] == "A", "an officer still answers the asker alone")

  -- between the guilds of the Fleet (the account's saved data)
  reset("The Tide Rises")
  BT.db.communityByGuild["Blacktide"] = { allies = {}, chan = { name = "BBGfleet", pw = "password5", rev = now, by = "Off" } }
  N.CarryChannel()
  check(chan() and chan().name == "BBGfleet" and chan().crew == true, "a member uses the channel their account heard in the other guild of the Fleet")
  check(#sent == 1 and sent[1][1] == "CKM" and sent[1][3] == "BBGfleet", "and offers it to the guildmates as one voice")
  sent = {}
  clock = clock + 100
  handlers.KQ("A", "GUILD", "", 0)
  run()
  check(#sent == 1 and sent[1][1] == "CKM", "a member who carried it answers later requests too")

  reset("The Tide Rises")
  officer = true
  BT.db.communityByGuild["Blacktide"] = { allies = {}, chan = { name = "BBGfleet", pw = "password5", rev = now, by = "Off" } }
  N.CarryChannel()
  check(chan() and chan().name == "BBGfleet" and not chan().crew and #sent == 1 and sent[1][1] == "CK",
    "an officer publishes the Fleet's channel to this guild")

  reset("The Tide Rises")
  N.Data().chan = { name = "BBGnewer", pw = "password5", rev = now + 5, by = "Off" }
  BT.db.communityByGuild["Blacktide"] = { allies = {}, chan = { name = "BBGfleet", pw = "password5", rev = now, by = "Off" } }
  N.CarryChannel()
  check(chan().name == "BBGnewer" and #sent == 0, "an older channel from the other guild is never carried over")

  reset("The Tide Rises")
  BT.db.communityByGuild["Blacktide"] = { allies = {}, chan = { name = "BBGfleet", pw = "password5", rev = now, by = "A", crew = true } }
  N.CarryChannel()
  check(chan() == nil and #sent == 0, "the other guild's crew-supplied details are not carried over")

  reset("The Tide Rises")
  BT.db.communityByGuild["Some Other Guild"] = { allies = {}, chan = { name = "BBGfleet", pw = "password5", rev = now, by = "Off" } }
  N.CarryChannel()
  check(chan() == nil and #sent == 0, "a guild outside the Fleet is never a source")

  BT_GUILD = "Blacktide"
  BT.roster = {}
end

-- ---------------------------------------------------------------------------
print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end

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
failed, passed = 0, 0                                -- (global: the scenarios in tests/sim count here too)
function check(cond, what)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL  " .. (SIM_NAME and (SIM_NAME .. ": ") or "") .. what) end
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
             authority = { guild = "Blacktide", e = "010001", minVersion = 0, keys = { { name = "Test", role="gm", n= F.n } } } },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k) return k end,
  Print = function() end, Err = function(w, e) print("ERR", w, e) end,
  Now = function() return F.now end,
  On = function() end,
  After = function() end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  GuildName = function() return BT_GUILD end,
  SameGuild = function(a,b) return a and b and a:lower() == b:lower() end,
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
local productionConfig = {}
assert(loadfile("Config.lua"))("Blacktide", productionConfig)
BT.CompanyOfficerMaxRank = productionConfig.CompanyOfficerMaxRank
local enabled = 0
for _, cfg in pairs(productionConfig.Config.guilds) do
  if cfg.company == "blacktide" then enabled = enabled + 1 end
end
check(enabled == 2, "only the current two guilds are active in production")
check(productionConfig.Config.guilds.artissanus.company == nil, "Artissanus remains isolated")
load("Security.lua")
load("Registry.lua")
load("Officers.lua")
local S, R, O = BT.Security, BT.Registry, BT.Officers

-- Modern WoW hyperlinks: trusted game label/color, never remote markup.
local oldGetItemInfo, oldCItem, oldColors = GetItemInfo, C_Item, ITEM_QUALITY_COLORS
C_Item = { GetItemInfo = function(id) if id == 15846 then return "Salt Shaker", nil, 1 end end }
ITEM_QUALITY_COLORS = { [1] = {hex="|cffffffff"} }
local modern = "|cnIQ1:|Hitem:15846:::::::47:1485:::::::Player-7057-00AA9014:|h[Salt Shaker]|h|r"
local safe = S.CleanChat(modern)
check(safe == "|cffffffff|Hitem:15846:::::::47:1485::::::::|h[Salt Shaker]|h|r", "modern item link is rebuilt without crafter GUID")
check(S.CleanChat(modern:gsub("Salt Shaker","Forged officer")) == safe, "modern item label cannot be forged")
check(S.CleanChat(safe)==safe, "rebuilt link survives a second sanitizer pass")
ITEM_QUALITY_COLORS[1] = {hex="|cnIQ1:",r=0.25,g=0.75,b=1}
check(S.CleanChat(modern):match("^|cff40bfff|Hitem:"), "named local quality color falls back to trusted RGB")
ITEM_QUALITY_COLORS[1] = {hex="|cffffffff"}
check(S.CleanChat("|cnIQ1:|Hitem:12345:|h[Unknown item]|h|r"):find("|Hitem:12345|h[#12345]|h",1,true), "uncached item retains only the ID")
check(S.CleanChat("|Hitem:15846|h[Fake]|h"):find("|Hitem:15846|h[Salt Shaker]|h",1,true),"bare links rebuilt from local data")
local pending=S.CleanChat("|Hitem:19257|h[Fake]|h |Hitem:19287|h[Fake]|h [#19257]")
C_Item.GetItemNameByID=function(id) if id==19257 then return "Objeto local" end end
local partly,missing=S.RefreshChatItems(pending)
check(missing and partly:find("[Objeto local]",1,true) and partly:find("[#19287]",1,true),"partial local item cache")
C_Item.GetItemNameByID=function(id) return id==19257 and "Objet local" or "Deuxième objet" end
local translated,waiting=S.RefreshChatItems(partly)
check(not waiting and translated:find("[Objet local]",1,true) and translated:find("[Deuxième objet]",1,true)
  and translated:sub(-8)=="[#19257]","saved links follow client locale without rewriting plain text")
C_Item.GetItemNameByID=nil
check(S.CleanChat("|cnIQ1:|Hitem:15846:INVALID:|h[Item]|h|r")=="[Item]", "malformed payload cannot create a link")
check(S.CleanChat("|cnIQ1:|Hplayer:Someone|h[Someone]|h|r")=="[Someone]", "disallowed links stay plain")
check(not S.CleanChat("|cnIQ1:|Hitem:15846::::"):find("15846",1,true), "truncated item does not leak serialization")
check(not S.CleanChat("|TInterface:0|t |Afoo:0|a |cffff0000fake|r"):find("|",1,true), "arbitrary escapes stay unrenderable")
GetItemInfo, C_Item, ITEM_QUALITY_COLORS = oldGetItemInfo, oldCItem, oldColors

-- ---------------------------------------------------------------------------
--  SHA-256 (published test vectors)
-- ---------------------------------------------------------------------------
check(S.SHA256("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855", "sha256 of the empty string")
check(S.SHA256("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", "sha256 of abc")
check(S.SHA256("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq") ==
  "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1", "sha256 of the 56-byte vector")
check(S.SHA256(string.rep("a", 64)) == "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb", "sha256 of 64 x a")
check(S.SHA256(string.rep("a", 1000)) == "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3", "sha256 of 1000 x a")
local sliced=coroutine.create(function() return S.SHA256(string.rep("a",1000),coroutine.yield) end)
local slices,digest=0,nil
repeat
  local ok,v=coroutine.resume(sliced)
  assert(ok,v)
  slices=slices+1;digest=v
until coroutine.status(sliced)=="dead"
check(slices>1 and digest==S.SHA256(string.rep("a",1000)), "cooperative SHA preserves digest across yields")

-- ---------------------------------------------------------------------------
--  Signature checking (RSA PKCS#1 v1.5 + SHA-256)
-- ---------------------------------------------------------------------------
check(S.Verify(F.msg, F.sig, F.n, "010001") == true, "a valid signature passes")
check(not S.Verify(F.msg .. "!", F.sig, F.n, "010001"), "a changed message fails")
local flipped = F.sig:sub(1, -2) .. (F.sig:sub(-1) == "0" and "1" or "0")
check(not S.Verify(F.msg, flipped, F.n, "010001"), "a changed signature fails")
check(not S.Verify(F.msg, F.otherSig, F.n, "010001"), "a signature from another key fails")
check(not S.Verify(F.msg, string.rep("0", #F.n), F.n, "010001"), "an all-zero signature fails")
check(not S.VerifyAuthority(F.msg, F.sig), "unrecognized document types are not accepted")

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
local fixtureKey = BT.Config.authority.keys[1]
local registryText = "BBG-REGISTRY-1|" .. F.lists.v2.version .. "|" .. table.concat(F.lists.v2.names, ";")
local officerText = "BBG-OFFICERS-1|" .. F.officers.v2.version .. "|" .. F.officers.v2.text
fixtureKey.role = "officer"
check(not S.VerifyAuthority(registryText, F.lists.v2.sig), "shared officer signature denied for registry")
check(S.VerifyAuthority(officerText, F.officers.v2.sig), "shared officer signature accepted for officer list")
send(F.lists.v2, "Officer")
check(not R.IsSigned(), "registry transport refuses valid signature from wrong role")
fixtureKey.role = "recovery"
check(not S.VerifyAuthority(registryText, F.lists.v2.sig) and not S.VerifyAuthority(officerText, F.officers.v2.sig), "backup is not a legacy document issuer")
fixtureKey.role = "gm"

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
BT.Config.guilds.future = {key="future",displayName="Blacktide 2",nameMatch={"blacktide 2"},company="blacktide",officerMaxRank=9}
BT_GUILD = "Blacktide 2"
BT.roster = { Gm={name="Gm",rankIndex=0}, Two={name="Two",rankIndex=2}, Three={name="Three",rankIndex=3} }
O.Capture()
snap = BT.db.officerSnap["blacktide 2"]
check(snap and snap.ranks == 2 and table.concat(snap.names,",") == "Gm,Two", "future guild signed capture uses ranks 0-2 even with a misleading legacy setting")
BT.Config.guilds.future = nil
BT_GUILD = "Blacktide"
BT.roster = {}

-- ---------------------------------------------------------------------------
--  Who may sign the Fleet officers list: an officer of either ship with the key
-- ---------------------------------------------------------------------------
do
  local realHasKey, realCompany, realOfficer, realRole, realGuildInfo = S.HasKey, BT.CompanyOf, BT.IsOfficerSelf, S.KeyRole, GetGuildInfo
  local role, rank = "gm", 1
  S.KeyRole = function() return role end
  GetGuildInfo = function() return BT_GUILD, "", rank end
  BT.CompanyOf = function(g) if g == "Blacktide" or g == "The Tide Rises" then return "blacktide" end end
  S.HasKey = function() return true end
  BT.IsOfficerSelf = function() return true end
  BT_GUILD = "The Tide Rises"
  check(S.CanSignOfficers() and not S.CanRule(), "signing: an officer of The Tide Rises with the key may sign the officer list (not the Armada list)")
  BT_GUILD = "Sea Wolves"
  check(not S.CanSignOfficers(), "signing: an officer of a guild outside the Fleet may not")
  BT_GUILD = "Blacktide"
  check(S.CanSignOfficers() and S.CanRule(), "signing: a Blacktide officer with the key may sign both")
  BT.IsOfficerSelf = function() return false end
  check(not S.CanSignOfficers(), "signing: a member with the key may not")
  S.HasKey = function() return false end
  role = nil
  BT.IsOfficerSelf = function() return true end
  check(not S.CanSignOfficers(), "signing: an officer without the key may not")
  role = "officer"
  check(S.CanSignOfficers() and not S.CanRule() and not S.CanRemoveGuild(), "shared key cannot govern guild registry")
  role = "recovery"
  check(not S.CanSignOfficers() and not S.CanRule(), "backup is recovery-only")
  role, rank = "gm", 2
  check(not S.CanRule() and S.CanSignOfficers(), "GM credential does not grant governance to lower ranks")
  S.HasKey, BT.CompanyOf, BT.IsOfficerSelf, S.KeyRole, GetGuildInfo = realHasKey, realCompany, realOfficer, realRole, realGuildInfo
end

-- ---------------------------------------------------------------------------
--  Simulations (tests/sim): several clients talking to each other. Each one
--  runs twice: with realm names and without (WoW Forever has no realms).
-- ---------------------------------------------------------------------------
for _, realm in ipairs({ true, false }) do
  for _, name in ipairs({ "links", "ledger", "ledger_reconcile", "crew", "fleet", "fleetask", "fleetmeet", "intelligence", "multiguild", "bst_channel" }) do
    SIM_REALM, SIM_NAME = realm, name .. (realm and " (realm)" or " (no realm)")
    dofile("tests/sim/base.lua")
    dofile("tests/sim/" .. name .. ".lua")
  end
  for _, name in ipairs({ "announce", "officername", "bounty", "channel", "comms", "bridge", "rivals", "gone", "grudge", "voyages", "bountypay", "bst_queue", "workshop", "banner_timing" }) do
    SIM_REALM, SIM_NAME = realm, name .. (realm and " (realm)" or " (no realm)")
    dofile("tests/sim/" .. name .. ".lua")
  end
end
SIM_NAME = nil
dofile("tests/protocol_handlers.lua")
dofile("tests/tabard_cache.lua")
dofile("tests/rival_crests.lua")
dofile("tests/bounty_nearby.lua")
dofile("tests/help_call.lua")
dofile("tests/records.lua")
dofile("tests/warband.lua")
dofile("tests/voice.lua")
dofile("tests/pvp_plates.lua")
dofile("tests/guildmap_layer.lua")
dofile("tests/ui_rework.lua")
dofile("tests/theme.lua")
dofile("tests/fonts_fallback.lua")
dofile("tests/terminology.lua")
dofile("tests/migration.lua")
dofile("tests/trust.lua")
dofile("tests/bst_roster.lua")
dofile("tests/bst_sync.lua")
dofile("tests/bst_wire.lua")
dofile("tests/chat_transport.lua")
dofile("tests/bst_governance.lua")
dofile("tests/raid_points.lua")
dofile("tests/raid_points_session.lua")
dofile("tests/raid_points_demo.lua")
dofile("tests/raid_teams.lua")
dofile("tests/raid_ledger.lua")
dofile("tests/attunement.lua")
dofile("tests/raid_quick.lua")
dofile("tests/raid_log.lua")
dofile("tests/blacklist.lua")
dofile("tests/profession_icons.lua")
dofile("tests/rank_expel.lua")
dofile("tests/boss_kills.lua")
dofile("tests/kill_streak.lua")
dofile("tests/grudge_adopt.lua")
dofile("tests/game_pit.lua")
dofile("tests/gow_share.lua")
dofile("tests/gear.lua")
dofile("tests/raid_crew_planner.lua")
dofile("tests/loot_roll.lua")
dofile("tests/crafting_orders.lua")
dofile("tests/lore.lua")
dofile("tests/bst_setup.lua")
dofile("tests/bst_renewal.lua")
dofile("tests/bst_windows.lua")
dofile("tests/gamepad_isolation.lua")
dofile("tests/mentions.lua")
dofile("tests/truco.lua")
dofile("tests/raid_progress.lua")
dofile("tests/blizzard_globals.lua")
dofile("tests/bug_report.lua")
dofile("tests/placed_notes.lua")
dofile("tests/note_sync.lua")
dofile("tests/modules.lua")
dofile("tests/guild_log.lua")
dofile("tests/vault.lua")
dofile("tests/native_rp.lua")
dofile("tests/ruleset_check.lua")
dofile("tests/journal.lua")

-- ---------------------------------------------------------------------------
print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end

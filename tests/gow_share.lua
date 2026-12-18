-- Guilds of WoW shared with the Company (the real GoWShare.lua and
-- GoWBridge.lua): my own wishlist read and sent by itself, wishlists of
-- others taken in parts, teams only from an officer, the bridge falling back
-- on what was shared, and Musters fed by itself.
local handlers, sent, fleet, events, prints = {}, {}, {}, {}, {}
local clock = 1800000000
local B = {
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, ...) local t = { k }; for _, v in ipairs({ ... }) do t[#t + 1] = tostring(v) end; return table.concat(t, ":") end,
  Now = function() return clock end,
  Short = function(n) return (n:gsub("%-.*$", "")) end,
  IsMe = function(n) return n == "Lakhae Sunblight" end,
  InGuild = function() return true end,
  GuildName = function() return "Blacktide" end,
  HasSisterGuild = function() return true end,
  IsSisterGuild = function(g) return g == "The Tide Rises" end,
  After = function(_, f) f() end,
  Print = function(s) prints[#prints + 1] = s end,
  me = "Lakhae Sunblight",
  roster = { ["Lakhae Sunblight"] = {}, Officer = {}, Member = {}, Quitter = {} },
  db = {},
  Security = { Budget = function() return true end },
  On = function(e, f) events[e] = f end,
}
B.RealOfficerSelf = function() return B.officer == true end
B.IsOfficerName = function(n) return n == "Officer" end
B.Officers = { CompanyOfficerGuild = function(n) return n == "TideOfficer" and "The Tide Rises" or nil end }
B.Comms = {
  On = function(k, f) handlers[k] = f end,
  Broadcast = function(k, ...) sent[#sent + 1] = { k, ... } end,
  Fleet = function(k, ...) fleet[#fleet + 1] = { k, ... } end,
}
local oldTimer, oldGow, oldRealm = C_Timer, GuildsOfWow, GetNormalizedRealmName
C_Timer = nil
GetNormalizedRealmName = function() return "Forever" end
assert(loadfile("GoWBridge.lua"))("Blacktide", B)
assert(loadfile("GoWShare.lua"))("Blacktide", B)
local S, G = B.GoWShare, B.GoWBridge
local function test(ok, label) check(ok, "gow share: " .. label) end

-- names: with or without Forever's surname
test(S.SameCharacter("Lakhae", "Lakhae Sunblight") and S.SameCharacter("lakhae sunblight", "Lakhae Sunblight"), "the same character with or without the surname")
test(not S.SameCharacter("Lakhae Moonfall", "Lakhae Sunblight") and not S.SameCharacter("Laka", "Lakhae"), "two surnames, or another name: someone else")

-- my own wishlist, read from my GoW and sent by itself
GuildsOfWow = { Wishlists = { state = {
  allItems = { { characterName = "Lakhae", itemId = 101 }, { characterName = "Lakhae", itemId = 102, isObtained = true },
    { characterName = "Someone", itemId = 999 } },
  guildWishlistData = { guild = "Blacktide", wishlists = { { name = "Lakhae", wishlist = { { itemId = 103 }, { itemId = 101 } } } } },
} } }
local mine = S.MyItems()
test(#mine == 2 and mine[1] == 101 and mine[2] == 103, "my items only: not obtained, not twice, not someone else's")
test(S.ShareMine() and sent[1][1] == "GWS" and sent[1][5] == "101.103" and fleet[1][1] == "GWS", "sent to my guild and to the Company")
test(not S.ShareMine(), "not again while it is the same")
-- an item removed in GoW, then the whole list emptied: each change goes out
local state = GuildsOfWow.Wishlists.state
state.guildWishlistData.wishlists[1].wishlist = { { itemId = 101 } }
local n = #sent
test(S.ShareMine() and sent[n + 1][5] == "101", "a removed item: the shorter list goes out")
state.allItems, state.guildWishlistData.wishlists[1].wishlist = {}, {}
test(S.ShareMine() and sent[n + 2][4] == "1" and sent[n + 2][5] == "", "an emptied list goes out too, in one empty part")
test(not S.ShareMine(), "and not again")
state.allItems = { { characterName = "Lakhae", itemId = 101 }, { characterName = "Lakhae", itemId = 103 } }
S.ShareMine()

handlers.GWS("Quitter", "GUILD", "k", tostring(clock - 50), "1", "1", "9.10")
handlers.GWS("Quitter", "GUILD", "k", tostring(clock - 40), "1", "1", "")
test(S.Wishes("Quitter") and #S.Wishes("Quitter") == 0, "someone's emptied list replaces their old one")

-- others' wishlists, in parts; only from the Company
handlers.GWS("Member", "GUILD", "k", tostring(clock), "2", "2", "5.6")
test(not S.Wishes("Member"), "a wishlist waits for all its parts")
handlers.GWS("Member", "GUILD", "k", tostring(clock), "1", "2", "3.4")
local items = S.Wishes("Member")
test(items and #items == 4 and items[1] == 3 and items[4] == 6, "all parts in order")
handlers.GWS("Stranger", "GUILD", "k", tostring(clock), "1", "1", "7")
handlers.GWS("Member", "WHISPER", "k", tostring(clock + 5), "1", "1", "7")
test(not S.Wishes("Stranger") and #S.Wishes("Member") == 4, "only guildmates, only on the guild or Company channel")
B.Comms.fromChannel, B.Comms.fromVerified, B.Comms.fromOwn, B.Comms.fromGuild = "fleet", true, false, "The Tide Rises"
handlers.GWS("Tidal", "CHANNEL", "k", tostring(clock), "1", "1", "8")
test(S.Wishes("Tidal") and S.Wishes("Tidal")[1] == 8, "the other guild's members share theirs")

-- teams: only from an officer
handlers.GTH("Member", "GUILD", "k", tostring(clock), "1")
handlers.GTT("Member", "GUILD", "k", tostring(clock), "7", "Raid Team Black", "Fake-Forever")
test(not S.Teams(), "a member cannot send teams")
handlers.GTH("Officer", "GUILD", "k", tostring(clock), "1")
handlers.GTT("Officer", "GUILD", "k", tostring(clock), "7", "Raid Team Black", "Member-Forever,Lakhae-Forever")
handlers.GTT("Officer", "GUILD", "k", tostring(clock), "7", "Raid Team Black", "Tidal-Forever")
local teams = S.Teams()
test(teams and #teams == 1 and #teams[1].members == 3, "an officer's teams, in several parts")

-- the bridge: my GoW holds nothing, so what was shared
GuildsOfWow = nil
local rows, status = G.Teams()
test(status == "shared" and rows[1].name == "Raid Team Black", "Teams from what the officer shared")
local members, mstatus, name = G.Members("7")
test(mstatus == "shared" and name == "Raid Team Black" and #members == 3, "a shared team's members")
local lakhae
for _, m in ipairs(members) do if m.name == "Lakhae" then lakhae = m end end
test(lakhae and lakhae.wishlist == 2, "with the wishlist each member shared (surname or not)")
local counts = G.WishlistCounts()
test(counts["member"] == 4 and counts["member-forever"] == 4, "wishlist counts by name and by name-realm")

-- officers share their GoW teams by themselves
sent, fleet = {}, {}
B.officer = true
G.LiveTeams = function() return { { id = "9", name = "Raid Team Red" } }, "ok" end
G.LiveMembers = function() return { { name = "Ysolde", realm = "Forever" } } end
test(S.ShareTeams() and sent[1][1] == "GTH" and sent[2][1] == "GTT" and sent[2][3] == "9" and sent[2][5] == "Ysolde-Forever", "an officer's GoW teams go out by themselves")
test(not S.ShareTeams(), "not again while they are the same")
B.officer = false
-- an Iron Lord who is not an officer shares them too; others don't
G.LiveTeams = function() return { { id = "9", name = "Raid Team Red" } }, "ok" end
G.LiveMembers = function() return { { name = "Ysolde", realm = "Forever" }, { name = "Kor", realm = "Forever" } } end
sent = {}
test(not S.ShareTeams(true) and #sent == 0, "a member who leads nothing shares no teams")
B.RaidTeams = { IsIronLord = function() return true end }
test(S.ShareTeams(true) and sent[1][1] == "GTH", "an Iron Lord's GoW teams go out too")
B.RaidTeams = nil
-- and the guild takes them from a team's leader an officer confirmed (never the rank alone)
B.roster.Ironlord = { rank = "Iron Lord" }
handlers.GTH("Ironlord", "GUILD", "k", tostring(clock + 5), "1")
handlers.GTT("Ironlord", "GUILD", "k", tostring(clock + 5), "10", "Rank Only", "Kor-Forever")
test(not (S.Teams() and S.Teams()[1] and S.Teams()[1].name == "Rank Only"), "the Iron Lord rank alone: not taken")
B.RaidTeams = { LeadsAny = function(n) return n == "Ironlord" end }
handlers.GTH("Ironlord", "GUILD", "k", tostring(clock + 10), "1")
handlers.GTT("Ironlord", "GUILD", "k", tostring(clock + 10), "11", "Raid Team Black", "Kor-Forever")
local fromLord = S.Teams()
test(fromLord and fromLord[1] and fromLord[1].name == "Raid Team Black", "teams accepted from an Iron Lord")
handlers.GTH("Member", "GUILD", "k", tostring(clock + 20), "1")
handlers.GTT("Member", "GUILD", "k", tostring(clock + 20), "12", "Fake Team", "Kor-Forever")
test(S.Teams()[1].name == "Raid Team Black", "but never from a plain member")
B.RaidTeams = nil
B.roster.Ironlord = nil

-- Musters: new GoW events published by themselves
local imported
B.Voyages = { On = function() return true end, HasGoW = function() return true end,
  ImportGoW = function(verbose, confirmed) imported = { verbose, confirmed }; return 2 end }
S.Tick()
test(imported and imported[1] == false and imported[2] == true and prints[#prints] == "gs_events:2", "Musters: GoW events published without asking")

-- /bt gow: which name found my wishlist, and how
local ok, how = S.SameCharacter("Lakhae", "Lakhae Sunblight")
test(ok and how == "first name" and select(2, S.SameCharacter("Member", "member")) == "exact", "the match says how it matched")
GuildsOfWow = { Wishlists = { state = { allItems = { { characterName = "Lakhae", characterRealmNormalized = "Forever", itemId = 101 } },
  guildWishlistData = { guild = "Blacktide", wishlists = { { name = "Lakhae", realmNameNormalized = "Forever", wishlist = { { itemId = 103 } } } } } } } }
prints = {}
B.Print = function(s) prints[#prints + 1] = s end
B.GoWBridge.LiveTeams = function() return {}, "empty" end
S.Diagnose()
local text = table.concat(prints, "\n")
test(text:find("gs_diag_names:Lakhae Sunblight", 1, true) and text:find("Lakhae-Forever (1)", 1, true)
  and text:find("gs_diag_match:Lakhae:gs_diag_where_personal:gs_diag_how_first", 1, true)
  and text:find("gs_diag_match:Lakhae:gs_diag_where_guild:gs_diag_how_first", 1, true), "/bt gow: my names, GoW's characters, and which one matched how")
test(text:find("gs_diag_items:2", 1, true) and text:find("gs_diag_teams_live:0:empty", 1, true) and text:find("gs_diag_teams_shared:1:", 1, true),
  "/bt gow: my items, my GoW's teams, what came from the Company")
GuildsOfWow = nil
prints = {}
S.Diagnose()
test(prints[3]:find("gs_diag_nogow", 1, true), "/bt gow without Guilds of WoW says so")

-- the bridge reads teams through GoW's own roster reader when it has them
do
  local oldRoster = GoWRoster
  GoWRoster = { GetGuildTeams = function() return { { id = 77, name = "Raid Team Black",
    members = { { name = "Lakhae Sunblight", realmNormalized = "RPPvP" }, { name = "Kor", realmNormalized = "RPPvP" } } } } end }
  assert(loadfile("GoWBridge.lua"))("Blacktide", B)
  local Gb = B.GoWBridge
  local rows, status = Gb.LiveTeams()
  test(status == "ok" and rows[1].id == "77" and rows[1].name == "Raid Team Black", "teams from GoW's roster reader (rulesets, not the realm)")
  local list, _, name = Gb.LiveMembers("77")
  test(list and #list == 2 and name == "Raid Team Black" and list[1].realm == "RPPvP", "the team's members from it too")
  GoWRoster = oldRoster
end

C_Timer, GuildsOfWow, GetNormalizedRealmName = oldTimer, oldGow, oldRealm

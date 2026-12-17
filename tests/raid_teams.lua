-- Spoils of War teams (the real RaidTeams.lua): crest colours, Iron Lord,
-- raid roles and the team change request to the officers.
local handlers, events, sent, whispers, prints, alerts = {}, {}, {}, {}, {}, {}
local B = {
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, ...) return k .. ":" .. table.concat({ ... }, ",") end,
  Config = { spoilsTeams = { { name = "Raid Team Black", leader = "Tyjin Gravespeaker", color = { .2, .2, .23 }, outline = { .86, .8, .68 } } } },
  On = function(e, f) events[e] = f end,
  Comms = {
    On = function(kind, f) handlers[kind] = f end,
    Broadcast = function(kind, ...) sent[#sent + 1] = { kind, ... } end,
    Whisper = function(to, kind, ...) whispers[#whispers + 1] = { to, kind, ... } end,
  },
  Security = { Budget = function() return true end, CleanName = function(s, n) return (s or ""):sub(1, n) end },
  Print = function(s) prints[#prints + 1] = s end,
  Alerts = { Push = function(a) alerts[#alerts + 1] = a end },
  PlayerTag = function(n) return n end,
  RoleTexture = function(c) return "roles\\" .. c end,
  Short = function(n) return n end,
  IsMe = function(n) return n == "Me" end,
  InGuild = function() return true end,
  After = function(_, f) f() end,
  db = { roles = { Me = "DH" }, teamRequests = {} },
  me = "Me",
  roster = { Me = {}, Ana = {}, Officer = { rankIndex = 1 } },
}
local officer = false
B.RealOfficerSelf = function() return officer end
B.IsOfficerName = function(n) return n == "Officer" end
local oldInstance, oldServer = IsInInstance, GetServerTime
local clock, inside = 1800000000, false
GetServerTime = function() return clock end
IsInInstance = function() return inside, inside and "raid" or "none" end
assert(loadfile("RaidTeams.lua"))("Blacktide", B)
local T = B.RaidTeams
local function test(ok, label) check(ok, "raid teams: " .. label) end

-- crest colours and Iron Lord
local black = T.Info("Raid Team Black")
test(black.leader == "Tyjin Gravespeaker" and black.outline ~= nil, "Black: configured Iron Lord and outline")
test(T.Info("Raid Team Red").color[1] > .7 and T.Info("Raid Team Red").outline == nil, "colour from the team's name")
test(T.Info("Equipo Azul").color[3] > .7, "Spanish colour words")
test(T.Info("") == nil and T.Info(nil) == nil, "no team, no crest")
test(T.Hex("Raid Team Black"):match("^|cff%x%x%x%x%x%x$") ~= nil, "inline colour")

-- leaders named in a team's Guilds of WoW description (display only, at most two)
do
  local oldG = B.GoWBridge
  assert(loadfile("GoWBridge.lua"))("Blacktide", B)
  local G = B.GoWBridge
  local oldShare = B.GoWShare
  B.GoWShare = B.GoWShare or { SameCharacter = function(a, b)
    a, b = a:lower(), b:lower()
    return a == b or a:match("^(%S+)") == b:match("^(%S+)") and not (a:find(" ") and b:find(" "))
  end }
  local members = { { name = "Tyjin Gravespeaker" }, { name = "Hux Blackhorn" }, { name = "Ana Rose" }, { name = "Ana Bell" } }
  local text = "This raid team with be lead by Tyjin Gravespeaker and Hux Blackhorn. The time zone will be EST."
  local l = G.LeadersFromText(text, members)
  test(l and l[1] == "Tyjin Gravespeaker" and l[2] == "Hux Blackhorn" and l[3] == nil, "leader and second from the description")
  l = G.LeadersFromText("Led by Hux, Tyjin & Ana Rose", members)
  test(l[1] == "Hux Blackhorn" and l[2] == "Tyjin Gravespeaker" and #l == 2, "first names, in order, two at most")
  test(G.LeadersFromText("Led by Ana and Somebody Else.", members) == nil, "only the team's members, never an ambiguous first name")
  test(G.LeadersFromText("Raiding on Fridays.", members) == nil and G.LeadersFromText(nil, members) == nil, "no leaders named")
  G.Leaders = function(name) return name == "Raid Team Gold" and { "Tyjin Gravespeaker", "Hux Blackhorn" } or nil end
  test(T.Info("Raid Team Gold").leader == nil, "not in the roster: no leader")
  B.roster["Tyjin Gravespeaker"] = { rank = "Iron Lord", rankIndex = 5 }
  B.roster["Hux"] = { rank = "Grunt", rankIndex = 8 }
  local gold = T.Info("Raid Team Gold")
  test(gold.leader == "Tyjin Gravespeaker" and gold.second == nil, "below Iron Lord: not a leader")
  B.roster["Hux"].rank = "Warlord"
  gold = T.Info("Raid Team Gold")
  test(gold.leader == "Tyjin Gravespeaker" and gold.second == "Hux Blackhorn", "GoW's leaders (Iron Lord or higher) when the settings name none")
  test(T.LeaderRank("Tyjin") and not T.LeaderRank("Ana") and not T.LeaderRank("Nobody"), "rank checks by the roster")
  B.roster["Tyjin Gravespeaker"], B.roster["Hux"] = nil, nil
  test(T.Info("Raid Team Black").second == nil, "the configured leader wins")
  B.GoWBridge, B.GoWShare = oldG, oldShare
end

-- roles: the classic four (Tank, Healer, DPS, Hybrid); first = main, second = off
local main, off = T.Roles("Me", "MAGE")
test(main == "D" and off == "H", "DPS for every class, second role is the off role")
test(T.Roles("Ana", "ROGUE", "D") == "D" and T.Roles("Ana", "DRUID", "Y") == "Y", "DPS stays DPS; Hybrid is a role")
test(T.RoleLabel("R") == "dps" and T.RoleLabel("M") == "dps" and T.RoleLabel("DH") == "hybrid" and T.RoleLabel("TH") == "hybrid",
  "older codes read as DPS or Hybrid")
test(T.RoleInline(nil) == "—" and T.RoleInline("TH"):find("roles\\TH", 1, true), "role with its icon")

-- the request rules
test(select(2, T.CanRequest(nil)) == "team_change_noTeam", "needs a team")
test(select(2, T.CanRequest("Raid Team Black", "raid team black")) == "team_change_same", "not to the same team")
inside = true
test(select(2, T.CanRequest("Raid Team Black")) == "team_change_inRaid", "not inside a raid")
inside = false
test(T.Request("Raid Team Black", nil, true) and #sent == 0 and prints[#prints] == "team_change_example", "the example sends nothing")
test(T.Request("Raid Team Black", "Raid Team Red") and sent[1][1] == "SWT" and sent[1][2] == "Raid Team Black" and sent[1][3] == "Raid Team Red", "request goes to the guild")
test(not T.CanRequest("Raid Team Black") and select(2, T.CanRequest("Raid Team Black")) == "team_change_pending", "one request a week")
test(not T.Request("Raid Team Black") and #sent == 1, "a second request is refused")

-- only officers act on it, and confirm it
handlers.SWT("Ana", "GUILD", "k", "Raid Team Black", "Raid Team Red")
test(#alerts == 0 and #whispers == 0, "members ignore requests")
officer = true
handlers.SWT("Stranger", "GUILD", "k", "Raid Team Black", "")
handlers.SWT("Ana", "WHISPER", "k", "Raid Team Black", "")
test(#alerts == 0, "only guild members, only on the guild channel")
handlers.SWT("Ana", "GUILD", "k", "Raid Team Black", "Raid Team Red")
test(#alerts == 1 and alerts[1].title == "team_change_title" and whispers[1][1] == "Ana" and whispers[1][2] == "SWA", "officer sees it and confirms")
handlers.SWT("Ana", "GUILD", "k", "Raid Team Black", "Raid Team Red")
test(#alerts == 1 and #whispers == 2 and T.Inbox().Ana.target == "Raid Team Red", "a resend is confirmed again but shown once")

-- the confirmation, only from an officer
handlers.SWA("Ana", "WHISPER")
test(not T.Pending().acked, "a member cannot confirm")
handlers.SWA("Officer", "WHISPER")
test(T.Pending().acked and prints[#prints]:find("team_change_received", 1, true), "officer's confirmation")

-- resend at login until confirmed; a week later it can be asked again
B.db.teamRequests.Me.acked = false
local before = #sent
events.PLAYER_ENTERING_WORLD("PLAYER_ENTERING_WORLD", true)
test(#sent == before + 1, "unconfirmed request is sent again at login")
clock = clock + 7 * 86400
test(T.Pending() == nil and T.CanRequest("Raid Team Black"), "after a week it expires")
IsInInstance, GetServerTime = oldInstance, oldServer

-- the beta exception: the developer's character sees the raid leader
-- sections during a beta only, and never gets an officer's authority
do
  local cfg, me, guild, officer, oldGuildInfo = B.Config, B.me, B.GuildName, B.RealOfficerSelf, GetGuildInfo
  GetGuildInfo = function() return "Blacktide", "Warsworn" end
  B.GuildName = function() return "Blacktide" end
  B.RealOfficerSelf = function() return false end
  B.me = "Lakhae Sunblight"
  B.Config = { version = "1.3.14-beta2", spoilsTeams = {} }
  test(T.BetaTester() and T.CanAdminister(), "beta: the developer sees the raid leader sections")
  test(not B.RealOfficerSelf(), "beta: but no officer's authority")
  B.Config.version = "1.3.14"
  test(not T.BetaTester() and not T.CanAdminister(), "a stable version: the exception is gone by itself")
  B.Config.version = "1.3.14-beta2"
  B.me = "Someone Else"
  test(not T.BetaTester(), "beta: nobody else")
  B.me = "Lakhae Sunblight"
  B.GuildName = function() return "Other Guild" end
  test(not T.BetaTester(), "beta: and only in Blacktide")
  B.Config, B.me, B.GuildName, B.RealOfficerSelf, GetGuildInfo = cfg, me, guild, officer, oldGuildInfo
end

-- team leaders an officer sets: shared with the guild, only an officer's word,
-- and a leader only while the game shows Iron Lord or a higher rank
do
  local oldGuild, oldNow, oldRoster, oldMe = B.GuildName, B.Now, B.roster, B.me
  local clock = 1000
  B.GuildName = function() return "Blacktide" end
  B.Now = function() return clock end
  B.me = "Me"
  B.roster = { Me = {}, Officer = { rank = "Warlord", rankIndex = 2 }, Hux = { rank = "Stone Guard", rankIndex = 4 },
    Ana = { rank = "Iron Lord", rankIndex = 5 }, Bob = { rank = "Grunt", rankIndex = 8 } }
  B.db.teamLeaders = nil
  officer = false
  local before = #sent
  test(not T.SetLeader("Raid Team Gold", "Hux") and #sent == before, "set leader: officers only")
  officer = true
  test(T.SetLeader("Raid Team Gold", "Hux", "Ana"), "set leader: an officer")
  local msg = sent[#sent]
  test(#sent == before + 1 and msg[1] == "TL" and msg[2] == "Raid Team Gold" and msg[3] == "Hux" and msg[4] == "Ana" and msg[5] == 1000,
    "set leader: shared with the guild")
  local gold = T.Info("Raid Team Gold")
  test(gold.leader == "Hux" and gold.second == "Ana" and gold.confirmed, "the officer's choice: leader and second, confirmed")
  test(T.LeadsAny("Hux") and T.LeadsAny("Ana") and not T.LeadsAny("Bob") and not T.LeadsAny("Me"), "leads with authority")
  B.roster.Hux.rank = "Grunt"
  test(not T.LeadsAny("Hux") and T.Info("Raid Team Gold").leader == "Ana", "demoted below Iron Lord: no longer a leader")
  B.roster.Hux.rank = "Stone Guard"
  -- from others: only an officer, newest wins, cleared goes back to GoW
  officer = false
  handlers.TL("Bob", "GUILD", "bt", "Raid Team Gold", "Bob", "-", 2000)
  test(T.Info("Raid Team Gold").leader == "Hux", "not an officer: ignored")
  handlers.TL("Officer", "GUILD", "bt", "Raid Team Gold", "Ana", "-", 900)
  test(T.Info("Raid Team Gold").leader == "Hux", "older than what I have: ignored")
  handlers.TL("Officer", "GUILD", "bt", "Raid Team Gold", "Ana", "-", 1100)
  gold = T.Info("Raid Team Gold")
  test(gold.leader == "Ana" and gold.second == nil and not T.LeadsAny("Hux"), "an officer's newer choice")
  handlers.TL("Officer", "GUILD", "bt", "Raid Team Gold", "-", "-", 1200)
  test(T.SetBy("Raid Team Gold") == nil and not T.LeadsAny("Ana"), "cleared: back to Guilds of WoW")
  handlers.TL("Officer", "GUILD", "bt", "Raid Team Gold", "Ana", "-", clock + 9999)
  test(T.SetBy("Raid Team Gold") == nil, "from the future: ignored")
  -- someone comes online: an officer resends what nobody else did
  handlers.TL("Officer", "GUILD", "bt", "Raid Team Red", "Ana", "Hux", 1300)
  officer = true
  before = #sent
  handlers.TLQ("Bob", "GUILD", "bt", "1")
  local resent = {}
  for i = before + 1, #sent do if sent[i][1] == "TL" then resent[sent[i][2]] = sent[i] end end
  test(resent["Raid Team Red"] and resent["Raid Team Red"][3] == "Ana" and resent["Raid Team Red"][5] == 1300, "resent on request")
  test(#T.LeaderCandidates() == 3 and T.LeaderCandidates()[1].name == "Officer", "candidates: Iron Lord or higher, by rank")
  -- leaders Guilds of WoW names: an officer needs no approval, anyone else waits for one
  local oldBridge = B.GoWBridge
  local gowLeaders = { ["Raid Team Blue"] = { "Officer" }, ["Raid Team Green"] = { "Hux", "Ana" } }
  B.GoWBridge = { Leaders = function(t) return gowLeaders[t] end,
    Teams = function() return { { name = "Raid Team Blue" }, { name = "Raid Team Green" } } end }
  local blue, green = T.Info("Raid Team Blue"), T.Info("Raid Team Green")
  test(blue.leader == "Officer" and blue.confirmed and not blue.pending, "an officer named by GoW: no approval needed")
  test(green.leader == "Hux" and green.pending and not green.confirmed and T.LeaderText(green):find("team_leader_pending", 1, true),
    "anyone else: waiting for an officer")
  test(not (T.TeamsLedBy("Hux") or {})["raid team green"] and T.PotentialTeams("Hux")["raid team green"] == "Raid Team Green" and T.PotentialTeams("Officer") == nil,
    "a waiting leader has no authority yet")
  -- the request reaches an officer; approving makes them the leader
  officer = true
  local alerts0 = #alerts
  handlers.TLR("Bob", "GUILD", "bt", "Raid Team Green", "Hux", "Ana", "2")
  test(#alerts == alerts0, "a request only from the leader named")
  handlers.TLR("Hux", "GUILD", "bt", "Raid Team Green", "Hux", "Ana", "2")
  test(#alerts == alerts0 + 1, "the officer is told")
  local reqs = T.Requests()
  local found
  for _, r in ipairs(reqs) do if r.team == "Raid Team Green" then found = r end end
  test(found and found.leader == "Hux" and found.waiting == 2, "the request is listed")
  clock = 1400
  test(T.SetLeader("Raid Team Green", nil, nil, "Hux"), "rejected by an officer")
  test(T.Rejected("Raid Team Green", "Hux") and T.Info("Raid Team Green").leader == "Ana" and T.PotentialTeams("Hux") == nil,
    "rejected: no longer the leader nor waiting")
  test(sent[#sent][1] == "TL" and sent[#sent][6] == "Hux", "the rejection is shared")
  clock = 1500
  T.SetLeader("Raid Team Green", "Hux")
  test(T.Info("Raid Team Green").confirmed and T.TeamsLedBy("Hux")["raid team green"] and not T.Rejected("Raid Team Green", "Hux"), "approved later")
  B.GoWBridge = oldBridge
  B.GuildName, B.Now, B.roster, B.me, B.db.teamLeaders = oldGuild, oldNow, oldRoster, oldMe, nil
  officer = false
end

-- after a move, stay 4 raid weeks (an officer may make an exception)
do
  local oldMe, oldPending, oldClock = B.me, B.db.teamRequests, GetServerTime
  local t = 1900000000
  GetServerTime = function() return t end
  B.me, B.db.myTeams, B.db.teamRequests = "Mover", nil, {}
  test(T.CanRequest("Raid Team Black"), "first time seen: the team's start isn't known, never blocked")
  test(select(2, T.CanRequest("Raid Team Red")) == "team_change_recent", "just moved: stay 4 raid weeks")
  t = t + 29 * 86400
  local okA, whyA = T.CanRequest("Raid Team Red")
  test(okA, "after 4 weeks: may ask again " .. tostring(whyA))
  B.me, B.db.teamRequests, B.db.myTeams, GetServerTime = oldMe, oldPending, nil, oldClock
end

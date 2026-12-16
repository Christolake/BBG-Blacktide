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

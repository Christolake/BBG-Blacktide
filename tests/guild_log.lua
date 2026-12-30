-- Guild log (the real GuildLog.lua): the invitations kept apart - who invited
-- whom stays when the log is full, only officers get it, and it can be off.
local GLOBALS = { "GetTime", "QueryGuildEventLog", "GetNumGuildEvents", "GetGuildEventInfo",
  "GuildControlGetNumRanks", "GuildControlGetRankName", "GameTooltip", "GetCurrentKeyBoardFocus", "issecretvalue", "date" }
local old = {}
for _, k in ipairs(GLOBALS) do old[k] = _G[k] end

local HOUR, DAY = 3600, 86400
local now = 1700000000
local game = {}                                   -- the game's own log: { kind, who, whom, rank, y, mo, d, h }
GetTime = function() return now end
QueryGuildEventLog = function() end
GetNumGuildEvents = function() return #game end
GetGuildEventInfo = function(i) return unpack(game[i], 1, 8) end
GuildControlGetNumRanks = function() return 3 end
GuildControlGetRankName = function(i) return ({ "Captain", "Officer", "Deckhand" })[i] end
GetCurrentKeyBoardFocus = function() return nil end
issecretvalue = function(v) return v == "<secret>" end
date = function(_, t) return "D" .. t end

local function obj(t)                             -- a frame: any method works and does nothing
  return setmetatable(t or {}, { __index = function() return function() end end })
end
GameTooltip = obj()

local evs, printed, later = {}, {}, {}
local officer, realOfficer, guildName = true, true, "Blacktide"
local searchText, label, statusText, shown = "", nil, nil, false
local theList, theWin, menuFn
local bt = {
  db = {},
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, ...) local t = { ... }; for i, v in ipairs(t) do t[i] = tostring(v) end; return k .. ":" .. table.concat(t, ",") end,
  Short = function(n) return (tostring(n):gsub("%-[^%s%-]*$", "")) end,
  FullName = function(n) return n end,
  Clip = function(s, n) return tostring(s):sub(1, n) end,
  Now = function() return now end,
  InGuild = function() return true end,
  GuildName = function() return guildName end,
  IsOfficerSelf = function() return officer end,
  On = function(e, f) evs[e] = f end,
  After = function(_, f) later[#later + 1] = f end,
  Print = function(m) printed[#printed + 1] = m end,
  Font = function(f) return f end,
  Bounty = { Ago = function() return "now" end },
  me = "Me",
  IsMe = function(n) return n == "Me" end,
  WhisperTarget = function(n) return n end,
  Security = { Budget = function() return true end },
}
-- the roster: one other officer online, one offline, a member
bt.roster = { Me = { online = true, rankIndex = 0 }, Ofi = { online = true, rankIndex = 1 },
  Away = { online = false, rankIndex = 1 }, Member = { online = true, rankIndex = 6 } }
bt.RealOfficerSelf = function() return realOfficer end
bt.IsOfficerName = function(n) return bt.roster[n] ~= nil and bt.roster[n].rankIndex <= 3 end
local handlers, paced, whispers = {}, {}, {}
bt.Comms = {
  On = function(kind, f) handlers[kind] = f end,
  Paced = function(to, prio, kind, ...) paced[#paced + 1] = { to, kind, ... } end,
  Whisper = function(to, kind, ...) whispers[#whispers + 1] = { to, kind, ... } end,
}
bt.UI = {
  colors = { accent = { 1, 1, 1 }, dim = { 1, 1, 1 } },
  RankLabel = function(n) return n end,
  Window = function()
    theWin = obj({ content = obj(), ctx = {}, Show = function() shown = true end, IsShown = function() return shown end })
    return theWin
  end,
  Button = function() return obj({ SetLabel = function(_, t) label = t end }) end,
  EditBox = function() return obj({ GetText = function() return searchText end }) end,
  Text = function() return obj({ SetText = function(_, t) statusText = t end }) end,
  Placeholder = function(_, _, fn) menuFn = fn end,
  VList = function()
    theList = obj({ frame = obj(), data = {}, SetData = function(self, d) self.data = d end })
    return theList
  end,
}
local tickers = C_Timer
C_Timer = { NewTicker = function() return {} end, After = function() end }
assert(loadfile("GuildLog.lua"))("Blacktide", bt)
C_Timer = tickers
local G = bt.GuildLog

local function ago(days, hours) return 0, 0, days or 0, hours or 0 end
local function read(list) game = list; evs.GUILD_EVENT_LOG_UPDATE() end
local function saved() return bt.db.guildLog and bt.db.guildLog[guildName] end

-- an officer reads the game's log: the invitation is kept apart
read({
  { "invite", "Anna Tidecaller", "Bram Saltborn", nil, ago(2, 3) },
  { "join", "Bram Saltborn", nil, nil, ago(2, 2) },
  { "promote", "Anna Tidecaller", "Bram Saltborn", "Officer", ago(1) },
})
assert(#saved().list == 3 and #saved().invites == 1, "one invitation kept apart from the three events")
local by, t = G.InvitedBy("Bram Saltborn")
assert(by == "Anna Tidecaller", "invited by the inviter")
assert(t == math.floor((now - (2 * 24 + 3) * HOUR) / HOUR) * HOUR, "with the event's own date")
assert(G.InvitedBy("bram saltborn-Realm") == "Anna Tidecaller", "the name matches in any case, with or without a realm")
assert(G.InvitedBy("Anna Tidecaller") == nil and G.InvitedBy("") == nil and G.InvitedBy(nil) == nil, "nobody else, and no name is no answer")

-- read again (an hour later: the game's ages moved): still one
now = now + HOUR
read({
  { "invite", "Anna Tidecaller", "Bram Saltborn", nil, ago(2, 4) },
  { "join", "Bram Saltborn", nil, nil, ago(2, 3) },
})
assert(#saved().invites == 1, "the same invitation read twice is kept once")

-- an inviter the game hides is not kept; neither is an invitation with nobody invited
read({ { "invite", "<secret>", "Cora Reefwalker", nil, ago(0, 1) }, { "invite", "Anna Tidecaller", nil, nil, ago(0, 1) } })
assert(#saved().invites == 1 and G.InvitedBy("Cora Reefwalker") == nil, "an unreadable inviter is not kept")

-- invited again by somebody else: the latest answer
read({ { "invite", "Dirk Stormwake", "Bram Saltborn", nil, ago(0, 2) } })
assert(#saved().invites == 2 and G.InvitedBy("Bram Saltborn") == "Dirk Stormwake", "the latest invitation is the answer")

-- the log fills with other events: the invitations leave the log, not the kept ones
local list = saved().list
for i = 1, 2100 do
  list[#list + 1] = { t = now + i, k = "promote", a = "Anna Tidecaller", b = "Mate" .. i, r = "Officer", sig = "promote|Anna Tidecaller|Mate" .. i .. "|Officer" }
end
now = now + 2 * DAY
read({})
local left = 0
for _, e in ipairs(saved().list) do if e.k == "invite" then left = left + 1 end end
assert(#saved().list == 2000 and left == 0, "the full log dropped its invitations")
assert(#saved().invites == 2 and G.InvitedBy("Bram Saltborn") == "Dirk Stormwake", "the kept invitations stay")

-- the window: the kept invitations are one more thing to show
G.Open()
assert(shown and label == "glog_filter:glog_f_all", "opens on everything")
for _ = 1, 4 do theWin.ctx.onAction("RIGHT") end
assert(label == "glog_filter:glog_f_invites" and #theList.data == 2, "Show: invitations kept lists both")
assert(theList.data[1].k == "invite" and theList.data[1].a == "Dirk Stormwake" and theList.data[1].b == "Bram Saltborn", "newest first, as log lines")
assert(statusText == "glog_inv_summary:2", "and says how many are kept")
assert(#menuFn() == 5, "the search box menu offers it too")
searchText = "anna"; G.Refresh()
assert(#theList.data == 1 and theList.data[1].a == "Anna Tidecaller", "the search applies to them")
searchText = ""

-- turned off: nothing shown, nothing new kept, what was kept stays saved
assert(G.ToggleInvites() == true and bt.db.inviteRecord == false, "an officer turns it off")
assert(G.InvitedBy("Bram Saltborn") == nil and #G.Invites() == 0, "off: no answer")
assert(label == "glog_filter:glog_f_all", "off: the window leaves the kept invitations")
assert(#menuFn() == 4, "off: the search box menu does not offer it")
for _ = 1, 4 do theWin.ctx.onAction("RIGHT") end
assert(label == "glog_filter:glog_f_all", "off: four things to show, not five")
theWin.ctx.onAction("LEFT")
assert(label == "glog_filter:glog_f_leaves", "off: backwards skips it too")
theWin.ctx.onAction("RIGHT")
read({ { "invite", "Anna Tidecaller", "Esme Kelpwright", nil, ago(0, 1) } })
assert(#saved().invites == 2, "off: a new invitation is not kept apart")
-- turned on again: what the log still holds is kept at once
assert(G.ToggleInvites() == true and bt.db.inviteRecord == true, "an officer turns it on")
assert(#saved().invites == 3 and G.InvitedBy("Esme Kelpwright") == "Anna Tidecaller", "on again: caught up from the log")
assert(G.InvitedBy("Bram Saltborn") == "Dirk Stormwake", "and the old ones are still there")

-- not an officer: nothing is shown and nothing is kept, even with saved data
officer = false
assert(G.InvitedBy("Bram Saltborn") == nil and G.InvitedLine("Bram Saltborn") == nil and #G.Invites() == 0, "a member gets no answer")
assert(G.ToggleInvites() == false and bt.db.inviteRecord == true, "and cannot change the setting")
read({ { "invite", "Anna Tidecaller", "Finn Brinehook", nil, ago(0, 1) } })
assert(#saved().invites == 3, "a member's PC keeps no invitations apart")
shown = false; printed = {}
G.Open()
assert(not shown and printed[1] == "glog_officers_only", "and the window stays closed")
G.Refresh()
officer = true
G.InvitesChanged()
assert(G.InvitedBy("Finn Brinehook") == "Anna Tidecaller", "an officer again: caught up from the log")

-- invited again by the same officer after somebody else: three invitations, the latest answers
local function keptFor(name)
  local n = 0
  for _, r in ipairs(saved().invites) do if r.b:gsub("%-.*$", "") == name then n = n + 1 end end
  return n
end
now = now + 10 * DAY
read({
  { "invite", "Anna Tidecaller", "Gwen Marlinspike", nil, ago(2) },
  { "quit", "Gwen Marlinspike", nil, nil, ago(1, 20) },
  { "invite", "Dirk Stormwake", "Gwen Marlinspike", nil, ago(1) },
  { "quit", "Gwen Marlinspike", nil, nil, ago(0, 20) },
  { "invite", "Anna Tidecaller", "Gwen Marlinspike", nil, ago(0, 5) },
})
local gwenBy, gwenT = G.InvitedBy("Gwen Marlinspike")
assert(keptFor("Gwen Marlinspike") == 3 and gwenBy == "Anna Tidecaller", "a second invitation by the same officer is its own")
assert(gwenT == math.floor((now - 5 * HOUR) / HOUR) * HOUR, "with the later date")
assert(G.InvitedLine("Gwen Marlinspike-Realm") == "glog_invited_by:Gwen Marlinspike,Anna Tidecaller,D" .. gwenT, "as one line of text")
-- left after the latest kept invitation: the one that brought the member back was not read
now = now + DAY
read({ { "quit", "Gwen Marlinspike", nil, nil, ago(0, 2) } })
assert(G.InvitedBy("Gwen Marlinspike") == nil and G.InvitedLine("Gwen Marlinspike") == nil, "no answer for a member who left since")
assert(keptFor("Gwen Marlinspike") == 3, "the invitations stay listed")
read({ { "invite", "Dirk Stormwake", "Ivo Gullwing", nil, ago(0, 9) }, { "remove", "Anna Tidecaller", "Ivo Gullwing", nil, ago(0, 3) } })
assert(G.InvitedBy("Ivo Gullwing") == nil, "nor for one removed since")
read({ { "invite", "Anna Tidecaller", "Ivo Gullwing", nil, ago(0, 1) } })
assert(G.InvitedBy("Ivo Gullwing") == "Anna Tidecaller", "invited again after that: an answer again")
-- one invitation given with and without the realm is one
read({ { "invite", "Anna Tidecaller-Realm", "Hugo Deepwater-Realm", nil, ago(0, 1) }, { "invite", "Anna Tidecaller", "Hugo Deepwater", nil, ago(0, 1) } })
assert(keptFor("Hugo Deepwater") == 1, "the realm does not make a second invitation")

-- another guild has its own
guildName = "The Tide Rises"
assert(G.InvitedBy("Bram Saltborn") == nil, "invitations belong to the guild they were read in")
guildName = "Blacktide"

-- broken saved entries are dropped, and the oldest give way past the limit
local inv = saved().invites
inv[#inv + 1] = "junk"
inv[#inv + 1] = { a = "Anna Tidecaller", t = 5 }
inv[#inv + 1] = { a = "Anna Tidecaller", b = "No Date" }
for i = 1, 5000 do inv[#inv + 1] = { t = now + i, a = "Anna Tidecaller", b = "Hand" .. i } end
assert(G.InvitedBy("Hand7") == "Anna Tidecaller", "broken entries do not stop a lookup")
read({})
inv = saved().invites
assert(#inv == 5000 and inv[1].b == "Hand5000" and inv[#inv].b == "Hand1", "5000 kept, the oldest go first")
assert(G.InvitedBy("Bram Saltborn") == nil, "the oldest gave way")

-- ---------------------------------------------------------------------------
--  Sharing between my guild's officers (guilds with nothing kept yet)
-- ---------------------------------------------------------------------------
guildName = "Sync Guild"
officer, realOfficer, bt.db.inviteRecord = true, true, true
local function gie(from, dist, payload, id, a, b) handlers.GIE(from, dist, "k", id or "", a and tostring(a) or "", b and tostring(b) or "", payload) end
local function giv(from, dist, id, q, reply) handlers.GIV(from, dist, "k", id or "", tostring(q or 0), reply or "") end
local function keptNow() return saved() and saved().invites or {} end
local T = math.floor(now / HOUR) * HOUR - 5 * HOUR

-- the hello: to the officers online, nobody else; "of yours I have nothing yet"
paced, whispers = {}, {}
assert(G.Hello() == true and #whispers == 1 and whispers[1][1] == "Ofi" and whispers[1][2] == "GIV"
  and whispers[1][3] == "" and whispers[1][4] == "0" and whispers[1][5] == "",
  "hello goes to the other officer online: not to a member, an officer offline or myself")

-- entries: only from an officer of my guild, only by whisper
gie("Member", "WHISPER", T .. ",Anna Tidecaller,Bram Saltborn")
gie("Stranger", "WHISPER", T .. ",Anna Tidecaller,Bram Saltborn")
gie("Ofi-OtherRealm", "WHISPER", T .. ",Anna Tidecaller,Bram Saltborn")
gie("Ofi", "GUILD", T .. ",Anna Tidecaller,Bram Saltborn")
gie("Me", "WHISPER", T .. ",Anna Tidecaller,Bram Saltborn")
assert(#keptNow() == 0, "nothing from a member, a stranger, a namesake of another realm, guild chat or myself")
gie("Ofi", "WHISPER", T .. ",Anna Tidecaller,Bram Saltborn;" .. (T - DAY) .. ",Dirk Stormwake,Cora Reefwalker")
assert(#keptNow() == 2 and G.InvitedBy("Bram Saltborn") == "Anna Tidecaller" and G.InvitedBy("Cora Reefwalker") == "Dirk Stormwake",
  "an officer of my guild shares two")
assert(keptNow()[1].s == "Ofi" and keptNow()[2].s == "Ofi" and keptNow()[1].t == T and keptNow()[2].t == T - DAY, "each says who shared it, newest first")
assert(select(3, G.InvitedBy("Bram Saltborn")) == "Ofi"
  and G.InvitedLine("Bram Saltborn") == "glog_invited_by_shared:Bram Saltborn,Anna Tidecaller,D" .. T .. ",Ofi", "the member's line says so too")
G.Open(); for _ = 1, 4 do theWin.ctx.onAction("RIGHT") end
assert(label == "glog_filter:glog_f_invites" and #theList.data == 2 and theList.data[1].s == "Ofi", "and the window lists them, with that")

-- what is not an invitation is dropped
gie("Ofi", "WHISPER", (now + 9999) .. ",Anna Tidecaller,From Tomorrow;0,Anna Tidecaller,No Date;" .. T .. ",?,No Inviter;" ..
  T .. ",,Nobody;" .. T .. ",Anna Tidecaller,;junk;" .. T .. ",Anna Tidecaller;abc,Anna Tidecaller,Not A Date;" .. T .. ",A,B,C;-5,A,B;1e3,A,B;" ..
  string.rep("9", 400) .. ",A,B")
assert(#keptNow() == 2, "a date ahead, no date, no inviter, nobody invited, broken text: dropped")
handlers.GIE("Ofi", "WHISPER", "k", nil, nil, nil, nil)
handlers.GIE("Ofi", "WHISPER", "k", "", "", "", "")
handlers.GIV("Ofi", "WHISPER", "k", nil, nil, nil)

-- the same invitation an hour apart at the two ends is one; another officer never changes a date I keep
gie("Ofi", "WHISPER", (T + HOUR) .. ",Anna Tidecaller-Realm,bram saltborn")
gie("Ofi", "WHISPER", (T - HOUR) .. ",Anna Tidecaller,Bram Saltborn")
for i = 1, 30 do gie("Ofi", "WHISPER", (T - i * HOUR) .. ",Anna Tidecaller,Bram Saltborn") end
local bram = 0
for _, r in ipairs(keptNow()) do if r.b == "Bram Saltborn" and r.t == T then bram = bram + 1 end end
assert(bram == 1, "the invitation I keep has its date, whatever arrives")
assert(#keptNow() > 2, "invitations hours away are other invitations")
guildName = "Sync Guild 2"

-- my own game shows an invitation an officer shared: it is mine now, and it is not sent back
gie("Ofi", "WHISPER", (T - HOUR) .. ",Anna Tidecaller,Bram Saltborn")
assert(keptNow()[1].s == "Ofi", "shared by the officer")
paced = {}
read({ { "invite", "Anna Tidecaller", "Bram Saltborn", nil, ago(0, 5) } })
assert(#keptNow() == 1 and #paced == 0 and keptNow()[1].s == nil and keptNow()[1].t == T,
  "my read confirms it: no second one, nothing sent, it no longer names the officer and has my game's date")
-- a read that adds one: sent to the officers online at once
read({ { "invite", "Dirk Stormwake", "Esme Kelpwright", nil, ago(0, 1) } })
local esmeT = math.floor((now - HOUR) / HOUR) * HOUR
assert(#keptNow() == 2 and #paced == 1 and paced[1][1] == "Ofi" and paced[1][2] == "GIE"
  and paced[1][3] == "" and paced[1][6] == esmeT .. ",Dirk Stormwake,Esme Kelpwright", "a new invitation goes to the other officer")
gie("Ofi", "WHISPER", (T - 2 * DAY) .. ",Anna Tidecaller,Ivo Gullwing;1000,Anna Tidecaller,Too Old")
assert(G.InvitedBy("Ivo Gullwing") == "Anna Tidecaller" and G.InvitedBy("Too Old") == nil, "shared, and answered; a date before any guild is dropped")

-- "of yours I have up to N": only what came after N is sent, in runs that say what they cover
assert(saved().inviteSeq == 3, "three numbered invitations")
paced, whispers = {}, {}
giv("Ofi", "WHISPER", "", 0)
local id = saved().inviteId
assert(type(id) == "string" and #id > 8, "my store has a name")
assert(#paced == 1 and paced[1][2] == "GIE" and paced[1][3] == id and paced[1][4] == "0" and paced[1][5] == "3",
  "an officer with nothing of mine gets a run covering 0..3")
local _, n = paced[1][6]:gsub("[^;]+", "")
assert(n == 3 and paced[1][6]:find("Ivo", 1, true), "with all three: asking from nothing, a lost save gets back what it shared")
assert(#whispers == 1 and whispers[1][2] == "GIV" and whispers[1][5] == "r", "and is asked once for theirs")
paced, whispers = {}, {}
giv("Ofi", "WHISPER", id, 3, "r")
assert(#paced == 0 and #whispers == 0, "an officer who has all of mine gets nothing; an answer is never answered")
giv("Ofi", "WHISPER", id, 1)
local _, after1 = paced[1][6]:gsub("[^;]+", "")
assert(#paced == 1 and paced[1][4] == "1" and paced[1][5] == "3" and after1 == 1 and not paced[1][6]:find("Ivo", 1, true),
  "from 1: only what came after, and not what that officer shared with me")
paced = {}
giv("Ofi", "WHISPER", "another store", 3, "r"); giv("Ofi", "WHISPER", id, 999, "r")
assert(#paced == 2 and paced[1][4] == "0" and paced[2][4] == "0", "numbers of another store, or beyond mine, start again from nothing")
paced, whispers = {}, {}
giv("Member", "WHISPER", "", 0); giv("Ofi", "GUILD", "", 0)
assert(#paced == 0 and #whispers == 0, "a member, or guild chat, gets nothing")

-- how far I have an officer's: a run that follows on moves it, a gap does not
gie("Ofi", "WHISPER", (T - 5 * DAY) .. ",Anna Tidecaller,Run One", "store-o", 0, 4)
whispers = {}; G.Hello()
assert(whispers[1][3] == "store-o" and whispers[1][4] == "4", "a run from 0 to 4: I have theirs up to 4")
gie("Ofi", "WHISPER", (T - 6 * DAY) .. ",Anna Tidecaller,After A Gap", "store-o", 9, 12)
whispers = {}; G.Hello()
assert(whispers[1][4] == "4" and G.InvitedBy("After A Gap") == "Anna Tidecaller", "a run after a gap is kept, but the question stays at 4")
gie("Ofi", "WHISPER", "", "store-o", 4, 12)
whispers = {}; G.Hello()
assert(whispers[1][4] == "12", "an empty run that follows on moves it")
gie("Ofi", "WHISPER", "", "store-new", 0, 2)
whispers = {}; G.Hello()
assert(whispers[1][3] == "store-new" and whispers[1][4] == "2", "a new store starts again")

-- two ends: what I send, the other end keeps; asked again, nothing more crosses
paced = {}
giv("Ofi", "WHISPER", "", 0)
local run = paced
local mineCount = 0
for _, p in ipairs(run) do local _, c = p[6]:gsub("[^;]+", ""); mineCount = mineCount + c end
guildName = "Other End"
for _, p in ipairs(run) do gie("Ofi", "WHISPER", p[6], p[3], p[4], p[5]) end
assert(#keptNow() == mineCount, "the other end keeps what was sent")
whispers = {}; G.Hello()
assert(whispers[1][3] == id and whispers[1][4] == run[#run][5], "and asks from there next time")
-- three officers never online together: what Ofi shared goes on to a third, named as shared by me there
paced = {}
giv("Away", "WHISPER", "", 0)
local relayed = 0
for _, p in ipairs(paced) do local _, c = p[6]:gsub("[^;]+", ""); relayed = relayed + c end
assert(paced[1][1] == "Away" and relayed == mineCount, "what one officer shared goes on to another")

-- many: several short whispers, all arriving; a queue that is full stops the run, and the next question goes on
guildName = "Big Guild"
local many = {}
for i = 1, 60 do many[#many + 1] = { "invite", "Anna Tidecaller", "Deckhand Number" .. i, nil, ago(0, i) } end
paced = {}
read(many)
assert(#keptNow() == 60 and #paced == 0, "a first read that adds many is not pushed one by one")
giv("Ofi", "WHISPER", "", 0)
local longest = 0
for _, p in ipairs(paced) do longest = math.max(longest, #p[6]) end
assert(#paced > 5 and longest <= 200 and paced[1][4] == "0" and paced[#paced][5] == "60", "sixty go in several short whispers covering 0..60")
for i = 2, #paced do assert(paced[i][4] == paced[i - 1][5], "each run follows on from the one before") end
local all, bigId = paced, saved().inviteId
guildName = "Big Guild Other End"
for _, p in ipairs(all) do gie("Ofi", "WHISPER", p[6], p[3], p[4], p[5]) end
whispers = {}; G.Hello()
assert(#keptNow() == 60 and whispers[1][3] == bigId and whispers[1][4] == "60", "all sixty arrive, and the other end has them up to 60")
guildName = "Big Guild"
local room = 3
bt.Comms.Paced = function(to, prio, kind, ...)
  if room == 0 then return false end
  room = room - 1; paced[#paced + 1] = { to, kind, ... }; return true
end
paced = {}
giv("Ofi", "WHISPER", "", 0)
assert(#paced == 3, "a full queue stops the run")
local reached = tonumber(paced[3][5])
room = 1000; paced = {}
giv("Ofi", "WHISPER", bigId, reached)
assert(paced[1][4] == tostring(reached) and paced[#paced][5] == "60", "the next question goes on from where it stopped")
-- a run still leaving is not started again
local askedFor
bt.Comms.PacedTo = function(to, kind, first) askedFor = { to, kind, first }; return 5 end
paced = {}
giv("Ofi", "WHISPER", "", 0)
assert(#paced == 0 and askedFor[1] == "Ofi" and askedFor[2] == "GIE" and askedFor[3] == bigId,
  "a second question while a run of my store is leaving sends nothing twice (a single pushed invitation does not count)")
bt.Comms.PacedTo = nil
bt.Comms.PacedCount = function() return 1001 end
giv("Ofi", "WHISPER", "", 0)
assert(#paced == 0, "no run starts while the officers' other exchanges fill the queue")
bt.Comms.PacedCount = nil

-- an officer's copy arrives first with a date an hour early; my game then shows the member left and was invited again
guildName = "Same Hour"
local hour = math.floor(now / HOUR) * HOUR
gie("Ofi", "WHISPER", (hour - 2 * HOUR) .. ",Anna Tidecaller,Bram Saltborn")
read({ { "invite", "Anna Tidecaller", "Bram Saltborn", nil, ago(0, 1) }, { "quit", "Bram Saltborn", nil, nil, ago(0, 1) } })
assert(#keptNow() == 1 and keptNow()[1].t == hour - HOUR and G.InvitedBy("Bram Saltborn") == "Anna Tidecaller",
  "my game's date stands, so leaving in the same hour does not hide the answer")

-- past the limit: what officers shared gives way before what my own game recorded
guildName = "Full Guild"
read({ { "invite", "Anna Tidecaller", "Own Oldest", nil, ago(300) } })
local full = saved().invites
for i = 1, 5000 do full[#full + 1] = { t = now - i * HOUR, a = "Dirk Stormwake", b = "Shared" .. i, s = "Ofi", q = 10 + i } end
read({})
assert(#keptNow() == 5000 and G.InvitedBy("Own Oldest") == "Anna Tidecaller" and G.InvitedBy("Shared5000") == nil,
  "5000 kept: the oldest shared one went, my own older one stayed")
-- a later read that adds many says hello instead (after the login hello)
evs.PLAYER_LOGIN(); later[#later]()                 -- (the login hello has gone out)
guildName = "Late Burst"
whispers, paced = {}, {}
read(many)
assert(#paced == 0 and #whispers == 1 and whispers[1][2] == "GIV", "many new at once: one hello, the officers ask for them")

-- off, a member, or officer in test mode only: nothing is sent, nothing is taken
guildName = "Sync Guild 2"
local before = #keptNow()
local function quiet(what)
  paced, whispers = {}, {}
  assert(G.Hello() == false, what .. ": no hello")
  giv("Ofi", "WHISPER", "", 0); gie("Ofi", "WHISPER", T .. ",Anna Tidecaller,Finn Brinehook")
  assert(#paced == 0 and #whispers == 0 and #keptNow() == before and G.CanSend() == false, what .. ": nothing sent, nothing taken")
end
bt.db.inviteRecord = false
quiet("off")
read({ { "invite", "Dirk Stormwake", "Gwen Marlinspike", nil, ago(0, 1) } })
assert(#paced == 0, "off: a read sends nothing")
bt.db.inviteRecord = true
officer, realOfficer = false, false
quiet("a member")
officer, realOfficer = true, false
quiet("officer in test mode only")
officer, realOfficer = true, true
assert(G.CanSend() == true, "an officer with it on may send")
-- turned on: the hello goes out at once
bt.db.inviteRecord = false
whispers = {}
G.ToggleInvites()
assert(#whispers == 1 and whispers[1][2] == "GIV", "turning it on says hello")

for _, k in ipairs(GLOBALS) do _G[k] = old[k] end
print("Guild log invitations OK")

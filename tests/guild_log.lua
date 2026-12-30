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

local evs, printed = {}, {}
local officer, guildName = true, "Blacktide"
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
  After = function() end,
  Print = function(m) printed[#printed + 1] = m end,
  Font = function(f) return f end,
  Bounty = { Ago = function() return "now" end },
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

for _, k in ipairs(GLOBALS) do _G[k] = old[k] end
print("Guild log invitations OK")

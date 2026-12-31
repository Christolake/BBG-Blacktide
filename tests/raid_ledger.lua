-- Dad KP kept by the officers (RaidLedger.lua): the real parser, SHA-256 and
-- compression; simulated guild, roster and addon messages between clients.
local wall, guild = 1800000000, "Blacktide"
local peers, queue = {}, {}
local function test(ok, label) check(ok, "raid ledger: " .. label) end

local function new(name, rank)
  local BT = { db = {}, me = name, Now = function() return wall end,
    Trim = function(s) return s:match("^%s*(.-)%s*$") end,
    GuildName = function() return guild end, InGuild = function() return true end,
    Short = function(n) return n end, On = function() end,
    After = function(_, f) queue[#queue + 1] = f end, Print = function() end,
    L = setmetatable({}, { __index = function(_, k) return k end }),
    ExperimentalVisible = function() return true end }
  BT.notices={}
  BT.Alerts={Push=function(a) BT.notices[#BT.notices+1]=a end,
    BalanceBanner=function(d,b) return {kind="dadkp",text=d.."/"..b,bannerOnly=true} end}
  BT.Lf = function(k,d,b) if k=="raid_balance_notice" then return d.."/"..b end return k end
  assert(loadfile("Config.lua"))("Blacktide", BT)
  BT.Config.spoilsTeams = {}
  assert(loadfile("Security.lua"))("Blacktide", BT)
  assert(loadfile("LibDeflate.lua"))("Blacktide", BT)
  assert(loadfile("Compression.lua"))("Blacktide", BT)
  -- the guild roster the server keeps: the same for everyone
  BT.roster = { Gm = { rankIndex = 0, rank = "Guild Master" }, Iron = { rankIndex = 5, rank = "Iron Lord" },
    Raider = { rankIndex = 7, rank = "Warsworn" }, Sneak = { rankIndex = 7, rank = "Warsworn" } }
  BT.IsOfficerName = function(n) local r = BT.roster[n]; return r ~= nil and r.rankIndex <= 2 end
  BT.RealOfficerSelf = function() return BT.IsOfficerName(name) end
  -- Iron leads Raid Team Red (confirmed by an officer): the same on every client
  BT.RaidTeams = { IsIronLord = function() return rank == "iron" end,
    TeamsLedBy = function(n) return n == "Iron" and { ["raid team red"] = true } or nil end,
    LeadsAny = function(n) return n == "Iron" end }
  local handlers = {}
  BT.Comms = { On = function(k, f) handlers[k] = f end,
    Broadcast = function(k, ...)
      local fields = {}
      for i = 1, select("#", ...) do fields[i] = tostring(select(i, ...)) end
      for _, to in ipairs(peers) do
        if to ~= BT and to.online then
          local f = to.Comms.handlers[k]
          if f then f(name, "GUILD", "bt", unpack(fields)) end
        end
      end
    end }
  BT.Comms.handlers = handlers
  BT.online = true
  assert(loadfile("RaidPoints.lua"))("Blacktide", BT)
  assert(loadfile("RaidLedger.lua"))("Blacktide", BT)
  peers[#peers + 1] = BT
  return BT
end
local function flush() while #queue > 0 do table.remove(queue, 1)() end end

local gm, iron, raider, sneak = new("Gm"), new("Iron", "iron"), new("Raider"), new("Sneak")
local G, R = gm.RaidLedger, gm.RaidPoints
test(R.OfficerMode() and R.View() and R.View().sequence == 0 and #R.View().members == 0, "officers' journal by default, empty to start")
test(G.CanEdit() and iron.RaidLedger.CanEdit() and not raider.RaidLedger.CanEdit(), "officers and Iron Lords edit, raiders don't")

-- raiders from the Guilds of WoW teams: names as the game spells them, team names kept
local ok, n = G.AddRaiders({ { name = "Raider", team = "Raid Team Red" }, { name = "Sneak", team = "Raid Team Red" },
  { name = "Gm", team = "Raid Team Ñandú" } })
test(ok and n == 3, "three raiders added")
local v = R.View()
test(v.sequence == 1 and #v.members == 3 and v.officers, "revision 1 saved")
local red
for _, m in ipairs(v.members) do if m.main == "Raider" then red = m end end
test(red and red.crew == "Raid Team Red" and red.crewToken == "raid-team-red", "team shown by its name, kept as a token")
for _, p in ipairs({ iron, raider, sneak }) do
  local pv = p.RaidPoints.View()
  test(pv and pv.sequence == 1 and #pv.members == 3, p.me .. " received the change by itself")
end
test(not G.AddRaiders({ { name = "Raider", team = "Raid Team Red" } }), "a raider already in the journal isn't added twice")

-- a raid closed by the Iron Lord: one revision, who made it on every row
local function raidLines(id)
  local lines = { "R|" .. id .. "|raid-team-red" }
  for _, m in ipairs(R.View().members) do
    if m.crewToken == "raid-team-red" then lines[#lines + 1] = "A|" .. m.id .. "|present|@" .. wall end
  end
  lines[#lines + 1] = "E"
  return lines
end
local draft = iron.RaidPoints.Draft(1, raidLines("raid-1"))
test(draft and iron.RaidLedger.Commit(draft), "Iron Lord saves a raid")
test(#raider.notices==1 and raider.notices[1].kind=="dadkp" and raider.notices[1].bannerOnly
  and raider.notices[1].text=="5/5","personal balance banner on live raid close")
test(#gm.notices==0 and #iron.notices==0,"no banner for someone else's points")
for _, p in ipairs({ gm, raider, sneak }) do
  local pv = p.RaidPoints.View()
  local h = pv and pv.history[#pv.history]
  test(pv.sequence == 2 and h and h.by == "Iron" and h.delta == 5, p.me .. " sees +5 by Iron")
end

-- a raider can't change Dad KP: their messages are ignored everywhere
sneak.RaidLedger.CanEdit = function() return true end      -- (a modified addon)
sneak.RaidLedger.InScope = function() return true end
local fake = sneak.RaidPoints.Draft(2, raidLines("raid-fake"))
sneak.RaidLedger.Commit(fake)
test(sneak.RaidPoints.View().sequence == 3, "(the modified addon fools only itself)")
for _, p in ipairs({ gm, iron, raider }) do test(p.RaidPoints.View().sequence == 2, p.me .. " ignores a raider's change") end

-- an officer can't sign a change with someone else's name
local function deliver(to, from, seq, text)
  local raw = to.db.raidLedger[guild].raw
  local wire = to.Compression.Pack(text)
  local parts = {}
  for i = 1, #wire, 160 do parts[#parts + 1] = wire:sub(i, i + 159) end
  for i, part in ipairs(parts) do
    to.Comms.handlers.DKA(from, "GUILD", "bt", seq, to.Security.SHA256(raw):sub(1, 16), 1, 1, #text, i, #parts, part)
  end
end
local NL = string.char(10)
local forged = "N|Iron|@" .. wall .. NL .. table.concat(raidLines("raid-f"), NL)
deliver(raider, "Gm", 3, forged)
test(raider.RaidPoints.View().sequence == 2, "a change naming someone else than its sender is refused")
deliver(raider, "Gm", 3, "N|Gm|@" .. wall .. NL .. "R|raid-f|raid-team-red" .. NL .. "E")
test(raider.RaidPoints.View().sequence == 2, "a change the rules refuse (a raid with nobody) is refused")

-- someone who was offline catches up from an officer
raider.online = false
local d3 = gm.RaidPoints.Draft(2, raidLines("raid-2"))
test(d3 and gm.RaidLedger.Commit(d3), "GM saves another raid")
test(raider.RaidPoints.View().sequence == 2, "offline: still on revision 2")
raider.online = true
raider.RaidLedger.Ask(true)
flush()
test(raider.RaidPoints.View().sequence == 3 and raider.RaidPoints.View().history[#raider.RaidPoints.View().history].by == "Gm", "back online: full copy from an officer")
test(#raider.notices==1,"rejected changes and downloads never announce an award")

-- a full copy from a raider is never taken
local fresh = new("Fresh")
fresh.roster.Fresh = { rankIndex = 7, rank = "Warsworn" }
for _, p in ipairs(peers) do p.roster.Fresh = fresh.roster.Fresh end
gm.online, iron.online = false, false
fresh.RaidLedger.Ask(true)
flush()
test(fresh.RaidPoints.View().sequence == 0, "no officer online: no copy (raiders don't serve one)")
gm.online, iron.online = true, true
fresh.RaidLedger.Ask(true)
flush()
test(fresh.RaidPoints.View().sequence == 3, "an officer online: the copy arrives")

-- a different history is never taken over mine
local other = new("Other")
other.roster.Other = { rankIndex = 1, rank = "Officer" }
for _, p in ipairs(peers) do p.roster.Other = other.roster.Other end
other.online = false
local mine = other.RaidLedger.AddRaiders({ { name = "Lonely", team = "Raid Team Red" } })
test(mine and other.RaidPoints.View().sequence == 1, "an officer offline starts another history")
other.online = true
other.RaidLedger.Ask(true)
flush()
test(other.RaidPoints.View().sequence == 1 and other.db.raidLedger[guild].conflict == 3, "a different history: mine stays, conflict noted")
test(gm.RaidPoints.View().sequence == 3, "and nobody takes the other one")

-- manual adjustments: within 0 and the cap, a reason, who made it, everywhere
local function balanceOf(p, main)
  for _, m in ipairs(p.RaidPoints.View().members) do if m.main == main then return m.balance, m.id end end
end
local before, rid = balanceOf(gm, "Raider")
test(iron.RaidLedger.Adjust(rid, 10, "bonus"), "Iron Lord gives 10 Dad KP")
local after = balanceOf(raider, "Raider")
local h = raider.RaidPoints.View().history[#raider.RaidPoints.View().history]
test(after == before + 10 and h.kind == "adjust" and h.reason == "bonus" and h.by == "Iron" and h.delta == 10, "the raider sees +10, why and by whom")
test(iron.RaidLedger.Adjust(rid, -60, "penalty") and balanceOf(gm, "Raider") == 0
  and gm.RaidPoints.View().history[#gm.RaidPoints.View().history].delta == -after, "never below 0: the real change is recorded")
test(gm.RaidLedger.Adjust(rid, 60, "fix") and balanceOf(raider, "Raider") == 40, "never above the phase's cap (40)")
test(#raider.notices==4 and raider.notices[3].text=="-20/0" and raider.notices[4].text=="40/40",
  "balance notices use actual changes after limits")
test(not gm.RaidLedger.Adjust(rid, 5, "made-up") and not gm.RaidLedger.Adjust(rid, 0, "bonus")
  and not gm.RaidLedger.Adjust("nobody", 5, "bonus"), "a made-up reason, zero or an unknown raider is refused")
test(not raider.RaidLedger.Adjust(rid, 5, "bonus"), "a raider can't adjust")
-- a leader acts only on their own team (Iron leads Raid Team Red, Gm is in Raid Team Ñandú)
local gmBefore, gmId = balanceOf(gm, "Gm")
local okOther, why = iron.RaidLedger.Adjust(gmId, 5, "bonus")
test(not okOther and why == "team" and balanceOf(raider, "Raider") ~= nil, "a leader can't adjust another team's member")
local seqBefore = gm.RaidPoints.View().sequence
local okAdd = iron.RaidLedger.AddRaiders({ { name = "Stranger", team = "Raid Team Ñandú" } })
test(not okAdd and gm.RaidPoints.View().sequence == seqBefore, "nor add raiders to another team")
-- a modified addon that tries anyway: everyone else refuses it
iron.RaidLedger.InScope = function() return true end
iron.RaidLedger.Adjust(gmId, 5, "bonus")
test(balanceOf(gm, "Gm") == gmBefore and balanceOf(raider, "Gm") == gmBefore and gm.RaidPoints.View().sequence == seqBefore,
  "another team's change from a leader is refused everywhere")
test(G.TeamsTouched("N|Iron|@1" .. NL .. "P|2", gm.RaidPoints.View()) == nil, "the phase is officers' only")

-- a leader GoW names but no officer approved yet: their changes wait on their own client
do
  local asked = {}
  local RT = raider.RaidTeams
  RT.PotentialTeams = function(n) return n == "Raider" and { ["raid team red"] = "Raid Team Red" } or nil end
  RT.RequestApproval = function(team, n) asked[#asked + 1] = { team, n } end
  local seq0, bal0 = gm.RaidPoints.View().sequence, balanceOf(gm, "Raider")
  test(raider.RaidLedger.PendingSelf() and raider.RaidLedger.CanEdit(), "pending leader: may work on their team")
  local okP, why = raider.RaidLedger.Adjust(rid, -5, "penalty")
  test(okP and why == "pending" and gm.RaidPoints.View().sequence == seq0 and balanceOf(gm, "Raider") == bal0,
    "pending: the guild's journal is untouched")
  test(balanceOf(raider, "Raider") == bal0 - 5 and raider.RaidPoints.View().sequence == seq0 + 1, "pending: the leader sees it on top")
  test(#asked == 1 and asked[1][1] == "Raid Team Red" and asked[1][2] == 1, "the officers are asked, with what waits")
  test(not raider.RaidLedger.Adjust(gmId, 5, "bonus"), "pending: still only their team")
  test(raider.RaidLedger.Adjust(rid, -5, "penalty") and #raider.RaidLedger.Pending().deltas == 2, "a second change waits too")
  -- approved: everyone takes the leader, and what waited goes in on top of the newest journal
  for _, p in ipairs(peers) do
    local T = p.RaidTeams
    T.TeamsLedBy = function(n) return (n == "Iron" or n == "Raider") and { ["raid team red"] = true } or nil end
    T.LeadsAny = function(n) return n == "Iron" or n == "Raider" end
    T.oldIron, T.IsIronLord = T.IsIronLord, function() return T.LeadsAny(p.me) end
  end
  RT.PotentialTeams = function() return nil end
  test(raider.RaidLedger.FlushPending() and not raider.RaidLedger.Pending(), "approved: saved")
  test(gm.RaidPoints.View().sequence == seq0 + 2 and balanceOf(gm, "Raider") == bal0 - 10, "everyone sees the two changes")
  -- rejected: dropped
  RT.TeamsLedBy = function(n) return n == "Iron" and { ["raid team red"] = true } or nil end
  RT.LeadsAny = function(n) return n == "Iron" end
  RT.PotentialTeams = function(n) return n == "Raider" and { ["raid team red"] = "Raid Team Red" } or nil end
  raider.RaidLedger.Adjust(rid, 5, "bonus")
  test(raider.RaidLedger.Pending() and raider.RaidLedger.DropPending() and balanceOf(raider, "Raider") == bal0 - 10
    and gm.RaidPoints.View().sequence == seq0 + 2, "rejected: what waited is dropped")
  test(raider.RaidLedger.WarnRaid() and not raider.RaidLedger.WarnRaid(), "the raid is told once")
  RT.PotentialTeams, RT.RequestApproval = nil, nil
  for _, p in ipairs(peers) do
    p.RaidTeams.TeamsLedBy = function(n) return n == "Iron" and { ["raid team red"] = true } or nil end
    p.RaidTeams.LeadsAny = function(n) return n == "Iron" end
    p.RaidTeams.IsIronLord = p.RaidTeams.oldIron or p.RaidTeams.IsIronLord
  end
end
test(not R.Replay(G.Head(1) .. NL .. "M|a|t|A" .. NL .. "R|r|t" .. NL .. "J|a|+5|bonus|@" .. wall, "guild", 1), "no adjustment in the middle of a raid")

do
  local _, id=balanceOf(gm,"Gm")
  local count=#gm.notices
  test(G.Adjust(id,5,"bonus") and #gm.notices==count+1 and gm.notices[#gm.notices].text=="5/5",
    "local save notifies the affected player too")
end
-- the GM-signed mode leaves the officers' journal alone
gm.Config.raidPointsAuthority = "gm"
test(not gm.RaidPoints.OfficerMode() and not gm.RaidLedger.CanEdit(), "GM-signed mode: no officers' journal")
gm.Config.raidPointsAuthority = "officers"
for i = #peers, 1, -1 do peers[i] = nil end

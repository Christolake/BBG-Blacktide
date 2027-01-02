-- Expelling through the crew tools (the real Ranks.lua): who may be expelled,
-- the clean-up assistant, several /gremove per press of the secure button,
-- and the command helper when this client refuses it.
local noop = function() end
local any = setmetatable({}, { __index = function() return noop end, __call = function() return nil end })
local secure, menus, helper, prints = nil, {}, nil, {}
local function fakeButton()
  local b = { attrs = {}, scripts = {} }
  function b:SetAttribute(k, v) self.attrs[k] = v end
  function b:SetScript(k, f) self.scripts[k] = f end
  function b:HookScript(k, f) self.scripts["hook" .. k] = f end
  function b:RegisterForClicks() end
  return b
end
local proxy = setmetatable({ IsVisible = function() return true end }, { __index = function() return noop end })
local B = setmetatable({
  db = {}, me = "Officer", Links = false,
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, ...) local t = { k }; for _, v in ipairs({ ... }) do t[#t + 1] = tostring(v) end; return table.concat(t, ":") end,
  On = noop, After = noop, Print = function(s) prints[#prints + 1] = s end, RequestRoster = noop,
  GuildName = function() return "Blacktide" end, IsMe = function(n) return n == "Officer" end,
  IsOfficerSelf = function() return true end, OfficerMaxRank = function() return 1 end,
  HasAddon = function() return false end, MemberDays = noop,
  Guild = { RunCommands = function(items) helper = items end },
  roster = {
    Officer = { name = "Officer", rankIndex = 1, level = 60, online = true },
    Vet = { name = "Vet", rankIndex = 2, level = 60, online = false, offHours = 24 * 200 },
    Ghost = { name = "Ghost", rankIndex = 4, level = 8, online = false, offHours = 24 * 95 },
    Alt = { name = "Alt", rankIndex = 4, level = 12, online = false, offHours = 24 * 40 },
    Fresh = { name = "Fresh", rankIndex = 4, level = 5, online = true },
    Boss = { name = "Boss", rankIndex = 0, level = 60, online = false, offHours = 24 * 400 },
  },
  UI = setmetatable({
    RankLabel = function(n) return n end,
    Menu = function(title, items) menus[#menus + 1] = { title = title, items = items } end,
    SecureButton = function(_, _, _, _, configure)
      local b = fakeButton()
      configure(b, proxy)
      secure = b
      return proxy
    end,
  }, { __index = function() return noop end }),
}, { __index = function() return any end })
local old = { GuildControlGetNumRanks, GuildControlGetRankName, InCombatLockdown, GetCVarBool, CanGuildRemove, GetTime }
GuildControlGetNumRanks = function() return 5 end
GuildControlGetRankName = function(i) return ({ "GM", "Officer", "Veteran", "Member", "Initiate" })[i] end
InCombatLockdown = function() return false end
GetCVarBool = function() return false end
CanGuildRemove = function() return true end
GetTime = function() return 100 end
assert(loadfile("Ranks.lua"))("Blacktide", B)
local K = B.Ranks
local function test(ok, label) check(ok, "expel: " .. label) end
local R = K.REMOVE
K.OpenQueue = noop               -- (the window is tested with the rest of the crew UI)

test(K.CanSet(B.roster.Ghost, R), "a member below me can be expelled")
B.ObserverSelf=function() return true end
B.GameCan=function(perm) return perm=="remove" and CanGuildRemove() end
test(K.CanSet(B.roster.Ghost, R) and not K.CanSet(B.roster.Ghost, 3), "membership reviewer can remove but cannot change ranks")
CanGuildRemove=function() return false end
test(not K.CanSet(B.roster.Ghost, R), "membership reviewer needs native removal permission")
CanGuildRemove=function() return true end
B.CouncilObserver=function() return true end
B.ObserverSelf=function() return false end
CanGuildRemove=function() return true end
K.Queue("Ghost",R)
test(#K.queue==0 and not K.CanSet(B.roster.Ghost,R) and not K.CanSet(B.roster.Ghost,3), "Iron Lord cannot queue changes even with game permissions")
B.CouncilObserver,B.GameCan,B.ObserverSelf=nil,nil,nil
test(not K.CanSet(B.roster.Boss, R) and not K.CanSet(B.roster.Officer, R), "never my rank or higher")
B.db.rankRules.Blacktide.protected[2] = true
test(not K.CanSet(B.roster.Vet, R), "never a protected rank")
CanGuildRemove = function() return false end
test(not K.CanSet(B.roster.Ghost, R), "only if my rank can remove members")
CanGuildRemove = function() return true end

-- the assistant: how long offline, what level, what rank
local list = K.PurgeCandidates(30, 20, nil)
test(#list == 2 and list[1].name == "Ghost" and list[2].name == "Alt", "offline 30+ days, level 20 or lower, oldest first")
test(#K.PurgeCandidates(90, nil, nil) == 1, "90+ days: only Ghost (the protected veteran stays)")
test(#K.PurgeCandidates(14, 10, 4) == 1, "level 10 or lower of one rank")
menus = {}
K.PurgeWizard()
test(menus[1].title == "rk_purge_q_off", "first question: how long offline")
menus[1].items[2].onClick()                       -- 30 days
test(menus[2].title == "rk_purge_q_level", "second: what level")
menus[2].items[3].onClick()                       -- level 20 or lower
test(menus[3].title == "rk_purge_q_rank" and #menus[3].items == 3, "third: what rank (never officers or protected)")
menus[3].items[1].onClick()                       -- all ranks
test(menus[4].title:find("rk_purge_confirm", 1, true) and menus[4].title:find(":2", 1, true), "asks before queueing")
menus[4].items[1].onClick()
test(#K.queue == 2 and K.queue[1].to == R, "both in the queue to review")

-- one press runs every /gremove that fits
secure.scripts.PreClick(secure, "LeftButton", false)
test(secure.attrs.macrotext == "/gremove Ghost\n/gremove Alt" and #K.queue == 0, "one press, several expulsions")

-- this client refuses it: the command helper takes over
K.Queue("Ghost", R, "x")
B.db.rankRules.Blacktide.secureBlocked = true
secure.scripts.PreClick(secure, "LeftButton", false)
test(helper and helper[1].cmd == "/gremove Ghost", "refused: copy / paste commands instead")

GuildControlGetNumRanks, GuildControlGetRankName, InCombatLockdown, GetCVarBool, CanGuildRemove, GetTime = unpack(old, 1, 6)

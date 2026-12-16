-- Bounty Board: the "wanted player is near" warning (the real Bounty.lua).
-- It fires when the game shows me the wanted player (target, mouseover, a
-- nameplate appearing, or the combat log where addons may read it), at most
-- once per Config.bounty.warnEvery seconds for the same bounty. Also: a name
-- typed in the wrong case still matches, and the hunter is told what a
-- detected kill still needs.
local noop = function() end
local GLOBALS = { "CreateFrame", "C_Timer", "GetTime", "UnitExists", "UnitIsPlayer", "UnitIsUnit", "UnitName", "UnitGUID",
                  "UnitRace", "UnitClass", "UnitLevel", "UnitSex", "GetGuildInfo", "UnitFactionGroup", "UnitIsDeadOrGhost",
                  "CombatLogGetCurrentEventInfo", "issecretvalue", "CanInspect", "Screenshot", "GetPlayerInfoByGUID" }
local saved = {}
for _, k in ipairs(GLOBALS) do saved[k] = _G[k] end
CreateFrame = function() return setmetatable({}, { __index = function() return noop end }) end
C_Timer = { After = noop, NewTicker = function() return setmetatable({}, { __index = function() return noop end }) end }
GetTime = function() return 0 end
issecretvalue, CanInspect, Screenshot, GetPlayerInfoByGUID = nil, nil, nil, nil

local units = {}
UnitExists = function(u) return units[u] ~= nil end
UnitIsPlayer = function(u) return units[u] ~= nil and not units[u].npc end
UnitIsUnit = function(a, b) return a == b end
UnitName = function(u) return units[u] and units[u].name end
UnitGUID = function(u) return units[u] and ("Player-1-" .. units[u].name) end
UnitRace = function() return "Orc", "Orc", 2 end
UnitClass = function() return "Rogue", "ROGUE" end
UnitLevel = function() return 60 end
UnitSex = function() return 2 end
GetGuildInfo = function() return "Reds", "Grunt" end
UnitFactionGroup = function(u) return u == "player" and "Alliance" or "Horde" end
UnitIsDeadOrGhost = function() return false end
local logLine
CombatLogGetCurrentEventInfo = function() return unpack(logLine or {}) end

local NOW = 1800000000
local prints, near, timers, events = {}, 0, {}, {}
local hinted, hintArgs                        -- (the hint's key, and how many values it was given)
local function short(n) return (tostring(n):gsub("%-[^%s%-]*$", "")) end
local bt
bt = setmetatable({
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,
  db = { bounties = {}, seen = {}, bountyWarn = true, bountyBoard = true, bountyShot = false, bountyAlerts = true },
  roster = { Mate = { rankIndex = 7 } },
  me = "Me",
  Config = { bounty = { sightingEvery = 120, warnEvery = 300 } },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, ...) if k:find("^bounty_claim_next") then hinted, hintArgs = k, select("#", ...) end return k end,
  Now = function() return NOW end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  Short = short,
  UnitFullName = function(u) local n = UnitName(u); return n and short(n) or nil end,
  IsMe = function(n) return n == "Me" end,
  IsOfficerName = function() return false end,
  IsOfficerSelf = function() return false end,
  GuildName = function() return "Blacktide" end,
  Err = function(w, e) print("ERR", w, e) end,
  Print = function(m) prints[#prints + 1] = m end,
  On = function(ev, fn) events[ev] = events[ev] or {}; table.insert(events[ev], fn) end,
  After = function(secs, fn) timers[#timers + 1] = { secs = secs, fn = fn } end,
  Alerts = { Push = noop },
  Network = { ShowsBanners = function() return true end },
  UI = setmetatable({}, { __index = function() return noop end }),
  BountyPay = false, Rivals = false,
}, { __index = function() return noop end })
bt.Comms = { On = noop, Community = noop, Broadcast = noop, fromOwn = true }
assert(loadfile("Security.lua"))("Blacktide", bt)
assert(loadfile("Bounty.lua"))("Blacktide", bt)
local B = bt.Bounty
B.Reindex()                                   -- (the game does it a second after login)
B.OnNear = function() near = near + 1 end

local function fire(ev, ...)
  for _, fn in ipairs(events[ev] or {}) do fn(ev, ...) end
end
local function warned()
  local n = 0
  for _, m in ipairs(prints) do if m == "bounty_nearby" then n = n + 1 end end
  return n
end
local function runTimers()
  local list = timers
  timers = {}
  for _, t in ipairs(list) do t.fn() end
end
-- the hint after my own kill: how many timers of exactly `secs` seconds are
-- waiting, and what running every waiting timer prints
local function waiting(secs)
  local n = 0
  for _, t in ipairs(timers) do if t.secs == secs then n = n + 1 end end
  return n
end
local function hints()
  prints = {}
  hinted, hintArgs = nil, nil
  runTimers()
  local n = 0
  for _, m in ipairs(prints) do
    if m:find("^bounty_claim_next") then n = n + 1 end
  end
  return n, hinted, hintArgs
end

-- a name typed in the wrong case is spelled the way the game spells it
check(B.ProperName("grimgor") == "Grimgor" and B.ProperName("GRIMGOR") == "Grimgor" and B.ProperName("gRIMGOR") == "Grimgor",
  "bounty near: a typed name gets the game's capital letter")
check(B.ProperName("GrimGor") == "Grimgor" and B.ProperName("mcTavish") == "Mctavish" and B.ProperName("McTavish") == "Mctavish",
  "bounty near: mixed case becomes one capital and lower case, as the game spells names")
check(B.ProperName("jaina proudmoore") == "Jaina Proudmoore" and B.ProperName("JAINA pROUDMOORE") == "Jaina Proudmoore",
  "bounty near: both words of a name are capitalized")
check(B.ProperName("Grimgor") == "Grimgor" and B.ProperName("X") == "X" and B.ProperName("x") == "X", "bounty near: a name already right is unchanged")
-- accented Latin letters (two bytes each): \195\137 = E acute, \195\169 = e acute
check(B.ProperName("\195\169lodie") == "\195\137lodie" and B.ProperName("\195\137LODIE") == "\195\137lodie",
  "bounty near: an accented first letter gets its capital")
check(B.ProperName("ren\195\137E") == "Ren\195\169e" and B.ProperName("BJ\195\150RN") == "Bj\195\182rn" and B.ProperName("\195\152RJAN") == "\195\152rjan",
  "bounty near: accented letters after the first become lower case")
check(B.ProperName("\195\128\195\158") == "\195\128\195\190" and B.ProperName("\195\160\195\190") == "\195\128\195\190",
  "bounty near: the first and the last letter of that range")
check(B.ProperName("a\195\151B\195\183") == "A\195\151b\195\183" and B.ProperName("\195\183x") == "\195\183x" and B.ProperName("\195\151X") == "\195\151x",
  "bounty near: the multiplication and division signs are not letters")
check(B.ProperName("\195\159A") == "\195\159a" and B.ProperName("\195\191A") == "\195\191a",
  "bounty near: a letter without a capital in that range stays as typed")
check(B.ProperName("\197\160ARKO") == "\197\160arko" and B.ProperName("\197\161arko") == "\197\161arko"
  and B.ProperName("\230\188\162\229\173\151") == "\230\188\162\229\173\151" and B.ProperName("\208\144\208\189") == "\208\144\208\189",
  "bounty near: any other letter is left as typed")
check(B.ProperName("\195") == "\195" and B.ProperName("a\195") == "A\195" and B.ProperName("\255\128") == "\255\128",
  "bounty near: broken bytes are left as typed")
check(B.ProperName("gr%im(or") == "Gr%im(or" and B.ProperName("%S+") == "%s+" and B.ProperName("[a-z]%1") == "[a-z]%1",
  "bounty near: a typed name is never read as a pattern")
bt.db.seen.LeRoy = { t = NOW }
check(B.ProperName("leroy") == "LeRoy" and B.ProperName("LeRoy") == "LeRoy" and B.ProperName("LEROY") == "LeRoy",
  "bounty near: a player I have seen keeps the spelling I saw")
check(B.ProperName("leroyx") == "Leroyx" and B.ProperName("lero") == "Lero", "bounty near: only the same name in another case")
bt.db.seen.LeRoy = nil
bt.db.seen["\195\137lodie"], bt.db.seen["Gr.m"] = { t = NOW }, { t = NOW }
check(B.ProperName("\195\137LODIE") == "\195\137lodie" and B.ProperName("\195\169lodie") == "\195\137lodie", "bounty near: a seen player with an accent, typed in any case")
check(B.ProperName("grim") == "Grim" and B.ProperName("GR.M") == "Gr.m", "bounty near: a seen name is compared as text, not as a pattern")
bt.db.seen["\195\137lodie"], bt.db.seen["Gr.m"] = nil, nil

-- a guildmate or myself in the wrong case is still refused
local function refused(name) return select(2, B.Save({ target = name, reason = "x", reward = 10000, payer = "Payer", days = 0 })) end
check(refused("mate") == "bounty_err_guild" and refused("MATE") == "bounty_err_guild" and refused("mATE") == "bounty_err_guild"
  and refused("MaTe-Realm") == "bounty_err_guild", "bounty near: a guildmate's name in the wrong case is still refused")
check(refused("me") == "bounty_err_self" and refused("ME") == "bounty_err_self" and refused("mE") == "bounty_err_self",
  "bounty near: my own name in the wrong case is still refused")
bt.roster["\195\137lodie"] = { rankIndex = 7 }
check(refused("\195\169LODIE") == "bounty_err_guild", "bounty near: a guildmate with an accented name too")
bt.roster["\195\137lodie"] = nil
check(refused("  ") == "bounty_err_name" and refused("?") == "bounty_err_name", "bounty near: no name is still refused")
check(next(bt.db.bounties) == nil, "bounty near: (nothing was posted by those)")

local b, err = B.Save({ target = "grimgor", reason = "x", reward = 10000, payer = "Payer", days = 0 })
check(b ~= nil and b.target == "Grimgor", "bounty near: a bounty typed as 'grimgor' is on Grimgor (" .. tostring(err) .. ")")
if b then
  check(B.combatLog == true, "bounty near: the combat log is read where the client allows it")

  -- somebody else, an NPC with that name, a guildmate: nothing
  units.target = { name = "Nobody" }
  fire("PLAYER_TARGET_CHANGED")
  units.target = { name = "Grimgor", npc = true }
  fire("PLAYER_TARGET_CHANGED")
  units.target = { name = "Mate" }
  fire("PLAYER_TARGET_CHANGED")
  check(warned() == 0 and near == 0, "bounty near: other players, NPCs and guildmates never warn")

  -- targeting the wanted player: one chat warning, the minimap hook, a sighting
  units.target = { name = "Grimgor" }
  fire("PLAYER_TARGET_CHANGED")
  check(warned() == 1 and near == 1, "bounty near: targeting the wanted player warns once")
  check(b.seenBy == "Me" and b.seenAt == NOW, "bounty near: and records the sighting")

  -- again right away (mouseover, nameplate): the chat warning waits, the minimap hook does not
  units.mouseover = { name = "Grimgor" }
  fire("UPDATE_MOUSEOVER_UNIT")
  units.nameplate3 = { name = "Grimgor-Realm" }
  fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
  check(warned() == 1 and near == 3, "bounty near: no second chat warning within warnEvery seconds")

  -- five minutes later a nameplate appears (the name with a realm)
  NOW = NOW + 301
  fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
  check(warned() == 2, "bounty near: a nameplate appearing warns again after warnEvery (realm suffix ignored)")

  -- the combat log: the wanted player as source or target of any line
  NOW = NOW + 301
  logLine = { 0, "SPELL_DAMAGE", false, "Player-1-Grimgor", "Grimgor-Realm", 0x548, 0, "Player-1-Other", "Other", 0x548 }
  fire("COMBAT_LOG_EVENT_UNFILTERED")
  check(warned() == 3, "bounty near: the wanted player in the combat log warns")
  NOW = NOW + 301
  logLine = { 0, "SPELL_DAMAGE", false, "Creature-1", "Grimgor", 0xa48, 0, "Player-1-Other", "Other", 0x548 }
  fire("COMBAT_LOG_EVENT_UNFILTERED")
  check(warned() == 3, "bounty near: an NPC of that name in the combat log does not")

  -- the setting off: no chat line (the minimap hook has its own setting, in Main.lua)
  bt.db.bountyWarn = false
  local nearBefore = near
  fire("PLAYER_TARGET_CHANGED")
  check(warned() == 3 and near == nearBefore + 1, "bounty near: 'Warn me' off silences the chat line only")
  bt.db.bountyWarn = true

  -- the whole Bounty Board off: nothing at all
  bt.db.bountyBoard = false
  nearBefore = near
  fire("PLAYER_TARGET_CHANGED")
  fire("COMBAT_LOG_EVENT_UNFILTERED")
  check(warned() == 3 and near == nearBefore, "bounty near: nothing with the Bounty Board switched off")
  bt.db.bountyBoard = true

  -- my own detected kill: a moment later I am told what the reward still needs
  logLine = nil
  prints, timers = {}, {}
  check(B.Claim(b, "Me", "Zone", false, true) == true and b.evidence == "D" and not b.verified, "bounty near: my detected kill is a claim, not yet verified")
  check(B.CLAIM_HINT_AFTER == 8 and waiting(8) == 1, "bounty near: the hint waits 8 seconds (" .. waiting(8) .. " timer)")
  check(#prints == 0, "bounty near: nothing is said at the kill itself")
  local told, key = hints()
  check(b.by == "Me" and told == 1 and key == "bounty_claim_next_officer",
    "bounty near: my kill on my own bounty: a witness or an officer, never 'the poster' (" .. tostring(key) .. ")")
  check(B.ConfirmKill(b.id) == false, "bounty near: (the poster cannot confirm their own kill)")
  check(hints() == 0, "bounty near: and is told once")

  -- a claimed bounty is no longer wanted: no warning
  NOW = NOW + 301
  prints = {}
  fire("PLAYER_TARGET_CHANGED")
  check(warned() == 0, "bounty near: a claimed bounty no longer warns")

  -- verified before the moment passes: nothing to tell
  local b2 = B.Save({ target = "Other", reason = "x", reward = 10000, payer = "Payer", days = 0 })
  prints, timers = {}, {}
  if b2 then
    B.Claim(b2, "Me", "Zone", false, true)
    b2.verified, b2.verifiedBy, b2.evidence = true, "Mate", "V"
    runTimers()
  end
  check(b2 ~= nil and #prints == 0, "bounty near: a kill witnessed right away needs no reminder")

  -- every other way the claim can change during those 8 seconds
  local n = 0
  local function claimed(from, killer)
    n = n + 1
    NOW = NOW + 10
    local x = B.Save({ target = "Target" .. string.char(96 + n), reason = "x", reward = 10000, payer = "Payer", days = 0 })
    if not x then return nil end
    x.from = from
    timers = {}
    B.Claim(x, killer or "Me", "Zone", false, true)
    return x
  end
  local x = claimed()
  check(x ~= nil and waiting(8) == 1 and B.Remove(x.id) == true and hints() == 0, "bounty near: a bounty removed meanwhile: no hint")
  x = claimed()
  local reopenTimers = timers
  NOW = NOW + 1
  check(x ~= nil and B.Reopen(x.id) == true and x.status ~= "slain", "bounty near: (the poster reopens the bounty)")
  timers = reopenTimers
  check(hints() == 0, "bounty near: a bounty reopened meanwhile: no hint")
  if x then
    -- claimed again after the reopening: the first kill's timer says nothing, the second's does
    timers = {}
    NOW = NOW + 5
    B.Claim(x, "Me", "Zone", false, true)
    local second = timers
    timers = reopenTimers
    check(hints() == 0, "bounty near: the hint of a claim that was undone never speaks for a later claim")
    timers = second
    check(hints() == 1, "bounty near: the later claim gets its own hint")
  end
  x = claimed()
  if x then bt.db.bounties[x.id] = nil end
  check(x ~= nil and hints() == 0, "bounty near: a bounty no longer on the board: no hint")
  x = claimed()
  if x then x.slainBy = "Mate" end                     -- (the kill was credited to somebody else meanwhile)
  check(x ~= nil and hints() == 0, "bounty near: a kill that is no longer mine: no hint")
  x = claimed(nil, "Mate")
  check(x ~= nil and waiting(8) == 0 and hints() == 0, "bounty near: a guildmate's kill gives me no hint")
  -- the setting that silences the witness line silences this one
  x = claimed()
  bt.db.bountyAlerts = false
  check(x ~= nil and waiting(8) == 1 and hints() == 0, "bounty near: no hint with bounty chat lines switched off")
  bt.db.bountyAlerts = true
  -- who can confirm: a witness always; for my guild's bounty also an officer,
  -- and the poster unless the kill is the poster's own. Another guild's
  -- bounty: a witness only (its poster's confirmation never reaches me)
  local function hintFor(from, by)
    local y = claimed(from)
    if not y then return "no bounty" end
    y.by = by
    local count, hint, args = hints()
    y.evidence = nil                                   -- (a claim without a detection: the status of the same case)
    local status = B.ClaimLabel(y)
    -- the hint and the status are the same case, and the hint is given the target only
    local same = count == 1 and args == 1 and hint:gsub("^bounty_claim_next", "bounty_unverified") == status
    return same and hint or (tostring(count) .. " " .. tostring(hint) .. " " .. tostring(args) .. " " .. tostring(status))
  end
  key = hintFor(nil, "Mate")
  check(key == "bounty_claim_next", "bounty near: a guildmate's bounty: a witness, the poster or an officer (" .. key .. ")")
  key = hintFor(nil, "Me")
  check(key == "bounty_claim_next_officer", "bounty near: my own bounty: a witness or an officer (" .. key .. ")")
  key = hintFor("Other Guild", "Stranger")
  check(key == "bounty_claim_next_witness", "bounty near: another guild's bounty: a witness only, never its poster or an officer (" .. key .. ")")
  key = hintFor("Other Guild", "Me")
  check(key == "bounty_claim_next_witness", "bounty near: another guild's bounty under my own name: a witness only (" .. key .. ")")
  -- the status of somebody else's kill, as every member reads it
  local function label(from, by, killer, evidence)
    return B.ClaimLabel({ from = from, by = by, slainBy = killer, evidence = evidence, status = "slain" })
  end
  check(label(nil, "Mate", "Hunter") == "bounty_unverified" and label(nil, "Mate", "Mate") == "bounty_unverified_officer"
    and label("Other Guild", "Stranger", "Mate") == "bounty_unverified_witness" and label("Other Guild", "Mate", "Mate") == "bounty_unverified_witness",
    "bounty near: the status names the poster or an officer only for my guild's bounty, the poster only when the kill is not the poster's own")
  check(label(nil, "Mate", "Mate", "D") == "bounty_detected" and label(nil, nil, "Mate") == "bounty_unverified",
    "bounty near: a detected kill keeps its own status; a bounty without a poster reads as any other")
  -- the words themselves, in every language: short statuses, one-sentence hints, and no promise the code does not keep
  do
    local ok, lbt = pcall(function()
      local t = setmetatable({ Config = {} }, { __index = function() return noop end })
      for _, f in ipairs({ "Locale.lua", "Locale_frCA.lua", "Locale_ptBR.lua" }) do assert(loadfile(f))("Blacktide", t) end
      return t
    end)
    local sets = ok and rawget(lbt, "strings") or nil
    check(type(sets) == "table", "bounty near: (the locale tables load: " .. tostring(lbt) .. ")")
    for lang, words in pairs(sets or {}) do
      local a, o, w = words.bounty_unverified, words.bounty_unverified_officer, words.bounty_unverified_witness
      local hint = words.bounty_claim_next
      check(type(a) == "string" and type(o) == "string" and type(w) == "string" and type(hint) == "string",
        "bounty near, " .. lang .. ": every variant has its words")
      check(words.bounty_unverified_poster == nil, "bounty near, " .. lang .. ": no status promises the poster of another guild's bounty")
      if type(a) == "string" and type(o) == "string" and type(w) == "string" and type(hint) == "string" then
        check(a ~= o and a ~= w and o ~= w, "bounty near, " .. lang .. ": three different statuses")
        check(#a <= 64 and #a > #o and #o > #w and a:sub(1, #w) == w and o:sub(1, #w) == w,
          "bounty near, " .. lang .. ": short, and each names the witness first")
        check(not a:find("%%") and not o:find("%%") and not w:find("%%") and not a:find("%.$"), "bounty near, " .. lang .. ": plain labels")
        -- the poster is "the poster" / "el autor" / "l'auteur" / "o autor" here as in the other bounty lines
        local term = ({ en = "the poster", es = "el autor", fr = "l'auteur", pt = "o autor" })[lang]
        check(term ~= nil and a:find(term, 1, true) ~= nil and (words.detail_claim_pending or ""):find(term, 1, true) ~= nil
          and (words.bounty_err_perm or ""):find(term, 1, true) ~= nil, "bounty near, " .. lang .. ": the poster has one name")
        -- the hunter's chat line: one sentence per case, the target its only value,
        -- a witness explained once (the statuses stay short), the same people as the status
        local officer = ({ en = "an officer", es = "un oficial", fr = "un officier", pt = "um oficial" })[lang]
        local author = ({ en = "the poster", es = "el autor", fr = "l'auteur", pt = "autor" })[lang]
        local named = { [""] = { true, true }, _officer = { false, true }, _witness = { false, false } }
        local seen, gloss = {}, nil
        for suffix, who in pairs(named) do
          local h = words["bounty_claim_next" .. suffix]
          local ok = type(h) == "string"
          check(ok, "bounty near, " .. lang .. ": the hint has its words (" .. suffix .. ")")
          if ok then
            check(select(2, h:gsub("%%s", "")) == 1 and select(2, h:gsub("%%", "")) == 1 and h:find("%%s") < h:find(";", 1, true),
              "bounty near, " .. lang .. ": the hint takes the target only (" .. suffix .. ")")
            check(h:find("%.$") ~= nil and not h:sub(1, -2):find("[%.!%?]") and select(2, h:gsub(";", "")) == 1,
              "bounty near, " .. lang .. ": the hint is one sentence (" .. suffix .. ")")
            local g = h:match("%b()")
            check(g ~= nil and select(2, h:gsub("%(", "")) == 1 and (gloss == nil or gloss == g) and g:find("addon", 1, true) ~= nil,
              "bounty near, " .. lang .. ": the hint says what a witness is, in the same words (" .. suffix .. ")")
            gloss = gloss or g
            check(author ~= nil and (h:find(author, 1, true) ~= nil) == who[1] and (h:find(officer, 1, true) ~= nil) == who[2],
              "bounty near, " .. lang .. ": the hint names who the status names (" .. suffix .. ")")
            check(not seen[h], "bounty near, " .. lang .. ": three different hints (" .. suffix .. ")")
            seen[h] = true
          end
        end
        check(not a:find("(", 1, true) and not o:find("(", 1, true) and not w:find("(", 1, true), "bounty near, " .. lang .. ": the statuses explain nothing")
        check(words.bounty_claim_next_poster == nil, "bounty near, " .. lang .. ": no hint promises the poster of another guild's bounty")
      end
    end
  end
end

for _, k in ipairs(GLOBALS) do _G[k] = saved[k] end

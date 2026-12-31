-- Bounty Board: the "wanted player is near" warning (the real Bounty.lua).
-- It fires when the game shows me the wanted player (target, mouseover, a
-- nameplate appearing, or the combat log where addons may read it), at most
-- once per Config.bounty.warnEvery seconds for the same bounty. Also: a name
-- typed in the wrong case still matches, and the hunter is told what a
-- detected kill still needs.
local noop = function() end
local GLOBALS = { "date", "CreateFrame", "C_Timer", "GetTime", "UnitExists", "UnitIsPlayer", "UnitIsUnit", "UnitName", "UnitGUID",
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
local handlers, sent = {}, {}                 -- (what Bounty.lua listens to, and what it sends: kind first)
local officerSelf, linked = false, {}         -- (am I an officer; linked[a] = b: the same player)
local function short(n) return (tostring(n):gsub("%-[^%s%-]*$", "")) end
local bt
bt = setmetatable({
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,
  db = { bounties = {}, seen = {}, bountyWarn = true, bountyBoard = true, bountyShot = false, bountyAlerts = true },
  roster = { Mate = { rankIndex = 7 } },
  me = "Me",
  InGuild = function() return true end,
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
  IsOfficerSelf = function() return officerSelf end,
  GuildName = function() return "Blacktide" end,
  Err = function(w, e) print("ERR", w, e) end,
  Print = function(m) prints[#prints + 1] = m end,
  On = function(ev, fn) events[ev] = events[ev] or {}; table.insert(events[ev], fn) end,
  After = function(secs, fn) timers[#timers + 1] = { secs = secs, fn = fn } end,
  Alerts = { Push = noop },
  Network = { ShowsBanners = function() return true end },
  UI = setmetatable({}, { __index = function() return noop end }),
  BountyPay = false,
  Rivals = { SamePlayer = function(a, b) return linked[a] == b or linked[b] == a end },
}, { __index = function() return noop end })
local function wire(k, ...) sent[#sent + 1] = { k, ... } end
bt.Comms = { On = function(k, fn) handlers[k] = fn end, Community = wire, Broadcast = wire, fromOwn = true }
assert(loadfile("Security.lua"))("Blacktide", bt)
assert(loadfile("Bounty.lua"))("Blacktide", bt)
local B = bt.Bounty
B.LARGE = -1     -- (these checks: the officer path, as for a bounty over 50g)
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
  check(b.by == "Me" and told == 1 and key == "bounty_claim_next_large",
    "bounty near: my kill on my own bounty: an officer, never 'the poster' (" .. tostring(key) .. ")")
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
    b2.verified, b2.verifiedBy, b2.evidence = true, "Mate", "C"
    runTimers()
  end
  check(b2 ~= nil and #prints == 0, "bounty near: a kill confirmed right away needs no reminder")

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
  -- 'Bounty banners (new / claimed)' off silences this line too
  x = claimed()
  bt.db.bountyAlerts = false
  check(x ~= nil and waiting(8) == 1 and hints() == 0, "bounty near: no hint with bounty chat lines switched off")
  bt.db.bountyAlerts = true
  -- who can confirm: for my guild's bounty an officer, and the poster unless
  -- the kill is the poster's own. Another guild's bounty: an officer of my
  -- guild (its poster's confirmation never reaches me). Never a witness.
  local function hintFor(from, by)
    local y = claimed(from)
    if not y then return "no bounty" end
    y.by = by
    local count, hint, args = hints()
    y.evidence = nil                                   -- (a claim without a detection: the status of the same case)
    local status = B.ClaimLabel(y)
    -- the hint and the status are the same case, and the hint is given the target only
    local same = count == 1 and args == 1 and hint:gsub("^bounty_claim_next_large", "bounty_unverified") == status
    return same and hint or (tostring(count) .. " " .. tostring(hint) .. " " .. tostring(args) .. " " .. tostring(status))
  end
  key = hintFor(nil, "Mate")
  check(key == "bounty_claim_next_large", "bounty near: a guildmate's bounty: an officer (" .. key .. ")")
  key = hintFor(nil, "Me")
  check(key == "bounty_claim_next_large", "bounty near: my own bounty: an officer (" .. key .. ")")
  key = hintFor("Other Guild", "Stranger")
  check(key == "bounty_claim_next_large", "bounty near: another guild's bounty: an officer, never its poster (" .. key .. ")")
  key = hintFor("Other Guild", "Me")
  check(key == "bounty_claim_next_large", "bounty near: another guild's bounty under my own name: an officer (" .. key .. ")")
  -- the status of somebody else's kill, as every member reads it
  local function label(from, by, killer, evidence)
    return B.ClaimLabel({ from = from, by = by, slainBy = killer, evidence = evidence, status = "slain" })
  end
  check(label(nil, "Mate", "Hunter") == "bounty_unverified" and label(nil, "Mate", "Mate") == "bounty_unverified"
    and label("Other Guild", "Stranger", "Mate") == "bounty_unverified",
    "bounty near: one status for every unconfirmed kill: an officer")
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
    local GONE = { "bounty_unverified_witness", "bounty_claim_next_witness", "bounty_verified", "bounty_unverified_poster", "bounty_claim_next_poster",
      "bounty_unverified_officer", "bounty_claim_next_officer" }
    local WITNESS = { en = "witness", es = "testig", fr = "t\195\169moin", pt = "testemunh" }
    for lang, words in pairs(sets or {}) do
      local a = words.bounty_unverified
      check(type(a) == "string", "bounty near, " .. lang .. ": the status has its words")
      for _, k in ipairs(GONE) do
        check(words[k] == nil, "bounty near, " .. lang .. ": no words left for a witness or another guild's poster (" .. k .. ")")
      end
      -- nothing a player reads about bounties names a witness (the Rivals lists keep their own word)
      local word, found = WITNESS[lang], nil
      for k, v in pairs(words) do
        if type(v) == "string" and word and (k:find("^bounty") or k:find("^hb_bounty") or k:find("^hb_grudge") or k:find("^detail_") or k:find("^pay_")
          or k:find("^alert_bounty") or k:find("^opt_bounty")) and v:lower():find(word, 1, true) then found = k end
      end
      check(word ~= nil and found == nil, "bounty near, " .. lang .. ": no bounty text names a witness (" .. tostring(found) .. ")")
      if type(a) == "string" then
        check(#a <= 64 and not a:find("%%") and not a:find("%.$") and not a:find("(", 1, true),
          "bounty near, " .. lang .. ": a plain short status that explains nothing")
        -- only an officer confirms: the status and the hint name an officer, never the poster
        local officer = ({ en = "an officer", es = "un oficial", fr = "un officier", pt = "um oficial" })[lang]
        local author = ({ en = "the poster", es = "el autor", fr = "l'auteur", pt = "autor" })[lang]
        check(officer ~= nil and a:find(officer, 1, true) ~= nil and a:find(author, 1, true) == nil,
          "bounty near, " .. lang .. ": the status names an officer, not the poster")
        local h = words.bounty_claim_next
        local ok = type(h) == "string"
        check(ok, "bounty near, " .. lang .. ": the hint has its words")
        if ok then
          check(select(2, h:gsub("%%s", "")) == 1 and select(2, h:gsub("%%", "")) == 1 and h:find("%%s") < h:find(";", 1, true),
            "bounty near, " .. lang .. ": the hint takes the target only")
          check(h:find("%.$") ~= nil and not h:sub(1, -2):find("[%.!%?]") and select(2, h:gsub(";", "")) == 1 and not h:find("(", 1, true),
            "bounty near, " .. lang .. ": the hint is one plain sentence")
          check(h:find(officer, 1, true) ~= nil and h:find(author, 1, true) == nil,
            "bounty near, " .. lang .. ": the hint names an officer, not the poster")
        end
        for _, k in ipairs({ "hb_bountypay_b" }) do
          local t = words[k] or ""
          local both = ({ en = "poster or an officer confirms", es = "la recompensa o un oficial", fr = "auteur ou un officier la confirme", pt = "autor ou um oficial confirma" })[lang]
          check(t ~= "" and t:find(both, 1, true) == nil, "bounty near, " .. lang .. ": the Handbook does not say the poster confirms (" .. k .. ")")
        end
        -- the two ways to "Confirm the kill by X", and the officers' notice: the same values as their neighbours
        local function values(k) return type(words[k]) == "string" and select(2, words[k]:gsub("%%s", "")) or -1 end
        check(values("bounty_confirm_kill") == 1 and not words.bounty_confirm_kill:find("(", 1, true) and values("bounty_confirm_btn") == 0
          and values("bounty_notice_confirm") == 2 and values("bounty_notice_claimed") == 2,
          "bounty near, " .. lang .. ": 'Confirm the kill' and the notice of a kill to confirm have their words")
      end
    end
  end

  -- ---------------------------------------------------------------------
  --  No witnesses: a kill is verified only when the poster or an officer
  --  confirms it by hand (never the hunter).
  -- ---------------------------------------------------------------------
  do
    local function kinds(k)
      local c = 0
      for _, m in ipairs(sent) do if m[1] == k then c = c + 1 end end
      return c
    end
    local function posted(by)
      n = n + 1
      NOW = NOW + 10
      local y = B.Save({ target = "Mark" .. string.char(96 + n), reason = "x", reward = 10000, payer = "Payer", days = 0 })
      if y then y.by = by or y.by end
      return y
    end
    bt.roster.Poster, bt.roster.Mate2 = { rankIndex = 7 }, { rankIndex = 7 }
    check(B.CheckWitness == nil and type(handlers.BV) == "function", "no witness: nothing vouches any more; the old message keeps its place")

    -- a guildmate's kill on a guildmate's bounty, and I see the wanted player die
    local y = posted("Poster")
    prints, timers, sent = {}, {}, {}
    handlers.BK("Mate", "GUILD", "x", y.id, "Mate", "Zone", NOW, "")
    check(y.status == "slain" and y.slainBy == "Mate" and not y.verified, "no witness: (a guildmate's kill arrives as a claim)")
    B.NoteDeath(y.target)
    fire("CHAT_MSG_COMBAT_HONOR_GAIN", y.target .. " dies, honorable kill")
    runTimers(); runTimers()
    check(not y.verified and y.evidence == nil and kinds("BV") == 0 and #sent == 0, "no witness: seeing the death verifies nothing and sends nothing (" .. #sent .. " sent)")
    check(B.ClaimLabel(y) == "bounty_unverified", "no witness: the kill waits for an officer")
    -- an older client's vouch: nothing changes, nothing is said
    prints = {}
    handlers.BV("Mate2", "GUILD", "x", y.id, NOW, "Mate")
    handlers.BV("Poster", "GUILD", "x", y.id, NOW, "Mate")
    handlers.BV("Mate2", "GUILD", "x")
    check(not y.verified and y.evidence == nil and #prints == 0 and #sent == 0, "no witness: a received vouch does not verify, prints nothing, sends nothing")
    -- a member who is neither the poster nor an officer cannot confirm
    check(B.CanConfirmKill(y) == false and B.ConfirmKill(y.id) == false and not y.verified, "confirm: not a member who is not an officer")
    -- an officer confirms: verified, and says so with evidence C
    officerSelf = true
    check(B.CanConfirmKill(y) == true and B.ConfirmKill(y.id) == true and y.verified == true and y.verifiedBy == "Me" and y.evidence == "C",
      "confirm: an officer confirms a guildmate's kill")
    check(#sent > 0 and kinds("B3") == #sent and sent[1][10] == "Me" and sent[1][11] == "C" and B.ClaimLabel(y) == "detail_confirmed",
      "confirm: the confirmation is sent as a confirmation by hand")
    check(B.CanConfirmKill(y) == false and B.ConfirmKill(y.id) == false, "confirm: a verified kill is not confirmed twice")
    officerSelf = false

    -- the poster confirms someone else's kill on the poster's own bounty
    y = posted()
    handlers.BK("Mate", "GUILD", "x", y.id, "Mate", "Zone", NOW, "D")
    check(y.by == "Me" and y.evidence == "D" and not y.verified and B.ClaimLabel(y) == "bounty_detected", "confirm: (a guildmate's detected kill on my bounty)")
    check(B.CanConfirmKill(y) == false and B.ConfirmKill(y.id) == false and not y.verified and y.evidence == "D",
      "confirm: the poster, not an officer, cannot confirm a kill on their own bounty")
    -- nor does the poster's word verify it: marking it slain by hand, or a "verified" the poster sends
    do
      local z = posted()
      check(B.MarkSlain(z.id, "Mate") == true and z.status == "slain" and not z.verified and z.evidence == nil,
        "confirm: a kill the poster marks by hand is recorded, not verified")
      z = posted("Poster")
      handlers.BK("Mate", "GUILD", "x", z.id, "Mate", "Zone", NOW, "D")
      handlers.B3("Poster", "GUILD", "x", z.id, "slain", "Mate", NOW, "Zone", "", 0, "", "Poster", "C")
      handlers.B3("Poster", "GUILD", "x", z.id, "slain", "Mate", NOW, "Zone", "", 0, "", "Poster", "")
      check(not z.verified, "confirm: a confirmation the poster sends is not believed")
    end
    officerSelf = true
    check(B.ConfirmKill(y.id) == true and y.verified and y.evidence == "C", "confirm: an officer who posted it confirms someone else's kill")
    officerSelf = false

    -- never my own kill: not as the poster, not as an officer, not through a linked character
    y = posted()
    timers = {}
    B.Claim(y, "Me", "Zone", false, true)
    officerSelf = true
    check(B.CanConfirmKill(y) == false and B.ConfirmKill(y.id) == false and not y.verified, "confirm: my own kill, never - poster and officer alike")
    y = posted("Poster")
    handlers.BK("Mate", "GUILD", "x", y.id, "Mate", "Zone", NOW, "D")
    linked.Me = "Mate"
    check(B.CanConfirmKill(y) == false and B.ConfirmKill(y.id) == false and not y.verified, "confirm: nor a kill by a linked character of mine")
    linked.Me = nil
    check(B.ConfirmKill(y.id) == true, "confirm: (the same kill, once the two are not the same player)")
    officerSelf = false

    -- another guild's bounty (a saved record): an officer of MY guild confirms it for my guild's board
    y = posted("Stranger")
    y.from = "Other Guild"
    handlers.BK("Mate", "GUILD", "x", y.id, "Mate", "Zone", NOW, "")
    check(y.status == "slain" and B.ClaimLabel(y) == "bounty_unverified", "confirm, another guild's bounty: (a guildmate's kill waits for an officer)")
    check(B.CanConfirmKill(y) == false and B.ConfirmKill(y.id) == false, "confirm, another guild's bounty: not a member")
    officerSelf = true
    check(B.CanManage(y) == false and B.CanConfirmKill(y) == true and B.ConfirmKill(y.id) == true and y.evidence == "C",
      "confirm, another guild's bounty: an officer of my guild confirms it, without managing the bounty")
    y = posted("Stranger")
    y.from = "Other Guild"
    timers = {}
    B.Claim(y, "Me", "Zone", false, true)
    check(B.ConfirmKill(y.id) == false and not y.verified, "confirm, another guild's bounty: never my own kill, officer or not")
    officerSelf = false

    -- a kill an older version saved as verified by a witness stays verified
    y = posted("Poster")
    y.status, y.slainBy, y.slainAt, y.verified, y.verifiedBy, y.evidence = "slain", "Mate", NOW, true, "Mate2", "V"
    handlers.B3("Mate", "GUILD", "x", y.id, "slain", "Mate", NOW, "Zone", "", 0, "", "", "D")
    handlers.B3("Poster", "GUILD", "x", y.id, "slain", "Mate", NOW, "Zone", "", 0, "", "", "")
    check(y.verified == true and y.verifiedBy == "Mate2" and y.evidence == "V" and B.ClaimLabel(y) == "detail_verified",
      "saved: a kill saved as witnessed stays verified, whatever arrives later")
    check(B.AwaitingLabel(y) == "bounty_unverified" and select(2, pcall(B.ConfirmKill, y.id)) == false, "saved: and needs no confirmation")
  end
end

do
  local clock, shots, dead, guild = 100, 0, false, false
  GetTime = function() return clock end
  date = function() return "12:00" end
  UnitIsDeadOrGhost = function(u) return u=="target" and dead end
  Screenshot = function() shots=shots+1 end
  bt.InGuild = function() return guild end
  bt.Identity = function(g) return "world:"..(g or "guild") end
  bt.RealOfficerSelf = function() return officerSelf end
  bt.IsOfficerName = function(n) return n=="Officer" end
  bt.WhisperTarget = function(n) return n end
  bt.IsMe = function(n) return n==bt.me end
  bt.me="Alt"
  bt.roster={Mate={},Officer={online=true}}
  local b={id="case",target="Wanted",by="Poster",posted=NOW-10,r1=NOW-10,boardGuild=bt.Identity(),reward=1}
  bt.db.bounties={case=b}
  bt.db.bountyShot=true
  B.Reindex()
  units.target={name="Wanted"}
  timers={}
  fire("UNIT_HEALTH","target")
  fire("PLAYER_UNGHOST")
  dead=true
  B.NoteDeath("Wanted")
  clock=clock+4
  fire("UNIT_HEALTH","target")
  runTimers()
  check(shots==0,"rez clears sightings and blocks immediate screenshots")
  B.NoteDeath("Wanted")
  fire("PLAYER_LEAVING_WORLD")
  fire("PLAYER_ENTERING_WORLD")
  clock=clock+4
  runTimers()
  check(shots==0,"loading cancels delayed screenshot")
  for _,event in ipairs({"PLAYER_DEAD","PLAYER_ALIVE","PLAYER_UNGHOST"}) do
    B.NoteDeath("Wanted")
    fire(event)
    runTimers()
    check(shots==0,event.." cancels a pending picture even before the player flag changes")
    clock=clock+4
  end
  local aliveCheck=UnitIsDeadOrGhost
  B.NoteDeath("Wanted")
  UnitIsDeadOrGhost=function() return nil end
  runTimers()
  check(shots==0,"unknown player state at capture time cancels the picture")
  UnitIsDeadOrGhost=aliveCheck
  B.NoteDeath("Wanted")
  b.status,b.slainAt="slain",NOW-10
  runTimers()
  check(shots==0,"an older kill discovered during the delay cannot trigger a picture")
  b.status,b.slainAt=nil,nil
  dead=false
  fire("UNIT_HEALTH","target")
  dead=true
  fire("UNIT_HEALTH","target")
  prints={}
  for _,t in ipairs(timers) do if t.secs==.15 then t.fn() end end
  check(shots==1 and #prints==0,"fresh death requests a picture without announcing success")
  fire("SCREENSHOT_FAILED")
  fire("SCREENSHOT_SUCCEEDED")
  check(#prints==0,"failed picture never announced")
  timers={}
  NOW=NOW+125
  B.NoteDeath("Wanted")
  timers[1].fn()
  fire("SCREENSHOT_SUCCEEDED")
  fire("SCREENSHOT_SUCCEEDED")
  check(shots==2 and #prints==1 and prints[1]=="bounty_shot_taken","saved picture announced once")

  assert(loadfile("AltClaims.lua"))("Blacktide",bt)
  local A,items,packet=bt.AltClaims
  bt.UI.Menu=function(_,rows) items=rows end
  bt.Comms.Whisper=function(...) packet={...} end
  sent={}
  b.boardGuild="elsewhere:guild"
  B.KillDetected("Wanted")
  check(not bt.db.altReports and B.IsActive(b),"different world ignored")
  guild=true
  b.boardGuild="world:other"
  B.KillDetected("Wanted")
  check(B.IsActive(b) and #sent==0,"another guild cannot close the original board")
  bt.db.altReports={}
  guild=false
  b.boardGuild=bt.Identity()
  B.KillDetected("Wanted")
  local r=bt.db.altReports.case
  check(r and r.alt=="Alt" and B.IsActive(b) and #sent==0,"outside kill stays private")
  guild,bt.me,officerSelf=true,"Mate",false
  A.Open()
  items[1].onClick()
  items[1].onClick()
  check(packet[1]=="Officer" and packet[2]=="BAC" and A.CanSend("Officer",b.id,b.r1,NOW),"member selects officer")
  bt.roster.Officer.online=false
  check(not A.CanSend("Officer",b.id,b.r1,NOW),"queue stops if officer goes offline")
  bt.roster.Officer.online=true
  bt.db.altReports={}
  bt.me,officerSelf="Officer",true
  items=nil
  handlers.BAC("Mate","GUILD","x",unpack(packet,3))
  handlers.BAC("Mate","WHISPER","x",b.id,b.r1-1,NOW,b.target,"Alt","Zone")
  linked.Mate="Officer"
  handlers.BAC("Mate","WHISPER","x",unpack(packet,3))
  linked.Mate=nil
  A.Open()
  check(not items and B.IsActive(b),"ignore public, outdated and self reviews")
  handlers.BAC("Mate","WHISPER","x",unpack(packet,3))
  A.Open()
  items[1].onClick()
  officerSelf=false
  items[1].onClick()
  check(B.IsActive(b),"authority rechecked on confirmation")
  officerSelf=true
  items[1].onClick()
  check(b.verified and b.verifiedBy=="Officer" and b.slainBy=="Mate" and b.evidence=="C","officer credits submitting member")
end

for _, k in ipairs(GLOBALS) do _G[k] = saved[k] end

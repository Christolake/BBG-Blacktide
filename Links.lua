local ADDON, BT = ...

-- ============================================================================
--  Main and alt links (1.3): the addon knows which characters belong to the
--  same player, without officers keeping a list by hand.
--
--  1. AUTOMATIC: the saved data is shared by every character of the game
--     account, so each character that logs in writes itself down there
--     (BT.db.account.chars). Only characters in a guild of the company are
--     ever told to others (a character elsewhere is nobody's business here).
--  2. The member PICKS their main once (default: their highest-ranked
--     character in the main guild, Blacktide).
--  3. Each character ANNOUNCES its claim: "my main is M, my characters are
--     A, B, C" (LK), on its guild channel and, in a company, on the Armada
--     channel. The sender's name is the one the game vouches for.
--  4. TWO-WAY: A and B are linked only when A's claim names B AND B's claim
--     names A - each said by that character itself. Nobody can claim to be
--     someone else's alt. The main is the one the main's own claim names.
--  5. Characters seldom online: officers keep the claims they heard and pass
--     them on (members accept them only from officers: of their guild by the
--     roster; between officers of the two guilds, the signed officer list).
--  6. FALLBACK: "alt of X" written in a guild note (by officers, for players
--     without the addon) shows as an UNCONFIRMED link.
--  7. NO HIDDEN ALTS: there is no option to hide or unlink a character. The
--     unlinked list (officers) shows every character of the alt guild with
--     no assigned or noted main; Remind prepares a whisper. Nobody is removed,
--     demoted or restricted for being unlinked.
--
--  Wire (names are "Name-Realm"):
--    LK   rev part total main names        (guild + Armada channel; the character itself)
--    LKQ  since                            (guild) "claims newer than this, please"
--    LKR  claims                           (guild from an officer / whisper between officers)
--         claims: "who>rev>main>A/B/C;..."
-- ============================================================================
local Lk = {}
BT.Links = Lk
local L = BT.L
local UI = BT.UI
local C = UI.colors
local Sec = BT.Security

local PAYLOAD = 190
local MAX_CLAIMS = 3000
local MAX_NAMES = 50                 -- characters in one claim (a whole account on a realm)
local MAX_PARTS = 8                  -- messages one claim may take (LK, and each LKR claim)
local KEEP = 400 * 86400             -- a claim nobody repeated for this long is dropped

-- Every name inside Links is "Name-Realm" (Officers.Full); lookups use it lower-cased.
local function full(name) return BT.Officers.Full(name) end
local function key(name) local f = full(name); return f and f:lower() end
Lk.Full = full

-- ---------------------------------------------------------------------------
--  My account's characters
-- ---------------------------------------------------------------------------
local function account()
  BT.db.account = BT.db.account or { chars = {} }
  BT.db.account.chars = BT.db.account.chars or {}
  -- characters of ANOTHER game account, linked by a live two-way confirmation
  -- (Lk.RequestLink): { [Name-Realm] = { name, guild, class, level, t } }
  BT.db.account.linked = type(BT.db.account.linked) == "table" and BT.db.account.linked or {}
  return BT.db.account
end

local function inCompany(g) return g and BT.CompanyOf(g) ~= nil end

-- the alt guild of the company (Config: altGuild); the main must be in another
-- guild of the company (Blacktide)
local function isAltGuild(g)
  local cfg = g and BT.GuildCfgByName(g)
  return cfg ~= nil and cfg.altGuild == true
end
Lk.IsAltGuild = isAltGuild
local function mainGuild(g) return inCompany(g) and not isAltGuild(g) end

-- My full name: UnitName("player") may give only the first name ("Lakynn");
-- the roster / GUID give the whole one ("Lakynn Timesong"): the longest wins.
local function myFullName()
  local best = BT.me
  local u = BT.UnitFullName and BT.UnitFullName("player")
  if type(u) == "string" and (not best or #u > #best) then best = u end
  return full(best or UnitName("player"))
end
Lk.MyFullName = myFullName

-- Each character is one entry, known by its GUID: an older entry of the same
-- character (written under its first name only) is replaced, and my main
-- follows it.
local function recordMe()
  local me = myFullName()
  if not me then return end
  local guid = UnitGUID and UnitGUID("player")
  local g, rankName, rankIndex = GetGuildInfo("player")
  local _, class = UnitClass("player")
  local a = account()
  local first = me:match("^(%S+)")
  local realm = me:match("(%-.+)$") or ""
  local shortKey = first and (first .. realm):lower()
  for k, c in pairs(a.chars) do
    local squeezed = k:gsub("%s", ""):lower() == me:gsub("%s", ""):lower()       -- (written without its space by earlier test builds)
    if k ~= me and ((guid and c.guid == guid) or (not c.guid and (squeezed or (k:lower() == shortKey and shortKey ~= me:lower())))) then
      a.chars[k] = nil
      if a.main == k then a.main = me end
    end
  end
  local old = a.chars[me] or {}
  a.chars[me] = { name = me, guid = guid, guild = g, rank = rankName, rankIndex = rankIndex, class = class or old.class,
                  level = UnitLevel and UnitLevel("player") or old.level, t = BT.Now() }
end
Lk.RecordMe = recordMe                 -- (tests)

-- my characters that others may know about (company guilds only), sorted
function Lk.MyChars()
  local out = {}
  for _, c in pairs(account().chars) do
    if inCompany(c.guild) then out[#out + 1] = c end
  end
  for _, c in pairs(account().linked) do
    if inCompany(c.guild) and not account().chars[c.name] then c.linked = true; out[#out + 1] = c end
  end
  table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
  return out
end

-- default main: highest rank in the main guild (lowest index), then level
local function defaultMain()
  local best
  for _, c in ipairs(Lk.MyChars()) do
    if mainGuild(c.guild) then
      if not best or (c.rankIndex or 99) < (best.rankIndex or 99)
         or ((c.rankIndex or 99) == (best.rankIndex or 99) and (c.level or 0) > (best.level or 0)) then
        best = c
      end
    end
  end
  return best and best.name or nil
end

-- my main: my choice while it is a character of the main guild, else the default
function Lk.MyMain()
  local a = account()
  local c = a.main and (a.chars[a.main] or a.linked[a.main])
  if c and mainGuild(c.guild) then return a.main, true end
  return defaultMain(), false
end

function Lk.ChosenMain()
  local name, chosen = Lk.MyMain()
  if chosen then return account().chars[name] end
end

-- ---------------------------------------------------------------------------
--  Claims: BT.db.linkClaims[lower Name-Realm] =
--    { who, rev, guild, main, names = {...}, t, by }
--  guild: the guild the claim came from, as this client saw it (my roster /
--  the Armada channel). by: the officer who passed it on; nil = heard from
--  the character itself (DIRECT).
-- ---------------------------------------------------------------------------
local function claims()
  BT.db.linkClaims = BT.db.linkClaims or {}
  return BT.db.linkClaims
end

local cache                         -- confirmed groups, rebuilt when claims change
local listeners = {}
function Lk.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed()
  cache = nil
  if Lk.Refresh then Lk.Refresh() end
  for _, fn in ipairs(listeners) do pcall(fn) end
end

local function validNames(list)
  if type(list) ~= "table" or #list == 0 or #list > MAX_NAMES then return nil end
  local out, seen = {}, {}
  for _, n in ipairs(list) do
    local f = full(n)
    if not f then return nil end
    if not seen[f:lower()] then seen[f:lower()] = true; out[#out + 1] = f end
  end
  return out
end

-- the guild of a character as I know it: my guild's roster (the game), or
-- the other ship's roster as its signed officers passed it (Crew.lua); nil
-- when it is on neither
local function guildByRoster(who)
  local s = BT.Short(who)
  if BT.roster[s] then return BT.GuildName() end
  for _, g in ipairs(BT.Crew and BT.Crew.SisterGuilds and BT.Crew.SisterGuilds() or {}) do
    if BT.Fleet and BT.Fleet.Member(g, s) then return g end
  end
  return nil
end

-- over the cap: claims passed on by officers go first (oldest first), so a
-- flood of them never pushes out what characters said themselves
local function capClaims(c)
  local list = {}
  for k, v in pairs(c) do list[#list + 1] = { k = k, relayed = v.by ~= nil, t = tonumber(v.t) or 0 } end
  local max = Lk.maxClaims or MAX_CLAIMS               -- (tests set a small one)
  if #list <= max then return end
  table.sort(list, function(a, b)
    if a.relayed ~= b.relayed then return a.relayed end
    return a.t < b.t
  end)
  for i = 1, #list - max do c[list[i].k] = nil end
end

-- store a claim. The character's own word (by = nil) is never replaced by a
-- claim passed on by an officer, whatever its rev; between two of the same
-- kind the newest rev wins. A claim passed on gets its guild from MY
-- rosters, never from the message.
local function store(who, rev, guild, main, names, by)
  who, main = full(who), full(main)
  names = validNames(names)
  rev = tonumber(rev)
  if not who or not main or not names or not rev or rev > BT.Now() + 300 then return false end
  if by then guild = guildByRoster(who) end
  if type(guild) ~= "string" or not inCompany(guild) then return false end
  local hasSelf, hasMain = false, false
  for _, n in ipairs(names) do
    if n:lower() == who:lower() then hasSelf = true end
    if n:lower() == main:lower() then hasMain = true end
  end
  if not hasSelf or not hasMain then return false end
  local c = claims()
  local old = c[who:lower()]
  if old then
    if by and not old.by then return false end                  -- (the character's own word stays)
    if (by ~= nil) == (old.by ~= nil) and old.rev >= rev then return false end
  end
  c[who:lower()] = { who = who, rev = rev, guild = guild, main = main, names = names, t = BT.Now(), by = by }
  capClaims(c)
  changed()
  return true
end
Lk.Store = store                       -- (tests)

-- claims nobody repeated for KEEP are dropped (a deleted or long-gone character)
local function prune()
  local now, c = BT.Now(), claims()
  for k, v in pairs(c) do
    if type(v) ~= "table" or (v.rev or 0) < now - KEEP then c[k] = nil end
  end
  cache = nil
end
Lk.Prune = prune                       -- (tests)

-- ---------------------------------------------------------------------------
--  Confirmed links
--  A and B are linked only when A's claim names B AND B's claim names A.
--  The main: the newest claim of the group that names, as main, a member of
--  the group whose OWN claim came from the main guild (Blacktide). A change of
--  main is the player's own choice inside an already two-way group: it can
--  never add a character to it.
-- ---------------------------------------------------------------------------
local function says(a, b)              -- does a's claim name b?
  local c = claims()[a]
  if not c then return false end
  for _, n in ipairs(c.names) do if n:lower() == b then return true end end
  return false
end

local function build()
  local groupOf = {}
  local mainGuilds={}
  for k in pairs(claims()) do
    if not groupOf[k] then
      local members, queue, seen = {}, { k }, { [k] = true }
      while #queue > 0 do
        local x = table.remove(queue)
        members[#members + 1] = x
        local cx = claims()[x]
        for _, n in ipairs(cx and cx.names or {}) do
          local y = n:lower()
          if not seen[y] and claims()[y] and says(y, x) and says(x, y) then
            seen[y] = true
            queue[#queue + 1] = y
          end
        end
      end
      local g = { members = {}, direct = true, oldest = math.huge, via = {} }
      for _, x in ipairs(members) do
        local cx = claims()[x]
        g.members[#g.members + 1] = cx.who
        groupOf[x] = g
        if cx.by then g.direct = false; g.via[cx.by] = true end
        if cx.rev < g.oldest then g.oldest = cx.rev end
      end
      -- the main: newest choice first, only a member whose claim came from the main guild
      local byRev = {}
      for _, x in ipairs(members) do byRev[#byRev + 1] = claims()[x] end
      table.sort(byRev, function(a, b) return a.rev > b.rev end)
      for _, cx in ipairs(byRev) do
        local m = cx.main:lower()
        local cm = claims()[m]
        if groupOf[m] == g and cm and cm.guild then
          if mainGuilds[cm.guild]==nil then mainGuilds[cm.guild]=not not mainGuild(cm.guild) end
          if mainGuilds[cm.guild] then g.main = cm.who break end
        end
      end
      table.sort(g.members, function(a, b) return a:lower() < b:lower() end)
    end
  end
  return groupOf
end

local function groups()
  if not cache then cache = build() end
  return cache
end

-- "alt of X" in a guild note (my guild's roster only): unconfirmed
local NOTE_PATTERNS = { "^[Mm][Aa][Ii][Nn]%s*[:=]%s*([^,;%.%)]+)",
                        "[Aa][Ll][Tt]%s+[Oo][Ff]%s+([^,;%.%)]+)", "[Aa][Ll][Tt]%s+[Dd][Ee]%s+([^,;%.%)]+)",
                        "[Aa][Ll][Tt]%s*:%s*([^,;%.%)]+)", "([^,;%.%(]+)'s%s+[Aa][Ll][Tt]" }   -- (names may have a space)
-- The company's own habit: the note IS the main's name, "Lakhae" or
-- "Lakhae Sunblight" (character name first, maybe a roleplay surname): one
-- to three capitalized words of letters, nothing else.
local function isNameNote(note)
  local words = 0
  for w in note:gmatch("%S+") do
    words = words + 1
    if words > 3 or not w:match("^[%a\128-\255][%a\128-\255'%-]*$") then return false end
    if not (w:match("^%u") or w:byte(1) >= 192) then return false end      -- (every word capitalized: a name)
  end
  return words >= 1
end

-- returns the main (Name-Realm) and the note as written
local function noteMain(name)
  local short = BT.Short(name)
  local r = BT.roster[short]
  if not r then return nil end
  for _, note in ipairs({ r.note or "", r.onote or "" }) do
    note = BT.Trim(note)
    for _, p in ipairs(NOTE_PATTERNS) do
      local m = note:match(p)
      m = m and BT.Trim(m)
      if m and m ~= "" and m:lower() ~= short:lower() then return full(m), note end
    end
    -- (names here may have a space: the whole note is the main's name)
    if note ~= "" and #note <= 40 and isNameNote(note) and note:lower() ~= short:lower() then
      return full(note), note
    end
  end
end
Lk.NoteMain = noteMain                 -- (tests)

-- ---------------------------------------------------------------------------
--  The API the rest of the addon uses (crew list, chat, officer tools)
-- ---------------------------------------------------------------------------
-- The main of a character: main (Name-Realm), status, direct
--   "main"       this character is the main of a confirmed group
--   "confirmed"  a confirmed alt of main
--   "nomain"     linked two-way, but no character of the group is a main in
--                Blacktide (main = nil): counts as "no confirmed main"
--   "note"       only a guild note says so (unconfirmed)
--   nil          not linked
-- direct: every claim of the group was heard from the characters themselves
-- (false: some came through an officer)
function Lk.MainOf(name)
  local k = key(name)
  if not k then return nil end
  local g = groups()[k]
  if g and #g.members > 1 then
    if not g.main then
      local n = noteMain(name)
      if n then return n, "note" end
      return nil, "nomain", g.direct
    end
    if g.main:lower() == k then return g.main, "main", g.direct end
    return g.main, "confirmed", g.direct
  end
  local n = noteMain(name)
  if n then return n, "note" end
  return nil
end

-- Everything known about a player: { main, members (main first), status,
-- direct, via = { officer names }, since = days since the oldest claim of the
-- group was made } or nil
function Lk.Player(name)
  local k = key(name)
  local g = k and groups()[k]
  if not g or #g.members < 2 then return nil end
  local members = {}
  if g.main then members[1] = g.main end
  for _, m in ipairs(g.members) do if m ~= g.main then members[#members + 1] = m end end
  local via = {}
  for v in pairs(g.via) do via[#via + 1] = v end
  table.sort(via)
  local _, status = Lk.MainOf(name)
  return { main = g.main, members = members, status = status, direct = g.direct, via = via,
           since = math.max(0, math.floor((BT.Now() - g.oldest) / 86400)) }
end

-- the confirmed characters of a player (main first), or nil
function Lk.Group(name)
  local p = Lk.Player(name)
  return p and p.members or nil
end

-- every confirmed group once: { main = Name-Realm or nil, members = {...} }
function Lk.Players()
  local out, seen = {}, {}
  for _, g in pairs(groups()) do
    if not seen[g] and #g.members > 1 then
      seen[g] = true
      out[#out + 1] = Lk.Player(g.main or g.members[1])
    end
  end
  return out
end

-- ---------------------------------------------------------------------------
--  The main guild's roster AS MY OWN CHARACTERS SAW IT (Departures, rank by
--  main). The saved data is shared by all my characters, so an officer of
--  The Tide Rises holds Blacktide's roster as their Blacktide character last
--  read it from the game - server data, read on this computer, never a
--  message. As fresh as that character's last login there.
--  BT.db.mainRoster[lower guild] = { guild, t, members = { [lower name] =
--    { name, rank, rankIndex, seen } } }   (seen = the last read it was in)
-- ---------------------------------------------------------------------------
local KEEP_LEFT = 180 * 86400
local snapPending = false
local function snapshotMainGuild()
  local g = BT.GuildName()
  if not g or not mainGuild(g) or not BT.db then return end
  local n = BT.rosterCount or 0
  if n == 0 or not next(BT.roster) then return end
  BT.db.mainRoster = BT.db.mainRoster or {}
  local r = BT.db.mainRoster[g:lower()] or { guild = g, members = {} }
  -- (a roster still loading would make half the guild "leave": wait for a whole one)
  if r.n and n < r.n * 0.8 and r.n - n > 5 then return end
  local now = BT.Now()
  local canonical=BT.Officers.RosterNormalizer and BT.Officers.RosterNormalizer() or full
  for short, m in pairs(BT.roster) do
    local f = canonical(m.full or short)
    if f then r.members[f:lower()] = { name = f, rank = m.rank, rankIndex = m.rankIndex, seen = now } end
  end
  for k, e in pairs(r.members) do
    if now - (e.seen or 0) > KEEP_LEFT then r.members[k] = nil end
  end
  r.guild, r.t, r.n = g, now, n
  BT.db.mainRoster[g:lower()] = r
  -- Keep only the character actually observed on this account. Never
  -- insert this evidence into crewRoster or forward it as an officer report.
  if BT.SameGuild(BT.rosterGuild,g) and BT.roster[BT.me] and type(BT.Identity)=="function" then
    local id=BT.Identity(g)
    local count=0
    for _ in pairs(BT.roster) do count=count+1 end
    if id and not id:find("?",1,true) and count==n and (not GetNumGuildMembers or GetNumGuildMembers()==n) then
      local state=type(BT.Trust)=="table" and BT.Trust.Enabled() and BT.Trust.Status()
      if not state or state.active then
        BT.db.localChatMain={id=id,who=key(BT.roster[BT.me].full or BT.me),at=now,policy=state and state.version or 0}
      end
    end
  end
end
Lk.SnapshotMainGuild = snapshotMainGuild      -- (tests)

-- A character of the main guild, as my characters last saw it:
-- { present, seen, rank, rankIndex, readAt, guild } or nil (never seen there)
function Lk.MainStatus(name)
  local k = key(name)
  if not k or not BT.db or not BT.db.mainRoster then return nil end
  for _, r in pairs(BT.db.mainRoster) do
    local e = r.members and r.members[k]
    if e then
      return { present = (e.seen or 0) >= (r.t or 0) - 60, seen = e.seen, rank = e.rank, rankIndex = e.rankIndex,
               readAt = r.t, guild = r.guild }
    end
  end
  return nil
end

-- DEPARTURES: this character's main (confirmed, or by guild note) is no
-- longer in the main guild. A flag, never an action.
-- -> { main, lastSeen, confirmed, readAt } or nil
function Lk.Departed(name)
  local main, status = Lk.MainOf(name)
  if not main or (status ~= "confirmed" and status ~= "note") then return nil end
  local st = Lk.MainStatus(main)
  if not st or st.present then return nil end
  return { main = main, lastSeen = st.seen, confirmed = status == "confirmed", readAt = st.readAt }
end

-- every character of my guild (the alt guild) whose main left the main guild
function Lk.Departures()
  local out = {}
  if not isAltGuild(BT.GuildName()) then return out end
  for short, m in pairs(BT.roster) do
    local d = Lk.Departed(full(m.full or short) or short)
    if d then d.short = short; d.m = m; out[#out + 1] = d end
  end
  table.sort(out, function(a, b) return a.short:lower() < b.short:lower() end)
  return out
end

-- "Alt (Main)" for lines in chat: the main beside an alt's name
function Lk.Tag(name)
  local main, status = Lk.MainOf(name)
  if not main or status == "main" then return "" end
  local short = BT.Short(main)
  if status == "note" then return " |cff978f9a(" .. short .. "?)|r" end
  return " |cffddd6cc(" .. short .. ")|r"
end

-- ---------------------------------------------------------------------------
--  Announcing my claim (LK: in parts when the account has many characters)
-- ---------------------------------------------------------------------------
local function pack(tokens, sep)
  local chunks, cur = {}, ""
  for _, t in ipairs(tokens) do
    if cur ~= "" and #cur + #t + 1 > PAYLOAD then chunks[#chunks + 1] = cur; cur = "" end
    cur = (cur == "") and t or (cur .. sep .. t)
  end
  if cur ~= "" or #chunks == 0 then chunks[#chunks + 1] = cur end
  return chunks
end

-- my claim: the characters of my account in the company, and my main
local function myClaim()
  local me = myFullName()
  local g = BT.GuildName()
  if not me or not inCompany(g) then return nil end
  local names = {}
  for _, c in ipairs(Lk.MyChars()) do
    if #names < MAX_NAMES then names[#names + 1] = c.name end
  end
  local main = Lk.MyMain()
  if not main then return nil end
  local a = account()
  local sig = main .. ">" .. table.concat(names, "/")
  if a.claimSig ~= sig then a.claimSig, a.claimRev = sig, BT.Now() end   -- (a new rev when it changes)
  return me, a.claimRev, g, main, names
end

function Lk.Announce()
  if not BT.db or not BT.InGuild() then return end
  local me, rev, g, main, names = myClaim()
  if not me then return end
  store(me, rev, g, main, names, nil)                        -- (my own copy)
  if not Sec.Allow("links_announce", "me", 20) then return end
  local chunks = pack(names, "/")
  for i, c in ipairs(chunks) do
    BT.Comms.Broadcast("LK", rev, i, #chunks, main, c)
    if BT.HasSisterGuild() then BT.Comms.Fleet("LK", rev, i, #chunks, main, c) end     -- (the Fleet's own channel)
  end
end

-- ---------------------------------------------------------------------------
--  Receiving: the character itself (LK)
-- ---------------------------------------------------------------------------
local lkBuf = {}
BT.Comms.On("LK", function(sender, dist, gk, rev, part, total, main, chunk)
  local guild
  if dist == "GUILD" then
    if not BT.roster[sender] then return end
    guild = BT.GuildName()                                   -- (my roster vouches)
  elseif dist == "CHANNEL" then
    -- the Fleet channel; the guild is the one Fleet.Vouch found, not a claim
    if BT.Comms.fromChannel ~= "fleet" or not BT.IsSisterGuild(BT.Comms.fromGuild) then return end
    guild = BT.Comms.fromGuild
  else
    return
  end
  if not Sec.Budget("links_in:" .. sender, 40, 600) then return end
  part, total = tonumber(part), tonumber(total)
  if not part or not total or total < 1 or total > MAX_PARTS or part < 1 or part > total then return end
  if type(chunk) ~= "string" or #chunk > PAYLOAD + 10 then return end
  local b = lkBuf[sender]
  if not b or b.rev ~= rev or b.total ~= total then
    b = { rev = rev, total = total, parts = {}, n = 0, t = GetTime() }
    lkBuf[sender] = b
    Sec.Cap(lkBuf, 30, "t")
  end
  if b.parts[part] then return end
  b.parts[part] = chunk
  b.n = b.n + 1
  if b.n < total then return end
  lkBuf[sender] = nil
  local names = {}
  for n in table.concat(b.parts, "/", 1, total):gmatch("[^/]+") do names[#names + 1] = n end
  store(sender, rev, guild, main, names, nil)     -- the sender's own word: its name is the game's
end)

-- ---------------------------------------------------------------------------
--  Officers pass on what they heard (LKR). One claim may take several tokens:
--    who>rev>guild>main>part>total>A/B/C   (tokens joined by ";")
-- ---------------------------------------------------------------------------
local function encodeClaim(c)
  local head = c.who .. ">" .. c.rev .. ">" .. (c.guild or "") .. ">" .. c.main .. ">"
  local room = PAYLOAD - #head - 6
  local pieces = {}
  for _, piece in ipairs(pack(c.names, "/")) do
    if #piece <= room then pieces[#pieces + 1] = piece
    else                                                      -- (re-split to fit beside the head)
      local cur = ""
      for n in piece:gmatch("[^/]+") do
        if cur ~= "" and #cur + #n + 1 > room then pieces[#pieces + 1] = cur; cur = "" end
        cur = (cur == "") and n or (cur .. "/" .. n)
      end
      if cur ~= "" then pieces[#pieces + 1] = cur end
    end
  end
  local tokens = {}
  for i, p in ipairs(pieces) do tokens[#tokens + 1] = head .. i .. ">" .. #pieces .. ">" .. p end
  return tokens
end

local relayBuf = {}
local function decodeInto(payload, by)
  local n = 0
  for item in (payload or ""):gmatch("[^;]+") do
    local who, rev, guild, main, part, total, list = item:match("^([^>]+)>(%d+)>([^>]*)>([^>]+)>(%d+)>(%d+)>(.+)$")
    part, total = tonumber(part), tonumber(total)
    if who and part and total and total >= 1 and total <= MAX_PARTS and part >= 1 and part <= total then
      local bk = by .. "|" .. who:lower() .. "|" .. rev
      local b = relayBuf[bk]
      if not b or b.total ~= total then
        b = { total = total, parts = {}, n = 0, t = GetTime() }
        relayBuf[bk] = b
        Sec.Cap(relayBuf, 60, "t")
      end
      if not b.parts[part] then
        b.parts[part] = list
        b.n = b.n + 1
        if b.n >= total then
          relayBuf[bk] = nil
          local names = {}
          for x in table.concat(b.parts, "/", 1, total):gmatch("[^/]+") do names[#names + 1] = x end
          -- (claims, not messages, count against one officer: 1500 per 10 minutes)
          if Sec.Budget("links_claims:" .. by, 1500, 600) and store(who, rev, guild, main, names, by) then n = n + 1 end
        end
      end
    end
  end
  return n
end
Lk.Decode = decodeInto                  -- (tests)

-- by the claim's own rev (members asking), or by when THIS client stored it
-- (officers meeting again: what I learnt since we last met, old revs included)
local function claimsSince(since, byStored)
  local tokens = {}
  for _, c in pairs(claims()) do
    if (byStored and (c.t or 0) or c.rev) > since then
      for _, t in ipairs(encodeClaim(c)) do tokens[#tokens + 1] = t end
    end
  end
  return pack(tokens, ";")
end

local function newest()
  local m = 0
  for _, c in pairs(claims()) do if c.rev > m then m = c.rev end end
  return m
end

-- a member (or officer) asks on the guild channel; one officer answers. Asks
-- close together get ONE answer (on the guild channel, everyone hears it),
-- from the oldest "since" among them; at most one answer every 30 s.
local lkrSeen, pendingSince, scheduled, lastAnswer = 0, nil, false, -1e9
BT.Comms.On("LKQ", function(sender, dist, gk, since)
  if dist ~= "GUILD" or not BT.RealOfficerSelf() or not BT.roster[sender] then return end
  since = tonumber(since) or 0
  pendingSince = math.min(pendingSince or since, since)
  if scheduled then return end
  scheduled = true
  local asked = GetTime()
  BT.After(math.max(2 + math.random() * 8, lastAnswer + 30 - GetTime()), function()
    scheduled = false
    local s = pendingSince or 0
    pendingSince = nil
    if lkrSeen >= asked then return end                 -- another officer answered
    lastAnswer = GetTime()
    for _, c in ipairs(claimsSince(s)) do BT.Comms.Broadcast("LKR", c) end
  end)
end)

-- accepted only from an officer: of my guild by the roster (guild channel), of
-- the company's other guild by the signed officer list (whisper, Officers.lua)
BT.Comms.On("LKR", function(sender, dist, gk, payload)
  if dist == "GUILD" then
    if not BT.IsOfficerName(sender) then return end
    lkrSeen = GetTime()
  elseif dist == "WHISPER" then
    if not BT.RealOfficerSelf() or not BT.Officers.CompanyOfficerGuild(sender) then return end
    if not BT.Officers.Expected(sender) then return end          -- (only after a hello)
  else
    return
  end
  if not Sec.Budget("links_relay:" .. sender, 400, 600) then return end
  decodeInto(payload, full(sender) or sender)
end)

-- officers of the two guilds: when they meet (the ledger's hello), each sends
-- the other what it has (Ledger.lua calls this for an authorized officer)
-- officers of the two ships met: only what I stored since the last time I
-- sent to that officer, through the officers' paced queue (Comms.Paced)
function Lk.OfficerMet(target)
  if not BT.RealOfficerSelf() or not target then return end
  BT.db.linkSentTo = BT.db.linkSentTo or {}
  local k = target:lower()
  local since = BT.db.linkSentTo[k] or 0
  BT.db.linkSentTo[k] = BT.Now()
  for _, c in ipairs(claimsSince(since, true)) do BT.Comms.Paced(target, 2, "LKR", c) end
end

function Lk.Ask()
  if not BT.InGuild() then return end
  if not Sec.Allow("links_ask", "me", 300) then return end
  BT.Comms.Broadcast("LKQ", newest())
end

-- ---------------------------------------------------------------------------
--  A visible main note satisfies the reminder, not two-way confirmation.
-- ---------------------------------------------------------------------------
local function needsMain(name)
  local main = Lk.MainOf(name)
  return not main
end

function Lk.Unlinked()
  local out = {}
  if not isAltGuild(BT.GuildName()) then return out end
  for short, m in pairs(BT.roster) do
    local name = full(m.full or short) or short
    if needsMain(name) then
      out[#out + 1] = { name = name, short = short, m = m }
    end
  end
  table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
  return out
end

-- A note is a hint for reminders, never evidence for chat access.
function Lk.CanReview()
  return BT.RealOfficerSelf() or (BT.ObserverSelf and BT.ObserverSelf())
end

local audit
local function relayOption(k)
  return type(BT.ChatRelay)=="table" and BT.ChatRelay.Option and BT.ChatRelay.Option(k)
end
local function complete(roster, expected, index)
  local n = 0
  local normalize=BT.Officers.RosterNormalizer and BT.Officers.RosterNormalizer() or full
  for name, m in pairs(roster) do
    if type(m) ~= "table" then return false end
    local canonical=normalize(m.full or name)
    if not canonical then return false end
    if index then index[name]=canonical end
    n = n + 1
  end
  return n > 0 and n == expected
end

function Lk.ChatAudit(review, accessOnly, personal)
  local guild = BT.GuildName()
  local cfg = BT.Config.guilds
  local home, alt = cfg.blacktide.displayName, cfg.tiderises.displayName
  local here = BT.SameGuild(guild, alt)
  local other = here and home or alt
  if not BT.db or not (here or BT.SameGuild(guild, home)) or not BT.IsSisterGuild(other)
    or not BT.SameGuild(BT.rosterGuild, guild) or not BT.Crew or not BT.Crew.ChatRoster
    or (GetNumGuildMembers and GetNumGuildMembers() ~= BT.rosterCount) then return {}, "missing", "incomplete", guild end
  local remote, n, reason = BT.Crew.ChatRoster(other,personal or (not accessOnly and not review and not relayOption("fresh")))
  if not BT.roster then return {}, "missing", "incomplete", guild end
  if not remote then
    -- Local TTR members without a mutual link can still be reviewed offline.
    local rows = {}
    if review and here and complete(BT.roster, BT.rosterCount) then
      local links = groups()
      for short, m in pairs(BT.roster) do
        local name = full(m.full or short)
        local group = links[key(name)]
        if not group or not group.main or key(group.main) == key(name) then
          rows[#rows + 1] = { name = name, short = short, m = m }
        end
      end
      table.sort(rows, function(a,b) return a.name:lower() < b.name:lower() end)
    end
    return rows, "missing", reason or "waiting", other
  end
  local links = groups()
  if not audit or audit.links ~= links or audit.guild ~= guild or audit.remote ~= remote
    or audit.localRoster ~= BT.roster or audit.n ~= n or audit.count ~= BT.rosterCount then
    local ownNames,otherNames={},{}
    if not complete(BT.roster, BT.rosterCount,ownNames) then return {}, "missing", "incomplete", guild end
    if not complete(remote, n,otherNames) then return {}, "missing", "incomplete", other end
    local mains, rows, eligible = {}, {}, {}
    for _,name in pairs(here and otherNames or ownNames) do mains[name:lower()] = true end
    local alts=here and ownNames or otherNames
    for short, m in pairs(here and BT.roster or remote) do
      local name = alts[short]
      local k = name:lower()
      local group = links[k]
      local main = group and key(group.main)
      local claim = claims()[k]
      if not main or main == k or not mains[main] or not claim or not BT.SameGuild(claim.guild, alt) then
        rows[#rows + 1] = { name = name, short = short, m = m,
          missingMain=main and main~=k and not mains[main] and claim and BT.SameGuild(claim.guild,alt) }
      else
        eligible[k] = true
      end
    end
    table.sort(rows, function(a, b) return a.name:lower() < b.name:lower() end)
    audit = { links = links, guild = guild, remote = remote, localRoster = BT.roster,
      count = BT.rosterCount, n = n, rows = rows, eligible = eligible }
  end
  if not accessOnly and type(BT.ChatRelay)=="table" and BT.ChatRelay.Mode and BT.ChatRelay.Mode() == "off" then return audit.rows, "off" end
  return audit.rows, #audit.rows == 0 and "ready" or "blocked"
end

-- A confirmed TTR character keeps direct chat even when another alt is pending.
local function localMainAccess(guild,name,reason,other)
  if not BT.SameGuild(guild,BT.GuildName()) or name~=BT.me or not BT.roster[name]
    or (reason~="waiting" and reason~="stale") or not mainGuild(other) then return end
  local proof=BT.db.localChatMain
  if not proof or proof.id~=BT.Identity(other) or not proof.at or not proof.who then return end
  local state=type(BT.Trust)=="table" and BT.Trust.Enabled() and BT.Trust.Status()
  if (state and not state.active) or proof.policy~=(state and state.version or 0) then return end
  local age=BT.Now()-proof.at
  local newer=BT.Crew.SyncedAt and BT.Crew.SyncedAt(other)
  if age<0 or age>86400 or (newer and newer>=proof.at) then return end
  local k=key(BT.roster[name].full or name)
  local group=groups()[k]
  if k~=proof.who and group and key(group.main)==proof.who and BT.SameGuild(claims()[k].guild,guild) then
    return true
  end
end

function Lk.UsesLocalMain()
  if not BT.db or not BT.db.localChatMain or not isAltGuild(BT.GuildName()) then return false end
  local _,status,reason,other=Lk.ChatAudit(false,true,not relayOption("fresh"))
  return status=="missing" and localMainAccess(BT.GuildName(),BT.me,reason,other)==true
end

function Lk.ChannelAccess(guild, name)
  if not isAltGuild(guild) then return true end
  local self=BT.SameGuild(guild,BT.GuildName()) and name==BT.me
  local _, status, reason, other = Lk.ChatAudit(false,true,self and not relayOption("fresh"))
  if status == "missing" then return localMainAccess(guild,name,reason,other) end
  local m = BT.SameGuild(guild, BT.GuildName()) and BT.roster[name]
  return audit.eligible[key(m and m.full or name)] == true
end

function Lk.ChatAuthorAllowed(guild, name)
  if isAltGuild(guild) and (mainGuild(BT.GuildName()) or not relayOption("fresh")) then
    local _,state=Lk.ChatAudit(false,true,true)
    if state~="missing" then return audit.eligible[key(name)]==true end
  end
  return Lk.ChannelAccess(guild, name) == true
end

function Lk.ChatAllowed()
  local guild = BT.GuildName()
  if isAltGuild(guild) then
    if type(BT.ChatRelay)=="table" and BT.ChatRelay.Mode and BT.ChatRelay.Mode() == "off" then return false end
    return Lk.ChatAuthorAllowed(guild, BT.me)
  end
  local _, status = Lk.ChatAudit(false,false,true)
  return status == "ready" or status == "blocked"
end

-- Review and credential checks still include offline characters. Only the
-- audience of a live broadcast is filtered by current online status.
function Lk.RelayAllowed()
  local rows,status=Lk.ChatAudit()
  if status=="ready" then return true end
  if status~="blocked" then return false end
  local pending=0
  local strict=relayOption("strict")
  local remote=not isAltGuild(BT.GuildName())
  local guild=BT.Config.guilds.tiderises.displayName
  local at=remote and BT.Crew.SyncedAt and BT.Crew.SyncedAt(guild)
  for _,row in ipairs(rows) do
    if (strict or row.missingMain) and (row.m.online~=false or (not remote and row.short==BT.me)
      or (at and BT.Now()-at>1800) or (remote and BT.Crew.RecentLogin and BT.Crew.RecentLogin(guild,row.short,at))) then
      pending=pending+1
    end
  end
  return pending==0,pending
end

-- A native guild message has no per-recipient filter.
function Lk.PublicCopyAllowed()
  if not isAltGuild(BT.GuildName()) then
    local _,status=Lk.ChatAudit()
    return status=="ready" or status=="blocked"
  end
  return Lk.ChatAllowed() and Lk.RelayAllowed()
end

function Lk.ChatSummary()
  local rows, status, reason, guild = Lk.ChatAudit()
  if reason and guild then
    if isAltGuild(BT.GuildName()) and Lk.ChatAllowed() then return L.chat_local_main end
    if reason=="stale" and Lk.ChatAllowed() then return BT.Lf("chat_read_only",guild) end
    return BT.Lf("chat_roster_"..reason,guild)
  end
  if status == "blocked" and not Lk.ChatAllowed() then return L.links_chat_personal end
  if status=="blocked" then
    local allowed,n=Lk.RelayAllowed()
    if allowed then return L.links_chat_ready end
    return BT.Lf("chat_online_pause",n)
  end
  return BT.Lf("links_chat_" .. status, #rows)
end

-- Remind: a whisper ready to send (the officer presses Enter)
function Lk.Remind(short)
  if not Lk.CanReview() then return end
  local found
  for _, r in ipairs(Lk.ChatAudit(true)) do if r.short == short then found = true break end end
  if not found then return end
  local target = isAltGuild(BT.GuildName()) and BT.WhisperTarget(short) or short
  if ChatFrame_OpenChat then
    ChatFrame_OpenChat("/w " .. target .. " " .. L.links_remind_text)
  end
end

-- ---------------------------------------------------------------------------
--  Windows: my characters (everyone) and the unlinked list (officers)
-- ---------------------------------------------------------------------------
local mw, mList
-- A character announces the characters its account knew WHEN it logged in.
-- Log in on Lakhae first (Lakynn not known yet), then on Lakynn: Lakynn names
-- Lakhae, but Lakhae's own word doesn't name Lakynn until Lakhae logs in
-- again (nobody can speak for another character). Such a character is shown
-- as "log in again on it".
local function behind(name)
  local c = claims()[name:lower()]
  if not c then return true end
  if account().linked[name] and not account().chars[name] then return false end
  local said = {}
  for _, n in ipairs(c.names) do said[key(n) or n:lower()] = true end
  for _, mine in ipairs(Lk.MyChars()) do
    if not said[key(mine.name) or mine.name:lower()] then return true end
  end
  return false
end
Lk.Behind = behind

local function myRows()
  local main = Lk.MyMain()
  local rows = {}
  -- the characters whose own word is missing: the others wait for them
  local late = {}
  for _, c in ipairs(Lk.MyChars()) do if behind(c.name) then late[#late + 1] = BT.Short(c.name) end end
  for _, c in ipairs(Lk.MyChars()) do
    local m, status = Lk.MainOf(c.name)
    local waitFor
    if status ~= "main" and status ~= "confirmed" then
      if behind(c.name) then status = "relog"
      elseif #late > 0 then status, waitFor = "waitother", table.concat(late, ", ") end
    end
    rows[#rows + 1] = { c = c, isMain = main and main:lower() == c.name:lower(), status = status, waitFor = waitFor }
  end
  return rows
end

function Lk.SetMain(name)
  local a = account()
  local c = name and (a.chars[name] or a.linked[name])
  if not c then return end
  if not mainGuild(c.guild) then BT.Print(L.links_main_guild_only) return end   -- (the main is in Blacktide)
  a.main = name
  Lk.Announce()
  if Lk.Refresh then Lk.Refresh() end
  if BT.Settings and BT.Settings.Refresh then BT.Settings.Refresh() end
  BT.Print(BT.Lf("links_main_set", name))
end

-- ---------------------------------------------------------------------------
--  Characters of another game account (two accounts, one player)
--  The game keeps each account's saved data apart, so the addon cannot see the
--  other account. Both characters must be online: the one asking whispers LA1,
--  the other confirms BY HAND and answers LA2. Each side then lists the other
--  in its own claim (LK), so the usual two-way rule still decides the link.
--  LA3 undoes it. Names come from the game (the whisper's sender).
-- ---------------------------------------------------------------------------
local linkAsked = {}                 -- [lower Name-Realm] = GetTime() of my request
-- The guild a character is known to be in, by my roster or a stored Company roster.
local function knownGuild(name)
  local short = BT.Short(name)
  if BT.roster[short] then return BT.GuildName(), BT.roster[short] end
  for g, r in pairs(BT.db.crewRoster or {}) do
    local m = type(r) == "table" and type(r.members) == "table" and r.members[short]
    if m and inCompany(g) then return g, m end
  end
  local seen = BT.Network and BT.Network.SeenGuildOf and BT.Network.SeenGuildOf(short)
  if seen and inCompany(seen) then return seen end
end
local function keepLinked(name, guild, m)
  local f = full(name)
  if not f then return end
  account().linked[f] = { name = f, guild = guild, class = m and m.class, level = m and m.level, t = BT.Now() }
  changed()
  Lk.Announce()
  if Lk.Refresh then Lk.Refresh() end
end
function Lk.LinkedOthers()
  local out = {}
  for _, c in pairs(account().linked) do out[#out + 1] = c end
  table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
  return out
end
function Lk.RequestLink(name)
  name = type(name) == "string" and BT.Trim(name) or ""
  local f = name ~= "" and full(name)
  if not f or not BT.db or not inCompany(BT.GuildName()) then BT.Print(L.links_other_usage) return false end
  if key(f) == key(myFullName() or "") or account().chars[f] then BT.Print(L.links_other_same) return false end
  if not knownGuild(f) then BT.Print(BT.Lf("links_other_unknown", f)) return false end
  if not Sec.Allow("links_ask", f:lower(), 30) or not Sec.Budget("links_ask_all", 5, 60) then
    BT.Print(L.links_other_wait) return false
  end
  linkAsked[f:lower()] = GetTime()
  BT.Comms.Whisper(BT.WhisperTarget(BT.Short(f)) or f, "LA1", myFullName() or BT.me, BT.GuildName())
  BT.Print(BT.Lf("links_other_sent", f))
  return true
end
function Lk.Unlink(name)
  local f = full(name or "")
  if not f or not account().linked[f] then return false end
  account().linked[f] = nil
  if account().main == f then account().main = nil end
  changed()
  Lk.Announce()
  BT.Comms.Whisper(BT.WhisperTarget(BT.Short(f)) or f, "LA3", myFullName() or BT.me)
  if Lk.Refresh then Lk.Refresh() end
  BT.Print(BT.Lf("links_other_removed", f))
  return true
end
-- A popup the player did not open: it never takes the controller's focus.
local function confirmLink(who, guild, m)
  local items = {
    { text = L.links_other_yes, onClick = function()
        if not knownGuild(who) then return end
        keepLinked(who, guild, m)
        BT.Comms.Whisper(BT.WhisperTarget(BT.Short(who)) or who, "LA2", myFullName() or BT.me, BT.GuildName())
        BT.Print(BT.Lf("links_other_done", who))
      end },
    { text = L.links_other_no, onClick = function() end },
  }
  UI.Menu(BT.Lf("links_other_ask", who, guild), items, { passive = true })
end
BT.Comms.On("LA1", function(sender, dist, gk, claimed, guild)
  if dist ~= "WHISPER" or not BT.db or not inCompany(BT.GuildName()) then return end
  if not Sec.Budget("links_la1:" .. sender, 3, 600) then return end
  local g, m = knownGuild(sender)
  -- the guild the game or a Company roster shows, never only the one they name
  if not g or (type(guild) == "string" and guild ~= "" and not BT.SameGuild(g, guild)) then return end
  if key(claimed or "") ~= key(sender) then return end
  confirmLink(full(sender), g, m)
end)
BT.Comms.On("LA2", function(sender, dist, gk, claimed, guild)
  if dist ~= "WHISPER" or not BT.db then return end
  local f = full(sender)
  local at = f and linkAsked[f:lower()]
  if not at or GetTime() - at > 180 or key(claimed or "") ~= key(sender) then return end
  linkAsked[f:lower()] = nil
  local g, m = knownGuild(sender)
  if not g then return end
  keepLinked(f, g, m)
  BT.Print(BT.Lf("links_other_done", f))
end)
BT.Comms.On("LA3", function(sender, dist)
  if dist ~= "WHISPER" or not BT.db then return end
  local f = full(sender)
  if f and account().linked[f] then
    account().linked[f] = nil
    if account().main == f then account().main = nil end
    changed(); Lk.Announce()
    if Lk.Refresh then Lk.Refresh() end
    BT.Print(BT.Lf("links_other_removed", f))
  end
end)
-- The prompt for a name, from the links window or First Time Setup.
local linkDialog
linkDialog = {
  text = "%s", button1 = ACCEPT or "OK", button2 = CANCEL or "Cancel", hasEditBox = true, maxLetters = 60,
  timeout = 0, whileDead = true, hideOnEscape = true,
  OnAccept = function(self)
    local box = self.editBox or self.EditBox
    if box then Lk.RequestLink(box:GetText()) end
  end,
  EditBoxOnEnterPressed = function(self) local p = self:GetParent(); linkDialog.OnAccept(p); p:Hide() end,
}
function Lk.PromptLinkOther()
  if not StaticPopup_Show then return end
  StaticPopupDialogs.BLACKTIDE_LINK_OTHER = linkDialog
  StaticPopup_Show("BLACKTIDE_LINK_OTHER", L.links_other_prompt)
end

local function refreshMine()
  if not mw or not mw:IsShown() then return end
  local rows = myRows()
  mList:SetData(rows, true)
  local main, chosen = Lk.MyMain()
  mw.note:SetText(main and BT.Lf(chosen and "links_main_is" or "links_main_default", main) or L.links_no_main)
end

function Lk.OpenMine()
  recordMe()
  if Sec.Allow("links_open", "me", 10) then Lk.Announce() end      -- (my word, up to date, right now)
  if not mw then
    mw = UI.Window("BlacktideLinksFrame", 600, 460, "links_title", { plaqueW = 280 })
    mw.hintFn = function() return L.hint_links end
    local c = mw.content
    mw.note = UI.Text(c, BT.Font("GameFontHighlight"))
    mw.note:SetPoint("TOPLEFT", 0, -2)
    mw.note:SetWidth(560)
    mw.note:SetJustifyH("LEFT")
    local info = UI.Text(c, BT.Font("GameFontHighlightSmall"), "links_info")
    info:SetPoint("TOPLEFT", 0, -26)
    info:SetWidth(560)
    info:SetJustifyH("LEFT")
    info:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    mList = UI.VList(c, {
      rows = 10, rowH = 28, width = 560,
      cols = { { x = 8, w = 24 }, { x = 36, w = 190 }, { x = 230, w = 150 }, { x = 384, w = 170 } },
    })
    mList.frame:SetPoint("TOPLEFT", 0, -84)
    mw.other = UI.Button(c, 270, 26, "links_other_add", function() Lk.PromptLinkOther() end)
    mw.other:SetPoint("BOTTOMLEFT", 0, 0)
    mw.other:SetPadKey("PAD3")
    mList.render = function(row, r)
      row.cols[1]:SetText(r.isMain and "|cffe3d8c4*|r" or "")
      row.cols[2]:SetText(BT.ClassHex(r.c.class) .. r.c.name .. "|r" .. (r.c.level and (" |cff978f9a(" .. r.c.level .. ")|r") or "")
        .. (r.c.linked and (" |cffb89a62" .. L.links_other_tag .. "|r") or ""))
      row.cols[3]:SetText("|cff" .. BT.Network.AllyColor(r.c.guild or "") .. (r.c.guild or "?") .. "|r")
      local s = (r.status == "main" or r.status == "confirmed") and ("|cff6fae8f" .. L.links_confirmed .. "|r")
        or (r.status == "nomain" and ("|cffd8423f" .. L.links_nomain .. "|r"))
        or (r.status == "relog" and ("|cffb89a62" .. L.links_relog .. "|r"))
        or (r.status == "waitother" and ("|cffddd6cc" .. BT.Lf("links_wait_other", r.waitFor) .. "|r"))
        or ("|cffb89a62" .. L.links_waiting .. "|r")
      row.cols[4]:SetText(s)
    end
    mList.onActivate = function(r) Lk.SetMain(r.c.name) end
    local function offerUnlink(r)
      UI.Menu(BT.Lf("links_other_remove_ask", r.c.name), {
        { text = L.links_other_remove, onClick = function() Lk.Unlink(r.c.name) end },
        { text = L.links_other_no, onClick = function() end },
      })
    end
    mList.onClick = function(r, _, button)
      if button == "LeftButton" then Lk.SetMain(r.c.name)
      elseif button == "RightButton" and r.c.linked then offerUnlink(r) end
    end
    mList.onEnter = function(row, r)
      GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
      GameTooltip:SetText(r.c.name, 1, 1, 1)
      local p = Lk.Player(r.c.name)
      if p and (r.status == "main" or r.status == "confirmed") then
        GameTooltip:AddLine(L.links_tip_confirmed, 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine(p.direct and L.links_tip_direct or BT.Lf("links_tip_via", table.concat(p.via, ", ")), 0.6, 0.6, 0.6, true)
      elseif r.status == "nomain" then
        GameTooltip:AddLine(L.links_tip_nomain, 1, 0.6, 0.2, true)
      elseif r.status == "relog" then
        GameTooltip:AddLine(L.links_tip_relog, 1, 0.82, 0.4, true)
      else
        GameTooltip:AddLine(L.links_tip_waiting, 0.8, 0.8, 0.8, true)
      end
      GameTooltip:AddLine(L.links_tip_pick, 1, 0.82, 0, true)
      if r.c.linked then GameTooltip:AddLine(L.links_tip_other, 0.8, 0.8, 0.8, true) end
      GameTooltip:Show()
    end
    mList.onLeave = function() GameTooltip:Hide() end
    mw.ctx.onAction = function(action)
      if action == "BACK" then mw:Hide() return end
      if action == "ALT" then Lk.PromptLinkOther() return end
      if action == "ALT2" then
        local r = mList.data and mList.data[mList.sel or 0]
        if r and r.c.linked then offerUnlink(r) end
        return
      end
      mList:HandleAction(action)
    end
  end
  mw:Show()
  mw:Raise()
  refreshMine()
end

local uw, uList
local function refreshUnlinked()
  if not uw or not uw:IsShown() then return end
  if not Lk.CanReview() then uw:Hide() return end
  local rows = Lk.ChatAudit(true)
  uList:SetData(rows, true)
  uw.note:SetText(Lk.ChatSummary())
end

function Lk.OpenUnlinked()
  if not Lk.CanReview() then BT.Print(L.links_officers_only) return end
  if not uw then
    uw = UI.Window("BlacktideUnlinkedFrame", 640, 500, "links_unlinked_title", { plaqueW = 300 })
    uw.hintFn = function() return L.hint_unlinked end
    local c = uw.content
    uw.note = UI.Text(c, BT.Font("GameFontHighlight"))
    uw.note:SetPoint("TOPLEFT", 0, -2)
    uw.note:SetWidth(600)
    uw.note:SetJustifyH("LEFT")
    uList = UI.VList(c, {
      rows = 14, rowH = 26, width = 600,
      cols = { { x = 8, w = 200 }, { x = 212, w = 120 }, { x = 336, w = 120 }, { x = 460, w = 130 } },
    })
    uList.frame:SetPoint("TOPLEFT", 0, -30)
    uList.render = function(row, r)
      local m = r.m
      row.cols[1]:SetText(BT.ClassHex(m.class) .. r.short .. "|r" .. (m.level and (" |cff978f9a(" .. m.level .. ")|r") or ""))
      row.cols[2]:SetText(UI.RankLabel(m.rank,m.rankIndex))
      row.cols[3]:SetText(m.online and ("|cff6fae8f" .. L.links_online .. "|r") or "|cff978f9a" .. (m.offHours and BT.Lf("links_off_days", math.floor(m.offHours / 24)) or "") .. "|r")
      row.cols[4]:SetText("|cffd8423f" .. L.links_none .. "|r")
    end
    uList.onActivate = function(r) Lk.Remind(r.short) end
    uList.onClick = function(r, _, button) if button == "LeftButton" then Lk.Remind(r.short) end end
    uw.ctx.onAction = function(action)
      if action == "BACK" then uw:Hide() return end
      uList:HandleAction(action)
    end
  end
  uw:Show()
  uw:Raise()
  BT.RequestRoster(true)
  if BT.Crew and BT.Crew.Ask then BT.Crew.Ask(true) end
  refreshUnlinked()
end

-- /bt main debug: what this account knows and says (to report a problem)
function Lk.Debug()
  recordMe()
  local me = myFullName()
  BT.Print("links: me = " .. tostring(me) .. "  | UnitName = " .. tostring(UnitName("player")) .. "  | BT.me = " .. tostring(BT.me))
  for _, c in ipairs(Lk.MyChars()) do
    local cl = claims()[c.name:lower()]
    local m, st = Lk.MainOf(c.name)
    BT.Print(string.format("  %s [%s] guid:%s | claim: %s | main: %s (%s)%s", c.name, tostring(c.guild), c.guid and "yes" or "no",
      cl and (cl.main .. " > " .. table.concat(cl.names, ", ") .. " (rev " .. cl.rev .. (cl.by and (", via " .. cl.by) or "") .. ")") or "none",
      tostring(m), tostring(st), behind(c.name) and "  BEHIND" or ""))
  end
  local n = 0
  for _ in pairs(claims()) do n = n + 1 end
  BT.Print("  my main: " .. tostring((Lk.MyMain())) .. "  | claims known: " .. n)
end

function Lk.Refresh()
  refreshMine()
  refreshUnlinked()
end

-- ---------------------------------------------------------------------------
--  Lifecycle: write myself down, announce, ask; remind (once a session) a
--  character of the alt guild with no confirmed main
-- ---------------------------------------------------------------------------
BT.On("PLAYER_LOGIN", function()
  BT.After(25, function()
    if not BT.db then return end
    recordMe()
    prune()
    Lk.Announce()
    Lk.Ask()
  end)
  BT.After(60, function()
    if not BT.db or not isAltGuild(BT.GuildName()) then return end
    local me = myFullName()
    if not needsMain(me) then return end
    local main = Lk.MyMain()
    if main and main:lower() ~= (me or ""):lower() then
      BT.Print(BT.Lf("links_reminder_login_main", main))       -- (the main has to log in once with the addon)
    else
      BT.Print(L.links_reminder)
    end
  end)
  C_Timer.NewTicker(1800, function() pcall(Lk.Announce) end)
end)

BT.On("PLAYER_GUILD_UPDATE", function() refreshUnlinked(); BT.After(5, function() recordMe(); Lk.Announce() end) end)
BT.On("GUILD_ROSTER_UPDATE", function()
  cache = nil
  refreshUnlinked()
  if snapPending then return end                     -- (the main guild's roster: once the update settles)
  snapPending = true
  BT.After(3, function() snapPending = false; snapshotMainGuild() end,"Links.Snapshot")
end)

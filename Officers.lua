local ADDON, BT = ...

-- ============================================================================
--  Company officers: WHO may raise an officer banner in the OTHER guild of
--  the company (Blacktide and The Tide Rises).
--
--  The problem: an announcement from the other guild cannot be checked. My
--  client sees only MY guild's roster; a roster or a rank "sent" by somebody
--  of the other guild is just what that client says (a modified one can say
--  anything). So nothing a member of that guild sends is believed.
--
--  The answer is the same as for the Armada list (Registry.lua): ONE document
--  signed with Blacktide's authority key, that every client checks with the
--  public keys of Config.lua:
--      version (server time) + per guild the officers' names + signature
--  The names come from the GAME's own roster, never from a message: every
--  client of a company guild writes down its own guild's officers (ranks 0 to
--  the guild's officerMaxRank in Config.lua: 0-3 Blacktide, 0-2 The Tide
--  Rises) in the account's saved data. A Blacktide leader with the key logs in
--  once with a character of each guild (the Tide Rises is the alt guild) and
--  signs: /bt officers publish. The leader sees the list before signing it.
--
--  On receiving: the sender's character name is the one thing the game
--  vouches for on a channel. An announcement shows as an officer banner only
--  when that name is in the signed list under the guild it came from;
--  anything else is a plain chat line (no banner, no "officer").
--
--  Wire (lobby channel + guild channel; the signature is what counts):
--    OV  version                    "this is the version I have"
--    OD  idx total version chunk    the signed document, in chunks:
--                                   "Guild=Name-Realm,Name-Realm;Guild2=..." .. "|" .. signature
-- ============================================================================
local O = {}
BT.Officers = O
local Sec = BT.Security
local function bst() return type(BT.Trust) == "table" and BT.Trust.Enabled() end
local function reasonText(code)
  if type(BT.Trust) == "table" and BT.Trust.ReasonText then return BT.Trust.ReasonText(code) end
  return tostring(code)
end

local PREFIX = "BBG-OFFICERS-1|"
local CHUNK = 170
local MAX_AHEAD = 86400          -- a version may be at most a day ahead of the server clock
local MAX_PER_GUILD = 40
local MAX_GUILDS = 6
local STALE = 14 * 86400         -- a capture older than this: the leader is told

local function myRealm()
  local r = GetNormalizedRealmName and GetNormalizedRealmName()
  if (not r or r == "") and GetRealmName then r = (GetRealmName() or ""):gsub("[%s%-]", "") end
  if r and r ~= "" then return r end
  return nil
end

function O.CanonicalRealm()
  local r = myRealm()
  return r and (r:gsub("[%s%-]", "")):lower() or ""
end

-- the characters a name or guild of the document may never hold
local function clean(s, max)
  return type(s) == "string" and s ~= "" and #s <= max and not s:find("[%c;,=|%^]") and s == BT.Trim(s)
end

-- One way to write a character, whoever writes it (nil when not a valid name):
--   * a character of MY realm: the name alone, "Lakynn Timesong" - as the game
--     names senders of my realm (and some servers give no realm name at all);
--   * a character of another realm: "Name-Realm".
-- Names here may have a space ("Lakynn Timesong"): kept, one space between words.
local function normalize(name,mine)
  if type(name) ~= "string" then return nil end
  name = BT.Trim(name):gsub("%s+", " ")
  local n, r = name:match("^([^%-]+)%-(.+)$")
  n = BT.Trim(n or name)
  if n == "" then return nil end
  r = r and (r:gsub("[%s%-]", "")) or ""
  local out = (r == "" or (mine and r:lower() == mine)) and n or (n .. "-" .. r)
  return clean(out, 60) and out or nil
end
function O.Full(name)
  return normalize(name,O.CanonicalRealm())
end

-- Batch only text normalization. Never cache a rank, membership or link.
local rosterCache
function O.RosterNormalizer()
  local current=O.CanonicalRealm()
  if not rosterCache or current~=rosterCache.realm then
    rosterCache={realm=current,names={},count=0}
  end
  local cache=rosterCache
  return function(raw)
    if type(raw)~="string" then return nil end
    if cache.names[raw] then return cache.names[raw] end
    local value=normalize(raw,current)
    if value and cache.count<4096 then cache.names[raw]=value;cache.count=cache.count+1 end
    return value
  end
end
local function key(name) local f = O.Full(name); return f and f:lower() end

-- the exact text that gets signed: guilds and names sorted (case ignored)
local function body(guilds)
  local parts = {}
  for _, s in ipairs(guilds) do parts[#parts + 1] = s.g .. "=" .. table.concat(s.names, ",") end
  return table.concat(parts, ";")
end
local function canonical(version, guilds) return PREFIX .. tostring(version) .. "|" .. body(guilds) end

local function copy(t) local o = {} for i, v in ipairs(t or {}) do o[i] = v end return o end
local function lowerSort(t) table.sort(t, function(a, b) return a:lower() < b:lower() end) return t end

-- "Guild=A-R,B-R;Guild2=..." -> sections (nil when anything is off)
local function parse(text)
  local guilds, seen = {}, {}
  for sec in text:gmatch("[^;]+") do
    local g, list = sec:match("^([^=]+)=(.*)$")
    if not g or not clean(g, 40) or seen[g:lower()] then return nil end
    seen[g:lower()] = true
    local names = {}
    for n in list:gmatch("[^,]+") do
      if not clean(n, 60) then return nil end
      names[#names + 1] = n
    end
    if #names > MAX_PER_GUILD then return nil end
    guilds[#guilds + 1] = { g = g, names = names }
  end
  if #guilds == 0 or #guilds > MAX_GUILDS then return nil end
  return guilds
end

local function minVersion()
  local a = BT.Config.authority
  return tonumber(a and a.officersMinVersion) or 0
end

-- ---------------------------------------------------------------------------
--  The saved document: counts only while it checks out with the CURRENT key
--  ring (checked once per session per signature).
-- ---------------------------------------------------------------------------
local checkedSig, checkedOk, index
local function signedDoc()
  if bst() then return nil end
  local d = BT.db and BT.db.officerDoc
  if type(d) ~= "table" or type(d.guilds) ~= "table" or not d.sig then return nil end
  if checkedSig ~= d.sig then
    checkedSig, index = d.sig, nil
    checkedOk = type(d.version) == "number" and d.version <= BT.Now() + MAX_AHEAD
      and Sec.VerifyAuthority(canonical(d.version, d.guilds), d.sig) or false
  end
  if checkedOk and d.version >= minVersion() then return d end
  return nil
end

-- ---------------------------------------------------------------------------
--  Expiry (Config.lua: officersValidDays, officersRemindDays). A signed list
--  stops AUTHORIZING that many days after it was signed: a demoted officer
--  can't stay on it forever because nobody signed again. An expired list
--  still counts as the newest one (it is passed on, an older one never
--  replaces it); it only authorizes nobody: the other guild's announcements
--  become chat lines and the ledger stops between the two guilds, until a
--  leader signs again (/bt officers publish, same list or a new one).
--  0 = never expires.
-- ---------------------------------------------------------------------------
local DAY = 86400
local function validDays() return tonumber(BT.Config.officersValidDays) or 60 end

-- when the signed list stops authorizing (nil: never / no list)
function O.ExpiresAt()
  local d = signedDoc()
  local days = validDays()
  if not d or days <= 0 then return nil end
  return d.version + days * DAY
end

function O.Expired()
  local t = O.ExpiresAt()
  return t ~= nil and BT.Now() >= t
end

-- the list that authorizes: signed, valid and not expired
local function activeDoc()
  local d = signedDoc()
  if not d or O.Expired() then return nil end
  return d
end

local function officerIndex()
  local d = activeDoc()
  if not d then return nil end
  if not index then
    index = {}
    for _, s in ipairs(d.guilds) do
      local set = {}
      for _, n in ipairs(s.names) do set[key(n) or n:lower()] = true end   -- (written the same way as senders)
      index[s.g:lower()] = set
    end
  end
  return index
end

function O.Version() local d = signedDoc(); return d and d.version or 0 end

-- Is this sender (a channel sender's name: the game vouches for it) an officer
-- of that guild in the signed list?
local function linkedConfig(guild)
  local cfg = BT.GuildCfgByName(guild)
  return cfg and BT.CompanyOfficerMaxRank(cfg) ~= nil and BT.CompanyOf(guild) == "blacktide"
end

function O.IsOfficer(guild, sender)
  if type(guild) ~= "string" or type(sender) ~= "string" or not linkedConfig(guild) then return false end
  if bst() then
    local g = O.GuildOf(sender)
    return g ~= nil and BT.SameGuild(g,guild)
  end
  local idx = officerIndex()
  local set = idx and idx[guild:lower()]
  local k = key(sender)
  return set ~= nil and k ~= nil and set[k] == true
end

-- The guild of a COMPANY officer, or nil - the one check every officer-only
-- exchange uses (bank ledger, main / alt links, future officer tools):
--   * a guildmate: the game's roster alone decides;
--   * anyone else: the signed list, and only for my company's other guild.
-- (senders come as the roster names them: "Name", or "Name-Realm" from another realm)
function O.CompanyOfficerGuild(name)
  if type(name) ~= "string" then return nil end
  if bst() and not BT.Trust.Domain() then return nil end
  if BT.roster[name] then
    return BT.IsOfficerName(name) and BT.GuildName() or nil
  end
  local g = O.GuildOf(name)
  if g and BT.IsSisterGuild(g) then return g end
  return nil
end

-- ---------------------------------------------------------------------------
--  Officers in touch: officer-to-officer whispers (bank ledger LS / LD, alt
--  claims LKR, rosters XR) are taken only from an officer who said hello (LH)
--  lately, or while my own hello is recent (they are answering it). Every
--  whisper taken keeps the window open, so a long exchange is not cut.
-- ---------------------------------------------------------------------------
local TOUCH_WINDOW = 120
local metAt, helloAt = {}, -1e9
function O.Met(name) if type(name) == "string" then metAt[name] = GetTime() end end
function O.SaidHello() helloAt = GetTime() end

-- the other ship's signed officers heard from in the last `secs` (their hello,
-- or a whisper of theirs taken): names (Company.lua replaces its channel only
-- when the new one can reach the other ship right away)
function O.SisterInTouch(secs)
  local out, now = {}, GetTime()
  for name, t in pairs(metAt) do
    if now - t <= (secs or 300) then
      local g = O.CompanyOfficerGuild(name)
      if g and BT.IsSisterGuild(g) then out[#out + 1] = name end
    end
  end
  return out
end
function O.InTouch(name)
  local now = GetTime()
  if now - helloAt <= TOUCH_WINDOW then return true end
  local t = type(name) == "string" and metAt[name]
  return t ~= nil and t ~= false and now - t <= TOUCH_WINDOW
end
-- the check for one of those whispers: in touch? (and keep the window open)
function O.Expected(name)
  if not O.InTouch(name) then return false end
  O.Met(name)
  return true
end

-- Build a canonical index once per complete server roster. Rank is always
-- read from the live row, not from the index.
function O.IndexLocalRoster(roster)
  local out = {}
  local canonical=O.RosterNormalizer()
  for name in pairs(roster or {}) do
    local n = canonical(name)
    local k = n and n:lower()
    if k then
      if out[k] ~= nil then out[k] = false else out[k] = name end
    end
  end
  return out
end

local function localMatch(k)
  local roster = BT.roster or {}
  local idx = BT.rosterOfficerIndex
  if BT.rosterOfficerSource == roster and idx and BT.rosterOfficerRealm == O.CanonicalRealm() then
    local name = idx[k]
    if name == false then return true,nil end
    if name and roster[name] and key(name) == k then return true,name end
    return false
  end
  -- Non-production/test callers can supply a roster without an index.
  local found
  for name in pairs(roster) do
    if key(name) == k then
      if found then return true,nil end
      found = name
    end
  end
  return found ~= nil,found
end

-- the signed officers of a guild (names as the list writes them)
function O.NamesOf(guild)
  if not linkedConfig(guild) then return {} end
  if bst() then
    local out = {}
    local names = BT.Trust.RosterNames(guild) or {}
    local localGuild = BT.GuildName()
    -- Load each other signed roster once; ambiguity remains fail-closed.
    local conflicts = {}
    if not BT.SameGuild(guild,localGuild) then
      for _,c in pairs(BT.Config.guilds) do
        if linkedConfig(c.displayName) and not BT.SameGuild(c.displayName,localGuild)
          and not BT.SameGuild(c.displayName,guild) then
          for _,name in ipairs(BT.Trust.RosterNames(c.displayName) or {}) do
            conflicts[name:lower()] = true
          end
        end
      end
    end
    for _,name in ipairs(names) do
      local k = name:lower()
      local exists,localName = localMatch(k)
      if exists then
        if localName and BT.SameGuild(guild,localGuild) and BT.IsOfficerName(localName) then out[#out+1] = name end
      elseif not BT.SameGuild(guild,localGuild) and not conflicts[k] then
        out[#out+1] = name
      end
    end
    return out
  end
  local d = activeDoc()
  if not d or type(guild) ~= "string" then return {} end
  for _, s in ipairs(d.guilds) do
    if s.g:lower() == guild:lower() then return s.names end
  end
  return {}
end

-- the guild (as the signed list writes it) where this name is a signed officer
function O.GuildOf(sender)
  if bst() then
    local k = key(sender)
    if not k or not BT.Trust.Domain() then return nil end
    -- A member of the local guild is known to the game roster, not a remote snapshot.
    local exists,name = localMatch(k)
    if exists then return name and BT.IsOfficerName(name) and BT.GuildName() or nil end
    local found
    for _,c in pairs(BT.Config.guilds) do
      if linkedConfig(c.displayName) and not BT.SameGuild(c.displayName,BT.GuildName())
        and BT.Trust.RosterContains(c.displayName,k) then
        if found and not BT.SameGuild(found,c.displayName) then return nil end
        found = c.displayName
      end
    end
    return found
  end
  local d, k = activeDoc(), key(sender)
  if not d or not k then return nil end
  local found
  for _, s in ipairs(d.guilds) do
    if linkedConfig(s.g) then
      for _, n in ipairs(s.names) do
        if (key(n) or n:lower()) == k then
          if found and not BT.SameGuild(found, s.g) then return nil end
          found = s.g
        end
      end
    end
  end
  return found
end

-- ---------------------------------------------------------------------------
--  Capture: my own guild's officers, from the game's roster (every client of
--  a company guild; kept in the account's saved data so a leader's alt in the
--  other guild provides that guild's list).
-- ---------------------------------------------------------------------------
local function captureRanks(cfg) return BT.CompanyOfficerMaxRank(cfg) end

local function capture()
  local g = BT.GuildName()
  if not BT.db or not g or not BT.HasSisterGuild() or not clean(g, 40) then return end
  local cfg = BT.GuildCfgByName(g)
  if not cfg or cfg.generic then return end
  local maxRank = captureRanks(cfg)
  if maxRank == nil then return end
  local names, hasMaster = {}, false
  for _, m in pairs(BT.roster or {}) do
    local idx = tonumber(m.rankIndex)
    if idx and idx >= 0 and idx == math.floor(idx) and idx <= maxRank then
      local full = O.Full(m.full or m.name)
      if full then names[#names + 1] = full end
      if idx == 0 then hasMaster = true end
    end
  end
  if not hasMaster or #names > MAX_PER_GUILD then return end      -- (roster not loaded yet)
  lowerSort(names)
  BT.db.officerSnap = BT.db.officerSnap or {}
  BT.db.officerSnap[g:lower()] = { guild = g, t = BT.Now(), ranks = maxRank, names = names }
end
O.Capture = capture

local capturePending = false
BT.On("GUILD_ROSTER_UPDATE", function()
  if capturePending then return end
  capturePending = true
  BT.After(2, function()
    capturePending = false
    capture()
  end)
end)

-- the guilds of my company, in Config.lua
local function companyCfgs()
  local mine = BT.CompanyOf(BT.GuildName())
  local out = {}
  if not mine then return out end
  for _, cfg in pairs(BT.Config.guilds) do
    if cfg.company == mine and BT.CompanyOf(cfg.displayName)==mine then out[#out + 1] = cfg end
  end
  table.sort(out, function(a, b) return a.displayName:lower() < b.displayName:lower() end)
  return out
end

local function snapFor(cfg)
  for _, s in pairs((BT.db and BT.db.officerSnap) or {}) do
    local c = type(s) == "table" and s.guild and BT.GuildCfgByName(s.guild)
    if c and c.key == cfg.key and s.ranks == captureRanks(cfg) then return s end
  end
end

local function signedFor(cfg)
  local d = signedDoc()
  for _, s in ipairs((d and d.guilds) or {}) do
    local c = BT.GuildCfgByName(s.g)
    if c and c.key == cfg.key then return s end
  end
end

-- names in a but not in b
local function minus(a, b)
  local set, out = {}, {}
  for _, n in ipairs(b or {}) do set[key(n) or n:lower()] = true end
  for _, n in ipairs(a or {}) do if not set[key(n) or n:lower()] then out[#out + 1] = n end end
  return out
end

-- what would be signed now: per guild of my company, the capture (or, when
-- this PC has none, what the signed list already says)
local function proposal()
  local guilds, notes, from = {}, {}, {}
  for _, cfg in ipairs(companyCfgs()) do
    local s = snapFor(cfg)
    if s then
      guilds[#guilds + 1] = { g = s.guild, names = lowerSort(copy(s.names)) }
      from[s.guild] = s.t or 0
      if BT.Now() - (s.t or 0) > STALE then notes[#notes + 1] = BT.Lf("officers_stale", s.guild) end
    else
      local old = signedFor(cfg)
      if old then guilds[#guilds + 1] = { g = old.g, names = lowerSort(copy(old.names)) } end
      notes[#notes + 1] = BT.Lf("officers_snap_missing", cfg.displayName)
    end
  end
  table.sort(guilds, function(a, b) return a.g:lower() < b.g:lower() end)
  return guilds, notes, from
end

-- did the officers of a guild change since the signed list?
local function changes(cfg)
  local s = snapFor(cfg)
  if not s then return nil end
  local old = signedFor(cfg)
  local added, removed = minus(s.names, old and old.names), minus(old and old.names, s.names)
  if #added == 0 and #removed == 0 then return nil end
  return added, removed
end

-- the Fleet's guilds whose officers changed since the signed list (Handbook)
function O.ChangedGuilds()
  local out = {}
  for _, cfg in ipairs(companyCfgs()) do
    if changes(cfg) then out[#out + 1] = cfg.displayName end
  end
  return out
end
function O.HasList()
  if bst() then
    for _,c in ipairs(companyCfgs()) do
      if not BT.Trust.RosterNames(c.displayName) then return false end
    end
    return BT.Trust.Status().active
  end
  return signedDoc() ~= nil
end

-- ---------------------------------------------------------------------------
--  Sending
-- ---------------------------------------------------------------------------
local lastDump, dumpSeen = 0, {}

function O.Announce()
  if bst() then return end
  if not BT.db then return end
  if not Sec.Allow("officers", "announce", 10) then return end
  local v = O.Version()
  -- (not on the public lobby since 1.3.0-beta3: the Armada and Fleet channels and the guild)
  BT.Comms.Community("OV", v)
  BT.Comms.Fleet("OV", v)
  if BT.InGuild() then BT.Comms.Broadcast("OV", v) end
end

local function dump()
  local d = signedDoc()
  if not d then return end
  if GetTime() - lastDump < 15 then return end
  lastDump = GetTime()
  dumpSeen[d.version] = GetTime()
  local text = body(d.guilds) .. "|" .. d.sig
  local chunks = {}
  for i = 1, #text, CHUNK do chunks[#chunks + 1] = text:sub(i, i + CHUNK - 1) end
  for i, c in ipairs(chunks) do
    BT.Comms.Community("OD", i, #chunks, d.version, c)
    BT.Comms.Fleet("OD", i, #chunks, d.version, c)
    if BT.InGuild() then BT.Comms.Broadcast("OD", i, #chunks, d.version, c) end
  end
end

local function dumpSoon()
  local asked = GetTime()
  BT.After(1 + math.random() * 5, function()
    if (dumpSeen[O.Version()] or 0) >= asked then return end
    dump()
  end)
end

-- ---------------------------------------------------------------------------
--  Signing (a Blacktide officer holding the authority key)
-- ---------------------------------------------------------------------------
local busy = false
local sign                -- (below; not exposed: only through the confirmed Publish)
function O.Publish(done)
  done = done or function() end
  if bst() then done(false,"bst_enabled") return end
  if not Sec.CanSignOfficers() then BT.Print(BT.L.officers_no_key) done(false, "not_authority") return end
  if busy then done(false, "busy") return end
  capture()
  local guilds, notes, from = proposal()
  -- what is about to be signed, and how fresh each roster read is (never sign blind)
  for _, s in ipairs(guilds) do
    local t = from[s.g]
    BT.Print(BT.Lf("officers_signing_guild", s.g, #s.names,
      t and (date and date("%Y-%m-%d %H:%M", t) or "?") or BT.L.officers_from_signed, table.concat(s.names, ", ")))
  end
  for _, n in ipairs(notes) do BT.Print(n) end
  if #guilds == 0 then BT.Print(BT.Lf("officers_failed", reasonText("empty"))) done(false, "empty") return end
  -- the leader confirms what was printed above (skipped only by tests)
  if not O.noConfirm and BT.UI and BT.UI.Menu then
    BT.UI.Menu(BT.L.officers_confirm, {
      { text = BT.L.yes, onClick = function() sign(guilds, done) end },
      { text = BT.L.no, onClick = function() done(false, "cancelled") end },
    })
    return
  end
  sign(guilds, done)
end

function sign(guilds, done)
  done = done or function() end
  if bst() or not Sec.CanSignOfficers() or busy then done(false, "busy") return end
  busy = true
  local version = math.max(BT.Now(), O.Version() + 1)
  local text = canonical(version, guilds)
  BT.Print(BT.L.officers_signing)
  Sec.SignAuthority(text, function(sig, err)
    busy = false
    if bst() then done(false,"bst_enabled") return end
    if not sig or not Sec.VerifyAuthority(text, sig) then
      BT.Print(BT.Lf("officers_failed", reasonText(err or "sign_failed")))
      done(false, err or "sign_failed")
      return
    end
    BT.db.officerDoc = { version = version, guilds = guilds, sig = sig }
    lastDump = 0
    dump()
    BT.Print(BT.Lf("officers_published", version))
    done(true)
  end)
end

-- /bt officers: what is signed, what this PC captured, what changed
function O.Status()
  if bst() then
    local state = BT.Trust.Status()
    BT.Print(BT.Lf("officers_bst_status", reasonText(state.reason)))
    for _,c in ipairs(companyCfgs()) do
      local names = BT.Trust.RosterNames(c.displayName)
      if names then BT.Print(BT.Lf("officers_guild",c.displayName,table.concat(names,", "))) end
    end
    return
  end
  capture()
  local d = signedDoc()
  if d then
    BT.Print(BT.Lf("officers_signed", d.version, date and date("%Y-%m-%d %H:%M", d.version) or "?"))
    for _, s in ipairs(d.guilds) do BT.Print(BT.Lf("officers_guild", s.g, table.concat(s.names, ", "))) end
    local exp = O.ExpiresAt()
    if not exp then BT.Print(BT.L.officers_never_expires)
    elseif O.Expired() then BT.Print(BT.Lf("officers_expired", date and date("%Y-%m-%d", exp) or "?"))
    else BT.Print(BT.Lf("officers_expires", date and date("%Y-%m-%d", exp) or "?", math.ceil((exp - BT.Now()) / DAY))) end
  else
    BT.Print(BT.L.officers_none)
  end
  local any = false
  for _, cfg in ipairs(companyCfgs()) do
    local s = snapFor(cfg)
    if s then
      BT.Print(BT.Lf("officers_snap", s.guild, date and date("%Y-%m-%d", s.t or 0) or "?", s.ranks or 0, #s.names))
      local added, removed = changes(cfg)
      if added then
        any = true
        if #added > 0 then BT.Print(BT.Lf("officers_added", table.concat(added, ", "))) end
        if #removed > 0 then BT.Print(BT.Lf("officers_removed", table.concat(removed, ", "))) end
      end
    else
      BT.Print(BT.Lf("officers_snap_missing", cfg.displayName))
    end
  end
  if any or not d then BT.Print(BT.L.officers_publish_hint) end
end

-- ---------------------------------------------------------------------------
--  Receiving
-- ---------------------------------------------------------------------------
local function fromOk(dist)
  -- (the lobby is still read: 1.3.0-beta1 sent it there; the signature is what counts)
  return dist == "GUILD" or dist == "CHANNEL"
end

BT.Comms.On("OV", function(sender, dist, gk, version)
  if bst() or not fromOk(dist) then return end
  version = tonumber(version) or 0
  local mine = O.Version()
  if version < mine then dumpSoon()                  -- they are behind: send ours
  elseif version > mine then O.Announce() end        -- we are behind: ask (throttled)
end)

local incoming = {}
BT.Comms.On("OD", function(sender, dist, gk, idx, total, version, chunk)
  if bst() or not fromOk(dist) then return end
  idx, total, version = tonumber(idx) or 1, math.min(tonumber(total) or 1, 30), tonumber(version) or 0
  if version <= O.Version() then dumpSeen[version] = GetTime() return end
  if version > BT.Now() + MAX_AHEAD or version < minVersion() then return end
  if not Sec.Allow("officers_od", sender .. ":" .. idx .. ":" .. version, 2) then return end
  local inc = incoming[sender]
  if not inc or inc.version ~= version or inc.total ~= total then
    inc = { version = version, total = total, parts = {}, got = 0 }
    incoming[sender] = inc
    Sec.Cap(incoming, 20, "version")
  end
  if inc.parts[idx] or idx < 1 or idx > total then return end
  inc.parts[idx] = chunk or ""
  inc.got = inc.got + 1
  if inc.got < inc.total then return end
  incoming[sender] = nil
  local text = table.concat(inc.parts, "", 1, inc.total)
  local list, sig = text:match("^(.*)|(%x+)$")
  local guilds = list and parse(list)
  if not guilds then return end
  -- only Blacktide's signature counts (a few checks per sender per minute: CPU)
  if not Sec.Budget("officers_verify:" .. sender, 3, 60) then return end
  if not Sec.VerifyAuthority(canonical(version, guilds), sig) then return end
  BT.db.officerDoc = { version = version, guilds = guilds, sig = sig }
  dumpSeen[version] = GetTime()
end)

-- ---------------------------------------------------------------------------
--  Lifecycle: ask for the newest list; remind the leaders when the officers
--  of a company guild changed since the signed list (once per session).
-- ---------------------------------------------------------------------------
BT.On("PLAYER_LOGIN", function()
  BT.After(18, O.Announce)
  C_Timer.NewTicker(600, function() pcall(O.Announce) end)
  BT.After(40, function()
    if bst() or not BT.HasSisterGuild() or not Sec.IsAuthorityGuild(BT.GuildName()) then return end
    local _, _, rankIndex = GetGuildInfo("player")
    if not rankIndex or rankIndex > 1 then return end       -- (Guild Master and rank 1)
    capture()
    -- expiry: told from officersRemindDays before (and every login once expired)
    local exp = O.ExpiresAt()
    if exp then
      local left = math.ceil((exp - BT.Now()) / DAY)
      if left <= 0 then BT.Print(BT.L.officers_expired_reminder)
      elseif left <= (tonumber(BT.Config.officersRemindDays) or 15) then
        BT.Print(BT.Lf("officers_expiry_reminder", left, date and date("%Y-%m-%d", exp) or "?"))
      end
    end
    for _, cfg in ipairs(companyCfgs()) do
      if changes(cfg) then BT.Print(BT.Lf("officers_reminder", cfg.displayName)) end
    end
  end)
end)

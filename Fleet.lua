local ADDON, BT = ...

-- ============================================================================
--  The Fleet's own channel (1.3.0-beta3). The Fleet (Blacktide and The Tide
--  Rises) shares guild chat, alt claims and officer traffic; none of it goes
--  on the BBG Armada channel, which every allied guild shares. It travels on
--  a channel of its own, with its own name and password:
--    * made by an officer of the Fleet (automatically by a Blacktide officer
--      when the Fleet has none yet, or /bt fleet new to replace it);
--    * passed to the officer's guild on the GUILD channel (FK, from an officer
--      on the roster), and to the other ship's officers by whisper - only to
--      and from officers on the signed list (Officers.CompanyOfficerGuild),
--      who pass it to their own guild;
--    * newest wins, so two made at once settle on one.
--  The password keeps the Fleet's talk inside the Fleet; anyone in the Fleet
--  can read it, as anyone in a guild can read guild chat.
--
--  Who is speaking on it (Fleet.Vouch): a guildmate by my roster; someone of
--  the other ship by its roster as the signed officers passed it (Crew.lua)
--  or by the signed officer list; never by what a message says. Until the
--  other ship's roster has arrived, its members are "unverified".
--
--    FK   rev name password   (GUILD from an officer / whisper between Fleet officers)
--    FKQ  rev                 (GUILD) "send me the Fleet channel"
-- ============================================================================
local F = {}
BT.Fleet = F
local L = BT.L
local Sec = BT.Security

local ROSTER_KEEP = 14 * 86400        -- the other ship's roster counts for membership this long

local function data() return BT.db and BT.db.fleetChan end
function F.ChannelName() local d = data(); return d and d.name or nil end

function F.Id()
  local n = F.ChannelName()
  if not n or not GetChannelName then return nil end
  local id = GetChannelName(n)
  if type(id) == "number" and id > 0 then return id end
  return nil
end

local function validName(n) return type(n) == "string" and #n >= 6 and #n <= 24 and n:match("^BBGF%w+$") ~= nil end
local function validPw(p) return type(p) == "string" and #p >= 8 and #p <= 24 and p:match("^%w+$") ~= nil end

-- ---------------------------------------------------------------------------
--  Joining (hidden from the chat windows like the Armada channels)
-- ---------------------------------------------------------------------------
local joined
local function leave(name)
  if name and LeaveChannelByName and GetChannelName and (tonumber((GetChannelName(name))) or 0) > 0 then
    pcall(LeaveChannelByName, name)
  end
end

function F.Join()
  if not JoinTemporaryChannel or not BT.db then return end
  local d = data()
  local want = (BT.HasSisterGuild() and d and d.name and d.pw) and d.name or nil
  if joined and joined ~= want then leave(joined) end
  joined = want
  if want and not F.Id() then pcall(JoinTemporaryChannel, want, d.pw) end
  if BT.Network and BT.Network.HideChannels then
    BT.After(1, BT.Network.HideChannels)
    BT.After(3, BT.Network.HideChannels)
  end
end

local function store(name, pw, rev, by)
  BT.db.fleetChan = { name = name, pw = pw, rev = rev, by = by }
  F.Join()
end

-- ---------------------------------------------------------------------------
--  Passing it on
-- ---------------------------------------------------------------------------
local fkSeen = 0
local function broadcast()
  local d = data()
  if d and d.name and BT.InGuild() then
    fkSeen = GetTime()
    BT.Comms.Broadcast("FK", d.rev or 0, d.name, d.pw)
  end
end

-- an officer of the other ship met (Ledger's hello): it gets the channel too
function F.OfficerMet(target)
  local d = data()
  if not d or not d.name or not BT.RealOfficerSelf() then return end
  if not Sec.Allow("fleet_fk", target, 300) then return end
  BT.Comms.Paced(target, 1, "FK", d.rev or 0, d.name, d.pw)
end

-- a new channel (any officer of the Fleet; the Blacktide officer does it on
-- their own when the Fleet has none)
function F.New()
  if not BT.HasSisterGuild() or not BT.RealOfficerSelf() then BT.Print(L.fleet_officers_only) return false end
  local rnd = BT.Network.RandomString
  local old = data()
  store("BBGF" .. rnd(9), rnd(14), math.max(BT.Now(), ((old and old.rev) or 0) + 1), BT.me)
  broadcast()
  BT.Print(L.fleet_new_done)
  return true
end

function F.Show()
  if not BT.RealOfficerSelf() then BT.Print(L.fleet_officers_only) return end
  local d = data()
  if not d or not d.name then BT.Print(L.fleet_none) return end
  BT.Print(BT.Lf("fleet_show", d.name, F.Id() and L.fleet_joined or L.fleet_not_joined))
end

local function accept(rev, name, pw)
  rev = tonumber(rev) or 0
  local d = data()
  if rev <= ((d and d.rev) or 0) or rev > BT.Now() + 300 then return false end
  if not validName(name) or not validPw(pw) then return false end
  return rev
end

BT.Comms.On("FK", function(sender, dist, gk, rev, name, pw)
  if not BT.HasSisterGuild() then return end
  if dist == "GUILD" then
    if not BT.IsOfficerName(sender) then return end       -- an officer on my roster
    fkSeen = GetTime()
    local r = accept(rev, name, pw)
    if r then store(name, pw, r, BT.Short(sender)) end
  elseif dist == "WHISPER" then
    -- an officer of the other ship on the signed list, to me (an officer)
    if not BT.RealOfficerSelf() then return end
    local g = BT.Officers.CompanyOfficerGuild(sender)
    if not g or not BT.IsSisterGuild(g) then return end
    if not Sec.Budget("fleet_fk_in:" .. sender, 5, 600) then return end
    local r = accept(rev, name, pw)
    if r then
      store(name, pw, r, BT.Short(sender))
      broadcast()                                         -- (my guild gets it from me)
    end
  end
end)

BT.Comms.On("FKQ", function(sender, dist, gk, rev)
  if dist ~= "GUILD" or not BT.RealOfficerSelf() or not BT.roster[sender] then return end
  local d = data()
  if not d or (d.rev or 0) <= (tonumber(rev) or 0) then return end
  local asked = GetTime()
  BT.After(1 + math.random() * 4, function()
    if fkSeen >= asked - 30 then return end
    if not Sec.Allow("fleet_fkq", "me", 30) then return end
    broadcast()
  end)
end)

-- ---------------------------------------------------------------------------
--  Who is speaking on the Fleet channel: guild, verified
--    my guild by my roster; the other ship by its roster as signed officers
--    passed it (Crew.lua) or the signed officer list; a claim of the other
--    ship while its roster has not arrived yet: unverified. Else: nil.
-- ---------------------------------------------------------------------------
local function sisterRoster(g)
  for k, r in pairs((BT.db and BT.db.crewRoster) or {}) do
    if k:lower() == g:lower() and r.members and (BT.Now() - (r.t or 0)) <= ROSTER_KEEP then return r end
  end
end

function F.Vouch(who, claimed)
  if type(who) ~= "string" then return nil end
  if BT.roster[who] then
    if claimed and not BT.SameGuild(claimed, BT.GuildName()) then return nil end   -- (a guildmate posing as the other ship)
    return BT.GuildName(), true
  end
  local og = BT.Officers and BT.Officers.GuildOf(who)
  if og and BT.IsSisterGuild(og) then return og, true end
  for _, g in ipairs(BT.Crew and BT.Crew.SisterGuilds() or {}) do
    local r = sisterRoster(g)
    if r and r.members[BT.Short(who)] then return g, true end
  end
  if claimed and BT.IsSisterGuild(claimed) then
    if sisterRoster(claimed) then return nil end        -- (its roster is known and you are not on it)
    return claimed, false
  end
  return nil
end

-- the author of a relayed line (a guildmate of the relayer without the addon):
-- on that ship's roster when it is known
function F.Member(g, name)
  if BT.SameGuild(g, BT.GuildName()) then return BT.roster[name] ~= nil end
  local r = sisterRoster(g)
  if not r then return nil end                            -- (can't tell yet)
  return r.members[BT.Short(name)] ~= nil
end

-- ---------------------------------------------------------------------------
--  Lifecycle: join; ask my guild for it; a Blacktide officer makes one when
--  the Fleet has none after a while
-- ---------------------------------------------------------------------------
BT.On("PLAYER_LOGIN", function()
  BT.After(9, F.Join)
  BT.After(22, function()
    if BT.db and BT.HasSisterGuild() and BT.InGuild() then
      local d = data()
      BT.Comms.Broadcast("FKQ", (d and d.rev) or 0)
    end
  end)
  BT.After(95, function()
    if not BT.db or data() or not BT.HasSisterGuild() or not BT.RealOfficerSelf() then return end
    if BT.Links and BT.Links.IsAltGuild(BT.GuildName()) then return end     -- (the main guild's officers make it)
    F.New()
  end)
end)
BT.On("PLAYER_GUILD_UPDATE", function() BT.After(3, F.Join) end)

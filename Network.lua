local ADDON, BT = ...

-- ============================================================================
--  BBG Community: allied guilds sharing chat, announcements and bounties.
--
--  * Every member (of every guild running the addon) joins one hidden chat
--    channel (Config.community). Nothing of it shows in the chat windows.
--  * Each guild keeps its own list of allied guilds, with a color per guild.
--    Only officers can change it; the list is
--    synced to every member of the guild. A guild's messages only show up in
--    guilds that have added it, so an alliance is two guilds adding each other.
--  * Guild chat: what you write in /g is also sent to the channel. Members of
--    allied guilds see it in their guild chat, in a softer green, tagged with
--    your guild name in the color THEIR officers picked.
--  * Officer announcements can go to the whole community (Announce tab).
--    Bounties are shared with the community by default.
--
--  Wire (channel, see Comms.lua):
--    CH  online version ask        hello / "who is here?"
--    GC  part total class full text   guild chat line
--  Wire (guild):
--    CF  rev by idx total name color banners   allied guild list (officers)
--    CQ  rev                                   "send me the list" (login)
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local N = {}
BT.Network = N

-- Colors officers can give each community guild (names are the same in
-- every language). hex in lower case, as stored and sent.
N.PALETTE = {
  { name = "Blood",     hex = "b3141a" },   -- the website's red: the windows' accent when none is chosen
  { name = "Duskstone", hex = "82768f" },
  { name = "Sanguine",  hex = "a65c4e" },
  { name = "Scarlet",   hex = "f86b60" },
  { name = "Ember",     hex = "f99d63" },
  { name = "Aurum",     hex = "e9d28b" },
  { name = "Fel",       hex = "cbed57" },
  { name = "Tidesage",  hex = "48c7ad" },
  { name = "Azure",     hex = "8eeff5" },
  { name = "Cobalt",    hex = "7296ef" },
  { name = "Amethyst",  hex = "c096f6" },
  { name = "Crimson",   hex = "e83e80" },
  { name = "Argentum",  hex = "d5f5ff" },
}

local function cc() return BT.Config.community end
-- The community settings belong to a GUILD (the saved data is shared by all
-- characters of the account, who may be in different guilds).
-- A revision is a non-negative whole server timestamp, within clock skew.
local function channelRevision(value)
  local rev = tonumber(value)
  if not rev or rev < 0 or rev ~= math.floor(rev) or rev > BT.Now() + 300 then return nil end
  return rev
end

local function cfgData()
  local g = BT.GuildName() or "-"
  BT.db.communityByGuild = BT.db.communityByGuild or {}
  local d = BT.db.communityByGuild[g]
  if not d then
    local old = BT.db.community
    if g ~= "-" and old and (old.rev or 0) > 0 and not BT.db.communityMigrated then
      d = old                          -- 0.4 / 0.5 kept a single list
      BT.db.communityMigrated = true
    else
      d = { rev = 0, by = "", allies = {} }
    end
    BT.db.communityByGuild[g] = d
  end
  -- Discard invalid legacy credentials rather than rehabilitating them.
  if d.chan then
    local rev = type(d.chan) == "table" and channelRevision(d.chan.rev)
    if not rev then d.chan = nil else d.chan.rev = rev end
  end
  -- a guild never lists itself (old shared lists could contain it)
  for i = #d.allies, 1, -1 do
    if g ~= "-" and type(d.allies[i].name) == "string" and d.allies[i].name:lower() == g:lower() then table.remove(d.allies, i) end
  end
  return d
end
N.Data = cfgData

-- My guild is part of the BBG Community (the replicated registry says so).
function N.IsApproved()
  return BT.db ~= nil and BT.GuildName() ~= nil and BT.Registry.IsMember(BT.GuildName())
end

-- ---------------------------------------------------------------------------
--  Allied guilds
-- ---------------------------------------------------------------------------
local function findAlly(gname)
  if not gname or not BT.db then return nil end
  local lg = gname:lower()
  for i, a in ipairs(cfgData().allies) do
    if a.name:lower() == lg then return a, i end
  end
  return nil
end

-- A guild is an ally when it is a member of the BBG Community (the registry,-- replicated on every client: one approval by an officer of ANY member guild-- is enough for everybody) and my guild has not blocked it.
local function isMember(gname)
  return BT.Registry.IsMember(gname)
end
N.IsMember = isMember

function N.IsAlly(gname)
  if not gname or gname == "" then return false end
  if not isMember(gname) then return false end
  local a = findAlly(gname)
  return not (a and a.blocked)
end

function N.IsBlocked(gname)
  local a = findAlly(gname)
  return a ~= nil and a.blocked == true
end

function N.AllyColor(gname)
  local a = findAlly(gname)
  local def = cc().defaultAllyColor or "d5f5ff"
  if a and a.color and a.color ~= def and a.color ~= "ffffff" then return a.color end
  return N.GuildColorOf(gname) or def
end

function N.ShowsBanners(gname)
  if not N.IsAlly(gname) then return false end
  local a = findAlly(gname)
  -- full-screen banners from another guild only when an officer of mine
  -- ticked "Show their banners" for it (anyone can post on the channel)
  if BT.IsSisterGuild(gname) and not (a and a.blocked) then return true end   -- (my company's other guild: always)
  return a ~= nil and a.banners == true
end

function N.ColoredGuild(gname)
  return "|cff" .. N.AllyColor(gname) .. "<" .. (gname or "?") .. ">|r"
end

function N.ColorName(hex)
  for _, p in ipairs(N.PALETTE) do if p.hex == hex then return p.name end end
  return "#" .. (hex or "?")
end

local listeners = {}
local function changed()
  for _, fn in ipairs(listeners) do pcall(fn) end
end

-- officers: send the whole list to the guild (banners field: 0 off, 1 on, 2 blocked)
local function sendConfig()
  local d = cfgData()
  local n = #d.allies
  if n == 0 then
    BT.Comms.Broadcast("CF", d.rev, d.by, 0, 0, "", "", 1, d.approved and 1 or 0)
    return
  end
  for i, a in ipairs(d.allies) do
    local flag = a.blocked and 2 or (a.banners == true and 1 or 0)
    BT.Comms.Broadcast("CF", d.rev, d.by, i, n, a.name, a.color, flag, d.approved and 1 or 0)
  end
end

local function edited()
  local d = cfgData()
  d.rev = BT.Now()
  d.by = BT.me
  sendConfig()
  changed()
  BT.After(3, function() BT.Bounty.RequestCommunitySync(true) end)
end

function N.CanEdit() return BT.IsOfficerSelf() end

-- entry in my guild's list (created for community members when an officer
-- changes their color / banners / block)
local function entry(gname)
  local a = findAlly(gname)
  if a then return a end
  a = { name = gname, color = cc().defaultAllyColor or "ffffff", banners = false }
  table.insert(cfgData().allies, a)
  return a
end

-- Approve a guild for the WHOLE community (officers of any member guild).
-- Written to the registry and broadcast: every addon user updates at once.
-- Unblock a guild for my guild (officers), and / or approve it for the WHOLE
-- community: only Blacktide's leaders holding the authority key can do that
-- (the list is signed, see Registry.lua / Security.lua).
function N.AddAlly(gname)
  gname = BT.Security.CleanName(gname, 40)
  if gname == "" or gname:lower() == (BT.GuildName() or ""):lower() then return false end
  local a = findAlly(gname)
  if a and a.blocked and N.CanEdit() then a.blocked = nil; edited() end      -- unblock for my guild
  if not BT.Registry.IsMember(gname) then
    if not BT.Security.CanRule() then
      BT.Print(BT.Lf("community_only_authority", BT.Security.AuthorityGuild() or "?"))
      return false
    end
    BT.Print(BT.L.community_signing)
    BT.Registry.Approve(gname, function(ok)
      BT.Print(ok and BT.Lf("community_signed", gname) or BT.L.community_sign_failed)
    end)
  end
  if BT.db.communitySeen[gname] then BT.db.communitySeen[gname].pending = nil end
  changed()
  return true
end

-- Remove a guild from the WHOLE community (authority key holders only).
function N.RemoveFromCommunity(gname)
  if not BT.Security.CanRule() then return end
  BT.Print(BT.L.community_signing)
  BT.Registry.Remove(gname, function(ok)
    BT.Print(ok and BT.Lf("community_removed", gname) or BT.L.community_sign_failed)
  end)
end
-- Block: my guild stops seeing that guild (chat, banners, bounties).
function N.RemoveAlly(gname)
  if not N.CanEdit() then return end
  entry(gname).blocked = true
  edited()
end

function N.CycleColor(gname, dir)
  if not N.CanEdit() or not N.IsAlly(gname) then return end
  local a = entry(gname)
  local idx = 0
  for i, p in ipairs(N.PALETTE) do if p.hex == a.color then idx = i end end
  if idx == 0 and (dir or 1) < 0 then idx = 1 end           -- (an old color: start at either end)
  idx = (idx - 1 + (dir or 1)) % #N.PALETTE + 1
  a.color = N.PALETTE[idx].hex
  edited()
end

function N.SetColor(gname, hex)
  if not N.CanEdit() then return end
  entry(gname).color = hex
  edited()
end

function N.ToggleBanners(gname)
  if not N.CanEdit() then return end
  local a = entry(gname)
  a.banners = not (a.banners == true)
  edited()
end

-- receiving the list (only lists made by an officer of this guild count)
local pending
BT.Comms.On("CF", function(sender, dist, gk, rev, by, idx, total, name, color, banners, approved)
  if dist ~= "GUILD" then return end
  rev, idx, total = tonumber(rev) or 0, tonumber(idx) or 0, math.min(tonumber(total) or 0, 60)
  -- only a real officer may SEND the list (server roster), whatever "by" says
  if not BT.IsOfficerName(sender) then return end
  N.syncSeen = math.max(N.syncSeen or 0, rev)
  by = BT.Short(by)
  if rev <= cfgData().rev then return end
  if not pending or pending.rev ~= rev then pending = { rev = rev, by = by, total = total, got = 0, list = {}, approved = (approved == "1") } end
  if total > 0 and idx >= 1 and idx <= total and not pending.list[idx] then
    color = (color or ""):match("^%x%x%x%x%x%x$") and color:lower() or (cc().defaultAllyColor or "d5f5ff")
    pending.list[idx] = { name = BT.Clip((name or ""):gsub("|", ""), 40), color = color, banners = banners ~= "0", blocked = (banners == "2") or nil }
    pending.got = pending.got + 1
  end
  if pending.got >= pending.total then
    local d = cfgData()
    local was = d.approved
    d.rev, d.by, d.allies, d.approved = pending.rev, pending.by, {}, pending.approved or nil
    if d.approved and not was and not BT.GuildCfgByName(BT.GuildName()) then
      BT.Print(BT.Lf("community_now_member", BT.GuildName() or "?"))
    end
    for i = 1, pending.total do
      if pending.list[i] and pending.list[i].name ~= "" then d.allies[#d.allies + 1] = pending.list[i] end
    end
    pending = nil
    BT.After(5, function() BT.Bounty.RequestCommunitySync() end)
    changed()
  end
end)

-- ---------------------------------------------------------------------------
--  My guild's own color (officers choose it: Quarterdeck). The whole guild
--  sees announcements and banners in it; other guilds get it in the hello.
--  Wire (guild channel): GK rev hex  (from real officers only)
--                        GKQ rev     (login: "I have this one")
-- ---------------------------------------------------------------------------
local function inPalette(hex)
  for _, p in ipairs(N.PALETTE) do if p.hex == hex then return true end end
  return false
end
N.InPalette = inPalette
-- my guild's choice: a palette color, or "tabard" (the guild tabard's border color)
local function validOwn(v) return v == "tabard" or inPalette(v) end

local function tabardBorder()
  local t = BT.Plates and BT.Plates.MyTabard and BT.Plates.MyTabard()
  local h = t and (t.bd or t.bg)
  return (type(h) == "string" and h:match("^%x%x%x%x%x%x$")) and h:lower() or nil
end

-- what my officers chose ("tabard", a hex, or nil = Config.lua default)
function N.OwnColorChoice()
  local c = cfgData().myColor
  return c and c.hex or nil
end

function N.DefaultGuildColor(gname)
  local t = cc().guildColors or {}
  return gname and t[gname:lower()] or nil
end

-- the color a guild shows itself in: mine (my officers' choice), another
-- guild's (from its hello), else the one in Config.lua
function N.GuildColorOf(gname)
  if not gname then return nil end
  if gname == BT.GuildName() then
    local c = cfgData().myColor
    if c and c.hex == "tabard" then return tabardBorder() or N.DefaultGuildColor(gname) end
    return (c and c.hex) or N.DefaultGuildColor(gname)
  end
  local s = BT.db.communitySeen and BT.db.communitySeen[gname]
  return (s and s.color) or N.DefaultGuildColor(gname)
end
function N.OwnColor() return N.GuildColorOf(BT.GuildName()) end

local gkSeen = 0
local function sendOwnColor()
  local c = cfgData().myColor
  if c and c.hex then BT.Comms.Broadcast("GK", c.rev or 0, c.hex) end
end

function N.SetOwnColor(hex)
  if not N.CanEdit() or not validOwn(hex) then return end
  cfgData().myColor = { hex = hex, rev = BT.Now(), by = BT.me }
  sendOwnColor()
  if N.SayHello then N.SayHello() end
  changed()
  UI.RefreshTheme()                                          -- the windows take the new color
end

function N.CycleOwnColor(dir)
  -- the choices: the guild tabard's border first, then the palette
  local list = { "tabard" }
  for _, p in ipairs(N.PALETTE) do list[#list + 1] = p.hex end
  local cur, idx = N.OwnColorChoice() or N.OwnColor(), 0
  for i, v in ipairs(list) do if v == cur then idx = i end end
  if idx == 0 and (dir or 1) < 0 then idx = 1 end
  idx = (idx - 1 + (dir or 1)) % #list + 1
  N.SetOwnColor(list[idx])
end

BT.Comms.On("GK", function(sender, dist, gk, rev, hex)
  if dist ~= "GUILD" or not BT.IsOfficerName(sender) then return end   -- real officers only
  rev, hex = tonumber(rev) or 0, tostring(hex or ""):lower()
  gkSeen = math.max(gkSeen, rev)
  local c = cfgData().myColor
  if not validOwn(hex) or rev <= ((c and c.rev) or 0) or rev > BT.Now() + 300 then return end
  cfgData().myColor = { hex = hex, rev = rev, by = BT.Short(sender) }
  changed()
  UI.RefreshTheme()
end)

BT.Comms.On("GKQ", function(sender, dist, gk, rev)
  if dist ~= "GUILD" or not BT.IsOfficerSelf() then return end          -- officers answer
  local c = cfgData().myColor
  local mine = (c and c.rev) or 0
  if mine <= (tonumber(rev) or 0) then return end
  BT.After(2 + math.random() * 8, function()
    if gkSeen >= mine then return end                                      -- someone already sent it
    sendOwnColor()
  end)
end)

BT.On("PLAYER_LOGIN", function()
  BT.After(16, function()
    if not BT.InGuild() then return end
    local c = cfgData().myColor
    BT.Comms.Broadcast("GKQ", (c and c.rev) or 0)
    local o = cfgData().officerRank
    BT.Comms.Broadcast("ORQ", (o and o.rev) or 0)
  end)
end)

-- ---------------------------------------------------------------------------
--  Officer ranks of my guild: only the Guild Master and rank 1 choose how far
--  down the guild's ranks "officer" reaches (their own rank names). Everyone
--  else gets it over the guild channel; only real rank 0 / 1 are believed
--  (checked on the server's roster, so it cannot be faked).
--  Stored per guild in cfgData().officerRank = { max, rev, by }.
--    OR  rev max   (guild; from rank 0 / 1)
--    ORQ rev       (login: "I have this one")
-- ---------------------------------------------------------------------------
local function rankIndexOf(name)
  local r = name and BT.roster[name]          -- (exact: see BT.IsOfficerName)
  return r and r.rankIndex or nil
end

-- the choice of my guild (nil = none yet: Config.lua default applies)
function N.OfficerRankChoice()
  if not BT.db or not BT.GuildName() then return nil end
  local o = cfgData().officerRank
  local max = o and tonumber(o.max) or nil
  if not max then return nil end
  -- never the lowest rank of the guild, whatever was sent (once the guild's ranks are known)
  local n = GuildControlGetNumRanks and GuildControlGetNumRanks() or 0
  if n and n > 0 then max = math.min(max, math.max(1, n - 2)) end
  return max
end

-- the guilds of the Fleet: officer ranks fixed in Config.lua (the signed
-- officers list uses the same line), never changed in the game
function N.OfficerRankFixed()
  local cfg = BT.GuildCfgByName(BT.GuildName())
  return cfg ~= nil and cfg.company == "blacktide"
end

-- only the Guild Master and rank 1 may change it
function N.CanSetOfficerRank()
  if not BT.GuildName() or N.OfficerRankFixed() then return false end
  if BT.DevOfficer() then return true end
  local _, _, idx = GetGuildInfo("player")
  return idx ~= nil and idx <= 1
end

-- highest rank that can be an officer: never the lowest rank of the guild
function N.OfficerRankCap()
  local n = GuildControlGetNumRanks and GuildControlGetNumRanks() or 0
  return math.max(1, n - 2)
end

function N.RankName(index)
  local name = GuildControlGetRankName and GuildControlGetRankName((index or 0) + 1)
  if name and name ~= "" then return name end
  for _, m in pairs(BT.roster) do if m.rankIndex == index and m.rank then return m.rank end end
  return "#" .. tostring(index)
end

local orSeen = 0
local function sendOfficerRank()
  local o = cfgData().officerRank
  if o and o.max then BT.Comms.Broadcast("OR", o.rev or 0, o.max) end
end

function N.SetOfficerRank(max)
  max = tonumber(max)
  if not N.CanSetOfficerRank() or not max then return end
  max = math.max(1, math.min(N.OfficerRankCap(), math.floor(max)))
  cfgData().officerRank = { max = max, rev = BT.Now(), by = BT.me }
  sendOfficerRank()
  changed()
end

function N.CycleOfficerRank(dir)
  local cur = BT.OfficerMaxRank()
  local cap = N.OfficerRankCap()
  N.SetOfficerRank(math.max(1, math.min(cap, cur + (dir or 1))))
end

BT.Comms.On("OR", function(sender, dist, tag, rev, max)
  if dist ~= "GUILD" or N.OfficerRankFixed() then return end
  local idx = rankIndexOf(sender)
  if idx == nil or idx > 1 then return end                    -- real rank 0 / 1 only
  rev, max = tonumber(rev) or 0, tonumber(max)
  orSeen = math.max(orSeen, rev)
  local o = cfgData().officerRank
  if not max or max < 1 or max > 9 or max ~= math.floor(max) then return end
  if rev <= ((o and o.rev) or 0) or rev > BT.Now() + 300 then return end
  cfgData().officerRank = { max = max, rev = rev, by = BT.Short(sender) }
  changed()
end)

BT.Comms.On("ORQ", function(sender, dist, tag, rev)
  if dist ~= "GUILD" or not N.CanSetOfficerRank() then return end   -- rank 0 / 1 answer
  local o = cfgData().officerRank
  local mine = (o and o.rev) or 0
  if mine <= (tonumber(rev) or 0) then return end
  BT.After(2 + math.random() * 8, function()
    if orSeen >= mine then return end                                  -- someone already sent it
    sendOfficerRank()
  end)
end)

BT.Comms.On("CQ", function(sender, dist, gk, rev)
  if dist ~= "GUILD" or not BT.IsOfficerSelf() then return end      -- officers answer
  local mine = cfgData().rev
  if mine <= (tonumber(rev) or 0) then return end
  BT.After(2 + math.random() * 8, function()
    if (N.syncSeen or 0) >= mine then return end   -- someone already sent it
    sendConfig()
  end)
end)

-- ---------------------------------------------------------------------------
--  Community channel name + password (officers) - credit: CyberM00
--  Not in the addon's files: officers set it in game and it reaches the guild
--  over the guild's own addon channel (only real officers are believed).
--  Every guild of the community must use the same one: officers agree on it
--  privately (/bt channel show on one side, /bt channel set on the other).
--  Stored per guild in cfgData().chan = { name, pw, rev, by }.
--    CK  rev name password   (guild / whisper, from an officer)
--    KQ  rev                 (guild) "send me the channel" (login)
-- ---------------------------------------------------------------------------
local ALNUM = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789"

local function validChannel(n)
  if type(n) ~= "string" or #n < 4 or #n > 24 or not n:match("^%a%w+$") then return false end
  local l = n:lower()
  if l == cc().lobby:lower() then return false end
  for _, old in ipairs(cc().legacyChannels or {}) do if l == old:lower() then return false end end
  return true
end

local function validPassword(p)
  return type(p) == "string" and #p >= 8 and #p <= 24 and p:match("^%w+$") ~= nil
end

local function randomString(n)
  local mix = math.floor(((debugprofilestop and debugprofilestop()) or 0) * 1000) + (time and time() or 0)
  local out = {}
  for i = 1, n do
    local r = (math.random(0, 1048575) + mix * (i + 1)) % #ALNUM + 1
    mix = math.floor(mix / 3) + math.random(0, 997)
    out[i] = ALNUM:sub(r, r)
  end
  return table.concat(out)
end
N.RandomString = randomString                 -- (Company.lua)

function N.ChannelName()
  if not BT.db or not BT.InGuild() then return nil end
  local c = cfgData().chan
  return c and c.name or nil
end

local ckGuild, ckSentAt
local function lastCK()
  return ckGuild == BT.GuildName() and ckSentAt or -math.huge
end
local function markCK()
  ckGuild, ckSentAt = BT.GuildName(), GetTime()
end
local function sendChannel()
  local c = cfgData().chan
  if not c then return end
  markCK()
  BT.Comms.Broadcast("CK", c.rev or 0, c.name or "", c.pw or "")
end

local function storeChannel(name, pw, rev, by)
  local d = cfgData()
  if name and name ~= "" then d.chan = { name = name, pw = pw, rev = rev, by = by }
  else d.chan = { rev = rev, by = by } end      -- cleared
  N.Join()
  changed()
end

local function nextRev(old) return math.max(BT.Now(), (old and old.rev or 0) + 1) end

function N.SetChannel(name, pw)
  if not N.CanEdit() then BT.Print(L.community_officers_only) return false end
  if not validChannel(name) then BT.Print(L.channel_bad_name) return false end
  if not validPassword(pw) then BT.Print(L.channel_bad_password) return false end
  storeChannel(name, pw, nextRev(cfgData().chan), BT.me)
  sendChannel()
  BT.Print(BT.Lf("channel_set", name))
  BT.Print(L.channel_share_hint)
  return true
end

-- A brand-new random channel: whoever knew the old one is shut out.
function N.NewChannel()
  return N.SetChannel("BBG" .. randomString(9), randomString(14))
end

function N.ClearChannel()
  if not N.CanEdit() then BT.Print(L.community_officers_only) return end
  storeChannel(nil, nil, nextRev(cfgData().chan), BT.me)
  sendChannel()
  BT.Print(L.channel_cleared)
end

function N.ShowChannel()
  if not N.CanEdit() then BT.Print(L.community_officers_only) return end
  local c = cfgData().chan
  if not c or not c.name then BT.Print(L.channel_none) return end
  BT.Print(BT.Lf("channel_show", c.name, c.pw or ""))
end

BT.Comms.On("CK", function(sender, dist, gk, rev, name, pw)
  if dist ~= "GUILD" or not BT.IsOfficerName(sender) then return end
  rev = channelRevision(rev)
  if not rev or rev == 0 then return end
  local cleared = name == nil or name == ""
  if not cleared and not (validChannel(name) and validPassword(pw)) then return end
  if cleared and pw ~= nil and pw ~= "" then return end
  local old = cfgData().chan
  if old and rev < old.rev then return end
  if old and rev == old.rev then
    -- An identical response can satisfy somebody else's pending request.
    if (old.name or "") == (name or "") and (old.pw or "") == (pw or "") then markCK() end
    return
  end
  markCK()
  if cleared then storeChannel(nil, nil, rev, sender) else storeChannel(name, pw, rev, sender) end
end)

-- Coalesce requests, but do not drop a player who logged in after the last
-- broadcast. Recheck the real officer rank and requester before answering.
BT.Comms.On("KQ", function(sender, dist, gk, rev)
  if dist ~= "GUILD" or not BT.RealOfficerSelf() or not BT.roster[sender] then return end
  rev = channelRevision(rev)
  if not rev then return end
  local c = cfgData().chan
  if not c or c.rev <= rev then return end
  local guild, asked = BT.GuildName(), GetTime()
  if not BT.Security.Allow("KQ", guild .. ":" .. sender, 60) then return end
  local wait = math.max(1 + math.random() * 4, 30 - (asked - lastCK()))
  BT.After(wait, function()
    if BT.GuildName() ~= guild or not BT.RealOfficerSelf() or not BT.roster[sender] or lastCK() >= asked then return end
    local current = cfgData().chan
    if current and current.rev > rev then sendChannel() end
  end)
end)

-- ---------------------------------------------------------------------------
--  Who sent it: the guild of a community channel sender - credit: CyberM00
--  BT.db.senderGuild[name] = { g = guild, v = true if read from the game, t }
--    * verified: GetGuildInfo(unit) when the player was targeted, moused
--      over, on a nameplate or in my group. Always wins over a claim.
--    * unverified claims are not persisted; only game observations bind names.
-- ---------------------------------------------------------------------------
local VERIFIED_KEEP, MAX_BINDINGS = 30 * 86400, 1000

local function bindings() return BT.db.senderGuild end

local function liveBinding(name)
  local b = bindings()[name]
  if not b then return nil end
  if not b.v or BT.Now() - (b.t or 0) > VERIFIED_KEEP then
    bindings()[name] = nil
    return nil
  end
  return b
end

-- Returns ok, isOwnGuild.
--   returns ok, own (my guild), verified (false for any unverified contact: a
--   sender never heard before and never seen in the world - believed for now,
--   shown as not verified, and never trusted to put a bounty on the board)
function N.Authenticate(sender, gname)
  if not BT.db or type(sender) ~= "string" or type(gname) ~= "string" or gname == "" then return false end
  if BT.SameGuild(gname, BT.GuildName()) then
    return BT.roster[sender] ~= nil, true, true       -- my guild: the server roster is the proof
  end
  if BT.roster[sender] then return false end          -- a guildmate posing as another guild
  if not N.IsAlly(gname) then return false end
  local b = liveBinding(sender)
  if b then
    if not BT.SameGuild(b.g, gname) then return false end
    return true, false, true
  end
  -- A repeated self-assertion never becomes game-verified.
  return true, false, false
end

-- the guild the GAME showed for this player (seen in the world), or nil
function N.SeenGuildOf(sender)
  local b = type(sender) == "string" and BT.db and BT.db.senderGuild and liveBinding(sender)
  return b and b.v and b.g or nil
end

-- the guild the GAME shows for a visible player (kept only for players that
-- matter: already known senders, or members of an allied guild)
local function verifyUnit(unit)
  if not BT.db or not unit or not BT.U(UnitExists, unit) or not BT.U(UnitIsPlayer, unit) or BT.U(UnitIsUnit, unit, "player") then return end
  local name = BT.UnitFullName(unit)
  if not name or name == "?" then return end
  local first, realm = UnitName(unit)
  if issecretvalue and (issecretvalue(first) or issecretvalue(realm)) then return end
  if type(realm) == "string" and realm ~= "" then
    local mine = (GetNormalizedRealmName and GetNormalizedRealmName()) or ""
    -- Forever returns first name and surname. Only the independent full
    -- character name can confirm that the second value is already included.
    local surname = type(first) == "string" and name == first .. " " .. realm
    if not surname and realm:gsub("[%s%-]", ""):lower() ~= mine:lower() then name = BT.SenderKey(name, realm) end
  end
  if BT.roster[name] then return end
  local guild = GetGuildInfo and GetGuildInfo(unit)
  if type(guild) ~= "string" or guild == "" or (issecretvalue and issecretvalue(guild)) then return end
  local s = bindings()
  if not s[name] and not N.IsAlly(guild) then return end
  s[name] = { g = guild, v = true, t = BT.Now() }
  BT.Security.Cap(s, MAX_BINDINGS, "t")
end
N.VerifyUnit = verifyUnit

BT.On("PLAYER_TARGET_CHANGED", function() verifyUnit("target") end)
BT.On("UPDATE_MOUSEOVER_UNIT", function() verifyUnit("mouseover") end)
BT.On("NAME_PLATE_UNIT_ADDED", function(_, unit) verifyUnit(unit) end)
BT.On("GROUP_ROSTER_UPDATE", function()
  for i = 1, 4 do verifyUnit("party" .. i) end
end)

-- ---------------------------------------------------------------------------
--  Hidden channels: the public lobby and the private community channel
-- ---------------------------------------------------------------------------
local function ourChannels()
  local t = {}
  local lobby = (cc() or {}).lobby
  if lobby then t[#t + 1] = lobby end
  local n = N.ChannelName()
  if n then t[#t + 1] = n end
  local f = type(BT.Fleet) == "table" and type(BT.Fleet.ChannelName) == "function" and BT.Fleet.ChannelName()   -- (the Fleet's own channel: hidden too)
  if f then t[#t + 1] = f end
  return t
end

-- Our channels stay in ONE chat window (the main one) and their lines are
-- hidden by the filter below (noticeFilter). On WoW: Forever a channel that
-- is in no chat window at all gets no addon messages - removing it from every
-- window (as before 1.3.0-beta4) left the Fleet and Armada channels deaf until
-- someone ticked them in the chat settings.
-- Each change to a chat window's channels is a request to the server: done
-- only where needed (a window that has it, a main window that lacks it), only
-- for channels I am in, and at most every 5 seconds - a burst of them is
-- answered "You're doing that too fast" and made joining the channel fail.
local function inWindow(f, name)
  if type(f) ~= "table" or type(f.channelList) ~= "table" then return nil end     -- (can't tell)
  for _, n in ipairs(f.channelList) do
    if type(n) == "string" and n:lower() == name:lower() then return true end
  end
  return false
end
local lastHide = -1e9
local function hideChannel()
  if GetTime() - lastHide < 5 then return end
  lastHide = GetTime()
  local main = DEFAULT_CHAT_FRAME or _G.ChatFrame1
  for _, name in ipairs(ourChannels()) do
    if GetChannelName and (tonumber((GetChannelName(name))) or 0) > 0 then
      if main and inWindow(main, name) ~= true and ChatFrame_AddChannel then pcall(ChatFrame_AddChannel, main, name) end
      -- (still not there: the game's own call underneath, by the window's number)
      if main and inWindow(main, name) ~= true and AddChatWindowChannel and main.GetID then
        pcall(AddChatWindowChannel, main:GetID(), name)
        if type(main.channelList) == "table" and inWindow(main, name) ~= true then table.insert(main.channelList, name) end
      end
      -- Never remove the last working chat assignment while the main window
      -- has not yet confirmed its subscription.
      if inWindow(main,name)==true then
        for i = 1, (NUM_CHAT_WINDOWS or 10) do
          local f = _G["ChatFrame" .. i]
          if f and f ~= main and inWindow(f, name) == true and ChatFrame_RemoveChannel then pcall(ChatFrame_RemoveChannel, f, name) end
        end
      end
    end
  end
end
N.HideChannels = hideChannel                  -- (Company.lua)

-- The game numbers chat channels in the order they are joined: a hidden
-- channel of ours joined before General would take /1 and push General to /5.
-- So ours wait until the game's own channels are in (or a minute after login,
-- for someone who left them all), and ours are moved after theirs if needed.
local loginAt
local function channelList()
  local out = {}
  if not GetChannelList then return out end
  local raw = { pcall(GetChannelList) }
  if not raw[1] then return out end
  for i = 2, #raw, 3 do
    local id, name = raw[i], raw[i + 1]
    if type(id) == "number" and type(name) == "string" and not (issecretvalue and (issecretvalue(id) or issecretvalue(name))) then
      out[#out + 1] = { id = id, name = name }
    end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end
local function isOurs(name)
  for _, n in ipairs(ourChannels()) do if n:lower() == name:lower() then return true end end
  return false
end
function N.WorldChannelsReady()
  if not GetChannelList then return true end         -- (can't tell: never hold a join back)
  for _, c in ipairs(channelList()) do if not isOurs(c.name) then return true end end
  return loginAt ~= nil and GetTime() - loginAt > 60
end
-- ours after the game's own (the chat settings' drag and drop, done once)
function N.ChannelsAfterWorld()
  local swap = C_ChatInfo and C_ChatInfo.SwapChatChannelsByChannelIndex
  if not swap then return false end
  local moved = false
  for _ = 1, 10 do
    local list, first, later = channelList(), nil, nil
    for _, c in ipairs(list) do
      if isOurs(c.name) then first = first or c
      elseif first then later = c; break end
    end
    if not (first and later) then break end
    if not pcall(swap, first.id, later.id) then break end
    moved = true
  end
  if moved and hideChannel then BT.After(1, hideChannel) end
  return moved
end
BT.On("PLAYER_LOGIN", function()
  loginAt = GetTime()
  -- (N.ChannelsAfterWorld is not run by itself: on Forever moving channels may
  -- leave ours out of the chat window, and then it hears nothing)
end)

-- Joining a channel: once, then waiting longer after each try that didn't
-- take (30 s, 1, 2, 4... 10 minutes) - never a burst. (Company.lua too)
local joinTry = {}
local joinLater = {}
local nextJoin = 0
function N.TryJoin(name, pw, stillWanted)
  if not JoinTemporaryChannel or type(name) ~= "string" or name == "" then return false end
  if GetChannelName and (tonumber((GetChannelName(name))) or 0) > 0 then joinTry[name:lower()] = nil return false end
  -- (not before the game's own channels: try again in a few seconds)
  local prior=joinTry[name:lower()]
  if prior and GetTime()<prior.next then return false end
  local delay=not N.WorldChannelsReady() and 5 or nextJoin-GetTime()
  if delay>0 then
    if not joinLater[name:lower()] then
      joinLater[name:lower()] = true
      BT.After(delay, function()
        joinLater[name:lower()] = nil
        if not stillWanted or stillWanted() then N.TryJoin(name, pw, stillWanted) end
      end)
    end
    return false
  end
  local k, now = name:lower(), GetTime()
  local t = joinTry[k]
  if t and now < t.next then return false end
  local wait = t and math.min(t.wait * 2, 600) or 30
  joinTry[k] = { next = now + wait, wait = wait, tries = (t and t.tries or 0) + 1 }
  nextJoin=now+1.5
  if pw then pcall(JoinTemporaryChannel, name, pw) else pcall(JoinTemporaryChannel, name) end
  BT.After(2, hideChannel)
  return true
end
function N.JoinTries(name) local t = joinTry[(name or ""):lower()]; return t and t.tries or 0 end

-- what the game last said about one of our channels (wrong password, too
-- many channels, throttled...): kept before the filter hides it (/bt bridge)
N.channelNotice = {}
local function noteChannelNotice(event, ...)
  if event ~= "CHAT_MSG_CHANNEL_NOTICE" then return end
  local kind, base = select(1, ...), select(9, ...)
  if type(base) ~= "string" or base == "" then base = select(4, ...) end
  if type(kind) ~= "string" or type(base) ~= "string" then return end
  base = base:gsub("^%d+%.%s*", "")
  for _, name in ipairs(ourChannels()) do
    if base:lower() == name:lower() then N.channelNotice[name:lower()] = { kind = kind, t = GetTime() } end
  end
end

-- CHAT_MSG_CHANNEL and its notice/join/leave variants carry the channel
-- identity in args 4 (display name), 8 (local number) and 9 (base name).
-- Never search the message, sender or any other field for a channel name.
local function channelName(value)
  if type(value) ~= "string" or (issecretvalue and issecretvalue(value)) then return nil end
  value = value:gsub("^%d+%.%s*", "")
  return value ~= "" and value:lower() or nil
end
local function isOurChannel(...)
  local base = channelName(select(9, ...))
  local display = channelName(select(4, ...))
  local number = select(8, ...)
  if type(number) ~= "number" or (issecretvalue and issecretvalue(number)) then number = nil end
  for _, name in ipairs(ourChannels()) do
    local expected = channelName(name)
    if expected then
      -- A known base name is authoritative; only fall back when it is absent.
      if base then
        if base == expected then return true end
      elseif display then
        if display == expected then return true end
      elseif number and number > 0 and GetChannelName then
        local ok, id = pcall(GetChannelName, name)
        if ok and type(id) == "number" and not (issecretvalue and issecretvalue(id)) and id == number then return true end
      end
    end
  end
  return false
end

local function noticeFilter(_, event, ...)
  if event~="CHAT_MSG_CHANNEL" and type(BT.Fleet)=="table" and BT.Fleet.IsNoticeChannel then
    local name=channelName(select(9,...)) or channelName(select(4,...))
    if BT.Fleet.IsNoticeChannel(name) then
      pcall(noteChannelNotice,event,...)
      return true
    end
  end
  if isOurChannel(...) then
    pcall(noteChannelNotice, event, ...)
    return true
  end
  return false
end

local function askHello(ask)
  local online = 0
  for _, m in pairs(BT.roster) do if m.online then online = online + 1 end end
  local t = (BT.Plates and BT.Plates.MyTabard()) or {}
  local users, total = BT.AddonUsers()
  BT.Comms.Community("CH", online, BT.Config.version, ask and "?" or "", t.emblem or 0, t.bg or "", t.bd or "", t.ec or "", N.OwnColor() or "",
                     users, total, BT.Ruleset() or "", BT.Faction() or "", t.style or "")
end
function N.SayHello() if BT.Comms.CommunityId() then askHello(false) end end

local joinedName
local function leave(name)
  if name and LeaveChannelByName and GetChannelName and (tonumber((GetChannelName(name))) or 0) > 0 then
    pcall(LeaveChannelByName, name)
  end
end

function N.Join()
  if not JoinTemporaryChannel then return end
  local want = N.ChannelName()
  local c = BT.InGuild() and cfgData().chan or nil
  -- the old public channel (its password was in the source)
  for _, old in ipairs(cc().legacyChannels or {}) do
    if not want or old:lower() ~= want:lower() then leave(old) end
  end
  -- the officers set a new channel: leave the old one
  if joinedName and joinedName ~= want then leave(joinedName) end
  joinedName = want
  -- lobby: everybody (players without a guild send join requests there)
  if not BT.Comms.LobbyId() then N.TryJoin(cc().lobby) end
  -- community: only members, once an officer set it
  if want and c and c.pw and not BT.Comms.CommunityId() then
    N.TryJoin(want, c.pw, function()
      return BT.InGuild() and N.ChannelName()==want and cfgData().chan==c
    end)
  end
  BT.After(1, hideChannel)
  BT.After(3, function()
    hideChannel()
    if BT.Comms.CommunityId() then askHello(true) end
    if BT.Comms.LobbyId() then N.AskMembership() end
    if N.AskShare then BT.After(5, N.AskShare) end
    changed()
  end)
end

local lastGuild, guildEpoch
guildEpoch = 0
local function askGuildAfter(delay, guild)
  local epoch = guildEpoch
  BT.After(delay, function()
    local current = BT.GuildName()
    if guildEpoch ~= epoch or (guild and current ~= guild) or not current or not IsInGuild or not IsInGuild() then return end
    local d = cfgData()
    BT.Comms.Broadcast("CQ", d.rev)
    BT.Comms.Broadcast("KQ", d.chan and d.chan.rev or 0)
  end)
end

BT.On("PLAYER_LOGIN", function()
  lastGuild = BT.GuildName()
  local register=(ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
  if register then
    for _, ev in ipairs({ "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER", "CHAT_MSG_CHANNEL",
                          "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE" }) do
      pcall(register, ev, noticeFilter)
    end
  end
  -- (someone may untick our channels in the chat settings: put them back, quietly)
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(15, hideChannel) end
  BT.After(8, N.Join)
  askGuildAfter(20, lastGuild)
  BT.After(30, function()
    local now = BT.Now()
    for g, s in pairs(BT.db.communitySeen) do
      if now - (s.t or 0) > (N.IsAlly(g) and 60 or 7) * 86400 then BT.db.communitySeen[g] = nil end
    end
  end)
end)
BT.On("PLAYER_GUILD_UPDATE", function()
  -- Repeated roster events are not new memberships. Bind the deferred request
  -- to this membership, even if the player leaves and rejoins the same guild.
  local g = BT.GuildName()
  if g ~= lastGuild then
    lastGuild = g
    guildEpoch = guildEpoch + 1
    if g then askGuildAfter(20, g) end
  elseif BT.Comms.CommunityId() and BT.Comms.LobbyId() then return end
  BT.After(3, N.Join)
end)

-- hello: remember which guilds are around; one member per guild answers
local helloPending = {}
BT.Comms.On("CH", function(sender, dist, gk, online, version, ask, emblem, bg, bd, ec, color, users, total, ruleset, faction, style)
  if dist ~= "CHANNEL" then return end
  local g = BT.Comms.fromGuild
  if BT.Comms.fromOwn then
    helloPending.cancel = true          -- a guildmate is already answering
    return
  end
  if not BT.Security.Allow("hello", sender, 20) then return end   -- one hello per player every 20 s
  version = tostring(version or ""):match("^%d+%.%d+%.%d+%-?%a*%d*$") or "?"
  -- only guilds of the community send hellos (the addon is locked for others)
  BT.db.communitySeen[g] = { t = BT.Now(), online = tonumber(online) or 0, version = version, last = sender }   -- (a hello never grants membership: only the signed list does)
  color = tostring(color or ""):lower()
  -- the color that guild chose for itself (a palette color, or its tabard's)
  if color:match("^%x%x%x%x%x%x$") then BT.db.communitySeen[g].color = color end
  -- how many of its members have the addon (newer versions send it)
  users, total = tonumber(users), tonumber(total)
  if users and total and total >= 1 and total <= 1000 and users >= 0 and users <= total then
    BT.db.communitySeen[g].users, BT.db.communitySeen[g].total = math.floor(users), math.floor(total)
  end
  -- what that guild says it is (shown by /bt armada; a hello proves nothing)
  BT.db.communitySeen[g].ruleset = ({ PVE = 1, PVP = 1, RP = 1, RPPVP = 1, HC = 1 })[ruleset or ""] and ruleset or nil
  BT.db.communitySeen[g].faction = (faction == "Horde" or faction == "Alliance") and faction or nil
  if BT.Plates then BT.Plates.StoreTabard(g, emblem, bg, bd, ec, style) end
  changed()
  if ask == "?" then
    helloPending.cancel = false
    BT.After(1 + math.random() * 6, function()
      if helloPending.cancel then return end
      helloPending.cancel = true
      askHello(false)
    end)
  end
end)

-- ---------------------------------------------------------------------------
--  Guild chat bridge
-- ---------------------------------------------------------------------------
local function bstChat() return type(BT.Trust)=="table" and BT.Trust.Enabled() end
local function chatShade()
  local c = cc().chatColor or { 0.55, 0.92, 0.62 }
  return c[1], c[2], c[3]
end

-- Prints one community line in every chat window that shows guild chat.
-- via: the member who passed on a line of a guildmate without the addon
-- The REAL sender is always shown (a roleplay name only beside it: it is
-- whatever the sender's addon says); "via X" when a member passed the line
-- on; "(?)" when the Fleet could not verify the speaker yet (Fleet.Vouch).
function N.RelayMarker(via)
  if type(via) ~= "string" or via == "" then return "" end
  -- The transport sender is normally a game-provided name. Never build
  -- hyperlink markup from a value with separators or control characters.
  if #via > 80 or via:find("[|%c:%[%]]") then return " |cff978f9a" .. L.chat_relayed .. "|r" end
  local label = BT.db and BT.db.chatBridgeFullName == true and BT.Lf("chat_relayed_by", via) or L.chat_relayed
  return " |cff978f9a|Hplayer:" .. via .. "|h" .. label .. "|h|r"
end

-- Keep the game identity in the link. Only the visible label is cosmetic.
function N.ChatAuthor(sender,class,full,unverified,icons,remoteRace,remoteSex)
  if type(sender)~="string" or #sender>80 or sender=="" or sender:find("[|%c:%[%]]") then return "?" end
  local rp,hex,race,sex
  if not unverified and BT.ChatProfile then
    rp,hex,race,sex=BT.ChatProfile(sender)
  end
  local label=not unverified and (rp or full)
  if type(label)=="string" then
    label=BT.Trim(BT.Clip(label:gsub("[|%c%[%]:]",""),rp and 120 or 40))
  end
  if not label or label=="" then label=sender end
  local color=type(hex)=="string" and hex:match("^%x%x%x%x%x%x$") and ("|cff"..hex) or BT.ClassHex(class)
  if not unverified and remoteRace and remoteSex then race,sex=remoteRace,remoteSex end
  local prefix=icons and BT.ChatIcons and BT.ChatIcons(class,race,sex) or ""
  return prefix..color.."|Hplayer:"..sender.."|h["..label.."]|h|r"
end

do
-- Use configured identities only. Same-ruleset messages stay compact.
function N.RulesetPrefix(guild)
  local cfg=BT.GuildCfgByName(guild)
  local rule=cfg and cfg.ruleset
  local mine=rule and BT.Ruleset and BT.Ruleset()
  if mine and rule~=mine and (rule=="HC" or rule=="RPPVP" or rule=="PVP" or rule=="PVE" or rule=="RP") then
    return "|cffb89a62["..rule.."]|r "
  end
  return ""
end
local function printChat(gname,link,text)
  local ok, processed = pcall(BT.Emblem.Process, text)
  if ok and processed then text = processed end
  local line = N.RulesetPrefix(gname) .. "|cff" .. N.AllyColor(gname) .. "[" .. gname .. "]|r " .. link .. ": " .. text
  local r, g, b = chatShade()
  local shown = false
  for i = 1, (NUM_CHAT_WINDOWS or 10) do
    local f = _G["ChatFrame" .. i]
    if f and ChatFrame_ContainsMessageGroup and ChatFrame_ContainsMessageGroup(f, "GUILD") then
      f:AddMessage(line, r, g, b)
      shown = true
    end
  end
  if not shown and DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(line, r, g, b) end
end

-- Native chat cannot replace a printed line. Briefly hold display only,
-- preserving order without delaying receipt, deduplication or forwarding.
local waiting = {}
local function flushChat()
  if BT.CompanyChatPaused and BT.CompanyChatPaused() then for i=#waiting,1,-1 do waiting[i]=nil end; return end
  while waiting[1] do
    local msg=waiting[1]
    if msg.scope==N.CompanyChatScope() and msg.guild==BT.GuildName() then
      local text,missing=BT.Security.RefreshChatItems(msg.text)
      if missing and GetTime()<msg.deadline then
        BT.After(.2,flushChat)
        return
      end
      if text~=msg.text then N.MarkShown(msg.g,msg.sender,text) end
      printChat(msg.g,msg.link,text)
    end
    table.remove(waiting,1)
  end
end

function N.ShowChat(gname, sender, class, full, text, via, unverified, race, sex)
  N.MarkShown(gname, sender, text)
  if via and (not class or class=="") and type(BT.Crew)=="table" and BT.Crew.ChatClass then
    class=BT.Crew.ChatClass(gname,sender) or class
  end
  if BT.IsSisterGuild(gname) then N.AddFleetLine(gname,sender,class,text,unverified,via,full,race,sex) end
  local link=N.ChatAuthor(sender,class,full,unverified)
  if via then link = link .. N.RelayMarker(via) end
  if unverified then link = link .. " |cffb89a62(?)|r" end
  if not unverified and BT.IsSisterGuild(gname) and type(BT.Mentions)=="table" then
    text=BT.Mentions.Render(text,sender,true)
  end
  if #waiting==0 and not BT.Security.LinksPending(text) then return printChat(gname,link,text) end
  waiting[#waiting+1]={g=gname,sender=sender,link=link,text=text,scope=N.CompanyChatScope(),
    guild=BT.GuildName(),deadline=GetTime()+3}
  if #waiting==1 then BT.After(.1,flushChat)
  elseif #waiting>=32 then
    local first=table.remove(waiting,1)
    if first.scope==N.CompanyChatScope() and first.guild==BT.GuildName() then
      printChat(first.g,first.link,first.text)
    end
  end
end
end

local MAXPART = 150
local function splitParts(text)
  local parts, rest = {}, text
  while #rest > 0 and #parts < 3 do
    local p = BT.Clip(rest, MAXPART)
    if p == "" then break end
    parts[#parts + 1] = p
    rest = rest:sub(#p + 1)
  end
  return parts
end

-- ---------------------------------------------------------------------------
--  Company guild chat (1.3): the guilds of one company (Blacktide and The Tide
--  Rises) read each other's guild chat, always - no opt-out (decided by the
--  Guild Master and officers). Sent as "GP" (older versions drop it, so it
--  never reaches guilds outside the company); officer chat never goes.
--  Lines of members WITHOUT a 1.3 addon are passed on too, by ONE member with
--  the addon: the online member with a 1.3 addon whose name sorts first;
--  receivers also drop a line they already showed (two relayers that don't
--  see the same roster).
--    GP  part total class full text author relayed
-- ---------------------------------------------------------------------------
N.gpStats = { heard = 0, verified = 0, unverified = 0, senders = {} }    -- (/bt bridge)
-- Company chat captured during this session. WhisperLink manages optional local retention.
N.fleetLog = {}
local logListeners = {}
function N.CompanyChatScope()
  if not BT.HasSisterGuild() or type(BT.CompanyOf) ~= "function" or type(BT.Identity) ~= "function" then return end
  local company = BT.CompanyOf(BT.GuildName())
  if not company then return end
  if bstChat() then
    local domain = BT.Trust.Domain()
    if domain then return "bst:" .. domain end
    return
  end
  return "legacy:" .. BT.Identity(company)
end
function N.OnFleetLog(fn) logListeners[#logListeners + 1] = fn end
function N.AddFleetLine(g, author, class, text, unverified, via, full, race, sex, preview)
  if not BT.HasSisterGuild() or type(text) ~= "string" or text == "" then return end
  local log = N.fleetLog
  log[#log + 1] = { t = GetTime(), at = BT.Now(), g = g, author = author, class = class, text = text,
    race = race, sex = sex, preview = preview, unverified = unverified and true or nil, via = via, full = not unverified and full or nil, scope = N.CompanyChatScope() }
  if #log > 400 then table.remove(log, 1) end
  for _, fn in ipairs(logListeners) do pcall(fn, log[#log]) end
end
N.relayStats = { sent = 0 }
N.loadedAt = GetTime and GetTime() or 0
local COMPANY_MIN = "1.3.0-beta3"           -- the first version that sends its own GP lines on the Fleet channel
-- A version number is not evidence of a working BST channel. Heartbeats
-- are guild-local, short-lived and bound to the current channel generation.
local readyPeers={}
local readiness = {relayPeers={}}
local function readyStamp()
  if not BT.Fleet or not BT.Fleet.TrustStamp or not BT.Fleet.Id or not BT.Fleet.Id() then return nil end
  local stamp=BT.Fleet.TrustStamp()
  if not stamp then return nil end
  if stamp~=readiness.stamp then readiness.stamp,readiness.digest=stamp,BT.Security.SHA256(stamp) end
  return readiness.digest
end
function N.CompanyCapable(name)
  if BT.IsMe(name) then return true end
  local p=readyPeers[name]
  return p and GetTime()-p.at<=45 and p.guild==BT.GuildName() or false
end
local function readyPeer(name,stamp)
  if stamp==nil then stamp=readyStamp() end
  if not stamp then return false end
  if BT.IsMe(name) then return true end
  local p=readyPeers[name]
  return p and p.stamp==stamp and N.CompanyCapable(name) or false
end
BT.Comms.On("CG2",function(sender,dist,gk,stamp)
  if not bstChat() or dist~="GUILD" or not BT.roster[sender]
    or type(stamp)~="string" or (#stamp~=64 and stamp~="-")
    or (stamp~="-" and not stamp:match("^[0-9a-f]+$")) then return end
  readyPeers[sender]={stamp=stamp,at=GetTime(),guild=BT.GuildName()}
  BT.Security.Cap(readyPeers,1000,"at")
end)
-- A client that just logged in or reloaded has heard nobody's heartbeat yet
-- and would take itself for the relay and the bridge beside the real ones.
-- It stands aside until it has listened for longer than one heartbeat round.
local LISTEN_FIRST = 20
function N.Listening() return GetTime() - (readiness.since or N.loadedAt or 0) < LISTEN_FIRST end
function N.Arrived() readiness.since = GetTime() end       -- (logged in, reloaded, or joined this guild)
local function relayReady(name,stamp,localReady)
  if stamp==nil then stamp=readyStamp() or false end
  if not readyPeer(name,stamp) then return false end
  if BT.IsMe(name) then
    if N.Listening() then return false end
    if localReady~=nil then return localReady end
    local state=type(BT.ChatRelay)=="table" and BT.ChatRelay.State()
    return state=="active" or state=="forever"
  end
  local p=readiness.relayPeers[name]
  return p and p.stamp==stamp and GetTime()-p.at<=45 or false
end
BT.Comms.On("CR2",function(sender,dist,gk,stamp)
  if not bstChat() or dist~="GUILD" or not BT.roster[sender] or type(stamp)~="string" then return end
  if stamp=="-" then readiness.relayPeers[sender]=nil;return end
  if #stamp~=64 or not stamp:match("^[0-9a-f]+$") then return end
  readiness.relayPeers[sender]={stamp=stamp,at=GetTime()}
  BT.Security.Cap(readiness.relayPeers,1000,"at")
end)
local function announceReady()
  if bstChat() and BT.InGuild() then
    local stamp=readyStamp()
    BT.Comms.Broadcast("CG2",stamp or "-")
    BT.Comms.Broadcast("CR2",stamp and relayReady(BT.me,stamp) and stamp or "-")
  end
end
BT.On("PLAYER_LOGIN",function()
  readiness.guild=BT.GuildName()
  N.Arrived()
  BT.After(15,announceReady)
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(15,announceReady) end
end)
BT.On("PLAYER_GUILD_UPDATE",function()
  local guild=BT.GuildName()
  if guild~=readiness.guild then
    readyPeers={}
    readiness.relayPeers={}
    readiness.guild=guild
    N.Arrived()
    BT.After(2,announceReady)
  end
end)

local function sendsOwnGP(name)
  if bstChat() then return readyPeer(name) end
  if BT.IsMe(name) then return true end
  local v = (BT.db.versions or {})[BT.Short(name)]
  return v ~= nil and BT.HasAddon(name) and BT.Comms.VersionAtLeast(v, COMPANY_MIN)
end
-- am I the one who passes on lines of guildmates without the addon?
function N.RelayPaused()
  return type(BT.Links)=="table" and BT.Links.RelayAllowed and not BT.Links.RelayAllowed()
end

local function relayCandidate(localReady,resolved)
  if N.RelayPaused() then return end
  -- Resolve the channel once per synchronous election. Never reuse it
  -- across events, policy changes or deferred sends.
  local secure=bstChat()
  local stamp=secure and (resolved or readyStamp())
  if secure and not stamp then return end
  local best
  for name, m in pairs(BT.roster) do
    if m.online and (not best or name < best)
      and (secure and relayReady(name,stamp,localReady) or not secure and sendsOwnGP(name))
      and not (BT.ChatAuthorBlocked and BT.ChatAuthorBlocked(BT.GuildName(), name)) then best = name end
  end
  return best
end

function N.RelayCandidateName()
  if not BT.InGuild() or not BT.HasSisterGuild() or not BT.Fleet or not BT.Fleet.Id()
    or (BT.CompanyChatPaused and BT.CompanyChatPaused()) then return end
  if type(BT.ChatRelay)=="table" then
    local state=BT.ChatRelay.State()
    if state~="active" and state~="forever" then return end
    return relayCandidate(true)
  end
  return relayCandidate()
end
local function iRelay()
  if N.RelayPaused() then return false end
  local secure=bstChat()
  local stamp=secure and readyStamp()
  if secure and (not stamp or not relayReady(BT.me,stamp)) then return false end
  local best = relayCandidate(secure,stamp)
  return best == nil or BT.IsMe(best)
end

local msgSeq=0
-- Older GP2 receivers discard the RP field on relays. Only use it for
-- cosmetic data, never for a relayed name or a player identifier.
local function relayPortrait(author,guid)
  local race,sex
  if guid and GetPlayerInfoByGUID then
    local ok,_,_,_,file,gender=pcall(GetPlayerInfoByGUID,guid)
    if ok and not (issecretvalue and (issecretvalue(file) or issecretvalue(gender))) then
      race,sex=file,gender
    end
  end
  if (not race or not sex) and BT.ChatProfile then
    local _,_,file,gender=BT.ChatProfile(author)
    race,sex=file,gender
  end
  if type(race)=="string" and #race<=24 and race:match("^%a+$") and (sex==2 or sex==3) then
    return "R1:"..race..":"..sex
  end
  return ""
end

-- One speaker, however the game spelled the name on each route. Forever
-- characters have two names, and a name can arrive as "First Last",
-- "First Last-Realm", "First-Last" (the surname in the realm field) or
-- "First". Split into the first name and whatever follows; two spellings are
-- the same speaker when the first names match and the rest matches or one of
-- them has none. "First-Other" and "First Last" stay two people, and so do
-- "First Last" and "First Last-Other" (the same names on another realm; my
-- own realm never reaches here, BT.Short and Officers.Full drop it).
local function nameParts(name)
  if type(name) ~= "string" then return "", "" end
  local s = name:match("^%s*(.-)%s*$"):lower()            -- (plain string work only: also runs in the test sandboxes)
  local first, rest = s:match("^([^%s%-]+)[%s%-]*(.*)$")
  if not first then return s, "" end
  local last, tail = rest:match("^([^%s%-]+)%-([^%s%-]+)$")
  if last and last == tail then rest = last end          -- ("First Last-Last")
  return first, (rest:gsub("[%s%-]", ""))
end
local function sameSpeaker(a, b) return a == b or a == "" or b == "" end
N.NameParts, N.SameSpeaker = nameParts, sameSpeaker

-- A guildmate's own addon heard sending chat on the Company channel: proof,
-- stronger than a heartbeat or a remembered version, that it sends its own
-- lines there. Evidence only, taken before the sender is authenticated
-- (Comms): it can delay or cancel my relay of that member's line, nothing
-- else, and never takes part in choosing the relay or the bridge (every
-- client must agree on those).
local EVIDENCE_FOR, RELAY_HOLD = 600, 2
local heardDirect, directFrames, directLines = {}, {}, {}
-- Only a complete direct message can cancel one corresponding relay.
function N.DirectFrame(who,id,part,total,payload,size)
  part,total=tonumber(part),tonumber(total)
  if type(id)~="string" or #id>36 or not id:match("^%d+%-%d%d%d%d%d%d%-%d+$")
    or not part or not total or part<1 or part>total or total>6 or part%1~=0 or total%1~=0
    or type(payload)~="string" or #payload>180 then return end
  if size and (not tonumber(size) or tonumber(size)<1 or tonumber(size)>600 or not BT.Compression) then return end
  local key=who.."|"..id.."|"..tostring(size)
  local now=GetTime()
  local f=directFrames[key]
  if not f then
    f={at=now,parts={},n=0,total=total}
    directFrames[key]=f
    BT.Security.Cap(directFrames,64,"at")
  end
  if now-f.at>4 or f.total~=total or f.parts[part] then return end
  f.parts[part],f.n=payload,f.n+1
  if f.n==total then
    local body=table.concat(f.parts)
    if size then
      if not BT.Security.Budget("chat_inflate:"..who,40,60) then return end
      body=BT.Compression.Unpack(body,tonumber(size))
      if type(body)~="string" then return end
    end
    local author,text=body:match("^([^|]+)|[^|]*|[^|]*|0|(.+)$")
    if author and BT.Officers.Full(who)==author then N.HeardDirect(who,text) end
  end
end
function N.HeardDirect(who,text)
  if type(who) ~= "string" or BT.IsMe(who) then return end
  local first, rest = nameParts(who)
  if first == "" then return end
  local now = GetTime()
  if text then
    directLines[#directLines+1]={first=first,rest=rest,text=text,at=now,guild=BT.GuildName()}
    if #directLines>64 then table.remove(directLines,1) end
  end
  local b = heardDirect[first]
  if not b then
    b = { rests = {}, n = 0 }
    heardDirect[first] = b
  end
  if b.rests[rest] == nil then
    if b.n >= 8 then b.rests, b.n = {}, 0 end
    b.n = b.n + 1
  end
  b.rests[rest], b.at = now, now
  BT.Security.Cap(heardDirect, 1000, "at")
end
-- Cancelling a relay can lose a line, so this is stricter than matching two
-- copies for display: a spelling with the first name alone counts only when
-- one guildmate has that first name.
local function directSince(who, t, text)
  local first, rest = nameParts(who)
  local b = heardDirect[first]
  if not b then return false end
  local alone
  for r, at in pairs(b.rests) do
    if at >= t then
      local function matches()
        if not text then return true end
        for i,line in ipairs(directLines) do
          if line.at>=t and line.guild==BT.GuildName() and line.first==first and line.rest==r and line.text==text then
            table.remove(directLines,i)
            return true
          end
        end
      end
      if r == rest and matches() then return true end
      if r == "" or rest == "" then
        if alone == nil then
          local n = 0
          for name in pairs(BT.roster) do
            if nameParts(name) == first then n = n + 1 end
          end
          alone = n == 1
        end
        if alone and matches() then return true end
      end
    end
  end
  return false
end

local function sendCompany(text, author, class, full, relayed, guid, at)
  if N.RelayPaused() then return end
  if BT.CompanyChatPaused and BT.CompanyChatPaused() then return end
  if BT.ChatAuthorBlocked and BT.ChatAuthorBlocked(BT.GuildName(), author) then return end
  local send = BT.Comms.Fleet
  if relayed and type(BT.ChatRelay) == "table" then
    send = BT.Comms.RelaySender and BT.Comms.RelaySender(author) or BT.Comms.FleetRelayed
  end
  if bstChat() then
    if not BT.Fleet.TrustStamp() then return end
    if relayed then full=relayPortrait(author,guid) end
    author=BT.Officers.Full(author)
    if not author then return end
    local role=BT.Clip((full or ""):gsub("[%c|%^]"," "),40)
    local body=table.concat({author,class or "",role,relayed and "1" or "0",(BT.Clip(text,450):gsub("%^"," "))},"|")
    local parts={}
    while #body>0 do
      local p=BT.Clip(body,120)
      parts[#parts+1]=p;body=body:sub(#p+1)
    end
    if #parts>6 then return end
    msgSeq=msgSeq+1
    -- (a held relay keeps the time the line was said: receivers match copies on it)
    local id=tostring(at or BT.Now()).."-"..tostring(math.random(100000,999999)).."-"..tostring(msgSeq)
    if type(BT.ChatTransport)=="table" and BT.ChatTransport.Send(id,parts,relayed,author) then return end
    for i,p in ipairs(parts) do send("GP2",id,i,#parts,p) end
    return
  end
  local parts = splitParts(text)
  for i, p in ipairs(parts) do
    send("GP", i, #parts, class or "", full or "", p, author, relayed and "1" or "")
  end
end

BT.On("CHAT_MSG_GUILD", function(_, text, author, ...)
  if type(text) ~= "string" or (issecretvalue and (issecretvalue(text) or issecretvalue(author))) then return end
  text = text:gsub("|0$", "")
  local who = BT.Short(author)
  if type(BT.Fleet)=="table" and BT.Fleet.CheckPublicCopy then BT.Fleet.CheckPublicCopy(who,text) end
  if N.LooksBridged(text) and BT.CompanyChatPaused and BT.CompanyChatPaused() then return end
  local copy=N.IsRelayCopy and N.IsRelayCopy(text,who)
  if not copy and type(BT.Mentions)=="table" then BT.Mentions.Render(text,who,true) end
  local linked=not copy and BT.HasSisterGuild()
  if linked then
    local m = BT.roster[who]
    local clean = BT.Security.CleanChat(text)
    N.RememberGuildLine(who, clean)
    N.AddFleetLine(BT.GuildName(), who, m and m.class, clean, false)
  end
  if BT.IsMe(who) and N.BridgedByMe(text) then return end      -- (a line I wrote for the other ship's members)
  if not linked then return end
  if BT.CompanyChatPaused and BT.CompanyChatPaused() then return end
  -- A copy written by a bridge I do not know yet (I just logged in and have
  -- not heard its version) still has the copy's shape: never sent back.
  if not BT.IsMe(who) and N.LooksBridged(text) then return end
  if BT.IsMe(who) then
    local _, class = UnitClass("player")
    local full = BT.MyFullName()
    if full == BT.me then full = "" end
    -- my company's other guild: always
    sendCompany(text, who, class, full, false)
    return
  end
  -- a guildmate without a 1.3 addon: passed on to my company's other guild by one of us
  if BT.roster[who] and not sendsOwnGP(who) and iRelay() then
    local guard=type(BT.ChatRelay)=="table" and BT.ChatRelay.Guard()
    if type(BT.ChatRelay)=="table" and not guard then return end
    local guid=select(10,...) -- CHAT_MSG_GUILD argument 12
    if issecretvalue and issecretvalue(guid) then guid=nil end
    local class = BT.roster[who].class
    guid = guid or BT.roster[who].guid
    local function pass(at)
      sendCompany(text, who, class, "", true, guid, at)
      N.relayStats.sent, N.relayStats.at = N.relayStats.sent + 1, GetTime()
    end
    -- I am missing this member's heartbeat, yet it has the addon (a version on
    -- record, or its addon heard on the Company channel lately): it just
    -- logged in, I did, or a heartbeat was lost, and it most likely sends
    -- this line itself. Wait for that copy and pass the line on only if none
    -- comes. Allow one second of reordering between channel and guild events.
    local heard = GetTime()
    if bstChat() and (BT.HasAddon(who) or directSince(who, heard - EVIDENCE_FOR)) then
      local said,guild,stamp = BT.Now(),BT.GuildName(),BT.Fleet.TrustStamp()
      local expected=BT.Clip(text,450):gsub("%^"," ")
      BT.After(RELAY_HOLD, function()
        if guild~=BT.GuildName() or stamp~=BT.Fleet.TrustStamp() or not BT.roster[who]
          or not bstChat() or not relayReady(BT.me) or (guard and not guard())
          or directSince(who, heard - 1, expected) then return end
        pass(said)
      end)
      return
    end
    pass()
  end
end)

-- one line shown once: (guild, author, text) within 30 s
local seenLines = {}
local function firstTime(g, author, text)
  local first, rest = nameParts(author or "")
  local key = (g or "") .. "|" .. first .. "|" .. (text or "")
  local now = GetTime()
  local seen = seenLines[key]
  if seen and now - seen.t < 30 and sameSpeaker(seen.rest, rest) then return false end
  seenLines[key] = { t = now, rest = rest }
  for k, v in pairs(seenLines) do
    if now - v.t > 60 then seenLines[k] = nil end
  end
  return true
end
N.FirstTimeLine = firstTime

local gpBuf = {}
BT.Comms.On("GP", function(sender, dist, gk, part, total, class, full, text, author, relayed)
  if BT.CompanyChatPaused and BT.CompanyChatPaused() then return end
  if bstChat() then return end
  if dist ~= "CHANNEL" or BT.Comms.fromChannel ~= "fleet" or BT.Comms.fromOwn then return end
  local g = BT.Comms.fromGuild                               -- (vouched for by Fleet.Vouch, not claimed)
  if not BT.IsSisterGuild(g) then return end                 -- the rest of the Fleet only
  local verified = BT.Comms.fromVerified
  N.gpStats.heard, N.gpStats.at = N.gpStats.heard + 1, GetTime()
  N.gpStats.senders[sender] = verified and "verified" or "unverified"
  part, total = tonumber(part) or 1, math.min(tonumber(total) or 1, 3)
  full = BT.Security.CleanName(full, 40)
  -- my own line must be by its sender; a relayed one names its author
  if relayed == "1" then
    -- only a VERIFIED member passes lines on, and only of a member of its own ship
    if not verified then return end
    author = BT.Short(BT.Security.CleanName(author or "", 40))
    if author == "" or author == "?" then return end
    local member = BT.Fleet.Member(g, author)
    if member == false then return end                       -- (that ship's roster says: not one of them)
    if member == nil then verified = false end               -- (can't tell yet)
  else
    author = sender
  end
  if BT.ChatAuthorBlocked and (BT.ChatAuthorBlocked(g, sender) or BT.ChatAuthorBlocked(g, author)) then return end
  local key = sender .. "|" .. author
  local function show(all)
    if relayed == "1" and N.IsGuildEcho(all) then return end
    all = BT.Security.CleanChat(all)
    -- (a relayer on an older version passed a bridge's copy back: an echo)
    if relayed == "1" and N.LooksBridged(all) then return end
    if firstTime(g, author, all) then
      if all ~= "" then N.lastRemoteChat = {guild = BT.GuildName(), at = GetTime(), verified = verified} end
      if verified then N.gpStats.verified = N.gpStats.verified + 1 else N.gpStats.unverified = N.gpStats.unverified + 1 end
      N.ShowChat(g, author, class, full, all, relayed == "1" and sender or nil, not verified)
      if verified then N.Bridge(g, author, all, nil, relayed == "1" and sender or nil) end         -- (guildmates without the addon read it too)
    end
  end
  if total <= 1 then show(text) return end
  local buf = gpBuf[key]
  if not buf or part == 1 then
    buf = { parts = {}, n = 0, t = GetTime() }
    gpBuf[key] = buf
    BT.Security.Cap(gpBuf, 30, "t")
  end
  if not buf.parts[part] then buf.parts[part] = text; buf.n = buf.n + 1 end
  if buf.n >= total then gpBuf[key] = nil; show(table.concat(buf.parts, "", 1, total)) end
end)

-- BST chat framing: independently bounded messages, never join fragments
-- from different messages and never turn a relay claim into direct identity.
local bstBuf,bstSeen,bstLines={},{},{}
local bstStamp
-- A sender assigns its own ID, so a direct message and its relays can have
-- unrelated IDs. Match one copy per route to each original occurrence.
-- Compare send times because fragment repair can delay arrival considerably.
local function firstCompanyCopy(g,author,text,via,stamp,now,verified)
  local first,rest=nameParts(author)
  local key=g:lower().."|"..first.."|"..text
  local route=via or false
  local copies=bstLines[key]
  if not copies then
    copies={at=now}
    bstLines[key]=copies
    BT.Security.Cap(bstLines,1024,"at")
  end
  copies.at=now
  for i=#copies,1,-1 do
    if now-copies[i].at>250 then table.remove(copies,i) end
  end
  for _,line in ipairs(copies) do
    if math.abs(line.stamp-stamp)<3 and not line.routes[route]
      and sameSpeaker(line.rest,rest) and (line.verified or not verified) then
      line.routes[route]=true
      return false
    end
  end
  copies[#copies+1]={stamp=stamp,at=now,verified=verified,rest=rest,routes={[route]=true}}
  return true
end
function N.ReceiveCompanyFrame(sender,dist,gk,id,part,total,payload,...)
  if BT.CompanyChatPaused and BT.CompanyChatPaused() then return end
  if not bstChat() or dist~="CHANNEL" or BT.Comms.fromChannel~="fleet" or BT.Comms.fromOwn
    or select("#",...)>0 then return end
  local stamp=BT.Fleet.TrustStamp()
  local g=BT.Comms.fromGuild
  if not stamp or not BT.IsSisterGuild(g) then return end
  if stamp~=bstStamp then bstBuf,bstSeen,bstLines={},{},{};bstStamp=stamp end
  if type(id)~="string" or #id>36 then return end
  local ts=id:match("^(%d+)%-%d%d%d%d%d%d%-%d+$")
  local at=tonumber(ts)
  if not at or math.abs(BT.Now()-at)>120 then return end
  if type(part)~="string" or type(total)~="string" or not part:match("^[1-6]$") or not total:match("^[1-6]$") then return end
  part,total=tonumber(part),tonumber(total)
  if part>total or type(payload)~="string" or #payload==0 or #payload>120 then return end
  local now=GetTime()
  for k,b in pairs(bstBuf) do if now-b.t>95 then bstBuf[k]=nil end end
  for k,t in pairs(bstSeen) do if now-t>250 then bstSeen[k]=nil end end
  local key=sender.."|"..id
  if bstSeen[key] then
    if type(BT.ChatTransport)=="table" then BT.ChatTransport.Complete(sender,id) end
    return
  end
  if type(BT.ChatTransport)=="table" then BT.ChatTransport.Observe(sender,id,"L",part,total) end
  local b=bstBuf[key]
  local verified=BT.Comms.fromVerified==true
  if not b then
    b={parts={},n=0,total=total,g=g,verified=verified,t=now}
    bstBuf[key]=b;BT.Security.Cap(bstBuf,32,"t")
  end
  if b.g~=g or b.total~=total or b.parts[part] then return end
  b.verified=b.verified and verified
  b.parts[part],b.n=payload,b.n+1
  if b.n~=total then return end
  bstBuf[key]=nil
  if type(BT.ChatTransport)=="table" then BT.ChatTransport.Complete(sender,id) end
  -- hard bound: refuse excess distinct messages rather than evict replay marks
  local n=0;for _ in pairs(bstSeen) do n=n+1 end
  if n>=1024 or not BT.Security.Budget("bst_gp:"..sender,40,60) then
    if type(BT.ChatTransport)=="table" then BT.ChatTransport.Drop("rate") end
    return
  end
  bstSeen[key]=now
  local author,class,full,relayed,text=table.concat(b.parts):match("^([^|]+)|([^|]*)|([^|]*)|([01])|(.+)$")
  if not author or #author>60 or BT.Officers.Full(author)~=author
    or #class>16 or (class~="" and not class:match("^[A-Z]+$"))
    or #full>40 or full:find("[%c|%^]") or #text>450 then return end
  local via,race,sex
  if relayed=="1" then
    if not b.verified then
      if type(BT.ChatTransport)=="table" then BT.ChatTransport.Drop("relay_unverified") end
      return
    end
    local m=BT.Fleet.Member(g,author)
    if m==false then
      if type(BT.ChatTransport)=="table" then BT.ChatTransport.Drop("author_not_member") end
      return
    end
    b.verified=m==true
    if b.verified and #full<=29 then
      race,sex=full:match("^R1:(%a+):([23])$")
      sex=tonumber(sex)
    end
    if N.IsGuildEcho(text) then return end
    via=sender;full=""
  else
    author=sender
  end
  if BT.ChatAuthorBlocked and (BT.ChatAuthorBlocked(g, sender) or BT.ChatAuthorBlocked(g, author)) then return end
  text=BT.Security.CleanChat(text)
  if text=="" then return end
  if relayed=="1" and N.LooksBridged(text) then
    if type(BT.ChatTransport)=="table" then BT.ChatTransport.Drop("relay_echo") end
    return
  end
  N.gpStats.heard,N.gpStats.at=N.gpStats.heard+1,now
  N.gpStats.senders[sender]=b.verified and "verified" or "unverified"
  if firstCompanyCopy(g,author,text,via,at,now,b.verified) then
    N.lastRemoteChat = {guild = BT.GuildName(), at = now, verified = b.verified}
    if b.verified then N.gpStats.verified=N.gpStats.verified+1 else N.gpStats.unverified=N.gpStats.unverified+1 end
    N.ShowChat(g,author,class,full,text,via,not b.verified,race,sex)
    if b.verified then N.Bridge(g,author,text,nil,via,id) end
  end
end
BT.Comms.On("GP2",N.ReceiveCompanyFrame)

-- ---------------------------------------------------------------------------
--  Members WITHOUT the addon read the other ship too. One member with the
--  addon - the "bridge" - writes the other ship's lines in our guild chat:
--      [TTR] Tia: hello
--  * only lines the addon verified (never "(?)"), and the other ship's
--    announcements from its signed officers;
--  * only while a guildmate without the addon (or with one too old to show
--    the Fleet's chat) is online; ONE bridge: the online member with a
--    version that bridges whose name sorts first; a line another bridge
--    already wrote is not written again;
--  * plain text and local game item links, at most 255 bytes, one line a
--    second, at most 20 waiting;
--  * members WITH the addon don't see it twice: the copy is hidden when they
--    already showed the line (if their Fleet channel is out of date, the copy
--    shows: it is their fallback too); a line typed by a person is never hidden;
--  * a bridged line is never sent back to the other ship.
--  Config.lua: fleetChatBridge.
-- ---------------------------------------------------------------------------
local BRIDGE_MIN = "1.3.0-beta4"            -- the first version that bridges (and hides the copies)
local function bridges(name)
  if bstChat() and readyPeer(name) then return true end
  if BT.IsMe(name) then return true end
  local v = (BT.db.versions or {})[BT.Short(name)]
  return v ~= nil and BT.HasAddon(name) and BT.Comms.VersionAtLeast(v, BRIDGE_MIN)
end

local function bridgeCandidate()
  local best, needed = nil, false
  if type(BT.Links)=="table" and BT.Links.PublicCopyAllowed and not BT.Links.PublicCopyAllowed() then return nil, false end
  local secure=bstChat()
  local stamp=secure and readyStamp() or false
  for name, m in pairs(BT.roster or {}) do
    if m.online or BT.IsMe(name) then
      if (not best or name < best) and (secure and relayReady(name,stamp) or not secure and bridges(name)) then best = name end
      if not needed and m.online and not BT.IsMe(name)
        and not (secure and readyPeer(name,stamp) or not secure and sendsOwnGP(name)) then needed = true end
    end
  end
  return best, needed
end

-- am I the bridge? (and is one needed: a guildmate online who can't read the Fleet)
function N.IBridge()
  if BT.CompanyChatPaused and BT.CompanyChatPaused() then return false end
  if bstChat() and not relayReady(BT.me) then return false end
  if BT.Config.fleetChatBridge == false or not BT.HasSisterGuild() or not BT.InGuild() then return false end
  local best, needed = bridgeCandidate()
  return needed and best ~= nil and BT.IsMe(best)
end

-- Who relays and who bridges right now, chosen exactly as the sending code
-- chooses (for display only: the status strip and /bt bridge). Each is a
-- character name, or nil when nobody does it.
function N.CompanyChatRoles()
  if BT.CompanyChatPaused and BT.CompanyChatPaused() then return end
  local relay = relayCandidate()
  if not relay and iRelay() then relay = BT.me end
  local bridge, needed = bridgeCandidate()
  if BT.Config.fleetChatBridge == false or not needed then bridge = nil end
  return relay, bridge
end

-- Officer-only presence on the current private channel. This never grants
-- membership, policy, or authorization, and old clients simply ignore CHP.
local remotePresence
BT.Comms.On("CHP",function(sender,dist,gk,...)
  if select("#",...)~=0 or dist~="CHANNEL" or BT.Comms.fromChannel~="fleet"
    or BT.Comms.fromOwn or BT.Comms.fromVerified~=true or not BT.IsSisterGuild(BT.Comms.fromGuild)
    or not BT.Officers or not BT.Officers.CompanyOfficerGuild
    or not BT.SameGuild(BT.Officers.CompanyOfficerGuild(sender),BT.Comms.fromGuild) then return end
  local stamp=BT.Fleet.RelayStamp()
  if not stamp or not BT.Security.Allow("company_presence",sender,45) then return end
  remotePresence={stamp=stamp,at=GetTime(),guild=BT.GuildName()}
end)
BT.On("PLAYER_LOGIN",function()
  if not C_Timer or not C_Timer.NewTicker then return end
  local function pulse()
    if BT.RealOfficerSelf() and BT.HasSisterGuild() and BT.Fleet.RelayStamp() then
      BT.Comms.Fleet("CHP")
    end
  end
  BT.After(35,pulse)
  C_Timer.NewTicker(60,pulse)
end)
function N.CompanyChatStatus()
  if not BT.InGuild() or not BT.HasSisterGuild() then
    return "unlinked", "unknown", "unknown", "unknown"
  end
  local F = BT.Fleet
  local joined = F and F.Id and F.Id()
  local channel = joined and "joined" or (F and F.ChannelName() and "joining" or "waiting")
  if BT.CompanyChatPaused and BT.CompanyChatPaused() then return channel, "unknown", "paused", "paused" end
  local traffic = N.lastRemoteChat
  local remote = joined and traffic and traffic.guild == BT.GuildName() and GetTime() - traffic.at <= 300
    and (traffic.verified and "verified" or "unverified") or "unknown"
  if joined and remotePresence and remotePresence.guild==BT.GuildName()
    and remotePresence.stamp==F.RelayStamp() and GetTime()-remotePresence.at<=180 then remote="verified" end
  if not joined then return channel, remote, "unknown", "unknown" end
  local relay = relayCandidate()
  local best, needed = bridgeCandidate()
  local outbound = relay and (BT.IsMe(relay) and "self" or "peer") or (iRelay() and "self" or "unavailable")
  local inbound = BT.Config.fleetChatBridge == false and "off" or not needed and "idle"
    or (best and (BT.IsMe(best) and "self" or "peer") or "unavailable")
  if type(BT.ChatRelay) == "table" then
    local state = BT.ChatRelay.State()
    if state ~= "active" and state ~= "forever" then return channel, remote, state, state end
  end
  if type(BT.Links)=="table" and BT.Links.PublicCopyAllowed and not BT.Links.PublicCopyAllowed() then inbound="paused" end
  if N.RelayPaused() then outbound="paused" end
  return channel, remote, outbound, inbound
end

-- the tag of a guild of the Fleet in chat, and back
local function tagOf(g)
  local cfg = BT.GuildCfgByName(g)
  return (cfg and cfg.chatTag) or g
end
local function guildOfTag(tag)
  for _, cfg in pairs(BT.Config.guilds or {}) do
    if cfg.chatTag and cfg.chatTag:lower() == tag:lower() and cfg.nameMatch and cfg.nameMatch[1] then
      local g = cfg.displayName or cfg.nameMatch[1]
      if BT.IsSisterGuild(g) then return g end
    end
  end
  if BT.IsSisterGuild(tag) then return tag end
  return nil
end

-- plain text: links become their visible text, every other escape goes
function N.PlainText(t)
  t = tostring(t or "")
  t = t:gsub("|H.-|h(.-)|h", "%1")
  t = t:gsub("|cn[%w_]+:", "")
  t = t:gsub("|c%x%x%x%x%x%x%x%x", "")
  t = t:gsub("|r", "")
  t = t:gsub("|T.-|t", "")
  t = t:gsub("|A.-|a", "")
  t = t:gsub("|", "")
  t = t:gsub("%c", " ")
  return BT.Trim(t)
end

-- at most n bytes, never cutting a character in two
local function clipUtf8(s, n)
  if #s <= n then return s end
  local cut = n - 3
  while cut > 0 do
    local b = s:byte(cut + 1)
    if not b or b < 128 or b >= 192 then break end        -- (the next byte starts a character)
    cut = cut - 1
  end
  return s:sub(1, cut) .. "..."
end

local function lineKey(g, who, body)
  local author=BT.Short(who or ""):lower():gsub("%s+"," ")
  local message=(body or ""):gsub("%s+"," ")
  return (g or ""):lower() .. "|" .. author .. "|" .. message:sub(1,80)
end

local shownPlain, bridgeSeen, bridgedOut = {}, {}, {}
-- A bridge client can have a different locale or item cache. Compare links
-- by ID as well as visible text without changing either displayed copy.
local QUEST_PENDING = BT.Security.QUEST_PENDING
-- A recipe is an enchant link in one client and a spell link in another, and
-- the game's label may add the profession: both compare by the spell's ID.
local SPELL_KEY = "Spell #"
local function hasSpellLink(text)
  return text:find("|Hspell:",1,true)~=nil or text:find("|Henchant:",1,true)~=nil
end
local function hasLink(text)
  return text:find("|Hitem:",1,true)~=nil or text:find("|Hquest:",1,true)~=nil or hasSpellLink(text)
end
-- An older build compares a spell or recipe link by its label, so it would
-- show the copy beside the line it already showed, and as a second bridge
-- would write the line again. The copy carries those links only when every
-- guildmate with the addon (heard in the last 60 days, online or not) says
-- its build compares them by ID: capability "S", sent with the version
-- (Comms.lua). Not the version number: a build in development has the
-- number of its release before it has the release's code.
-- A guildmate whose version has no date (saved by a version that kept none)
-- does not count until heard again: BT.HasAddon would count them forever.
-- And not before one such guildmate is known: a new install knows nobody
-- yet, which is not the same as nobody being older. Saved state only: after
-- a reload nobody says their version again (Comms.lua answers a guildmate
-- once per session).
local function spellLinksUnderstood()
  local versions = BT.db and BT.db.versions
  local at = BT.db and BT.db.versionAt
  if type(versions) ~= "table" or type(at) ~= "table" then return false end
  local known = false
  for name in pairs(versions) do
    if (BT.roster or {})[name] and not BT.IsMe(name) and at[name] and BT.HasAddon(name) then
      if not BT.Comms.PeerCan(name, "S") then return false end
      known = true
    end
  end
  return known
end
N.SpellLinksUnderstood = spellLinksUnderstood        -- (tests)
local function itemKeyText(text)
  text=text:gsub("|Hitem:(%d+)[%d:%-]*|h%[[^|%[%]]*%]|h","[#%1]")
  text=text:gsub("|Hquest:(%d+)[%d:%-]*|h%[[^|%[%]]*%]|h","["..QUEST_PENDING.."%1]")
  text=text:gsub("|Hspell:(%d+)[%d:%-]*|h%[[^|%[%]]*%]|h","["..SPELL_KEY.."%1]")
  text=text:gsub("|Henchant:(%d+)[%d:%-]*|h%[[^|%[%]]*%]|h","["..SPELL_KEY.."%1]")
  return N.PlainText(text)
end
local function fresh(tbl, key, secs) local t = tbl[key]; return t ~= nil and GetTime() - t < secs end
local function prune(tbl, secs) for k, t in pairs(tbl) do if GetTime() - t > secs then tbl[k] = nil end end end

-- A bridge can flatten an item link to [localized name] while our client
-- still has [#id]. Match only those slots, with the full surrounding text.
local pendingLabels = {}
local function rememberLabels(g,who,text)
  if not text:find("|h[#",1,true) and not text:find("|h["..QUEST_PENDING,1,true) then return end
  local plain=N.PlainText(text):gsub("%s+"," ")
  local slot,items=0,{}
  local template=plain:gsub("%[([^%[%]]+)%]",function(label)
    slot=slot+1
    local id=label:match("^#(%d+)$")
    local quest=label:sub(1,#QUEST_PENDING)==QUEST_PENDING and label:sub(#QUEST_PENDING+1):match("^%d+$")
    if (id and text:find("|Hitem:"..id.."|h[#"..id.."]|h",1,true))
      or (quest and text:find("|Hquest:"..quest,1,true) and text:find("|h["..label.."]|h",1,true)) then
      items[slot]=true
      return "\1"
    end
  end)
  if not next(items) or #BT.Trim((template:gsub("\1","")))<6 then return end
  pendingLabels[#pendingLabels+1]={at=GetTime(),author=lineKey(g,who,""),scope=N.CompanyChatScope(),
    template=template,items=items}
  if #pendingLabels>32 then table.remove(pendingLabels,1) end
end

local function flatItemCopy(g,who,body,sender)
  if #pendingLabels==0 or not body:find("[",1,true) then return false end
  local author=lineKey(g,who,"")
  local normalized=body:gsub("%s+"," ")
  for i=#pendingLabels,1,-1 do
    local p=pendingLabels[i]
    if GetTime()-p.at>12 then
      table.remove(pendingLabels,i)
    elseif p.author==author then
      local slot=0
      local template=normalized:gsub("%[([^%[%]]+)%]",function(label)
        slot=slot+1
        if p.items[slot] and not label:match("^#") and label:sub(1,#QUEST_PENDING)~=QUEST_PENDING then return "\1" end
      end)
      if template==p.template and p.scope==N.CompanyChatScope() then return bridgeCandidate()==sender end
    end
  end
  return false
end

-- A bridge may send some of a line's links and write the others as names
-- (no game link for them, or no room in 255 bytes). Such a copy is compared
-- slot by slot: a link by its ID, a name with the name shown here.
local shownLinked = {}
local function slots(idText,plainText)
  local keys,labels={},{}
  local template=idText:gsub("%s+"," "):gsub("%[([^%[%]]+)%]",function(k) keys[#keys+1]=k; return "\1" end)
  plainText:gsub("%s+"," "):gsub("%[([^%[%]]+)%]",function(l) labels[#labels+1]=l end)
  if #keys~=#labels then return end
  return template,keys,labels
end
local function pendingLabel(l) return l:match("^#%d+$")~=nil or l:sub(1,#QUEST_PENDING)==QUEST_PENDING end
local function rememberLinked(g,who,text)
  local template,keys,labels=slots(itemKeyText(text),N.PlainText(text))
  if not template then return end
  shownLinked[#shownLinked+1]={at=GetTime(),author=lineKey(g,who,""),scope=N.CompanyChatScope(),
    template=template,keys=keys,labels=labels}
  if #shownLinked>32 then table.remove(shownLinked,1) end
end
local function mixedCopy(g,who,idBody,plainBody,sender)
  local template,keys,labels=slots(idBody,plainBody)
  if not template then return false end
  local author=lineKey(g,who,"")
  for i=#shownLinked,1,-1 do
    local p=shownLinked[i]
    if GetTime()-p.at>120 then
      table.remove(shownLinked,i)
    elseif p.author==author and p.template==template and p.scope==N.CompanyChatScope() then
      local same,guessed=true,false
      for n=1,#keys do
        if keys[n]~=labels[n] then                             -- (still a link: the same ID)
          if keys[n]~=p.keys[n] then same=false break end
        elseif labels[n]~=p.labels[n] and labels[n]~=p.keys[n] then
          -- (a name where I still show a number: only the bridge's word for it)
          if p.keys[n]==p.labels[n] or not pendingLabel(p.labels[n]) or pendingLabel(labels[n]) then same=false break end
          guessed=true
        end
      end
      if same and (not guessed or bridgeCandidate()==sender) then return true end
    end
  end
  return false
end

-- A peer can mistake a bridge copy for native chat while its roster loads.
-- Match the entire visible original, never just the tag or an 80-byte prefix.
local recentGuild = {}
local function guildLineKey(who, body)
  return BT.GuildName() .. "|" .. BT.Short(who):lower() .. "|" .. BT.Trim(body):gsub("%s+", " ")
end
function N.RememberGuildLine(who, text)
  if not BT.GuildName() then return end
  prune(recentGuild, 30)
  recentGuild[guildLineKey(who, N.PlainText(text))] = GetTime()
end
function N.IsGuildEcho(text)
  local guild = BT.GuildName()
  if not guild then return false end
  -- Compare before CleanChat turns a crest's texture delimiters into slashes.
  local tag, who, body = N.PlainText(text):match("^%[([^%]]+)%]%s+([^:]-):%s+(.*)$")
  if not tag or BT.Trim(tag):lower() ~= tagOf(guild):lower() then return false end
  who = BT.Trim((who:gsub(" %(.*%)$", "")))
  return fresh(recentGuild, guildLineKey(who, body), 30)
end

function N.MarkShown(g, who, text)
  if not g or not BT.IsSisterGuild(g) then return end
  rememberLabels(g,who,text)
  if hasLink(text) then rememberLinked(g,who,text) end
  shownPlain[lineKey(g, who, N.PlainText(text))] = GetTime()
  if hasLink(text) then shownPlain[lineKey(g,who,itemKeyText(text))]=GetTime() end
  prune(shownPlain, 120)
end

local ownEchoHeard                                      -- (the bridge's check of its own line, below)
function N.BridgedByMe(text)
  if ownEchoHeard then ownEchoHeard(text) end
  if fresh(bridgedOut, text, 60) then bridgedOut[text] = nil; return true end
  return false
end

local bridgeQ, bridgeBusy = {}, false
N.bridgeStats = { sent = 0, asked = 0, dropped = 0, resent = 0 }
local pump
local bridgeParts                                      -- (defined with the filter, below)

-- The game server can refuse a chat line over one of its links. Item and
-- quest links have always been sent; a spell or recipe link is new, so a
-- line sent with one is checked: the game shows me my own line when it went
-- out. If it has not within ECHO_WAIT seconds, the copy is written once more
-- with those links as names (what was sent before they were links).
local ECHO_WAIT = 5
N.ECHO_WAIT = ECHO_WAIT                              -- (tests)
local awaitingEcho = {}
local function echoKey(line)
  local g,who,ids=bridgeParts(line,true)
  return g and lineKey(g,who,ids) or line
end
-- my own guild line came back: nothing to write again
function ownEchoHeard(text)
  if #awaitingEcho==0 then return end
  local key=echoKey(text)
  for i=#awaitingEcho,1,-1 do
    local w=awaitingEcho[i]
    if w.line==text or w.echo==key then w.heard=true; table.remove(awaitingEcho,i) end
  end
end
local function forgetEcho(w)
  for i=#awaitingEcho,1,-1 do if awaitingEcho[i]==w then table.remove(awaitingEcho,i) end end
end
local function awaitEcho(item)
  -- (listened for until the second copy's turn in the queue, see pump)
  local w={line=item.line,echo=echoKey(item.line)}
  awaitingEcho[#awaitingEcho+1]=w
  BT.After(ECHO_WAIT,function()
    if w.heard then return end
    -- The same queue as any bridged line (a line a second, 20 waiting),
    -- first in it: the oldest line waiting. No limit of its own: a first
    -- copy passed the limits in N.Bridge and has at most this one second copy,
    -- in place of a line that did not reach guild chat.
    if #bridgeQ>=20 then N.bridgeStats.dropped=N.bridgeStats.dropped+1 return forgetEcho(w) end
    -- (never "unique": a second copy is not written after another bridge's)
    table.insert(bridgeQ,1,{line=item.fallback,key=item.key,plainKey=item.plainKey,stamp=item.stamp,
      relayGuard=item.relayGuard,check=item.check,resend=w})
    if not bridgeBusy then
      bridgeBusy=true
      BT.After(0,pump)
    end
  end)
end

-- another bridge already wrote this line (with its links, or as plain text)
local function alreadyWritten(item)
  return fresh(bridgeSeen,item.key,60) or (item.plainKey~=nil and fresh(bridgeSeen,item.plainKey,60))
end

function pump()
  local item = table.remove(bridgeQ, 1)
  if not item then bridgeBusy = false return end
  local resend = item.resend
  if resend then forgetEcho(resend) end
  if (not item.relayGuard or item.relayGuard()) and (not item.stamp or readyStamp()==item.stamp)
    and (item.unique or not alreadyWritten(item)) and not (resend and resend.heard)   -- (a second copy is never unique: see awaitEcho)
    and (item.check or N.IBridge)() and SendChatMessage then
    if item.refresh then
      local line,missing,fallback=item.refresh()
      -- (the game is still loading a link's name: wait for it, briefly)
      -- Only while nothing else is queued: one unknown ID never delays other lines.
      if missing and GetTime()<item.deadline and #bridgeQ==0 then
        table.insert(bridgeQ,1,item)
        return BT.After(.3,pump)
      end
      item.line,item.fallback=line,fallback
    end
    -- (a guildmate on an older version was heard since the line was queued:
    -- the recipe as its name, and nothing to check)
    if item.fallback and not resend and not spellLinksUnderstood() then item.line,item.fallback=item.fallback,nil end
    bridgedOut[item.line] = GetTime()
    prune(bridgedOut, 120)
    local ok, err = pcall(SendChatMessage, item.line, "GUILD")
    N.bridgeStats.sent, N.bridgeStats.at = N.bridgeStats.sent + 1, GetTime()
    if resend then N.bridgeStats.resent = (N.bridgeStats.resent or 0) + 1 end
    if not ok then N.bridgeStats.err = tostring(err) end
    if item.fallback and not resend then awaitEcho(item) end         -- (fallback: only beside a spell or recipe link)
  end
  BT.After(1, pump)
end

-- Native guild copies may contain game-generated item, quest, spell and
-- recipe links only: the link this client's own game returns for the ID.
-- Never pass sender-supplied escapes to SendChatMessage or truncate a hyperlink.
local function gameLink(kind,id,namesOnly)
  local ok,link
  if kind=="item" then
    local get=(C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return end
    local _
    ok,_,link=pcall(get,tonumber(id))
  elseif kind=="quest" then
    if not GetQuestLink then return end
    ok,link=pcall(GetQuestLink,tonumber(id))
    if ok and type(link)=="string" and not link:match("^|c[%w_]+:?|Hquest:%d+[%d:%-]*|h%[[^|%[%]%c]+%]|h|r$") then return end
  elseif kind=="spell" or kind=="enchant" then
    -- (a profession recipe: the game answers with a spell link or a recipe link, either is its own)
    if namesOnly or not spellLinksUnderstood() then return end
    local get=(C_Spell and C_Spell.GetSpellLink) or GetSpellLink
    if not get then return end
    ok,link=pcall(get,tonumber(id))
    if not ok or type(link)~="string" then return end
    kind=link:match("^|c[%w_]+:?|H(%a+):%d+[%d:%-]*|h%[[^|%[%]%c]+%]|h|r$")
    if kind~="spell" and kind~="enchant" then return end
  else return end
  if not ok or type(link)~="string" or #link>220 or link:find("%c") or link:match("|H"..kind..":(%d+)")~=id then return end
  return link
end
-- A link the game cannot give, or one that no longer fits the 255 bytes of a
-- chat line, is written as its name; the others stay links.
-- namesOnly: spell and recipe links as names (item and quest links as ever).
local function guildCopy(head,text,plain,namesOnly)
  local flat=clipUtf8(head..plain,255)
  if not hasLink(text) then return flat end
  local parts,links,from={},{},1
  for a,kind,id,label,b in text:gmatch("()|c%x%x%x%x%x%x%x%x|H(%a+):(%d+)[%d:%-]*|h%[([^|%[%]]*)%]|h|r()") do
    local prefix=text:sub(from,a-1)
    if prefix:find("[|%c]") then return flat end
    parts[#parts+1]=prefix
    parts[#parts+1]="["..label.."]"
    local link=gameLink(kind,id,namesOnly)
    if link then links[#links+1]={at=#parts,link=link,label=parts[#parts]} end
    from=b
  end
  local tail=text:sub(from)
  if from==1 or tail:find("[|%c]") then return flat end
  parts[#parts+1]=tail
  for _,l in ipairs(links) do parts[l.at]=l.link end
  for i=#links,1,-1 do
    local rich=head..table.concat(parts)
    if #rich<=255 then return rich end
    parts[links[i].at]=links[i].label
  end
  return flat
end
-- the copy to send, and (only when that copy carries a spell or recipe link)
-- the same copy with those links as names
local function guildCopies(head,text)
  local plain=N.PlainText(text)
  local line=guildCopy(head,text,plain)
  if not hasSpellLink(line) then return line end
  return line,guildCopy(head,text,plain,true)
end

-- a line of the other ship (kind "ann": a signed officer's announcement)
function N.Bridge(g, who, text, kind, via, id)
  N.bridgeStats.asked = N.bridgeStats.asked + 1
  if not BT.IsSisterGuild(g) or not N.IBridge() then return end
  local relayGuard
  if type(BT.ChatRelay) == "table" and kind ~= "ann" then
    relayGuard = BT.ChatRelay.Guard()
    if not relayGuard then return end
  end
  local body = N.PlainText(text)
  if body == "" then return end
  local name = bstChat() and (who or "?") or BT.Short(who or "?")
  local head = "[" .. tagOf(g) .. "] " .. name .. (via and (" "..BT.Lf("chat_via",via)) or "") .. (kind == "ann" and (" (" .. L.bridge_ann .. ")") or "") .. ": "
  local line, fallback
  if kind=="ann" then line=clipUtf8(head..body,255) else line,fallback=guildCopies(head,text) end
  local refresh
  if kind~="ann" and BT.Security.LinksPending(text) then
    refresh=function()
      local resolved,missing=BT.Security.RefreshChatItems(text)
      local copy,names=guildCopies(head,resolved)
      return copy,missing,names
    end
  end
  if #bridgeQ >= 20 then N.bridgeStats.dropped=N.bridgeStats.dropped+1;return end
  -- (one person of the other ship can never make the bridge flood our chat:
  -- 6 lines a minute each, 20 a minute in all - more are simply not bridged)
  if not BT.Security.Budget("bridge:" .. name:lower(), 6, 60) or not BT.Security.Budget("bridge_all", 20, 60) then N.bridgeStats.dropped=N.bridgeStats.dropped+1;return end
  -- key: the line with its links as IDs; plainKey: as plain text (another
  -- bridge may have written either form)
  bridgeQ[#bridgeQ + 1] = { line = line, fallback=fallback, refresh=refresh, key = lineKey(g, name, itemKeyText(text)),
    plainKey = lineKey(g, name, body), deadline=GetTime()+3, stamp=bstChat() and readyStamp() or nil,
    unique=bstChat() and id~=nil, relayGuard=relayGuard,
    check=kind~="ann" and function()
      return N.IBridge() and not (BT.ChatAuthorBlocked and BT.ChatAuthorBlocked(g,who))
    end or nil }
  if not bridgeBusy then
    bridgeBusy = true
    BT.After(0.5 + math.random() * 1.5, pump)              -- (another bridge may write it first)
  end
end

-- ---------------------------------------------------------------------------
--  Bounties in guild chat, for guildmates WITHOUT the addon (they see no banner):
--      [Bounty] Grimgor Bloodfang - 50g - posted by Dale: camps the docks
--      [Bounty] Grimgor Bloodfang slain by Lakhae
--  * my guild's own bounties only (never an allied guild's), as the board took
--    them (a poster on the roster, Bounty.lua's checks); a kill only once it
--    was confirmed (verified) - never on a bare claim;
--  * ONE member says it: the online one with a version that does, first by
--    name, and only while someone without the addon is online; a line another
--    member already said is not said again;
--  * plain text (the reason without escapes, 80 characters), the same queue as
--    the chat bridge (a line a second), at most 6 a 10 minutes;
--  * members with the addon don't see it (they had the banner).
--  Rigging > Bounty board: "Announce bounties in guild chat" (bountySay).
-- ---------------------------------------------------------------------------
local BOUNTY_TAG = "[Bounty] "              -- (the same in every language: the filter below knows it)

local function iAnnounce()
  if not BT.db or BT.db.bountySay == false or not BT.InGuild() then return false end
  local best, needed = nil, false
  for nm, m in pairs(BT.roster or {}) do
    if m.online or BT.IsMe(nm) then
      if bridges(nm) and (not best or nm < best) then best = nm end
      if m.online and not BT.IsMe(nm) and not BT.HasAddon(nm) then needed = true end
    end
  end
  return needed and best ~= nil and BT.IsMe(best)
end
N.IAnnounceBounties = iAnnounce

local function plainMoney(c)
  c = math.floor(tonumber(c) or 0)
  local g, s = math.floor(c / 10000), math.floor((c % 10000) / 100)
  if g > 0 then return g .. "g" .. (s > 0 and (" " .. s .. "s") or "") end
  return s .. "s"
end

local saidBounty = {}
function N.SayBounty(b, kind)
  if not b or not b.id or b.from or type(b.target) ~= "string" then return end      -- (my guild's only)
  if kind == "slain" and not b.verified then return end
  if not iAnnounce() then return end
  local key = b.id .. "|" .. kind
  if saidBounty[key] then return end
  saidBounty[key] = true
  if not BT.Security.Budget("bounty_say", 6, 600) then return end
  local target = N.PlainText(b.target)
  local line
  if kind == "new" then
    local reason = N.PlainText(b.reason or "")
    if #reason > 80 then reason = clipUtf8(reason, 80) end
    local reward = (b.payer == (BT.Bounty and BT.Bounty.DECIDE)) and "?" or plainMoney(b.reward)
    line = BOUNTY_TAG .. BT.Lf("bounty_say_new", target, reward, N.PlainText(b.by or "?")) .. (reason ~= "" and (": " .. reason) or "")
  else
    line = BOUNTY_TAG .. BT.Lf("bounty_say_slain", target, N.PlainText(b.slainBy or "?"))
  end
  line = clipUtf8(line, 255)
  if #bridgeQ >= 20 then return end
  bridgeQ[#bridgeQ + 1] = { line = line, key = line, check = iAnnounce }
  if not bridgeBusy then
    bridgeBusy = true
    BT.After(1 + math.random() * 3, pump)                   -- (another member may say it first)
  end
end

-- Compare visible text even if another chat filter already added a crest.
-- Never alter the actual message shown when the original was missed.
function bridgeParts(text,byID)
  local plain=(byID and itemKeyText or N.PlainText)((text:gsub("|0$","")))
  local tag,who,body=plain:match("^%[([^%]]+)%]%s+([^:]-):%s+(.*)$")
  if not tag then return end
  local guild=guildOfTag(BT.Trim(tag))
  if not guild then return end
  return guild,BT.Trim((who:gsub(" %(.*%)$",""))),body
end

-- A line with the shape of a bridge's copy, "[a Company guild] Name: text",
-- whoever wrote it and whichever guild it names (mine included: the other
-- guild's copy of my own guild's line). Such a line is never relayed.
local function companyTag(raw)
  local tag = raw:lower()
  for _, cfg in pairs(BT.Config.guilds or {}) do
    if type(cfg) == "table" then
      if (cfg.chatTag and cfg.chatTag:lower() == tag) or (cfg.displayName and cfg.displayName:lower() == tag) then return true end
      for _, n in ipairs(cfg.nameMatch or {}) do
        if type(n) == "string" and n:lower() == tag then return true end
      end
    end
  end
  local mine = BT.GuildName and BT.GuildName()
  return (mine ~= nil and mine:lower() == tag) or BT.IsSisterGuild(raw) == true
end
function N.LooksBridged(text)
  if type(text) ~= "string" then return false end
  local plain = N.PlainText((text:gsub("|0$", "")))
  local tag = plain:match("^%[([^%]]+)%]%s+[^:]-:%s+.")
  return tag ~= nil and companyTag(BT.Trim(tag))
end

-- a line in my guild chat that the addon wrote (a bridge copy, a bounty line):
-- not a guildmate's own words
function N.IsRelayCopy(text, author)
  if type(text) ~= "string" or not bridges(author or "") then return false end
  if text:sub(1, #BOUNTY_TAG) == BOUNTY_TAG then return true end
  return bridgeParts(text)~=nil
end

-- what a member with the addon sees: a bridged copy of a line already shown
-- is hidden; anything else (a person typing, a copy of a line I missed) shows
-- Only reformat plain names with explicit relay attribution from the elected bridge.
local function tintBridgeCopy(text,who)
  local tag,name,via,body=text:match("^(%[[^%]]+%]%s+)([^:()|]+)( %([^:()|]+%))(:%s+.*)$")
  if not tag or name~=who or #name>80 or #via>96 then return end
  if not (via:match("^ %(via .+%)$") or via:match("^ %(vía .+%)$")) then return end
  return tag.."|cffe3d8c4"..name.."|r|cff978f9a"..via.."|r"..body,via,body
end

-- Guild chat can beat a repaired Company packet. Wait per receiving chat
-- window, without inventing an authenticated player link for a quoted name.
local lastRepair=-math.huge
local lateCopies, fallbackCopies, lastFallback=0,0,nil
local function repairReception()
  local fleet=BT.Fleet
  if not fleet or not fleet.Id or GetTime()-lastRepair<30 then return end
  lastRepair=GetTime()
  if fleet.Id() then
    N.HideChannels()
  elseif fleet.ChannelName and fleet.ChannelName() and fleet.Join then
    fleet.Join()
  elseif fleet.Ask then
    fleet.Ask()
  end
end
local function bridgeClassColor(g,who)
  local class=type(BT.Crew)=="table" and BT.Crew.ChatClass and BT.Crew.ChatClass(g,who)
  if class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] then return BT.ClassHex(class) end
end
local function deferBridge(frame,g,who,s,via,suffix,matched)
  local guild,scope=BT.GuildName(),N.CompanyChatScope()
  local color=bridgeClassColor(g,who) or "|cffe3d8c4"
  local line="|cff"..N.AllyColor(g).."["..g.."]|r "..color.."["..who.."]|r"
    ..N.RelayMarker(s)..(BT.db.chatBridgeFullName and ("|cff978f9a"..via.."|r") or "")..suffix
  BT.After(1.5,function()
    if BT.CompanyChatPaused and BT.CompanyChatPaused() then return end
    if BT.ChatAuthorBlocked and BT.ChatAuthorBlocked(g,who) then return end
    if guild~=BT.GuildName() or scope~=N.CompanyChatScope() or not BT.IsSisterGuild(g) then return end
    if matched() then lateCopies=lateCopies+1; return end
    fallbackCopies=fallbackCopies+1
    lastFallback={guild=guild,scope=scope,origin=g,who=who,bridge=s,at=GetTime()}
    local r,green,b=chatShade()
    frame:AddMessage(line,r,green,b)
    repairReception()
  end)
end

function N.BridgeFilter(frame, _, text, author, ...)
  if type(text) ~= "string" or type(author) ~= "string" then return false end
  if issecretvalue and (issecretvalue(text) or issecretvalue(author)) then return false end
  -- a bounty line for guildmates without the addon: I had the banner
  if text:sub(1, #BOUNTY_TAG) == BOUNTY_TAG and bridges(BT.Short(author)) then
    bridgeSeen[text] = GetTime()                               -- (said: nobody says it again)
    return true
  end
  local g,who,body=bridgeParts(text)
  if g and BT.CompanyChatPaused and BT.CompanyChatPaused() then return true end
  if g and BT.ChatAuthorBlocked and BT.ChatAuthorBlocked(g,who) and (bridges(BT.Short(author)) or tintBridgeCopy(text,who)) then return true end
  if not g then return false end
  local s = BT.Short(author)
  -- Before the first heartbeat the elected sender may still be unknown.
  -- Only decorate an exact roster match. Never hide or authenticate it.
  local function coloredCopy()
    local color=bridgeClassColor(g,who)
    if not color or not BT.roster[s] then return end
    local tinted=tintBridgeCopy(text,who)
    if tinted then return (tinted:gsub("|cffe3d8c4",color,1)) end
  end
  if not bridges(s) then
    local colored=coloredCopy()
    if colored then return false,colored,author,... end
    return false
  end
  local key = lineKey(g, who, body)
  bridgeSeen[key] = GetTime()
  local idKey
  if hasLink(text) then
    local _,_,ids=bridgeParts(text,true)
    if ids then
      idKey=lineKey(g,who,ids)
      bridgeSeen[idKey]=GetTime()
    end
  end
  prune(bridgeSeen, 120)
  if BT.IsMe(s) then ownEchoHeard(text) return true end       -- (mine: I showed the original)
  local function matched()
    if idKey then
      if fresh(shownPlain,idKey,120) then return true end
      local _,_,ids=bridgeParts(text,true)
      return mixedCopy(g,who,ids,body,s)
    end
    return fresh(shownPlain,key,120) or flatItemCopy(g,who,body,s)
  end
  if matched() then return true end
  local tinted,via,suffix=tintBridgeCopy(text,who)
  if tinted and bridgeCandidate()==s then
    if frame and type(frame.AddMessage)=="function" and not who:find("[%[%]%c]") then
      deferBridge(frame,g,who,s,via,suffix,matched)
      return true
    end
    return false,coloredCopy() or tinted,author,...
  end
  local colored=coloredCopy()
  if colored then return false,colored,author,... end
  return false
end
do
  local register=ChatFrame_AddMessageEventFilter or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
  if register then pcall(register,"CHAT_MSG_GUILD",N.BridgeFilter) end
end

-- /bt bridge: why the other ship's chat is (not) reaching guildmates without the addon
function N.ChatDiagnostics()
  local c,r,o,i=N.CompanyChatStatus()
  local result="channel="..c.." | remote="..r.." | outbound="..o.." | inbound="..i
  if type(BT.ChatRelay)=="table" and BT.ChatRelay.Diagnostics then result=result.." | "..BT.ChatRelay.Diagnostics() end
  if type(BT.Trust)=="table" and BT.Trust.Enabled() then
    local t=BT.Trust.Status()
    result=result.." | BST="..(t.active and "active" or tostring(t.reason or "pending"))
  end
  return result
end
function N.ChatPauseReason(outbound,inbound)
  if BT.CompanyChatPaused and BT.CompanyChatPaused() then return BT.Links.ChatSummary() end
  if outbound=="paused" and N.RelayPaused() then return BT.Links.ChatSummary() end
  if outbound=="paused" then return L.chat_window_closed end
  if outbound=="policy_wait" then return L.company_status_policy_wait end
  if outbound=="off" then return L.links_chat_off end
  if inbound=="paused" then return BT.Links.ChatSummary() end
end

function N.BridgeStatus()
  local _,_,outbound,inbound=N.CompanyChatStatus()
  local reason=N.ChatPauseReason(outbound,inbound)
  if reason then BT.Print(reason) end
  if type(BT.Links)=="table" and BT.Links.ChatAudit and select(2,BT.Links.ChatAudit())=="missing" then
    BT.RequestRoster(true)
    BT.Crew.Ask(true)
  end
  local P = function(s) BT.Print(s) end
  local red, green, grey = "|cffd8423f", "|cff6fae8f", "|cffddd6cc"
  local F = BT.Fleet
  P("Company chat - my guild: " .. tostring(BT.GuildName()) .. ", Company: " .. (BT.HasSisterGuild() and "yes" or red .. "no|r"))
  local fid = F and F.Id and F.Id()
  P("  Company channel: " .. (fid and (green .. "joined|r") or (red .. "NOT joined|r")) .. "  (/bt chat)")
  if not fid and F and F.ChannelName and F.ChannelName() then
    local nn = N.channelNotice[F.ChannelName():lower()]
    local count = 0
    if GetChannelList then local list = { GetChannelList() }; count = math.floor(#list / 3) end
    P(red .. "    tries to join: " .. N.JoinTries(F.ChannelName()) .. (nn and (", the game said: " .. tostring(nn.kind) .. " (" .. math.floor(GetTime() - nn.t) .. "s ago)") or "")
      .. ", channels you are in: " .. count .. (count >= 10 and " - the game's limit is 10: leave one (/leave <name>)" or "") .. "|r")
  end
  -- (WoW: Forever: a channel in no chat window gets no addon messages)
  local fname, inWindow = F and F.ChannelName and F.ChannelName(), false
  local main = DEFAULT_CHAT_FRAME or _G.ChatFrame1
  if fname and main and type(main.channelList) == "table" then
    for _, n in ipairs(main.channelList) do if type(n) == "string" and n:lower() == fname:lower() then inWindow = true end end
  end
  if fname and main and type(main.channelList) == "table" then
    P("  Company channel in the main chat window (needed to hear it, its lines stay hidden): " .. (inWindow and (green .. "yes|r") or (red .. "NO|r - automatic repair pending")))
  end
  local O = BT.Officers
  P("  signed officer list: " .. ((O and O.HasList and O.HasList()) and (green .. "yes|r") or (red .. "none|r - lines of the other guild can't be verified")))
  local s = (type(BT.Comms.stats) == "table" and BT.Comms.stats.fleet) or { ok = 0, drop = {} }
  local drops = {}
  for r, n in pairs(s.drop) do drops[#drops + 1] = r .. " x" .. n end
  P(BT.Lf("bridge_packets", s.ok, #drops > 0 and ("  | dropped: " .. table.concat(drops, ", ")) or ""))
  -- who is behind each discard, so a strange one can be traced
  for reason, d in pairs(type(BT.Comms.dropWho) == "table" and BT.Comms.dropWho or {}) do
    local kinds = {}
    for k, n in pairs(d.kinds) do kinds[#kinds + 1] = k .. " x" .. n end
    table.sort(kinds)
    P("    " .. reason .. ": " .. table.concat(d.order, ", ") .. (#kinds > 0 and ("  (" .. table.concat(kinds, ", ") .. ")") or ""))
  end
  if F and F.WaitingOther and F.WaitingOther() then
    P(red .. "  someone left: a new Company channel waits until officers of the linked guilds are reachable (then the linked guilds can receive it)|r")
  end
  if s.ok == 0 and GetTime() - (N.loadedAt or GetTime()) > 600 then
    P(red .. "  nothing heard on the Company channel for 10+ minutes: the other guild probably holds ANOTHER channel (a replacement not passed on yet). An officer of each guild online at the same time fixes it (/reload both); compare /bt chat.|r")
  end
  local g = N.gpStats
  local senders = {}
  for n, v in pairs(g.senders) do senders[#senders + 1] = n .. (v == "verified" and "" or " (?)") end
  P(BT.Lf("bridge_heard", g.heard, green, g.verified, red, g.unverified,
    g.at and (", last " .. math.floor(GetTime() - g.at) .. "s ago") or ""))
  P(BT.Lf("bridge_senders",#senders>0 and table.concat(senders,", ") or "0"))
  P(BT.Lf("bridge_delivery",lateCopies,fallbackCopies))
  local copy=lastFallback
  if copy and copy.guild==BT.GuildName() and copy.scope==N.CompanyChatScope() then
    P(BT.Lf("bridge_last_copy",copy.origin,copy.who,copy.bridge,math.floor(GetTime()-copy.at)))
  end
  -- the other guild's roster (verifies its members, not only its officers)
  for _, sg in ipairs(BT.Crew and BT.Crew.SisterGuilds and BT.Crew.SisterGuilds() or {}) do
    local t = BT.Crew.SyncedAt and BT.Crew.SyncedAt(sg)
    if BT.Crew.SyncProgress then
      local got,total=BT.Crew.SyncProgress(sg)
      if got then P(BT.Lf("bridge_roster_parts",sg,got,total)) end
    end
    P("  " .. sg .. "'s member roster: " .. (t and (green .. "known|r, " .. math.floor((BT.Now() - t) / 60) .. " min old") or (red .. "not received|r - its members show as (?) until officers of both guilds meet")))
  end
  -- who bridges here
  local best, need, withNew, withOld, without = nil, false, {}, {}, {}
  for name, m in pairs(BT.roster or {}) do
    if m.online or BT.IsMe(name) then
      if (bstChat() and readyPeer(name) or not bstChat() and bridges(name)) then withNew[#withNew + 1] = name; if not best or name < best then best = name end
      elseif sendsOwnGP(name) then withOld[#withOld + 1] = name
      elseif m.online and not BT.IsMe(name) then without[#without + 1] = name; need = true end
    end
  end
  P(string.format("  online here: %d with 1.3.0-beta4+, %d with an older 1.3 addon, %d without", #withNew, #withOld, #without))
  -- who passes our guildmates' lines (those without the addon) to the other guild
  local relay
  for name, m in pairs(BT.roster or {}) do
    if (m.online or BT.IsMe(name)) and sendsOwnGP(name) and (not relay or name < relay) then relay = name end
  end
  -- With BST the sending code also needs a live relay policy: name whom it
  -- really chose, and say so when the policy is what holds it back.
  local held
  if bstChat() then
    relay, best = N.CompanyChatRoles()
    local state = type(BT.ChatRelay) == "table" and BT.ChatRelay.State()
    if state == "off" or state == "paused" or state == "policy_wait" then held = red .. "paused by the relay policy (" .. state .. ")|r" end
  end
  if outbound=="paused" then relay,held=nil,red..L.company_status_paused.."|r" end
  local fleetOk = BT.Fleet and BT.Fleet.Id and BT.Fleet.Id()
  P("  the relay here (lines of guildmates without the addon -> the other guild): " .. (relay and (BT.IsMe(relay) and (green .. "ME|r") or relay) or held or (red .. "nobody|r"))
    .. string.format("  | relayed by me this session: %d%s", N.relayStats.sent, N.relayStats.at and (", last " .. math.floor(GetTime() - N.relayStats.at) .. "s ago") or "")
    .. ((relay and BT.IsMe(relay) and not fleetOk) and (red .. "  | but I am NOT on the Company channel|r") or ""))
  P("  the bridge here: " .. (BT.Config.fleetChatBridge == false and (red .. "off in Config.lua|r")
    or inbound=="paused" and (red..L.company_status_paused.."|r")
    or not need and (grey .. "not needed (nobody online without the addon)|r")
    or (best and (BT.IsMe(best) and (green .. "ME|r") or best) or held or red .. "nobody|r")))
  local b = N.bridgeStats
  if bstChat() then P("  Company approval: a live compatible relay is required; dropped (rate/queue): "..b.dropped) end
  P(string.format("  relayed by me this session: %d (of %d verified lines)%s%s", b.sent, b.asked,
    b.at and (", last " .. math.floor(GetTime() - b.at) .. "s ago") or "", b.err and (red .. "  | the game refused: " .. b.err .. "|r") or ""))
end

-- members of the company are told, once, that guild chat is read in both guilds
BT.On("PLAYER_LOGIN", function()
  BT.After(28, function()
    if BT.db and BT.HasSisterGuild() and not BT.db.companyChatTold then
      BT.db.companyChatTold = true
      BT.Print(L.company_chat_notice)
    end
  end)
end)

local chatBuf = {}
BT.Comms.On("GC", function(sender, dist, gk, part, total, class, full, text)
  if dist ~= "CHANNEL" or BT.Comms.fromOwn then return end
  if not BT.db.communityChat and not BT.IsSisterGuild(BT.Comms.fromGuild) then return end
  part, total = tonumber(part) or 1, math.min(tonumber(total) or 1, 3)
  -- keep item links and colors, drop textures / atlas / other escapes
  -- keep colors and item / spell links, drop icons and any other link (Security.lua)
  text = BT.Security.CleanChat(text)
  full = BT.Security.CleanName(full, 40)
  local g = BT.Comms.fromGuild
  if BT.db.communitySeen[g] then BT.db.communitySeen[g].t = BT.Now() end
  local sister = BT.IsSisterGuild(g)
  if total <= 1 then
    if not sister or N.FirstTimeLine(g, sender, text) then N.ShowChat(g, sender, class, full, text, nil, not BT.Comms.fromVerified) end
    return
  end
  local buf = chatBuf[sender]
  if not buf or part == 1 then
    buf = { parts = {}, n = 0, t = GetTime(), unverified = not BT.Comms.fromVerified }
    chatBuf[sender] = buf
    BT.Security.Cap(chatBuf, 30, "t")         -- half-received lines never pile up
  end
  if not buf.parts[part] then buf.parts[part] = text; buf.n = buf.n + 1 end
  if buf.n >= total then
    chatBuf[sender] = nil
    local all = table.concat(buf.parts, "", 1, total)
    if not sister or N.FirstTimeLine(g, sender, all) then N.ShowChat(g, sender, class, full, all, nil, buf.unverified) end
  end
end)

-- ---------------------------------------------------------------------------
--  Tests (only on this screen: nothing is sent)
-- ---------------------------------------------------------------------------
N.SAMPLE_GUILD = "Sea Wolves"             -- (a made-up guild for previews)
local SAMPLES = {
  { "Seraphine", "PRIEST", "Seraphine Valcourt" },
  { "Torvak", "WARRIOR", "Torvak Ironbrow" },
  { "Ilyndra", "MAGE", "" },
}

function N.TestChat(gname, text)
  text = BT.Trim(text)
  if text == "" then text = L.community_test_sample end
  local s = SAMPLES[math.random(#SAMPLES)]
  N.ShowChat(gname or N.SAMPLE_GUILD, s[1], s[2], s[3], text)
end

function N.TestBanner(gname)
  gname = gname or N.SAMPLE_GUILD
  BT.Alerts.Push({
    title = L.alert_t_allied,
    text = L.community_test_banner .. "\n|cffddd6cc- " .. N.ColoredGuild(gname) .. " |cffddd6cc(Seraphine)|r",
    sound = "officer",
    icon = BT.GuildEmblem(gname),
    color = BT.Alerts.GuildColor(gname),
  })
end

-- ---------------------------------------------------------------------------
--  Tab
-- ---------------------------------------------------------------------------
local panel, list, statusText, myGuildText, myCountText, addBox, addBtn, editNote, chatCheck, testGuildBtn, testBox
local testIdx = 1

-- Config.community.officerOnlyGuilds: listed to officers only
local function hiddenHere(g)
  local t = cc().officerOnlyGuilds
  return t and g and t[g:lower()] and not BT.IsOfficerSelf() or false
end

-- the previews (Test) use the community guilds I can see in the list; with
-- none, the Test area is hidden
local testArea
local function testGuilds()
  local out = {}
  local me = (BT.GuildName() or ""):lower()
  for _, g in ipairs(BT.Registry.Members()) do
    if g:lower() ~= me and not hiddenHere(g) then out[#out + 1] = g end
  end
  return out
end

local function testGuild()
  local t = testGuilds()
  if testIdx > #t then testIdx = 1 end
  return t[testIdx]
end

-- Rows: every guild of the community registry (with my guild's color / block
-- settings), then guilds asking to join.
-- community guilds this player sees in the tab (status line count)
function N.VisibleMemberCount()
  local n = 0
  for _, g in ipairs(BT.Registry.Members()) do if not hiddenHere(g) then n = n + 1 end end
  return n
end

local function rows()
  local out, others, shown = {}, {}, {}
  local me = (BT.GuildName() or ""):lower()
  for _, g in ipairs(BT.Registry.Members()) do
    if g:lower() ~= me and not hiddenHere(g) then
      shown[g:lower()] = true
      local a = findAlly(g)
      out[#out + 1] = {
        kind = (a and a.blocked) and "blocked" or "ally", name = g, seen = BT.db.communitySeen[g],
        a = a or { name = g, color = cc().defaultAllyColor or "ffffff", banners = false },
      }
    end
  end
  for g, s in pairs(BT.db.communitySeen) do
    if not shown[g:lower()] and g:lower() ~= me and s.pending then
      others[#others + 1] = { kind = "seen", name = g, seen = s }
    end
  end
  table.sort(out, function(x, y)
    if (x.kind == "blocked") ~= (y.kind == "blocked") then return y.kind == "blocked" end
    return x.name < y.name
  end)
  table.sort(others, function(x, y) return x.name < y.name end)
  for _, o in ipairs(others) do out[#out + 1] = o end
  return out
end

function N.Refresh()
  if not panel or not panel:IsVisible() then return end
  local g = BT.GuildName()
  myGuildText:SetText(BT.Lf("community_my_guild", g and ("|cff" .. string.format("%02x%02x%02x",
    math.floor(C.edge[1] * 255), math.floor(C.edge[2] * 255), math.floor(C.edge[3] * 255)) .. g .. "|r") or L.community_no_guild))
  local online = 0
  for _, m in pairs(BT.roster) do if m.online then online = online + 1 end end
  -- (online and addon users on their own line: room for the guild's name)
  if g then
    local users, total = BT.AddonUsers()
    myCountText:SetText(BT.Lf("community_online", online) .. "   |   " .. BT.Lf("addon_users", users, total))
  else
    myCountText:SetText("")
  end
  local id = BT.Comms.CommunityId()
  local conn = id and ("|cff6fae8f" .. L.community_connected .. "|r")
    or (N.ChannelName() and ("|cffd8423f" .. L.community_offline .. "|r") or ("|cffb89a62" .. L.channel_not_set .. "|r"))
  statusText:SetText(conn ..
    "  |cffddd6cc" .. BT.Lf("community_guild_count", N.VisibleMemberCount()) .. "  |  " ..
    (BT.Registry.IsSigned() and BT.Lf("community_signed_list", BT.Security.AuthorityGuild() or "?") or BT.L.community_unsigned_list) .. "|r")
  local officer = N.CanEdit()
  -- typing a guild name approves it for the whole community: key holders only
  local ruler = BT.Security.CanRule()
  addBox:SetShown(ruler)
  addBtn:SetShown(ruler)
  editNote:SetText(officer and L.community_officer_help or L.community_officers_only)
  chatCheck:SetChecked(BT.db.communityChat)
  local canTest = #testGuilds() > 0
  if testArea then testArea:SetShown(canTest) end
  if canTest then testGuildBtn:SetLabel("< " .. N.ColoredGuild(testGuild()) .. " >") end
  list:SetData(rows(), true)
  panel.empty:SetShown(#list.data == 0)
end
table.insert(listeners, function() N.Refresh() end)

local function colorMenu(gname)
  local items = {}
  for _, p in ipairs(N.PALETTE) do
    items[#items + 1] = { text = "|cff" .. p.hex .. p.name .. "|r", onClick = function() N.SetColor(gname, p.hex) end }
  end
  UI.Menu(BT.Lf("community_color_of", gname), items)
end

local function rowMenu(it)
  if not it then return end
  local items = {}
  if it.kind == "ally" then
    items[#items + 1] = { text = L.ally_show_online, onClick = function() N.OpenAllyRoster(it.name) end }
  end
  if N.CanEdit() then
    if it.kind == "ally" then
      items[#items + 1] = { text = L.community_change_color, onClick = function() colorMenu(it.name) end }
      -- (my company's other guild: banners always, from its signed officers - nothing to switch)
      if not BT.IsSisterGuild(it.name) then
        items[#items + 1] = { text = (it.a.banners ~= true) and L.community_banners_on or L.community_banners_off,
                              onClick = function() N.ToggleBanners(it.name) end }
      end
      items[#items + 1] = { text = L.community_test_as, onClick = function()
        for i, g in ipairs(testGuilds()) do if g == it.name then testIdx = i end end
        N.TestChat(it.name, testBox:GetText())
      end }
      items[#items + 1] = { text = L.community_remove, onClick = function()
        UI.Menu(BT.Lf("community_remove_q", it.name), {
          { text = L.yes, onClick = function() N.RemoveAlly(it.name) end }, { text = L.no } })
      end }
    elseif it.kind == "blocked" then
      items[#items + 1] = { text = L.community_unblock, onClick = function() N.AddAlly(it.name) end }
    end
  end
  -- the whole community: only Blacktide's leaders with the authority key
  if BT.Security.CanRule() then
    if it.kind == "seen" then
      items[#items + 1] = { text = L.community_invite_this, onClick = function() N.AddAlly(it.name) end }
    elseif it.kind == "ally" and not BT.Security.IsAuthorityGuild(it.name) and BT.Security.CanRemoveGuild() then
      -- (removing a guild from the whole Armada: guild ranks 0 / 1 only)
      items[#items + 1] = { text = L.community_remove_all, onClick = function()
        UI.Menu(BT.Lf("community_remove_all_q", it.name), {
          { text = L.yes, onClick = function() N.RemoveFromCommunity(it.name) end }, { text = L.no } })
      end }
    end
  elseif it.kind == "seen" then
    items[#items + 1] = { text = BT.Lf("community_ask_authority", BT.Security.AuthorityGuild() or "?") }
  end
  items[#items + 1] = { text = L.back }
  UI.Menu(it.name, items)
end

local function testMenu()
  if #testGuilds() == 0 then return end           -- (no guild to preview yet)
  UI.Menu(L.community_test_title, {
    { text = BT.Lf("community_test_chat_as", testGuild()), onClick = function() N.TestChat(testGuild(), testBox:GetText()) end },
    { text = L.community_test_banner_btn, onClick = function() N.TestBanner(testGuild()) end },
    { text = L.community_test_next, keepOpen = true, onClick = function() testIdx = testIdx + 1; N.Refresh() end },
    { text = L.back },
  })
end

function N.BuildNetwork()
  panel = CreateFrame("Frame")

  myGuildText = UI.Text(panel, BT.Font("GameFontNormalLarge"))
  myGuildText:SetPoint("TOPLEFT", 0, -2)
  myGuildText:SetPoint("RIGHT", panel, "RIGHT", -340, 0)      -- (stops before the chat check box)
  myGuildText:SetJustifyH("LEFT")
  myGuildText:SetWordWrap(false)
  myCountText = UI.Text(panel, BT.Font("GameFontHighlightSmall"))
  myCountText:SetPoint("TOPLEFT", 0, -22)
  myCountText:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  -- (its own line: it no longer runs into the guild name)
  statusText = UI.Text(panel, BT.Font("GameFontHighlightSmall"))
  statusText:SetPoint("TOPLEFT", 0, -40)
  statusText:SetPoint("RIGHT", panel, "RIGHT", 0, 0)
  statusText:SetJustifyH("LEFT")
  statusText:SetWordWrap(false)

  chatCheck = UI.Check(panel, "community_show_chat", nil, function(on)
    BT.db.communityChat = on
  end, 330)
  chatCheck:SetPoint("TOPRIGHT", 0, -2)

  local head = UI.Text(panel, BT.Font("GameFontNormal"), "community_allies")
  head:SetPoint("TOPLEFT", 0, -68)
  head:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  addBtn = UI.Button(panel, 90, 24, "community_add", function()
    if N.AddAlly(addBox:GetText()) then addBox:SetText("") end
    addBox:ClearFocus()
  end)
  addBtn:SetPoint("TOPRIGHT", 0, -62)
  addBox = UI.EditBox(panel, 220, 24)
  addBox:SetPoint("RIGHT", addBtn, "LEFT", -6, 0)
  addBox:SetMaxLetters(40)
  UI.Placeholder(addBox, "community_add_ph")
  addBox:SetScript("OnEnterPressed", function(s)
    if N.AddAlly(s:GetText()) then s:SetText("") end
    s:ClearFocus()
  end)

  local heads = { { "col_guild", 30 }, { "col_color", 300 }, { "col_banners", 420 }, { "col_status", 530 } }
  for _, h in ipairs(heads) do
    local fs = UI.Text(panel, BT.Font("GameFontNormalSmall"), h[1])
    fs:SetPoint("TOPLEFT", h[2], -94)
    fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  end

  list = UI.VList(panel, {
    rows = 6, rowH = 36, width = 740,
    cols = { { x = 30, w = 262 }, { x = 300, w = 110 }, { x = 420, w = 100 }, { x = 530, w = 190 } },
    buildRow = function(r)
      r.swatch = r:CreateTexture(nil, "ARTWORK")
      r.swatch:SetSize(14, 14)
      r.swatch:SetPoint("LEFT", 8, 0)
      -- the last column on two lines: online / last seen, then "x / y with the addon"
      r.cols[4]:ClearAllPoints()
      r.cols[4]:SetPoint("LEFT", 530, 7)
      r.sub = r:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlightSmall"))
      r.sub:SetPoint("LEFT", 530, -8)
      r.sub:SetWidth(190)
      r.sub:SetJustifyH("LEFT")
      r.sub:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    end,
  })
  list.frame:SetPoint("TOPLEFT", 0, -110)
  list.render = function(row, it)
    if it.kind == "ally" then
      local hex = it.a.color or "ffffff"
      row.swatch:SetColorTexture(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, 1)
      row.swatch:Show()
      row.cols[1]:SetText("|cff" .. hex .. it.name .. "|r")
      row.cols[2]:SetText(N.ColorName(hex))
      row.cols[3]:SetText(BT.IsSisterGuild(it.name) and L.community_banners_always or (it.a.banners == true and L.on or L.off))
    else
      row.swatch:Hide()
      row.cols[1]:SetText(it.name)
      row.cols[1]:SetAlpha(0.6)
      row.cols[2]:SetText("")
      row.cols[3]:SetText("")
    end
    local s = it.seen
    row.sub:SetText(s and s.total and it.kind ~= "seen" and BT.Lf("addon_users", s.users or 0, s.total) or "")
    if it.kind == "blocked" then
      row.cols[4]:SetText("|cffd8423f" .. L.community_blocked .. "|r")
    elseif it.kind == "seen" and s and s.pending then
      row.cols[4]:SetText("|cffe3d8c4" .. L.community_wants_join .. "|r")
    elseif it.kind == "seen" then
      row.cols[4]:SetText(L.community_not_allied)
    elseif s and BT.Now() - (s.t or 0) < 3600 then
      -- (an older hello: say when it was, those players may have gone)
      local old = BT.Now() - (s.t or 0) > 300
      row.cols[4]:SetText("|cff6fae8f" .. BT.Lf("community_online", s.online or 0) .. "|r" ..
        (old and ("  |cff978f9a(" .. BT.Bounty.Ago(s.t) .. ")|r") or ""))
    elseif s then
      row.cols[4]:SetText(BT.Lf("community_last_seen", BT.Bounty.Ago(s.t)))
    else
      row.cols[4]:SetText("|cff978f9a" .. L.community_never .. "|r")
    end
  end
  list.onActivate = rowMenu
  list.onClick = function(it) rowMenu(it) end
  list.onLeft = function(it) if it and it.kind == "ally" then N.CycleColor(it.name, -1) end end
  list.onRight = function(it) if it and it.kind == "ally" then N.CycleColor(it.name, 1) end end
  list.onAlt = function()
    BT.db.communityChat = not BT.db.communityChat
    chatCheck:SetChecked(BT.db.communityChat)
  end
  list.onAlt2 = testMenu

  panel.empty = UI.Text(panel, BT.Font("GameFontHighlight"), "community_empty")
  panel.empty:SetPoint("TOPLEFT", 30, -120)
  panel.empty:SetWidth(680)
  panel.empty:SetJustifyH("LEFT")
  panel.empty:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  editNote = UI.Text(panel, BT.Font("GameFontHighlightSmall"))
  editNote:SetPoint("TOPLEFT", 0, -324)
  editNote:SetWidth(740)
  editNote:SetJustifyH("LEFT")
  editNote:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  -- test area
  local tbox = UI.Box(panel)
  testArea = tbox
  tbox:SetPoint("TOPLEFT", 0, -350)
  tbox:SetPoint("BOTTOMRIGHT", 0, 0)
  local tTitle = UI.Text(tbox, BT.Font("GameFontNormal"), "community_test_title")
  tTitle:SetPoint("TOPLEFT", 10, -10)
  tTitle:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  local tHelp = UI.Text(tbox, BT.Font("GameFontHighlightSmall"), "community_test_help")
  tHelp:SetPoint("LEFT", tTitle, "RIGHT", 10, 0)
  tHelp:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  testGuildBtn = UI.Button(tbox, 230, 26, nil, function(_, btn)
    testIdx = testIdx + ((btn == "RightButton") and -1 or 1)
    if testIdx < 1 then testIdx = #testGuilds() end
    N.Refresh()
  end)
  testGuildBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  testGuildBtn:SetPoint("TOPLEFT", 10, -36)
  testBox = UI.EditBox(tbox, 300, 26)
  testBox:SetPoint("LEFT", testGuildBtn, "RIGHT", 8, 0)
  testBox:SetMaxLetters(200)
  UI.Placeholder(testBox, "community_test_ph")
  testBox:SetScript("OnEnterPressed", function(s)
    N.TestChat(testGuild(), s:GetText())
    s:SetText("")
  end)
  local prev = UI.Button(tbox, 90, 26, "community_preview", function() N.TestChat(testGuild(), testBox:GetText()) end)
  prev:SetPoint("LEFT", testBox, "RIGHT", 8, 0)
  local tb = UI.Button(tbox, 230, 26, "community_test_banner_btn", function() N.TestBanner(testGuild()) end)
  tb:SetPoint("TOPLEFT", testGuildBtn, "BOTTOMLEFT", 0, -8)

  panel.OnShowTab = function()
    BT.RequestRoster()
    N.Refresh()
    N.SyncNow()
  end
  panel.onAction = function(action) list:HandleAction(action) end
  panel.hintKey = "hint_network"
  UI.OnRefresh(function() N.Refresh() end)
  return panel
end

-- ---------------------------------------------------------------------------
--  Online members of allied guilds
--    AQ  guild            (channel) "who of <guild> is online?"
--    AR  idx total list   (channel) answer, list = name:class:level:addon(1 or empty);...
--  One member of the asked guild answers (the first one; the others see the
--  answer and stay quiet). The list comes from that member's guild roster,
--  so members without the addon are included too.
-- ---------------------------------------------------------------------------
N.allyRoster = {}      -- guild -> { t, members = { {name, class, level, zone}, ... } }
local rosterAnswered = 0

-- Name, class and level only: zones are NOT shared (anyone on the channel can
-- ask by naming an allied guild, and on a PvP realm a member's location is
-- worth protecting).
-- (the 4th field: "1" = has the addon; older versions read the first three)
local function packMember(m)
  return (m.name:gsub("[:;%^|]", " ")) .. ":" .. (m.class or "") .. ":" .. (m.level or 0) .. ":" .. (BT.HasAddon(m.name) and "1" or "")
end

local function sendRoster()
  local online = {}
  for _, m in pairs(BT.roster) do if m.online then online[#online + 1] = packMember(m) end end
  table.sort(online)
  local chunks, cur = {}, {}
  local len = 0
  for _, s in ipairs(online) do
    if len + #s + 1 > 170 and #cur > 0 then chunks[#chunks + 1] = table.concat(cur, ";"); cur, len = {}, 0 end
    cur[#cur + 1] = s
    len = len + #s + 1
  end
  if #cur > 0 then chunks[#chunks + 1] = table.concat(cur, ";") end
  if #chunks == 0 then chunks[1] = "" end
  for i, c in ipairs(chunks) do BT.Comms.Community("AR", i, #chunks, c) end
end

BT.Comms.On("AQ", function(sender, dist, gk, guild)
  if dist ~= "CHANNEL" or BT.Comms.fromOwn then return end
  if not guild or guild:lower() ~= (BT.GuildName() or ""):lower() then return end
  if not BT.Security.Allow("roster_ask", BT.Comms.fromGuild or "?", 30) then return end
  local asked = GetTime()
  BT.After(0.5 + math.random() * 3.5, function()
    if rosterAnswered >= asked then return end
    rosterAnswered = GetTime()
    sendRoster()
  end)
end)

BT.Comms.On("AR", function(sender, dist, gk, idx, total, list)
  if dist ~= "CHANNEL" then return end
  if BT.Comms.fromOwn then rosterAnswered = GetTime() return end   -- a guildmate answered
  local key = (BT.Comms.fromGuild or ""):lower()
  idx = tonumber(idx) or 1
  -- only answers I asked for (in the last minute), and a sane size
  local asked = N.rosterAsked[key]
  if not asked or GetTime() - asked > 60 then return end
  -- kept under the name I asked with (the window looks it up by that name)
  local g = N.rosterAskedName[key] or BT.Comms.fromGuild
  local r = N.allyRoster[g]
  if not r or idx == 1 then r = { t = BT.Now(), members = {}, by = sender }; N.allyRoster[g] = r end
  r.got = GetTime()
  for entry in (list or ""):gmatch("[^;]+") do
    if #r.members >= 500 then break end
    local name, class, level, addon = entry:match("^([^:]*):([^:]*):([^:]*):?(%d?)")
    if name and name ~= "" then
      r.members[#r.members + 1] = { name = BT.Short(BT.Security.CleanName(name, 40)), class = (class or ""):match("^%u+$") or "",
                                    level = math.max(0, math.min(tonumber(level) or 0, 100)), addon = addon == "1" }
    end
  end
  if N.RefreshAllyRoster then N.RefreshAllyRoster() end
end)

N.rosterAsked, N.rosterAskedName = {}, {}
-- Ask; no answer after 8 s: ask once more; still none after 16 s: say so
-- (nobody of that guild with the addon online, or their Armada channel differs).
function N.RequestAllyRoster(guild, retry)
  if not guild then return end
  local key = guild:lower()
  local now = GetTime()
  N.rosterAsked[key], N.rosterAskedName[key] = now, guild
  if not BT.Comms.Community("AQ", guild) then
    if N.SetAllyStatus then N.SetAllyStatus(guild, L.ally_no_channel) end
    return
  end
  BT.After(8, function()
    local r = N.allyRoster[guild]
    if r and r.t and (r.got or 0) >= now then return end           -- answered
    if not retry then N.RequestAllyRoster(guild, true) return end
    if not r and N.SetAllyStatus then N.SetAllyStatus(guild, BT.Lf("ally_no_answer", guild)) end
  end)
end

local arWin, arList, arGuild

-- a line in the ally roster window, when it shows that guild
function N.SetAllyStatus(guild, text)
  if arWin and arWin:IsShown() and arGuild == guild then arWin.status:SetText(text) end
end

function N.RefreshAllyRoster()
  if not arWin or not arWin:IsShown() then return end
  local r = N.allyRoster[arGuild]
  local data = {}
  if r then
    for _, m in ipairs(r.members) do data[#data + 1] = m end
    table.sort(data, function(a, b) return a.name < b.name end)
  end
  arList:SetData(data, true)
  if r then
    local n = 0
    for _, m in ipairs(data) do if m.addon then n = n + 1 end end
    arWin.status:SetText(BT.Lf("ally_online_status", #data, BT.Bounty.Ago(r.t), r.by or "?") .. "  |  " .. BT.Lf("addon_online_count", n))
  else
    arWin.status:SetText(L.ally_asking)
  end
end

local function memberMenu(m)
  if not m then return end
  local items = {
    { text = L.act_whisper, onClick = function()
        if ChatFrame_SendTell then ChatFrame_SendTell(m.name) elseif ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. m.name .. " ") end
      end },
    { text = L.act_invite, onClick = function()
        if C_PartyInfo and C_PartyInfo.InviteUnit then C_PartyInfo.InviteUnit(m.name) elseif InviteUnit then InviteUnit(m.name) end
      end },
    { text = L.rp_profile, onClick = function() BT.Players.ShowProfile(m.name) end },
    { text = L.back },
  }
  UI.Menu(BT.FullName(m.name), items)
end

function N.OpenAllyRoster(guild)
  if not arWin then
    arWin = UI.Window("BlacktideAllyRosterFrame", 560, 470, nil, { plaqueW = 320 })
    arWin.hintFn = function() return L.hint_ally_roster end
    local c = arWin.content
    arWin.status = UI.Text(c, BT.Font("GameFontHighlightSmall"))
    arWin.status:SetPoint("TOPLEFT", 0, -4)
    arWin.status:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    local refresh = UI.Button(c, 100, 24, "refresh_btn", function() N.RequestAllyRoster(arGuild) end)
    refresh:SetPoint("TOPRIGHT", 0, 0)
    arList = UI.VList(c, {
      rows = 14, rowH = 26, width = 520,
      cols = { { x = 30, w = 230 }, { x = 262, w = 40, justify = "CENTER" }, { x = 310, w = 200 } },
      buildRow = function(r)
        r.cIcon = r:CreateTexture(nil, "ARTWORK")
        r.cIcon:SetSize(18, 18)
        r.cIcon:SetPoint("LEFT", 6, 0)
      end,
    })
    arList.frame:SetPoint("TOPLEFT", 0, -32)
    arList.render = function(row, m)
      if BT.SetClassIcon(row.cIcon, m.class) then row.cIcon:Show() else row.cIcon:Hide() end
      row.cols[1]:SetText(BT.FullName(m.name,BT.ClassHex(m.class)))
      row.cols[2]:SetText(m.level > 0 and m.level or "")
      row.cols[3]:SetText(m.addon and ("|cff6fae8f" .. L.has_addon .. "|r") or "|cff978f9a-|r")
    end
    arList.onActivate = memberMenu
    arList.onClick = function(m) memberMenu(m) end
    arList.onAlt = function(m)
      if ChatFrame_SendTell then ChatFrame_SendTell(m.name) end
    end
    arWin.ctx.onAction = function(action)
      if action == "BACK" then arWin:Hide() return end
      if action == "ALT2" then N.RequestAllyRoster(arGuild) return end
      arList:HandleAction(action)
    end
  end
  arGuild = guild
  arWin.title:SetText(BT.Lf("ally_online_title", "|cff" .. N.AllyColor(guild) .. guild .. "|r"))
  arWin:Show()
  N.RefreshAllyRoster()
  local r = N.allyRoster[guild]
  if not r or BT.Now() - (r.t or 0) > 30 then N.RequestAllyRoster(guild) end
end

-- ---------------------------------------------------------------------------
--  Joining the BBG Community
--
--  1. A player of a guild that is not a member logs in: the addon asks the
--     community (CM) and keeps asking every 2 minutes. Every member guild
--     shows that guild as "Wants to join" (officers get a chat notice).
--  2. An officer of ANY member guild approves it: the registry
--     (Registry.lua) gets the new entry and broadcasts it to every addon user,
--     members and unguilded players alike.
--  3. The approved guild's players unlock the full addon on the spot; every
--     member guild sees the new guild as an ally (chat, banners, bounties).
--    CM   (channel, from a guild that is not a member) "may we join?"
-- ---------------------------------------------------------------------------
local lastAsk, lastSync = 0, 0

function N.AskMembership() end -- External guild admissions are retired in this branch.

-- Community tab opened: refresh online counts (one member of every guild
-- answers with its online count) and check that everybody has the same
-- guild list (registry version). At most every 15 s.
function N.SyncNow()
  if GetTime() - lastSync < 15 then return end
  lastSync = GetTime()
  BT.Registry.Announce()
  if BT.InGuild() and BT.Comms.CommunityId() then askHello(true) end
end

-- Registry changes: refresh, banners, and unlock my guild when it gets in.
BT.Registry.OnChange(function()
  changed()
end)

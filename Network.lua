local ADDON, BT = ...

-- ============================================================================
--  BBG Community: allied guilds sharing chat, announcements and bounties.
--
--  * Members of allied guilds join one hidden, password-protected channel.
--    Its name and password are set by officers in game (/bt channel) and
--    shared with the guild over the guild addon channel; they are never in
--    the source. Changing them (/bt channel new) shuts out anyone who leaked.
--  * Each guild keeps its own list of allied guilds, with a color per guild.
--    Only officers can change it; the list is synced to every member of the
--    guild. A guild's messages only show up in guilds that have it on their
--    list, so an alliance is two guilds adding each other.
--  * Every channel message names the sender's guild. That claim is checked
--    (N.Authenticate): my guild = the sender must be in my guild roster;
--    another guild = it must be on my list and match what the game showed
--    about that sender (or, if never seen, the first guild they claimed).
--  * Guild chat: only players who turn on "Share my guild chat" send their
--    /g lines. Members of allied guilds see them in their guild chat.
--  * Officer announcements can go to the whole community (Announce tab).
--    Bounties are shared with the community by default.
--
--  Wire (community channel, see Comms.lua):
--    CH  online version ask        hello / "who is here?"
--    GC  part total class full text   guild chat line
--  Wire (guild):
--    CF  rev by idx total name color banners   allied guild list (officers)
--    CQ  rev                                   "send me the list" (login)
--    CK  rev name password                     community channel (officers)
--    KQ  rev                                   "send me the channel" (login)
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local N = {}
BT.Network = N

N.PALETTE = {
  { "ffffff", "pal_white" }, { "ff3030", "pal_red" }, { "ff2400", "pal_scarlet" }, { "e2481f", "pal_ember" },
  { "ff8c1a", "pal_orange" }, { "ffd100", "pal_gold" }, { "ffff66", "pal_yellow" }, { "66ff66", "pal_green" },
  { "33e0c0", "pal_teal" }, { "55d8ff", "pal_cyan" }, { "4d8cff", "pal_blue" }, { "b070ff", "pal_purple" },
  { "ff70c0", "pal_pink" }, { "b0b0b0", "pal_gray" },
}

local function cc() return BT.Config.community end
-- The community settings belong to a GUILD (the saved data is shared by all
-- characters of the account, who may be in different guilds).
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
  -- a guild never lists itself (old shared lists could contain it)
  for i = #d.allies, 1, -1 do
    if g ~= "-" and type(d.allies[i].name) == "string" and d.allies[i].name:lower() == g:lower() then table.remove(d.allies, i) end
  end
  return d
end
N.Data = cfgData

-- My guild accepted the community invitation (guilds of Config.guilds are
-- always in).
function N.IsApproved()
  return BT.db ~= nil and BT.GuildName() ~= nil and cfgData().approved == true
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

-- A guild is an ally only when my guild's officers put it on our list (and
-- did not block it). Nothing received from the channel can add a guild.
function N.IsAlly(gname)
  if not gname or gname == "" then return false end
  local a = findAlly(gname)
  return a ~= nil and not a.blocked
end

-- ---------------------------------------------------------------------------
--  Who sent it: guild of a community channel sender
--  BT.db.senderGuild[name] = { g = guild, v = true if read from the game, t }
--    * verified: GetGuildInfo(unit) when the player is targeted, moused over,
--      on a nameplate or in my group. Always wins over a claim.
--    * pinned: the first guild a never-seen sender claimed. A later claim of
--      another guild is refused. Pins expire after 7 days of silence.
-- ---------------------------------------------------------------------------
local PIN_KEEP, VERIFIED_KEEP, MAX_BINDINGS = 7 * 86400, 30 * 86400, 1000

local function bindings() return BT.db.senderGuild end

local function liveBinding(name)
  local b = bindings()[name]
  if not b then return nil end
  local keep = b.v and VERIFIED_KEEP or PIN_KEEP
  if BT.Now() - (b.t or 0) > keep then
    bindings()[name] = nil
    return nil
  end
  return b
end

-- Returns ok, isOwnGuild.
function N.Authenticate(sender, gname)
  if not BT.db or type(sender) ~= "string" or type(gname) ~= "string" or gname == "" then return false end
  if BT.SameGuild(gname, BT.GuildName()) then
    -- my guild: the server roster is the proof
    return BT.roster[sender] ~= nil, true
  end
  if BT.roster[sender] then return false end        -- a guildmate posing as another guild
  if not N.IsAlly(gname) then return false end
  local b = liveBinding(sender)
  if b then
    if not BT.SameGuild(b.g, gname) then return false end
    if not b.v then b.t = BT.Now() end
    return true, false
  end
  bindings()[sender] = { g = gname, t = BT.Now() }
  BT.CapTable(bindings(), MAX_BINDINGS)
  return true, false
end

-- Guild read from the game for a visible player (only kept for players that
-- matter: already known senders, or members of an allied guild).
local function verifyUnit(unit)
  if not BT.db or not unit or not UnitExists(unit) or not UnitIsPlayer(unit) or UnitIsUnit(unit, "player") then return end
  local name = BT.UnitFullName(unit)
  if not name or name == "?" then return end
  -- same key format as Comms: another realm's player keeps the realm
  local _, realm = UnitName(unit)
  if type(realm) == "string" and realm ~= "" then
    local mine = (GetNormalizedRealmName and GetNormalizedRealmName()) or ""
    if realm:gsub("[%s%-]", ""):lower() ~= mine:lower() then name = BT.SenderKey(name, realm) end
  end
  if BT.roster[name] then return end
  local guild = GetGuildInfo and GetGuildInfo(unit)
  if type(guild) ~= "string" or guild == "" or (issecretvalue and issecretvalue(guild)) then return end
  local s = bindings()
  if not s[name] and not N.IsAlly(guild) then return end
  s[name] = { g = guild, v = true, t = BT.Now() }
  BT.CapTable(s, MAX_BINDINGS)
end
N.VerifyUnit = verifyUnit

BT.On("PLAYER_TARGET_CHANGED", function() verifyUnit("target") end)
BT.On("UPDATE_MOUSEOVER_UNIT", function() verifyUnit("mouseover") end)
BT.On("NAME_PLATE_UNIT_ADDED", function(_, unit) verifyUnit(unit) end)
BT.On("GROUP_ROSTER_UPDATE", function()
  for i = 1, 4 do verifyUnit("party" .. i) end
  for i = 1, 40 do verifyUnit("raid" .. i) end
end)

function N.IsBlocked(gname)
  local a = findAlly(gname)
  return a ~= nil and a.blocked == true
end

function N.AllyColor(gname)
  local a = findAlly(gname)
  return (a and a.color) or cc().defaultAllyColor or "ffffff"
end

function N.ShowsBanners(gname)
  if not N.IsAlly(gname) then return false end
  local a = findAlly(gname)
  return not a or a.banners ~= false
end

function N.ColoredGuild(gname)
  local name = BT.SafeName(gname)
  return "|cff" .. N.AllyColor(gname) .. "<" .. (name ~= "" and name or "?") .. ">|r"
end

function N.ColorName(hex)
  for _, p in ipairs(N.PALETTE) do if p[1] == hex then return L[p[2]] end end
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
    local flag = a.blocked and 2 or (a.banners == false and 0 or 1)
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
  a = { name = gname, color = cc().defaultAllyColor or "ffffff", banners = true }
  table.insert(cfgData().allies, a)
  return a
end

function N.AddAlly(gname)
  gname = BT.Clip(BT.Trim((gname or ""):gsub("[|%^]", "")), 40)
  if gname == "" or not N.CanEdit() then return false end
  if gname:lower() == (BT.GuildName() or ""):lower() then return false end
  local a = findAlly(gname)
  if a and not a.blocked then return false end
  a = entry(gname)
  a.blocked = nil
  edited()
  -- invite it right away on the lobby (its online officers get the "accept?"
  -- popup). They still need the channel name and password from an officer.
  if BT.db.communitySeen[gname] then BT.db.communitySeen[gname].pending = nil end
  BT.Comms.Lobby("CI", gname)
  BT.Print(BT.Lf("community_share_channel", gname))
  return true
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
  local idx = 1
  for i, p in ipairs(N.PALETTE) do if p[1] == a.color then idx = i end end
  idx = (idx - 1 + (dir or 1)) % #N.PALETTE + 1
  a.color = N.PALETTE[idx][1]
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
  a.banners = (a.banners == false)
  edited()
end

-- receiving the list: only lists SENT by an officer of this guild count (the
-- sender is checked against the server roster; the "by" field is not trusted)
local pending
BT.Comms.On("CF", function(sender, dist, gk, rev, by, idx, total, name, color, banners, approved)
  if dist ~= "GUILD" then return end
  rev, idx, total = tonumber(rev) or 0, tonumber(idx) or 0, math.min(tonumber(total) or 0, 100)
  if not BT.IsOfficerName(sender) then return end
  N.syncSeen = math.max(N.syncSeen or 0, rev)   -- only officers' lists count as "already sent"
  by = sender
  if rev <= cfgData().rev then return end
  if not pending or pending.rev ~= rev or pending.by ~= by then pending = { rev = rev, by = by, total = total, got = 0, list = {}, approved = (approved == "1") } end
  if total > 0 and idx >= 1 and idx <= total and not pending.list[idx] then
    color = (color or ""):match("^%x%x%x%x%x%x$") and color:lower() or "ffffff"
    pending.list[idx] = { name = BT.SafeName(name, 40), color = color, banners = banners ~= "0", blocked = (banners == "2") or nil }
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

-- only officers answer: receivers only accept lists sent by an officer
BT.Comms.On("CQ", function(sender, dist, gk, rev)
  if dist ~= "GUILD" or not BT.IsOfficerSelf() then return end
  local mine = cfgData().rev
  if mine <= (tonumber(rev) or 0) then return end
  BT.After(2 + math.random() * 8, function()
    if (N.syncSeen or 0) >= mine then return end   -- someone already sent it
    sendConfig()
  end)
end)

-- ---------------------------------------------------------------------------
--  Community channel name + password (officers)
--  Stored per guild in cfgData().chan = { name, pw, rev, by }.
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

function N.ChannelName()
  if not BT.db or not BT.InGuild() then return nil end
  local c = cfgData().chan
  return c and c.name or nil
end

function N.ChannelInfo()
  if not BT.db or not BT.InGuild() then return nil end
  return cfgData().chan
end

local function nextRev(old)
  return math.max(BT.Now(), (old and old.rev or 0) + 1)
end

local function sendChannel(target)
  local c = cfgData().chan
  if not c then return end
  if target then
    BT.Comms.Whisper(target, "CK", c.rev or 0, c.name or "", c.pw or "")
  else
    BT.Comms.Broadcast("CK", c.rev or 0, c.name or "", c.pw or "")
  end
end

local function storeChannel(name, pw, rev, by)
  local d = cfgData()
  if name and name ~= "" then
    d.chan = { name = name, pw = pw, rev = rev, by = by }
  else
    d.chan = { rev = rev, by = by }      -- cleared
  end
  N.Join()
  changed()
end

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

-- A brand-new channel: its creator becomes the owner, so nobody can squat it,
-- and everyone who only knew the old one is shut out.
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
  if (dist ~= "GUILD" and dist ~= "WHISPER") or not BT.IsOfficerName(sender) then return end
  rev = tonumber(rev) or 0
  local old = cfgData().chan
  if rev <= ((old and old.rev) or 0) then return end
  if name == nil or name == "" then
    storeChannel(nil, nil, rev, sender)
  elseif validChannel(name) and validPassword(pw) then
    storeChannel(name, pw, rev, sender)
  end
end)

-- login: "send me the channel"; officers answer the asker only
BT.Comms.On("KQ", function(sender, dist, gk, rev)
  if dist ~= "GUILD" or not BT.IsOfficerSelf() or not BT.roster[sender] then return end
  local c = cfgData().chan
  if not c or (c.rev or 0) <= (tonumber(rev) or 0) then return end
  if not BT.Comms.Allow("KQ:" .. sender, 1, 60) then return end
  BT.After(1 + math.random() * 4, function() sendChannel(BT.WhisperTarget(sender)) end)
end)

-- ---------------------------------------------------------------------------
--  Hidden channels
-- ---------------------------------------------------------------------------
local function ourChannels()
  local t = { cc().lobby }
  local n = N.ChannelName()
  if n then t[#t + 1] = n end
  return t
end

local function hideChannel()
  for _, name in ipairs(ourChannels()) do
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
      local f = _G["ChatFrame" .. i]
      if f and ChatFrame_RemoveChannel then pcall(ChatFrame_RemoveChannel, f, name) end
    end
  end
end

local function isOurChannel(...)
  local names = ourChannels()
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if type(v) == "string" and not (issecretvalue and issecretvalue(v)) then
      local lv = v:lower()
      for _, name in ipairs(names) do
        if lv:find(name:lower(), 1, true) then return true end
      end
    end
  end
  return false
end

local function noticeFilter(_, _, ...)
  if isOurChannel(...) then return true end
  return false
end

local function askHello(ask)
  local online = 0
  for _, m in pairs(BT.roster) do if m.online then online = online + 1 end end
  local t = (BT.Plates and BT.Plates.MyTabard()) or {}
  BT.Comms.Community("CH", online, BT.Config.version, ask and "?" or "", t.emblem or 0, t.bg or "", t.bd or "", t.ec or "")
end

local joinedName
local function leave(name)
  if name and LeaveChannelByName and GetChannelName and (tonumber((GetChannelName(name))) or 0) > 0 then
    pcall(LeaveChannelByName, name)
  end
end

function N.Join()
  if not JoinTemporaryChannel then return end
  local want = N.ChannelName()
  local c = N.ChannelInfo()
  -- the old public channel of 0.5.x (its password was in the source)
  for _, old in ipairs(cc().legacyChannels or {}) do
    if not want or old:lower() ~= want:lower() then leave(old) end
  end
  -- the channel changed (officer set a new one): leave the old one
  if joinedName and joinedName ~= want then leave(joinedName) end
  joinedName = want
  -- lobby: everybody (players without a guild send join requests there)
  if not BT.Comms.LobbyId() then pcall(JoinTemporaryChannel, cc().lobby) end
  -- community: only members, only once an officer set it
  if want and c and c.pw and not BT.Comms.CommunityId() then
    pcall(JoinTemporaryChannel, want, c.pw)
  end
  BT.After(1, hideChannel)
  BT.After(3, function()
    hideChannel()
    if BT.Comms.CommunityId() then
      askHello(true)
      N.AskMembership()
    end
    changed()
  end)
end

BT.On("PLAYER_LOGIN", function()
  if ChatFrame_AddMessageEventFilter then
    for _, ev in ipairs({ "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER", "CHAT_MSG_CHANNEL",
                          "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE" }) do
      pcall(ChatFrame_AddMessageEventFilter, ev, noticeFilter)
    end
  end
  BT.After(8, N.Join)
  BT.After(20, function()
    if IsInGuild and IsInGuild() then
      BT.Comms.Broadcast("CQ", cfgData().rev)
      local ch = cfgData().chan
      BT.Comms.Broadcast("KQ", ch and ch.rev or 0)
    end
  end)
  BT.After(30, function()
    local now = BT.Now()
    for g, s in pairs(BT.db.communitySeen) do
      local keep = N.IsAlly(g) and 60 or 7
      if now - (s.t or 0) > keep * 86400 then BT.db.communitySeen[g] = nil end
    end
    for name in pairs(bindings()) do liveBinding(name) end   -- drops expired ones
  end)
end)
BT.On("PLAYER_GUILD_UPDATE", function() BT.After(3, N.Join) end)

-- Seen guilds (Community tab). Capped: allies are kept, the oldest others go.
local MAX_SEEN = 100
local function noteSeen(g, data)
  BT.db.communitySeen[g] = data
  BT.CapTable(BT.db.communitySeen, MAX_SEEN, "t", function(k) return N.IsAlly(k) end)
end

-- hello: remember which allied guilds are around; one member per guild answers
local helloPending = {}
BT.Comms.On("CH", function(sender, dist, gk, online, version, ask, emblem, bg, bd, ec)
  if BT.Comms.fromChannel ~= "community" then return end
  local g = BT.Comms.fromGuild
  if BT.Comms.fromOwn then
    helloPending.cancel = true          -- a guildmate is already answering
    return
  end
  if not BT.Comms.Allow("CH:" .. sender, 2, 30) then return end
  -- the sender was authenticated as a member of an allied guild (Comms.lua)
  version = tostring(version or ""):match("^%d+%.%d+%.?%d*$")
  noteSeen(g, { t = BT.Now(), online = math.min(tonumber(online) or 0, 1000), version = version, last = sender })
  if BT.Plates then BT.Plates.StoreTabard(g, emblem, bg, bd, ec) end
  changed()
  if ask == "?" and BT.Comms.Allow("CHans:" .. g, 1, 30) then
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
local function chatShade()
  local c = cc().chatColor or { 0.55, 0.92, 0.62 }
  return c[1], c[2], c[3]
end

-- Text of an allied guild's chat line: every escape is neutralised except
-- item links, which are rebuilt from a strict pattern.
function N.CleanChat(text)
  text = tostring(text or ""):gsub("%c", " ")
  local links = {}
  text = text:gsub("|c(%x%x%x%x%x%x%x%x)|H(item:[%-%d:]+)|h%[([^|%]]*)%]|h|r", function(col, item, name)
    links[#links + 1] = "|c" .. col .. "|H" .. item .. "|h[" .. name .. "]|h|r"
    return "\1" .. #links .. "\1"
  end)
  text = text:gsub("|", "||")
  return (text:gsub("\1(%d+)\1", function(i) return links[tonumber(i)] or "" end))
end

-- Prints one community line in every chat window that shows guild chat.
-- `text` must already be clean (N.CleanChat or our own test text).
function N.ShowChat(gname, sender, class, full, text)
  sender = BT.SafeName(sender)
  local name = BT.SafeName((full and full ~= "") and full or sender)
  local link = "|Hplayer:" .. sender .. "|h[" .. BT.ClassHex(class) .. name .. "|r]|h"
  local ok, processed = pcall(BT.Emblem.Process, text)
  if ok and processed then text = processed end
  local line = "|cff" .. N.AllyColor(gname) .. "[" .. BT.SafeName(gname) .. "]|r " .. link .. ": " .. text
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

local MAXPART = 150
BT.On("CHAT_MSG_GUILD", function(_, text, author)
  if type(text) ~= "string" or (issecretvalue and (issecretvalue(text) or issecretvalue(author))) then return end
  -- opt-in: allied guilds can read what is shared, so nothing goes out unless
  -- the player turned on "Share my guild chat"
  if not BT.db or not BT.db.shareGuildChat then return end
  if not BT.IsMe(BT.Short(author)) or not BT.Comms.CommunityId() then return end
  local _, class = UnitClass("player")
  local full = BT.MyFullName()
  if full == BT.me then full = "" end
  local parts = {}
  local rest = text
  while #rest > 0 and #parts < 3 do
    local p = BT.Clip(rest, MAXPART)
    if p == "" then break end
    parts[#parts + 1] = p
    rest = rest:sub(#p + 1)
  end
  for i, p in ipairs(parts) do
    BT.Comms.Community("GC", i, #parts, class or "", full, p)
  end
end)

local chatBuf = {}
BT.Comms.On("GC", function(sender, dist, gk, part, total, class, full, text)
  if BT.Comms.fromChannel ~= "community" or BT.Comms.fromOwn or not BT.db.communityChat then return end
  part, total = tonumber(part) or 1, math.min(math.max(tonumber(total) or 1, 1), 3)
  if part < 1 or part > total then return end
  text = BT.Clip(tostring(text or ""), 200)
  full = BT.SafeName(full, 40)
  local g = BT.Comms.fromGuild
  if BT.db.communitySeen[g] then BT.db.communitySeen[g].t = BT.Now() end
  if total <= 1 then
    N.ShowChat(g, sender, class, full, N.CleanChat(text))
    return
  end
  -- multi-part line: joined first, cleaned after (a link may span two parts)
  local buf = chatBuf[sender]
  if not buf or part == 1 or GetTime() - buf.t > 10 then
    buf = { parts = {}, n = 0, t = GetTime() }
    chatBuf[sender] = buf
  end
  if not buf.parts[part] then buf.parts[part] = text; buf.n = buf.n + 1 end
  if buf.n >= total then
    chatBuf[sender] = nil
    local joined = {}
    for i = 1, total do joined[i] = buf.parts[i] or "" end
    N.ShowChat(g, sender, class, full, N.CleanChat(table.concat(joined)))
  end
end)

-- ---------------------------------------------------------------------------
--  Tests (only on this screen: nothing is sent)
-- ---------------------------------------------------------------------------
N.SAMPLE_GUILD = "Artissanus Gherræ"
local SAMPLES = {
  { "Seraphine", "PRIEST", "Seraphine Valcourt" },
  { "Torvak", "WARRIOR", "Torvak Ironbrow" },
  { "Ilyndra", "MAGE", "" },
}

function N.TestChat(gname, text)
  text = BT.Trim(text)
  if text == "" then text = L.community_test_sample end
  text = N.CleanChat(text)
  local s = SAMPLES[math.random(#SAMPLES)]
  N.ShowChat(gname or N.SAMPLE_GUILD, s[1], s[2], s[3], text)
end

function N.TestBanner(gname)
  gname = gname or N.SAMPLE_GUILD
  BT.Alerts.Push({
    title = L.alert_t_officer,
    text = L.community_test_banner .. "\n|cffbbbbbb- " .. N.ColoredGuild(gname) .. " |cffbbbbbb(Seraphine)|r",
    sound = "officer",
  })
end

-- ---------------------------------------------------------------------------
--  Tab
-- ---------------------------------------------------------------------------
local panel, list, statusText, myGuildText, addBox, addBtn, editNote, chatCheck, testGuildBtn, testBox
local testIdx = 1

local function testGuilds()
  local out = {}
  for _, a in ipairs(cfgData().allies) do out[#out + 1] = a.name end
  if #out == 0 then out[1] = N.SAMPLE_GUILD end
  return out
end

local function testGuild()
  local t = testGuilds()
  if testIdx > #t then testIdx = 1 end
  return t[testIdx]
end

local function rows()
  local out, listed, others = {}, {}, {}
  local me = (BT.GuildName() or ""):lower()
  for _, a in ipairs(cfgData().allies) do
    listed[a.name:lower()] = true
    out[#out + 1] = { kind = a.blocked and "blocked" or "ally", name = a.name, a = a, seen = BT.db.communitySeen[a.name] }
  end
  -- guilds that asked to join (lobby) but are not on our list: an officer
  -- has to add them; nothing received makes a guild an ally by itself
  for g, s in pairs(BT.db.communitySeen) do
    if not listed[g:lower()] and g:lower() ~= me then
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
  local id = BT.Comms.CommunityId()
  if id then
    statusText:SetText("|cff66dd66" .. L.community_connected .. "|r")
  elseif not N.ChannelName() then
    statusText:SetText("|cffffaa33" .. L.channel_not_set .. "|r")
  else
    statusText:SetText("|cffff6655" .. L.community_offline .. "|r")
  end
  local officer = N.CanEdit()
  addBox:SetShown(officer)
  addBtn:SetShown(officer)
  editNote:SetText(officer and L.community_officer_help or L.community_officers_only)
  chatCheck:SetChecked(BT.db.communityChat)
  testGuildBtn:SetLabel("< " .. N.ColoredGuild(testGuild()) .. " >")
  list:SetData(rows(), true)
  panel.empty:SetShown(#list.data == 0)
end
table.insert(listeners, function() N.Refresh() end)

local function colorMenu(gname)
  local items = {}
  for _, p in ipairs(N.PALETTE) do
    items[#items + 1] = { text = "|cff" .. p[1] .. L[p[2]] .. "|r", onClick = function() N.SetColor(gname, p[1]) end }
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
      items[#items + 1] = { text = (it.a.banners == false) and L.community_banners_on or L.community_banners_off,
                            onClick = function() N.ToggleBanners(it.name) end }
      items[#items + 1] = { text = L.community_test_as, onClick = function()
        for i, g in ipairs(testGuilds()) do if g == it.name then testIdx = i end end
        N.TestChat(it.name, testBox:GetText())
      end }
      items[#items + 1] = { text = L.community_remove, onClick = function()
        UI.Menu(BT.Lf("community_remove_q", it.name), {
          { text = L.yes, onClick = function() N.RemoveAlly(it.name) end }, { text = L.no } })
      end }
    else
      local label = (it.kind == "blocked") and L.community_unblock or ((it.seen and it.seen.pending) and L.community_invite_this or L.community_add_this)
      items[#items + 1] = { text = label, onClick = function() N.AddAlly(it.name) end }
    end
  end
  items[#items + 1] = { text = L.back }
  UI.Menu(it.name, items)
end

local function testMenu()
  UI.Menu(L.community_test_title, {
    { text = BT.Lf("community_test_chat_as", testGuild()), onClick = function() N.TestChat(testGuild(), testBox:GetText()) end },
    { text = L.community_test_banner_btn, onClick = function() N.TestBanner(testGuild()) end },
    { text = L.community_test_next, keepOpen = true, onClick = function() testIdx = testIdx + 1; N.Refresh() end },
    { text = L.back },
  })
end

function N.BuildNetwork()
  panel = CreateFrame("Frame")

  myGuildText = UI.Text(panel, "GameFontNormalLarge")
  myGuildText:SetPoint("TOPLEFT", 0, -4)
  statusText = UI.Text(panel, "GameFontHighlightSmall")
  statusText:SetPoint("TOPRIGHT", 0, -8)

  chatCheck = UI.Check(panel, "community_show_chat", nil, function(on)
    BT.db.communityChat = on
  end, 330)
  chatCheck:SetPoint("TOPLEFT", 0, -34)

  local head = UI.Text(panel, "GameFontNormal", "community_allies")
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
    local fs = UI.Text(panel, "GameFontNormalSmall", h[1])
    fs:SetPoint("TOPLEFT", h[2], -94)
    fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  end

  list = UI.VList(panel, {
    rows = 8, rowH = 26, width = 740,
    cols = { { x = 30, w = 262 }, { x = 300, w = 110 }, { x = 420, w = 100 }, { x = 530, w = 190 } },
    buildRow = function(r)
      r.swatch = r:CreateTexture(nil, "ARTWORK")
      r.swatch:SetSize(14, 14)
      r.swatch:SetPoint("LEFT", 8, 0)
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
      row.cols[3]:SetText(it.a.banners == false and L.off or L.on)
    else
      row.swatch:Hide()
      row.cols[1]:SetText(it.name)
      row.cols[1]:SetAlpha(0.6)
      row.cols[2]:SetText("")
      row.cols[3]:SetText("")
    end
    local s = it.seen
    if it.kind == "blocked" then
      row.cols[4]:SetText("|cffff5544" .. L.community_blocked .. "|r")
    elseif it.kind == "seen" and s and s.pending then
      row.cols[4]:SetText("|cffffd100" .. L.community_wants_join .. "|r")
    elseif it.kind == "seen" then
      row.cols[4]:SetText(L.community_not_allied)
    elseif s and BT.Now() - (s.t or 0) < 3600 then
      row.cols[4]:SetText("|cff66dd66" .. BT.Lf("community_online", s.online or 0) .. "|r")
    elseif s then
      row.cols[4]:SetText(BT.Lf("community_last_seen", BT.Bounty.Ago(s.t)))
    else
      row.cols[4]:SetText("|cff888888" .. L.community_never .. "|r")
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

  panel.empty = UI.Text(panel, "GameFontHighlight", "community_empty")
  panel.empty:SetPoint("TOPLEFT", 30, -120)
  panel.empty:SetWidth(680)
  panel.empty:SetJustifyH("LEFT")
  panel.empty:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  editNote = UI.Text(panel, "GameFontHighlightSmall")
  editNote:SetPoint("TOPLEFT", 0, -324)
  editNote:SetWidth(740)
  editNote:SetJustifyH("LEFT")
  editNote:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  -- test area
  local tbox = UI.Box(panel)
  tbox:SetPoint("TOPLEFT", 0, -350)
  tbox:SetPoint("BOTTOMRIGHT", 0, 0)
  local tTitle = UI.Text(tbox, "GameFontNormal", "community_test_title")
  tTitle:SetPoint("TOPLEFT", 10, -10)
  tTitle:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  local tHelp = UI.Text(tbox, "GameFontHighlightSmall", "community_test_help")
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
  end
  panel.onAction = function(action) list:HandleAction(action) end
  panel.hintKey = "hint_network"
  UI.OnRefresh(function() N.Refresh() end)
  return panel
end

-- ---------------------------------------------------------------------------
--  Online members of allied guilds
--    AQ  guild            (community) "who of <guild> is online?"
--    AR  idx total list   (community) answer, list = name:class:level:;...
--  One member of the asked guild answers (the first one; the others see the
--  answer and stay quiet). The list comes from that member's guild roster,
--  so members without the addon are included too. Zones are never sent
--  (where people are is not shared outside the guild); the empty 4th field
--  keeps older versions reading the list.
-- ---------------------------------------------------------------------------
N.allyRoster = {}      -- guild -> { t, members = { {name, class, level}, ... } }
local rosterAnswered = 0
local rosterAsked = {}  -- guild -> GetTime() of my last AQ
local MAX_ROSTER = 1000

local function packMember(m)
  local class = tostring(m.class or ""):gsub("[^%u]", "")
  return (m.name:gsub("[:;%^|]", " ")) .. ":" .. class .. ":" .. (tonumber(m.level) or 0) .. ":"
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

-- only authenticated allies reach this handler (Comms.lua); one answer per
-- asking guild every 30 seconds
BT.Comms.On("AQ", function(sender, dist, gk, guild)
  if BT.Comms.fromChannel ~= "community" or BT.Comms.fromOwn then return end
  if not BT.SameGuild(guild, BT.GuildName()) then return end
  if not BT.Comms.Allow("AQ:" .. BT.Comms.fromGuild, 1, 30) then return end
  local asked = GetTime()
  BT.After(0.5 + math.random() * 3.5, function()
    if rosterAnswered >= asked then return end
    rosterAnswered = GetTime()
    sendRoster()
  end)
end)

BT.Comms.On("AR", function(sender, dist, gk, idx, total, list)
  if BT.Comms.fromChannel ~= "community" then return end
  if BT.Comms.fromOwn then rosterAnswered = GetTime() return end   -- a guildmate answered
  local g = BT.Comms.fromGuild
  -- only lists we asked for in the last minute
  if GetTime() - (rosterAsked[g:lower()] or -999) > 60 then return end
  idx = tonumber(idx) or 1
  local r = N.allyRoster[g:lower()]
  if not r or idx == 1 then r = { t = BT.Now(), members = {}, by = sender }; N.allyRoster[g:lower()] = r end
  for entry in (list or ""):gmatch("[^;]+") do
    if #r.members >= MAX_ROSTER then break end
    local name, class, level = entry:match("^([^:]*):([^:]*):([^:]*)")
    name = name and BT.SafeName(name, 40)
    if name and name ~= "" then
      r.members[#r.members + 1] = { name = BT.Short(name), class = (class or ""):gsub("[^%u]", ""), level = math.max(0, math.min(tonumber(level) or 0, 100)) }
    end
  end
  if N.RefreshAllyRoster then N.RefreshAllyRoster() end
end)

function N.RequestAllyRoster(guild)
  if not guild or not N.IsAlly(guild) then return end
  -- keyed like Comms.fromGuild will be on the answer
  rosterAsked[BT.SafeName(guild):lower()] = GetTime()
  BT.Comms.Community("AQ", guild)
end

local arWin, arList, arGuild

function N.RefreshAllyRoster()
  if not arWin or not arWin:IsShown() then return end
  local r = N.allyRoster[(arGuild or ""):lower()]
  local data = {}
  if r then
    for _, m in ipairs(r.members) do data[#data + 1] = m end
    table.sort(data, function(a, b) return a.name < b.name end)
  end
  arList:SetData(data, true)
  if r then
    arWin.status:SetText(BT.Lf("ally_online_status", #data, BT.Bounty.Ago(r.t), r.by or "?"))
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
    arWin.status = UI.Text(c, "GameFontHighlightSmall")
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
      local tc = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[m.class]
      if tc then
        row.cIcon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
        row.cIcon:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
        row.cIcon:Show()
      else
        row.cIcon:Hide()
      end
      row.cols[1]:SetText(BT.ClassHex(m.class) .. BT.SafeName(BT.FullName(m.name)) .. "|r")
      row.cols[2]:SetText(m.level > 0 and m.level or "")
      row.cols[3]:SetText("")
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
  local r = N.allyRoster[guild:lower()]
  if not r or BT.Now() - (r.t or 0) > 30 then N.RequestAllyRoster(guild) end
end


-- ---------------------------------------------------------------------------
--  Joining the BBG Community (guilds that are not in Config.guilds)
--  All of this travels on the PUBLIC lobby, so nothing here makes a guild an
--  ally by itself: officers decide, on both sides.
--
--  1. An officer of a member guild adds the new guild in the Community tab:
--     that is the invitation (CI on the lobby).
--  2. A player of the new guild logs in and asks on the lobby (CM) whether
--     their guild is in. One member of every guild that has it on its list
--     answers (CI). An officer of the new guild gets "accept?"; anyone else
--     is told that an officer has to accept.
--  3. Accepting marks the guild as approved and adds the inviting guilds to
--     its own list. The officers then share the community channel name and
--     password privately (/bt channel show, /bt channel set).
--    CM                  (lobby, from the new guild) "is my guild in?"
--    CI  guild           (lobby, from a member guild) "<guild> is invited"
--    CJ  inviters        (lobby, from the new guild) "we accepted" (notice)
-- ---------------------------------------------------------------------------
N.invites = {}        -- inviting guild -> true (for my guild)
local MAX_INVITES = 10
local lastAsk, ciAnswered, prompted = 0, {}, false

function N.AskMembership(force)
  if BT.InGuild() or not BT.GuildName() then return end
  if not force and GetTime() - lastAsk < 30 then return end
  lastAsk = GetTime()
  BT.Comms.Lobby("CM")
end

-- member guilds: answer for guilds on our list (one member per guild answers)
BT.Comms.On("CM", function(sender, dist, gk)
  if BT.Comms.fromChannel ~= "lobby" or BT.Comms.fromOwn or not BT.InGuild() then return end
  if not BT.Comms.Allow("CM:" .. sender, 1, 60) then return end
  local g = BT.Comms.fromGuild
  if not N.IsAlly(g) then
    -- not on our list: show it in the Community tab as "wants to join"
    local s = BT.db.communitySeen[g]
    local first = not (s and s.pending)
    noteSeen(g, { t = BT.Now(), online = 0, last = sender, pending = true })
    if first and BT.IsOfficerSelf() then BT.Print(BT.Lf("community_wants_join_msg", g, sender)) end
    changed()
    return
  end
  if not BT.Comms.Allow("CI:" .. g:lower(), 1, 30) then return end
  local asked = GetTime()
  BT.After(0.5 + math.random() * 3.5, function()
    if (ciAnswered[g:lower()] or 0) >= asked then return end
    ciAnswered[g:lower()] = GetTime()
    BT.Comms.Lobby("CI", g)
  end)
end)

-- still waiting for an answer: ask again every 2 minutes
C_Timer.NewTicker(120, function()
  if BT.db and not BT.InGuild() and BT.GuildName() and not N.HasInvite() and BT.Comms.LobbyId() then
    N.AskMembership(true)
  end
end)

function N.HasInvite()
  return next(N.invites) ~= nil
end

local function inviterList()
  local t = {}
  for g in pairs(N.invites) do t[#t + 1] = BT.SafeName(g) end
  table.sort(t)
  return table.concat(t, ", ")
end

-- Officer click only. Adds the inviting guilds to our own list; the channel
-- itself comes from their officers.
function N.AcceptCommunity()
  if not BT.IsOfficerSelf() or not N.HasInvite() then return end
  local d = cfgData()
  d.approved = true
  for g in pairs(N.invites) do
    if not findAlly(g) then
      table.insert(d.allies, { name = BT.SafeName(g), color = cc().defaultAllyColor or "ffffff", banners = true })
    end
  end
  edited()
  local inviters = inviterList()
  BT.After(2, function() BT.Comms.Lobby("CJ", inviters) end)
  BT.Print(BT.Lf("community_now_member", BT.GuildName() or "?"))
  BT.Print(BT.Lf("community_get_channel", inviters))
  UI.Menu(L.community_reload_q, {
    { text = L.community_reload_now, onClick = function() ReloadUI() end },
    { text = L.community_reload_later },
  })
end

-- What a player of an invited (not yet approved) guild sees.
function N.ShowInvite()
  local g = BT.GuildName() or "?"
  if BT.IsOfficerSelf() then
    UI.Menu(BT.Lf("community_invite_q", inviterList(), g), {
      { text = L.community_invite_accept, onClick = N.AcceptCommunity },
      { text = L.community_invite_later },
    })
  else
    BT.Print(BT.Lf("community_invite_wait", g, inviterList()))
  end
end

BT.Comms.On("CI", function(sender, dist, gk, target)
  if BT.Comms.fromChannel ~= "lobby" then return end
  if BT.Comms.fromOwn then ciAnswered[(target or ""):lower()] = GetTime() return end
  if not BT.SameGuild(target, BT.GuildName()) then return end
  local g = BT.Comms.fromGuild
  local fresh = not N.invites[g]
  if fresh then
    local n = 0
    for _ in pairs(N.invites) do n = n + 1 end
    if n >= MAX_INVITES then return end
  end
  N.invites[g] = true
  if BT.InGuild() then return end
  if fresh or not prompted then
    prompted = true
    BT.After(1, N.ShowInvite)
  end
end)

-- A guild on our list accepted its invitation: a notice for our officers.
-- It grants nothing (membership comes only from officer lists).
BT.Comms.On("CJ", function(sender, dist, gk, invitedBy)
  if BT.Comms.fromChannel ~= "lobby" or BT.Comms.fromOwn or not BT.InGuild() then return end
  local g = BT.Comms.fromGuild
  if not N.IsAlly(g) or not BT.Comms.Allow("CJ:" .. g:lower(), 1, 300) then return end
  local s = BT.db.communitySeen[g] or {}
  s.t, s.pending, s.last = BT.Now(), nil, sender
  noteSeen(g, s)
  changed()
  if BT.IsOfficerSelf() then BT.Print(BT.Lf("community_accepted_msg", g, sender)) end
end)

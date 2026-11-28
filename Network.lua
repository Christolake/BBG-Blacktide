local ADDON, BT = ...

-- ============================================================================
--  BBG Community: allied guilds sharing chat, announcements and bounties.
--
--  * Every member (of every guild running the addon) joins one hidden chat
--    channel (Config.community). Nothing of it shows in the chat windows.
--  * Each guild keeps its own list of allied guilds, with a color per guild.
--    Only officers (and Config.officerExceptions) can change it; the list is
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

-- A guild is an ally when:
--  * it is in my guild's own list (invited by our officers), unless blocked, or
--  * it is a member of the BBG Community: any member guild invited it and it
--    accepted. Membership is community-wide: one acceptance is enough for
--    every member guild (members announce themselves with CH / CJ).
-- Our officers can still block a guild for our guild only.
local function isMember(gname)
  local s = BT.db and gname and BT.db.communitySeen[gname]
  return s ~= nil and s.member == true
end
N.IsMember = isMember

function N.IsAlly(gname)
  if not gname or gname == "" then return false end
  local a = findAlly(gname)
  if a then return not a.blocked end
  return isMember(gname)
end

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
  return "|cff" .. N.AllyColor(gname) .. "<" .. (gname or "?") .. ">|r"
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
  -- invite it right away (its online officers get the "accept?" popup)
  if BT.db.communitySeen[gname] then BT.db.communitySeen[gname].pending = nil end
  BT.Comms.Community("CI", gname)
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

-- receiving the list (only lists made by an officer of this guild count)
local pending
BT.Comms.On("CF", function(sender, dist, gk, rev, by, idx, total, name, color, banners, approved)
  if dist ~= "GUILD" then return end
  rev, idx, total = tonumber(rev) or 0, tonumber(idx) or 0, tonumber(total) or 0
  N.syncSeen = math.max(N.syncSeen or 0, rev)
  by = BT.Short(by)
  if rev <= cfgData().rev or not BT.IsOfficerName(by) then return end
  if not pending or pending.rev ~= rev then pending = { rev = rev, by = by, total = total, got = 0, list = {}, approved = (approved == "1") } end
  if total > 0 and idx >= 1 and idx <= total and not pending.list[idx] then
    color = (color or ""):match("^%x%x%x%x%x%x$") and color:lower() or "ffffff"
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

BT.Comms.On("CQ", function(sender, dist, gk, rev)
  if dist ~= "GUILD" then return end
  local mine = cfgData().rev
  if mine <= (tonumber(rev) or 0) then return end
  BT.After(2 + math.random() * 8, function()
    if (N.syncSeen or 0) >= mine then return end   -- someone already sent it
    sendConfig()
  end)
end)

-- ---------------------------------------------------------------------------
--  Hidden channel
-- ---------------------------------------------------------------------------
local function hideChannel()
  local name = cc().channel
  for i = 1, (NUM_CHAT_WINDOWS or 10) do
    local f = _G["ChatFrame" .. i]
    if f and ChatFrame_RemoveChannel then pcall(ChatFrame_RemoveChannel, f, name) end
  end
end

local function isOurChannel(...)
  local name = cc().channel:lower()
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if type(v) == "string" and not (issecretvalue and issecretvalue(v)) and v:lower():find(name, 1, true) then return true end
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

function N.Join()
  -- players without a guild join too, so they can send join requests
  if not BT.Comms.CommunityId() and JoinTemporaryChannel then
    pcall(JoinTemporaryChannel, cc().channel, cc().password)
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
    if IsInGuild and IsInGuild() then BT.Comms.Broadcast("CQ", cfgData().rev) end
  end)
  BT.After(30, function()
    local now = BT.Now()
    for g, s in pairs(BT.db.communitySeen) do
      local keep = s.member and 60 or 7
      if now - (s.t or 0) > keep * 86400 then BT.db.communitySeen[g] = nil end
    end
  end)
end)
BT.On("PLAYER_GUILD_UPDATE", function() BT.After(3, N.Join) end)

-- hello: remember which guilds are around; one member per guild answers
local helloPending = {}
BT.Comms.On("CH", function(sender, dist, gk, online, version, ask, emblem, bg, bd, ec)
  if dist ~= "CHANNEL" then return end
  local g = BT.Comms.fromGuild
  if BT.Comms.fromOwn then
    helloPending.cancel = true          -- a guildmate is already answering
    return
  end
  -- only guilds of the community send hellos (the addon is locked for others)
  BT.db.communitySeen[g] = { t = BT.Now(), online = tonumber(online) or 0, version = version, last = sender, member = true }
  if BT.Plates then BT.Plates.StoreTabard(g, emblem, bg, bd, ec) end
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
local function chatShade()
  local c = cc().chatColor or { 0.55, 0.92, 0.62 }
  return c[1], c[2], c[3]
end

-- Prints one community line in every chat window that shows guild chat.
function N.ShowChat(gname, sender, class, full, text)
  local name = (full and full ~= "") and full or sender
  local link = "|Hplayer:" .. sender .. "|h[" .. BT.ClassHex(class) .. name .. "|r]|h"
  local ok, processed = pcall(BT.Emblem.Process, text)
  if ok and processed then text = processed end
  local line = "|cff" .. N.AllyColor(gname) .. "[" .. gname .. "]|r " .. link .. ": " .. text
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
  if dist ~= "CHANNEL" or BT.Comms.fromOwn or not BT.db.communityChat then return end
  part, total = tonumber(part) or 1, math.min(tonumber(total) or 1, 3)
  -- keep item links and colors, drop textures / atlas / other escapes
  text = (text or ""):gsub("|[Tt].-|t", ""):gsub("|A.-|a", ""):gsub("|K.-|k", ""):gsub("|([^cCrRHh|])", "||%1")
  full = BT.Clip((full or ""):gsub("|", ""), 40)
  local g = BT.Comms.fromGuild
  if BT.db.communitySeen[g] then BT.db.communitySeen[g].t = BT.Now() end
  if total <= 1 then
    N.ShowChat(g, sender, class, full, text)
    return
  end
  local buf = chatBuf[sender]
  if not buf or part == 1 then buf = { parts = {}, n = 0 }; chatBuf[sender] = buf end
  if not buf.parts[part] then buf.parts[part] = text; buf.n = buf.n + 1 end
  if buf.n >= total then
    chatBuf[sender] = nil
    N.ShowChat(g, sender, class, full, table.concat(buf.parts, "", 1, total))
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
  for g, s in pairs(BT.db.communitySeen) do
    if not listed[g:lower()] and g:lower() ~= me then
      if s.member then
        -- member of the community (accepted someone's invitation): ally for everybody
        out[#out + 1] = { kind = "ally", name = g, seen = s,
                          a = { name = g, color = cc().defaultAllyColor or "ffffff", banners = true } }
      else
        others[#others + 1] = { kind = "seen", name = g, seen = s }
      end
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
  statusText:SetText(id and ("|cff66dd66" .. L.community_connected .. "|r") or ("|cffff6655" .. L.community_offline .. "|r"))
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
--    AQ  guild            (channel) "who of <guild> is online?"
--    AR  idx total list   (channel) answer, list = name:class:level:zone;...
--  One member of the asked guild answers (the first one; the others see the
--  answer and stay quiet). The list comes from that member's guild roster,
--  so members without the addon are included too.
-- ---------------------------------------------------------------------------
N.allyRoster = {}      -- guild -> { t, members = { {name, class, level, zone}, ... } }
local rosterAnswered = 0

local function packMember(m)
  local zone = (m.zone or ""):gsub("[:;%^|]", " ")
  return (m.name:gsub("[:;%^|]", " ")) .. ":" .. (m.class or "") .. ":" .. (m.level or 0) .. ":" .. BT.Clip(zone, 30)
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
  local g = BT.Comms.fromGuild
  idx = tonumber(idx) or 1
  local r = N.allyRoster[g]
  if not r or idx == 1 then r = { t = BT.Now(), members = {}, by = sender }; N.allyRoster[g] = r end
  for entry in (list or ""):gmatch("[^;]+") do
    local name, class, level, zone = entry:match("^([^:]*):([^:]*):([^:]*):(.*)$")
    if name and name ~= "" then
      r.members[#r.members + 1] = { name = BT.Short(name:gsub("|", "")), class = class, level = tonumber(level) or 0, zone = (zone or ""):gsub("|", "") }
    end
  end
  if N.RefreshAllyRoster then N.RefreshAllyRoster() end
end)

function N.RequestAllyRoster(guild)
  if not guild then return end
  BT.Comms.Community("AQ", guild)
end

local arWin, arList, arGuild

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
        row.cIcon:SetTexture("Interface\GLUES\CHARACTERCREATE\UI-CHARACTERCREATE-CLASSES")
        row.cIcon:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
        row.cIcon:Show()
      else
        row.cIcon:Hide()
      end
      row.cols[1]:SetText(BT.ClassHex(m.class) .. BT.FullName(m.name) .. "|r")
      row.cols[2]:SetText(m.level > 0 and m.level or "")
      row.cols[3]:SetText(m.zone or "")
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
--  Joining the BBG Community (guilds that are not in Config.guilds)
--
--  1. An officer of a member guild adds the new guild in the Community tab:
--     that is the invitation.
--  2. A player of the new guild logs in and asks on the channel (CM) whether
--     their guild is in. One member of every guild that invited it answers
--     (CI). An officer of the new guild gets "accept?"; anyone else is told
--     that an officer has to accept.
--  3. Accepting marks the guild as approved, adds the inviting guilds back as
--     allies (so the alliance works both ways) and sends both to the whole
--     guild with the usual officer list (CF). Every member then has the full
--     addon (now, or at their next login).
--    CM                  (channel, from the new guild) "is my guild in?"
--    CI  guild           (channel, from a member guild) "<guild> is invited"
-- ---------------------------------------------------------------------------
N.invites = {}        -- inviting guild -> true (for my guild)
local lastAsk, ciAnswered, prompted = 0, {}, false

function N.AskMembership(force)
  if BT.InGuild() or not BT.GuildName() then return end
  if not force and GetTime() - lastAsk < 30 then return end
  lastAsk = GetTime()
  BT.Comms.CommunityAny("CM")
end

-- member guilds: answer for guilds we invited (one member per guild answers)
BT.Comms.On("CM", function(sender, dist, gk)
  if dist ~= "CHANNEL" or BT.Comms.fromOwn or not BT.InGuild() then return end
  local g = BT.Comms.fromGuild
  if not N.IsAlly(g) then
    -- not invited yet: show it in the Community tab as "wants to join"
    local first = not (BT.db.communitySeen[g] and BT.db.communitySeen[g].pending)
    BT.db.communitySeen[g] = { t = BT.Now(), online = 0, last = sender, pending = true }
    if first and BT.IsOfficerSelf() then BT.Print(BT.Lf("community_wants_join_msg", g, sender)) end
    changed()
    return
  end
  local asked = GetTime()
  BT.After(0.5 + math.random() * 3.5, function()
    if (ciAnswered[g] or 0) >= asked then return end
    ciAnswered[g] = GetTime()
    BT.Comms.Community("CI", g)
  end)
end)

-- still waiting for an answer: ask again every 2 minutes
C_Timer.NewTicker(120, function()
  if BT.db and not BT.InGuild() and BT.GuildName() and not N.HasInvite() and BT.Comms.CommunityId() then
    N.AskMembership(true)
  end
end)

function N.HasInvite()
  return next(N.invites) ~= nil
end

local function inviterList()
  local t = {}
  for g in pairs(N.invites) do t[#t + 1] = g end
  table.sort(t)
  return table.concat(t, ", ")
end

function N.AcceptCommunity()
  if not BT.IsOfficerSelf() or not N.HasInvite() then return end
  local d = cfgData()
  d.approved = true
  for g in pairs(N.invites) do
    if not findAlly(g) then
      table.insert(d.allies, { name = g, color = cc().defaultAllyColor or "ffffff", banners = true })
    end
  end
  edited()
  -- the inviting guilds are members; tell the whole community we joined
  for g in pairs(N.invites) do
    local s = BT.db.communitySeen[g] or {}
    s.t, s.member = BT.Now(), true
    BT.db.communitySeen[g] = s
  end
  BT.After(2, function()
    BT.Comms.Community("CJ", inviterList())
    askHello(true)
  end)
  BT.Print(BT.Lf("community_now_member", BT.GuildName() or "?"))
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
  if dist ~= "CHANNEL" then return end
  if BT.Comms.fromOwn then ciAnswered[target or ""] = GetTime() return end
  if not target or target:lower() ~= (BT.GuildName() or ""):lower() then return end
  local fresh = not N.invites[BT.Comms.fromGuild]
  N.invites[BT.Comms.fromGuild] = true
  if BT.InGuild() then return end
  if fresh or not prompted then
    prompted = true
    BT.After(1, N.ShowInvite)
  end
end)

-- A guild accepted its invitation: it is now a member for EVERY member guild.
BT.Comms.On("CJ", function(sender, dist, gk, invitedBy)
  if dist ~= "CHANNEL" or BT.Comms.fromOwn or not BT.InGuild() then return end
  local g = BT.Comms.fromGuild
  local s = BT.db.communitySeen[g] or {}
  local was = s.member
  s.t, s.member, s.pending, s.last = BT.Now(), true, nil, sender
  BT.db.communitySeen[g] = s
  changed()
  if not was then
    invitedBy = (invitedBy or ""):gsub("|", "")
    BT.Alerts.Push({
      title = L.alert_t_community,
      text = BT.Lf("community_joined", "|cff" .. N.AllyColor(g) .. g .. "|r", invitedBy),
      chat = BT.Lf("community_joined", g, invitedBy),
      sound = "milestone",
    })
  end
end)

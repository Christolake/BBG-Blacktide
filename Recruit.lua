local ADDON, BT = ...

-- ============================================================================
--  Join requests ("I want to join your guild")
--
--  A player with the addon who is not in the guild gets a popup (or /bt join):
--  pick a guild (Blacktide or an allied guild) and write a few words. The
--  request travels on the BBG Community channel, so EVERY online member of
--  that guild with the addon receives it, not only officers:
--    * one member answers the player ("your request was received") and passes
--      the request to the whole guild, where every member keeps a copy;
--    * officers get a chat notice and see the list in the Announce tab
--      (or /bt requests) with Invite / Whisper / Decline;
--    * an officer who logs in later still gets it: members pass their copies
--      on at login. Nobody asking to join is lost.
--
--  Wire:
--    JR  guild class level race msg          (channel) the request
--    JA  guild                               (whisper) "received" to the player
--    JQ  name guild class level race t msg via   (guild) relay of a request
--    JD  name status                         (guild) invited / declined (officers)
--    JS                                      (guild) "send me the requests" (login)
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local R = {}
BT.Recruit = R

local KEEP_DAYS = 14

local function clean(s, n) return BT.Clip(BT.Trim((tostring(s or ""):gsub("%c", " "):gsub("|", "/"))), n) end
local function reqs() return BT.db.joinReq end

local function count()
  local n = 0
  for _ in pairs(reqs()) do n = n + 1 end
  return n
end
R.Count = count

local listeners = {}
local function changed()
  for _, fn in ipairs(listeners) do pcall(fn) end
end

-- Guilds a player can ask for: every guild of Config.guilds (Blacktide first)
-- plus the allied guilds known to this client.
-- Guilds a player can ask for: every guild of the community registry
-- (replicated from the other addon users, see Registry.lua), Blacktide first.
function R.Guilds()
  local out, seen = {}, {}
  local hidden = (BT.Config.community or {}).officerOnlyGuilds or {}
  local function add(n)
    if n and n ~= "" and not seen[n:lower()] and not hidden[n:lower()] then   -- (test guilds: never offered)
      seen[n:lower()] = true; out[#out + 1] = n
    end
  end
  add(BT.Config.guilds.blacktide and BT.Config.guilds.blacktide.displayName)
  for _, cfg in pairs(BT.Config.guilds or {}) do
    if cfg.company == "blacktide" then add(cfg.displayName) end
  end
  return out
end

local function sameGuild(a, b)
  return a and b and a:lower() == b:lower()
end

-- ---------------------------------------------------------------------------
--  Member side
-- ---------------------------------------------------------------------------
local relayedAt = {}   -- name -> time a JQ for it was last seen

local function notifyOfficer(name, r, fresh)
  if not BT.IsOfficerSelf() then return end
  BT.Print(BT.Lf(fresh and "join_new" or "join_pending", BT.ClassHex(r.class) .. name .. "|r",
    (r.level or 0) > 0 and r.level or "?", r.msg ~= "" and ('"' .. r.msg .. '"') or ""))
  if fresh then
    BT.PlaySound("welcome")
    -- a banner too, so it isn't lost in chat
    if BT.Alerts and BT.Alerts.Push then
      BT.Alerts.Push({ title = L.join_alert_title, text = BT.Lf("join_alert_one", name), sound = "officer" })
    end
  end
end

-- At most MAX_REQUESTS kept (the oldest go first), so a handful of characters
-- can't flood the officers' list.
local MAX_REQUESTS = 50
local function store(name, r)
  local old = reqs()[name]
  reqs()[name] = r
  local list = {}
  for n, x in pairs(reqs()) do list[#list + 1] = { n = n, t = x.t or 0 } end
  if #list > MAX_REQUESTS then
    table.sort(list, function(a, b) return a.t < b.t end)
    for i = 1, #list - MAX_REQUESTS do reqs()[list[i].n] = nil end
  end
  if not old and BT.Security.Budget("join-notify:" .. BT.GuildName(), 5, 60) then
    notifyOfficer(name, r, true)
  end
  changed()
end

local function relay(name, r)
  relayedAt[name] = GetTime()
  BT.Comms.Broadcast("JQ", name, r.guild, r.class or "", r.level or 0, r.race or "", r.t or 0, r.msg or "", r.via or "")
end

BT.Comms.On("JR", function(sender, dist, gk, guild, class, level, race, msg)
  if dist ~= "CHANNEL" or not BT.InGuild() then return end
  if not sameGuild(guild, BT.GuildName()) or BT.roster[sender] then return end
  -- the same player asking again within 10 minutes is ignored (no spam, no sound)
  local prev = reqs()[sender]
  if prev and BT.Now() - (prev.t or 0) < 600 then return end
  local r = {
    guild = clean(guild, 40), class = clean(class, 12), level = tonumber(level) or 0,
    race = clean(race, 12), msg = clean(msg, 120), t = BT.Now(),
  }
  store(sender, r)
  -- one member answers and passes it to the guild (the first one to do it)
  local asked = GetTime()
  BT.After(0.5 + math.random() * 3, function()
    if (relayedAt[sender] or 0) >= asked then return end
    r.via = BT.me
    relay(sender, r)
    BT.Comms.Whisper(sender, "JA", BT.GuildName() or "")
  end)
end)

BT.Comms.On("JQ", function(sender, dist, gk, name, guild, class, level, race, t, msg, via)
  if dist ~= "GUILD" then return end
  name = BT.Short(clean(name, 40))
  if name == "?" or BT.roster[name] then return end
  relayedAt[name] = GetTime()
  local cur = reqs()[name]
  t = tonumber(t) or 0
  if t <= 0 or t > BT.Now() + 300 or t ~= math.floor(t) then return end
  if cur and (cur.t or 0) >= t then return end
  store(name, {
    guild = clean(guild, 40), class = clean(class, 12), level = tonumber(level) or 0,
    race = clean(race, 12), msg = clean(msg, 120), t = t, via = (via and via ~= "") and BT.Short(clean(via, 40)) or nil,
  })
end)

BT.Comms.On("JD", function(sender, dist, gk, name, status)
  if dist ~= "GUILD" or not BT.IsOfficerName(sender) then return end
  name = BT.Short(clean(name, 40))
  local r = reqs()[name]
  if not r then return end
  if status == "invited" then r.invited = BT.Now() else reqs()[name] = nil end
  changed()
end)

BT.Comms.On("JS", function(sender, dist, gk)
  if dist ~= "GUILD" or count() == 0 then return end
  local asked = GetTime()
  BT.After(2 + math.random() * 8, function()
    for name, r in pairs(reqs()) do
      if (relayedAt[name] or 0) < asked then relay(name, r) end
    end
  end)
end)

-- the player joined (or left our sight for too long): drop the request
BT.On("GUILD_ROSTER_UPDATE", function()
  if (BT.rosterCount or 0) == 0 then return end
  local now, any = BT.Now(), false
  for name, r in pairs(reqs()) do
    if BT.roster[name] or now - (r.t or 0) > KEEP_DAYS * 86400 then reqs()[name] = nil; any = true end
  end
  if any then changed() end
end)

BT.On("PLAYER_LOGIN", function()
  BT.After(24, function()
    if not BT.InGuild() then return end
    if BT.IsOfficerSelf() then BT.Comms.Broadcast("JS") end
    BT.After(10, function()
      if BT.IsOfficerSelf() and count() > 0 then
        BT.Print(BT.Lf("join_count", count()))
        -- at login: a banner (Quarterdeck > Captain's Cabin)
        if BT.Alerts and BT.Alerts.Push then
          BT.Alerts.Push({ title = L.join_alert_title, text = BT.Lf("join_alert_login", count()), sound = "officer" })
        end
      end
      if BT.Quarterdeck and BT.Quarterdeck.UpdateAlert then BT.Quarterdeck.UpdateAlert() end
    end)
  end)
end)

-- officer actions
local function done(name, status)
  reqs()[name] = nil
  BT.Comms.Broadcast("JD", name, status)
  changed()
end

-- Guild commands only run from the chat box in this client: the Invite button
-- of the requests window puts "/ginvite <name>" there (BT.Guild.RunCommands)
-- and this records that it was sent. The request stays (marked "invited")
-- until the player shows up in the guild roster, or an officer declines it.
local lastMark = {}
function R.MarkInvited(name)
  if not name or GetTime() - (lastMark[name] or 0) < 2 then return end
  lastMark[name] = GetTime()
  local r = reqs()[name]
  if r then r.invited = BT.Now() end
  BT.Print(BT.Lf("join_invited", name))
  BT.Comms.Broadcast("JD", name, "invited")
  changed()
end

function R.Decline(name)
  if BT.IsOfficerSelf() then done(name, "declined") end
end

local function whisper(name)
  if ChatFrame_SendTell then ChatFrame_SendTell(name) elseif ChatFrame_OpenChat then ChatFrame_OpenChat("/w " .. name .. " ") end
end

-- ---------------------------------------------------------------------------
--  Requester side: the "ask to join" window
-- ---------------------------------------------------------------------------
local ask, askRows, askSel, guildIdx = nil, {}, 1, 1
local lastSent = 0

local function selectedGuild()
  local g = R.Guilds()
  if guildIdx > #g then guildIdx = 1 end
  return g[guildIdx]
end

local function updateAsk()
  local guild = selectedGuild()
  ask.guild:SetLabel(guild and ("< " .. guild .. " >") or L.join_no_guilds)
  ask.guild:SetEnabled(guild ~= nil)
  ask.send:SetEnabled(guild ~= nil)
  if not guild then ask.status:SetText(L.join_no_guilds) end
  for i, r in ipairs(askRows) do
    r.sel:SetShown(i == askSel and not r.buttons)
    if i == askSel and not r.buttons then UI.PadPoint(r, ask) end
    -- the buttons row: Left / Right choose one of its buttons
    for j, b in ipairs(r.buttons or {}) do b:SetFocused(i == askSel and j == r.btnIdx) end
  end
end

local function cycleGuild(delta)
  local n = #R.Guilds()
  if n == 0 then return end
  guildIdx = (guildIdx - 1 + delta) % n + 1
  updateAsk()
end

local function guildDropdown()
  local items = {}
  for i, g in ipairs(R.Guilds()) do
    items[#items + 1] = { text = g, onClick = function() guildIdx = i; updateAsk() end }
  end
  if #items > 0 then UI.Menu(L.join_choose_guild, items) end
end

local waitToken = 0
function R.Send()
  local guild = selectedGuild()
  if not guild then return end
  if sameGuild(guild, BT.GuildName()) then ask.status:SetText("|cffd8423f" .. L.join_already .. "|r") return end
  if GetTime() - lastSent < 60 then ask.status:SetText("|cffd8423f" .. L.join_wait .. "|r") return end
  local _, class = UnitClass("player")
  local _, race = UnitRace("player")
  if not BT.Comms.CommunityAny("JR", guild, class or "", UnitLevel("player") or 0, race or "", clean(ask.msg:GetText(), 120)) then
    BT.Network.Join()
    ask.status:SetText("|cffd8423f" .. L.join_connecting .. "|r")
    return
  end
  lastSent = GetTime()
  BT.db.joinAskedAt = BT.Now()
  ask.status:SetText(BT.Lf("join_sent", guild))
  waitToken = waitToken + 1
  local token = waitToken
  BT.After(15, function()
    if token == waitToken and ask:IsShown() then ask.status:SetText("|cffb89a62" .. BT.Lf("join_no_answer", guild) .. "|r") end
  end)
end

BT.Comms.On("JA", function(sender, dist, gk, guild)
  -- only right after I sent a request (anyone can whisper an addon message)
  if dist ~= "WHISPER" or GetTime() - lastSent > 300 then return end
  waitToken = waitToken + 1
  guild = clean(guild, 40)
  local text = BT.Lf("join_received", guild, sender)
  BT.Print(text)
  if ask and ask:IsShown() then ask.status:SetText("|cff6fae8f" .. text .. "|r") end
end)

local function buildAsk()
  ask = UI.Window("BlacktideJoinFrame", 380, 214, "join_title", { plaqueW = 240 })
  ask.hintFn = function() return L.hint_join end
  local c = ask.content


  local function row(y, labelKey, h)
    local r = CreateFrame("Frame", nil, c)
    r:SetPoint("TOPLEFT", 0, y)
    r:SetSize(340, h or 32)
    r.sel = r:CreateTexture(nil, "BACKGROUND")
    r.sel:SetAllPoints()
    r.sel:SetColorTexture(unpack(C.sel))
    if labelKey then
      local lb = UI.Text(r, BT.Font("GameFontNormal"), labelKey)
      lb:SetPoint("LEFT", 6, 0)
      lb:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
    end
    askRows[#askRows + 1] = r
    return r
  end

  local r1 = row(0, "join_guild")
  ask.guild = UI.Button(r1, 250, 26, nil, function(_, btn)
    if btn == "RightButton" then cycleGuild(1) else guildDropdown() end
  end)
  ask.guild:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  ask.guild:SetPoint("LEFT", 86, 0)
  r1.activate = guildDropdown
  r1.left = function() cycleGuild(-1) end
  r1.right = function() cycleGuild(1) end

  local r2 = row(-34, "join_message")
  ask.msg = UI.EditBox(r2, 250, 26)
  ask.msg:SetPoint("LEFT", 86, 0)
  ask.msg:SetMaxLetters(120)
  UI.Placeholder(ask.msg, "join_message_ph")
  r2.activate = function() ask.msg:SetFocus() end

  local r3 = row(-70, nil, 32)
  local send = UI.Button(r3, 110, 26, "join_send", R.Send)
  ask.send = send
  send:SetPoint("LEFT", 4, 0)
  local later = UI.Button(r3, 70, 26, "join_later", function() ask:Hide() end)
  later:SetPoint("LEFT", send, "RIGHT", 8, 0)
  local never = UI.Button(r3, 130, 26, "join_never", function()
    BT.db.joinAskNever = true
    BT.Print(L.join_never_note)
    ask:Hide()
  end)
  never:SetPoint("LEFT", later, "RIGHT", 8, 0)
  r3.buttons, r3.btnIdx = { send, later, never }, 1
  for _, b in ipairs(r3.buttons) do UI.AddFocus(b, 3) end
  r3.left = function() r3.btnIdx = math.max(1, r3.btnIdx - 1); updateAsk() end
  r3.right = function() r3.btnIdx = math.min(#r3.buttons, r3.btnIdx + 1); updateAsk() end
  r3.activate = function() r3.buttons[r3.btnIdx]:Click() end

  ask.status = UI.Text(c, BT.Font("GameFontHighlightSmall"))
  ask.status:SetPoint("TOPLEFT", 2, -108)
  ask.status:SetWidth(336)
  ask.status:SetJustifyH("LEFT")

  ask.ctx.onAction = function(action)
    if action == "BACK" then
      local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
      if f then f:ClearFocus() else ask:Hide() end
      return
    end
    local r = askRows[askSel]
    if action == "UP" then askSel = math.max(1, askSel - 1); updateAsk()
    elseif action == "DOWN" then askSel = math.min(#askRows, askSel + 1); updateAsk()
    elseif action == "LEFT" and r.left then r.left()
    elseif action == "RIGHT" and r.right then r.right()
    elseif action == "ACCEPT" and r.activate then r.activate()
    elseif action == "ALT" then R.Send() end
  end
end

function R.OpenAsk()
  if not BT.db then return end
  if not ask then buildAsk() end
  ask.status:SetText(BT.InGuild() and BT.Lf("join_in_other", BT.GuildName()) or "")
  askSel = 1
  updateAsk()
  ask:Show()
  ask:Raise()
  -- fetch the newest community guild list from the addon users online
  if BT.Comms.LobbyId() then BT.Registry.Announce() else BT.Network.Join() end
end

-- the community guild list changed (Registry.lua): refresh the dropdown
function R.OnRegistry()
  if ask and ask:IsShown() then updateAsk() end
end

-- popup for players without a guild (once per session, not after "never")
BT.On("PLAYER_LOGIN", function()
  BT.After(20, function()
    if BT.InGuild() or BT.db.joinAskNever or (IsInGuild and IsInGuild()) then return end
    R.OpenAsk()
  end)
end)

-- ---------------------------------------------------------------------------
--  Officer window: the requests
-- ---------------------------------------------------------------------------
local rw, rwList

local function reqData()
  local out = {}
  for name, r in pairs(reqs()) do out[#out + 1] = { name = name, r = r } end
  table.sort(out, function(a, b) return (a.r.t or 0) > (b.r.t or 0) end)
  return out
end

local function refreshReq()
  if rw and rw:IsShown() then
    rwList:SetData(reqData(), true)
    rw.empty:SetShown(#rwList.data == 0)
  end
end
table.insert(listeners, refreshReq)

local function reqMenu(e)
  if not e then return end
  UI.Menu(e.name, {
    { text = L.act_whisper, onClick = function() whisper(e.name) end },
    { text = L.join_decline, onClick = function() R.Decline(e.name) end },
    { text = L.back },
  })
end

local function buildRequests()
  rw = UI.Window("BlacktideRequestsFrame", 660, 460, "join_requests_title", { plaqueW = 300 })
  rw.hintFn = function() return L.hint_requests end
  local c = rw.content
  local heads = { { "col_player", 8 }, { "col_who", 220 }, { "col_when", 380 }, { "col_via", 470 } }
  for _, h in ipairs(heads) do
    local fs = UI.Text(c, BT.Font("GameFontNormalSmall"), h[1])
    fs:SetPoint("TOPLEFT", h[2], 0)
    fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  end
  rwList = UI.VList(c, {
    rows = 8, rowH = 34, width = 620,
    cols = { { x = 8, w = 205 }, { x = 220, w = 155 }, { x = 380, w = 85 }, { x = 470, w = 140 } },
    buildRow = function(r)
      r.msg = r:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlightSmall"))
      r.msg:SetPoint("BOTTOMLEFT", 8, 2)
      r.msg:SetWidth(590)
      r.msg:SetJustifyH("LEFT")
      r.msg:SetWordWrap(false)
      for _, fs in ipairs(r.cols) do
        local p, rel, rp, x = fs:GetPoint()
        fs:SetPoint(p, rel, rp, x, 7)
      end
    end,
  })
  rwList.frame:SetPoint("TOPLEFT", 0, -16)
  rwList.render = function(row, e)
    local r = e.r
    row.cols[1]:SetText(BT.ClassHex(r.class) .. BT.FullName(e.name) .. "|r")
    local who = {}
    if (r.level or 0) > 0 then who[#who + 1] = BT.Lf("level_n", r.level) end
    if r.race and r.race ~= "" then who[#who + 1] = BT.Bounty.RaceName(r.race) end
    if r.class and r.class ~= "" then who[#who + 1] = BT.Bounty.ClassName(r.class) end
    row.cols[2]:SetText(table.concat(who, " "))
    row.cols[3]:SetText(BT.Bounty.Ago(r.t))
    if r.invited then
      row.cols[4]:SetText("|cff6fae8f" .. BT.Lf("join_invited_ago", BT.Bounty.Ago(r.invited)) .. "|r")
    else
      row.cols[4]:SetText(r.via and r.via ~= "" and BT.Lf("join_via", r.via) or "")
    end
    row.cols[4]:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
    row.msg:SetText(r.msg ~= "" and ('"' .. r.msg .. '"') or "")
    row.msg:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  end
  rwList.onActivate = reqMenu
  rwList.onClick = function(e) reqMenu(e) end

  rwList.onAlt2 = function(e) whisper(e.name) end
  rwList.onEnter = function(row, e)
    if e.r.msg and e.r.msg ~= "" then
      GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
      GameTooltip:SetText(BT.FullName(e.name), 1, 1, 1)
      GameTooltip:AddLine(e.r.msg, 0.9, 0.8, 0.7, true)
      GameTooltip:Show()
    end
  end
  rwList.onLeave = function() GameTooltip:Hide() end
  rw.ctx.onAction = function(action)
    if action == "BACK" then rw:Hide() return end
    rwList:HandleAction(action)
  end
  rw.empty = UI.Text(c, BT.Font("GameFontHighlight"), "join_none")
  rw.empty:SetPoint("TOP", 0, -60)
  rw.empty:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  -- Invite: SECURE buttons that run the game's own /ginvite (one invite per
  -- press: mouse, X on the controller, or A on the button), the way the
  -- Officer's Muster changes ranks. If this client refuses it ("only available
  -- to the Blizzard UI"), the chat command helper (copy / paste) takes over.
  local function nextPending()
    for _, e in ipairs(reqData()) do
      if not e.r.invited then return e.name end
    end
  end
  local function selectedName()
    local e = rwList:GetSelected()
    return e and e.name
  end
  local inviteAt, lastInvited = 0, nil
  local function makeInvite(w, name, pick, all)
    return UI.SecureButton(c, w, 30, name, function(b, proxy)
      b:SetAttribute("type", "macro")
      b:SetAttribute("macrotext", "")
      b:RegisterForClicks("AnyUp", "AnyDown")
      b:SetScript("PreClick", function(self, _, down)
        if InCombatLockdown() then return end
        self:SetAttribute("macrotext", "")
        if not proxy:IsVisible() then return end
        local useDown = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") or false
        if (down and true or false) ~= useDown then return end      -- (one press = one invite)
        local target = pick()
        if not target then BT.Print(L.join_none_to_invite) return end
        -- WoW Forever blocks /ginvite from macros and from text an addon puts in
        -- the chat box (forum reports, Nov 2026); only a command the player
        -- types / pastes, or the game's own right-click menu, invites. So by
        -- default: the copy box, plus the player's name as a link in chat
        -- (right-click it > Guild Invite). (BT.db.inviteHelper = false tries
        -- the secure button again, in case a patch allows it.)
        if BT.db.inviteHelper ~= false then
          -- one, or (all) every pending request in a row: the helper selects
          -- each command and moves on by itself when the game confirms the invite
          local items = {}
          if all then
            for _, e in ipairs(reqData()) do
              if not e.r.invited then items[#items + 1] = { cmd = "/ginvite " .. e.name, name = e.name } end
            end
          else
            items[1] = { cmd = "/ginvite " .. target, name = target }
          end
          for _, it in ipairs(items) do
            BT.Print(BT.Lf("join_invite_link", "|Hplayer:" .. it.name .. "|h[" .. BT.FullName(it.name) .. "]|h"))
          end
          BT.Guild.RunCommands(items, function(it) R.MarkInvited(it.name) end)
          return
        end
        self:SetAttribute("macrotext", "/ginvite " .. target)
        inviteAt, lastInvited = GetTime(), target
        R.MarkInvited(target)
      end)
      b:HookScript("PostClick", function(self)
        if not InCombatLockdown() then self:SetAttribute("macrotext", "") end
        refreshReq()
      end)
    end)
  end
  -- refused by this client: the helper from now on (and that invite again, through it)
  local function refused(msg)
    if GetTime() - inviteAt > 3 or type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
    if not (msg:find("Blizzard UI", 1, true) or msg:find("interfaz de Blizzard", 1, true)) then return end
    if BT.db.inviteHelper ~= false then return end
    BT.db.inviteHelper = true
    BT.Print(L.join_invite_blocked)
    local who = lastInvited
    if who and reqs()[who] then reqs()[who].invited = nil; changed() end
    if who then BT.Guild.RunCommands({ { cmd = "/ginvite " .. who, name = who } }, function(it) R.MarkInvited(it.name) end) end
  end
  BT.On("CHAT_MSG_SYSTEM", function(_, msg) refused(msg) end)
  BT.On("UI_ERROR_MESSAGE", function(_, _, msg) refused(msg) end)
  BT.On("MACRO_ACTION_FORBIDDEN", function() refused("Blizzard UI") end)   -- (the popup "A macro script has been blocked")

  local inv = makeInvite(250, "BlacktideInviteSelected", selectedName)
  inv:SetPoint("BOTTOMLEFT", 0, 22)
  inv:SetPadKey("PAD3")                                  -- X
  local nxt = makeInvite(250, "BlacktideInviteNext", nextPending, true)
  nxt:SetPoint("LEFT", inv, "RIGHT", 8, 0)
  rw.inviteBtn, rw.nextBtn = inv, nxt
  rw.bar = { inv, nxt }
  local note = UI.Text(c, BT.Font("GameFontHighlightSmall"), "join_invite_note2")
  note:SetPoint("BOTTOMLEFT", 0, 2)
  note:SetWidth(620)
  note:SetJustifyH("LEFT")
  note:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  rwList.onRefresh = function(l)
    local e = l:GetSelected()
    inv:SetLabel(e and BT.Lf("join_invite_name", BT.FullName(e.name)) or L.join_invite)
    inv:SetAlpha(e and 1 or 0.5)
    local n = 0
    for _, x in ipairs(reqData()) do if not x.r.invited then n = n + 1 end end
    nxt:SetLabel(BT.Lf("join_invite_next", n))
    nxt:SetAlpha(n > 0 and 1 or 0.5)
  end

  -- controller: the list, or (Down past the last row) the two buttons
  local zone, barIdx = "list", 1
  local function secureMap()
    local m = { ALT = "BlacktideInviteSelected" }
    if zone == "bar" then m.ACCEPT = (barIdx == 1) and "BlacktideInviteSelected" or "BlacktideInviteNext" end
    return m
  end
  local function setZone(z, idx)
    zone = z
    if idx then barIdx = math.max(1, math.min(#rw.bar, idx)) end
    for i, b in ipairs(rw.bar) do if z == "bar" and i == barIdx then b:LockHighlight() else b:UnlockHighlight() end end
    rwList.showSel = (z == "list")
    rwList:Refresh()
    if z == "bar" then UI.PadPoint(rw.bar[barIdx]) end
    rw.ctx.secure = secureMap()
    rw.hintFn = function() return z == "bar" and L.hint_requests_bar or L.hint_requests end
    if rw.UpdateHint then rw:UpdateHint() end
    if BT.GamePad.Reapply then BT.GamePad.Reapply() end
  end
  rw.ctx.secure = secureMap()
  rw.ctx.onAction = function(action)
    if action == "BACK" then rw:Hide() return end
    if zone == "bar" then
      if action == "LEFT" then setZone("bar", barIdx - 1)
      elseif action == "RIGHT" then setZone("bar", barIdx + 1)
      elseif action == "UP" then setZone("list") end
      return
    end
    if action == "DOWN" and rwList.sel >= #rwList.data then setZone("bar", barIdx) return end
    rwList:HandleAction(action)
  end
  rw:HookScript("OnShow", function() setZone("list") end)
end

function R.OpenRequests()
  if not BT.db then return end
  if not BT.IsOfficerSelf() then BT.Print(L.join_officers_only) return end
  if not rw then buildRequests() end
  rw:Show()
  refreshReq()
end

function R.OnChange(fn) listeners[#listeners + 1] = fn end

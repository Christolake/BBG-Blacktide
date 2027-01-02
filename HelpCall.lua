local ADDON, BT = ...

-- ============================================================================
--  Call for help (after a PvP death)
--
--  When enemy players kill me in the open world three times within five
--  minutes, whoever they are (Config.bounty.helpAfter / helpWindow; Bounty.lua
--  counts), a chat line suggests /bt sos. With a controller the small window
--  also shows an Ask for help button. Nothing is sent on its own:
--    * /bt sos: my guild and the rest of the Company get a banner ("Name
--      needs help in Zone: killed by Enemy") and a skull on the world map /
--      minimap where I fell, for a few minutes. At most once a minute, and
--      only for a few minutes after that death.
--    * Create bounty (a small window): only after several PvP deaths in the
--      same zone within a while (Settings: auto bounty,
--      Config.bounty.autoWindow). It opens the WANTED poster on whoever
--      killed me most there (Bounty.lua decides).
--
--  Wire (guild channel and the Company's Fleet channel, Comms.lua):
--    HLP zone map x y killer killerClass killerLevel class level
--        (map 0 / x, y -1: no position; x, y 0..10000, to 1 % of the map)
-- ============================================================================
local H = {}
BT.HelpCall = H

local L = BT.L
local SHOW_FOR = 120        -- the window waits this long after the death
local CALL_FOR = 300        -- /bt sos works this long after the death that suggested it
local SEND_GAP = 60         -- one call a minute
local PIN_FOR = 300         -- a call stays on the map this long

local function secret(v) return issecretvalue and issecretvalue(v) end
local function clean(s, n) return BT.Security.CleanText(s, n) end
local function classToken(c) return type(c) == "string" and c:match("^%u+$") and #c <= 20 and c or nil end
local function level(v)
  v = tonumber(v)
  if not v or v ~= math.floor(v) or v < 0 or v > 100 then return 0 end
  return v
end

-- where I am (open world only), to 1 % of the map
local function position()
  if IsInInstance and IsInInstance() then return nil end
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  if not map or secret(map) then return nil end
  local ok, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
  if not ok or not pos then return nil end
  local x, y
  if pos.GetXY then x, y = pos:GetXY() else x, y = pos.x, pos.y end
  if not (x and y) or secret(x) or secret(y) or (x == 0 and y == 0) then return nil end
  return map, math.floor(x * 100 + 0.5) * 100, math.floor(y * 100 + 0.5) * 100
end

-- where my corpse lies (after releasing, the ghost is elsewhere)
local function corpse(map)
  local D = C_DeathInfo
  if not map or not (D and D.GetCorpseMapPosition) then return nil end
  local ok, pos = pcall(D.GetCorpseMapPosition, map)
  if not ok or not pos then return nil end
  local x, y
  if pos.GetXY then x, y = pos:GetXY() else x, y = pos.x, pos.y end
  if not (x and y) or secret(x) or secret(y) or (x == 0 and y == 0) then return nil end
  return map, math.floor(x * 100 + 0.5) * 100, math.floor(y * 100 + 0.5) * 100
end
-- the spot of my last death, taken the moment I die
local deathSpot
BT.On("PLAYER_DEAD", function()
  local map, x, y = position()
  deathSpot = map and { map = map, x = x, y = y, at = GetTime() } or nil
end)
function H.DeathSpot()
  local s = deathSpot
  if s and GetTime() - s.at < SHOW_FOR + 60 then return s.map, s.x, s.y end
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  if map and not secret(map) then
    local m, x, y = corpse(map)
    if m then return m, x, y end
  end
  return position()
end

-- A map pin in chat: a link that opens the world map where it is (the skull
-- of the call is there) and, on clients with map pins, sets the game's pin.
function H.PinLink(map, x, y)
  if not (map and map > 0 and x and x >= 0) then return nil end
  -- (an addon opening the world map taints the controller's interface: the
  -- game's worldmap link is handled by the game itself, as a player's pin)
  local label = type(MAP_PIN_HYPERLINK) == "string" and MAP_PIN_HYPERLINK or L.help_pin_link
  return ("|cffffff00|Hworldmap:%d:%d:%d|h[%s]|h|r"):format(map, x, y, label)
end

local function killerTag(name, cls, lvl)
  if not name or name == "" then return nil end
  return BT.PlayerTag(name, { class = cls, level = (lvl and lvl > 0) and lvl or nil })
end

-- ---------------------------------------------------------------------------
--  Sending
-- ---------------------------------------------------------------------------
local current            -- the death the window is about: { killer, cls, lvl, zone, bounty, at }
local call               -- the death /bt sos is about (the same fields), or nil
local sentAt = -1e9

-- /bt sos
function H.Send()
  local d = call
  if not d or GetTime() - d.at > CALL_FOR or not BT.InGuild() or (IsInInstance and IsInInstance()) then
    call = nil
    BT.Print(L.help_none)
    return false
  end
  if GetTime() - sentAt < SEND_GAP then
    BT.Print(BT.Lf("help_wait", math.ceil(SEND_GAP - (GetTime() - sentAt))))
    return false
  end
  sentAt = GetTime()
  d.sent = true
  call = nil                                       -- (one call per death)
  local map, x, y = d.map, d.x, d.y
  if not map then map, x, y = H.DeathSpot() end
  local _, cls = UnitClass("player")
  local fields = { clean(d.zone, 60), map or 0, x or -1, y or -1,
    BT.Security.CleanName(d.killer or "", 40), d.cls or "", d.lvl or 0, cls or "", UnitLevel("player") or 0 }
  BT.Comms.Broadcast("HLP", unpack(fields, 1, 9))
  if BT.HasSisterGuild and BT.HasSisterGuild() and BT.Comms.Fleet then BT.Comms.Fleet("HLP", unpack(fields, 1, 9)) end
  BT.Print(L.help_sent)
  return true
end

-- ---------------------------------------------------------------------------
--  Receiving
-- ---------------------------------------------------------------------------
-- my guild (a member), or the Company's other guild (a verified member on the
-- Fleet channel): its display name; nil = not believed
local function fromWhom(sender, dist)
  if BT.IsMe(sender) then return nil end
  if dist == "GUILD" then
    return BT.roster[sender] and (BT.GuildName() or "") or nil, false
  elseif dist == "CHANNEL" then
    local C = BT.Comms
    if C.fromChannel ~= "fleet" or C.fromVerified ~= true or C.fromOwn ~= false then return nil end
    if not BT.IsSisterGuild(C.fromGuild) then return nil end
    local cfg = BT.GuildCfgByName(C.fromGuild)
    return cfg and cfg.displayName or nil, true
  end
  return nil
end

-- Links refer only to recent, locally accepted calls. Never take a whisper
-- target or message from a hyperlink, including a pasted or replayed one.
local calls,sequence={},0
local prefix="addon:"..ADDON..":help:"..math.floor(GetTime()*1000)..":"
local function answer(_,link)
  if secret(link) or type(link)~="string" or link:sub(1,#prefix)~=prefix then return end
  local action,id=link:sub(#prefix+1):match("^([wj]):(%d+)$")
  local c=id and calls[id]
  if not c or GetTime()>=c.expires or c.home~=BT.GuildName() then
    BT.Print(L.sos_link_expired);return
  end
  if c.test then BT.Print(action=="w" and L.sos_link_coming or L.sos_link_join);return end
  if c[action] then return end
  if c.guild then
    if not BT.IsSisterGuild(c.guild) or BT.CompanyChatPaused() then return end
    local guild,verified=BT.Fleet.Vouch(c.sender,c.guild)
    if not verified or not BT.SameGuild(guild,c.guild) then return end
  elseif not BT.roster[c.sender] or BT.WhisperTarget(c.sender)~=c.target then return end
  c[action]=true
  local ok
  if action=="j" and C_PartyInfo and C_PartyInfo.RequestInviteFromUnit then
    ok=pcall(C_PartyInfo.RequestInviteFromUnit,c.target)
  end
  if not ok then
    local send=C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    if send then ok=pcall(send,action=="w" and L.sos_link_coming or L.sos_link_ask,"WHISPER",nil,c.target) end
  end
  if not ok then c[action]=nil;BT.Print(L.sos_link_failed) end
end
local clickable=EventRegistry and EventRegistry.RegisterCallback
if clickable then EventRegistry:RegisterCallback("SetItemRef",answer,H) end
local function actions(c,test)
  if not clickable then return "" end
  sequence=sequence+1
  local id=tostring(sequence)
  calls[tostring(sequence-64)]=nil
  local sender=c.sender or c.name
  calls[id]={test=test,home=BT.GuildName(),sender=sender,guild=c.guild,
    target=(test or c.guild) and sender or BT.WhisperTarget(sender),expires=GetTime()+PIN_FOR}
  return " |cff71d5ff|H"..prefix.."w:"..id.."|h["..L.sos_link_reply.."]|h|r"
    .." |cff6fae8f|H"..prefix.."j:"..id.."|h["..L.sos_link_join.."]|h|r"
end

-- c = { name, zone, map, x, y, killer, kcls, klvl, cls, lvl, guild (other guild's name or nil) }
function H.Show(c, test)
  local who = BT.PlayerTag(c.name, { class = c.cls, level = c.lvl > 0 and c.lvl or nil })
  local by = killerTag(c.killer, c.kcls, c.klvl)
  local where = (c.zone ~= "" and c.zone) or L.help_somewhere
  local text = by and BT.Lf("help_text", who, where, by) or BT.Lf("help_text_nokiller", who, where)
  local pin = c.map > 0 and c.x >= 0 and H.PinLink(c.map, c.x, c.y)
  BT.Alerts.Push({ title = L.help_call_title, text = text, chat = text .. (pin and " "..pin or "") .. actions(c,test),
    kind = "help", sound = "help", guild = c.guild, test = test })
  if c.map > 0 and c.x >= 0 and BT.GuildMap and BT.GuildMap.SetHelp then
    BT.GuildMap.SetHelp(c.name, c.map, c.x / 10000, c.y / 10000, {
      cls = c.cls, lvl = c.lvl, killer = c.killer, kcls = c.kcls, klvl = c.klvl, zone = c.zone,
      forget = GetTime() + PIN_FOR,
    })
  end
end

BT.Comms.On("HLP", function(sender, dist, gk, zone, map, x, y, killer, kcls, klvl, cls, lvl)
  local guild, other = fromWhom(sender, dist)
  if not guild then return end
  if not BT.Security.Budget("help:" .. sender, 2, 120) then return end
  map, x, y = tonumber(map) or 0, tonumber(x) or -1, tonumber(y) or -1
  if map < 0 or map >= 100000 or map ~= math.floor(map) then map = 0 end
  if x < 0 or x > 10000 or y < 0 or y > 10000 then x, y = -1, -1 end
  H.Show({
    name = BT.Short(sender), sender=sender, zone = clean(zone, 60), map = map, x = x, y = y,
    killer = BT.Security.CleanName(killer or "", 40), kcls = classToken(kcls), klvl = level(klvl),
    cls = classToken(cls), lvl = level(lvl), guild = other and guild or nil,
  })
end)

-- Settings > Guild alerts: the example
function H.Preview()
  local map, x, y = H.DeathSpot()
  H.Show({ name = BT.me or "?", zone = (GetRealZoneText and GetRealZoneText()) or "", map = map or 0, x = x or -1, y = y or -1,
    killer = "Grimgor", kcls = "ROGUE", klvl = 38, cls = select(2, UnitClass("player")), lvl = UnitLevel("player") or 0 }, true)
end

-- ---------------------------------------------------------------------------
--  The window after my death: small and see-through, so it doesn't get in
--  the way. With a controller it never takes the controller on its own (like
--  the game's Release Spirit popup): View or LT / RT reaches it (GamePad.lua,
--  ctx.passive), so A pressed to jump never lands on one of its buttons.
-- ---------------------------------------------------------------------------
local W, H_BASE, BTN_W, BTN_H = 400, 58, 120, 24
local IDLE_ALPHA = 0.7
local win, buttons, idx

local function visibleButtons()
  local list = {}
  for _, b in ipairs(buttons) do if b:IsShown() then list[#list + 1] = b end end
  return list
end

local function padFocused()
  return BT.GamePad and BT.GamePad.HasFocus and BT.GamePad.HasFocus(win) or false
end

local function focus()
  local list = visibleButtons()
  idx = math.max(1, math.min(idx or 1, #list))
  local on = padFocused()
  for i, b in ipairs(list) do b:SetFocused(on and i == idx) end
end

local function layout()
  local list = visibleButtons()
  local gap = 6
  local total = #list * BTN_W + (#list - 1) * gap
  for i, b in ipairs(list) do
    b:ClearAllPoints()
    b:SetPoint("BOTTOMLEFT", win, "BOTTOM", -total / 2 + (i - 1) * (BTN_W + gap), 8)
  end
  local text = math.ceil(win.line:GetStringHeight() or 12)
  local note = (win.note:GetText() or "") ~= "" and (math.ceil(win.note:GetStringHeight() or 12) + 2) or 0
  win:SetHeight(math.max(H_BASE, 10 + text + note + 10 + BTN_H + 8))
end

-- the controller hint under the window: how to reach it, or what it does
local function padHint()
  local GP = BT.GamePad
  if not (GP and GP.UIActive and GP.UIActive()) then win.pad:SetText(""); return end
  if padFocused() then
    win.pad:SetText(BT.UI.PadText(L.hint_helpcall, 14))
    return
  end
  local key = GP.ReturnKey and GP.ReturnKey()
  local icon = key and BT.UI.PadIcon and BT.UI.PadIcon(key, 14, key) or nil
  win.pad:SetText(icon and (icon .. " " .. L.help_focus) or "")
end

local function build()
  local UI = BT.UI
  local C = UI.colors
  win = CreateFrame("Frame", "BlacktideHelpCall", UIParent, "BackdropTemplate")
  win:SetSize(W, H_BASE)
  win:SetPoint("TOP", UIParent, "TOP", 0, -250)       -- (under the game's death popup)
  win:SetFrameStrata("HIGH")
  win:SetClampedToScreen(true)
  win:EnableMouse(true)
  if win.SetBackdrop then
    win:SetBackdrop(UI.EdgeBackdrop())
    win:SetBackdropColor(0.04, 0.03, 0.05, 0.55)
    local b = C and C.border or { 0.5, 0.4, 0.3 }
    win:SetBackdropBorderColor(b[1], b[2], b[3], 0.6)
  end
  win:SetAlpha(IDLE_ALPHA)
  win:Hide()
  win.line = UI.Text(win, BT.Font("GameFontHighlightSmall"))
  win.line:SetPoint("TOP", 0, -9)
  win.line:SetWidth(W - 24)
  if win.line.SetWordWrap then win.line:SetWordWrap(true) end
  win.note = UI.Text(win, BT.Font("GameFontDisableSmall"))
  win.note:SetPoint("TOP", win.line, "BOTTOM", 0, -2)
  win.note:SetWidth(W - 24)
  win.pad = UI.Text(win, BT.Font("GameFontHighlightSmall"))
  win.pad:SetPoint("TOP", win, "BOTTOM", 0, -3)
  -- (shown with a controller only: typing /bt sos is no option there)
  win.ask = UI.Button(win, BTN_W, BTN_H, "help_ask", function()
    if H.Send() then win.ask:Disable(); win.note:SetText(L.help_sent); layout() end
  end)
  win.bounty = UI.Button(win, BTN_W, BTN_H, "help_bounty", function()
    local d = current
    if d and d.bounty and BT.Roleplay and BT.Roleplay.OfferAutoBounty then
      win:Hide()
      BT.Roleplay.OfferAutoBounty(d.bounty)
    end
  end)
  win.close = UI.Button(win, BTN_W, BTN_H, "help_close", function() win:Hide() end)
  buttons = { win.ask, win.bounty, win.close }
  for _, b in ipairs(buttons) do UI.AddFocus(b, 2) end
  win.ctx = {
    passive = true,                                    -- (GamePad.lua: shown without the controller)
    frame = win,
    onAction = function(action)
      local list = visibleButtons()
      if action == "BACK" then win:Hide()
      elseif action == "LEFT" then idx = math.max(1, idx - 1); focus()
      elseif action == "RIGHT" then idx = math.min(#list, idx + 1); focus()
      elseif action == "ACCEPT" then if list[idx] then list[idx]:Click() end end
    end,
  }
  win:SetScript("OnShow", function() if BT.GamePad and BT.GamePad.Push then BT.GamePad.Push(win.ctx) end end)
  win:SetScript("OnHide", function() if BT.GamePad and BT.GamePad.Pop then BT.GamePad.Pop(win.ctx) end end)
  -- see-through until the mouse is over it or the controller is on it
  local since = 0
  win:SetScript("OnUpdate", function(_, elapsed)
    since = since + elapsed
    if since < 0.1 then return end
    since = 0
    local active = padFocused() or (win.IsMouseOver and win:IsMouseOver())
    win:SetAlpha(active and 1 or IDLE_ALPHA)
    focus()
    padHint()
  end)
end

-- d = { killer, guid, zone, bounty = poster info or nil, help = true after
-- enough PvP deaths in a few minutes, streak = how many } (Bounty.lua, a
-- moment after the death)
function H.OnDeath(d)
  if not BT.db or not (BT.InGuild and BT.InGuild()) or (IsInInstance and IsInInstance()) then
    call = nil                                     -- (an earlier death's call ends here too)
    if win then win:Hide() end
    return
  end
  local info = (BT.Bounty and BT.Bounty.Lookup and BT.Bounty.Lookup(d.killer)) or {}
  local map, x, y = H.DeathSpot()
  local death = { killer = d.killer, cls = classToken(info.class), lvl = level(info.level), zone = d.zone or "",
    bounty = d.bounty, at = GetTime(), map = map, x = x, y = y }
  -- the call for help: a chat line, the member decides
  call = d.help == true and death or nil
  if call then BT.Print(BT.Lf("help_prompt", tonumber(d.streak) or 0)) end
  -- the window: for the poster, and with a controller for the call too
  local GP = BT.GamePad
  local ask = call ~= nil and (GP and GP.UIActive and GP.UIActive()) and true or false
  if not d.bounty and not ask then
    if win then win:Hide() end
    return
  end
  current = death
  if not win then build() end
  local by = killerTag(current.killer, current.cls, current.lvl) or "?"
  win.line:SetText(BT.Lf("help_killed_by", by, current.zone ~= "" and current.zone or L.help_somewhere))
  win.note:SetText(d.bounty and BT.Lf("help_bounty_note", BT.PlayerTag(d.bounty.target, { class = d.bounty.class })) or "")
  win.ask:Enable()
  win.ask:SetShown(ask)
  win.bounty:SetShown(d.bounty ~= nil)
  layout()
  idx = 1
  win:Show()
  focus()
  padHint()
  local mine = current
  BT.After(SHOW_FOR, function() if current == mine and win:IsShown() then win:Hide() end end)
end

-- back on my feet: the window is no longer needed
BT.On("PLAYER_UNGHOST", function() if win then win:Hide() end end)
BT.On("PLAYER_ALIVE", function()
  if win and UnitIsDeadOrGhost and not UnitIsDeadOrGhost("player") then win:Hide() end
end)

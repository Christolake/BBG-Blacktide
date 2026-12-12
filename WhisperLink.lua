local ADDON, BT = ...

-- ============================================================================
--  Whisper Messenger (by F0rty_tw0): a "Fleet" panel in its window - the
--  guild chat of both ships of the Fleet as one list, each line under its
--  real author and ship (its own Guild conversation shows the bridge's copies
--  under whoever wrote them, which no API of theirs lets us change).
--
--  Its public API (WhisperMessengerAPI, v1): Connect(our name) and
--  RegisterPanel(id, { title, onShow(frame), onHide, badge, onMarkAllRead }).
--  Nothing is sent, nothing of theirs is read; the lines
--  are the ones our addon already took and checked (Network.lua, fleetLog);
--  "(?)" marks the unconfirmed ones as in the chat. A player who turned
--  integrations off in Whisper Messenger gets nothing (their API refuses),
--  and Settings > Chat turns it off on our side (wmPanel).
-- ============================================================================
local W = {}
BT.WhisperLink = W
local L = BT.L

local PANEL = "blacktide_fleet"
local api, conn, frame, smf
local unread, shown, empty = 0, false, true
local statusText, surface, refreshChatStatus
local firstInSession = {}
local HISTORY_LIMIT, HISTORY_AGE = 200, 7 * 86400

local function on() return BT.db and BT.db.wmPanel ~= false end
local function notify() return on() and BT.db.wmNotify == true end

local function scope()
  return BT.Network.CompanyChatScope and BT.Network.CompanyChatScope()
end

local function pruneHistory(now)
  local all = BT.db.wmCompanyHistory
  for id, history in pairs(all or {}) do
    while #history.lines > 0 and (history.lines[1].at < now - HISTORY_AGE or #history.lines > HISTORY_LIMIT) do
      table.remove(history.lines, 1)
    end
    if #history.lines == 0 then all[id] = nil; firstInSession[id] = nil end
  end
end

local function saveLine(e)
  if not on() or not BT.db.wmHistory or e.unverified or not e.scope or e.scope ~= scope() then return end
  pruneHistory(e.at)
  local all = BT.db.wmCompanyHistory or {}
  BT.db.wmCompanyHistory = all
  local history = all[e.scope] or { lines = {}, next = 1, read = 0 }
  all[e.scope] = history
  firstInSession[e.scope] = firstInSession[e.scope] or history.next
  local id = history.next
  history.next = id + 1
  local lines = history.lines
  lines[#lines + 1] = { id = id, at = e.at, g = e.g, author = e.author, class = e.class, text = e.text, via = e.via, full = e.full }
  if #lines > HISTORY_LIMIT then table.remove(lines, 1) end
  if shown then history.read = id end
end

local function lineText(e, archived)
  local tag = e.g
  local cfg = BT.GuildCfgByName and BT.GuildCfgByName(e.g)
  if cfg and cfg.chatTag then tag = cfg.chatTag end
  local color = (BT.Network and BT.Network.AllyColor and BT.Network.AllyColor(e.g)) or "ffd100"
  local name = BT.Network.ChatAuthor and BT.Network.ChatAuthor(e.author,e.class,e.full,e.unverified,true)
    or (e.author or "?")
  local when = date and date(archived and "%x %H:%M" or "%H:%M", e.at or 0) or ""
  return "|cff978f9a" .. when .. "|r |cff" .. color .. "[" .. tostring(tag) .. "]|r " .. name ..
    (e.via and BT.Network.RelayMarker(e.via) or "") ..
    (e.unverified and " |cffb89a62(?)|r" or "") .. ": " .. (e.text or "")
end

local function build(parent)
  frame = parent
  local C = BT.UI.colors
  surface = CreateFrame("Frame", nil, parent)
  surface:SetAllPoints(parent)
  local bg = surface:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(unpack(C.bg))
  local title = surface:CreateFontString(nil, "OVERLAY", BT.Font("GameFontNormalLarge"))
  title:SetPoint("TOPLEFT", 16, -14)
  title:SetText(L.wm_fleet_title)
  title:SetTextColor(unpack(C.accent))
  statusText = surface:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlightSmall"))
  statusText:SetPoint("TOPRIGHT", -16, -17)
  statusText:SetTextColor(unpack(C.dim))
  local rule = surface:CreateTexture(nil, "ARTWORK")
  rule:SetPoint("TOPLEFT", 16, -44)
  rule:SetPoint("TOPRIGHT", -16, -44)
  rule:SetHeight(2)
  rule:SetColorTexture(unpack(C.tabOnBorder))
  local chatStatus
  chatStatus, refreshChatStatus = BT.Quarterdeck.BuildChatStatus(surface)
  chatStatus:ClearAllPoints()
  chatStatus:SetPoint("TOPLEFT", 6, -47)
  chatStatus:SetPoint("TOPRIGHT", -6, -47)
  smf = CreateFrame("ScrollingMessageFrame", nil, surface)
  smf:SetPoint("TOPLEFT", chatStatus, "BOTTOMLEFT", 10, -4)
  smf:SetPoint("BOTTOMRIGHT", -16, 16)
  smf:SetFontObject(_G[BT.Font("GameFontHighlightLarge")] or GameFontHighlightLarge or ChatFontNormal or GameFontHighlight)
  if smf.SetSpacing then smf:SetSpacing(4) end
  smf:SetJustifyH("LEFT")
  smf:SetFading(false)
  smf:SetMaxLines(HISTORY_LIMIT + 3)
  smf:SetHyperlinksEnabled(true)
  smf:EnableMouseWheel(true)
  smf:SetScript("OnMouseWheel", function(self, d)
    if d > 0 then self:ScrollUp() else self:ScrollDown() end
  end)
  smf:SetScript("OnHyperlinkClick", function(_, link, text, button)
    if SetItemRef then pcall(SetItemRef, link, text, button) end
  end)
end

local function fill()
  if not smf then return end
  refreshChatStatus()
  smf:Clear()
  statusText:SetText(not on() and L.off or (notify() and L.wm_notify_on or L.wm_quiet))
  empty = true
  if not on() or not BT.HasSisterGuild() then return end
  local id = scope()
  local history
  if BT.db.wmHistory and id then
    pruneHistory(BT.Now())
    history = BT.db.wmCompanyHistory and BT.db.wmCompanyHistory[id]
  end
  if history then
    local first = firstInSession[id] or history.next
    local heading, unreadHeading
    for _, e in ipairs(history.lines) do
      if e.id < first and (BT.SameGuild(e.g, BT.GuildName()) or BT.IsSisterGuild(e.g)) then
        if not heading then smf:AddMessage("|cff978f9a" .. L.wm_history_saved .. "|r"); heading = true end
        if e.id > history.read and not unreadHeading then
          smf:AddMessage("|cff978f9a" .. L.wm_history_unread .. "|r")
          unreadHeading = true
        end
        smf:AddMessage(lineText(e, true))
        empty = false
      end
    end
    if not empty then smf:AddMessage("|cff978f9a" .. L.wm_history_current .. "|r") end
    history.read = history.next - 1
  end
  for _, e in ipairs(BT.Network.fleetLog or {}) do
    if e.scope == id then smf:AddMessage(lineText(e)); empty = false end
  end
  if empty then smf:AddMessage("|cff978f9a" .. L.wm_fleet_empty .. "|r") end
end

local function refreshBadge()
  if conn and conn.RefreshPanelBadge then pcall(conn.RefreshPanelBadge, PANEL) end
end

-- a new line of the Fleet's chat
local function onLine(e)
  saveLine(e)
  if not conn or not on() then return end
  if shown and smf then
    if empty then smf:Clear(); empty = false end
    smf:AddMessage(lineText(e))
  elseif notify() then
    -- At most one notification while the Company tab is unread.
    if unread == 0 then unread = 1; refreshBadge() end
  end
end

function W.UpdateHistory()
  if not BT.db.wmHistory then
    BT.db.wmCompanyHistory = nil
    firstInSession = {}
  end
  if shown then fill() end
end

function W.Setup()
  if BT.db and BT.db.wmHistory then pruneHistory(BT.Now()) end
  if conn then
    if not notify() and unread ~= 0 then unread = 0; refreshBadge() end
    if shown then fill() end
    return
  end
  if not on() or not BT.HasSisterGuild() then return end
  api = rawget(_G, "WhisperMessengerAPI")
  if type(api) ~= "table" then return end
  local ok, c = pcall(function() return api.Connect and api.Connect("Blacktide") or api end)
  if not ok or type(c) ~= "table" or type(c.RegisterPanel) ~= "function" then return end
  local okReg, done = pcall(c.RegisterPanel, PANEL, {
    title = L.wm_fleet_title,
    onShow = function(f)
      if not smf then build(f)
      elseif frame ~= f then frame = f; surface:SetParent(f); surface:ClearAllPoints(); surface:SetAllPoints(f) end
      local hadUnread = unread > 0
      shown, unread = true, 0
      fill()
      if hadUnread then refreshBadge() end
    end,
    onHide = function() shown = false end,
    badge = function() return notify() and unread or 0 end,
    onMarkAllRead = function() if unread > 0 then unread = 0; refreshBadge() end end,
  })
  if okReg and done then
    conn = c
  end
end

BT.Network.OnFleetLog(onLine)
BT.On("PLAYER_LOGIN", function() BT.After(6, W.Setup) end)
BT.On("PLAYER_GUILD_UPDATE", function()
  if shown then fill() end
  BT.After(5, W.Setup)
end)

local ADDON, BT = ...

-- ============================================================================
--  Whisper Messenger (by F0rty_tw0): a "Fleet" panel in its window - the
--  guild chat of both ships of the Fleet as one list, each line under its
--  real author and ship (its own Guild conversation shows the bridge's copies
--  under whoever wrote them, which no API of theirs lets us change).
--
--  Its public API (WhisperMessengerAPI, v1): Connect(our name) and
--  RegisterPanel(id, { title, onShow(frame), onHide, badge, onMarkAllRead }).
--  Safety: display only. Nothing is sent, nothing of theirs is read; the lines
--  are the ones our addon already took and checked (Network.lua, fleetLog);
--  "(?)" marks the unconfirmed ones as in the chat. A player who turned
--  integrations off in Whisper Messenger gets nothing (their API refuses),
--  and Rigging > Chat turns it off on our side (wmPanel).
-- ============================================================================
local W = {}
BT.WhisperLink = W
local L = BT.L

local PANEL = "blacktide_fleet"
local api, conn, frame, smf
local unread, shown, empty = 0, false, true
local statusText, surface

local function on() return BT.db and BT.db.wmPanel ~= false end
local function notify() return on() and BT.db.wmNotify == true end

local function lineText(e)
  local tag = e.g
  local cfg = BT.GuildCfgByName and BT.GuildCfgByName(e.g)
  if cfg and cfg.chatTag then tag = cfg.chatTag end
  local color = (BT.Network and BT.Network.AllyColor and BT.Network.AllyColor(e.g)) or "ffd100"
  local name = (e.class and BT.ClassHex and BT.ClassHex(e.class) or "|cffffffff") .. (e.author or "?") .. "|r"
  local when = date and date("%H:%M", e.at or 0) or ""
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
  smf = CreateFrame("ScrollingMessageFrame", nil, surface)
  smf:SetPoint("TOPLEFT", 16, -56)
  smf:SetPoint("BOTTOMRIGHT", -16, 16)
  smf:SetFontObject(_G[BT.Font("GameFontHighlight")] or ChatFontNormal or GameFontHighlightSmall)
  if smf.SetSpacing then smf:SetSpacing(4) end
  smf:SetJustifyH("LEFT")
  smf:SetFading(false)
  smf:SetMaxLines(200)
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
  smf:Clear()
  statusText:SetText(not on() and L.off or (notify() and L.wm_notify_on or L.wm_quiet))
  if not on() then empty = true; return end
  for _, e in ipairs(BT.Network.fleetLog or {}) do smf:AddMessage(lineText(e)) end
  empty = #(BT.Network.fleetLog or {}) == 0
  if empty then smf:AddMessage("|cff978f9a" .. L.wm_fleet_empty .. "|r") end
end

local function refreshBadge()
  if conn and conn.RefreshPanelBadge then pcall(conn.RefreshPanelBadge, PANEL) end
end

-- a new line of the Fleet's chat
local function onLine(e)
  if not conn or not on() then return end
  if shown and smf then
    if empty then smf:Clear(); empty = false end
    smf:AddMessage(lineText(e))
  elseif notify() then
    -- At most one notification while the Company tab is unread.
    if unread == 0 then unread = 1; refreshBadge() end
  end
end

function W.Setup()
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
    BT.Network.OnFleetLog(onLine)
  end
end

BT.On("PLAYER_LOGIN", function() BT.After(6, W.Setup) end)
BT.On("PLAYER_GUILD_UPDATE", function() BT.After(5, W.Setup) end)

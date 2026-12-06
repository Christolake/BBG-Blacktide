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
local unread, shown = 0, false

local function on() return BT.db and BT.db.wmPanel ~= false end

local function lineText(e)
  local tag = e.g
  local cfg = BT.GuildCfgByName and BT.GuildCfgByName(e.g)
  if cfg and cfg.chatTag then tag = cfg.chatTag end
  local color = (BT.Network and BT.Network.AllyColor and BT.Network.AllyColor(e.g)) or "ffd100"
  local name = (e.class and BT.ClassHex and BT.ClassHex(e.class) or "|cffffffff") .. (e.author or "?") .. "|r"
  local when = date and date("%H:%M", e.at or 0) or ""
  return "|cff888888" .. when .. "|r |cff" .. color .. "[" .. tostring(tag) .. "]|r " .. name ..
    (e.via and " |cff999999"..BT.Lf("chat_via",e.via).."|r" or "") ..
    (e.unverified and " |cffff9933(?)|r" or "") .. ": " .. (e.text or "")
end

local function build(parent)
  frame = parent
  smf = CreateFrame("ScrollingMessageFrame", nil, parent)
  smf:SetPoint("TOPLEFT", 10, -10)
  smf:SetPoint("BOTTOMRIGHT", -10, 10)
  smf:SetFontObject(ChatFontNormal or GameFontHighlightSmall)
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
  for _, e in ipairs(BT.Network.fleetLog or {}) do smf:AddMessage(lineText(e)) end
  if #(BT.Network.fleetLog or {}) == 0 then smf:AddMessage("|cff999999" .. L.wm_fleet_empty .. "|r") end
end

local function refreshBadge()
  if conn and conn.RefreshPanelBadge then pcall(conn.RefreshPanelBadge, PANEL) end
end

-- a new line of the Fleet's chat
local function onLine(e)
  if not conn then return end
  if shown and smf then
    smf:AddMessage(lineText(e))
  else
    unread = math.min(unread + 1, 99)
    refreshBadge()
  end
end

function W.Setup()
  if conn or not on() or not BT.HasSisterGuild() then return end
  api = rawget(_G, "WhisperMessengerAPI")
  if type(api) ~= "table" then return end
  local ok, c = pcall(function() return api.Connect and api.Connect("Blacktide") or api end)
  if not ok or type(c) ~= "table" or type(c.RegisterPanel) ~= "function" then return end
  local okReg, done = pcall(c.RegisterPanel, PANEL, {
    title = L.wm_fleet_title,
    onShow = function(f)
      if not smf then build(f) end
      shown, unread = true, 0
      fill()
      refreshBadge()
    end,
    onHide = function() shown = false end,
    badge = function() return unread end,
    onMarkAllRead = function() unread = 0; refreshBadge() end,
  })
  if okReg and done then
    conn = c
    BT.Network.OnFleetLog(onLine)
  end
end

BT.On("PLAYER_LOGIN", function() BT.After(6, W.Setup) end)
BT.On("PLAYER_GUILD_UPDATE", function() BT.After(5, W.Setup) end)

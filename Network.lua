local ADDON, BT = ...

-- ============================================================================
--  Network ("BBG Community") and Roleplay tabs: placeholders for now.
--
--  Network will link the Blacktide with its sister guilds (Artissanus Gherræ
--  and others). The groundwork is already in place: Config.guilds is a table
--  of guilds and Comms.Channels() is the one place where a shared channel
--  between guilds will be added.
--  Roleplay: ideas still open (TRP3 Extended campaigns, Kinship...).
-- ============================================================================
local UI = BT.UI
local C = UI.colors
local N = {}
BT.Network = N

local function placeholder(titleKey, blurbKey, hintKey)
  local panel = CreateFrame("Frame")

  local crest = panel:CreateTexture(nil, "ARTWORK")
  crest:SetSize(150, 150)
  crest:SetPoint("TOP", 0, -50)
  crest:SetTexture(BT.Config.logo)
  crest:SetAlpha(0.35)

  local title = UI.Text(panel, "GameFontNormalLarge", titleKey)
  title:SetPoint("TOP", crest, "BOTTOM", 0, -18)
  title:SetTextColor(C.accent[1], C.accent[2], C.accent[3])

  local soon = UI.Text(panel, "GameFontNormalLarge", "coming_soon")
  soon:SetPoint("TOP", title, "BOTTOM", 0, -12)
  soon:SetTextColor(0.9, 0.25, 0.2)

  local blurb = UI.Text(panel, "GameFontHighlight", blurbKey)
  blurb:SetPoint("TOP", soon, "BOTTOM", 0, -16)
  blurb:SetWidth(520)
  blurb:SetJustifyH("CENTER")
  blurb:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  panel.onAction = function() end
  panel.hintKey = hintKey or "hint_network"
  return panel
end

function N.BuildNetwork() return placeholder("tab_network", "network_blurb") end
function N.BuildRoleplay() return placeholder("tab_roleplay", "roleplay_blurb") end

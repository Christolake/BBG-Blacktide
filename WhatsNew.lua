local ADDON, BT = ...
local UI, News = BT.UI, {}
BT.News = News

-- One announcement per set of highlights, shared by this account's characters.
local edition = "1.14.0-beta1"
local window
local function build()
  local w = UI.Window(ADDON.."WhatsNew", 600, 492, "news_title", {plaqueW=360})
  local function line(top, height, font, key)
    local t = UI.Text(w.content, BT.Font(font), key)
    t:SetPoint("TOPLEFT", 16, -top)
    t:SetSize(528, height)
    t:SetJustifyH("LEFT")
    t:SetJustifyV("TOP")
    t:SetWordWrap(true)
    return t
  end
  local logo=w.content:CreateTexture(nil,"ARTWORK")
  logo:SetTexture(BT.Config.logo)
  logo:SetSize(54,54)
  logo:SetPoint("TOPRIGHT",-14,0)
  if BT.Welcome.AttachKraken then BT.Welcome.AttachKraken(w,logo,54) end
  line(4, 24, "GameFontNormalLarge"):SetText("Blacktide  "..edition)
  for i,role in ipairs({"T","D","H","Y"}) do
    local mark=w.content:CreateTexture(nil,"ARTWORK")
    mark:SetPoint("TOPRIGHT",-84-(4-i)*36,-1)
    mark:SetSize(28,28)
    BT.SetRoleIcon(mark,role)
  end
  line(42, 22, "GameFontNormal", "vault_title")
  line(65, 49, "GameFontHighlight", "news_vault")
  line(116, 22, "GameFontNormal", "lore_title")
  line(139, 49, "GameFontHighlight", "news_diary")
  line(190, 22, "GameFontNormal"):SetText("/bt discover  ·  Tidecoins")
  line(213, 60, "GameFontHighlight", "news_notes")
  line(276, 22, "GameFontNormal", "setup_title")
  line(299, 69, "GameFontHighlight", "news_setup")
  local function setup()
    w:Hide()
    BT.Welcome.Open()
  end
  local start = UI.Button(w.content, 344, 32, "news_run", setup)
  start:SetPoint("BOTTOMLEFT", 16, 8)
  local close = UI.Button(w.content, 166, 32, "close", function() w:Hide() end)
  close:SetPoint("BOTTOMRIGHT", -16, 8)
  UI.AddFocus(start, 2)
  w.ctx.onAction = function(action)
    if action=="ACCEPT" then setup()
    elseif action=="BACK" then w:Hide() end
  end
  w.OnWindowShow = function()
    if w.StartIntro then w:StartIntro() end
    start:SetFocused(true)
    if BT.db and BT.Config.version==edition then BT.db.newsSeen=edition end
  end
  w:HookScript("OnHide",function() if w.FinishIntro then w:FinishIntro() end end)
  return w
end

function News.Open()
  window = window or build()
  window:Show()
  window:Raise()
  return window
end

local function pending()
  return BT.db and BT.Config.version==edition and BT.db.newsSeen~=edition
end

BT.On("PLAYER_LOGIN", function()
  if not pending() then return end
  if BT.db.setupPending then
    BT.db.newsSeen=edition
    return
  end
  BT.After(3, function()
    if pending() and not BT.db.setupPending and not BT.Welcome.IsOpen()
        and not (InCombatLockdown and InCombatLockdown()) then
      News.Open()
    end
  end)
end)

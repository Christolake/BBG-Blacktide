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
  line(42, 24, "GameFontNormal", "vault_title")
  line(67, 61, "GameFontHighlight", "news_vault")
  line(136, 24, "GameFontNormal"):SetText("/bt note")
  line(161, 61, "GameFontHighlight", "news_notes")
  line(230, 24, "GameFontNormal", "rk_crew_title")
  line(255, 52, "GameFontHighlight", "news_ranks")
  for i, rank in ipairs({"Guild Master","Warchief","Warlord","Blood Guard","Stone Guard",
                         "Iron Lord","Ravager","Warsworn","Grunt","Initiate"}) do
    local badge = UI.RankIconFrame(w.content, 46)
    badge:SetPoint("TOPLEFT", 18+(i-1)*53, -312)
    UI.SetRankIcon(badge, rank)
  end
  local close = UI.Button(w.content, 180, 30, "close", function() w:Hide() end)
  close:SetPoint("BOTTOM", 0, 8)
  UI.AddFocus(close, 2)
  w.ctx.onAction = function(action)
    if action=="ACCEPT" or action=="BACK" then w:Hide() end
  end
  w.OnWindowShow = function()
    if w.StartIntro then w:StartIntro() end
    close:SetFocused(true)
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

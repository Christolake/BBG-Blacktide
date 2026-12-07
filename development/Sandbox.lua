local ADDON,BT=...
-- Generated local sandbox only; never loaded by the production addon.
local HASH="__LOCAL_TOKEN_HASH__"
local active=false
local authenticatedSide
local function isolated()
  return BT.db~=nil and BT.GuildCfgByName(BT.GuildName())==BT.Config.guilds.artissanus
    and BT.Config.guilds.artissanus~=nil
end
BT.Config.guilds={artissanus=BT.Config.guilds.artissanus}
BT.Config.authority.keys={}
BT.Config.trust={enabled=false,rootKeys={},policyMinVersion={}}
-- The second guild is eligible only for synthetic network tests. Never enable
-- the development officer override or production guild configuration there.
function BT.DevTestSide()
  if isolated() then return "A" end
  if not BT.db then return nil end
  local guild=BT.GuildName()
  -- Named developer may participate in synthetic QA from the primary guild.
  -- This is not an officer override and never enables the production transport.
  if guild=="Blacktide" then
    local full=BT.UnitFullName and BT.UnitFullName("player")
    if full=="Lakhae Sunblight" or (BT.me=="Lakhae Sunblight" and (not full or full=="Lakhae")) then return "L" end
    return nil
  end
  if guild~="The Tide Rises" or not GetGuildInfo then return nil end
  local _,_,rank=GetGuildInfo("player")
  if issecretvalue and issecretvalue(rank) then return nil end
  if type(rank)=="number" and rank>=0 and rank<=2 then return "T" end
end
function BT.DevAuthenticated() return active and authenticatedSide==BT.DevTestSide() end
function BT.DevOfficer() return BT.DevAuthenticated() and isolated() end
local function logout()
  active=false;authenticatedSide=nil
  if BT.DevNetwork then BT.DevNetwork.Stop() end
  if BT.DevPilot then BT.DevPilot.Stop() end
  if BT.DevPractice then BT.DevPractice.Stop() end
  if BT.DevTestCenter then BT.DevTestCenter.Close() end
  if BT.DevGrudgeQA then BT.DevGrudgeQA.Stop() end
end
-- Use an addon-owned dialog, not Blizzard's StaticPopup manager or its
-- gamepad focus stack. The text field is deliberately not auto-focused.
local login,loginField,loginSide
local function closeLogin()
  if loginField then loginField:SetText("");loginField:ClearFocus() end
  if login then login:Hide() end
  loginSide=nil
end
local function acceptLogin()
  if not login or not login:IsShown() or not loginSide then return end
  local token=loginField:GetText()
  local side=BT.DevTestSide()
  local expectedSide=loginSide
  closeLogin()
  active=side~=nil and side==expectedSide and type(token)=="string" and BT.Security.SHA256(token)==HASH
  authenticatedSide=active and side or nil
  if active and BT.DevNetwork and (side~="L" or BT.DevPractice) then BT.DevNetwork.Start(token) end
  if active and BT.DevPilot then BT.DevPilot.Start(token) end
  BT.Print(active and "Sandbox preview enabled." or "Sandbox credential rejected.")
  if BT.Main and BT.Main.RefreshLocks then BT.Main.RefreshLocks() end
end
local function buildLogin()
  local U=BT.UI
  if not U or not U.Box or not U.EditBox or not U.Button or not U.Text then return false end
  login=U.Box(UIParent)
  login:SetSize(440,150)
  login:SetPoint("CENTER")
  login:SetFrameStrata("DIALOG")
  login:EnableMouse(true)
  login:Hide()
  local title=U.Text(login,"GameFontNormal")
  title:SetPoint("TOP",0,-15);title:SetText("BlacktideDev | Local test login")
  local hint=U.Text(login,"GameFontHighlight")
  hint:SetPoint("TOP",0,-38);hint:SetText("Development credential (not the recovery key).")
  loginField=U.EditBox(login,396,28)
  loginField:SetPoint("TOP",0,-65)
  loginField:SetMaxLetters(64);loginField:SetPassword(true)
  loginField:SetAutoFocus(false)
  loginField:SetScript("OnEnterPressed",acceptLogin)
  loginField:SetScript("OnEscapePressed",closeLogin)
  local ok=U.Button(login,128,25,nil,acceptLogin)
  ok:SetPoint("BOTTOM",login,"BOTTOM",-72,12);ok:SetLabel(ACCEPT or "OK")
  local cancel=U.Button(login,128,25,nil,closeLogin)
  cancel:SetPoint("BOTTOM",login,"BOTTOM",72,12);cancel:SetLabel(CANCEL or "Cancel")
  login:SetScript("OnHide",function()
    loginField:SetText("");loginField:ClearFocus();loginSide=nil
  end)
  return true
end
function BT.ToggleDevOfficer()
  local side=BT.DevTestSide()
  if not side then closeLogin();BT.Print("Sandbox: use an eligible test character.");return false end
  if active then logout();BT.Print("Sandbox preview disabled.");return true end
  if not login and not buildLogin() then BT.Print("Sandbox: login dialog unavailable.");return false end
  loginSide=side
  loginField:SetText("")
  login:Show()
  return true
end
-- No production addon messages, even if another guild somehow becomes active.
local function recheck()
  if active and not BT.DevAuthenticated() then logout() end
  if loginSide and loginSide~=BT.DevTestSide() then closeLogin() end
end
BT.On("PLAYER_GUILD_UPDATE",recheck)
BT.On("GUILD_ROSTER_UPDATE",recheck)

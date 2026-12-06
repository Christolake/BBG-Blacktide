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
  if not BT.db or BT.GuildName()~="The Tide Rises" or not GetGuildInfo then return nil end
  local _,_,rank=GetGuildInfo("player")
  if issecretvalue and issecretvalue(rank) then return nil end
  if type(rank)=="number" and rank>=0 and rank<=2 then return "T" end
end
function BT.DevAuthenticated() return active and authenticatedSide==BT.DevTestSide() end
function BT.DevOfficer() return BT.DevAuthenticated() and isolated() end
local function logout()
  active=false;authenticatedSide=nil
  if BT.DevNetwork then BT.DevNetwork.Stop() end
  if BT.DevTestCenter then BT.DevTestCenter.Close() end
end
function BT.ToggleDevOfficer()
  if not BT.DevTestSide() then BT.Print("Sandbox: use Artissanus Gherræ or an eligible TTR officer.");return false end
  if active then logout();BT.Print("Sandbox preview disabled.");return true end
  -- Never assign Blizzard's global table, even when it already exists.
  if type(StaticPopupDialogs)~="table" or type(StaticPopup_Show)~="function" then
    BT.Print("Sandbox: login dialog unavailable.");return false
  end
  local function box(self) return self.editBox or self.EditBox end
  StaticPopupDialogs.BLACKTIDE_DEV_LOGIN={
    text="Local development credential (not the recovery key).",button1=ACCEPT,button2=CANCEL,
    hasEditBox=true,timeout=0,whileDead=true,hideOnEscape=true,
    OnShow=function(self) local e=box(self);if not e then BT.Print("Sandbox: login field unavailable.");self:Hide();return end;e:SetMaxLetters(64);e:SetPassword(true);e:SetText("") end,
    OnAccept=function(self)
      local e=box(self);if not e then return end
      local token=e:GetText();e:SetText("")
      active=BT.DevTestSide()~=nil and BT.Security.SHA256(token)==HASH
      authenticatedSide=active and BT.DevTestSide() or nil
      if active and BT.DevNetwork then BT.DevNetwork.Start(token) end
      BT.Print(active and "Sandbox preview enabled." or "Sandbox credential rejected.")
      if BT.Main and BT.Main.RefreshLocks then BT.Main.RefreshLocks() end
    end,
    OnHide=function(self) local e=box(self);if e then e:SetText("") end end,
  }
  StaticPopup_Show("BLACKTIDE_DEV_LOGIN")
  return true
end
-- No production addon messages, even if another guild somehow becomes active.
local function recheck() if active and not BT.DevAuthenticated() then logout() end end
BT.On("PLAYER_GUILD_UPDATE",recheck)
BT.On("GUILD_ROSTER_UPDATE",recheck)

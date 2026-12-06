local ADDON,BT=...
-- Generated local sandbox only; never loaded by the production addon.
local HASH="__LOCAL_TOKEN_HASH__"
local active=false
local function isolated()
  return BT.db~=nil and BT.GuildCfgByName(BT.GuildName())==BT.Config.guilds.artissanus
    and BT.Config.guilds.artissanus~=nil
end
BT.Config.guilds={artissanus=BT.Config.guilds.artissanus}
BT.Config.authority.keys={}
BT.Config.trust={enabled=false,rootKeys={},policyMinVersion={}}
function BT.DevOfficer() return active and isolated() end
function BT.ToggleDevOfficer()
  if not isolated() then BT.Print("Sandbox: enter Artissanus Gherræ.");return false end
  if active then active=false;if BT.DevTestCenter then BT.DevTestCenter.Close() end;BT.Print("Sandbox preview disabled.");return true end
  StaticPopupDialogs=StaticPopupDialogs or {}
  local function box(self) return self.editBox or self.EditBox end
  StaticPopupDialogs.BLACKTIDE_DEV_LOGIN={
    text="Local development credential (not the recovery key).",button1=ACCEPT,button2=CANCEL,
    hasEditBox=true,timeout=0,whileDead=true,hideOnEscape=true,
    OnShow=function(self) local e=box(self);if not e then BT.Print("Sandbox: login field unavailable.");self:Hide();return end;e:SetMaxLetters(64);e:SetPassword(true);e:SetText("") end,
    OnAccept=function(self)
      local e=box(self);if not e then return end
      local token=e:GetText();e:SetText("")
      active=isolated() and BT.Security.SHA256(token)==HASH
      BT.Print(active and "Sandbox preview enabled." or "Sandbox credential rejected.")
      if BT.Main and BT.Main.RefreshLocks then BT.Main.RefreshLocks() end
    end,
    OnHide=function(self) local e=box(self);if e then e:SetText("") end end,
  }
  StaticPopup_Show("BLACKTIDE_DEV_LOGIN")
  return true
end
-- No production addon messages, even if another guild somehow becomes active.
BT.On("PLAYER_GUILD_UPDATE",function() if not isolated() then active=false end end)

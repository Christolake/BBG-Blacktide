local ADDON,BT=...
local A,UI,L={},BT.UI,BT.L
BT.RaidPointsAdministration=A
local win
function A.Open()
  if not BT.RealOfficerSelf() then return end
  local R=BT.RaidPoints
  if not win then
    win=UI.Window(ADDON.."RaidPointsAdministration",680,380,"raid_admin_title")
    local entry,area=UI.ScrollEditBox(win.content,620,100)
    area:SetPoint("TOPLEFT",0,-40)
    entry:SetMaxLetters((R.MaxBytes+514)*2+10)
    UI.Placeholder(entry,"raid_points_paste")
    local import=UI.Button(win.content,180,26,"raid_points_import",function()
      if not BT.RealOfficerSelf() then win:Hide();return end
      local raw=entry:GetText();entry:SetText("");entry:ClearFocus()
      local ok=R.ImportPasted(raw)
      BT.Print(ok and L.raid_points_accepted or L.raid_points_rejected)
      if ok and BT.TrustSync then BT.TrustSync.AnnounceSoon() end
    end)
    import:SetPoint("TOPLEFT",0,-160)
    local session=UI.Button(win.content,220,26,"raid_session_title",function()
      if BT.RealOfficerSelf() and BT.RaidPointsSessionUI then BT.RaidPointsSessionUI.Open() end
    end)
    session:SetPoint("LEFT",import,"RIGHT",10,0)
    local planner=UI.Button(win.content,220,26,"raid_crew_title",function()
      if BT.RaidCrewPlanner then BT.RaidCrewPlanner.Open() end
    end)
    planner:SetPoint("TOPLEFT",0,-200)
    win.ctx.onAction=function(action)
      if not BT.RealOfficerSelf() or action=="BACK" then win:Hide()
      elseif action=="ALT" then import:Click()
      elseif action=="ACCEPT" then session:Click()
      elseif action=="ALT2" then entry:SetFocus() end
    end
    win.hintFn=function() return L.raid_admin_hint end
    win:HookScript("OnHide",function() entry:SetText("");entry:ClearFocus() end)
    win:SetScript("OnUpdate",function() if not BT.RealOfficerSelf() then win:Hide() end end)
  end
  win:Show()
end

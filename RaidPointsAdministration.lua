local ADDON,BT=...
local A,UI,L={},BT.UI,BT.L
BT.RaidPointsAdministration=A
local win
-- officers, Iron Lords and the ranks above the Iron Lord's (Spoils of War); the signed list is copied by officers
local function allowed() return BT.RaidTeams and BT.RaidTeams.CanAdminister and BT.RaidTeams.CanAdminister() or BT.RealOfficerSelf() end
A.Allowed=allowed
function A.Open()
  if not allowed() then return end
  local R=BT.RaidPoints
  if not win then
    win=UI.Window(ADDON.."RaidPointsAdministration",720,490,"raid_admin_title")
    local heading=UI.Text(win.content,BT.Font("GameFontNormal"),"raid_points_title")
    heading:SetPoint("TOPLEFT",0,-6)
    local entry,area=UI.ScrollEditBox(win.content,620,100)
    area:SetPoint("TOPLEFT",0,-40)
    entry:SetMaxLetters(math.max((R.MaxBytes+514)*2+10,BT.GoWShare and BT.GoWShare.ImportMaxLetters or 0))
    UI.Placeholder(entry,"raid_points_paste")
    local import=UI.Button(win.content,180,26,"raid_points_import",function()
      if not allowed() then win:Hide();return end
      local raw=entry:GetText();entry:SetText("");entry:ClearFocus()
      -- the same box takes the guild's wishlists (GoWShare.lua, tools/gow_wishlist.py)
      local G=BT.GoWShare
      if G and G.IsImportText and G.IsImportText(raw) then
        local done,info,unknown=G.Import(raw)
        if done then
          BT.Print(BT.Lf("gs_import_done",info.chars,info.items,date("%d/%m %H:%M",info.at)))
          unknown=info.unknown
        else
          BT.Print(L["gs_import_no_"..tostring(info)] or L.gs_import_no_format)
        end
        if unknown and #unknown>0 then
          local shown={}
          for i=1,math.min(#unknown,12) do shown[i]=unknown[i] end
          BT.Print(BT.Lf("gs_import_unknown",#unknown,table.concat(shown,", ")..(#unknown>12 and ", ..." or "")))
        end
        if win.updateAccess then win.updateAccess() end
        return
      end
      if allowed() and BT.RaidPointsSessionUI then BT.RaidPointsSessionUI.Open() end
      if R.OfficerMode and R.OfficerMode() then BT.Print(L.gs_import_no_format);return end
      local ok=R.ImportPasted(raw)
      BT.Print(ok and L.raid_points_accepted or L.raid_points_rejected)
      if ok and BT.TrustSync then BT.TrustSync.AnnounceSoon() end
    end)
    import:SetPoint("TOPLEFT",0,-160)
    local session=UI.Button(win.content,195,26,"raid_open_session",function()
      if (BT.RealOfficerSelf() or (BT.RaidLedger and BT.RaidLedger.CanEdit())) and BT.RaidPointsSessionUI then BT.RaidPointsSessionUI.Open() end
    end)
    session:SetPoint("LEFT",import,"RIGHT",10,0)
    local copy=UI.Button(win.content,215,26,"raid_copy_signed",function()
      local text=R.CopySigned()
      if not text then BT.Print(L.raid_error_authority);return end
      entry:SetText(text);entry:SetFocus();entry:HighlightText()
    end)
    copy:SetPoint("LEFT",session,"RIGHT",10,0)
    local planner=UI.Button(win.content,220,26,"raid_crew_title",function()
      if BT.RaidCrewPlanner then BT.RaidCrewPlanner.Open() end
    end)
    planner:SetPoint("TOPLEFT",0,-200)
    local labels=UI.Button(win.content,220,26,"module_names",function() BT.ModuleLabels.Open() end)
    labels:SetPoint("LEFT",planner,"RIGHT",10,0)
    -- the officers' journal (RaidLedger): no list to paste, raiders come from Guilds of WoW
    local ledgerNote=UI.Text(win.content,BT.Font("GameFontHighlightSmall"),"raid_ledger_note")
    ledgerNote:SetPoint("TOPLEFT",0,-40);ledgerNote:SetWidth(620);ledgerNote:SetJustifyH("LEFT")
    local addRaiders=UI.Button(win.content,260,26,"raid_ledger_add",function()
      local G=BT.RaidLedger
      if not G or not G.CanEdit() then BT.Print(L.raid_error_authority);return end
      local ok,n=G.AddRaiders(G.TeamRaiders())
      if ok then BT.Print(BT.Lf("raid_ledger_added",n))
      elseif n=="none" then BT.Print(L.raid_ledger_none)
      else BT.Print(L.raid_ledger_failed) end
    end)
    addRaiders:SetPoint("TOPLEFT",0,-100)
    local export=UI.Button(win.content,220,26,"raid_export_title",function() if BT.RaidExport then BT.RaidExport.Menu() end end)
    export:SetPoint("LEFT",labels,"RIGHT",10,0)
    -- the guild's wishlists pasted here: how many, from when, or how to bring them
    local wishes=UI.Text(win.content,BT.Font("GameFontHighlightSmall"))
    wishes:SetWidth(640);wishes:SetJustifyH("LEFT")
    win.updateAccess=function()
      labels:SetShown(BT.ModuleLabels.Allowed())
      local officers=R.OfficerMode and R.OfficerMode()
      session:SetShown(BT.RealOfficerSelf() or (officers and BT.RaidLedger and BT.RaidLedger.CanEdit()))
      copy:SetShown(BT.RealOfficerSelf() and not officers)
      local imp=BT.GoWShare and BT.GoWShare.Imported and BT.GoWShare.Imported()
      wishes:SetText(imp and BT.Lf("gs_import_have",imp.chars or 0,imp.items or 0,date("%d/%m %H:%M",imp.at),tostring(imp.by)) or L.gs_import_how)
      area:ClearAllPoints();area:SetPoint("TOPLEFT",0,officers and -235 or -40)
      import:ClearAllPoints();import:SetPoint("TOPLEFT",0,officers and -342 or -160)
      wishes:ClearAllPoints()
      wishes:SetPoint("TOPLEFT",0,officers and -375 or -240)
      ledgerNote:SetShown(officers);addRaiders:SetShown(officers)
      session:ClearAllPoints()
      if officers then session:SetPoint("LEFT",addRaiders,"RIGHT",10,0) else session:SetPoint("LEFT",import,"RIGHT",10,0) end
    end
    win.ctx.onAction=function(action)
      if not allowed() or action=="BACK" then win:Hide()
      elseif action=="ALT" then if addRaiders:IsShown() and entry:GetText()=="" then addRaiders:Click() else import:Click() end
      elseif action=="ACCEPT" and session:IsShown() then session:Click()
      elseif action=="ALT2" and area:IsShown() then entry:SetFocus()
      elseif action=="RIGHT" and BT.ModuleLabels.Allowed() then labels:Click()
      elseif action=="MENU" and copy:IsShown() then copy:Click()
      elseif action=="LEFT" then planner:Click()
      elseif action=="UP" then export:Click() end
    end
    win.hintFn=function() return (R.OfficerMode and R.OfficerMode() and L.raid_ledger_hint or L.raid_admin_hint)..(BT.ModuleLabels.Allowed() and "  [→] "..L.module_names or "") end
    win:HookScript("OnHide",function() entry:SetText("");entry:ClearFocus() end)
    local timer=0
    win:SetScript("OnUpdate",function(_,dt)
      if not allowed() then win:Hide();return end
      timer=timer+dt
      if timer>=1 then timer=0;win.updateAccess() end
    end)
  end
  win.updateAccess()
  win:Show()
end

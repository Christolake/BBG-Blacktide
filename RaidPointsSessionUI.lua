local ADDON,BT=...
local S,R,UI,L=BT.RaidPointsSession,BT.RaidPoints,BT.UI,BT.L
local P={}
BT.RaidPointsSessionUI=P
local win,refresh
local reportPart              -- which message of the raid report is in the box
local reasons={authority=true,event=true,group=true,identity=true,master=true,spec=true,wishlist=true,
  attendance=true,item=true,tier=true,pending=true}
local function result(ok,reason)
  if not ok then BT.Print(reasons[reason] and L["raid_error_"..reason] or L.raid_session_refused) end
  if refresh then refresh() end
end
local function confirm(label,fn)
  UI.Menu(label,{{text=L.yes,onClick=function() result(fn()) end},{text=L.no}})
end
local function prepare()
  local view=R.View()
  if not view or not (BT.RealOfficerSelf() or (BT.RaidLedger and BT.RaidLedger.CanEdit())) then return result(false,"authority") end
  local events=BT.Voyages.RaidEvents()
  local items={}
  for _,e in ipairs(events) do
    if e.t>=BT.Now() and not view.raids[e.id] then
      local event=e
      items[#items+1]={text=date("%m/%d %H:%M",e.t).." "..e.title,onClick=function()
        local crews,seen={},{}
        for _,m in ipairs(view.members) do
          local c=m.crew
          if not seen[c] then
            seen[c]=true
            crews[#crews+1]={text=c,onClick=function() result(S.Prepare(event.id,c)) end}
          end
        end
        crews[#crews+1]={text=L.cancel}
        UI.Menu(L.raid_session_crew,crews)
      end}
    end
  end
  if #items==0 then return result(false,"event") end
  items[#items+1]={text=L.cancel}
  UI.Menu(L.raid_session_event,items)
end
local function member(p)
  local v=S.View()
  if not v then return result(false) end
  local items={}
  local function add(label,fn) items[#items+1]={text=label,onClick=function() result(fn()) end} end
  if v.stage=="prepare" and p.present then
    for _,spec in ipairs({"tank","healer","dps"}) do
      local code=spec
      add(L["raid_session_"..code].." / "..L.raid_session_no_bonus,function() return S.Declare(p.id,code,false) end)
      if v.phase==2 then
        add(L["raid_session_"..code].." / "..L.raid_session_bonus,function() return S.Declare(p.id,code,true) end)
      end
    end
  elseif v.stage=="running" then
    if not v.round then
      if p.present then
        add(L.raid_session_confirm_present,function() return S.Attendance(p.id,"present",true) end)
      elseif v.phase==2 then
        items[#items+1]={text=L.raid_session_standby,onClick=function()
          confirm(L.raid_session_standby_q,function() return S.Attendance(p.id,"standby",true) end)
        end}
      end
      if not p.delivered then add(L.raid_session_clear,function() return S.Attendance(p.id,"clear",true) end) end
    elseif v.round.state=="classify" and p.present then
      if not p.attendance then
        add(L.raid_session_confirm_present,function() return S.Attendance(p.id,"present",true) end)
      end
      if p.wish then add(L.raid_session_wish,function() return S.Classify(p.id,"wish") end)
      else
        add(L.raid_session_main,function() return S.Classify(p.id,"main") end)
        add(L.raid_session_off,function() return S.Classify(p.id,"off") end)
      end
      add(L.raid_session_pass,function() return S.Classify(p.id,"pass") end)
    elseif v.round.state=="rolling" and not v.round.tiebreak and p.tier and p.tier~="pass" and not p.roll then add(L.raid_session_pass,function() return S.Pass(p.id) end) end
  end
  items[#items+1]={text=L.cancel}
  UI.Menu(p.name,items)
end
function P.Open()
  if not (BT.RealOfficerSelf() or (BT.RaidPoints.OfficerMode() and BT.RaidLedger and BT.RaidLedger.CanEdit())) or not BT.ExperimentalVisible("spoils") then return end
  if not win then
    win=UI.Window(ADDON.."RaidPointsSession",930,580,"raid_session_title")
    local status=UI.Text(win.content,BT.Font("GameFontHighlight"))
    status:SetPoint("TOPLEFT",0,0);status:SetWidth(878);status:SetJustifyH("LEFT")
    local cols={{x=8,w=192},{x=205,w=86},{x=296,w=114},{x=417,w=87},
      {x=512,w=119},{x=638,w=70},{x=712,w=74},{x=794,w=68}}
    for i,key in ipairs({"col_player","col_role","raid_points_present","Dad KP","raid_session_wish","raid_sheet_roll","raid_sheet_bonus","raid_sheet_total"}) do
      local head=UI.Text(win.content,BT.Font("GameFontNormalSmall"))
      head:SetPoint("TOPLEFT",cols[i].x,-62);head:SetWidth(cols[i].w);head:SetJustifyH("LEFT")
      head:SetText(i==4 and key or L[key])
    end
    local list=UI.VList(win.content,{rows=10,rowH=23,width=880,cols=cols})
    list.frame:SetPoint("TOPLEFT",0,-83)
    list.render=function(row,p)
      row.cols[1]:SetText(p.name..(p.present and "" or " [--]"))
      row.cols[2]:SetText(p.spec and L["raid_session_"..p.spec] or "-")
      row.cols[3]:SetText(p.attendance and L["raid_points_"..p.attendance] or "-")
      row.cols[4]:SetText(tostring(p.balance)..(p.active and (p.spent and " (-)" or " (+)") or ""))
      row.cols[5]:SetText(p.tier and L["raid_session_"..p.tier] or (p.wish and L.raid_session_wish or "—"))
      if not row.dieBar then
        row.dieBar=row:CreateTexture(nil,"ARTWORK")
        row.dieBar:SetPoint("BOTTOMLEFT",638,1)
        row.dieBar:SetColorTexture(.82,.70,.54,.85)
        row.bonusBar=row:CreateTexture(nil,"ARTWORK")
        row.bonusBar:SetPoint("LEFT",row.dieBar,"RIGHT")
        row.bonusBar:SetColorTexture(UI.ArtAccent())
      end
      -- Keep a fixed scale across players, including ties without points.
      row.dieBar:SetShown(p.roll~=nil)
      row.bonusBar:SetShown(p.roll~=nil and (p.bonus or 0)>0)
      row.dieBar:SetSize(math.max(1,(p.roll or 0)*1.4),3)
      row.bonusBar:SetSize(math.max(1,(p.bonus or 0)*1.4),3)
      row.cols[6]:SetText(p.roll and tostring(p.roll) or "—")
      row.cols[7]:SetText(p.bonus and ("+"..p.bonus) or "—")
      row.cols[8]:SetText(p.total and ("|cffe3d8c4"..p.total.."|r") or "—")
    end
    list.onActivate=member
    list.onClick=member
    local item=UI.EditBox(win.content,150,26)
    item:SetPoint("TOPLEFT",0,-325);item:SetMaxLetters(100)
    UI.Placeholder(item,"raid_session_item")
    local entry,viewport=UI.ScrollEditBox(win.content,880,65)
    viewport:SetPoint("TOPLEFT",0,-400);entry:SetMaxLetters(R.MaxBytes*2+16)
    UI.Placeholder(entry,"raid_session_draft")
    local function actions()
      local v=S.View()
      local items={}
      local function add(label,fn) items[#items+1]={text=label,onClick=function() result(fn()) end} end
      if not v then prepare();return end
      if v.stage=="prepare" then
        items[#items+1]={text=L.raid_session_start,onClick=function()
          confirm(L.raid_session_start_q,function()
            local ok,why=S.Start(true)
            local v=ok and S.View()
            -- the wishlists came from an officer's pasted import, not from GoW itself: say from when
            if v and v.wishlistImported then BT.Print(BT.Lf("gs_import_session",date("%d/%m %H:%M",v.wishlistImported))) end
            return ok,why
          end)
        end}
      elseif not v.round then
        if v.stage=="running" then
          items[#items+1]={text=L.raid_sheet_attendance,onClick=function()
            confirm(L.raid_sheet_attendance_q,function() return S.ApprovePresent(true) end)
          end}
          add(L.raid_session_round,function()
          local raw=item:GetText();item:ClearFocus()
          local id=tonumber(raw:match("item:(%d+)") or raw:match("^(%d+)$"))
          return S.OpenRound(id)
        end) end
        local officers=R.OfficerMode and R.OfficerMode()
        items[#items+1]={text=officers and L.raid_session_save or L.raid_session_export,onClick=function() confirm(L.raid_session_close_q,function()
          local draft,reason=S.Draft()
          if not draft then return false,reason end
          if officers then
            local ok=BT.RaidLedger and BT.RaidLedger.Commit(draft)
            BT.Print(ok and L.raid_ledger_saved or L.raid_ledger_failed)
            if ok then S.Abort() end
            return ok
          end
          entry:SetText("RP-DRAFT:"..draft:gsub(".",function(c) return string.format("%02x",c:byte()) end));entry:HighlightText();entry:SetFocus()
          return true
        end) end}
        -- the raid's results as text for the Discord log channel; changes nothing
        -- one Discord message at a time: choosing it again gives the next one
        add(L.raid_session_report,function()
          local report=S.Report()
          if not report then return false end
          reportPart=(reportPart or 0)%#report+1
          entry:SetText(report[reportPart]);entry:HighlightText();entry:SetFocus()
          BT.Print(#report==1 and L.raid_session_report_done
            or BT.Lf(reportPart<#report and "raid_session_report_part" or "raid_session_report_last",reportPart,#report))
          return true
        end)
        if v.stage=="closed" then add(L.raid_session_review,function()
          local review=S.Review()
          if not review then return false end
          entry:SetText(review);entry:HighlightText();entry:SetFocus();return true
        end) end
      elseif v.round.state=="classify" then
        add(L.raid_session_roll,function() return S.BeginRoll() end)
        add(L.raid_session_cancel_round,function() return S.CancelRound() end)
      elseif v.round.state=="rolling" then
        if v.round.tiebreak and v.round.seconds==0 and v.round.pending>0 then
          add(L.raid_resume_tie,function() return S.ResumeTiebreak() end)
        else add(L.raid_session_close_roll,function() return S.CloseRoll() end) end
      elseif v.round.state=="tie" then add(L.raid_session_reroll,function() return S.Reroll() end)
      elseif v.round.state=="result" then
        items[#items+1]={text=L.raid_session_delivered,onClick=function()
          confirm(L.raid_session_delivered_q,function() return S.ConfirmDelivery(true) end)
        end}
      end
      items[#items+1]={text=L.raid_session_abort,onClick=function()
        confirm(L.raid_session_abort_q,function() S.Abort();entry:SetText("");reportPart=nil;return true end)
      end}
      items[#items+1]={text=L.cancel}
      UI.Menu(L.raid_session_title,items)
    end
    local button=UI.Button(win.content,190,26,"raid_session_actions",actions)
    button:SetPoint("LEFT",item,"RIGHT",10,0)
    local approve=UI.Button(win.content,240,26,"raid_sheet_attendance",function()
      confirm(L.raid_sheet_attendance_q,function() return S.ApprovePresent(true) end)
    end)
    approve:SetPoint("LEFT",button,"RIGHT",10,0)
    local master=UI.Button(win.content,235,26,"loot_roll_master_title",function()
      if (BT.RealOfficerSelf() or (BT.RaidPoints.OfficerMode() and BT.RaidLedger and BT.RaidLedger.CanEdit())) and BT.LootRollUI then BT.LootRollUI.Slash() end
    end)
    master:SetPoint("LEFT",approve,"RIGHT",10,0)
    local note=UI.Text(win.content,BT.Font("GameFontHighlightSmall"),"raid_session_note")
    note:SetPoint("TOPLEFT",0,-359);note:SetWidth(880);note:SetJustifyH("LEFT")
    local last
    refresh=function()
      local v=S.View()
      approve:SetShown(v~=nil and v.stage=="running" and not v.round)
      master:SetShown(v~=nil and v.stage=="running" and BT.LootRollUI~=nil)
      if not v then
        status:SetText(R.View() and L.raid_session_empty or L.raid_error_authority)
        if last then list:SetData({},true);last=nil end
        entry:SetText("");entry:ClearFocus();reportPart=nil;return
      end
      local line=v.title.." / "..v.crew.." / Dad KP "..v.phase..".0 / "..L["raid_session_"..v.stage]
      if v.round then
        line=line.. "\n#"..v.round.item.." / "..L["raid_session_"..v.round.state]
        if v.round.seconds then line=line.." / "..BT.Lf("raid_roll_pending",v.round.pending,v.round.seconds) end
        if #v.round.winners>0 then line=line.." / "..table.concat(v.round.winners,", ").." ("..v.round.score..")" end
        if v.round.state=="tie" or (v.round.tiebreak and v.round.state=="rolling") then line=line.."\n"..L.raid_phase_tie end
      else
        local present,ready=0,0
        for _,p in ipairs(v.people) do
          if p.present then
            present=present+1
            if (v.stage=="prepare" and p.spec) or p.attendance=="present" then ready=ready+1 end
          end
        end
        line=line.."\n"..BT.Lf(v.stage=="prepare" and "raid_specs_ready" or "raid_attendance_ready",ready,present,v.receipts)
      end
      status:SetText(line)
      local parts={v.stage,v.round and v.round.state or "",v.round and v.round.item or ""}
      for _,p in ipairs(v.people) do parts[#parts+1]=table.concat({p.id,p.spec or "",p.attendance or "",tostring(p.active),tostring(p.spent),tostring(p.balance),p.tier or "",p.roll or "",p.bonus or "",p.total or ""},":") end
      local key=table.concat(parts,"|")
      if last~=key then list:SetData(v.people,true);last=key end
    end
    win.ctx.onAction=function(action)
      if action=="BACK" then win:Hide()
      elseif action=="ALT" then actions()
      elseif action=="ALT2" then item:SetFocus()
      else list:HandleAction(action) end
    end
    win.hintFn=function() return L.raid_session_hint end
    win:HookScript("OnHide",function() reportPart=nil;entry:SetText("");entry:ClearFocus();item:ClearFocus() end)
    local elapsed=0
    win:SetScript("OnUpdate",function(_,dt) if not (BT.RealOfficerSelf() or (BT.RaidPoints.OfficerMode() and BT.RaidLedger and BT.RaidLedger.CanEdit())) or not BT.ExperimentalVisible("spoils") then win:Hide();return end;elapsed=elapsed+dt;if elapsed>=1 then elapsed=0;refresh() end end)
  end
  refresh();win:Show()
end

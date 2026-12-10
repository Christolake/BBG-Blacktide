local ADDON,BT=...
local S,R,UI,L=BT.RaidPointsSession,BT.RaidPoints,BT.UI,BT.L
local P={}
BT.RaidPointsSessionUI=P
local win,refresh
local function result(ok)
  if not ok then BT.Print(L.raid_session_refused) end
  if refresh then refresh() end
end
local function confirm(label,fn)
  UI.Menu(label,{{text=L.yes,onClick=function() result(fn()) end},{text=L.no}})
end
local function prepare()
  local view=R.View()
  if not view or not BT.RealOfficerSelf() then return result(false) end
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
  if #items==0 then return result(false) end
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
      add(L.raid_session_clear,function() return S.Attendance(p.id,"clear",true) end)
    elseif v.round.state=="classify" and p.present then
      if p.wish then add(L.raid_session_wish,function() return S.Classify(p.id,"wish") end)
      else
        add(L.raid_session_main,function() return S.Classify(p.id,"main") end)
        add(L.raid_session_off,function() return S.Classify(p.id,"off") end)
      end
      add(L.raid_session_pass,function() return S.Classify(p.id,"pass") end)
    elseif v.round.state=="rolling" then add(L.raid_session_pass,function() return S.Pass(p.id) end) end
  end
  items[#items+1]={text=L.cancel}
  UI.Menu(p.name,items)
end
function P.Open()
  if not BT.RealOfficerSelf() then return end
  if not win then
    win=UI.Window(ADDON.."RaidPointsSession",730,560,"raid_session_title")
    local status=UI.Text(win.content,BT.Font("GameFontHighlight"))
    status:SetPoint("TOPLEFT",0,0);status:SetWidth(670);status:SetJustifyH("LEFT")
    local list=UI.VList(win.content,{rows=10,rowH=22,width=670,cols={{x=8,w=205},{x=216,w=115},{x=335,w=125},{x=462,w=90},{x=555,w=110}}})
    list.frame:SetPoint("TOPLEFT",0,-66)
    list.render=function(row,p)
      row.cols[1]:SetText(p.name..(p.present and "" or " [--]"))
      row.cols[2]:SetText(p.spec and L["raid_session_"..p.spec] or "-")
      row.cols[3]:SetText(p.attendance and L["raid_points_"..p.attendance] or "-")
      row.cols[4]:SetText(tostring(p.balance)..(p.active and (p.spent and " (-)" or " (+)") or ""))
      row.cols[5]:SetText((p.tier and L["raid_session_"..p.tier] or "")..(p.roll and " "..(BT.DiceRolls and BT.DiceRolls.Format(p.roll,true,true) or tostring(p.roll)) or ""))
    end
    list.onActivate=member
    list.onClick=member
    local item=UI.EditBox(win.content,150,26)
    item:SetPoint("TOPLEFT",0,-300);item:SetMaxLetters(100)
    UI.Placeholder(item,"raid_session_item")
    local entry,viewport=UI.ScrollEditBox(win.content,670,74)
    viewport:SetPoint("TOPLEFT",0,-362);entry:SetMaxLetters(R.MaxBytes*2+16)
    UI.Placeholder(entry,"raid_session_draft")
    local function actions()
      local v=S.View()
      local items={}
      local function add(label,fn) items[#items+1]={text=label,onClick=function() result(fn()) end} end
      if not v then prepare();return end
      if v.stage=="prepare" then
        items[#items+1]={text=L.raid_session_start,onClick=function()
          confirm(L.raid_session_start_q,function() return S.Start(true) end)
        end}
      elseif not v.round then
        if v.stage=="running" then add(L.raid_session_round,function()
          local raw=item:GetText();item:ClearFocus()
          local id=tonumber(raw:match("item:(%d+)") or raw:match("^(%d+)$"))
          return S.OpenRound(id)
        end) end
        items[#items+1]={text=L.raid_session_export,onClick=function() confirm(L.raid_session_close_q,function()
          local draft=S.Draft()
          if not draft then return false end
          entry:SetText("RP-DRAFT:"..draft:gsub(".",function(c) return string.format("%02x",c:byte()) end));entry:HighlightText();entry:SetFocus()
          return true
        end) end}
        if v.stage=="closed" then add(L.raid_session_review,function()
          local review=S.Review()
          if not review then return false end
          entry:SetText(review);entry:HighlightText();entry:SetFocus();return true
        end) end
      elseif v.round.state=="classify" then
        add(L.raid_session_roll,function() return S.BeginRoll() end)
        add(L.raid_session_cancel_round,function() return S.CancelRound() end)
      elseif v.round.state=="rolling" then add(L.raid_session_close_roll,function() return S.CloseRoll() end)
      elseif v.round.state=="tie" then add(L.raid_session_reroll,function() return S.Reroll() end)
      elseif v.round.state=="result" then
        items[#items+1]={text=L.raid_session_delivered,onClick=function()
          confirm(L.raid_session_delivered_q,function() return S.ConfirmDelivery(true) end)
        end}
      end
      items[#items+1]={text=L.raid_session_abort,onClick=function()
        confirm(L.raid_session_abort_q,function() S.Abort();entry:SetText("");return true end)
      end}
      items[#items+1]={text=L.cancel}
      UI.Menu(L.raid_session_title,items)
    end
    local button=UI.Button(win.content,190,26,"raid_session_actions",actions)
    button:SetPoint("LEFT",item,"RIGHT",10,0)
    local note=UI.Text(win.content,BT.Font("GameFontHighlightSmall"),"raid_session_note")
    note:SetPoint("TOPLEFT",0,-330);note:SetWidth(670);note:SetJustifyH("LEFT")
    local last
    refresh=function()
      local v=S.View()
      if not v then
        status:SetText(L.raid_session_empty);if last then list:SetData({},true);last=nil end
        entry:SetText("");entry:ClearFocus();return
      end
      local line=v.title.." / "..v.crew.." / Dad KP "..v.phase..".0 / "..L["raid_session_"..v.stage]
      if v.round then
        line=line.. "\n#"..v.round.item.." / "..L["raid_session_"..v.round.state]
        if #v.round.winners>0 then line=line.." / "..table.concat(v.round.winners,", ").." ("..v.round.score..")" end
      end
      status:SetText(line)
      local parts={line}
      for _,p in ipairs(v.people) do parts[#parts+1]=table.concat({p.id,p.spec or "",p.attendance or "",tostring(p.active),tostring(p.spent),tostring(p.balance),p.tier or "",p.roll or ""},":") end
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
    win:HookScript("OnHide",function() entry:SetText("");entry:ClearFocus();item:ClearFocus() end)
    local elapsed=0
    win:SetScript("OnUpdate",function(_,dt) if not BT.RealOfficerSelf() then win:Hide();return end;elapsed=elapsed+dt;if elapsed>=1 then elapsed=0;refresh() end end)
  end
  refresh();win:Show()
end

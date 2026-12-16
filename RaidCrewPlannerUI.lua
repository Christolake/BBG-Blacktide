local ADDON,BT=...
local P,UI,L=BT.RaidCrewPlanner,BT.UI,BT.L
local win,refresh
local function result(ok)
  if not ok then BT.Print(L.raid_session_refused) end
  if refresh then refresh() end
end
local function choose()
  local sources,status=P.Sources()
  local menu={}
  for _,source in ipairs(sources) do
    local s=source
    menu[#menu+1]={text=(s.kind=="gow" and "GoW / " or L.raid_crew_signed.." / ")..s.name,onClick=function() result(P.New(s.kind,s.id)) end}
  end
  if #menu==0 then BT.Print(L.raid_crew_empty);return end
  menu[#menu+1]={text=L.cancel}
  UI.Menu(L.raid_crew_source,menu)
end
local function member(m)
  local v=P.View()
  if not v then return end
  local menu={}
  local function add(text,fn) menu[#menu+1]={text=text,onClick=function() result(fn()) end} end
  for _,r in ipairs({"tank","healer","dps","unknown"}) do
    local role=r
    add(L["raid_crew_"..role],function() return P.SetRole(m.key,role) end)
  end
  for _,s in ipairs({"pending","confirmed","standby","declined"}) do
    local st=s
    add(L["raid_crew_"..st],function() return P.SetStatus(m.key,st) end)
  end
  if m.status=="confirmed" then
    for i=0,v.size/5 do
      local group=i
      add(group==0 and L.raid_crew_unassigned or L.raid_crew_group.." "..group.." ("..v.groups[group].."/5)",function() return P.Assign(m.key,group) end)
    end
  end
  menu[#menu+1]={text=L.cancel}
  UI.Menu(m.name,menu)
end
function P.Open()
  if not (BT.RaidOperatorSelf and BT.RaidOperatorSelf() or BT.RealOfficerSelf()) or not BT.ExperimentalVisible("spoils") then return end
  if not win then
    win=UI.Window(ADDON.."RaidCrewPlanner",790,600,"raid_crew_title")
    local c=win.content
    local status=UI.Text(c,BT.Font("GameFontHighlight"))
    status:SetPoint("TOPLEFT",0,0);status:SetWidth(730);status:SetJustifyH("LEFT")
    local list=UI.VList(c,{rows=10,rowH=24,width=730,cols={{x=8,w=205},{x=215,w=95},{x=314,w=120},{x=438,w=60},{x=500,w=80},{x=584,w=130}}})
    list.frame:SetPoint("TOPLEFT",0,-100)
    local stale,hadPlan
    list.render=function(row,m)
      row.cols[1]:SetText(m.name)
      row.cols[2]:SetText(L["raid_crew_"..m.role])
      row.cols[3]:SetText(L["raid_crew_"..m.status])
      row.cols[4]:SetText(m.group>0 and tostring(m.group) or "-")
      row.cols[5]:SetText(not stale and m.balance~=nil and tostring(m.balance) or "?")
      row.cols[6]:SetText(m.wishlist~=nil and tostring(m.wishlist) or "?")
    end
    list.onActivate=member;list.onClick=member
    local entry,area=UI.ScrollEditBox(c,730,70)
    area:SetPoint("TOPLEFT",0,-390);entry:SetMaxLetters(60000)
    UI.Placeholder(entry,"raid_crew_csv")
    local function actions()
      local v=P.View()
      if not v then choose();return end
      local menu={{text=L.raid_crew_source,onClick=function()
        UI.Menu(L.raid_crew_replace,{{text=L.yes,onClick=choose},{text=L.no}})
      end}}
      for _,n in ipairs({10,20,40}) do
        local size=n
        menu[#menu+1]={text=L.raid_crew_size.." "..size,onClick=function()result(P.SetSize(size))end}
      end
      for _,e in ipairs(BT.Voyages.RaidEvents()) do
        if e.t>=BT.Now() and #menu<20 then
          local event=e
          menu[#menu+1]={text=date("%m/%d %H:%M",e.t).." "..e.title,onClick=function()result(P.Event(event.id))end}
        end
      end
      menu[#menu+1]={text=L.raid_crew_csv,onClick=function()
        local csv=P.Export()
        if csv then entry:SetText(csv);entry:HighlightText();entry:SetFocus() end
      end}
      menu[#menu+1]={text=L.cancel}
      UI.Menu(L.raid_crew_title,menu)
    end
    local button=UI.Button(c,210,28,"raid_session_actions",actions)
    button:SetPoint("TOPLEFT",0,-352)
    local headers=UI.Text(c,BT.Font("GameFontHighlightSmall"),"raid_crew_headers")
    headers:SetPoint("TOPLEFT",8,-80);headers:SetWidth(720);headers:SetJustifyH("LEFT")
    local note=UI.Text(c,BT.Font("GameFontHighlightSmall"),"raid_crew_note")
    note:SetPoint("TOPLEFT",0,-470);note:SetWidth(730);note:SetJustifyH("LEFT")
    refresh=function()
      local v=P.View()
      entry:SetText("");entry:ClearFocus()
      hadPlan=v~=nil;stale=v and v.stale
      if not v then status:SetText(L.raid_crew_empty);list:SetData({},true);return end
      local counts=v.counts
      local line=v.title.." / "..(v.kind=="gow" and "GoW" or L.raid_crew_signed).." / "..(v.event and v.event.title or L.raid_crew_no_event)
      line=line.."\n"..L.raid_crew_confirmed.." "..counts.confirmed.." / "..L.raid_crew_standby.." "..counts.standby.." / "..L.raid_crew_pending.." "..counts.pending.." / "..L.raid_crew_declined.." "..counts.declined
      line=line.."\n"..L.raid_crew_tank.." "..counts.tank.." / "..L.raid_crew_healer.." "..counts.healer.." / DPS "..counts.dps.." / ? "..counts.unknown.." | "..v.assigned.."/"..v.size
      local groups={}
      for i,n in ipairs(v.groups) do groups[#groups+1]="G"..i.." "..n.."/5" end
      line=line.."\n"..table.concat(groups,"  ")
      if v.stale then line=line.." / "..L.raid_crew_stale end
      status:SetText(line);list:SetData(v.people,true)
    end
    win.ctx.onAction=function(action)
      if action=="BACK" then win:Hide()
      elseif action=="ALT" then actions()
      elseif action=="ALT2" then local csv=P.Export();if csv then entry:SetText(csv);entry:HighlightText();entry:SetFocus() end
      else list:HandleAction(action) end
    end
    win.hintFn=function() return L.raid_crew_hint end
    win:HookScript("OnHide",function() entry:SetText("");entry:ClearFocus() end)
    local elapsed=0
    win:SetScript("OnUpdate",function(_,dt)
      if not (BT.RaidOperatorSelf and BT.RaidOperatorSelf() or BT.RealOfficerSelf()) or not BT.ExperimentalVisible("spoils") then P.Reset();win:Hide();return end
      elapsed=elapsed+dt
      if elapsed>=2 then
        elapsed=0
        local v=P.View()
        if hadPlan~=(v~=nil) or (v and v.stale~=stale) then refresh() end
      end
    end)
  end
  refresh();win:Show()
end

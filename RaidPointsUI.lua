local ADDON,BT=...
local R,UI,L=BT.RaidPoints,BT.UI,BT.L
local win
local function build(panel, content)
  local path="Interface\\AddOns\\"..ADDON.."\\Media\\spoils\\spoilsOfWar"
  local icon=content:CreateTexture(nil,"ARTWORK")
  icon:SetPoint("TOPLEFT",0,0);icon:SetSize(50,50);icon:SetTexture(path)
  local fill=content:CreateTexture(nil,"ARTWORK",nil,1)
  fill:SetAllPoints(icon);fill:SetTexture(path.."Fill")
  local function tint() fill:SetVertexColor(UI.ArtAccent()) end
  tint();UI.OnRefresh(tint)
  local status=UI.Text(content,BT.Font("GameFontHighlight"))
  status:SetPoint("TOPLEFT",58,-4);status:SetWidth(562);status:SetJustifyH("LEFT")
  local list=UI.VList(content,{rows=9,rowH=24,width=620,cols={{x=8,w=270},{x=282,w=200},{x=500,w=90,justify="RIGHT"}}})
  list.frame:SetPoint("TOPLEFT",0,-54)
  list.render=function(row,m)
    row.cols[1]:SetText(m.main)
    row.cols[2]:SetText(m.crew)
    row.cols[3]:SetText(tostring(m.balance))
  end
  local showingHistory=false
  local lastView
  local refresh=function(force)
    local view=BT.ExperimentalVisible("spoils") and R.View() or nil
    status:SetText(view and BT.Lf("raid_points_verified",view.phase,view.sequence) or L.raid_points_unverified)
    local key=view and tostring(view.sequence)..":"..tostring(showingHistory)..":"..tostring(BT.GuildName and BT.GuildName() or "") or "inactive"
    if not force and lastView==key then return end
    lastView=key
    local rows={}
    if view then
      if showingHistory then
        local names={}
        for _,m in ipairs(view.members) do names[m.id]=m.main end
        for i=#view.history,1,-1 do
          local h=view.history[i]
          rows[#rows+1]={main=names[h.member],crew=h.raid.." / "..L["raid_points_"..h.kind]..(h.item and " #"..h.item or ""),balance=h.delta}
        end
      else rows=view.members end
    end
    list:SetData(rows,true)
  end
  local history=UI.Button(content,180,26,"raid_points_history",function()
    showingHistory=not showingHistory
    refresh(true)
  end)
  history:SetPoint("TOPLEFT",0,-300)
  local demo=UI.Button(content,210,26,"raid_demo_new",function() BT.RaidPointsDemo.Open() end)
  demo:SetPoint("LEFT",history,"RIGHT",10,0)
  local planner=UI.Button(content,190,26,"raid_crew_title",function() if BT.RaidCrewPlanner then BT.RaidCrewPlanner.Open() end end)
  planner:SetPoint("LEFT",demo,"RIGHT",10,0)
  panel.onAction=function(action)
    if action=="ALT" then demo:Click()
    elseif action=="ALT2" then history:Click()
    else list:HandleAction(action) end
  end
  panel.hintKey="raid_points_read_hint"
  panel.OnShowTab=function() refresh(true) end
  local elapsed=0
  panel:SetScript("OnUpdate",function(_,dt)
    if not BT.ExperimentalVisible("spoils") then
      list:SetData({},true);lastView=nil
      if panel==win then panel:Hide() end
      return
    end
    elapsed=elapsed+dt
    if elapsed>=2 then elapsed=0;refresh() end
  end)
  return panel
end

function R.Build()
  local panel=CreateFrame("Frame")
  return build(panel,panel)
end

function R.Open()
  if not BT.ExperimentalVisible("spoils") then return end
  if BT.Main and BT.Main.OpenTab then return BT.Main.OpenTab("spoils") end
  if not win then
    win=UI.Window(ADDON.."RaidPoints",680,500,"raid_points_title")
    build(win,win.content)
    win.hintFn=function() return L.raid_points_read_hint end
    win.ctx.onAction=function(action)
      if action=="BACK" then win:Hide() else win.onAction(action) end
    end
  end
  win.OnShowTab()
  win:Show()
end

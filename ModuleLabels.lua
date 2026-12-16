local ADDON,BT=...
local UI,L=BT.UI,BT.L
local M={}
BT.ModuleLabels=M

-- Stable feature IDs are separate from existing tab keys and translations.
-- Only the navigation reads this local preview. No DB or transport access.
local modules={
  {id="administration",key="tab_announce"},
  {id="roster",key="tab_players"},
  {id="social",key="tab_roleplay"},
  {id="professions",key="tab_professions"},
  {id="raidRewards",key="tab_spoils"},
  {id="settings",key="tab_settings"},
}
local names,scope={},nil
local win,rows
function M.Allowed()
  return BT.RealOfficerSelf()
end
local function validate()
  local current=M.Allowed() and BT.Identity() or nil
  if scope~=current then names,scope={},current end
  return current
end
function M.Get(key)
  if scope and validate() then
    for _,m in ipairs(modules) do if m.key==key then return names[m.id] end end
  end
end
local function refresh()
  if BT.Main and BT.Main.RefreshModuleLabels then BT.Main.RefreshModuleLabels() end
end
function M.Set(id,value)
  if not validate() or type(value)~="string" or #value>80 or value:find("[|%c]") then return false end
  value=BT.Trim(value)
  local _,length=value:gsub("[^\128-\191]","")
  if length>20 then return false end
  for _,m in ipairs(modules) do
    if m.id==id then
      names[id]=value~="" and value or nil
      refresh()
      return true
    end
  end
  return false
end
local function recheck()
  if scope then
    local old=scope
    if validate()~=old then
      if win then win:Hide() end
      refresh()
    end
  end
end
BT.On("GUILD_ROSTER_UPDATE",recheck)
BT.On("PLAYER_GUILD_UPDATE",recheck)
function M.Open()
  if not validate() then return end
  if not win then
    win=UI.Window(ADDON.."ModuleLabels",570,460,"module_names")
    local note=UI.Text(win.content,BT.Font("GameFontHighlight"),"module_local")
    note:SetPoint("TOPLEFT",0,0);note:SetWidth(520);note:SetJustifyH("LEFT")
    rows=UI.VList(win.content,{rows=#modules,rowH=28,width=510,cols={{x=8,w=220},{x=240,w=245}}})
    rows.frame:SetPoint("TOPLEFT",0,-60)
    rows.render=function(row,m)
      row.cols[1]:SetText(L[m.key])
      row.cols[2]:SetText(names[m.id] or "—")
    end
    local input=UI.EditBox(win.content,245,26)
    input:SetPoint("TOPLEFT",0,-246);input:SetMaxLetters(21)
    local function selectRow(m)
      input:SetText(names[m.id] or L[m.key])
    end
    rows.onSelect=selectRow
    rows.onClick=function(m) selectRow(m);input:SetFocus();input:HighlightText() end
    rows.onActivate=rows.onClick
    local function apply()
      local m=rows:GetSelected()
      if not m or not M.Set(m.id,input:GetText()) then BT.Print(L.module_invalid);return end
      input:ClearFocus()
      rows:SetData(modules,true)
      selectRow(m)
    end
    local function reset()
      if not validate() then return end
      names={}
      refresh()
      input:ClearFocus()
      rows:SetData(modules,true)
      selectRow(rows:GetSelected())
    end
    input:SetScript("OnEnterPressed",apply)
    local preview=UI.Button(win.content,120,26,"module_apply",apply)
    preview:SetPoint("LEFT",input,"RIGHT",8,0)
    local clear=UI.Button(win.content,130,26,"module_reset",reset)
    clear:SetPoint("LEFT",preview,"RIGHT",8,0)
    win.ctx.onAction=function(action)
      if action=="BACK" then win:Hide()
      elseif action=="ALT" then apply()
      elseif action=="ALT2" then reset()
      else rows:HandleAction(action) end
    end
    win.hintFn=function() return L.module_hint end
    win:HookScript("OnHide",function() input:ClearFocus();input:SetText("") end)
    win.load=function() rows:SetData(modules);selectRow(modules[1]) end
  end
  win.load()
  win:Show()
end

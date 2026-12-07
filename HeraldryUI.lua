local ADDON, BT = ...
local H, W = BT.Heraldry, {}
BT.HeraldryPreview = W
local window, preview, sourceInfo, savedInfo, nameBox
local rows, fields, selected = {}, {}, 1
local design, guildKey, tabard
local refreshing=false
local palette={"35353A","791E29","25486A","28533B","A49C85","634229","4D315E","A43A44","C5AD67","B9BBC0","EEE7D9","060606","FFD87A"}
local labels={
  shield="War Shield",round="Round Shield",banner="War Banner",triangle="Triangular Crest",diamond="Diamond",kite="Kite Shield",
  iron="Forged Iron",oak="Dark Oak",leather="War Leather",cloth="Battlecloth",bronze="Ancient Bronze",obsidian="Obsidian",
  imperial="Imperial",ancient="Ancient",warrior="Warrior",
  bottom="Bottom",top="Top",small="Small",normal="Normal",large="Large",
  tabard="My guild tabard",kraken="Sample: Kraken",sun="Sample: Sun",
}
local function myGuild()
  local guild=BT.GuildName()
  return type(guild)=="string" and guild~="" and guild or nil
end
local function readTabard()
  if not BT.Plates or not BT.Plates.MyTabard then return nil end
  local ok,data=pcall(BT.Plates.MyTabard)
  if ok then
    -- Validate the local game response and never use a peer-supplied descriptor.
    local valid,normalized=pcall(H.Tabard,data)
    if valid then return normalized end
  end
end
local function default()
  return H.Normalize({text=myGuild() or "BLACKTIDE"})
end
local function store()
  if not BT.db then return nil end
  if type(BT.db.heraldryPreview)~="table" then BT.db.heraldryPreview={} end
  return BT.db.heraldryPreview
end
local function key()
  return tostring(BT.Identity and BT.Identity() or "")..":"..(myGuild() or "(unguilded)")
end
local function cycle(list,value,delta)
  local index=0
  for i,v in ipairs(list) do if v==value then index=i;break end end
  if index==0 then return delta<0 and list[#list] or list[1] end
  return list[(index-1+delta)%#list+1]
end
local function focus()
  for i,row in ipairs(rows) do
    if row.frame then
      row.frame:SetBackdropBorderColor(i==selected and .82 or .26,i==selected and .65 or .23,i==selected and .36 or .21,1)
    end
  end
end
local function render()
  if not window or not design then return end
  refreshing=true
  local d=H.Render(preview,design,tabard)
  for _,k in ipairs({"source","shape","material","font","labelPos","labelSize"}) do
    fields[k]:SetLabel(labels[design[k]])
  end
  for _,k in ipairs({"bg","bd","ec"}) do
    fields[k].box:SetText(d[k]);fields[k].swatch:SetColorTexture(tonumber(d[k]:sub(1,2),16)/255,tonumber(d[k]:sub(3,4),16)/255,tonumber(d[k]:sub(5,6),16)/255,1)
    fields[k].auto:SetLabel(design[k] and "Auto" or "Auto: on")
  end
  for _,k in ipairs({"relief","rivets","label"}) do fields[k]:SetLabel(design[k] and "On" or "Off") end
  fields.lettering:SetLabel("#"..design.lettering)
  if nameBox:GetText()~=design.text then nameBox:SetText(design.text) end
  if d.style~=nil then sourceInfo:SetText("Live guild tabard | "..(myGuild() or "Guild"))
  elseif d.fallback then sourceInfo:SetText("Tabard unavailable | Sample Kraken")
  else sourceInfo:SetText("Fictional sample emblem") end
  refreshing=false
  focus()
end
local function change(k,delta,list)
  design[k]=cycle(list,design[k],delta)
  if k=="source" then tabard=readTabard() end
  savedInfo:SetText("Unsaved preview")
  render()
end
local function color(k,delta)
  local d=H.Resolve(design,tabard)
  design[k]=cycle(palette,d[k],delta);savedInfo:SetText("Unsaved preview");render()
end
local function commitColor(k,box)
  if refreshing or not design then return end
  local value=H.Color(box:GetText())
  if value then design[k]=value;savedInfo:SetText("Unsaved preview")
  else savedInfo:SetText("Use six hex digits, e.g. A43A44.") end
  render()
end
local function reset()
  design=default();tabard=readTabard();savedInfo:SetText("Defaults restored (not saved).");render()
end
local function save()
  for _,k in ipairs({"bg","bd","ec"}) do
    local box=fields[k].box
    if box:HasFocus() then commitColor(k,box);box:ClearFocus() end
  end
  local s=store()
  if not s or guildKey~=key() then savedInfo:SetText("Guild changed. Reopen the editor.");return end
  s[guildKey]=H.Normalize(design);savedInfo:SetText("Saved locally. No guild data was sent.")
end
local function build()
  local U=BT.UI
  window=U.Window("BlacktideHeraldryPreview",780,592,nil,{plaqueW=330,contentTop=50})
  window.title:SetText("Warcrest Forge | LOCAL PREVIEW")
  local p=window.content
  local function text(parent,value,x,y,w,font)
    local t=U.Text(parent,font or "GameFontHighlightSmall")
    t:SetPoint("TOPLEFT",x,y);t:SetWidth(w);t:SetJustifyH("LEFT");t:SetText(value);return t
  end
  local function button(parent,value,w,h,x,y,fn)
    local b=U.Button(parent,w,h,nil,fn);b:SetPoint("TOPLEFT",x,y);b:SetLabel(value);return b
  end
  local pane=U.Box(p,{.035,.03,.03,1},{.35,.28,.22,1})
  pane:SetSize(315,448);pane:SetPoint("TOPLEFT",4,-4)
  text(pane,"LIVE PREVIEW",14,-13,280,"GameFontNormal")
  preview=H.Create(pane,262);preview:SetPoint("TOP",0,-36)
  sourceInfo=text(pane,"",14,-300,287)
  savedInfo=text(pane,"",14,-418,287)
  local function row(title,k)
    local index=#rows+1
    local f=U.Box(p,{.075,.065,.06,.8},{.26,.23,.21,1})
    f:SetSize(410,34);f:SetPoint("TOPLEFT",327,-4-(index-1)*38)
    text(f,title,9,-9,120)
    local r={frame=f,key=k};rows[index]=r
    return f,r
  end
  local function chooser(title,k,list)
    local f,r=row(title,k)
    r.change=function(delta)change(k,delta,list)end
    button(f,"<",30,26,126,-4,function()selected=r.index;r.change(-1)end)
    fields[k]=button(f,"",210,26,158,-4,function()selected=r.index;r.change(1)end)
    button(f,">",30,26,370,-4,function()selected=r.index;r.change(1)end)
    r.index=#rows;r.accept=function()r.change(1)end
  end
  chooser("Emblem source","source",{"tabard","kraken","sun"})
  chooser("Shape","shape",H.Shapes)
  chooser("Material","material",H.Materials)
  local function colorRow(label,k)
    local f,r=row(label,k);r.index=#rows
    local sw=f:CreateTexture(nil,"ARTWORK");sw:SetSize(22,22);sw:SetPoint("TOPLEFT",129,-6)
    local e=U.EditBox(f,94,26);e:SetPoint("TOPLEFT",156,-4);e:SetMaxLetters(7)
    e:SetBackdropBorderColor(.7,.51,.27,1);e:SetBackdropColor(.09,.065,.055,1)
    local auto=button(f,"Auto",86,26,254,-4,function()selected=r.index;design[k]=nil;savedInfo:SetText("Unsaved preview");render()end)
    button(f,">",56,26,344,-4,function()selected=r.index;color(k,1)end)
    fields[k]={swatch=sw,box=e,auto=auto}
    e:SetScript("OnEnterPressed",function(self)commitColor(k,self);self:ClearFocus()end)
    e:SetScript("OnEditFocusLost",function(self)
      if not refreshing and H.Resolve(design,tabard)[k]~=self:GetText():upper() then commitColor(k,self) end
    end)
    r.change=function(delta)color(k,delta)end
    r.accept=function()e:SetFocus();e:HighlightText()end
  end
  colorRow("Background","bg");colorRow("Border","bd");colorRow("Symbol color","ec")
  local function toggle(title,k)
    local f,r=row(title,k);r.index=#rows
    r.change=function()design[k]=not design[k];savedInfo:SetText("Unsaved preview");render()end
    r.accept=r.change
    fields[k]=button(f,"",274,26,126,-4,function()selected=r.index;r.change()end)
  end
  toggle("Rivets","rivets");toggle("Embossed","relief")
  chooser("Typeface","font",H.Fonts)
  toggle("Nameplate","label")
  local f,r=row("Name / initials","text");r.index=#rows
  nameBox=U.EditBox(f,274,26);nameBox:SetPoint("TOPLEFT",126,-4);nameBox:SetMaxLetters(24)
  nameBox:SetBackdropBorderColor(.7,.51,.27,1);nameBox:SetBackdropColor(.09,.065,.055,1)
  nameBox:HookScript("OnTextChanged",function(self)
    if not refreshing and design then
      design.text=H.Text(self:GetText());H.Render(preview,design,tabard);savedInfo:SetText("Unsaved preview")
    end
  end)
  r.accept=function()nameBox:SetFocus();nameBox:HighlightText()end
  -- Secondary lettering controls stay under the preview; same gamepad row model.
  local function letteringRow(title,k,y,fn)
    local index=#rows+1
    local f=U.Box(pane,{.075,.065,.06,.8},{.26,.23,.21,1});f:SetSize(287,28);f:SetPoint("TOPLEFT",14,y)
    text(f,title,8,-7,115)
    local rr={frame=f,key=k,change=fn,index=index}
    rr.accept=function()fn(1)end;rows[index]=rr
    fields[k]=button(f,"",152,22,126,-3,function()selected=index;fn(1)end)
  end
  letteringRow("Letter position","labelPos",-321,function(delta)change("labelPos",delta,H.LabelPositions)end)
  letteringRow("Letter size","labelSize",-352,function(delta)change("labelSize",delta,H.LabelSizes)end)
  letteringRow("Letter color","lettering",-383,function(delta)change("lettering",delta,{"FFE8C2","FFFFFF","D5AF52","A43A44","B9BBC0","060606"})end)
  button(p,"Reload tabard",133,30,4,-466,function()tabard=readTabard();render()end)
  button(p,"Reset",104,30,145,-466,reset)
  button(p,"Save locally",150,30,327,-466,save)
  button(p,"Close",130,30,607,-466,function()window:Hide()end)
  window.hintFn=function()return "[D-Pad] Choose / change   [A] Edit   [X] Save   [Y] Reset   [B] Close"end
  window.ctx.onAction=function(a)
    if a=="BACK" then window:Hide()
    elseif a=="UP" or a=="DOWN" then selected=(selected-1+(a=="UP" and -1 or 1))%#rows+1;focus()
    elseif a=="LEFT" or a=="RIGHT" then local fn=rows[selected].change;if fn then fn(a=="LEFT" and -1 or 1) end
    elseif a=="ACCEPT" then local fn=rows[selected].accept;if fn then fn() end
    elseif a=="ALT" then save()
    elseif a=="ALT2" then reset() end
  end
  window:HookScript("OnHide",function()
    if nameBox then nameBox:ClearFocus() end
    for _,k in ipairs({"bg","bd","ec"}) do fields[k].box:ClearFocus()end
  end)
end
function W.Open()
  -- Cosmetic preview only: no credential or guild permissions required.
  if not BT.db or (InCombatLockdown and InCombatLockdown()) then BT.Print("Open Warcrest Forge out of combat.");return end
  if not window then build()end
  if window:IsShown() then window:Hide()end
  guildKey=key();tabard=readTabard()
  local s=store();design=s[guildKey] and H.Normalize(s[guildKey]) or default()
  selected=1;savedInfo:SetText("Local preview. Save when ready.");render();window:Show()
end
BT.On("PLAYER_GUILD_UPDATE",function()
  if window and window:IsShown() and guildKey~=key() then window:Hide() end
end)

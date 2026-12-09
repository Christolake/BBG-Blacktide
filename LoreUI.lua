local ADDON,BT=...
local L,UI,D=BT.L,BT.UI,BT.Lore
local P={}
BT.LoreUI=P
local win
local MEDIA="Interface\\AddOns\\"..ADDON.."\\Media\\deeds\\"
local function manuscript(fs,kind,size)
  -- Use the client's own Skurri face if the manuscript face cannot load.
  -- Retain the localized game font for scripts that Skurri may not cover.
  local locale=GetLocale and GetLocale() or "enUS"
  local localized=locale=="koKR" or locale=="zhCN" or locale=="zhTW" or locale=="ruRU"
  local function try(path)
    if not path or not fs.SetFont then return false end
    local ok,result=pcall(fs.SetFont,fs,path,size,"")
    return ok and result
  end
  if not localized and not try(not BT.GameFonts() and BT.FontFiles[kind]) then
    try("Fonts\\SKURRI.TTF")
  end
  fs:SetTextColor(.23,.13,.075)
  if fs.SetShadowColor then fs:SetShadowColor(0,0,0,0) end
end
local function dateText(r)
  if r.month==0 then return BT.Lf("lore_year",r.year) end
  local month=L["lore_month_"..r.month]
  if r.day==0 then return BT.Lf("lore_month_year",month,r.year) end
  return BT.Lf("lore_full_date",r.day,month,r.year)
end
function P.Open()
  if not win then
    win=UI.Window(ADDON.."Deeds",820,620,"lore_title")
    local status=UI.Text(win.content,BT.Font("GameFontHighlightSmall"))
    status:SetPoint("TOPLEFT",0,0);status:SetWidth(780);status:SetJustifyH("LEFT")
    local book=CreateFrame("Frame",nil,win.content)
    book:SetPoint("TOPLEFT",0,-30);book:SetSize(522,407)
    local paper=book:CreateTexture(nil,"BACKGROUND")
    paper:SetAllPoints();paper:SetTexture(MEDIA.."journalPage")
    local spine=book:CreateTexture(nil,"BORDER")
    spine:SetPoint("TOPLEFT",2,-3);spine:SetPoint("BOTTOMLEFT",2,3)
    spine:SetWidth(8);spine:SetColorTexture(.24,.13,.07,.22)
    local list=UI.VList(win.content,{rows=8,rowH=50,width=246,
      cols={{x=15,w=205,font=BT.Font("GameFontHighlight")}},
      persistentSelection=true,buildRow=function(row)
        row.bg:SetTexture(MEDIA.."bookmark");row.bg:SetVertexColor(1,1,1,1)
        row.selTex:SetTexture(MEDIA.."bookmarkSelected");row.selTex:SetVertexColor(1,1,1,1)
        row.cols[1]:SetWordWrap(true);row.cols[1]:SetHeight(44)
      end})
    list.frame:SetPoint("TOPLEFT",532,-30)
    list.render=function(row,r)
      row.cols[1]:SetText(r.title.."\n"..dateText(r))
      row.cols[1]:SetTextColor(.94,.87,.74)
    end
    local entryTitle=UI.Text(book,BT.Font("GameFontNormalLarge"))
    entryTitle:SetPoint("TOPLEFT",23,-14);entryTitle:SetWidth(477);entryTitle:SetHeight(46)
    entryTitle:SetJustifyH("LEFT");entryTitle:SetWordWrap(true);manuscript(entryTitle,"title",21)
    local date=UI.Text(book,BT.Font("GameFontHighlightSmall"))
    date:SetPoint("TOPLEFT",24,-61);date:SetWidth(477);date:SetJustifyH("LEFT");manuscript(date,"italic",17)
    local story,viewport=UI.ScrollEditBox(book,482,276)
    viewport:SetPoint("TOPLEFT",23,-87)
    story:SetBackdrop(nil);story:SetTextInsets(2,3,0,0);manuscript(story,"italic",21)
    story:SetMaxLetters(6200)
    story:EnableMouse(true)
    -- Use a scroll edit box for controller scrolling/selection; never use
    -- edited contents as authoritative data. Reset any UI text edit.
    local art=BT.LoreArt.New(book)
    art:SetPoint("TOPLEFT",31,-85)
    local selected,latest,writing,reading,entry,page
    local prev,next
    local pageText=UI.Text(book,BT.Font("GameFontHighlightSmall"))
    pageText:SetPoint("TOP",0,-378);manuscript(pageText,"italic",16)
    -- Lightweight page sweep, not a simulated 3D paper mesh. The new
    -- entry is rendered immediately; the animation never delays trust updates.
    local sweep=CreateFrame("Frame",nil,book)
    sweep:SetPoint("TOPRIGHT");sweep:SetHeight(407);sweep:SetWidth(522)
    sweep:SetFrameLevel(book:GetFrameLevel()+15);sweep:EnableMouse(false);sweep:Hide()
    local sheet=sweep:CreateTexture(nil,"BACKGROUND")
    sheet:SetAllPoints();sheet:SetTexture(MEDIA.."journalPage")
    local curl=sweep:CreateTexture(nil,"OVERLAY")
    curl:SetPoint("TOPLEFT");curl:SetPoint("BOTTOMLEFT");curl:SetWidth(9)
    curl:SetColorTexture(.29,.17,.08,.37)
    local sweepTime
    local function stopSweep()
      sweepTime=nil;sweep:Hide()
    end
    local function animate(direction)
      if not win:IsShown() then return end
      sweep:ClearAllPoints();sweep:SetPoint(direction==-1 and "TOPLEFT" or "TOPRIGHT")
      curl:ClearAllPoints()
      curl:SetPoint(direction==-1 and "TOPRIGHT" or "TOPLEFT")
      curl:SetPoint(direction==-1 and "BOTTOMRIGHT" or "BOTTOMLEFT")
      sweepTime=0;sweep:SetWidth(522);sweep:SetAlpha(.92);sweep:Show()
    end
    local function drawPage()
      local illustrated=entry and ((entry.mapID or 0)>0 or #(entry.objectives or {})>0)
      page=illustrated and page==2 and 2 or 1
      pageText:SetText(entry and BT.Lf("lore_page",page,illustrated and 2 or 1) or "")
      viewport:SetShown(page==1);art:Clear()
      prev:SetShown(illustrated and true or false);next:SetShown(illustrated and true or false)
      if page==2 then art:ShowEntry(entry) end
    end
    local function turn(delta)
      if not entry or ((entry.mapID or 0)<=0 and #(entry.objectives or {})==0) then return end
      local target=math.max(1,math.min(2,(page or 1)+delta))
      if target~=page then page=target;drawPage();animate(delta) end
    end
    prev=UI.Button(book,115,22,"lore_story",function()turn(-1)end)
    prev:SetPoint("BOTTOMLEFT",22,8)
    next=UI.Button(book,145,22,"lore_illustrations",function()turn(1)end)
    next:SetPoint("BOTTOMRIGHT",-22,8)
    local function focusReading(on)
      reading=on;list.showSel=not on;list:Refresh()
      if on then UI.PadPoint(viewport,win) end
    end
    local function show(r,motion)
      local changed=r and r.id~=selected
      stopSweep()
      selected=r and r.id;entry=r;page=1
      entryTitle:SetText(r and r.title or "")
      date:SetText(r and dateText(r) or "")
      writing=true;story:SetText(r and r.story or "");writing=false
      story:ClearFocus()
      viewport:SetVerticalScroll(0);drawPage()
      if motion and changed then animate() end
    end
    story:HookScript("OnTextChanged",function(self)
      if writing then return end
      local target=""
      for _,r in ipairs(latest or {}) do if r.id==selected then target=r.story end end
      if self:GetText()~=target then writing=true;self:SetText(target);writing=false end
    end)
    story:HookScript("OnEditFocusGained",function(self) self:ClearFocus() end)
    list.onSelect=function(r) if r.id~=selected then show(r,true) end end
    list.onActivate=function(r) if r.id~=selected then show(r,true) end;focusReading(true) end
    list.onClick=function(r) if r.id~=selected then show(r,true) end;focusReading(false) end
    local paste,area=UI.ScrollEditBox(win.content,780,58)
    area:SetPoint("TOPLEFT",0,-445);paste:SetMaxLetters(D.MaxBytes*2+6)
    UI.Placeholder(paste,"lore_paste")
    local refresh
    local import=UI.Button(win.content,180,26,"lore_import",function()
      local raw=paste:GetText();paste:SetText("");paste:ClearFocus()
      local ok=D.ImportPasted(raw)
      BT.Print(ok and L.lore_accepted or L.lore_refused)
      if ok and BT.TrustSync then BT.TrustSync.AnnounceSoon() end
      refresh(true)
    end)
    import:SetPoint("TOPLEFT",0,-510)
    local last
    refresh=function(force)
      local v,why=D.View()
      local key=v and (v.grant..":"..v.revision) or tostring(why)
      status:SetText(v and BT.Lf("lore_verified",v.revision,v.grant) or L["lore_"..(why or "missing")] or L.lore_missing)
      if not force and key==last then return end
      last=key;latest=v and v.entries or {}
      list:SetData(latest,true)
      local found
      for i,r in ipairs(latest) do if r.id==selected then found=r;list.sel=i end end
      if not found then list.sel=1 end
      list:EnsureVisible();list:Refresh()
      show(found or latest[1])
    end
    win.ctx.onAction=function(action)
      if action=="BACK" then win:Hide()
      elseif action=="ALT" then import:Click()
      elseif action=="ALT2" then paste:SetFocus()
      elseif action=="PREV" then turn(-1)
      elseif action=="NEXT" then turn(1)
      elseif action=="LEFT" then focusReading(true)
      elseif action=="RIGHT" then focusReading(false)
      elseif reading and page==1 and action=="UP" then viewport:SetVerticalScroll(math.max(0,viewport:GetVerticalScroll()-40))
      elseif reading and page==1 and action=="DOWN" then viewport:SetVerticalScroll(math.min(viewport:GetVerticalScrollRange(),viewport:GetVerticalScroll()+40))
      elseif reading and page==2 and (action=="UP" or action=="DOWN") then return
      else list:HandleAction(action) end
    end
    win.hintFn=function() return L.lore_hint end
    win:HookScript("OnHide",function() paste:SetText("");paste:ClearFocus();story:ClearFocus();art:Clear();stopSweep() end)
    local elapsed=0
    win:SetScript("OnUpdate",function(_,dt)
      if sweepTime then
        sweepTime=sweepTime+dt
        local t=math.min(1,sweepTime/.28)
        if t>=1 then stopSweep()
        else sweep:SetWidth(math.max(1,522*(1-t*t)));sweep:SetAlpha(.92*(1-t)) end
      end
      elapsed=elapsed+dt;if elapsed>=3 then elapsed=0;refresh() end
    end)
    win.refreshLore=refresh
  end
  win.refreshLore(true);win:Show()
end

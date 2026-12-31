local ADDON,BT=...
local L,UI,D=BT.L,BT.UI,BT.Lore
local P={}
BT.LoreUI=P
local win, samples, website, diary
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
  if r.events then return r.subtitle end
  if r.month==0 then return BT.Lf("lore_year",r.year) end
  local month=L["lore_month_"..r.month]
  if r.day==0 then return BT.Lf("lore_month_year",month,r.year) end
  return BT.Lf("lore_full_date",r.day,month,r.year)
end
-- Local illustration hints from the same small catalogue as tools/lore_suggest.py.
-- Never modify the editorial record or infer an outcome from a mention.
local zones={
  {1440,"Ashenvale","Astranaar","Splintertree Post"},
  {1424,"Hillsbrad Foothills","Hillsbrad","Southshore","Tarren Mill"},
  {1429,"Elwynn Forest","Elwynn","Goldshire"},
  {1456,"Thunder Bluff"},
  {1413,"The Barrens","Barrens","Crossroads","Gold Road","Camp Taurajo"},
  {1420,"Tirisfal Glades","Tirisfal"},
  {1421,"Silverpine Forest","Silverpine"},
  {1434,"Stranglethorn Vale","Stranglethorn","Grom'gol","Gurubashi Arena"},
  {1436,"Westfall","Alexston Farmstead"},
  {1442,"Stonetalon Mountains","Stonetalon","Sun Rock Retreat"},
  {1432,"Loch Modan","Stonewrought Dam"},
  {1454,"Orgrimmar"},
  {1458,"Undercity"},
  {1453,"Stormwind"},
  {1437,"Wetlands"},
  {1417,"Arathi Highlands","Arathi"},
  {1411,"Durotar","Razor Hill","Sen'jin Village","Darkspear Strand","Echo Isles"},
  {1452,"Winterspring"}
}
-- Approximate Classic landmarks for framing, never claims of exact event coordinates.
local landmarks={
  {1413,"Crossroads",52,30},{1413,"Camp Taurajo",45,59},
  {1424,"Tarren Mill",60,19},{1424,"Southshore",50,56},
  {1440,"Astranaar",35,49},{1440,"Splintertree Post",74,61},
  {1429,"Goldshire",42,65},{1429,"Hogger",26,89},
  {1434,"Grom'gol",32,29},{1434,"Gurubashi Arena",31,48},
  {1436,"Alexston Farmstead",38,52},{1442,"Sun Rock Retreat",47,59},
  {1432,"Stonewrought Dam",48,13},{1411,"Razor Hill",52,43},
  {1411,"Sen'jin Village",56,74},{1411,"Darkspear Strand",55,79},
  {1411,"Echo Isles",66,82}
}
local function normalize(text) return text:gsub("’","'"):lower() end
local function focusFor(text,map,exclude)
  local source=normalize(text)
  local best,point
  for _,p in ipairs(landmarks) do
    if (not map or p[1]==map) and p[2]~=exclude then
      local start=source:find("%f[%a]"..p[2]:lower().."%f[%A]")
      if start and (not best or start<best) then
        local prefix=source:sub(1,start-1):gsub("the%s+$","")
        local dx=prefix:match("west of%s+$") and -4 or prefix:match("east of%s+$") and 4 or 0
        local dy=prefix:match("north of%s+$") and -4 or prefix:match("south of%s+$") and 4 or 0
        best=start
        point={mapID=p[1],label=p[2],x=(p[3]+dx)/100,y=(p[4]+dy)/100}
      end
    end
  end
  return point
end
function P.Context(r,text)
  local map,objects=r.mapID or 0,r.objectives or {}
  local point=focusFor(text,map>0 and map or nil)
  if point then
    if map==0 and #objects==0 and normalize(text):find("%f[%a]hogger%f[%A]") then
      objects={{displayID=384,label="Hogger"}}
    end
    return {mapID=point.mapID,focus=point,objectives=objects},true
  end
  if map>0 or #objects>0 then return r,false end
  local source=normalize(r.title.." "..text)
  local first
  for _,zone in ipairs(zones) do
    for i=2,#zone do
      local pos=source:find("%f[%a]"..zone[i]:lower().."%f[%A]")
      if pos and (not first or pos<first) then first,map=pos,zone[1] end
    end
  end
  if source:find("%f[%a]hogger%f[%A]") then objects={{displayID=384,label="Hogger"}} end
  return {mapID=map,objectives=objects},map>0 or #objects>0
end

-- Measure one leaf at a time. Keep byte offsets at UTF-8 boundaries.
function P.Leaf(text,start,fits)
  local lo,hi=start-1,#text
  local function boundary(i)
    while i>=start and (text:byte(i+1) or 0)>=128 and text:byte(i+1)<192 do i=i-1 end
    return i
  end
  while lo<hi do
    local mid=math.ceil((lo+hi)/2)
    if fits(text:sub(start,boundary(mid))) then lo=mid else hi=mid-1 end
  end
  local last=boundary(lo)
  if last<start then
    last=start
    while boundary(last)<start do last=last+1 end
  end
  if last<#text then
    local cut=text:sub(start,last):match(".*()%s")
    if cut and cut>1 then last=start+cut-1 end
  end
  return text:sub(start,last),last+1
end

function P.Open(showSamples)
  local personal=showSamples=="journal" and BT.Journal~=nil
  if not personal and not BT.ExperimentalVisible("deeds") then return end
  diary=personal
  samples = showSamples == true and BT.DeedsSamples ~= nil
  website=not diary and not samples and BT.WebDeeds~=nil
  if not win then
    local width=BT.Main.CampBookWidth()
    win=UI.Window(ADDON.."Deeds",width,600,"lore_title")
    local span=width-40
    local fold=math.floor(span*.41)
    local right=span-fold-10
    local column=right-42
    local function strip(parent,x,y,w,h,layer,r,g,b,a)
      local t=parent:CreateTexture(nil,layer)
      t:SetPoint("TOPLEFT",x,-y);t:SetSize(w,h);t:SetColorTexture(r,g,b,a or 1)
      return t
    end
    -- Leather boards, brass rules, stacked paper edges and a recessed gutter.
    local c=win.content
    strip(c,-5,-3,span+10,490,"BACKGROUND",.12,.055,.024)
    strip(c,-3,-1,span+6,486,"BACKGROUND",.67,.43,.18)
    strip(c,-2,0,span+4,484,"BACKGROUND",.25,.107,.047)
    for i=1,3 do
      strip(c,i*2,3+i*2,span-i*4,478-i*4,"BACKGROUND",.50+i*.065,.34+i*.06,.18+i*.04)
    end
    for _,x in ipairs({-4,span-14}) do
      for _,y in ipairs({-2,468}) do
        strip(c,x,y,18,18,"BORDER",.31,.15,.05)
        strip(c,x+2,y+2,14,14,"BORDER",.75,.53,.23)
        strip(c,x+6,y+6,6,6,"ARTWORK",.31,.15,.05)
      end
    end
    local status=UI.Text(win.content,BT.Font("GameFontHighlightSmall"))
    status:SetPoint("TOPLEFT",24,-53);status:SetWidth(fold-45);status:SetHeight(36)
    status:SetWordWrap(true);status:SetJustifyH("LEFT");manuscript(status,"italic",14)
    local indexPaper=c:CreateTexture(nil,"BORDER")
    indexPaper:SetPoint("TOPLEFT",9,-10);indexPaper:SetSize(fold-9,464)
    indexPaper:SetTexture(MEDIA.."journalPage");indexPaper:SetVertexColor(.96,.92,.84)
    local book=CreateFrame("Frame",nil,c)
    book:SetPoint("TOPLEFT",fold,-10);book:SetSize(right,464)
    local paper=book:CreateTexture(nil,"BACKGROUND")
    paper:SetAllPoints();paper:SetTexture(MEDIA.."journalPage")
    for i=0,10 do
      local alpha=.33*(1-i/11)^2
      strip(book,i*1.5,0,1.6,464,"BORDER",.17,.07,.025,alpha)
      strip(c,fold-(i+1)*1.5,10,1.6,464,"ARTWORK",.17,.07,.025,alpha)
    end
    local heading=UI.Text(c,BT.Font("GameFontNormalLarge"),"lore_title")
    heading:SetPoint("TOPLEFT",24,-25);heading:SetWidth(fold-45);heading:SetJustifyH("LEFT")
    manuscript(heading,"title",21)
    strip(c,24,90,fold-46,1,"ARTWORK",.38,.20,.08,.5)
    for i,color in ipairs({{.18,.32,.15},{.48,.10,.08},{.20,.17,.38}}) do
      strip(c,fold-118+22*i,462,15,26,"ARTWORK",unpack(color))
    end
    local list=UI.VList(win.content,{rows=7,rowH=44,width=fold-46,
      cols={{x=9,w=fold-78,font=BT.Font("GameFontHighlightSmall")}},
      persistentSelection=true,buildRow=function(row)
        row.bg:SetColorTexture(.36,.23,.14,.025)
        row.selTex:SetColorTexture(.50,.22,.16,.26)
        row.cols[1]:SetWordWrap(true);row.cols[1]:SetHeight(44)
      end})
    list.frame:SetPoint("TOPLEFT",23,-96)
    list.render=function(row,r)
      row.cols[1]:SetText(r.title.."\n"..dateText(r))
      row.cols[1]:SetTextColor(.31,.105,.065)
      row.cols[1]:SetShadowColor(0,0,0,0)
    end
    local selected,latest,reading,entry,page
    local leaves={}
    local prev,next
    -- Two fixed-size leaves keep ink and map tiles at their original scale.
    -- Only the outgoing viewport narrows. Reuse both leaves on rapid turns.
    local function makeLeaf(book)
      local entryTitle=UI.Text(book,BT.Font("GameFontNormalLarge"))
      entryTitle:SetPoint("TOPLEFT",23,-14);entryTitle:SetWidth(column);entryTitle:SetHeight(46)
      entryTitle:SetJustifyH("LEFT");entryTitle:SetWordWrap(true);manuscript(entryTitle,"title",18)
      local date=UI.Text(book,BT.Font("GameFontHighlightSmall"))
      date:SetPoint("TOPLEFT",24,-61);date:SetWidth(column);date:SetJustifyH("LEFT");manuscript(date,"italic",17)
      local story=UI.Text(book,BT.Font("GameFontHighlight"))
      story:SetPoint("TOPLEFT",24,-91);story:SetJustifyH("LEFT");story:SetWordWrap(true)
      story:SetNonSpaceWrap(true);manuscript(story,"italic",17)
      local art=BT.LoreArt.New(book)
      local second=BT.LoreArt.New(book)
      local caption=UI.Text(book,BT.Font("GameFontHighlightSmall"))
      caption:SetWidth(column);caption:SetWordWrap(true);caption:SetJustifyH("LEFT")
      caption:SetPoint("TOPLEFT",22,-243);manuscript(caption,"italic",14)
      local pageText=UI.Text(book,BT.Font("GameFontHighlightSmall"))
      pageText:SetPoint("TOP",0,-436);manuscript(pageText,"italic",16)
      local function clear()
        art:Clear();second:Clear()
      end
      local function paint()
        entryTitle:SetText(entry and entry.title or "")
        date:SetText(entry and dateText(entry) or "")
        art:Clear();second:Clear();caption:SetText("")
        local leaf=leaves[page]
        story:ClearAllPoints()
        story:SetPoint("TOPLEFT",22,leaf and leaf.art and -270 or -86)
        story:SetWidth(column);story:SetText(leaf and leaf.text or "")
        if leaf and leaf.art then
          local scale=math.min(1,column/(leaf.other and 650 or 320))
          art:ClearAllPoints();art:SetScale(scale)
          art:SetPoint(leaf.other and "TOPLEFT" or "TOP",book,leaf.other and "TOPLEFT" or "TOP",
            leaf.other and 22/scale or 0, -77/scale)
          art:ShowEntry(leaf.art,true)
          if leaf.other then
            second:ClearAllPoints();second:SetScale(scale)
            second:SetPoint("TOPRIGHT",book,"TOPRIGHT",-20/scale,-77/scale)
            second:ShowEntry(leaf.other,true)
          end
          local names={}
          for _,pic in ipairs({leaf.art,leaf.other}) do
            if pic.focus and pic.focus.label then names[#names+1]=pic.focus.label end
          end
          caption:SetText(diary and (leaf.art.place or "") or #names>0 and table.concat(names,"   ·   ") or
            (leaf.suggested or leaf.other) and L.deed_suggested or L.lore_illustrations)
        end
        pageText:SetText(entry and BT.Lf("lore_page",page,#leaves) or "")
      end
      return paint,clear,story
    end
    local paint,clear,story=makeLeaf(book)
    local function drawPage()
      paint()
      prev:SetShown(page>1);next:SetShown(page<#leaves)
    end
    local sweep=CreateFrame("Frame",nil,book)
    sweep:SetFrameLevel(book:GetFrameLevel()+15)
    sweep:SetHeight(464);sweep:SetWidth(right);sweep:EnableMouse(false)
    sweep:SetClipsChildren(true);sweep:Hide()
    local outgoing=CreateFrame("Frame",nil,sweep)
    outgoing:SetFrameLevel(sweep:GetFrameLevel()+1)
    outgoing:SetSize(right,464);outgoing:SetPoint("TOPLEFT",book,"TOPLEFT")
    local sheet=outgoing:CreateTexture(nil,"BACKGROUND")
    sheet:SetAllPoints();sheet:SetTexture(MEDIA.."journalPage")
    local paintOld,clearOld=makeLeaf(outgoing)
    local roll=CreateFrame("Frame",nil,book)
    roll:SetFrameLevel(sweep:GetFrameLevel()+20);roll:EnableMouse(false);roll:Hide()
    local bands={}
    for i=1,24 do
      local band=roll:CreateTexture(nil,"ARTWORK")
      band:SetTexture(MEDIA.."journalPage")
      local u=(i-.5)/24
      local light=.64+.36*math.sin(math.pi*u)^.65
      band:SetVertexColor(light,light*.97,light*.89)
      bands[i]=band
    end
    local shadows={}
    for i=1,12 do
      shadows[i]=strip(roll,0,0,1,464,"BACKGROUND",.16,.06,.015,.43*(1-(i-1)/12)^2)
    end
    local sweepTime
    local function stopSweep()
      if sweepTime then clearOld() end
      sweepTime=nil;sweep:Hide();roll:Hide()
    end
    local function animate(direction)
      stopSweep()
      if not win:IsShown() or not entry then return end
      paintOld()
      sweep.direction=direction or 1
      sweep:ClearAllPoints();sweep:SetPoint(sweep.direction==1 and "TOPLEFT" or "TOPRIGHT")
      sweepTime=0;sweep:SetWidth(right);sweep:Show()
    end
    local function advance(dt)
      sweepTime=sweepTime+dt
      local t=math.min(1,sweepTime/.48)
      if t>=1 then stopSweep();return end
      local progress=t*t*(3-2*t)
      local left=sweep.direction==1
      local visible=right*(1-progress)
      sweep:SetWidth(math.max(1,visible))
      local lift=math.sin(math.pi*progress)
      local width=math.min(visible,72*lift)
      if width<1 then roll:Hide();return end
      local edge=left and visible or right-visible
      roll:ClearAllPoints();roll:SetPoint("TOPLEFT",book,"TOPLEFT",left and edge-width or edge,0)
      roll:SetSize(width,464);roll:Show()
      for i,band in ipairs(bands) do
        local u,v=(i-1)/24,i/24
        local rise=lift*(4*u+6*math.sin(math.pi*u))
        band:ClearAllPoints()
        band:SetPoint("TOPLEFT",roll,"TOPLEFT",width*(left and u or 1-v),rise)
        band:SetSize(width/24+.35,464+rise*1.5)
        local a,b=math.asin(u)*.13,math.asin(v)*.13
        if left then band:SetTexCoord(1-a,1-b,0,1) else band:SetTexCoord(b,a,0,1) end
      end
      local step=math.min(26*lift,right-visible)/12
      for i,shade in ipairs(shadows) do
        shade:ClearAllPoints()
        shade:SetPoint("TOPLEFT",roll,"TOPLEFT",left and width+(i-1)*step or -i*step,0)
        shade:SetWidth(step+.2);shade:SetAlpha(lift)
      end
    end
    local function plan(r)
      leaves={}
      if not r then return end
      story:SetWidth(column)
      if r.events then
        -- Start a new illustrated passage on a change of location or a full page.
        local leaf
        for _,e in ipairs(r.events) do
          local line=BT.Journal.Line(e)
          local pic=e.mapID and {mapID=e.mapID,place=e.place,focus=e.x and {x=e.x,y=e.y}} or nil
          local part=leaf and leaf.text.."\n\n"..line or line
          story:SetText(part)
          if not leaf or e.mapID~=leaf.map or e.place~=leaf.place or story:GetStringHeight()>(pic and 149 or 332) then
            leaf={text=line,art=pic,map=e.mapID,place=e.place}
            leaves[#leaves+1]=leaf
          else leaf.text=part end
        end
        return
      end
      local at=1
      while at<=#r.story do
        local function measure(limit)
          return P.Leaf(r.story,at,function(part)
            story:SetText(part)
            local h=story:GetStringHeight()
            if type(h)=="number" and h>0 then return h<=limit end
            return #part<=math.floor(column/12)*math.floor(limit/20)
          end)
        end
        local text,after=measure(332)
        local pic,other,suggested
        -- Website leaves follow the passage. Signed artwork stays authoritative.
        local context=website and {title=at==1 and r.title or ""} or r
        pic,suggested=P.Context(context,text)
        if (pic.mapID or 0)>0 or #(pic.objectives or {})>0 then
          local short,stop=measure(149)
          local candidate,hint=P.Context(context,short)
          if (candidate.mapID or 0)>0 or #(candidate.objectives or {})>0 then
            pic,suggested,text,after=candidate,hint,short,stop
            if #(pic.objectives or {})==0 then
              local first
              for _,zone in ipairs(zones) do
                if zone[1]~=pic.mapID then
                  for i=2,#zone do
                    local pos=normalize(text):find("%f[%a]"..zone[i]:lower().."%f[%A]")
                    if pos and (not first or pos<first) then first,other=pos,{mapID=zone[1]} end
                  end
                end
              end
              local point=focusFor(text,nil,pic.focus and pic.focus.label)
              if point and pic.focus then other={mapID=point.mapID,focus=point} end
            end
          else pic=nil end
        else pic=nil end
        leaves[#leaves+1]={text=text,other=other,art=pic,suggested=suggested}
        at=after
      end
    end
    local function turn(delta)
      local target=math.max(1,math.min(#leaves,page+delta))
      if target~=page then animate(delta);page=target;drawPage() end
    end
    prev=UI.Button(book,110,22,"deed_prev",function()turn(-1)end)
    prev:SetPoint("BOTTOMLEFT",22,8)
    next=UI.Button(book,110,22,"deed_next",function()turn(1)end)
    next:SetPoint("BOTTOMRIGHT",-22,8)
    local function focusReading(on)
      reading=on;list.showSel=not on;list:Refresh()
      if on then UI.PadPoint(book,win) end
    end
    local function show(r,motion)
      local changed=r and r.id~=selected
      if motion and changed then animate(1) else stopSweep() end
      selected=r and r.id;entry=r;page=1
      plan(r)
      if diary then page=math.max(1,#leaves) end
      drawPage()
    end
    list.onSelect=function(r) if r.id~=selected then show(r,true) end end
    list.onActivate=function(r) if r.id~=selected then show(r,true) end;focusReading(true) end
    list.onClick=function(r) if r.id~=selected then show(r,true) end;focusReading(false) end
    local paste,area=UI.ScrollEditBox(win.content,fold-46,44)
    area:SetPoint("TOPLEFT",23,-408);paste:SetMaxLetters(D.MaxBytes*2+6)
    UI.Placeholder(paste,"lore_paste")
    local refresh,journal
    local import=UI.Button(win.content,180,26,"lore_import",function()
      if diary then BT.Journal.Toggle();refresh(true);return end
      if samples or website or not BT.ExperimentalVisible("deeds") or not BT.RealOfficerSelf() then return end
      local raw=paste:GetText();paste:SetText("");paste:ClearFocus()
      local ok=D.ImportPasted(raw)
      BT.Print(ok and L.lore_accepted or L.lore_refused)
      if ok and BT.TrustSync then BT.TrustSync.AnnounceSoon() end
      refresh(true)
    end)
    import:SetPoint("TOPLEFT",0,-493)
    local function toggleSamples()
      if diary then P.Open();return end
      if BT.WebDeeds then
        if website then website=false
        elseif samples then samples=false
        else website=true end
      else samples=not samples end
      paste:SetText("");paste:ClearFocus()
      refresh(true)
      win:UpdateHint()
    end
    local sampleButton=UI.Button(win.content,span-550,26,"lore_samples",toggleSamples)
    sampleButton:SetPoint("TOPRIGHT",0,-493)
    local drafts=UI.Button(win.content,156,26,"lore_drafts_title",function() if BT.LoreDraftsUI then BT.LoreDraftsUI.Open() end end)
    drafts:SetPoint("LEFT",import,"RIGHT",10,0)
    drafts:SetShown(not diary and BT.LoreDrafts and BT.LoreDrafts.CanCreate())
    local erase=UI.Button(win.content,156,26,"journal_clear",function()
      if diary then
        UI.Menu(L.journal_confirm,{
          {text=L.journal_cancel,onClick=function() end},
          {text=L.journal_clear,onClick=function() if diary then BT.Journal.Clear();refresh(true) end end},
        })
      end
    end)
    erase:SetPoint("LEFT",import,"RIGHT",10,0)
    local last
    refresh=function(force)
      local v,why
      if diary then
        if not force and last=="diary"..BT.Journal.revision then return end
        v=BT.Journal.View()
      elseif website then v=BT.WebDeeds elseif samples then v=BT.DeedsSamples else v,why=D.View() end
      local key=diary and "diary"..BT.Journal.revision or website and "web" or samples and "samples" or v and (v.grant..":"..v.revision) or tostring(why)
      win.title:SetText(diary and L.camp_journal or L.lore_title)
      heading:SetText(diary and L.camp_journal or L.lore_title)
      status:SetText(diary and (v.paused and L.journal_resume or L.journal_private) or website and L.lore_web or samples and L.lore_sample_status or v and BT.Lf("lore_verified",v.revision,v.grant)
        or L["lore_"..(why or "missing")] or L.lore_missing)
      local canImport=not diary and not samples and not website and BT.RealOfficerSelf()
      area:SetShown(canImport);import:SetShown(diary or canImport)
      erase:SetShown(diary)
      import:SetLabel(diary and (v.paused and L.journal_resume or L.journal_pause) or L.lore_import)
      journal:SetLabel(diary and L.journal_notes or L.camp_journal)
      drafts:SetShown(not diary and BT.LoreDrafts and BT.LoreDrafts.CanCreate())
      sampleButton:SetLabel(diary and L.lore_title or (website or samples) and L.lore_official or BT.WebDeeds and L.lore_web or L.lore_samples)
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
      elseif diary and action=="ALT2" then erase:Click()
      elseif diary and action=="ACCEPT" and reading then BT.Roleplay.Personal()
      elseif action=="PAGEUP" then journal:Click()
      elseif action=="MENU" then toggleSamples()
      elseif action=="ALT" then if not samples and not website then import:Click() end
      elseif action=="ALT2" then if not samples and not website and BT.RealOfficerSelf() then paste:SetFocus() end
      elseif action=="PREV" then turn(-1)
      elseif action=="NEXT" then turn(1)
      elseif action=="RIGHT" then focusReading(true)
      elseif action=="LEFT" then focusReading(false)
      elseif reading and action=="UP" then turn(-1)
      elseif reading and action=="DOWN" then turn(1)
      else list:HandleAction(action) end
    end
    win.hintFn=function() if diary then return L.journal_hint end;return ((samples or website or not BT.RealOfficerSelf()) and L.lore_sample_hint or L.lore_hint).."  "..L.lore_switch_hint end
    win:HookScript("OnHide",function() paste:SetText("");paste:ClearFocus();clear();stopSweep() end)
    local elapsed=0
    win:SetScript("OnUpdate",function(_,dt)
      if not diary and not BT.ExperimentalVisible("deeds") then win:Hide();return end
      if sweepTime then advance(dt) end
      elapsed=elapsed+dt;if elapsed>=3 then elapsed=0;refresh() end
    end)
    win:HookScript("OnShow",function(self)
      if BT.Main and BT.Main.PlaceCampBook then BT.Main.PlaceCampBook(self) end
      if self:IsShown() then drawPage() end
    end)
    journal=UI.Button(win.content,177,26,"camp_journal",function()
      if diary then BT.Roleplay.Personal() else BT.Roleplay.OpenJournal() end
    end)
    journal:SetPoint("TOPLEFT",357,-493)
    win.refreshLore=refresh
  end
  win.refreshLore(true);win:Show();win:UpdateHint()
end

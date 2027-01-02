local ADDON,BT=...
local L,UI,D=BT.L,BT.UI,BT.Lore
local P={}
BT.LoreUI=P
local win, samples, website, diary, library
local MEDIA="Interface\\AddOns\\"..ADDON.."\\Media\\deeds\\"
local fonts="Interface\\AddOns\\"..ADDON.."\\Media\\fonts\\"
local function manuscript(fs,kind,size)
  -- Optional local manuscript face. Measure and draw each passage with the same font.
  -- Keep the game font for scripts outside the manuscript's coverage.
  local locale=GetLocale and GetLocale() or "enUS"
  local localized=locale=="koKR" or locale=="zhCN" or locale=="zhTW" or locale=="ruRU"
  local function try(path)
    if not path or not fs.SetFont then return false end
    local ok,result=pcall(fs.SetFont,fs,path,size,"")
    return ok and result
  end
  if not localized then
    local journal=kind=="journal"
    local face=not BT.GameFonts() and BT.FontFiles[journal and "italic" or kind]
    if journal then size=size+2 end
    if kind=="journalTitle" then
      if not try(fonts.."Goodmountain\\Goodmountain-Regular.otf") then try("Fonts\\MORPHEUS.TTF") end
    elseif kind=="webBody" then
      if not try(fonts.."Caveat-Medium.ttf") then try(BT.FontFiles.body) end
    elseif kind=="webHand" then
      if not try(fonts.."HomemadeApple-Regular.ttf") then try(BT.FontFiles.italic) end
    elseif journal then
      if not try(fonts.."Caveat-Medium.ttf") and not try("Fonts\\SKURRI.TTF") then try(face) end
    elseif not try(face) then
      try("Fonts\\SKURRI.TTF")
    end
  end
  fs:SetTextColor(.23,.13,.075)
  if fs.SetShadowColor then fs:SetShadowColor(0,0,0,0) end
end
-- Settings > General "Dates in the text" (off by default): dates written in
-- chronicle prose follow the page date's style. Display only; the record is
-- unchanged. The chronicle is written in English.
local MONTHS={January=1,February=2,March=3,April=4,May=5,June=6,July=7,August=8,
  September=9,October=10,November=11,December=12}
local MOONS={"First","Second","Third","Fourth","Fifth","Sixth","Seventh","Eighth","Ninth","Tenth","Eleventh","Twelfth"}
local function nth(d)
  d=tonumber(d) or 0
  local teen=d%100>=11 and d%100<=13
  return d..(not teen and ({"st","nd","rd"})[d%10] or "th")
end
function P.TextDates(text,moon)
  if type(text)~="string" then return text end
  text=text:gsub("Year (%d+)","Year %1 ADP"):gsub(" ADP ADP"," ADP"):gsub(" ADP BDP"," BDP")
  if not moon then return text end
  return (text:gsub("()(%u%l+) (%d%d?)(%f[%D])",function(at,month,day)
    local i=MONTHS[month]
    if not i then return nil end
    local before=text:sub(math.max(1,at-2),at-1)
    local article=(at==1 or before:match("[%.!?]%s$") or before:match("\n$")) and "The" or "the"
    return ("%s %s day of the %s Moon"):format(article,nth(day),MOONS[i])
  end))
end
-- styled: the date at the top of a page, in the style chosen in Settings >
-- General ("19th day of the Twelfth Moon"). Lists keep "December 19th".
local function dateText(r,styled)
  if r.events or r.at then return r.subtitle end
  local moon=styled and BT.db and BT.db.loreDates=="moon"
  local year=BT.LoreYear and BT.LoreYear(r.year) or tostring(r.year)
  if r.month==0 then return BT.Lf("lore_year",year) end
  local month=L["lore_month_"..r.month]
  if r.day==0 then
    local moonName=moon and L["lore_moon_"..r.month]
    local text=BT.Lf("lore_month_year",moonName and BT.Lf("lore_moon_month",moonName) or month,year)
    return (text:gsub("^%l",string.upper))             -- "The Ninth Moon" opens the line
  end
  return BT.Lf("lore_full_date",BT.DayMonth and BT.DayMonth(r.day,month,r.month,moon) or (r.day.." "..month),year)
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

-- Only illustrate a journey when its destination occurs on this leaf.
-- A short look-back lets a sentence or march cross a page boundary.
function P.March(before,text)
  local prefix=normalize(before:sub(-360))
  local source=prefix..normalize(text)
  local hits={}
  for _,p in ipairs(landmarks) do
    local key="%f[%a]"..p[2]:lower().."%f[%A]"
    for a,b in source:gmatch("()"..key.."()") do
      hits[#hits+1]={start=a,stop=b,mapID=p[1],label=p[2],x=p[3]/100,y=p[4]/100}
    end
  end
  table.sort(hits,function(a,b)return a.start<b.start end)
  local first,last
  for i=2,#hits do
    local a,b=hits[i-1],hits[i]
    if b.start>#prefix and a.mapID==b.mapID and a.label~=b.label and b.start-a.stop<360 then
      local between=source:sub(a.stop,b.start-1)
      local tail=between:sub(-85):gsub(" the%s+$"," ")
      if (tail:match("towards?%s+$") or tail:match("%f[%a]to%s+$") or tail:match("march%a* on%s+$")
          or tail:match("into%s+$") or tail:match("hunt%a* down%s+$"))
        and not tail:find("%f[%a]not%f[%A]") and not tail:find("%f[%a]never%f[%A]") then
        first,last=a,b
        if b.label=="Hogger" then break end
      end
    end
  end
  if not first then return end
  local route={first,last}
  return {mapID=first.mapID,focus={label=first.label.." - "..last.label},route=route,
    objectives=last.label=="Hogger" and {{displayID=384,label="Hogger"}} or {}}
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

-- Redraw an open book after a display setting changes (date style).
function P.Refresh()
  if win and win:IsShown() and win.refreshLore then win.refreshLore(true) end
end

function P.Open(showSamples)
  local personal=showSamples=="journal" and BT.Journal~=nil
  if not personal and not BT.ExperimentalVisible("deeds") then return end
  library=showSamples=="library"
  diary=personal
  samples = showSamples == true and BT.DeedsSamples ~= nil
  website=not library and not diary and not samples and BT.WebDeeds~=nil
  if not win then
    local width=BT.Main.CampBookWidth()
    win=UI.Window(ADDON.."Deeds",width,600,"lore_title")
    local span=width-40
    local fold=math.floor(span*.41)
    local right=span-fold-10
    local column=right-54 -- text keeps clear of the binding curve
    local function strip(parent,x,y,w,h,layer,r,g,b,a)
      local t=parent:CreateTexture(nil,layer)
      t:SetPoint("TOPLEFT",x,-y);t:SetSize(w,h);t:SetColorTexture(r,g,b,a or 1)
      return t
    end
    -- Leather boards, brass rules, stacked paper edges and a recessed gutter.
    local c=win.content
    -- Two separate boards leave the rounded binding visible in the gap.
    local function board(x,w)
      strip(c,x,-6,w,496,"BACKGROUND",.085,.026,.021)
      strip(c,x+1,-5,w-2,494,"BACKGROUND",.36,.073,.086)
      strip(c,x+3,-3,w-6,490,"BACKGROUND",.21,.037,.049)
      for _,y in ipairs({-4,485}) do
        strip(c,x+2,y,w-4,3,"BORDER",.43,.23,.08)
        strip(c,x+2,y,w-4,1,"BORDER",.94,.74,.39)
        strip(c,x+6,y== -4 and 5 or 478,w-12,1,"BORDER",.69,.44,.18)
      end
      for _,edge in ipairs({x+3,x+w-5}) do
        strip(c,edge,-3,2,490,"BORDER",.55,.32,.11)
        strip(c,edge,-3,1,490,"BORDER",.99,.81,.47)
      end
    end
    board(-7,fold-15)
    board(fold+22,span-fold-15)
    for i=0,15 do
      local d=math.abs(i-7.5)/7.5
      local y=math.floor(7*(1-d*d))
      strip(c,fold-24+i*3,y-5,3,494-y*2,"BACKGROUND",.16+.16*d,.029+.027*d,.035+.026*d)
      for _,edge in ipairs({y-5,488-y}) do
        strip(c,fold-24+i*3,edge,3,1,"BORDER",.55,.31,.14)
      end
    end
    for _,x in ipairs({-7,span-17}) do
      for _,y in ipairs({-6,467}) do
        local outer=x<0 and x or x+18
        local rim=y<0 and y or y+17
        strip(c,x,rim,24,6,"BORDER",.60,.38,.14)
        strip(c,outer,y,6,23,"BORDER",.76,.54,.23)
        strip(c,x,rim+1,24,1,"ARTWORK",1,.88,.58)
        strip(c,outer+1,y,1,23,"ARTWORK",1,.84,.48)
        strip(c,outer+1,rim+1,4,4,"ARTWORK",.22,.11,.035)
        strip(c,outer+2,rim+2,2,2,"OVERLAY",1,.92,.63)
      end
    end
    -- Receding page edges on both sides, inside the leather cover.
    for i=0,3 do
      local inset=3+i*1.8
      for _,x in ipairs({inset,span-inset-2}) do
        strip(c,x,15-i,2,454+i*2,"BORDER",.48,.30,.15)
        strip(c,x,15-i,1,454+i*2,"BORDER",.97,.83,.56)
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
    -- The stationary spine sits above both leaves and the turning edge.
    local spine=CreateFrame("Frame",nil,book)
    spine:SetAllPoints(book);spine:EnableMouse(false)
    spine:SetFrameLevel(book:GetFrameLevel()+38)
    for i=0,19 do
      local alpha=.54*(1-i/20)^2
      strip(spine,i*1.5,0,1.6,464,"BORDER",.17,.07,.025,alpha)
      strip(c,fold-(i+1)*1.5,10,1.6,464,"ARTWORK",.17,.07,.025,alpha)
    end
    -- Curve both edges of the paper toward the binding.
    for i=0,15 do
      local t=1-i/16
      local depth=1+7*t*t
      for _,side in ipairs({-1,1}) do
        local parent=side<0 and c or spine
        local x=side<0 and fold-(i+1)*3 or i*3
        local y=side<0 and 10 or 0
        strip(parent,x,y,3,depth,"ARTWORK",.205,.052,.046)
        strip(parent,x,y+464-depth,3,depth,"ARTWORK",.205,.052,.046)
        strip(parent,x,y+depth,3,1,"ARTWORK",1,.85,.56,.72)
        strip(parent,x,y+463-depth,3,1,"ARTWORK",.48,.29,.12,.85)
        strip(parent,x,y+depth+1,3,462-2*depth,"BORDER",1,.91,.63,.12*math.sin(t*math.pi))
      end
    end
    strip(spine,0,8,1,448,"ARTWORK",.18,.065,.024,.8)
    strip(spine,1,8,1,448,"ARTWORK",1,.81,.55,.42)
    for i=0,3 do
      local x=book:GetWidth()-2-i*2
      strip(book,x,3+i,1,458-i*2,"ARTWORK",.29,.16,.07,.68)
      strip(book,x-1,3+i,1,458-i*2,"ARTWORK",1,.92,.72,.9)
    end
    local heading=UI.Text(c,BT.Font("GameFontNormalLarge"),"lore_title")
    heading:SetPoint("TOPLEFT",24,-25);heading:SetWidth(fold-45);heading:SetJustifyH("LEFT")
    manuscript(heading,"title",21)
    strip(c,24,90,fold-46,1,"ARTWORK",.38,.20,.08,.5)
    -- Bookmarks stay attached to the left leaf when the right one turns.
    local ribbons={}
    local labels={"lore_diary","lore_company","lore_found"}
    local modes={"journal",false,"library"}
    -- Muted silk, grouped near the spine and tucked under the page edge.
    local colors={{.30,.55,.33},{.62,.21,.16},{.29,.42,.66}}
    local marks={"markBook",false,"markScroll"}
    -- Short cut, half way while hovered, the full length once chosen.
    local SHORT,HOVER,LONG,WIDE=30,38,46,28
    local function cut(tex,long)
      local left,right,top,bottom=0,45/128,0,50/64
      if long then left,right,top,bottom=64/128,125/128,0,49/64 end
      tex:SetTexCoord(left,bottom,right,bottom,left,top,right,top)
    end
    local function stretch(b,dt)
      local goal=b.chosen and LONG or b.hover and HOVER or SHORT
      local h=b.length+(goal-b.length)*math.min(1,(dt or 1)*12)
      if math.abs(goal-h)<.5 then h=goal;b:SetScript("OnUpdate",nil) end
      b.length=h
      cut(b.tabArt,h>HOVER+.5)
      b.ribbon:SetSize(WIDE,h)
    end
    local function animate(b) b:SetScript("OnUpdate",stretch) end
    for i,color in ipairs(colors) do
      local b=CreateFrame("Button",nil,c)
      b:SetPoint("TOPLEFT",fold-160+(i-1)*36,-472);b:SetSize(34,LONG+4)
      local ribbon=CreateFrame("Frame",nil,b)
      ribbon:SetPoint("TOP");ribbon:SetSize(WIDE,SHORT);ribbon:EnableMouse(false)
      b.ribbon,b.length=ribbon,SHORT
      local tab=ribbon:CreateTexture(nil,"ARTWORK")
      tab:SetAllPoints()
      tab:SetTexture(MEDIA.."echoRibbons")
      tab:SetDesaturated(true)
      tab:SetVertexColor(unpack(color))
      b.tabArt=tab
      -- A white mark on the silk that travels down with its tip.
      local mark=ribbon:CreateTexture(nil,"OVERLAY")
      mark:SetSize(17,17);mark:SetPoint("BOTTOM",0,9);mark:SetAlpha(.9)
      b.mark=mark
      if marks[i] then mark:SetTexture(MEDIA..marks[i]) end
      -- The page casts a thin shadow where the silk disappears under it.
      local tuck=ribbon:CreateTexture(nil,"OVERLAY")
      tuck:SetPoint("TOPLEFT");tuck:SetPoint("TOPRIGHT");tuck:SetHeight(3)
      tuck:SetColorTexture(.16,.07,.03,.45)
      local label=labels[i]
      b:SetScript("OnEnter",function(self)
        self.hover=true;animate(self)
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText(L[label])
        GameTooltip:Show()
      end)
      b:SetScript("OnLeave",function(self) self.hover=nil;animate(self);GameTooltip:Hide() end)
      local mode=modes[i]
      b:SetScript("OnClick",function() if not b.chosen then P.Open(mode) end end)
      b.animate=animate
      ribbons[i]=b
    end
    -- The Company's kraken, in white, for every guild of the Company.
    local function companyMark()
      local m=ribbons[2].mark
      m:SetTexture(MEDIA.."markKraken");m:SetDesaturated(false);m:SetBlendMode("BLEND");m:SetTexCoord(0,1,0,1)
    end
    -- A legend beside the ribbons, on the leather, with small bookmarks.
    local legend={}
    local keyNames={"lore_key_diary","lore_key_company","lore_key_echoes"}
    for i=1,3 do
      local key=CreateFrame("Frame",nil,c)
      key:SetSize(8,11)
      local swatch=key:CreateTexture(nil,"ARTWORK")
      swatch:SetAllPoints();swatch:SetTexture(MEDIA.."echoRibbons")
      swatch:SetDesaturated(true);swatch:SetVertexColor(unpack(colors[i]));cut(swatch,false)
      local name=UI.Text(key,BT.Font("GameFontHighlightSmall"),keyNames[i])
      name:SetPoint("LEFT",key,"RIGHT",4,0)
      -- From the left edge of the leather, so the first name never leaves the window.
      if i==1 then key:SetPoint("TOPLEFT",c,"TOPLEFT",24,-522)
      else key:SetPoint("LEFT",legend[i-1].name,"RIGHT",12,0) end
      key.name=name
      legend[i]=key
    end
    local list=UI.VList(win.content,{rows=7,rowH=44,width=fold-46,
      cols={{x=9,w=fold-78,font=BT.Font("GameFontHighlightSmall")}},
      persistentSelection=true,buildRow=function(row)
        row.bg:SetColorTexture(.36,.23,.14,.025)
        row.selTex:SetColorTexture(.50,.22,.16,.26)
        row.cols[1]:SetWordWrap(true);row.cols[1]:SetHeight(44)
        row.rule=row:CreateTexture(nil,"ARTWORK")
        row.rule:SetPoint("TOPLEFT",6,-10);row.rule:SetPoint("TOPRIGHT",-6,-10)
        row.rule:SetHeight(1);row.rule:SetColorTexture(.38,.20,.08,.5)
        -- A section heading has its own label, so recycled rows keep their font.
        row.heading=UI.Text(row,BT.Font("GameFontNormal"))
        row.heading:SetPoint("TOPLEFT",9,-18);manuscript(row.heading,"title",15)
        row.heading:SetTextColor(.31,.105,.065);row.heading:SetShadowColor(0,0,0,0)
      end})
    list.frame:SetPoint("TOPLEFT",23,-96)
    list.render=function(row,r)
      row.rule:SetShown(r.header==true)
      row.heading:SetText(r.header and r.title or "")
      row.cols[1]:SetText(r.header and "" or (r.title.."\n"..dateText(r)))
      row.cols[1]:SetTextColor(.31,.105,.065)
      row.cols[1]:SetShadowColor(0,0,0,0)
    end
    local selected,latest,reading,entry,page
    local mapIndex=1
    local leaves={}
    local prev,next
    local summary=UI.Text(c,BT.Font("GameFontHighlight"))
    summary:SetPoint("TOPLEFT",27,-280);summary:SetSize(fold-58,164)
    summary:SetJustifyH("LEFT");summary:SetJustifyV("TOP");summary:SetWordWrap(true)
    manuscript(summary,"journal",16)
    local zoom=BT.LoreArt.TravelMap(c)
    zoom:SetFrameLevel(book:GetFrameLevel()+55)
    zoom:SetPoint("CENTER",c,"TOPLEFT",span/2,-240);zoom:Hide()
    local folds=CreateFrame("Frame",nil,zoom)
    folds:SetAllPoints();folds:SetFrameLevel(zoom:GetFrameLevel()+4);folds:EnableMouse(false)
    local mapW,mapH=math.min(span-84,588),388
    local creases={}
    local function crease(x,r,g,b,a)
      local t=strip(folds,0,0,2,mapH+70,"ARTWORK",r,g,b,a)
      t:ClearAllPoints();t:SetPoint("CENTER",folds,"CENTER",x,8+x*.018)
      if t.SetRotation then t:SetRotation(.018) end
      creases[#creases+1]=t
    end
    for i=1,3 do
      local x=(mapW+48)*(i/4-.5)
      local side=i==2 and 1 or -1
      for j=0,10 do
        local a=(1-j/11)^2
        crease(x+side*j*2,.21,.10,.04,.18*a)
        crease(x-side*(j+1)*2,1,.93,.72,.14*a)
      end
    end
    local placeLabel=UI.Text(folds,BT.Font("GameFontNormalLarge"))
    manuscript(placeLabel,"journalTitle",21);placeLabel:SetJustifyH("LEFT")
    placeLabel:SetPoint("BOTTOMLEFT",folds,"TOPLEFT",0,8);placeLabel:SetWidth(mapW)
    local floorLabel=UI.Text(folds,BT.Font("GameFontHighlight"))
    manuscript(floorLabel,"journal",14)
    floorLabel:SetPoint("TOP",folds,"BOTTOM",0,-6);floorLabel:SetWidth(mapW)
    local flaps={}
    for i=1,2 do
      local flap=folds:CreateTexture(nil,"OVERLAY",nil,6)
      flap:SetTexture(MEDIA.."journalPage")
      flap:SetHeight(mapH+72);flap:SetPoint(i==1 and "LEFT" or "RIGHT",i==1 and -24 or 24,8)
      flaps[i]=flap
    end
    local enlarged,source
    local progress,direction,x0,y0,scale0=0,1,0,0,.5
    local function putAway()
      zoom:SetScript("OnUpdate",nil)
      if source then
        source:SetAlpha(1);source:EnableMouse(true)
        source=nil
      end
      zoom:Hide()
      enlarged=nil
    end
    local function animateMap(self,dt)
      progress=math.min(1,math.max(0,progress+direction*dt/.36))
      local u=progress*progress*(3-2*progress)
      local scale=scale0+(1-scale0)*u
      local x=x0+(span/2-x0)*u
      local y=y0+(-248-y0)*u+math.sin(math.pi*u)*22
      self:SetScale(scale)
      self:ClearAllPoints();self:SetPoint("CENTER",c,"TOPLEFT",x/scale,y/scale)
      self:SetAlpha(.92+.08*u)
      for i,flap in ipairs(flaps) do
        local left=1-math.min(1,u*(i==1 and 1.16 or 1))
        flap:SetShown(left>0)
        if left>0 then
          flap:SetWidth((mapW+48)*.32*left^1.4)
          local light=.7+.27*math.abs(math.cos(left*math.pi))
          flap:SetVertexColor(light,light*.96,light*.87)
        end
      end
      for _,t in ipairs(creases) do t:SetAlpha(1-.52*u) end
      if direction<0 and progress<=0 then putAway()
      elseif direction>0 and progress>=1 then self:SetScript("OnUpdate",nil) end
    end
    local function foldMap()
      if not source or progress<=0 then putAway();return end
      direction=-1
      zoom:SetScript("OnUpdate",animateMap)
    end
    zoom:SetScript("OnClick",foldMap)
    local function enlarge(p,floor,from)
      if not p or not p.mapID then return end
      if not floor then
        if zoom:IsShown() then putAway() end
        source=from
        progress,direction,x0,y0,scale0=0,1,span/2,-248,.5
        if source then
          local x,y=source:GetCenter()
          local left,top=c:GetLeft(),c:GetTop()
          local ratio=source:GetEffectiveScale()/c:GetEffectiveScale()
          if x and y and left and top then x0,y0=x*ratio-left,y*ratio-top end
          scale0=math.min(.94,ratio*math.min((source:GetWidth()+14)/(mapW+48),(source:GetHeight()+14)/(mapH+72)))
          source:SetAlpha(0);source:EnableMouse(false)
        end
      end
      enlarged=p
      zoom:Draw(p,mapW,mapH,true,floor)
      local info=zoom.floor
      local e=p.events[1] or {}
      local area=p.mapID>0 and BT.U(C_Map and C_Map.GetMapInfo,p.mapID)
      local name=e.instance or (area and area.name) or e.place or ""
      placeLabel:SetText(name)
      floorLabel:SetText(info and (info.title.."     ‹  "..info.index.." / "..info.total.."  ›")
        or (e.place~=name and e.place or ""))
      zoom:Show()
      if floor then progress,direction=1,1 end
      animateMap(zoom,0)
      if not floor then zoom:SetScript("OnUpdate",animateMap) end
    end
    local function changeFloor(dir)
      local f=zoom.floor
      if direction>0 and f and f.total>1 then enlarge(enlarged,(f.index-1+dir)%f.total+1) end
    end
    zoom:EnableMouseWheel(true)
    zoom:SetScript("OnMouseWheel",function(_,delta) changeFloor(delta>0 and -1 or 1) end)
    local measure=UI.Text(book,BT.Font("GameFontHighlightSmall"))
    manuscript(measure,"journal",14);measure:SetWordWrap(true);measure:SetNonSpaceWrap(true)
    measure:SetPoint("TOPLEFT");measure:SetAlpha(0)
    -- Two fixed-size leaves keep ink and map tiles at their original scale.
    -- Only the outgoing viewport narrows. Reuse both leaves on rapid turns.
    local function makeLeaf(book)
      local entryTitle=UI.Text(book,BT.Font("GameFontNormalLarge"))
      entryTitle:SetPoint("TOPLEFT",35,-14);entryTitle:SetWidth(column);entryTitle:SetHeight(46)
      local flourish=book:CreateTexture(nil,"ARTWORK")
      flourish:SetTexture("Interface\\AddOns\\Blacktide\\Media\\deeds\\archaeologyparts")
      flourish:SetTexCoord(4/512,51/512,146/256,176/256)
      local endFlourish=book:CreateTexture(nil,"ARTWORK")
      endFlourish:SetTexture(flourish:GetTexture())
      endFlourish:SetTexCoord(51/512,4/512,146/256,176/256)
      endFlourish:SetSize(38,24)
      flourish:SetSize(38,24)
      flourish:SetPoint("RIGHT",entryTitle,"TOPLEFT",-2,-10)
      entryTitle:SetJustifyH("LEFT");entryTitle:SetWordWrap(true);manuscript(entryTitle,"title",18)
      local date=UI.Text(book,BT.Font("GameFontHighlightSmall"))
      date:SetPoint("TOPLEFT",36,-61);date:SetWidth(column);date:SetJustifyH("LEFT");manuscript(date,"italic",17)
      local story=UI.Text(book,BT.Font("GameFontHighlight"))
      story:SetPoint("TOPLEFT",36,-91);story:SetJustifyH("LEFT");story:SetWordWrap(true)
      story:SetNonSpaceWrap(true);manuscript(story,"italic",17)
      local lead=UI.Text(book,BT.Font("GameFontHighlight"))
      lead:SetJustifyH("LEFT");lead:SetJustifyV("TOP")
      lead:SetWordWrap(true);lead:SetNonSpaceWrap(true)
      story:SetJustifyV("TOP")
      local art=BT.LoreArt.New(book)
      local second=BT.LoreArt.New(book)
      local caption=UI.Text(book,BT.Font("GameFontHighlightSmall"))
      caption:SetWidth(column);caption:SetWordWrap(true);caption:SetJustifyH("LEFT")
      caption:SetPoint("TOPLEFT",34,-243);manuscript(caption,"italic",14)
      local pageText=UI.Text(book,BT.Font("GameFontHighlightSmall"))
      pageText:SetPoint("TOP",0,-436);manuscript(pageText,"italic",16)
      local signature=UI.Text(book,BT.Font("GameFontHighlightSmall"))
      -- Leave a blank seal-sized margin. Authorship does not imply verification.
      signature:SetPoint("BOTTOMRIGHT",-84,65);signature:SetWidth(column-70)
      local rank=UI.Text(book,BT.Font("GameFontHighlightSmall"))
      rank:SetPoint("BOTTOMRIGHT",-84,43);rank:SetWidth(column-70)
      rank:SetJustifyH("RIGHT");manuscript(rank,"italic",15)
      signature:SetJustifyH("RIGHT");manuscript(signature,"webHand",14)
      local function style()
        manuscript(entryTitle,diary and "journalTitle" or "title",diary and 20 or 18)
        manuscript(date,"italic",website and 16 or 17)
        date:SetJustifyH(website and "RIGHT" or "LEFT")
        manuscript(story,website and "webBody" or "italic",website and 20 or 17)
        manuscript(lead,website and "webBody" or "italic",website and 20 or 17)
        manuscript(pageText,website and "webBody" or "italic",16)
      end
      local panels={}
      local function clear()
        art:Clear();second:Clear()
        for _,panel in ipairs(panels) do panel:Clear() end
      end
      local function paint()
        -- The signature always closes the last page at its foot: the chronicle's
        -- scribe, or whoever left the Echo.
        local last=entry and page==#leaves
        local signed=last and (website or library)
        signature:SetText(signed and (website and "Hack Hellfury" or entry.subtitle or "") or "")
        rank:SetText(last and website and "Scribe of Blacktide" or "")
        flourish:SetShown(website and entry~=nil)
        entryTitle:SetText(entry and entry.title or "")
        endFlourish:SetShown(website and entry~=nil)
        entryTitle:ClearAllPoints()
        entryTitle:SetJustifyH(website and "CENTER" or "LEFT")
        entryTitle:SetWidth(website and column-90 or column)
        -- A title that wraps is balanced: the narrowest width that keeps the
        -- same number of lines, so both lines are about as long.
        if website then
          local full=column-90
          entryTitle:SetHeight(0)                           -- measure freely; restored below
          local tall=tonumber(entryTitle:GetStringHeight()) or 0
          local line=tonumber(entryTitle.GetLineHeight and entryTitle:GetLineHeight() or nil) or 20
          if tall>line*1.5 then
            local lo,hi=math.floor(full*.45),full
            for _=1,9 do
              local mid=math.floor((lo+hi)/2)
              entryTitle:SetWidth(mid)
              if (tonumber(entryTitle:GetStringHeight()) or 0)>tall+1 then lo=mid+1 else hi=mid end
            end
            entryTitle:SetWidth(hi)
          end
          entryTitle:SetHeight(46)
        end
        -- A wrapped title is only as wide as its longest line, not the box.
        local inked=entryTitle.GetWrappedWidth and entryTitle:GetWrappedWidth() or entryTitle:GetStringWidth()
        local span=website and math.min(column-90,math.ceil(tonumber(inked) or 0)+4) or column
        entryTitle:SetWidth(math.max(1,span))
        entryTitle:SetPoint("TOPLEFT",35+(column-span)/2,-14)
        flourish:ClearAllPoints()
        flourish:SetPoint("RIGHT",entryTitle,"LEFT",-5,0)
        endFlourish:ClearAllPoints()
        endFlourish:SetPoint("LEFT",entryTitle,"RIGHT",5,0)
        date:SetText(entry and not library and dateText(entry,true) or "")
        clear();caption:SetText("");lead:SetText("")
        local leaf=leaves[page]
        pageText:SetText(entry and BT.Lf("lore_page",page,#leaves) or "")
        if leaf and leaf.panels then
          story:SetText("");date:SetText("")
          local split=#leaf.panels==2
          for i,p in ipairs(leaf.panels) do
            panels[i]=panels[i] or BT.LoreArt.TravelPanel(book,manuscript,enlarge)
            local panel=panels[i]
            panel:ClearAllPoints();panel:SetPoint("TOPLEFT",35,i==1 and -54 or -248)
            panel:Draw(p,column,split and 172 or 365,(page+i)%2==1)
          end
          return
        end
        story:ClearAllPoints()
        local top=leaf and leaf.top or 86
        story:SetPoint("TOPLEFT",34,-top)
        story:SetHeight((leaf and leaf.bottom or 416)-top)
        if leaf and leaf.lead then
          lead:ClearAllPoints()
          lead:SetPoint("TOPLEFT",34+leaf.art.sheet.width+16,-86)
          lead:SetSize(leaf.sideWidth,158)
          lead:SetText(leaf.lead)
        end
        story:SetWidth(column);story:SetText(leaf and leaf.text or "")
        if leaf and leaf.art then
          local scale=leaf.art.sheet and 1 or math.min(1,column/(leaf.other and 650 or 320))
          local anchor=(leaf.art.sheet or leaf.other) and "TOPLEFT" or "TOP"
          local top=leaf.art.sheet and -80 or -77/scale
          art:ClearAllPoints();art:SetScale(scale)
          art:SetPoint(anchor,book,anchor,anchor=="TOPLEFT" and 34/scale or 0,top)
          art:ShowEntry(leaf.art,true,enlarge)
          if leaf.other then
            second:ClearAllPoints();second:SetScale(scale)
            second:SetPoint("TOPRIGHT",book,"TOPRIGHT",-20/scale,top)
            second:ShowEntry(leaf.other,true,enlarge)
          end
          caption:ClearAllPoints()
          caption:SetPoint("TOPLEFT",34,-238)
          caption:SetHeight(20);caption:SetWordWrap(false)
          caption:SetText(leaf.caption or "")
        end
      end
      story.sidePassage=lead
      local function maps(i)
        local leaf=leaves[page]
        local holder
        if leaf and leaf.panels then holder=panels[i]
        else holder=i==1 and art or second end
        local map=holder and holder.pageMap
        if type(map)=="table" and map:IsShown() and holder:IsShown() then return map end
      end
      return paint,clear,story,style,maps
    end
    local paint,clear,story,style,maps=makeLeaf(book)
    local function focusMap()
      local gp=BT.GamePad
      local active=reading and not zoom:IsShown() and win:IsShown() and gp and gp.UIActive() and gp.HasFocus(win)
      for i=1,2 do
        local m=maps(i)
        if m then m:SetMapFocus(active and mapIndex==i) end
      end
      if reading and win.padTarget then UI.PadPoint(nil,win) end
    end
    UI.padWatchers[#UI.padWatchers+1]=focusMap
    zoom:HookScript("OnShow",focusMap)
    zoom:HookScript("OnHide",focusMap)
    local function drawPage()
      paint()
      mapIndex=maps(1) and 1 or maps(2) and 2 or 1
      focusMap()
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
    local paintOld,clearOld,_,styleOld=makeLeaf(outgoing)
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
        local distance=left and edge-width+width*u or edge+width*(1-v)
        local rise=lift*(4*u+6*math.sin(math.pi*u))*math.min(1,distance/50)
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
      if BT.db and BT.db.loreTextDates and not r.events and not library and type(r.story)=="string" then
        r=setmetatable({story=P.TextDates(r.story,BT.db.loreDates=="moon")},{__index=r})
      end
      if r.events then
        manuscript(measure,"journal",14)
        leaves=BT.Journal.Pages(r,function(text,map,inset)
          measure:SetWidth((map and column-math.floor(column*.56)-39 or column-21)-(inset or 0))
          measure:SetText(text)
          return measure:GetStringHeight()
        end)
        return
      end
      -- Measure on an unbounded string. The visible strings have hard limits
      -- so their height from the previous page cannot affect pagination.
      manuscript(measure,website and "webBody" or "italic",website and 20 or 17)
      local at=1
      -- Fill each page; only the last keeps room for the chronicle's signature.
      local bottom,SIGN=416,(website or library) and 64 or 0
      while at<=#r.story do
        local function passage(start,width,limit)
          measure:SetWidth(width)
          return P.Leaf(r.story,start,function(part)
            measure:SetText(part)
            local h=measure:GetStringHeight()
            if type(h)=="number" and h>0 then return h<=limit-8 end
            return #part<=math.floor(width/12)*math.floor((limit-8)/22)
          end)
        end
        -- The closing passage leaves room for the signature under it.
        local function fill(start,width,limit)
          local text,after=passage(start,width,limit)
          if SIGN>0 and after>#r.story then text,after=passage(start,width,limit-SIGN) end
          return text,after
        end
        local text,after=fill(at,column,bottom-86)
        local pic,other
        -- Website leaves follow the passage. Signed artwork stays authoritative.
        local context=website and {title=at==1 and r.title or ""} or r
        pic=not library and P.Context(context,text) or {}
        if library then
          -- An Echo opens on its zone, with the scroll where it was left.
          local e=at==1 and r.echo
          pic=e and (e.mapID or 0)>0 and {mapID=e.mapID,pin=e,
            focus={x=e.x,y=e.y,dx=.34,dy=.34,label=r.place}} or nil
          -- Drawn like the chronicle's maps (same clipping and corners).
          if pic then
            pic.sheet={mapID=e.mapID,deed=true,width=column,variant=2,flip=false,
              events={{x=e.x,y=e.y,icon=MEDIA.."echoPin",label=r.place}}}
          end
        elseif (pic.mapID or 0)>0 or #(pic.objectives or {})>0 then
          local short=passage(at,column,bottom-266)
          local candidate=P.Context(context,short)
          if (candidate.mapID or 0)>0 or #(candidate.objectives or {})>0 then
            pic,text=candidate,short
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
        if website and pic then
          local march=P.March(r.story:sub(math.max(1,at-360),at-1),text)
          if march then pic,other=march,nil end
          local seed=(r.day or 0)+#r.title+#leaves
          for i,image in ipairs({pic,other}) do
            local route=image.route
            local wide=route and math.abs(route[1].x-route[2].x)>math.abs(route[1].y-route[2].y)
            local events=route or (image.focus and {image.focus} or {})
            if not route and image.mapID==1429 and #(image.objectives or {})>0
              and image.focus and image.focus.label~="Hogger" then
              events[2]=focusFor("Hogger",1429)
            end
            image.sheet={mapID=image.mapID,events=events,deed=true,route=route,
              width=other and math.floor((column-12)/2) or column,
              wide=wide,variant=seed%3,flip=(seed+i)%2==0}
          end
        end
        local top,lead,sideWidth,label=86
        if pic then
          local names={}
          for _,image in ipairs({pic,other}) do
            if image.focus and image.focus.label then names[#names+1]=image.focus.label end
          end
          label=table.concat(names,"   ·   ")
          top=label~="" and 266 or 244
          local start=at
          if pic.sheet and not other and (pic.mapID or 0)>0 and #(pic.objectives or {})==0 then
            local w,h=BT.LoreArt.DeedSize(pic.sheet,column)
            local free=column-w-42
            if free>=160 then
              pic.sheet.width=w+26
              sideWidth=free
              lead,start=passage(at,free,166)
            end
          end
          if start<=#r.story then text,after=fill(start,column,bottom-top)
          else text,after="",start end
        end
        leaves[#leaves+1]={text=text,other=other,art=pic,top=top,bottom=bottom,
          caption=label,lead=lead,sideWidth=sideWidth}
        at=after
      end
    end
    local function turn(delta)
      putAway()
      local target=math.max(1,math.min(#leaves,page+delta))
      if target~=page then animate(delta);page=target;drawPage() end
    end
    local function pageArrow(dir)
      local b=CreateFrame("Button",nil,book)
      b:SetSize(72,34)
      b:SetPoint(dir<0 and "BOTTOMLEFT" or "BOTTOMRIGHT",dir<0 and 16 or -16,4)
      local ink=UI.Text(b,BT.Font("GameFontNormalLarge"))
      ink:SetPoint("CENTER");ink:SetShadowOffset(0,0)
      if ink.SetScale then ink:SetScale(1.4) else manuscript(ink,"italic",26) end
      ink:SetText(dir<0 and "«" or "»")
      ink:SetTextColor(.30,.14,.045)
      b:SetScript("OnEnter",function() ink:SetTextColor(.65,.12,.04) end)
      b:SetScript("OnLeave",function() ink:SetTextColor(.30,.14,.045) end)
      b:SetScript("OnClick",function() turn(dir) end)
      return b
    end
    prev,next=pageArrow(-1),pageArrow(1)
    local function focusReading(on)
      reading=on;list.showSel=not on;list:Refresh()
      mapIndex=maps(1) and 1 or maps(2) and 2 or 1
      focusMap()
    end
    -- Readers keep the page's ink; only each name takes its class colour.
    local function readersLine(r)
      local seen={}
      for _,who in pairs(type(r.readers)=="table" and r.readers or {}) do
        if type(who)=="table" and type(who.name)=="string" then seen[#seen+1]=who end
      end
      if #seen==0 then return L.echo_unread end
      table.sort(seen,function(a,b) return (tonumber(a.at) or 0)<(tonumber(b.at) or 0) end)
      local names={}
      for i,who in ipairs(seen) do
        local name=BT.PlacedNotes.Display(who.name)
        local m=BT.roster and BT.Short and BT.roster[BT.Short(who.name)]
        names[i]=m and m.class and (BT.ClassHex(m.class)..name.."|r") or name
      end
      return L.echo_readers.." "..table.concat(names,", ").."."
    end
    local function show(r,motion)
      if r and r.header then r=nil end
      if library and r and r.echo and not r.signed then
        r.story=r.story.."\n\n"..readersLine(r);r.signed=true
      end
      local changed=r and r.id~=selected
      local keep=not changed and page and page<#leaves and page
      putAway()
      if motion and changed then animate(1) else stopSweep() end
      selected=r and r.id;entry=r;page=1
      plan(r)
      summary:SetText(diary and r and BT.Journal.Summary(r) or "")
      if diary then page=math.max(1,math.min(keep or #leaves,#leaves)) end
      drawPage()
    end
    list.onSelect=function(r) if r.id~=selected then show(r,true) end end
    list.onActivate=function(r) if r.id~=selected then show(r,true) end;focusReading(true) end
    list.onClick=function(r) if r.id~=selected then show(r,true) end;focusReading(false) end
    local paste,area=UI.ScrollEditBox(win.content,fold-46,44)
    area:SetPoint("TOPLEFT",23,-408);paste:SetMaxLetters(D.MaxBytes*2+6)
    UI.Placeholder(paste,"lore_paste")
    local refresh,journal
    -- A line written by hand goes into today's page, in quotes.
    local writeDialog
    writeDialog={
      text=L.journal_write_prompt,button1=ACCEPT or "OK",button2=CANCEL or "Cancel",
      hasEditBox=true,maxLetters=BT.Journal and BT.Journal.MAX_WORDS or 200,
      timeout=0,whileDead=true,hideOnEscape=true,
      OnAccept=function(self)
        local box=self.editBox or self.EditBox
        if box and BT.Journal and BT.Journal.Write(box:GetText()) and refresh then refresh(true) end
      end,
      EditBoxOnEnterPressed=function(self) local p=self:GetParent();writeDialog.OnAccept(p);p:Hide() end,
    }
    local function writeLine()
      if not BT.Journal or not StaticPopup_Show then return end
      StaticPopupDialogs.BLACKTIDE_DIARY_WRITE=writeDialog
      StaticPopup_Show("BLACKTIDE_DIARY_WRITE")
    end
    local import=UI.Button(win.content,180,26,"lore_import",function()
      if library then return end
      if diary then writeLine();return end
      if samples or website or not BT.ExperimentalVisible("deeds") or not BT.RealOfficerSelf() then return end
      local raw=paste:GetText();paste:SetText("");paste:ClearFocus()
      local ok=D.ImportPasted(raw)
      BT.Print(ok and L.lore_accepted or L.lore_refused)
      if ok and BT.TrustSync then BT.TrustSync.AnnounceSoon() end
      refresh(true)
    end)
    import:SetPoint("TOPLEFT",fold+5,-493);import:SetWidth(159)
    local function discover()
      if not library or not BT.Modules then return end
      local ok,scan=BT.Modules.Call("deeds","Engine","Notes","compass")
      if ok and scan then win:Hide() end
    end
    -- Item slots under the book: an icon box with its name on a fading band.
    -- Dragging one carries an account macro to an action bar.
    local parts=MEDIA.."archaeologyparts"
    local slotWidth=math.floor((right-40)/2)
    local function itemSlot(o)
      local b=CreateFrame("Button",nil,win.content)
      b:SetSize(slotWidth,50)
      b:RegisterForClicks("LeftButtonUp");b:RegisterForDrag("LeftButton")
      local band=b:CreateTexture(nil,"BACKGROUND")
      band:SetTexture(parts);band:SetTexCoord(76/512,340/512,14/256,68/256)
      band:SetPoint("LEFT",44,0);band:SetSize(slotWidth-44,40)
      local icon=b:CreateTexture(nil,"ARTWORK",nil,1)
      icon:SetTexture(o.icon);icon:SetSize(37,37);icon:SetPoint("LEFT",6,0)
      local box=b:CreateTexture(nil,"ARTWORK",nil,2)
      box:SetTexture(parts);box:SetTexCoord(0,82/512,0,82/256)
      box:SetSize(50,50);box:SetPoint("CENTER",icon,"CENTER")
      local name=UI.Text(b,BT.Font("GameFontNormal"),o.name)
      name:SetPoint("TOPLEFT",band,"TOPLEFT",10,-5);name:SetTextColor(unpack(o.color))
      name:SetWidth(slotWidth-58);name:SetWordWrap(false);name:SetJustifyH("LEFT")
      local hint=UI.Text(b,BT.Font("GameFontHighlightSmall"),"echo_drag")
      hint:SetPoint("TOPLEFT",name,"BOTTOMLEFT",0,-2);hint:SetWidth(slotWidth-58);hint:SetWordWrap(false)
      hint:SetJustifyH("LEFT");hint:SetTextColor(.86,.78,.64)
      b:SetScript("OnClick",o.use)
      b:SetScript("OnDragStart",function()
        if InCombatLockdown and InCombatLockdown() then return end
        if not(CreateMacro and PickupMacro and GetMacroIndexByName) then return end
        local index=GetMacroIndexByName(o.macro)
        if not index or index==0 then
          local ok,made=pcall(CreateMacro,o.macro,o.macroIcon,o.command)
          index=ok and made or 0
        end
        if not index or index==0 then BT.Print(L.echo_macro_full);return end
        PickupMacro(index)
      end)
      b:SetScript("OnEnter",function(self)
        band:SetVertexColor(1.25,1.15,1)
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText(L[o.name],unpack(o.color))
        GameTooltip:AddLine(L[o.quality],1,1,1)
        GameTooltip:AddLine(L[o.desc],1,.82,0,true)
        GameTooltip:Show()
      end)
      b:SetScript("OnLeave",function() band:SetVertexColor(1,1,1);GameTooltip:Hide() end)
      return b
    end
    local compass=itemSlot({name="note_compass_item",quality="echo_uncommon",desc="echo_description",
      color={.12,1,0},icon=MEDIA.."trade_archaeology",use=discover,
      macro="Echo Compass",macroIcon="INV_Misc_Spyglass_02",command="/bt discovery"})
    compass:SetPoint("TOPLEFT",fold+22,-492)
    -- Leave an Echo where the player stands: opens the form, never casts.
    local scroll=itemSlot({name="echo_scroll_item",quality="echo_rare",desc="echo_scroll_description",
      color={0,.44,.87},icon=MEDIA.."echoScroll",
      use=function() if BT.PlacedNotesUI and BT.PlacedNotesUI.Open then BT.PlacedNotesUI.Open() end end,
      macro="Echo Scroll",macroIcon="INV_Scroll_03",command="/bt note"})
    scroll:SetPoint("LEFT",compass,"RIGHT",10,0)
    local function switchBook()
      if samples then
        samples=false;website=BT.WebDeeds~=nil
        refresh(true);win:UpdateHint()
      elseif diary then P.Open()
      elseif not library and BT.PlacedNotes and BT.PlacedNotes.Library then P.Open("library")
      elseif BT.Journal then P.Open("journal") end
    end
    local drafts=UI.Button(win.content,156,26,"lore_drafts_title",function() if BT.LoreDraftsUI then BT.LoreDraftsUI.Open() end end)
    drafts:SetPoint("LEFT",import,"RIGHT",10,0)
    drafts:SetShown(not library and not diary and BT.LoreDrafts and BT.LoreDrafts.CanCreate())
    local erase=UI.Button(win.content,156,26,"journal_clear",function()
      if diary then
        UI.Menu(L.journal_confirm,{
          {text=L.journal_cancel,onClick=function() end},
          {text=L.journal_clear,onClick=function() if diary then BT.Journal.Clear();refresh(true) end end},
        })
      end
    end)
    erase:SetWidth(125);erase:SetPoint("LEFT",import,"RIGHT",6,0)
    local last
    refresh=function(force)
      local v,why
      local libKey=library and ("library"..tostring(BT.PlacedNotes.libraryRevision))
      if library then
        if not force and last==libKey then return end
        v=BT.PlacedNotes.Library()
        local all={}
        for _,r in ipairs(v.entries) do all[#all+1]=r end
        if #(v.mine or {})>0 then
          all[#all+1]={id="mine",header=true,title=L.echo_mine}
          for _,r in ipairs(v.mine) do all[#all+1]=r end
        end
        v={entries=all,found=#v.entries}
      elseif diary then
        if not force and last=="diary"..BT.Journal.revision then return end
        v=BT.Journal.View()
      elseif website then v=BT.WebDeeds elseif samples then v=BT.DeedsSamples else v,why=D.View() end
      local key=libKey or diary and "diary"..BT.Journal.revision or website and "web" or samples and "samples" or v and (v.grant..":"..v.revision) or tostring(why)
      style();styleOld()
      manuscript(heading,diary and "journalTitle" or "title",21)
      win.title:SetText(library and L.lore_found or diary and L.lore_diary or L.lore_title)
      companyMark()
      for i,b in ipairs(ribbons) do
        local chosen=i==(library and 3 or diary and 1 or 2)
        if chosen~=b.chosen then b.chosen=chosen;b.animate(b) end
        local shown=not samples and (i==2 or i==1 and BT.Journal~=nil or i==3 and BT.PlacedNotes and BT.PlacedNotes.Library~=nil)
        b:SetShown(shown)
        legend[i]:SetShown(shown)
        legend[i].name:SetTextColor(chosen and 1 or .72,chosen and .91 or .64,chosen and .70 or .52)
      end
      heading:SetText(library and L.lore_found or diary and (BT.me or L.camp_journal) or L.lore_title)
      list.nRows=diary and 4 or 7
      list.frame:SetHeight(list.nRows*44)
      status:SetText(library and (v.found==0 and L.lore_found_empty or BT.me or "") or diary and (v.paused and L.journal_resume or L.journal_private) or website and L.lore_company or samples and L.lore_sample_status or v and BT.Lf("lore_verified",v.revision,v.grant)
        or L["lore_"..(why or "missing")] or L.lore_missing)
      if diary and UnitLevel and UnitRace and UnitClass then
        local level,race,class=BT.U(UnitLevel,"player"),BT.U(UnitRace,"player"),BT.U(UnitClass,"player")
        if level and race and class then
          status:SetText(BT.Lf("card_level",level,race.." "..class).."\n"..status:GetText())
        end
      end
      local canImport=not library and not diary and not samples and not website and BT.RealOfficerSelf()
      area:SetShown(canImport);import:SetShown(diary or canImport)
      compass:SetShown(library and true or false);scroll:SetShown(library and true or false)
      erase:SetShown(false)
      import:SetLabel(diary and L.journal_write or L.lore_import)
      journal:SetShown(false)
      drafts:SetShown(not library and not diary and BT.LoreDrafts and BT.LoreDrafts.CanCreate())
      if not force and key==last then return end
      last=key;latest=v and v.entries or {}
      list:SetData(latest,true)
      local found
      for i,r in ipairs(latest) do if r.id==selected then found=r;list.sel=i end end
      if not found then list.sel=latest[1] and latest[1].header and 2 or 1;found=latest[list.sel] end
      list:EnsureVisible();list:Refresh()
      show(found)
    end
    win.ctx.onAction=function(action)
      if zoom:IsShown() then
        if action=="NEXT" or action=="RIGHT" then changeFloor(1)
        elseif action=="PREV" or action=="LEFT" then changeFloor(-1)
        else foldMap() end
        return
      end
      if action=="BACK" then win:Hide()
      elseif library and action=="ALT" then discover()
      elseif library and action=="ALT2" then scroll:Click()
      elseif diary and action=="ALT2" then return
      elseif action=="MENU" or action=="PAGEUP" then switchBook()
      elseif reading and action=="RIGHT" and mapIndex==1 and maps(2) then
        mapIndex=2;focusMap()
      elseif reading and action=="LEFT" and mapIndex==2 and maps(1) then
        mapIndex=1;focusMap()
      elseif reading and action=="ACCEPT" then
        local leaf=leaves[page]
        if maps(mapIndex) then maps(mapIndex):Click()
        elseif diary and leaf then BT.Roleplay.Personal() end
      elseif action=="ALT" then if not library and not samples and not website then import:Click() end
      elseif action=="ALT2" then if not library and not samples and not website and BT.RealOfficerSelf() then paste:SetFocus() end
      elseif action=="PREV" then turn(-1)
      elseif action=="NEXT" then turn(1)
      elseif action=="RIGHT" then if not reading then focusReading(true) end
      elseif action=="LEFT" then focusReading(false)
      elseif reading and action=="UP" then turn(-1)
      elseif reading and action=="DOWN" then turn(1)
      else list:HandleAction(action) end
    end
    win.hintFn=function() if library then return L.lore_sample_hint.."  [X] "..L.note_discover.."  [Y] "..L.echo_scroll_use.."  "..L.lore_switch_hint end;if diary then return L.journal_hint.."  "..L.lore_switch_hint end;return ((library or samples or website or not BT.RealOfficerSelf()) and L.lore_sample_hint or L.lore_hint).."  "..L.lore_switch_hint end
    win:HookScript("OnHide",function() putAway();paste:SetText("");paste:ClearFocus();clear();stopSweep() end)
    local elapsed=0
    win:SetScript("OnUpdate",function(_,dt)
      if not diary and not BT.ExperimentalVisible("deeds") then win:Hide();return end
      if sweepTime then advance(dt) end
      elapsed=elapsed+dt;if elapsed>=3 and not zoom:IsShown() then elapsed=0;refresh() end
    end)
    win:HookScript("OnShow",function(self)
      if BT.Main and BT.Main.PlaceCampBook then BT.Main.PlaceCampBook(self) end
      if self:IsShown() then drawPage() end
    end)
    journal=UI.Button(win.content,177,26,"camp_journal",function()
      if diary then BT.Roleplay.Personal() else BT.Roleplay.OpenJournal() end
    end)
    journal:SetWidth(math.min(177,right-310));journal:SetPoint("LEFT",erase,"RIGHT",6,0)
    win.refreshLore=refresh
    win.resetLoreFocus=function()
      putAway()
      focusReading(false)
    end
  end
  win.resetLoreFocus();win.refreshLore(true);win:Show();win:UpdateHint()
end

local ADDON,BT=...
local A={}
local MEDIA="Interface\\AddOns\\"..ADDON.."\\Media\\deeds\\"
BT.LoreArt=A
-- Only client-native art. Signed records carry bounded numeric identifiers;
-- no paths, URLs, scripts, camera or lighting parameters are received.
local function call(o,k,...)
  if not o then return false end
  local ok,fn=pcall(function()return o[k]end)
  if not ok or type(fn)~="function" then return false end
  return pcall(fn,o,...)
end
local function global(fn,...)
  if type(fn)~="function" then return false end
  return pcall(fn,...)
end
local function number(n,lo,hi)
  return type(n)=="number" and n>=lo and n<=hi and n==math.floor(n)
end
local function fileExtent(pixels, limit)
  local size=16
  while size<pixels do size=size*2 end
  return math.min(limit,size)
end

local function addOverlay(append, area, tw, th)
  local w,h,x,y,files=area[1],area[2],area[3],area[4],area[5]
  if not (number(w,1,16384) and number(h,1,16384) and number(x,-16384,16384)
    and number(y,-16384,16384) and type(files)=="table") then return end
  local cols,rows=math.ceil(w/tw),math.ceil(h/th)
  if cols*rows>64 then return end
  for row=0,rows-1 do
    for col=0,cols-1 do
      local cw,ch=math.min(tw,w-col*tw),math.min(th,h-row*th)
      append(files[row*cols+col+1],x+col*tw,y+row*th,cw,ch,fileExtent(cw,tw),fileExtent(ch,th),true)
    end
  end
end

-- Compute a bounded map from the client's own map textures, not network data.
function A.MapTiles(id,w,h,crop,focus)
  if not number(id,1,1000000) or not C_Map then return nil end
  local ok,layers=global(C_Map.GetMapArtLayers,id)
  local layer=ok and type(layers)=="table" and layers[1]
  if type(layer)~="table" then return nil end
  local lw,lh,tw,th=layer.layerWidth,layer.layerHeight,layer.tileWidth,layer.tileHeight
  if not(number(lw,1,16384) and number(lh,1,16384) and number(tw,1,4096) and number(th,1,4096)) then return nil end
  local cols,rows=math.ceil(lw/tw),math.ceil(lh/th)
  if cols*rows>64 then return nil end
  local got,files=global(C_Map.GetMapArtLayerTextures,id,1)
  if not got or type(files)~="table" then return nil end
  local scale=math.min(w/lw,h/lh)
  if crop=="fill" then scale=math.max(w/lw,h/lh)
  elseif crop then scale=math.min(scale*1.14,math.max(w/lw,h/lh)) end
  local ox,oy=(w-lw*scale)/2,(h-lh*scale)/2
  if focus and focus.x>=0 and focus.x<=1 and focus.y>=0 and focus.y<=1 then
    scale=math.max(w/lw,h/lh)*3.6
    if focus.dx and focus.dy then
      scale=math.min(scale,w/(lw*focus.dx),h/(lh*focus.dy))
    end
    ox=math.max(w-lw*scale,math.min(0,w/2-focus.x*lw*scale))
    oy=math.max(h-lh*scale,math.min(0,h/2-focus.y*lh*scale))
    if lw*scale<w then ox=(w-lw*scale)/2 end
    if lh*scale<h then oy=(h-lh*scale)/2 end
  end
  local out={}
  local function append(file,x,y,cw,ch,fw,fh,overlay)
    if #out>=256 or not number(file,1,2147483647) then return end
    local left,top=math.max(0,x),math.max(0,y)
    local right,bottom=math.min(lw,x+cw),math.min(lh,y+ch)
    left,top=math.max(left,-ox/scale),math.max(top,-oy/scale)
    right,bottom=math.min(right,(w-ox)/scale),math.min(bottom,(h-oy)/scale)
    if right<=left or bottom<=top then return end
    out[#out+1]={file=file,x=ox+left*scale,y=oy+top*scale,w=(right-left)*scale,h=(bottom-top)*scale,
      u0=(left-x)/fw,v0=(top-y)/fh,u=(right-x)/fw,v=(bottom-y)/fh,overlay=overlay}
  end
  for y=0,rows-1 do for x=0,cols-1 do
    local file=files[y*cols+x+1]
    if not number(file,1,2147483647) then return nil end
    local cw,ch=math.min(tw,lw-x*tw),math.min(th,lh-y*th)
    append(file,x*tw,y*th,cw,ch,tw,th)
  end end
  local hasArt,artID=global(C_Map.GetMapArtID,id)
  local catalog=hasArt and BT.LoreMapData and BT.LoreMapData[artID]
  if catalog then
    for _,area in ipairs(catalog) do addOverlay(append,area,tw,th) end
  else
    local explored=C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures
    local available,areas=global(explored,id)
    if available and type(areas)=="table" then
      for _,area in ipairs(areas) do
        if not area.isShownByMouseOver then
          addOverlay(append,{area.textureWidth,area.textureHeight,area.offsetX,area.offsetY,area.fileDataIDs},tw,th)
        end
      end
    end
  end
  return out,{x=ox,y=oy,w=lw*scale,h=lh*scale}
end
local function ink(model,distance)
  local ok,light=pcall(function()
    return {omnidirectional=false,point=CreateVector3D(0,0,-1),
      ambientIntensity=0,ambientColor=CreateColor(0,0,0),
      diffuseIntensity=0,diffuseColor=CreateColor(0,0,0)}
  end)
  if not ok then return false end
  call(model,"SetPortraitZoom",0)
  call(model,"SetCamDistanceScale",distance or 1)
  if not call(model,"SetFacing",-math.pi/2) or not call(model,"SetLight",true,light) then return false end
  if not call(model,"FreezeAnimation",0,0,0) then
    if not call(model,"SetAnimation",0) or not call(model,"SetPaused",true) then return false end
  end
  call(model,"SetParticlesEnabled",false)
  return true
end
local function clear(c)
  c.generation=c.generation+1
  c.active=false
  if c.model then c.model:Hide();call(c.model,"ClearModel") end
  c.portrait:Hide()
  c.label:SetText("")
end
local function fallback(c)
  c.active=false
  if c.model then c.model:Hide();call(c.model,"ClearModel") end
  c.portrait:Hide()
  if global(SetPortraitTextureFromCreatureDisplayID,c.portrait,c.display) then
    c.portrait:SetDesaturated(true);c.portrait:SetVertexColor(.76,.61,.42);c.portrait:Show()
  end
end
local function showCreature(c,obj)
  clear(c)
  if not obj or not number(obj.displayID,1,10000000) then return end
  c.display=obj.displayID;c.label:SetText(obj.label)
  if not c.model then
    local ok,m=global(CreateFrame,"PlayerModel",nil,c.frame)
    if ok and m then
      c.model=m;m:SetPoint("TOP",0,0);m:SetSize(88,64);m:EnableMouse(false);m:Hide()
      call(m,"SetScript","OnModelLoaded",function(self)
        if c.active and not ink(self) then fallback(c) end
      end)
    end
  end
  if not c.model then fallback(c);return end
  c.active=true
  if not call(c.model,"SetDisplayInfo",obj.displayID) or not ink(c.model) then fallback(c);return end
  if not c.active then return end
  c.model:Show()
  local gen=c.generation
  if C_Timer and C_Timer.After then C_Timer.After(1.5,function()
    if not c.active or c.generation~=gen then return end
    local ok,id=call(c.model,"GetModelFileID")
    if ok and not number(id,1,2147483647) then fallback(c) end
  end) end
end
-- Draw a shallow ink curve in card coordinates. Only redraw on layout or hover.
local function clearInk(ink)
  for _,line in ipairs(ink or {}) do line:Hide() end
end
local function connect(map,box,flip,event,ink)
  ink=ink or {}
  local function draw()
    local x,y=box:GetCenter()
    local mx,my=map:GetCenter()
    if not x or not mx or not map.project then return end
    local scale=map:GetEffectiveScale()/box:GetEffectiveScale()
    local px,py=map.project(event)
    local dx=(mx+px-map:GetWidth()/2)*scale-x
    local dy=(my+py+map:GetHeight()/2)*scale-y
    local start=(flip and 1 or -1)*box:GetWidth()/2
    local a,b=start,0
    local bend=math.min(15,math.abs(dy)*.18+3)
    for i=1,12 do
      local t=i/12
      local u=start+(dx-start)*t
      local v=dy*t*t*(3-2*t)+(bend+.6*math.sin(i*2.3))*math.sin(t*math.pi)*(flip and -1 or 1)
      local line=ink[i] or box:CreateLine(nil,"BACKGROUND",nil,-1)
      if not line then return end
      ink[i]=line
      line:SetColorTexture(.19,.105,.045,.84);line:SetThickness(1+.22*math.sin(i))
      line:SetStartPoint("CENTER",box,a,b);line:SetEndPoint("CENTER",box,u,v);line:Show()
      a,b=u,v
    end
  end
  map.links[#map.links+1]=draw
  draw()
  return ink
end

-- Keep each spread stable when revisited. A journey takes priority over the page variant.
function A.DeedSize(p,available)
  local h=130
  local ratio=({1,1.65,2.35})[p.variant+1]
  if p.wide then ratio=3.5
  elseif #p.events>=2 then
    local a,b=p.events[1],p.events[#p.events]
    ratio=math.abs(a.y-b.y)>1.5*math.abs(a.x-b.x) and .92 or 1.5
  end
  local w=math.min(available-26,math.floor(h*ratio))
  if ratio==1 then h=math.min(h,w) end
  return w,h
end

function A.New(parent)
  local f=CreateFrame("Frame",nil,parent);f:SetSize(312,360);f:Hide()
  local map=CreateFrame("Frame",nil,f);map:SetSize(300,216);map:SetPoint("TOP",0,-9)
  -- Mount native map tiles on a separate aged clipping. The adhesive is
  -- static local art, not a network-supplied texture or external screenshot.
  local shadow=map:CreateTexture(nil,"BACKGROUND",nil,-2)
  shadow:SetColorTexture(.18,.11,.06,.36)
  local paper=map:CreateTexture(nil,"BACKGROUND",nil,-1)
  paper:SetTexture(MEDIA.."mapPaper")
  local tapes={}
  for i=1,2 do
    local t=map:CreateTexture(nil,"OVERLAY")
    t:SetTexture(MEDIA.."tape");t:SetSize(62,17)
    call(t,"SetRotation",i==1 and -.24 or .19)
    tapes[i]=t
  end
  local corners={}
  for i=1,4 do
    local corner=map:CreateTexture(nil,"OVERLAY",nil,2)
    corner:SetColorTexture(.24,.13,.06,.95);corner:SetSize(24,5)
    call(corner,"SetRotation",(i==1 or i==4) and .78 or -.78)
    corners[i]=corner
  end
  local function mount(list)
    local left,top,right,bottom=300,map:GetHeight(),0,0
    for _,p in ipairs(list or {}) do
      left=math.min(left,p.x);top=math.min(top,p.y)
      right=math.max(right,p.x+p.w);bottom=math.max(bottom,p.y+p.h)
    end
    if not list then left,top,right,bottom=25,16,275,map:GetHeight()-16 end
    for _,t in ipairs({shadow,paper}) do t:ClearAllPoints() end
    shadow:SetPoint("TOPLEFT",left-3,-top+3);shadow:SetSize(right-left+14,bottom-top+14)
    paper:SetPoint("TOPLEFT",left-6,-top+6);paper:SetSize(right-left+12,bottom-top+12)
    for i,t in ipairs(corners) do
      t:ClearAllPoints()
      t:SetPoint("CENTER",map,"TOPLEFT",i%2==1 and left+3 or right-3,i<=2 and -top-3 or -bottom+3)
    end
    for i,t in ipairs(tapes) do
      t:ClearAllPoints();t:SetPoint("CENTER",map,"TOPLEFT",i==1 and left+18 or right-18,-top+3);t:Show()
    end
  end
  local note=BT.UI.Text(map,BT.Font("GameFontHighlightSmall"));note:SetPoint("CENTER");note:SetTextColor(.28,.17,.09);note:SetShadowColor(0,0,0,0)
  local tiles,cards={},{}
  for i=1,4 do
    local panel=CreateFrame("Frame",nil,f);panel:SetSize(110,100)
    local backing=panel:CreateTexture(nil,"BACKGROUND")
    backing:SetAllPoints();backing:SetTexture(MEDIA.."mapPaper")
    local tab=panel:CreateTexture(nil,"OVERLAY")
    tab:SetTexture(MEDIA.."tape");tab:SetSize(48,13);tab:SetPoint("TOPRIGHT",-5,6)
    call(tab,"SetRotation",.12)
    local art=panel:CreateTexture(nil,"ARTWORK");art:SetSize(56,56);art:SetPoint("TOP",0,3);art:Hide()
    local label=BT.UI.Text(panel,BT.Font("GameFontHighlightSmall"));label:SetPoint("TOPLEFT",2,-65)
    label:SetWidth(106);label:SetHeight(32);label:SetWordWrap(true);label:SetTextColor(.24,.15,.09);label:SetShadowColor(0,0,0,0)
    cards[i]={frame=panel,portrait=art,label=label,generation=0}
  end
  local sheetMap,thread,pin
  function f:Clear()
    self.pageMap=nil
    if sheetMap then sheetMap:Hide() end
    if pin then pin:Hide() end
    clearInk(thread)
    for _,t in ipairs(tiles) do t:Hide();t:SetTexture(nil) end
    for _,c in ipairs(cards) do clear(c);c.frame:Hide() end
    note:SetText("");self:Hide()
  end
  function f:ShowEntry(r,compact,open)
    self:Clear()
    if not r then return end
    local count=#(r.objectives or {})
    local withMap=(r.mapID or 0)>0
    local p=r.sheet
    if p and withMap then
      map:Hide()
      self:SetSize(p.width,154)
      sheetMap=sheetMap or A.TravelMap(self)
      self.pageMap=sheetMap
      local side=count>0
      local available=p.width-(side and 144 or 0)
      local w,h=A.DeedSize(p,available)
      local offset=side and (p.flip and 72 or -72) or 0
      if not side and not p.wide and w>h then offset=(p.flip and -1 or 1)*(available-w-26)*.38 end
      sheetMap:ClearAllPoints();sheetMap:SetPoint("CENTER",self,"CENTER",offset,0)
      sheetMap:Draw(p,w,h,false,nil,p.flip)
      sheetMap:SetScript("OnClick",function()open(p,nil,sheetMap)end);sheetMap:Show()
      if side then
        local c=cards[1]
        c.frame:ClearAllPoints();c.frame:SetScale(1)
        c.frame:SetPoint(p.flip and "LEFT" or "RIGHT",self,p.flip and "LEFT" or "RIGHT",p.flip and 4 or -4,0)
        c.frame:SetFrameLevel(sheetMap:GetFrameLevel()+3)
        c.frame:Show();showCreature(c,r.objectives[1])
        if sheetMap.project and c.frame.CreateLine then
          for _,pin in ipairs(p.events) do
            if pin.label==r.objectives[1].label then
              thread=connect(sheetMap,c.frame,p.flip,pin,thread)
              break
            end
          end
        end
      end
      self:Show()
      return
    end
    self:SetWidth(312)
    local side=compact and count>0 and withMap
    map:SetShown(withMap)
    map:ClearAllPoints()
    map:SetScale(side and .64 or 1)
    map:SetPoint(side and "LEFT" or "TOP",0,side and 0 or -9)
    map:SetHeight(compact and 150 or count>0 and 214 or 288)
    local list,frame=A.MapTiles(r.mapID,300,map:GetHeight(),true,r.focus)
    mount(list)
    -- An Echo marks its spot with the same scroll the minimap shows.
    if r.pin and list and frame and tonumber(r.pin.x) and tonumber(r.pin.y) then
      pin=pin or map:CreateTexture(nil,"OVERLAY",nil,4)
      pin:SetTexture(MEDIA.."echoPin");pin:SetSize(26,26)
      pin:ClearAllPoints()
      pin:SetPoint("CENTER",map,"TOPLEFT",frame.x+r.pin.x*frame.w,-(frame.y+r.pin.y*frame.h))
      pin:Show()
    end
    if list then
      for i,p in ipairs(list) do
        local t=tiles[i] or map:CreateTexture(nil,"ARTWORK");tiles[i]=t
        t:ClearAllPoints();t:SetPoint("TOPLEFT",p.x,-p.y);t:SetSize(p.w,p.h)
        t:SetDrawLayer("ARTWORK",p.overlay and 1 or 0)
        t:SetTexture(p.file);t:SetTexCoord(p.u0,p.u,p.v0,p.v);t:SetVertexColor(.88,.76,.55);t:Show()
      end
    else note:SetText(BT.L.lore_no_map) end
    for i,c in ipairs(cards) do
      local scale=count>2 and .68 or 1
      local x,y=156+(i-(count+1)/2)*116*scale,(withMap and 251 or 106)
      if compact then
        scale=count==1 and 1 or count==2 and .72 or .5
        local cols=count>2 and 2 or 1
        local rows=math.ceil(count/cols)
        x=(side and 254 or 156)+((i-1)%cols-(cols-1)/2)*116*scale
        y=83+(math.floor((i-1)/cols)-rows/2)*108*scale
      end
      c.frame:ClearAllPoints();c.frame:SetScale(scale)
      c.frame:SetPoint("TOP",self,"TOPLEFT",x/scale,-y/scale)
      c.frame:SetShown(i<=count)
      showCreature(c,(r.objectives or {})[i])
    end
    self:SetHeight(compact and 165 or 360)
    self:Show()
  end
  return f
end

-- A map and its trail share the same tile projection, including edge crops.
local function bounds(path,marks)
  local x,y,r,b=1,1,0,0
  for _,points in ipairs({path,marks}) do
    for _,p in ipairs(points) do
      x,y,r,b=math.min(x,p.x),math.min(y,p.y),math.max(r,p.x),math.max(b,p.y)
    end
  end
  if x<=r then return {x=(x+r)/2,y=(y+b)/2,dx=r-x+.055,dy=b-y+.055} end
end
-- Optional read-only OneForAll 6.23 integration. The public API can open an
-- instance but does not export the canvas. Never start or steer its locator.
local function instanceData(id)
  local o=OneForAll
  if type(o)~="table" or type(o.DUNGEON_MAPS)~="table" or type(o.DUNGEON_MAP_DATA)~="table" then return end
  local data=o.DUNGEON_MAP_DATA[id]
  if type(data)~="table" then return end
  local left,top,right,bottom=math.huge,math.huge,-math.huge,-math.huge
  local wings={}
  for _,m in pairs(o.DUNGEON_MAPS) do
    if m.map==id and m.bounds then
      local b=m.bounds
      left,top=math.min(left,b[1]),math.min(top,b[2])
      right,bottom=math.max(right,b[3]),math.max(bottom,b[4])
      wings[#wings+1]=m
    end
  end
  if right>left and bottom>top then return data,left,top,right-left,bottom-top,wings end
end

function A.InstancePosition(id)
  local o=OneForAll
  local dl=type(o)=="table" and o.DungeonLocator
  if not dl or not dl.FixAge or not dl.Fix or not dl.InstanceMap or dl.InstanceMap()~=id then return end
  local age=dl.FixAge()
  if not age or age<0 or age>2 then return end
  local fix=dl.Fix()
  local data,l,t,w,h=instanceData(id)
  if not fix or not data then return end
  local x,y=(dl.C-fix.y-l)/w,(dl.C-fix.x-t)/h
  if x>=0 and x<=1 and y>=0 and y<=1 then return x,y end
end

local instanceRoot="Interface\\AddOns\\OneForAll\\Assets\\Maps\\"
local function instanceTiles(id,w,h,events,marks,whole)
  local data,l,t,width,height,wings=instanceData(id)
  if not data then return end
  -- Boss pins are landmarks only. Never join them into a player track.
  local wing
  for _,e in ipairs(events or {}) do
    if e.kind=="boss" and e.mapID==-id and not e.x then
      for _,m in ipairs(wings) do
        for _,b in ipairs(m.bosses or {}) do
          if b[1]:lower()==e.value:lower() then
            marks[#marks+1]={x=(b[2]-l)/width,y=(b[3]-t)/height,landmark=true,event=e}
            wing=m
            break
          end
        end
      end
    end
  end
  local x,y,dx,dy=l,t,width,height
  if not whole and wing and #wings>1 then
    local b=wing.bounds
    x,y,dx,dy=b[1],b[2],b[3]-b[1],b[4]-b[2]
  end
  local k=math.min(w/dx,h/dy)
  local ox,oy=(w-dx*k)/2-x*k,(h-dy*k)/2-y*k
  local out={}
  local function add(file,u,v,a,b,angle,z,ground)
    if #out>=320 then return end
    if type(file)=="string" and file:match("^[%w_%-]+$") then file=instanceRoot..file
    elseif not number(file,1,2147483647) then return end
    local cx,cy=u*k+ox,v*k+oy
    local r=(a+b)*k/2
    if cx+r<0 or cy+r<0 or cx-r>w or cy-r>h then return end
    out[#out+1]={file=file,x=cx-a*k/2,y=cy-b*k/2,w=a*k+.35,h=b*k+.35,
      angle=angle or 0,z=math.max(-8,math.min(7,z or 0)),ground=ground}
  end
  local size=1600/3
  for cell,file in pairs(data.terrain or {}) do
    add(file,(cell%64+.5)*size,(math.floor(cell/64)+.5)*size,size,size,0,0,true)
  end
  for _,a in ipairs(data.art or {}) do
    add(a[1],(a[2]+a[4])/2,(a[3]+a[5])/2,a[4]-a[2],a[5]-a[3],0,1,true)
  end
  for _,a in ipairs(data.tiles or {}) do add(a[1],a[2],a[3],a[4],a[5],a[6],a[7]) end
  if #out==0 then return end
  local projection={x=ox+l*k,y=oy+t*k,w=width*k,h=height*k}
  local m=data.mask
  if m then
    projection.mask={file=instanceRoot..id.."_mask",x=ox+m[1]*k,y=oy+m[2]*k,w=(m[3]-m[1])*k,h=(m[4]-m[2])*k}
  end
  return out,projection
end
function A.InstanceTiles(...)
  local ok,list,projection=pcall(instanceTiles,...)
  if ok then return list,projection end
end
-- Forever Dungeon Journal uses named wings and independent floor images.
-- These are not OneForAll coordinates. Use only the matching floor's pins.
local journalNames={
  [33]="Shadowfang Keep",[34]="The Stockade",[36]="The Deadmines",[43]="Wailing Caverns",
  [47]="Razorfen Kraul",[48]="Blackfathom Deeps",[70]="Uldaman",[90]="Gnomeregan",
  [109]="Sunken Temple",[129]="Razorfen Downs",[189]="Scarlet Monastery:",[209]="Zul'Farrak",
  [229]="Blackrock Spire",[230]="Blackrock Depths",[249]="Onyxia's Lair",[289]="Scholomance",
  [329]="Stratholme:",[349]="Maraudon",[389]="Ragefire Chasm",[429]="Dire Maul:",
  [2959]="City of Dalaran",[2970]="The Drowned City",[2974]="Blackmaw Hold",[2981]="Hyjal Summit",
  [2994]="Alcaz Prison",[2998]="Excavation Site: Wetlands",[2999]="Ruins of Lordaeron",
  [3001]="Shaper's Terrace",[3039]="Krol'dok Stronghold",[3052]="Barrow Deeps",[3065]="Hall of Thanes",
}
local function floorMap(id,w,h,events,requested)
  local fdj=ForeverDungeonJournal_NS
  local name=journalNames[id]
  if not name or type(fdj)~="table" or type(fdj.DUNGEON_MAPS)~="table" then return end
  local choices,selected={},nil
  for key,m in pairs(fdj.DUNGEON_MAPS) do
    if key:find(name,1,true) and m.floors then
      for i,floor in ipairs(m.floors) do
        local file=floor.texture or BT.U(fdj.MapArtCopy,floor)
        if (type(file)=="string" and file:lower():find("interface\\addons\\foreverdungeonjournal\\media\\",1,true)==1
          and not file:find("..",1,true)) or (not file and floor.uiMapID) then
          choices[#choices+1]={key=key,i=i,f=floor,file=file,bosses=m.bosses}
        end
      end
    end
  end
  if #choices==0 then return end
  table.sort(choices,function(a,b) if a.key==b.key then return a.i<b.i end return a.key<b.key end)
  for n,c in ipairs(choices) do
    c.pins={}
    for _,e in ipairs(events) do
      if e.mapID==-id then
        if not selected and c.f.label and c.f.label==e.place then selected=n end
        if e.kind=="boss" then
          for _,b in ipairs(c.bosses or {}) do
            if (b.floor or 1)==c.i and b.name and b.x and b.y and (b.name==e.value or BT.U(fdj.LocalizeBossName,b.name)==e.value) then
              c.pins[#c.pins+1]={event=e,x=b.x,y=b.y,landmark=true}
              selected=n
              break
            end
          end
        end
      end
    end
  end
  local at=requested or selected or 1
  local c=choices[at]
  local width=math.min(w,h*1.5)
  local height=width/1.5
  local x,y=(w-width)/2,(h-height)/2
  local f=c.f
  if not c.file then
    local list,proj=A.MapTiles(f.uiMapID,w,h)
    if not list or not proj then return end
    proj.index,proj.total,proj.title=at,#choices,f.label or c.key
    return list,proj,c.pins
  end
  return {{file=c.file,x=x,y=y,w=width,h=height,u=f.texRight or (f.texture and 1 or 1002/1024),
    v=f.texBottom or (f.texture and 1 or 668/1024)}},
    {x=x,y=y,w=width,h=height,index=at,total=#choices,title=f.label or c.key},c.pins
end
function A.JournalFloor(...)
  local ok,list,projection,marks=pcall(floorMap,...)
  if ok then return list,projection,marks end
end
-- Walk by screen distance, carrying partial dashes around bends. Long
-- journeys stretch the spacing instead of dropping the end of the route.
function A.TrailDashes(path,pos,whole,draw)
  local total=0
  local x,y
  for _,v in ipairs(path) do
    local a,b=pos(v)
    if x and not v.move then total=total+math.sqrt((a-x)^2+(b-y)^2)
    end
    x,y=a,b
  end
  local period=math.max(whole and 13 or 9,total/(whole and 400 or 180))
  local ink=period*.61
  local phase,sx,sy=0
  x=nil
  local function finish(a,b)
    if sx and (a-sx)^2+(b-sy)^2>=1 then draw(sx,sy,a,b) end
    sx=nil
  end
  for _,v in ipairs(path) do
    local a,b=pos(v)
    if not x or v.move then
      finish(x,y)
      phase=0
    else
      local dx,dy=a-x,b-y
      local len=math.sqrt(dx*dx+dy*dy)
      local d=0
      while d<len do
        local painting=phase<ink
        if painting and not sx then sx,sy=x+dx*d/len,y+dy*d/len end
        local remain=(painting and ink or period)-phase
        if len-d<remain then phase=phase+len-d;break end
        d=d+remain
        if painting then finish(x+dx*d/len,y+dy*d/len);phase=ink
        else phase=0 end
      end
    end
    x,y=a,b
  end
  finish(x,y)
end

function A.TravelMap(parent)
  local f=CreateFrame("Button",nil,parent)
  local clip=CreateFrame("Frame",nil,f)
  clip:SetPoint("TOPLEFT",-5,5);clip:SetPoint("BOTTOMRIGHT",5,-5)
  clip:SetClipsChildren(true);clip:EnableMouse(false)
  local canvas=CreateFrame("Frame",nil,clip)
  canvas:SetPoint("CENTER",f,"CENTER");canvas:EnableMouse(false)
  local trim=CreateFrame("Frame",nil,f)
  trim:SetFrameLevel(canvas:GetFrameLevel()+1);trim:SetAllPoints();trim:EnableMouse(false)
  local function layer(level,...)
    local t=f:CreateTexture(nil,"BACKGROUND",nil,level)
    if ... then t:SetColorTexture(...) else t:SetTexture(MEDIA.."mapPaper") end
    return t
  end
  local shadow=layer(-5,.14,.065,.02,.34)
  local edge=layer(-4,.36,.21,.095,1)
  local stock=layer(-3,.94,.835,.625,1)
  local mat=layer(-2)
  local rim=layer(-1,.29,.16,.07,1)
  local backing=layer(0,.76,.62,.42,1)
  -- A fixed rotated lip conceals the zoomed tile edges beyond the photograph.
  local lip={}
  for i=1,4 do
    local border=trim:CreateTexture(nil,"BACKGROUND")
    border:SetColorTexture(.91,.805,.605,1)
    local rule=trim:CreateTexture(nil,"BORDER")
    rule:SetColorTexture(.29,.16,.07,1)
    lip[i]={border,rule}
  end
  local corners={}
  for i=1,4 do
    corners[i]={}
    for j=1,14 do
      local stripe=trim:CreateTexture(nil,"OVERLAY")
      stripe:SetColorTexture(.29,.16,.075,1)
      corners[i][j]=stripe
    end
  end
  local empty=BT.UI.Text(canvas,BT.Font("GameFontHighlightSmall"))
  empty:SetPoint("CENTER");empty:SetTextColor(.26,.15,.08)
  local tiles,lines,pins={},{},{}
  local mask,masked=nil,{}
  local function hide(pool) for _,o in pairs(pool) do o:Hide() end end
  local function zoom(self,scale)
    if self.whole or not self.links then return end
    canvas:SetScale(scale)
    for _,draw in ipairs(self.links) do draw() end
  end
  local current=1
  local function animate(self,target)
    if self.whole then return end
    local from,elapsed=current,0
    self:SetScript("OnUpdate",function(frame,dt)
      elapsed=math.min(1,elapsed+dt/.14)
      current=from+(target-from)*(1-(1-elapsed)^3)
      zoom(frame,current)
      if elapsed>=1 then frame:SetScript("OnUpdate",nil) end
    end)
  end
  -- Keep the tilted frame fixed and zoom only the contents, just like hover.
  local glow={}
  for i=1,4 do
    glow[i]={}
    for j=1,3 do
      local t=trim:CreateTexture(nil,"OVERLAY",nil,3)
      t:SetColorTexture(1,.68,.14,({.16,.35,.93})[j]);t:SetBlendMode("ADD")
      t:Hide();glow[i][j]=t
    end
  end
  local focused,hovered=false,false
  function f:SetMapFocus(on)
    on=not not (on and not self.whole)
    if focused==on then return end
    focused=on
    for _,side in ipairs(glow) do for _,t in ipairs(side) do t:SetShown(on) end end
    animate(self,(on or hovered) and 1.04 or 1)
  end
  f:SetScript("OnEnter",function(self) hovered=true;animate(self,1.04) end)
  f:SetScript("OnLeave",function(self) hovered=false;if not focused then animate(self,1) end end)
  f:SetScript("OnHide",function(self)
    hovered=false;self:SetMapFocus(false)
    self:SetScript("OnUpdate",nil);current=1;zoom(self,1)
  end)
  function f:Draw(p,w,h,whole,floor,flip)
    self:SetMapFocus(false)
    self:SetScript("OnUpdate",nil);current=1
    self.links={};self.whole=whole;canvas:SetScale(1);canvas:SetSize(w,h)
    hide(tiles);hide(lines);hide(pins)
    for t in pairs(masked) do t:RemoveMaskTexture(mask);masked[t]=nil end
    self:SetSize(w,h)
    -- Rotate each piece about the same pivot, including the route projection.
    local tilt=p.deed and (.015+.005*p.variant) or .022
    local angle=whole and .018 or flip and -tilt or tilt
    local cs,sn=math.cos(angle),math.sin(angle)
    local function rotate(x,y)
      return x*cs-y*sn,x*sn+y*cs
    end
    local function place(t,x,y,width,height,extra,anchor)
      t:ClearAllPoints();t:SetSize(width,height)
      t:SetPoint("CENTER",anchor or f,"CENTER",rotate(x,y))
      call(t,"SetRotation",angle+(extra or 0))
      call(t,"SetSnapToPixelGrid",false);call(t,"SetTexelSnappingBias",0)
    end
    local pad,top,bottom=whole and 24 or 7,whole and 44 or 7,whole and 28 or 7
    local pw,ph,cy=w+2*pad,h+top+bottom,(top-bottom)/2
    place(shadow,3,cy-4,pw+3,ph+3)
    place(edge,0,cy,pw+2,ph+2)
    place(stock,0,cy,pw,ph)
    place(mat,0,cy,pw,ph)
    place(rim,0,0,w+4,h+4)
    place(backing,0,0,w,h)
    for i,pair in ipairs(lip) do
      local horizontal=i<=2
      local dir=i%2==1 and -1 or 1
      for j,t in ipairs(glow[i]) do
        local thickness=({12,6,2})[j]
        if horizontal then place(t,0,dir*ph/2,pw+2,thickness)
        else place(t,dir*pw/2,0,thickness,ph+2) end
      end
      for j,t in ipairs(pair) do
        t:SetShown(not whole)
        local size=j==1 and 7 or 1.5
        if horizontal then place(t,0,dir*(h+size)/2,w+2*size,size)
        else place(t,dir*(w+size)/2,0,size,h+2*size) end
      end
    end
    for i,corner in ipairs(corners) do
      local sx,sy=i%2==1 and -1 or 1,i<=2 and 1 or -1
      for j,t in ipairs(corner) do
        t:SetShown(not whole)
        place(t,sx*(pw/2+2-(15-j)/2),sy*(ph/2+2-j),15-j,1.25)
      end
    end
    local path,marks
    if p.deed then path,marks=p.route or {},p.events
    else path,marks=BT.Journal.Points(p,whole) end
    local focus
    if not whole then focus=bounds(path,marks) end
    local list,projection
    local instance=p.mapID<0
    if instance then
      local events=whole and p.day and p.day.events or p.events
      if #path==0 and #marks==0 then
        local pins
        list,projection,pins=A.JournalFloor(-p.mapID,w,h,events,floor)
        if list then marks=pins end
      end
      if not list then list,projection=A.InstanceTiles(-p.mapID,w,h,events,marks,whole) end
    else
      list,projection=A.MapTiles(p.mapID,w,h,not whole and "fill" or false,focus)
      if projection and not whole and (projection.h<h-1 or projection.w<w-1) then
        return self:Draw(p,math.min(w,projection.w),math.min(h,projection.h),false,floor,flip)
      end
    end
    self.floor=projection and projection.index and projection or false
    empty:SetWidth(w-10);empty:SetText(list and "" or instance and BT.L.journal_instance_missing or BT.L.lore_no_map)
    self.project=false
    self.landmarks={}
    if not list then return end
    local m=projection.mask
    if m and canvas.CreateMaskTexture then
      mask=mask or canvas:CreateMaskTexture()
      if mask then
        place(mask,m.x+(m.w-w)/2,(h-m.h)/2-m.y,m.w,m.h,0,canvas)
        mask:SetTexture(m.file,"CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
      end
    end
    for i,a in ipairs(list) do
      local t=tiles[i] or canvas:CreateTexture(nil,"ARTWORK");tiles[i]=t
      t:SetDrawLayer(a.ground and "BACKGROUND" or "ARTWORK",a.z or (a.overlay and 1 or 0))
      t:SetTexture(a.file);t:SetTexCoord(a.u0 or 0,a.u or 1,a.v0 or 0,a.v or 1)
      place(t,a.x+(a.w-w)/2,(h-a.h)/2-a.y,a.w,a.h,a.angle,canvas)
      if a.ground and mask and m then t:AddMaskTexture(mask);masked[t]=true end
      t:SetVertexColor(.85,.84,.78);t:SetAlpha(a.overlay and 1 or .86);t:Show()
    end
    local function pos(v)
      local x,y=rotate(projection.x+projection.w*v.x-w/2,h/2-projection.y-projection.h*v.y)
      return x+w/2,y-h/2
    end
    self.project=function(v)
      local x,y=pos(v)
      return w/2+(x-w/2)*current,(y+h/2)*current-h/2
    end
    local n=0
    A.TrailDashes(path,pos,whole,function(x,y,a,b)
      n=n+1
      local t=lines[n] or canvas:CreateTexture(nil,"OVERLAY",nil,1)
      lines[n]=t
      local dx,dy=a-x,b-y
      t:SetColorTexture(.82,.075,.045,.97)
      place(t,(x+a-w)/2,(y+b+h)/2,math.sqrt(dx*dx+dy*dy),whole and 2.8 or 2.2,
        math.atan2(dy,dx)-angle,canvas)
      t:Show()
    end)
    for i,v in ipairs(marks) do
      local pin=pins[i] or canvas:CreateTexture(nil,"OVERLAY",nil,3);pins[i]=pin
      local dot=pins[-i] or canvas:CreateTexture(nil,"OVERLAY",nil,4);pins[-i]=dot
      -- An Echo marks its spot with the scroll the minimap shows.
      if v.icon then
        pin:SetTexture(v.icon);pin:SetVertexColor(1,1,1);pin:SetSize(22,22);call(pin,"SetRotation",0)
        pin:ClearAllPoints();pin:SetPoint("CENTER",canvas,"TOPLEFT",pos(v));pin:Show();dot:Hide()
      else
      pin:SetColorTexture(.19,.08,.035,1);pin:SetSize(9,9);call(pin,"SetRotation",.7854)
      if v.landmark then self.landmarks[v.event]=v;dot:SetColorTexture(.89,.24,.12,1)
      else dot:SetColorTexture(1,.84,.51,1) end
      dot:SetSize(5,5);call(dot,"SetRotation",.7854)
      dot:ClearAllPoints();dot:SetPoint("CENTER",pin,"CENTER");dot:Show()
      pin:ClearAllPoints();pin:SetPoint("CENTER",canvas,"TOPLEFT",pos(v));pin:Show()
      end
    end
  end
  return f
end

function A.TravelPanel(parent,font,open)
  local f=CreateFrame("Frame",nil,parent)
  local map=A.TravelMap(f)
  f.pageMap=map
  local cards={}
  map:SetScript("OnClick",function() if f.panel then open(f.panel,nil,map) end end)
  local function card(i)
    local c=CreateFrame("Frame",nil,f)
    c:SetFrameLevel(map:GetFrameLevel()+2)
    local shadow=c:CreateTexture(nil,"BACKGROUND",nil,-2);shadow:SetPoint("TOPLEFT",1,-2);shadow:SetPoint("BOTTOMRIGHT",2,-2)
    shadow:SetColorTexture(.21,.11,.04,.33)
    local base=c:CreateTexture(nil,"BACKGROUND",nil,-1);base:SetAllPoints();base:SetColorTexture(1,.957,.815,1)
    local bg=c:CreateTexture(nil,"BACKGROUND");bg:SetAllPoints();bg:SetTexture(MEDIA.."mapPaper");bg:SetAlpha(.34)
    local tape=c:CreateTexture(nil,"OVERLAY");tape:SetTexture(MEDIA.."tape")
    local angle=({-.024,.018,-.013,.027,-.019})[(i-1)%5+1]
    for _,piece in ipairs({shadow,base,bg}) do call(piece,"SetRotation",angle) end
    local edge=i%2==1 and "TOPRIGHT" or "TOPLEFT"
    tape:SetSize(35,10);tape:SetPoint(edge,i%2==1 and -10 or 10,5)
    call(tape,"SetRotation",i%2==1 and .105 or -.085)
    local label=BT.UI.Text(c,BT.Font("GameFontHighlightSmall"))
    label:SetJustifyH("LEFT");label:SetJustifyV("TOP");label:SetWordWrap(true);label:SetNonSpaceWrap(true)
    font(label,"journal",14)
    call(label,"SetShadowOffset",0,0)
    local icon=c:CreateTexture(nil,"ARTWORK");icon:SetSize(16,16);icon:SetPoint("TOPRIGHT",-2,4)
    local second=c:CreateTexture(nil,"ARTWORK");second:SetSize(27,27)
    local half=c:CreateTexture(nil,"BACKGROUND",nil,-1)
    half:SetPoint("TOPRIGHT");half:SetPoint("BOTTOMRIGHT")
    call(half,"SetRotation",angle,0,.5)
    local frame={box=c,label=label,icon=icon,second=second,base=base,half=half,tallies={}}
    cards[i]=frame
    return frame
  end
  function f:Clear()
    self:Hide();self.panel=nil
    for _,c in ipairs(cards) do
      c.box:Hide()
      for _,line in ipairs(c.tallies) do line:Hide() end
      clearInk(c.thread)
      if c.model then c.model:Hide();call(c.model,"ClearModel") end
    end
  end
  local prose=BT.UI.Text(f,BT.Font("GameFontHighlight"))
  font(prose,"journal",16)
  prose:SetJustifyH("LEFT");prose:SetJustifyV("TOP");prose:SetWordWrap(true)
  function f:Draw(p,w,h,flip)
    self.panel=p
    self:SetSize(w,h);self:Show()
    local mw=math.floor(w*.56)
    map:SetShown(p.mapID~=nil)
    prose:SetText("")
    if p.mapID then
      map:ClearAllPoints();map:SetPoint(flip and "TOPRIGHT" or "TOPLEFT",flip and -5 or 5,-7)
      local mh=h-14
      if h>250 then
        local route,marks=BT.Journal.Points(p,false)
        local area=bounds(route,marks)
        mh=math.min(mh-72,area and area.dy>area.dx*1.5 and mh or mw-10)
      end
      map:Draw(p,mw-10,mh,false,nil,flip)
      local offset=map:GetHeight()+27
      if h-offset>35 then
        prose:ClearAllPoints();prose:SetPoint("TOPLEFT",flip and w-mw+4 or 4,-offset)
        prose:SetSize(mw-8,h-offset)
        local events=p.events
        local first,last=events[1],events[#events]
        local story=first and first.place and last.place and first.place~=last.place
          and BT.Lf("journal_route",first.time,first.place,last.place) or first and BT.Lf("journal_arrival",first.time,first.place or "") or ""
        local kills,quests=0,0
        for _,event in ipairs(events) do
          if event.kind=="foe" then kills=kills+(event.count or 1)
          elseif event.kind=="quest" then quests=quests+1 end
        end
        local function append(sentence)
          local nextText=story.."  "..sentence
          prose:SetText(nextText)
          if prose:GetStringHeight()<=h-offset and not (prose.IsTruncated and prose:IsTruncated()) then
            story=nextText
          end
        end
        if kills>0 then append(BT.Lf("journal_skirmish",kills)) end
        if quests>0 then append(BT.Lf("journal_orders",quests)) end
        for _,note in ipairs(p.notes) do
          if note.kind~="place" and note.kind~="quest" and note.kind~="foe" then
            append((note.text:gsub("^%d+:%d+%s*",""):gsub("\n.*",""):gsub("×","x")))
          end
        end
        prose:SetText(story)
        if prose.IsTruncated and prose:IsTruncated() then prose:SetText(first and first.place or "") end
      end
    end
    local cw=p.mapID and w-mw-18 or w
    local y=math.max(0,math.floor((h-p.height)/2))
    for i,note in ipairs(p.notes) do
      local c=cards[i] or card(i)
      c.box:ClearAllPoints();c.box:SetPoint("TOPLEFT",p.mapID and not flip and mw+18 or 0,-y)
      c.box:SetSize(cw,note.height);c.box:Show()
      local event=note.events[#note.events]
      if p.mapID and map.landmarks then event=map.landmarks[event] or event end
      if p.mapID and map.project and event.x and event.y and c.box.CreateLine then
        c.thread=connect(map,c.box,flip,event,c.thread)
      end
      local loot=note.kind=="loot" and note.events[1]
      local inset=note.inset or 0
      local top=loot and inset==0 and 41 or 9
      c.label:ClearAllPoints();c.label:SetPoint("TOPLEFT",8+inset,-top)
      c.label:SetSize(cw-21-inset,note.height-top+2)
      c.label:SetJustifyV(inset>0 and "MIDDLE" or "TOP")
      c.label:SetText((note.text:gsub("×","x")))
      c.icon:ClearAllPoints()
      c.half:Hide();c.second:Hide()
      c.base:SetColorTexture(1,.957,.815,1)
      c.label:SetTextColor(.19,.105,.045)
      if loot then
        local colors={[0]={.72,.69,.66},[1]={1,.98,.91},[2]={.52,.88,.44},[3]={.42,.71,1},
          [4]={.77,.54,.98},[5]={1,.65,.28},[6]={.96,.83,.42},[7]={.48,.91,1}}
        local width=cw/#note.events
        local index=0
        for i,drop in ipairs(note.events) do
          local paper=i==1 and c.base or c.half
          if i==2 then paper:SetWidth(width);paper:Show() end
          paper:SetColorTexture(unpack(colors[drop.quality] or {1,.957,.815}))
          local icon=i==1 and c.icon or c.second
          local offset=(i-1)*width
          icon:ClearAllPoints();icon:SetSize(27,27);icon:SetPoint("TOPLEFT",offset+8,inset>0 and -(note.height-27)/2 or -10)
          icon:SetTexture(drop.icon or BT.U(C_Item and C_Item.GetItemIconByID or GetItemIcon,drop.value) or 134400)
          icon:Show()
          for n=1,math.min((drop.kills or 0)>1 and drop.kills or 0,math.floor((width-48)/18)*5) do
            index=index+1
            local line=c.tallies[index] or c.box:CreateTexture(nil,"ARTWORK");c.tallies[index]=line
            local col=(n-1)%5
            line:SetSize(col==4 and 2 or 1.4,col==4 and 19 or 14)
            line:SetColorTexture(.22,.105,.045,.95)
            line:ClearAllPoints()
            line:SetPoint("CENTER",c.box,"TOPLEFT",offset+44+math.floor((n-1)/5)*18+(col==4 and 5 or col*3),-23)
            call(line,"SetRotation",col==4 and -1.05 or -.12);line:Show()
          end
        end
      else
        c.label:SetTextColor(.23,.13,.075)
        c.icon:Hide()
      end
      if note.npc then
        if not c.model then
          local ok,m=global(CreateFrame,"PlayerModel",nil,c.box)
          if ok and m then
            c.model=m;m:SetSize(52,51);m:SetPoint("LEFT",4,0);m:EnableMouse(false)
            call(m,"SetScript","OnModelLoaded",function(o) ink(o,1.32) end)
          end
        end
        if c.model and call(c.model,"SetCreature",note.npc) then ink(c.model,1.32);c.model:Show() end
      end
      y=y+note.height+8
    end
  end
  f:Hide()
  return f
end

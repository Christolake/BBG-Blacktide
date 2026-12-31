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
  if crop then scale=math.min(scale*1.14,math.max(w/lw,h/lh)) end
  local ox,oy=(w-lw*scale)/2,(h-lh*scale)/2
  if focus and focus.x>=0 and focus.x<=1 and focus.y>=0 and focus.y<=1 then
    scale=math.max(w/lw,h/lh)*3.6
    ox=math.max(w-lw*scale,math.min(0,w/2-focus.x*lw*scale))
    oy=math.max(h-lh*scale,math.min(0,h/2-focus.y*lh*scale))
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
  return out
end
local function ink(model)
  local ok,light=pcall(function()
    return {omnidirectional=false,point=CreateVector3D(0,0,-1),
      ambientIntensity=0,ambientColor=CreateColor(0,0,0),
      diffuseIntensity=0,diffuseColor=CreateColor(0,0,0)}
  end)
  if not ok then return false end
  call(model,"SetPortraitZoom",0)
  call(model,"SetCamDistanceScale",1)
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
  function f:Clear()
    for _,t in ipairs(tiles) do t:Hide();t:SetTexture(nil) end
    for _,c in ipairs(cards) do clear(c) end
    note:SetText("");self:Hide()
  end
  function f:ShowEntry(r,compact)
    self:Clear()
    if not r then return end
    local count=#(r.objectives or {})
    local withMap=(r.mapID or 0)>0
    local side=compact and count>0 and withMap
    map:SetShown(withMap)
    map:ClearAllPoints()
    map:SetScale(side and .64 or 1)
    map:SetPoint(side and "LEFT" or "TOP",0,side and 0 or -9)
    map:SetHeight(compact and 150 or count>0 and 214 or 288)
    local list=A.MapTiles(r.mapID,300,map:GetHeight(),true,r.focus)
    mount(list)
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

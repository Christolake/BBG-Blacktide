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
-- Compute a bounded map from the client's own map textures, not network data.
function A.MapTiles(id,w,h)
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
  local ox,oy=(w-lw*scale)/2,(h-lh*scale)/2
  local out={}
  for y=0,rows-1 do for x=0,cols-1 do
    local file=files[y*cols+x+1]
    if not number(file,1,2147483647) then return nil end
    local cw,ch=math.min(tw,lw-x*tw),math.min(th,lh-y*th)
    out[#out+1]={file=file,x=ox+x*tw*scale,y=oy+y*th*scale,w=cw*scale,h=ch*scale,u=cw/tw,v=ch/th}
  end end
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
  local f=CreateFrame("Frame",nil,parent);f:SetSize(460,284);f:Hide()
  local map=CreateFrame("Frame",nil,f);map:SetSize(440,164);map:SetPoint("TOP",0,-9)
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
  local function mount(list)
    local left,top,right,bottom=440,164,0,0
    for _,p in ipairs(list or {}) do
      left=math.min(left,p.x);top=math.min(top,p.y)
      right=math.max(right,p.x+p.w);bottom=math.max(bottom,p.y+p.h)
    end
    if not list then left,top,right,bottom=70,17,370,147 end
    for _,t in ipairs({shadow,paper}) do t:ClearAllPoints() end
    shadow:SetPoint("TOPLEFT",left-3,-top+3);shadow:SetSize(right-left+14,bottom-top+14)
    paper:SetPoint("TOPLEFT",left-6,-top+6);paper:SetSize(right-left+12,bottom-top+12)
    for i,t in ipairs(tapes) do
      t:ClearAllPoints();t:SetPoint("CENTER",map,"TOPLEFT",i==1 and left+18 or right-18,-top+3);t:Show()
    end
  end
  local note=BT.UI.Text(map,BT.Font("GameFontHighlightSmall"));note:SetPoint("CENTER");note:SetTextColor(.28,.17,.09);note:SetShadowColor(0,0,0,0)
  local tiles,cards={},{}
  for i=1,4 do
    local panel=CreateFrame("Frame",nil,f);panel:SetSize(110,100);panel:SetPoint("TOPLEFT",(i-1)*115,-180)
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
  function f:ShowEntry(r)
    self:Clear()
    if not r then return end
    local list=A.MapTiles(r.mapID,440,164)
    mount(list)
    if list then
      for i,p in ipairs(list) do
        local t=tiles[i] or map:CreateTexture(nil,"ARTWORK");tiles[i]=t
        t:ClearAllPoints();t:SetPoint("TOPLEFT",p.x,-p.y);t:SetSize(p.w,p.h)
        t:SetTexture(p.file);t:SetTexCoord(0,p.u,0,p.v);t:SetVertexColor(.86,.76,.58);t:Show()
      end
    else note:SetText(BT.L.lore_no_map) end
    for i,c in ipairs(cards) do showCreature(c,(r.objectives or {})[i]) end
    self:Show()
  end
  return f
end

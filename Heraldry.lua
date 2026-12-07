local ADDON, BT = ...
-- Reusable cosmetic engine. No guild permissions, transport or storage.
local H = {}
BT.Heraldry = H
H.Shapes = {"shield","round","banner","triangle","diamond","kite"}
H.Materials = {"iron","oak","leather","cloth","bronze","obsidian"}
H.Fonts = {"imperial","ancient","warrior"}
H.LabelPositions = {"bottom","top"}
H.LabelSizes = {"small","normal","large"}
H.FontFiles = {imperial="Fonts\\MORPHEUS.TTF",ancient="Fonts\\SKURRI.TTF",warrior="Fonts\\FRIZQT__.TTF"}
local root = "Interface\\AddOns\\"..ADDON.."\\Media\\"
local sheet = "Interface\\GuildFrame\\GuildEmblemsLG_01"
local function oneOf(value, list, fallback)
  for _,v in ipairs(list) do if value==v then return v end end
  return fallback
end
function H.Color(value)
  if type(value)~="string" then return nil end
  value=value:gsub("^#","")
  return #value==6 and value:match("^%x+$") and value:upper() or nil
end
local function rgb(s)
  return tonumber(s:sub(1,2),16)/255, tonumber(s:sub(3,4),16)/255, tonumber(s:sub(5,6),16)/255
end
-- Keep UTF-8 letters intact; strip control characters and WoW escape marker.
function H.Text(s)
  if type(s)~="string" then return "" end
  s=s:gsub("[%c|]","")
  local out,length={},0
  for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if #ch<=4 then length=length+1;if length>24 then break end;out[#out+1]=ch end
  end
  return table.concat(out)
end
function H.Tabard(data)
  if type(data)~="table" then return nil end
  local n=tonumber(data.style)
  if not n or n~=math.floor(n) or n<0 or n>255 then return nil end
  return {style=n,bg=H.Color(data.bg),bd=H.Color(data.bd),ec=H.Color(data.ec)}
end
function H.Normalize(design)
  design=type(design)=="table" and design or {}
  return {shape=oneOf(design.shape,H.Shapes,"shield"),material=oneOf(design.material,H.Materials,"iron"),
    font=oneOf(design.font,H.Fonts,"imperial"),source=oneOf(design.source,{"tabard","kraken","sun"},"tabard"),
    bg=H.Color(design.bg),bd=H.Color(design.bd),ec=H.Color(design.ec),
    lettering=H.Color(design.lettering) or "FFE8C2",
    labelPos=oneOf(design.labelPos,H.LabelPositions,"bottom"),labelSize=oneOf(design.labelSize,H.LabelSizes,"normal"),
    text=H.Text(design.text),label=design.label~=false,rivets=design.rivets~=false,relief=design.relief~=false}
end
function H.Resolve(design, tabard)
  local d=H.Normalize(design)
  local t=H.Tabard(tabard)
  local sample=d.source=="sun" and {bg="252429",bd="C5AD67",ec="FFD87A"} or {bg="35353A",bd="A43A44",ec="EEE7D9"}
  local base=d.source=="tabard" and t or nil
  d.bg=d.bg or (base and base.bg) or sample.bg
  d.bd=d.bd or (base and base.bd) or sample.bd
  d.ec=d.ec or (base and base.ec) or sample.ec
  d.style=base and base.style or nil
  d.fallback=d.source=="tabard" and not base
  return d
end
local function layer(frame, sub)
  local t=frame:CreateTexture(nil,"ARTWORK",nil,sub)
  t:SetAllPoints(frame)
  return t
end
-- The caller owns the frame and decides which entity supplies a tabard.
function H.Create(parent,size)
  local f=CreateFrame("Frame",nil,parent)
  f:SetSize(size,size)
  f.body=layer(f,-5);f.rim=layer(f,-4);f.rivets=layer(f,-3)
  f.shadow=layer(f,-2);f.light=layer(f,-1);f.emblem=layer(f,0)
  f.plaque=layer(f,1)
  f.plaque:ClearAllPoints();f.plaque:SetPoint("BOTTOM",0,size*.035);f.plaque:SetSize(size*.86,size*.14)
  f.plaque:SetColorTexture(.035,.025,.025,.88)
  f.label=f:CreateFontString(nil,"OVERLAY","GameFontNormal")
  f.label:SetPoint("CENTER",f.plaque);f.label:SetWidth(size*.84);f.label:SetWordWrap(false)
  f.label:SetShadowColor(0,0,0,1);f.label:SetShadowOffset(1,-1)
  f.crestSize=size
  return f
end
local function icon(t,d)
  if d.style~=nil then
    local x,y=(d.style%16)/16,math.floor(d.style/16)/16
    t:SetTexture(sheet);t:SetTexCoord(x,x+1/16,y,y+1/16)
  else
    t:SetTexture(root.."pins\\"..(d.source=="sun" and "inti" or "kraken"));t:SetTexCoord(0,1,0,1)
  end
end
function H.Render(f,design,tabard)
  local d=H.Resolve(design,tabard)
  local p=root.."Heraldry\\"..d.shape.."_"
  f.body:SetTexture(p..d.material);f.body:SetVertexColor(rgb(d.bg))
  f.rim:SetTexture(p.."rim");f.rim:SetVertexColor(rgb(d.bd))
  f.rivets:SetTexture(p.."rivets");f.rivets:SetShown(d.rivets)
  local scale=d.shape=="triangle" and .37 or d.shape=="diamond" and .45 or d.shape=="kite" and .43 or .55
  local h=f.crestSize*scale
  local y=d.shape=="triangle" and -f.crestSize*.12 or 0
  for _,entry in ipairs({{f.shadow,2,-2},{f.light,-1,1},{f.emblem,0,0}}) do
    local t=entry[1];icon(t,d);t:ClearAllPoints();t:SetSize(h*.875,h)
    t:SetPoint("CENTER",f,"CENTER",entry[2],y+entry[3])
  end
  f.emblem:SetVertexColor(rgb(d.ec))
  f.shadow:SetVertexColor(0,0,0,.85);f.light:SetVertexColor(1,1,1,.45)
  f.shadow:SetShown(d.relief);f.light:SetShown(d.relief)
  f.label:SetText(d.text)
  local font=H.FontFiles[d.font]
  local mul=d.labelSize=="small" and .8 or d.labelSize=="large" and 1.2 or 1
  local size=math.max(8,math.min(28,f.crestSize*.075*mul,f.crestSize*1.28/math.max(8,#d.text)))
  local ok,result=pcall(f.label.SetFont,f.label,font,size,"OUTLINE")
  if not ok or not result then f.label:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",size,"OUTLINE") end
  f.plaque:ClearAllPoints()
  f.plaque:SetPoint(d.labelPos=="top" and "TOP" or "BOTTOM",0,(d.labelPos=="top" and -1 or 1)*f.crestSize*.035)
  f.label:SetTextColor(rgb(d.lettering))
  f.label:SetShown(d.label and d.text~="");f.plaque:SetShown(d.label and d.text~="")
  return d
end

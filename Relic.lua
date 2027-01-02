local ADDON, BT = ...
-- A nearby note may borrow an idle navigation slot. Manual previews never own a pin.
local R, UI, L = {}, BT.UI, BT.L
BT.Relic = R
local media = "Interface\\AddOns\\"..ADDON.."\\Media\\"
local files = {243438, 198451, 243446}
local orb, scene, actor, fallback, ring, driver
local active, tracked, index, size = false, false, 1, 1
local elapsed, clock, pending, bounds, warned
local owned, dismissed, nearby, target, diagnostic
local stage, borrowed, lostAt, hiddenNear, invalidAt
local retryAt, delay = 0, 1

-- Use the existing proximity ticker. Never re-create a waypoint every frame.
local function backoff()
  retryAt=GetTime()+delay
  delay=math.min(12,delay*2)
end
local function point()
  local p=C_Map.GetUserWaypoint()
  if not p or not p.position then return end
  local v=p.position
  local x,y=v.x,v.y
  if not x and v.GetXY then x,y=v:GetXY() end
  if not x or not y then return end
  return {mapID=p.uiMapID,x=x,y=y}
end

-- Compare the actual, possibly rounded, returned pin on subsequent frames.
local function matches(ref)
  local p=point()
  return p and p.mapID==ref.mapID and math.abs(p.x-ref.x)<1e-6 and math.abs(p.y-ref.y)<1e-6
end
local function release()
  local ref=owned
  owned=nil
  if ref then
    pcall(function()
      if not matches(ref) then return end
      -- Clear the tracking slot before the pin. Some clients retain a
      -- waypoint tracking state even after the underlying point is gone.
      if C_SuperTrack.IsSuperTrackingUserWaypoint() then
        pcall(C_SuperTrack.SetSuperTrackedUserWaypoint,false)
      end
      if matches(ref) then C_Map.ClearUserWaypoint() end
    end)
  end
end
local function world(ref)
  local api=BT.PlacedNotes.api
  if api then return api.WorldPosition(ref.mapID,ref.x,ref.y) end
end
local function closeTo(p,note)
  if not p then return false end
  if p.mapID==note.mapID and math.abs(p.x-note.x)<1e-6 and math.abs(p.y-note.y)<1e-6 then return true end
  local a,x,y=world(p)
  local b,u,v=world(note)
  return a and a==b and (x-u)^2+(y-v)^2<=1
end

-- Convert through world yards when a subzone cannot own a waypoint.
local function parentPoint(ref)
  local info=C_Map.GetMapInfo and C_Map.GetMapInfo(ref.mapID)
  local id=info and info.parentMapID
  if not id or id<=0 or id==ref.mapID then return end
  local a,x,y=world(ref)
  local b,n,w=world({mapID=id,x=0,y=0})
  local c,s,e=world({mapID=id,x=1,y=1})
  if not a or a~=b or a~=c or s==n or e==w then return end
  local u,v=(y-w)/(e-w),(x-n)/(s-n)
  if u>=0 and u<=1 and v>=0 and v<=1 then return {mapID=id,x=u,y=v} end
end

local function claim(note)
  stage="C_Navigation.GetFrame"
  if not (C_Navigation and C_Navigation.GetFrame) then return "relic_unavailable" end
  stage="C_Map.GetUserWaypoint"
  if C_Map.GetUserWaypoint() then
    local current=point()
    if closeTo(current,note) and C_SuperTrack.IsSuperTrackingUserWaypoint() then
      borrowed=current
      return true
    end
    return "relic_busy"
  end
  stage="C_SuperTrack"
  if not (C_Map.ClearUserWaypoint and C_SuperTrack.SetSuperTrackedUserWaypoint) then return "relic_unavailable" end
  if C_SuperTrack.IsSuperTrackingAnything then
    if C_SuperTrack.IsSuperTrackingAnything()~=false then return "relic_busy" end
  elseif not C_SuperTrack.GetHighestPrioritySuperTrackingType
    or C_SuperTrack.GetHighestPrioritySuperTrackingType()~=nil then return "relic_busy" end
  local ref=note
  for level=1,4 do
    stage="CanSetUserWaypointOnMap "..ref.mapID
    if not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(ref.mapID) then
      stage="UiMapPoint "..ref.mapID
      local wp=UiMapPoint.CreateFromCoordinates(ref.mapID,ref.x,ref.y)
      stage="SetUserWaypoint "..ref.mapID
      if wp then
        C_Map.SetUserWaypoint(wp)
        local actual=point()
        if actual then
          stage="GetUserWaypoint "..actual.mapID
          if not closeTo(actual,note) then return "relic_unavailable" end
          owned=actual
          stage="SetSuperTrackedUserWaypoint"
          C_SuperTrack.SetSuperTrackedUserWaypoint(true)
          return true
        end
      end
    end
    if C_Map.GetUserWaypoint() then break end
    ref=parentPoint(ref)
    if not ref then break end
  end
  return "relic_unavailable"
end
local function report()
  BT.Print(L.relic_unavailable.." ["..(stage or "?").."]")
end
local function flat()
  pending, bounds = nil, nil
  if scene then scene:Hide() end
  fallback:Show()
  if active and not warned then warned=true; BT.Print(L.relic_flat) end
end

-- The scroll has a fixed world heading. Estimate its viewing angle from
-- the line of sight and the horizontal displacement of the tracked marker.
local azimuth, elevation, targetWorld = .75, .58, nil
local function visual()
  local pn=BT.PlacedNotes
  return (pn.Visual or pn.Nearest)()
end
-- User-measured relative relief, in yards. The origin (the note) has zero
-- correction. Only a small local patch around each observation is trusted.
local terrainKey,patch,nextSample,desired,shift,rangeNow,editing
local function position()
  local note,east,north,r=visual()
  if note~=target or not r then return end
  if UnitPosition and targetWorld then
    local ok,n,w,_,map=pcall(UnitPosition,"player")
    if ok and not (issecretvalue and (issecretvalue(n) or issecretvalue(w) or issecretvalue(map)))
      and type(n)=="number" and type(w)=="number" and map==targetWorld.map then
      north,east=targetWorld.n-n,w-targetWorld.w
      r=math.sqrt(north*north+east*east)
    end
  end
  if east and north then return east,north,r end
end

-- Approximate ridge at Thorium Point, normalized zone coordinates, yards.
-- Smoothly taper to the surrounding ground outside the observed crest.
local function ramp(t)
  t=math.max(0,math.min(1,t))
  return t*t*(3-2*t)
end
local ground={
  [1427]=function(x,y)
    return 2.8*ramp((x-.342)/.004)*ramp((.3515-x)/.003)
      *ramp((y-.280)/.004)*ramp((.290-y)/.0045)
  end,
}
function R.TerrainDelta(note,map,x,y)
  local height=ground[map]
  if not height or map~=note.mapID or not x or not y then return 0 end
  return height(note.x,note.y)-height(x,y)
end

-- Optional runtime adapter. Studio owns its zone packs and their lifetime.
local function prepareTerrain(point)
  local studio=_G.AtmoStudio
  if not point or type(studio)~="table" or type(studio.Terrain)~="function" then return end
  if InCombatLockdown and InCombatLockdown() then return end
  if type(studio.EnterZone)=="function" then pcall(studio.EnterZone) end
  point.studio=studio
end

function R.StudioDelta(point,east,north)
  local studio=point and point.studio
  if not studio then return end
  if not point.height or point.layer~=studio.within then
    local ok,h=pcall(studio.Terrain,point.map,point.n,point.w)
    if not ok or type(h)~="number" then return end
    point.height,point.layer,point.last=h,studio.within,nil
  end
  if point.last and east==point.east and north==point.north then return point.last end
  local ok,h=pcall(studio.Terrain,point.map,point.n-north,point.w+east)
  if not ok or type(h)~="number" then return end
  local delta=point.height-h
  if delta~=delta or math.abs(delta)>500 then return end
  point.east,point.north,point.last=east,north,delta
  return delta
end

-- Approximate sight from eye height to the floating scroll. Only probe
-- terrain between them, with a bounded number of queries per movement.
function R.HillBlocks(point,east,north,r)
  if r<5 or not point or not point.studio then return false end
  local dz=R.StudioDelta(point,east,north)
  if not dz then return false end
  local steps=math.min(10,math.ceil(r/3))
  for i=1,steps-1 do
    local t=i/steps
    local ok,z=pcall(point.studio.Terrain,point.map,point.n-north*t,point.w+east*t)
    if ok and type(z)=="number" and z>point.height-dz*t+1.9 then return true end
  end
  return false
end

local targetHill,blocked,nextSight,lastEast,lastNorth,haze
function R.Clarity(yards)
  return ramp((40-yards)/25)
end
function R.ScrollModel()
  return files[index]
end

local function terrainStatus()
  local x,y=position()
  local delta=x and R.StudioDelta(targetWorld,x,y)
  BT.Print("Atmosphere Studio  "..(delta and ("dZ %+.2f yd"):format(delta) or "N/A"))
end

local function relief(x,y,r)
  if r<.5 then return 0 end
  local base=R.StudioDelta(targetWorld,x,y)
  local api=BT.PlacedNotes and BT.PlacedNotes.api
  if not base and ground[target.mapID] and api and api.PlayerMapPosition then
    base=R.TerrainDelta(target,api.PlayerMapPosition())
  end
  base=base or 0
  if not patch then return base end
  local sum,weight=0,0
  for _,p in ipairs(patch) do
    local d2=(x-p.x)^2+(y-p.y)^2
    if d2<.01 then return p.z end
    local along=(x*p.x+y*p.y)/(p.x*p.x+p.y*p.y)
    if along>0 and d2<900 then
      local w=(1-d2/900)^2/d2
      sum=sum+w*p.z*math.min(1,along)
      weight=weight+w
    end
  end
  return (sum+base/900)/(weight+1/900)
end

function R.Adjust(step)
  if not target or not terrainKey or not BT.db or (step~=0 and not orb:IsShown()) then
    BT.Print(L.relic_none);return
  end
  local db=BT.db.relicRelief
  if step==0 then
    if db then db[terrainKey]=nil end
    patch=nil;desired=0;nextSample=0
    BT.Print(L.relic_reset);return
  end
  local x,y,r=position()
  if not r or r<2 or r>65 then BT.Print(L.relic_wait);return end
  local z=math.max(-40,math.min(40,relief(x,y,r)+step*.5))
  if not patch then
    db=db or {}
    BT.db.relicRelief=db
    local count,oldest=0,nil
    for key,row in pairs(db) do
      count=count+1
      if not oldest or row.at<db[oldest].at then oldest=key end
    end
    if count>=32 then db[oldest]=nil end
    patch={}
    db[terrainKey]=patch
  end
  for i=#patch,1,-1 do
    local p=patch[i]
    if (x-p.x)^2+(y-p.y)^2<4 then table.remove(patch,i) end
  end
  if #patch>=12 then table.remove(patch,1) end
  patch[#patch+1]={x=x,y=y,z=z}
  patch.at=BT.Now()
  desired=z;nextSample=0
end

-- A targeted or hovered creature may have a usable world position. Probe
-- just these two units, never scan the entire set of nameplates.
local function intervenes(unit,east,north,r)
  if not UnitExists or not UnitExists(unit) or not UnitPosition or not targetWorld then return false end
  local n,w,_,map=UnitPosition(unit)
  if issecretvalue and (issecretvalue(n) or issecretvalue(w) or issecretvalue(map)) then return false end
  if not n or not w or map~=targetWorld.map then return false end
  local x,y=targetWorld.w-w+east,n-targetWorld.n+north
  local along=(x*east+y*north)/r
  return along>1 and along<r-.5 and math.abs(x*north-y*east)<1.2*r
end

local obstacleUnits={"target","mouseover"}
local function view(px,py)
  if not target then return end
  local east,north,r=position()
  if not r then return end
  rangeNow=r
  if clock>=nextSight then
    nextSight=clock+.2
    if east~=lastEast or north~=lastNorth then
      lastEast,lastNorth=east,north
      targetHill=R.HillBlocks(targetWorld,east,north,r)
    end
    blocked=targetHill
    if not blocked and r>2 then
      for _,unit in ipairs(obstacleUnits) do
        local ok,inside=pcall(intervenes,unit,east,north,r)
        if ok and inside then blocked=true;break end
      end
    end
  end
  if clock>=nextSample then
    desired=relief(east,north,r)
    nextSample=clock+((ground[target.mapID] or (targetWorld and targetWorld.studio)) and .08 or .2)
  end
  if r<.5 then return end
  local width,height=UIParent:GetWidth(),UIParent:GetHeight()
  local zoom=GetCameraZoom and GetCameraZoom() or 0
  local fov=tonumber(GetCVar and GetCVar("cameraFov") or "") or 90
  local focal=height*1.02/math.tan(math.rad(math.max(40,math.min(130,fov)))/2)
  local dx=(px-width/2)/focal
  local dy=(py-height/2)/focal
  local yaw=math.atan2(-east,north)
  -- With the camera behind the player, the off-axis ray passes to one
  -- side of the player by zoom * sin(ray angle). Clamp near the pivot.
  local side=zoom*dx/math.sqrt(1+dx*dx+dy*dy)
  azimuth=yaw+math.asin(math.max(-1,math.min(1,side/r)))
  elevation=math.max(.1,math.min(.93,.36-dy))
  -- Convert relative yards to screen units with the same focal length as the scroll.
  return focal*math.sqrt(1-elevation*elevation)
end
local function aim()
  local x,y = math.cos(azimuth),math.sin(azimuth)
  local z = elevation
  local h = math.sqrt(1-z*z)
  local d = bounds[4]
  scene:SetCameraPosition(bounds[1]-x*h*d,bounds[2]-y*h*d,bounds[3]+z*d)
  scene:SetCameraOrientationByAxisVectors(x*h,y*h,-z,y,-x,0,x*z,y*z,h)
end
local function fit()
  local x,y,z,u,v,w = actor:GetActiveBoundingBox()
  if not (x and y and z and u and v and w) then return end
  local diagonal = math.sqrt((u-x)^2+(v-y)^2+(w-z)^2)
  if not (diagonal>.001 and diagonal<1000) then return end
  bounds={(x+u)/2,(y+v)/2,(z+w)/2,diagonal*1.46}
  aim()
  pending=nil
  fallback:Hide()
  scene:SetAlpha(1)
end
local function load()
  if not scene then
    scene=CreateFrame("ModelScene",nil,orb)
    scene:SetSize(126,126); scene:SetPoint("CENTER"); scene:EnableMouse(false)
    scene:SetCameraFieldOfView(.83)
    scene:SetCameraNearClip(.001); scene:SetCameraFarClip(3000)
  end
  if not actor then actor=scene:CreateActor() end
  actor:ClearModel()
  scene:SetAlpha(0); scene:Show()
  pending=clock
  if actor:SetModelByFileID(files[index])==false then flat() end
end
local function selectModel()
  bounds,pending=nil,nil
  fallback:Show()
  if not pcall(load) then flat() end
end

-- A clamped arrow at the screen edge is not a valid point in the world.
local function anchor()
  local ref=owned or borrowed
  if ref and not matches(ref) then return false end
  stage="IsSuperTrackingUserWaypoint"
  if not C_SuperTrack.IsSuperTrackingUserWaypoint() then return false end
  local nav=C_Navigation
  stage="HasValidScreenPosition"
  if nav.HasValidScreenPosition and not nav.HasValidScreenPosition() then return true end
  stage="WasClampedToScreen"
  if nav.WasClampedToScreen and nav.WasClampedToScreen() then return true end
  stage="C_Navigation.GetFrame"
  local frame=nav.GetFrame()
  if not frame then return true end
  local x,y=frame:GetCenter()
  if not x or not y then return true end
  stage="GetCenter"
  local scale=frame:GetEffectiveScale()/UIParent:GetEffectiveScale()
  local yards
  if nav.GetDistance then
    local ok,d=pcall(nav.GetDistance)
    if ok and not (issecretvalue and issecretvalue(d)) then yards=d end
  end
  local s=type(yards)=="number" and math.max(.38,math.min(1,14/math.max(1,yards))) or 1
  return true,x*scale,y*scale,s
end
-- Navigation loss, zoning and combat are temporary. Only an explicit
-- dismissal suppresses the note until the next visit.
local function stop()
  target,borrowed,lostAt,hiddenNear,invalidAt,targetWorld=nil,nil,nil,nil,nil,nil
  release()
  active=false
  terrainKey,patch,editing=nil,nil,nil
  if not driver then return end
  driver:Hide(); orb:Hide(); orb:SetAlpha(1)
  if actor then pcall(actor.ClearModel,actor) end
  pending,bounds=nil,nil
end
function R.Stop()
  dismissed=nearby
  stop()
  if BT.PlacedNotes and BT.PlacedNotes.EndTest then BT.PlacedNotes.EndTest() end
end
local function interrupted()
  stop()
  backoff()
end
-- UI models do not share the world depth buffer. Protect the player's
-- projected silhouette, including a little extra room when mounted.
function R.PlayerClearance(x,y,w,h,zoom,size,mounted)
  local body=h/math.max(6,zoom+3)
  local radius=62*size
  local dx=math.max(0,math.abs(x-w*.5)-body*(mounted and 1 or .6))
  local dy=math.max(0,math.abs(y-h*.47)-body*(mounted and 1.75 or 1.15))
  return ramp((math.sqrt(dx*dx+dy*dy)-radius)/math.max(16,radius*.65))
end

local function update(_,dt)
  if not active then return end
  if UI.InFight() or (InCombatLockdown and InCombatLockdown()) then stop();return end
  elapsed=elapsed+dt
  if elapsed<1/40 then return end
  local frameTime=elapsed
  clock=clock+elapsed;elapsed=0
  local x,y,s,lift,clarity=0,0,1,nil,1
  if tracked then
    local ok,valid,px,py,k=pcall(anchor)
    if not ok or not valid then
      if target then
        orb:Hide()
        lostAt=lostAt or clock
        if clock-lostAt<.8 then return end
        interrupted()
        if diagnostic then report() end
      else
        stop()
        BT.Print(L.relic_pin)
      end
      return
    end
    lostAt=nil
    if not px then
      orb:Hide()
      if stage=="WasClampedToScreen" then invalidAt=nil end
      if target and owned and stage~="WasClampedToScreen" then
        invalidAt=invalidAt or clock
        local _,_,_,yards=visual()
        if yards and yards<=3 then hiddenNear=true end
        if yards and yards>=4 and (hiddenNear or clock-invalidAt>=4) then
          interrupted()
          return
        end
      end
      if diagnostic and clock>diagnostic then report();diagnostic=nil end
      return
    end
    diagnostic,hiddenNear,invalidAt=nil,nil,nil
    retryAt,delay=0,1
    local projected,focal
    if target then projected,focal=pcall(view,px,py) end
    x,y,s=px,py,k
    if target then
      -- Navigation distance alone stays constant when the camera zooms.
      -- Estimate depth from player range and camera boom, in yards.
      local _,_,_,range=visual()
      local zoom=GetCameraZoom and GetCameraZoom() or 0
      if issecretvalue and issecretvalue(zoom) then zoom=0 end
      range=rangeNow or range
      if blocked or (range and range>40) then orb:Hide();return end
      clarity=R.Clarity(range or 15)
      local depth=math.max(1,(range or 10)+zoom)
      shift=shift+(desired-shift)*(1-math.exp(-frameTime*12))
      if projected and focal then
        -- At close range retain a readable clearance above the player.
        local unit=focal/math.max(10,depth)
        lift=math.max(14,math.min(78,1.6*unit))+shift*unit
        if editing then
          lift=math.min(UIParent:GetHeight()-py-24,math.max(24-py,lift))
        elseif py+lift<0 or py+lift>UIParent:GetHeight() then orb:Hide();return end
      end
      s=math.max(.38,math.min(.78,22/(depth+18)))
      local w,h=UIParent:GetWidth(),UIParent:GetHeight()
      local centre=R.PlayerClearance(x,y+(lift or 86*s)+5*s*math.sin(clock*1.85),
        w,h,zoom,s,IsMounted and IsMounted())
      if centre==0 then orb:Hide();return end
      local fade=math.max(.25,math.min(1,((range or 10)-.5)/3))
      orb:SetAlpha(fade*centre*(.22+.78*clarity))
    end
  end
  if not target then s=s*size end
  orb:SetScale(s)
  orb:ClearAllPoints()
  local origin=tracked and "BOTTOMLEFT" or "CENTER"
  orb:SetPoint("CENTER",UIParent,origin,x/s,y/s+(lift and lift/s or tracked and 86 or 55)+5*math.sin(clock*1.85))
  orb:Show()
  -- Crossfade fine detail into a soft halo without rendering extra models.
  ring:SetAlpha((.94+.06*math.sin(clock*1.85))*(.12+.88*clarity))
  haze:SetAlpha((1-clarity)*.9)
  fallback:SetAlpha(.08+.92*clarity)
  if pending then
    if not pcall(fit) or (pending and clock-pending>4) then flat() end
  elseif bounds and not pcall(aim) then flat() end
  if scene and bounds then scene:SetAlpha(.08+.92*clarity) end
end
local function build()
  driver=CreateFrame("Frame",nil,UIParent)
  driver:Hide();driver:SetScript("OnUpdate",function(frame,dt)
    local timer=BT.PerfStart and BT.PerfStart()
    update(frame,dt)
    if timer then BT.PerfEnd("Relic.Update",timer) end
  end)
  orb=CreateFrame("Button",ADDON.."RelicPreview",UIParent)
  orb:SetHitRectInsets(30,30,30,30)
  orb:SetSize(180,180);orb:SetFrameStrata("MEDIUM");orb:Hide()
  fallback=orb:CreateTexture(nil,"ARTWORK")
  fallback:SetPoint("CENTER");fallback:SetSize(88,88)
  fallback:SetTexture(media.."bountyRolledScroll")
  local glass=CreateFrame("Frame",nil,orb)
  glass:SetAllPoints();glass:SetFrameLevel(orb:GetFrameLevel()+6);glass:EnableMouse(false)
  haze=glass:CreateTexture(nil,"ARTWORK")
  haze:SetPoint("CENTER");haze:SetSize(172,172)
  haze:SetTexture(media.."fx\\glow");haze:SetVertexColor(.52,.91,1)
  ring=glass:CreateTexture(nil,"OVERLAY")
  ring:SetAllPoints();ring:SetTexture(media.."relicOrb")
  orb:RegisterForClicks("LeftButtonUp","RightButtonUp")
  orb:SetScript("OnClick",function(_,button)
    if button=="RightButton" then R.Stop();return end
    if target then
      if BT.PlacedNotes.Nearest()==target then BT.PlacedNotesUI.Read() else BT.Print(L.relic_preview) end
      return
    end
    index=index%#files+1
    selectModel()
  end)
  orb:EnableMouseWheel(true)
  orb:SetScript("OnMouseWheel",function(_,d)
    if target then
      if editing then R.Adjust(d) end
    else size=math.min(1.8,math.max(.55,size+d*.1)) end
  end)
  BT.On("PLAYER_LOGOUT",stop)
  BT.On("PLAYER_LEAVING_WORLD",stop)
  BT.On("PLAYER_REGEN_DISABLED",stop)
  BT.On("ZONE_CHANGED_NEW_AREA",stop)
end
local function start(pin,note,explicit)
  azimuth,elevation=.75,.58
  diagnostic=explicit and 3 or nil
  if not driver then build() end
  active,tracked,elapsed,clock,warned=true,pin,0,0,false
  target=note
  editing=explicit and note~=nil
  terrainKey=note and string.format("%d:%.6f:%.6f",note.mapID,note.x,note.y)
  patch=terrainKey and BT.db and BT.db.relicRelief and BT.db.relicRelief[terrainKey]
  blocked,nextSight,lastEast,lastNorth=false,0,nil,nil
  nextSample,desired,shift,rangeNow=0,0,0,nil
  targetWorld=nil
  if note then
    local ok,map,n,w=pcall(world,note)
    if ok and map and n and w then targetWorld={map=map,n=n,w=w} end
  end
  prepareTerrain(targetWorld)
  if editing then terrainStatus();BT.Print(L.relic_calibrate) end
  orb:EnableMouseWheel(not note or editing)
  if not note then BT.Print(L.relic_hint) end
  selectModel()
  driver:Show()
  if note then orb:Hide() else update(driver,.03) end
  return orb
end

function R.Follows(note)
  return target~=nil and target==note
end

function R.Sync(note,explicit)
  if note and note.model then
    for i,id in ipairs(files) do if id==note.model and index~=i then index=i;if active then selectModel() end end end
  end
  if not note or nearby~=note.id then
    if target then stop() end
    retryAt,delay=0,1
    nearby=note and note.id
    dismissed=nil
  end
  if not note or UI.InFight() or (InCombatLockdown and InCombatLockdown()) then return end
  if target then
    local ok,same=pcall(matches,owned or borrowed or target)
    if ok and same and (not explicit or orb:IsShown()) then
      if explicit then editing=true;terrainStatus();orb:EnableMouseWheel(true);BT.Print(L.relic_calibrate) end
      return orb
    end
    interrupted()
  end
  if explicit then
    stop()
    dismissed=nil
    retryAt,delay=0,1
  elseif active or dismissed==note.id or BT.db.noteWorldPin==false or GetTime()<retryAt then return end
  local ok,result=pcall(claim,note)
  if ok and result==true then
    if explicit then BT.Print(L.relic_wait) end
    return start(true,note,explicit)
  end
  release()
  if not ok or result~="relic_busy" then backoff() end
  if explicit then
    if ok and result=="relic_busy" then BT.Print(L.relic_busy) else report() end
  end
end

function R.Toggle(pin)
  local pn=BT.PlacedNotes
  if pin and pn and pn.TestPin then
    if not pn.Enabled() then BT.Print(L.note_off);return end
    if UI.InFight() or (InCombatLockdown and InCombatLockdown()) then BT.Print(L.relic_combat);return end
    local selected=pn.TestPin()
    if not selected then
      if active and not target then stop() end
      BT.Print(L.relic_none)
      return
    end
    if selected~=pn.Nearest() then BT.Print(L.relic_preview) end
    return R.Sync(selected,true)
  end
  local note=pn and (pn.Visual or pn.Nearest)()
  if note then return R.Sync(note,true) end
  if active and tracked==pin then R.Stop();return end
  stop()
  if UI.InFight() or (InCombatLockdown and InCombatLockdown()) then return end
  if pin then
    local ok,valid=pcall(anchor)
    if not ok or not valid then BT.Print(L.relic_pin);return end
  end
  return start(pin)
end

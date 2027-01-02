local ADDON, BT = ...

-- ============================================================================
--  Placed Notes: the reader waits for View; the editor takes focus on open.
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local PN = BT.PlacedNotes
local NU = {}
BT.PlacedNotesUI = NU

local FADE = 0.35
local DAY = 86400
local EXPIRIES = { 0, 1, 7, 30 }   -- days; 0 = never

local board, form
local notes, at = {}, 1
local closed = false      -- closed with the X: away until the player leaves and returns
-- The addon's own menu, never a StaticPopup: on Forever a popup the addon
-- defines taints the gamepad bindings when it closes.
local function askDelete(note)
  if not PN.CanRemove(note, PN.Actor()) then BT.Print(L.note_err_not_allowed) return end
  local selected = note
  UI.Menu(L.note_delete_sure:format(PN.Display(note.title)), {
    { text = ACCEPT or "OK", onClick = function()
        if not selected or PN.Get(selected.id) ~= selected then BT.Print(L.note_err_not_found) return end
        local title=PN.Display(selected.title)
        local ok, err, n = PN.Delete(selected.id, PN.Actor(), PN.api.Now())
        if ok then if form then form:Hide() end;BT.Print(BT.Lf("note_taken_down",title)) else BT.Print(PN.Reason(err, n)) end
      end },
    { text = CANCEL or "Cancel", onClick = function() end },
  })
end

local focus               -- a note the player just wrote: the board opens on it

-- ---------------------------------------------------------------------------
--  Times in words
-- ---------------------------------------------------------------------------
function NU.Ago(when, now)
  local d = math.max(0, now - (when or 0))
  if d < 60 then return L.note_ago_now end
  if d < 3600 then return BT.Lf("note_ago_min", math.floor(d / 60)) end
  if d < DAY then return BT.Lf("note_ago_hour", math.floor(d / 3600)) end
  if d < 2 * DAY then return L.note_ago_yesterday end
  return BT.Lf("note_ago_days", math.floor(d / DAY))
end
function NU.Until(when, now)
  local d = math.max(0, (when or 0) - now)
  if d < 3600 then return BT.Lf("note_in_min", math.max(1, math.floor(d / 60))) end
  if d < 2 * DAY then return BT.Lf("note_in_hour", math.floor(d / 3600)) end
  return BT.Lf("note_in_days", math.floor(d / DAY))
end

-- ---------------------------------------------------------------------------
--  The board
-- ---------------------------------------------------------------------------
local function fadeTo(target)
  board.fadeTo = target
  if target > 0 then board:Show() end
  if BT.GamePad and type(board.ctx)=="table" and (target>0)~=board.padOpen then
    board.padOpen=target>0
    if board.padOpen then BT.GamePad.Push(board.ctx) else BT.GamePad.Pop(board.ctx) end
  end
  board.fader:SetScript("OnUpdate", function(self, elapsed)
    local a = board:GetAlpha()
    local step = elapsed / FADE
    a = (board.fadeTo > a) and math.min(board.fadeTo, a + step) or math.max(board.fadeTo, a - step)
    board:SetAlpha(a)
    if a == board.fadeTo then
      self:SetScript("OnUpdate", nil)
      if a == 0 then board:Hide() end
    end
  end)
end

local media="Interface\\AddOns\\"..ADDON.."\\Media\\"
local function inkFont(label,path,size,fallback)
  local locale=GetLocale and GetLocale()
  if locale=="koKR" or locale=="zhCN" or locale=="zhTW" or locale=="ruRU" then return end
  local ok,set=pcall(label.SetFont,label,path,size,"")
  -- Edit boxes do not report a missing file: confirm the face really changed,
  -- so the form and the note it writes always fall back to the same font.
  local file=label.GetFont and label:GetFont()
  local name=path:match("([^\\/]+)$"):lower()
  if ok and set~=false and type(file)=="string" and file:lower():find(name,1,true) then return end
  pcall(label.SetFont,label,fallback,size,"")
end

local function titleFont(label)
  inkFont(label,media.."fonts\\Goodmountain\\Goodmountain-Regular.otf",24,"Fonts\\MORPHEUS.TTF")
end
-- The hand every signature uses (Hack Hellfury's in the chronicle).
local function handFont(label)
  inkFont(label,media.."fonts\\HomemadeApple-Regular.ttf",15,media.."fonts\\EBGaramond-Italic.ttf")
end
local function rankFont(label)
  inkFont(label,media.."fonts\\EBGaramond-Italic.ttf",14,"Fonts\\FRIZQT__.TTF")
end
local function bodyFont(label)
  inkFont(label,media.."fonts\\PfefferMediaeval.otf",18,"Fonts\\SKURRI.TTF")
end

local function paperButton(b)
  b.bgColor={.44,.22,.07,.21}
  b:SetBackdropColor(unpack(b.bgColor))
  b:SetBackdropBorderColor(.37,.17,.045,.6)
  b:SetScript("OnEnter",function(self) self:SetBackdropColor(.55,.29,.06,.33) end)
  local label=b.label
  if label and type(label)~="string" then
    label:SetTextColor(.19,.085,.025,1)
    label:SetDrawLayer("OVERLAY",3)
    if label.SetScale then label:SetScale(1.15) end
    label:SetShadowOffset(0,0)
  end
end

-- The opaque region ends about 65% down the texture on Forever.
-- Stretch the mask itself. MaskTexture UV cropping is ignored on Forever.
local function boardPaper(f)
  local function sheet(layer,level,pad,y)
    local t=f:CreateTexture(nil,layer,nil,level)
    t:SetPoint("TOPLEFT",f,"TOPLEFT",-pad,pad+y)
    t:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",pad,y-pad)
    local mask=f.CreateMaskTexture and t.AddMaskTexture and f:CreateMaskTexture()
    if mask and mask:SetTexture(7163693,"CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")~=false then
      mask:SetPoint("TOPLEFT",t,"TOPLEFT")
      mask:SetPoint("TOPRIGHT",t,"TOPRIGHT")
      mask:SetHeight((f:GetHeight()+2*pad)/.65)
      t:AddMaskTexture(mask)
    end
    return t
  end
  -- Keep every button on paper even if the client changes the mask again.
  local backing=f:CreateTexture(nil,"BACKGROUND",nil,-1)
  backing:SetAllPoints(f);backing:SetTexture(media.."deeds\\journalPage")
  f.sheet=sheet("BORDER",0,14,0)
  f.sheet:SetTexture(media.."deeds\\journalPage")
  local shadow=sheet("BACKGROUND",-4,17,-3)
  shadow:SetColorTexture(.08,.035,.012,.64)
  f.halo={}
  for i,pad in ipairs({23,19,16}) do
    local t=sheet("BACKGROUND",i-4,pad,0)
    t:SetColorTexture(1,.62,.10,({.14,.29,.86})[i])
    t:SetBlendMode("ADD")
    t:Hide()
    f.halo[i]=t
  end
end

local function bindReader(f)
  local gp=BT.GamePad
  if not gp or not gp.Push then return end
  f.like:SetPadKey("PAD3")
  local actions={ACCEPT=f.done,BACK=f.close,ALT=f.edit,PREV=f.prev,NEXT=f.next}
  local keys={ACCEPT="PAD1",BACK="PAD2",ALT="PAD3",
    PREV="PADLSHOULDER",NEXT="PADRSHOULDER"}
  for action,b in pairs(actions) do b:SetPadKey(keys[action]) end
  local function scroll(rows)
    local s=f.scroll
    s:SetVerticalScroll(math.max(0,math.min(s:GetVerticalScrollRange(),s:GetVerticalScroll()+rows*22)))
  end
  UI.RegisterScroller(f.scroll,scroll)
  f.ctx={frame=f,passive=true,waitForView=true,onAction=function(action)
    if not f.padOpen or UI.InFight() then return end
    if action=="UP" or action=="DOWN" then scroll(action=="UP" and -1 or 1);return end
    if action=="ALT" and f.like:IsShown() then f.like:Click();return end
    local button=actions[action]
    if button and button:IsShown() then button:Click() end
  end}
  f.padOpen=false
  local hint=f:CreateTexture(nil,"OVERLAY")
  hint:SetSize(30,30);hint:SetPoint("BOTTOM",f,"BOTTOM",0,-9)
  local function update()
    local focused=f.padOpen and gp.HasFocus(f)
    for _,t in ipairs(f.halo) do t:SetShown(focused) end
    local key=f.padOpen and gp.Top()==f.ctx and gp.UIActive() and not focused and gp.ReturnKey()
    local atlas=key and UI.PadAtlas(key)
    if atlas then hint:SetAtlas(atlas) end
    hint:SetShown(not not atlas)
  end
  UI.padWatchers[#UI.padWatchers+1]=update
  update()
end

local function buildBoard()
  local clear={0,0,0,0}
  local f = UI.Box(UIParent,clear,clear)
  board = f
  f:SetSize(454, 466)
  f:SetClampRectInsets(-24,24,32,-34)
  boardPaper(f)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetAlpha(0)
  f:Hide()
  -- its own driver for the fade: a hidden frame gets no OnUpdate
  f.fader = CreateFrame("Frame")

  local at0 = BT.db.placedNotesBoard
  if type(at0) == "table" and type(at0[1]) == "string" then
    f:SetPoint(at0[1], UIParent, at0[2] or at0[1], tonumber(at0[3]) or 0, tonumber(at0[4]) or 0)
  else
    f:SetPoint("RIGHT", UIParent, "RIGHT", -140, 40)
  end
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint(1)
    BT.db.placedNotesBoard = { point, rel, x, y }
  end)

  f.count = UI.Text(f, BT.Font("GameFontHighlightSmall"))

  f.count:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  f.close = UI.Button(f, 58, 32, nil, function() NU.Close() end)
  f.close:SetLabel("×")
  f.close:SetPoint("TOPRIGHT", -10, -3)

  f.title = UI.Text(f, BT.Font("GameFontNormalLarge"))
  f.title:SetPoint("TOPLEFT", 16, -6)
  titleFont(f.title)
  f.title:SetWidth(360)
  f.title:SetJustifyH("LEFT")
  f.title:SetWordWrap(true)
  f.title:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  f.meta = UI.Text(f, BT.Font("GameFontHighlightSmall"))
  f.meta:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -12)
  f.rule=f:CreateTexture(nil,"ARTWORK")
  f.rule:SetPoint("TOPLEFT",f.title,"BOTTOMLEFT",0,-5)
  f.rule:SetSize(426,1)
  f.rule:SetColorTexture(.36,.18,.07,.45)
  f.count:SetPoint("TOPRIGHT",f.meta,"TOPLEFT",420,0)
  f.meta:SetWidth(300)
  f.meta:SetJustifyH("LEFT")
  f.meta:SetWordWrap(true)
  f.meta:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  -- Signed like the Company chronicle: the name by hand, rank and guild below.
  f.sign = UI.Text(f, BT.Font("GameFontHighlight"))
  f.sign:SetPoint("BOTTOMRIGHT", -18, 100)
  f.sign:SetJustifyH("RIGHT")
  handFont(f.sign)
  f.signRank = UI.Text(f, BT.Font("GameFontHighlightSmall"))
  f.signRank:SetPoint("TOPRIGHT", f.sign, "BOTTOMRIGHT", 0, -2)
  f.signRank:SetJustifyH("RIGHT")
  rankFont(f.signRank)

  f.scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
  f.scroll:SetPoint("TOPLEFT", f.meta, "BOTTOMLEFT", 0, -12)
  f.scroll:SetPoint("BOTTOMRIGHT", -34, 132)
  f.page = CreateFrame("Frame", nil, f.scroll)
  f.page:SetSize(390, 10)
  f.scroll:SetScrollChild(f.page)
  f.text = UI.Text(f.page, BT.Font("GameFontHighlight"))
  f.text:SetPoint("TOPLEFT")
  f.text:SetWidth(390)
  f.text:SetJustifyH("LEFT")
  f.text:SetJustifyV("TOP")
  f.text:SetWordWrap(true)
  f.text:SetSpacing(4)
  for _,label in ipairs({f.count,f.title,f.meta,f.sign,f.signRank,f.text}) do
    label:SetShadowOffset(0,0)
    label:SetTextColor(.19,.10,.045)
  end
  f.meta:SetTextColor(.33,.19,.10)
  f.title:SetTextColor(.32,.095,.035)

  local function keep(like)
    local n=notes[at]
    if not n or UI.InFight() then return end
    if like and (not BT.NoteSync or not BT.NoteSync.Like(n)) then return end
    if PN.MarkRead(n) then
      if PlaySound then PlaySound(26905,"SFX") end
      BT.Print(BT.Lf("note_archived",PN.Display(n.title)))
    end
  end
  f.like=UI.Button(f,112,36,"note_like",function() keep(true) end)
  f.like:SetPoint("BOTTOMLEFT",14,28)
  f.done=UI.Button(f,308,36,"note_mark_read",function() keep(false) end)
  f.done:SetPoint("BOTTOMRIGHT",-14,28)
  f.prev = UI.Button(f, 58, 32, nil, function() NU.Step(-1) end)
  f.prev:SetLabel("<")
  f.prev:SetPoint("TOPRIGHT", -136, -3)
  f.next = UI.Button(f, 58, 32, nil, function() NU.Step(1) end)
  f.next:SetLabel(">")
  f.next:SetPoint("LEFT", f.prev, "RIGHT", 4, 0)
  f.edit = UI.Button(f, 112, 36, "note_edit", function()
    if notes[at] then NU.Open(notes[at]) end
  end)
  f.edit:SetPoint("BOTTOMLEFT",14,28)
  for _,b in ipairs({f.close,f.done,f.prev,f.next,f.edit,f.like}) do paperButton(b) end
  bodyFont(f.text)
  f.sign:SetWidth(348);f.signRank:SetWidth(348)
  bindReader(f)
end

-- Each relic tints its parchment; the form and the note share the tint.
function NU.Tint(sheet,model)
  if type(sheet)~="table" then return end
  if model==198451 then sheet:SetVertexColor(.84,.91,1)
  elseif model==243446 then sheet:SetVertexColor(1,.82,.68)
  else sheet:SetVertexColor(1,1,1) end
end

local function render()
  local f = board
  local note = notes[at]
  if not note then return end
  -- Match the local preview model without changing the shared note format.
  NU.Tint(f.sheet,note.model or BT.Relic and BT.Relic.ScrollModel and BT.Relic.ScrollModel())
  local now = PN.api.Now()
  f.title:SetWidth(#notes>1 and 230 or 360)
  f.count:SetText(#notes > 1 and BT.Lf("note_count", at, #notes) or "")
  f.title:SetText(PN.Display(note.title))
  local meta
  if (note.edited or 0) > (note.created or 0) then
    meta = BT.Lf("note_meta_edited", NU.Ago(note.created, now), NU.Ago(note.edited, now))
  else
    meta = BT.Lf("note_meta", NU.Ago(note.created, now))
  end
  if note.expires then meta = meta .. " · " .. BT.Lf("note_comes_down", NU.Until(note.expires, now)) end
  f.meta:SetText(meta)
  f.text:SetText(PN.Display(note.text))
  local height=math.max(10, f.text:GetStringHeight() or 10)
  f.page:SetHeight(height)
  if f.scroll.ScrollBar and type(f.scroll.ScrollBar)~="function" then
    f.scroll.ScrollBar:SetShown(height>f.scroll:GetHeight())
  end
  f.scroll:SetVerticalScroll(0)

  -- the name, then rank and guild as the roster has them now
  local sign = PN.Display(note.author)
  local who = BT.roster and BT.roster[note.author]
  local guild = BT.GuildName()
  local under = (who and who.rank and guild) and (who.rank .. ", " .. guild) or guild
  f.sign:SetText(sign)
  f.signRank:SetText(under and PN.Display(under) or "")

  f.prev:SetShown(#notes > 1)
  f.next:SetShown(#notes > 1)
  local mine = note.authorGUID==PN.Actor().guid
  local guid=PN.Actor().guid
  local receipt=note.readers and note.readers[guid]
  local liked=receipt and receipt.liked
  f.like:SetShown(not mine and note.public and BT.NoteSync~=nil or false)
  f.like:SetEnabled(not liked)
  f.like:SetLabel(liked and L.note_liked or L.note_like)
  f.edit:SetShown(mine)
  f.done:SetWidth((mine or f.like:IsShown()) and 308 or 426)
  f.edit:SetLabel(L.note_edit)
  f.done:SetLabel(L.note_mark_read)
end

-- A HUD prompt and a minimap pin, never a simulated camera projection.
local survey
-- A local survey never sends an emote, awards a discovery or opens a note.
-- Copy the cast bar geometry, never its scripts, events or protected state.
local function positionCast(f)
  local pad=InputUtil and BT.U(InputUtil.IsGamepadUIEnabled)
  local bar=OpulentCastingBarsFrame or (pad and GamepadPlayerCastingBarFrame)
    or PlayerCastingBarFrame or CastingBarFrame
  local width,height=260,24
  f:ClearAllPoints()
  local x,y
  if bar and bar.GetCenter and bar.GetEffectiveScale then
    local ok,cx,cy=pcall(bar.GetCenter,bar)
    if ok and cx and cy and not (issecretvalue and (issecretvalue(cx) or issecretvalue(cy))) then
      local ratio=bar:GetEffectiveScale()/UIParent:GetEffectiveScale()
      x,y=cx*ratio,cy*ratio
      width=math.max(160,math.min(650,bar:GetWidth()*ratio))
      height=math.max(22,math.min(54,bar:GetHeight()*ratio))
    end
  end
  if x then f:SetPoint("CENTER",UIParent,"BOTTOMLEFT",x,y)
  else f:SetPoint("BOTTOM",UIParent,"BOTTOM",0,185) end
  f:SetSize(width,height)
  f.castWidth=width-4
  f.label:ClearAllPoints();f.label:SetPoint("CENTER");f.label:SetWidth(width-8)
  f.label:SetShadowOffset(1,-1)
  f.fill:ClearAllPoints();f.fill:SetPoint("LEFT",2,0);f.fill:SetHeight(height-4)
  f.fill:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
  f.fill:SetVertexColor(.94,.55,.11)
  f.spark:Show();f.castIcon:Show()
end
local function endSurvey()
  if not survey then return end
  survey:SetScript("OnUpdate",nil)
  survey:Hide()
  PN.surveying=nil
  survey.bearing=nil
end
local function moving()
  local speed=GetUnitSpeed and GetUnitSpeed("player")
  return speed and not (issecretvalue and issecretvalue(speed)) and speed>0
end
BT.On("PLAYER_STARTED_MOVING",function()
  if survey and survey:IsShown() and not PN.surveying then endSurvey() end
end)
local function updateSurvey(f,dt)
  f.age=f.age+dt
  if UI.InFight() or not PN.Enabled() or f.age>=8 then endSurvey();return end
  -- The result is a snapshot. Only the expiry clock runs after casting.
  if PN.surveying then return end
  if moving() then endSurvey();return end
  if (UnitCastingInfo and BT.U(UnitCastingInfo,"player")) or (UnitChannelInfo and BT.U(UnitChannelInfo,"player")) then endSurvey();return end
  if f.age<3 then f.fill:SetWidth(math.max(1,f.castWidth*f.age/3));return end
  local map,x,y=PN.api.PlayerMapPosition()
  if map and (map~=f.map or math.abs(x-f.x)>.00001 or math.abs(y-f.y)>.00001) then
    endSurvey();return
  end
  PN.surveying=true
  f.fill:Hide();f.spark:Hide();f.castIcon:Hide()
  f:ClearAllPoints();f:SetSize(314,48);f:SetPoint("TOP",UIParent,"TOP",0,-95)
  f.label:ClearAllPoints();f.label:SetPoint("CENTER",17,1);f.label:SetWidth(264)
  local b,reason=PN.Bearing(f.map,f.testing)
  f.bearing=b or false
  if reason=="stop" then endSurvey();return end
  if not b then
    f.arrow:Hide();f.label:SetTextColor(1,.86,.58)
    f.label:SetText(reason=="empty" and L.note_survey_clear or L.note_survey_unknown)
    return
  end
  local facing=GetPlayerFacing and GetPlayerFacing()
  if issecretvalue and issecretvalue(facing) then facing=nil end
  f.arrow:SetShown(facing~=nil and b.yards>.5)
  if facing then f.arrow:SetRotation(math.atan2(-b.east,b.north)-facing) end
  local hot=math.min(1,math.max(0,(150-b.yards)/135))
  local red,green=math.min(1,2.2-2*hot),math.min(1,.18+hot*2)
  f.arrow:SetVertexColor(red,green,.16)
  f.label:SetTextColor(red,green,.23)
  local range="~"..BT.Lf("note_yards",math.floor(b.yards+.5))
  f.label:SetText(b.mine and (L.note_survey_own.." - "..range) or range)
end
function NU.Survey(testing)
  if not BT.db or UI.InFight() or moving() or (survey and survey:IsShown()) then return end
  if not PN.Enabled() then BT.Print(L.note_off);return end
  if not PN.Ready() then BT.Print(L.note_err_no_guild);return end
  local map,x,y=PN.Here()
  if not map then BT.Print(L.note_err_position);return end
  if not survey then
    local f=CreateFrame("Frame",nil,UIParent)
    survey=f
    f:SetSize(314,48);f:SetPoint("TOP",UIParent,"TOP",0,-95);f:EnableMouse(false)
    local bg=f:CreateTexture(nil,"BACKGROUND")
    bg:SetAllPoints();bg:SetColorTexture(.06,.028,.02,.92)
    f.fill=f:CreateTexture(nil,"BORDER")
    f.spark=f:CreateTexture(nil,"ARTWORK")
    f.spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    f.spark:SetSize(16,36);f.spark:SetBlendMode("ADD");f.spark:SetPoint("CENTER",f.fill,"RIGHT")
    f.castIcon=f:CreateTexture(nil,"ARTWORK")
    f.castIcon:SetSize(26,26);f.castIcon:SetPoint("RIGHT",f,"LEFT",-4,0)
    f.castIcon:SetTexture("Interface\\AddOns\\Blacktide\\Media\\deeds\\trade_archaeology")
    f.arrow=f:CreateTexture(nil,"ARTWORK")
    f.arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
    f.arrow:SetSize(34,34);f.arrow:SetPoint("LEFT",6,0)
    f.label=UI.Text(f,BT.Font("GameFontHighlight"))
    f.label:SetPoint("CENTER",17,1);f.label:SetWidth(264)
  end
  positionCast(survey)
  survey.testing=testing==true
  survey.map,survey.x,survey.y,survey.age,survey.bearing=map,x,y,0,false
  survey.label:SetTextColor(1,.86,.58);survey.label:SetText(L.note_discover)
  survey.arrow:Hide();survey.fill:SetWidth(1);survey.fill:Show()
  survey:Show();survey:SetScript("OnUpdate",updateSurvey)
  return survey
end
BT.On("PLAYER_REGEN_DISABLED",endSurvey)
BT.On("PLAYER_LEAVING_WORLD",endSurvey)
BT.On("ZONE_CHANGED_NEW_AREA",endSurvey)

-- Optional RP item bridges. Only react to a local use of a reusable
-- item; never interpret received text or execute an item's scripts.
-- Earlier names stay recognised so items already in a bag keep working.
local pastNames={["Blacktide Compass"]=true,["Echo Hunter’s Kit"]=true,["Echo Discovery Compass"]=true,
  ["Equipo de rastreo de ecos"]=true,["Trousse de recherche d’échos"]=true,["Kit de rastreamento de ecos"]=true}
local function useRPItem(name)
  if pastNames[name] or name==L.note_compass_item then NU.Survey()
  elseif name==L.echo_scroll_item then NU.Open()
  elseif name=="Tidecoin" and BT.Tidecoin then BT.Tidecoin.Open() end
end
local trpBound,kinBound
local function onKinshipUse(self,slot)
  local row=self:Bag()[slot]
  local def=row and self:Get(row.def)
  if def and not def.consume then useRPItem(def.name) end
end
-- Use the inventory APIs only. A full bag never drops an item or replaces a slot.
-- Two reusable RP items share one path: the compass (discover) and the Echo
-- scroll (open the form to leave an Echo where the player stands).
local compassIcon="trade_archaeology"
local SPECS={
  {kin="compassKinshipDesign",trp="compassTRPDesign",prefix="",icon=compassIcon,quality=2,
    name=function() return L.note_compass_item end,desc=function() return L.echo_description end,
    action=function() return L.note_discover end,past=pastNames},
  {kin="scrollKinshipDesign",trp="scrollTRPDesign",prefix="scroll:",icon="INV_Scroll_03",quality=3,
    name=function() return L.echo_scroll_item end,desc=function() return L.echo_scroll_description end,
    action=function() return L.echo_scroll_use end,past={}},
}
local function isItem(spec,name) return spec.past[name] or name==spec.name() end
local function isCompass(name) return isItem(SPECS[1],name) end
local function isScroll(name) return isItem(SPECS[2],name) end
local function giveKinship(k,spec)
  local items=k.Items
  if not k.db or not k:ExtOn("inventory") or items:FreeSlots()<1 then return end
  for _,row in pairs(items:Bag()) do
    local def=items:Get(row.def)
    if def and isItem(spec,def.name) then return end
  end
  local id=BT.db[spec.kin]
  if id then
    local def=items:Get(id)
    if not def or def.consume or not isItem(spec,def.name) or def.useText~="|" then return end
  else
    -- Kinship requires a use field. Its Use handler strips pipe separators
    -- before sending an emote and skips the send when nothing remains.
    local def=items:SaveDesign({name=spec.name(),icon=spec.icon,quality=spec.quality,
      description=spec.desc(),stack=1,useText="|",copies="off"})
    if not def or not def.id then return end
    id=def.id
    BT.db[spec.kin]=id
  end
  return items:Add(id,1)==0
end

local function giveTRP(api,spec)
  local ex,inv=api.extended,api.inventory
  if not inv or not inv.getInventory or not inv.addItem or not inv.getItemCount then return end
  local bag=inv.getInventory()
  if not bag or bag.id~="main" or not bag.content then return end
  local co=ex.getClass(bag.id).CO
  if not co or co.OI then return end
  local slot
  -- Main has 16 regular slots. Slot 17 is reserved for quick access.
  for i=1,math.min(16,(co.SR or 5)*(co.SC or 4)) do
    if not bag.content[tostring(i)] then slot=tostring(i);break end
  end
  if not slot then return end
  for _,row in pairs(bag.content) do
    local def=ex.getClass(row.id)
    if def and def.BA and isItem(spec,def.BA.NA) then return end
  end
  local id=BT.db[spec.trp]
  if id then
    if not ex.classExists(id) or inv.getItemCount(id,bag)>0 then return end
    local item=ex.getClass(id)
    if not item.BA or not isItem(spec,item.BA.NA) or not item.BA.US then return end
  else
    local tools=ex.tools
    if not tools or not tools.createItem or not tools.getBlankItemData then return end
    local item=tools.getBlankItemData()
    item.BA={NA=spec.name(),IC=spec.icon,QA=spec.quality,US=true,UN=1,WE=0,VA=0,DE=spec.desc()}
    item.US={AC=spec.action(),SC="onUse"}
    item.SC={onUse={ST={}}}
    id=tools.createItem(item)
    if not id then return end
    BT.db[spec.trp]=id
  end
  local code,count=inv.addItem(bag,id,{count=1},false,slot)
  return code==0 and count==1
end

local function provision()
  if ADDON~="Blacktide" or not BT.db or UI.InFight() or not PN.Enabled() or not PN.Ready() then return end
  local guid=PN.Actor().guid
  if not guid then return end
  -- Respect deliberate removal. Retry a full bag on the next world entry.
  local given=BT.db.compassIssued or {}
  local function issue(kind,fn,addon,spec)
    local key=spec.prefix..kind..guid
    if not addon then return end
    local id=kind=="kin:" and BT.db[spec.kin] or BT.db[spec.trp]
    if id and kind=="kin:" and addon.db and addon.db.itemDefs then
      local def=addon.db.itemDefs[id]
      if def and def.useText=="|" and (def.name~=spec.name() or def.icon~=addon.Items.IconTexture(spec.icon)
        or def.description~=spec.desc()) then
        local revised={}
        for field,value in pairs(def) do revised[field]=value end
        revised.name,revised.icon=spec.name(),spec.icon
        revised.description=spec.desc()
        addon.Items:SaveDesign(revised,id)
      end
    elseif id and kind=="trp:" and addon.extended.classExists and addon.extended.classExists(id) then
      local item=addon.extended.getClass(id)
      if item and item.BA and isItem(spec,item.BA.NA) then
        item.BA.NA,item.BA.IC,item.BA.DE=spec.name(),spec.icon,spec.desc()
        if item.US then item.US.AC=spec.action() end
      end
    end
    if given[key] then return end
    local ok,added=pcall(fn,addon,spec)
    if ok and added then
      given[key]=true
      BT.db.compassIssued=given
    end
  end
  for _,spec in ipairs(SPECS) do
    if kinBound then issue("kin:",giveKinship,KinshipRP,spec) end
    if trpBound then issue("trp:",giveTRP,TRP3_API,spec) end
  end
end
local function bindRPItems()
  local api,ext=TRP3_API,TRP3_Extended
  if not trpBound and api and api.RegisterCallback and api.extended and api.extended.getClass
    and ext and ext.Events and ext.Events.TRP3_ITEM_USED then
    trpBound=pcall(api.RegisterCallback,ext,ext.Events.TRP3_ITEM_USED,function(_,id)
      local ok,class=pcall(api.extended.getClass,id)
      if ok and class and class.BA then useRPItem(class.BA.NA) end
    end)
  end
  local items=KinshipRP and KinshipRP.Items
  if not kinBound and items and items.Use and hooksecurefunc then
    kinBound=pcall(hooksecurefunc,items,"Use",function(self,slot)
      pcall(onKinshipUse,self,slot)
    end)
  end
end
BT.On("PLAYER_LOGIN",bindRPItems)
BT.On("PLAYER_ENTERING_WORLD",function()
  bindRPItems()
  if kinBound or trpBound then BT.After(4,provision,"Discover Note") end
end)

local seal
local function hideSeal()
  if seal then seal:Hide() end
end

-- Map visibility is independent of the reader, compass and 3D navigation.
local dots,positions={},nil
local function drawMarkers()
  local count=0
  if positions and Minimap and not UI.InFight() and BT.GuildMap and BT.GuildMap.ViewRadius then
    local radius=BT.GuildMap.ViewRadius()
    local angle=0
    if GetCVar and GetCVar("rotateMinimap")=="1" and GetPlayerFacing then angle=GetPlayerFacing() end
    if angle and not (issecretvalue and issecretvalue(angle)) and radius and radius>0 then
      local c,s=math.cos(angle),math.sin(angle)
      local scale=Minimap:GetWidth()/(2*radius)
      for _,row in ipairs(positions) do
        if row.yards>radius*.95 or count>=12 then break end
        count=count+1
        local dot=dots[count]
        if not dot then
          dot=CreateFrame("Frame",nil,Minimap)
          dots[count]=dot
          dot:EnableMouse(false)
          dot:SetSize(16,16)
          local icon=dot:CreateTexture(nil,"ARTWORK")
          icon:SetAllPoints()
          icon:SetTexture("Interface\\AddOns\\"..ADDON.."\\Media\\deeds\\echoPin")
        end
        local x,y=(row.east*c+row.north*s)*scale,(row.north*c-row.east*s)*scale
        dot:ClearAllPoints()
        dot:SetPoint("CENTER",Minimap,"CENTER",x,y)
        dot:SetFrameLevel(Minimap:GetFrameLevel()+7)
        dot:SetAlpha(row.yards<2 and .48 or 1)
        dot:Show()
      end
    end
  end
  for i=count+1,#dots do dots[i]:Hide() end
end
function PN.OnMarkers(rows)
  positions=BT.db.noteMini~=false and rows or nil
  drawMarkers()
end
local function updateSeal()
  local note,_,_,yards=PN.Nearest()
  if not note or UI.InFight() then hideSeal(); return end
  seal:SetLabel(BT.db.noteCompass and L.note_read or L.note_read.."  ·  "..BT.Lf("note_yards",math.floor(yards+.5)))
end
local function mark()
  if not seal then
    seal = UI.Button(UIParent, 208, 30, "note_read", function() NU.Read() end)
    seal:SetPoint("TOP", UIParent, "TOP", 0, -145)
    local glow = seal:CreateTexture(nil, "ARTWORK")
    glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glow:SetBlendMode("ADD")
    glow:SetVertexColor(1, .52, .08)
    glow:SetSize(68, 68)
    glow:SetPoint("RIGHT", seal, "LEFT", 12, 0)
    local icon = seal:CreateTexture(nil, "OVERLAY")
    icon:SetTexture("Interface\\AddOns\\"..ADDON.."\\Media\\deeds\\echoPin")
    icon:SetSize(30, 30)
    icon:SetPoint("CENTER", glow, "CENTER")
    local elapsed, pulse = 0, 0
    seal:SetScript("OnUpdate", function(_, dt)
      elapsed = elapsed + dt
      if elapsed < .05 then return end
      pulse = (pulse + elapsed) % 2
      glow:SetAlpha(.55 + .28 * math.sin(pulse * math.pi))
      if math.floor(pulse * 5) ~= math.floor((pulse - elapsed) * 5) then updateSeal() end
      elapsed = 0
    end)
  end
  seal:Show()
  updateSeal()
end
local autoSeen
local function show(read,automatic)
  if closed or #notes == 0 or UI.InFight() then return end
  if not automatic and not read and not NU.Showing() then
    if BT.db.noteDiscovery or BT.db.noteAutoOpen==false then mark(); return end
    if BT.db.noteAutoOpen then hideSeal(); return end
  end
  hideSeal()
  if not board then buildBoard() end
  render()
  if read and PN.RecordRead(notes[at]) then PN.Refresh() end
  fadeTo(1)
end

-- Crossing the inner radius need not change the list of notes in reach.
-- Open once per approach, without treating proximity as a confirmed read.
function PN.OnApproach(note,yards)
  if yards>8 then autoSeen=nil end
  if not BT.db.noteAutoOpen or yards>5 or closed or UI.InFight() or not note
    or autoSeen==note.id or (form and form:IsShown()) then return end
  if NU.Showing() then return end
  for i,n in ipairs(notes) do
    if n==note then
      at=i
      autoSeen=n.id
      show(false,true)
      return
    end
  end
end

function NU.Read()
  if UI.InFight() or not PN.Enabled() then return end
  PN.Refresh()
  local nearest = PN.Nearest()
  if not nearest then return end
  for i, note in ipairs(notes) do
    if note.id == nearest.id then at = i; closed = false; show(true); return end
  end
end

function NU.RefreshDiscovery()
  hideSeal()
  if board then fadeTo(0) end
  closed = false
  autoSeen=nil
  PN.Refresh()
  show()
end

function NU.Step(by)
  if #notes == 0 then return end
  at = (at - 1 + by) % #notes + 1
  render()
  if NU.Showing() and PN.RecordRead(notes[at]) then PN.Refresh() end
end

-- The X: gone for this spot until the player walks away and comes back.
function NU.Close()
  if notes[at] then autoSeen=notes[at].id end
  closed = not (BT.db.noteDiscovery or BT.db.noteAutoOpen~=nil)
  if board then fadeTo(0) end
  if not closed then show() end
end

function NU.Showing() return board ~= nil and board:IsShown() and board.fadeTo ~= 0 end

PN.Watch(function(list)
  local keep = notes[at] and notes[at].id
  notes, at = list, 1
  for i, note in ipairs(list) do
    if note.id == keep then at = i end
  end
  if focus then
    for i, note in ipairs(list) do
      if note.id == focus then at = i end
    end
    focus = nil
  end
  if BT.db.noteCompass and board and notes[at].id ~= keep then fadeTo(0) end
  show()
end, function()
  closed,autoSeen = false,nil
  hideSeal()
  notes, at = {}, 1
  if board then fadeTo(0) end
end)

-- a fight: the board steps aside and returns when it is over
BT.On("PLAYER_REGEN_DISABLED", function() PN.OnMarkers(nil); hideSeal(); if board and NU.Showing() then fadeTo(0) end end)
BT.On("PLAYER_REGEN_ENABLED", function() BT.After(0.5, function() PN.Refresh(); show() end) end)

-- ---------------------------------------------------------------------------
--  The form: pin a note where the player stands, or edit one
-- ---------------------------------------------------------------------------
local editing     -- the note being edited, or nil for a new one
local place       -- { mapID, x, y } for a new note, taken when the form opens
local radius, model
local models={243438,198451,243446}

local function refreshForm()
  local w = form
  if not w or not radius then return end
  local title, text = PN.Clean(w.titleBox:GetText(), false), PN.Clean(w.text:GetText(), true)
  local tl, xl = PN.MAX_TITLE - PN.Length(title), PN.MAX_TEXT - PN.Length(text)
  w.titleLeft:SetText(tostring(tl))
  w.textLeft:SetText(tostring(xl))
  local bad, dim = {.65,.05,.01}, {.33,.19,.10}
  local a, b = tl < 0 and bad or dim, xl < 0 and bad or dim
  w.titleLeft:SetTextColor(a[1], a[2], a[3])
  w.textLeft:SetTextColor(b[1], b[2], b[3])
  w.canSave = title ~= "" and text ~= "" and tl >= 0 and xl >= 0
  w.save:SetAlpha(w.canSave and 1 or 0.45)
end

local function save()
  local w = form
  if not w.canSave then return end
  local now = PN.api.Now()
  local lifetime=30*DAY
  local note, err, n
  if editing then
    local f = { title = w.titleBox:GetText(), text = w.text:GetText(), radius = editing.radius or PN.DEFAULT_RADIUS, model=models[model] }
    f.expires=editing.expires or now+lifetime
    focus = editing.id
    note, err, n = PN.Edit(editing.id, f, PN.Actor(), now)
  else
    closed = false           -- the player's own new note brings the board back
    note, err, n = PN.Create({
      mapID = place[1], x = place[2], y = place[3],
      title = w.titleBox:GetText(), text = w.text:GetText(),
      radius=PN.DEFAULT_RADIUS, model=models[model], expires=now+lifetime,
    }, PN.Actor(), now)
  end
  if not note then
    focus = nil
    w.status:SetText(PN.Reason(err, n))
    return
  end
  BT.Print(BT.Lf(editing and "note_saved" or "note_pinned", PN.Display(note.title)))
  w:Hide()
  -- the board, on the note just written
  for i, x in ipairs(notes) do
    if x.id == note.id then at = i end
  end
  closed = false
  show(false,BT.db.noteAutoOpen)
end

local function buildForm()
  local w = UI.Window("BlacktideNoteFrame", 480, 466, "note_form_new", { paper=boardPaper, contentTop=44 })
  form = w
  w.hintFn = function() return "" end
  local c = w.content

  local tl = UI.Text(c, BT.Font("GameFontNormal"), "note_f_title")
  tl:SetPoint("TOPLEFT", 0, 0)
  tl:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  w.titleLeft = UI.Text(c, BT.Font("GameFontHighlightSmall"))
  w.titleLeft:SetPoint("TOPRIGHT", 0, 0)
  w.titleBox = UI.EditBox(c, 440, 34)
  w.titleBox:SetPoint("TOPLEFT", 0, -18)
  w.titleBox:SetScript("OnEnterPressed", function() w.text:SetFocus() end)
  w.titleBox:SetScript("OnTabPressed", function() w.text:SetFocus() end)
  w.titleBox:SetScript("OnTextChanged", refreshForm)

  local xl = UI.Text(c, BT.Font("GameFontNormal"), "note_f_text")
  xl:SetPoint("TOPLEFT", 0, -56)
  xl:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  w.textLeft = UI.Text(c, BT.Font("GameFontHighlightSmall"))
  w.textLeft:SetPoint("TOPRIGHT", 0, -56)
  local area
  w.text, area = UI.ScrollEditBox(c, 440, 185)
  area:SetPoint("TOPLEFT", 0, -74)
  w.text:SetTextInsets(8, 8, 6, 6)
  w.text:SetScript("OnEnterPressed", nil)                -- Enter = a new line here
  w.text:SetScript("OnTabPressed", function() w.titleBox:SetFocus() end)
  w.text:HookScript("OnTextChanged", refreshForm)

  -- A small framed window turns the chosen relic, filling the frame.
  local frame=CreateFrame("Frame",nil,c,BackdropTemplateMixin and "BackdropTemplate" or nil)
  frame:SetPoint("TOPLEFT",0,-268);frame:SetSize(84,84)
  if frame.SetBackdrop then
    frame:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8x8",edgeFile="Interface\\Buttons\\WHITE8x8",edgeSize=1})
    frame:SetBackdropColor(.12,.07,.04,.55);frame:SetBackdropBorderColor(.37,.17,.045,.6)
  end
  local scene=CreateFrame("ModelScene",nil,frame)
  scene:SetPoint("TOPLEFT",2,-2);scene:SetPoint("BOTTOMRIGHT",-2,2)
  if scene.SetCameraFieldOfView then
    scene:SetCameraFieldOfView(.83);scene:SetCameraNearClip(.001);scene:SetCameraFarClip(3000)
  end
  local actor=scene.CreateActor and scene:CreateActor()
  local spin=0
  -- Same camera as the world relic, closer, and slowly orbiting.
  scene:SetScript("OnUpdate",function(_,dt)
    spin=spin+(dt or 0)*.6
    if not actor then return end
    local x,y,z,u,v,q=actor:GetActiveBoundingBox()
    if not(x and y and z and u and v and q) then return end
    local d=math.sqrt((u-x)^2+(v-y)^2+(q-z)^2)*1.2
    if not(d>.001 and d<1000) then return end
    local e=.45
    local h,ax,ay=math.sqrt(1-e*e),math.cos(spin),math.sin(spin)
    scene:SetCameraPosition((x+u)/2-ax*h*d,(y+v)/2-ay*h*d,(z+q)/2+e*d)
    scene:SetCameraOrientationByAxisVectors(ax*h,ay*h,-e,ay,-ax,0,ax*e,ay*e,h)
    scene:SetAlpha(1)
  end)
  function w:Preview()
    NU.Tint(w.sheet,models[model])
    if actor then
      scene:SetAlpha(0);actor:ClearModel()
      pcall(actor.SetModelByFileID,actor,models[model])
    end
  end
  w.choose=UI.Button(c,160,28,"echo_model",function()
    model=model%#models+1;w:Preview()
  end)
  w.choose:SetPoint("TOPLEFT",frame,"TOPRIGHT",12,-6)
  w.remove=UI.Button(c,115,26,"note_delete",function()
    if editing then askDelete(editing) end
  end)
  w.remove:SetPoint("BOTTOMLEFT")
  w.status = UI.Text(c, BT.Font("GameFontHighlightSmall"), "note_f_local")
  w.status:SetPoint("TOPLEFT", w.choose, "BOTTOMLEFT", 0, -8)
  w.status:SetWidth(344)
  w.status:SetJustifyH("LEFT")
  w.status:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  w.save = UI.Button(c, 130, 26, "note_f_save", save)
  w.save:SetPoint("BOTTOMRIGHT", 0, 0)
  w.cancel = UI.Button(c, 100, 26, "note_f_cancel", function() w:Hide() end)
  w.cancel:SetPoint("RIGHT", w.save, "LEFT", -8, 0)

  titleFont(w.title)
  titleFont(w.titleBox)
  bodyFont(w.text)
  for _,field in ipairs({w.titleBox,w.text}) do
    field:SetBackdropColor(.98,.86,.65,.25)
    field:SetBackdropBorderColor(.37,.17,.045,.45)
    field:SetTextColor(.19,.085,.025)
  end
  for _,label in ipairs({w.title,tl,xl,w.status,w.titleLeft,w.textLeft}) do
    label:SetShadowOffset(0,0)
    label:SetTextColor(.24,.10,.04)
  end
  for _,b in ipairs({w.choose,w.remove,w.save,w.cancel}) do paperButton(b) end
  -- Taking a note down is final: the button is painted red.
  w.remove.bgColor={.62,.09,.05,.62}
  w.remove:SetBackdropColor(unpack(w.remove.bgColor))
  w.remove:SetBackdropBorderColor(.42,.05,.03,.9)
  w.remove:SetScript("OnEnter",function(self) self:SetBackdropColor(.78,.13,.07,.75) end)
  if w.remove.label and type(w.remove.label)~="string" then w.remove.label:SetTextColor(1,.92,.84,1) end
  w.save:SetPadKey("PAD1");w.choose:SetPadKey("PAD3");w.remove:SetPadKey("PAD4");w.cancel:SetPadKey("PAD2")
  w.hintFn=function() return L.note_form_hint end
  -- Controller: A leaves the Echo, X changes the relic, Y takes it down,
  -- Up and Down move between the title and the note, B backs out.
  w.ctx.onAction = function(action)
    local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if action == "BACK" then
      if f then f:ClearFocus() else w:Hide() end
    elseif action == "ACCEPT" then save()
    elseif action == "ALT" then w.choose:Click()
    elseif action == "ALT2" then if editing and w.remove:IsShown() then w.remove:Click() end
    elseif action == "UP" then w.titleBox:SetFocus()
    elseif action == "DOWN" then w.text:SetFocus() end
  end
end

-- note: the note to edit; nothing for a new one where the player stands
function NU.Open(note)
  if not BT.db then return end
  if not PN.Ready() then BT.Print(L.note_err_no_guild) return end
  if note then
    if not PN.CanModify(note, PN.Actor()) then BT.Print(L.note_err_not_allowed) return end
  else
    local map, x, y = PN.Here()
    if not map then BT.Print(L.note_err_position) return end
    place = { map, x, y }
  end
  if not form then buildForm() end
  local w = form
  editing = note
  radius = nil                                           -- (quiet while the boxes are filled)
  w.title:SetText(note and L.note_form_edit or L.note_form_new)
  w.status:SetText(note and not note.public and L.note_f_local or L.note_public)
  w.titleBox:SetText(note and note.title or "")
  w.text:SetText(note and note.text or "")
  radius=note and note.radius or PN.DEFAULT_RADIUS -- seen from PN.VISUAL_RADIUS; read up close
  model=1
  for i,id in ipairs(models) do if note and note.model==id then model=i end end
  w:Preview()
  w.remove:SetShown(note~=nil and note.authorGUID==PN.Actor().guid)
  refreshForm()
  w:Show()
  w.titleBox:SetFocus()
end

-- ---------------------------------------------------------------------------
--  /bt note ...
-- ---------------------------------------------------------------------------
function NU.Slash(rest)
  local cmd, arg = BT.Trim(rest):match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()
  if cmd == "" or cmd == "pin" or cmd == "new" then
    NU.Open()
  elseif cmd=="compass" or cmd=="discover" then return NU.Survey(arg=="test")
  elseif cmd=="publish" then
    local n=PN.All(PN.api.Now())[tonumber(arg) or 0]
    if PN.Publish(n) then BT.Print(L.note_public) else BT.Print(L.note_err_not_allowed) end
  elseif cmd=="sync" and BT.NoteSync then BT.NoteSync.Sync()
  elseif cmd == "read" then
    NU.Read()
  elseif cmd == "unread" then
    local note=PN.All(PN.api.Now())[tonumber(arg) or 0]
    if not PN.Restore(note) then BT.Print(L.note_err_not_found) else BT.Print(L.note_restored) end
  elseif cmd == "mine" then
    local actor, now, found = PN.Actor(), PN.api.Now(), false
    for _, n in ipairs(PN.All(now)) do
      if actor.guid and n.authorGUID == actor.guid then
        found = true
        local names, delay = PN.Readers(n)
        local details = delay and BT.Lf("note_first", #names, math.floor(delay/3600),
          math.floor(delay/60)%60, delay%60, table.concat(names,", ")) or L.note_waiting
        DEFAULT_CHAT_FRAME:AddMessage(PN.Display(n.title) .. "  ·  " .. details)
      end
    end
    if not found then BT.Print(L.note_list_none) end
  elseif cmd == "list" then
    local now = PN.api.Now()
    local all = PN.All(now)
    if #all == 0 then BT.Print(L.note_list_none) return end
    BT.Print(BT.Lf("note_list_head", #all))
    for i, n in ipairs(all) do
      if BT.db.noteCompass and not PN.Known(n, PN.Actor().guid) then
        DEFAULT_CHAT_FRAME:AddMessage(("  %d. %s"):format(i,L.note_unfound))
      else
        local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(n.mapID)
        local suffix=PN.Hidden(n,PN.Actor().guid) and ("  /bt note unread "..i) or ""
        DEFAULT_CHAT_FRAME:AddMessage(("  %d. %s - %s, %s%s"):format(i, PN.Display(n.title), PN.Display(n.author),
          info and info.name or ("#" .. n.mapID),suffix))
      end
    end
  elseif cmd == "delete" or cmd == "remove" then
    local now = PN.api.Now()
    local note = PN.All(now)[tonumber(arg) or 0]
    if not note or (BT.db.noteCompass and not PN.Known(note, PN.Actor().guid)) then BT.Print(L.note_err_not_found) return end
    askDelete(note)
  elseif cmd == "on" or cmd == "off" then
    PN.SetEnabled(cmd == "on")
    BT.Print(cmd == "on" and L.note_on or L.note_off)
  else
    BT.Print(L.help_note)
  end
end

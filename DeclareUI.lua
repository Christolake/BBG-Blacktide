local ADDON, BT = ...

-- ============================================================================
--  Raid declaration (Dad KP, the quick raid): the window each raider of the
--  team gets when the raid's Dad KP starts (the master looter asks: MLA), and
--  the raid runner's board (/bt declare), like a ready check.
--
--  The raider: the role comes marked from their roster role (they confirm it
--  or pick another); in Phase II, Dad KP is switched on by dragging the switch
--  all the way from No to Yes (a controller: hold X and release when full).
--  Confirmed, it stands: only the raid's runner may change it afterwards (the
--  change is noted for the raid's summary and said in raid chat).
--  A fight hides the window; it comes back after the fight.
-- ============================================================================
local UI, L = BT.UI, BT.L
local D = {}
BT.DeclareUI = D

local CODE = { tank = "T", healer = "H", dps = "D" }
local SPECS = { "tank", "healer", "dps" }
local READY = "|TInterface\\RaidFrame\\ReadyCheck-Ready:16:16|t"
local NOT = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:16:16|t"
local WAIT = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:16:16|t"
local function roleIcon(spec, size)
  return spec and CODE[spec] and ("|T" .. BT.RoleTexture(CODE[spec]) .. ":" .. (size or 18) .. ":" .. (size or 18) .. "|t") or "—"
end
D.RoleIcon = roleIcon

-- ---------------------------------------------------------------------------
--  The raider's window
-- ---------------------------------------------------------------------------
local function teamText(crew)
  local T = BT.RaidTeams
  return crew and crew ~= "" and ((T and T.Hex and T.Hex(crew) or "") .. crew .. "|r") or ""
end

-- Separate state and named binding targets for the live prompt and the
-- local input test. Both use the same down/up, timing and animation code.
local function setupRaider(D, ADDON, preview)
local win, info, spec, yes, sent, hiddenByFight
local roleBtns = {}
local HOLD, RETURN = 1.5, .22
local pressed, returning, progress, origin = nil, nil, 0, 0
local function nativePrompt(parent)
  if not InputIconTextureMixin or not InputIconTextureMixin.BeginHold or not InputIconTextureMixin.EndHold then return end
  local ok, icon = pcall(CreateFrame,"Frame",nil,parent,"InputIconTextureFrameTemplate")
  if not ok or not icon then return end
  local ready = pcall(function()
    icon:SetPoint("CENTER")
    icon:SetInputKey(GAMEPAD_FACE_LEFT or "PAD3")
    icon:SetIsHoldAction(true)
    -- The client restores the idle indicator on completion. Keep the
    -- native full bar on this prompt until the physical button comes up.
    if icon.HoldAnim and icon.SetHoldState and icon.SpinnerTip and icon.LoadBarGlow then
      local finished=icon.HoldAnim:GetScript("OnFinished")
      icon.feedback=UI.HoldFeedback(icon)
      icon.HoldAnim:SetScript("OnFinished",function(group,...)
        if finished then finished(group,...) end
        if pressed and not yes then
          icon:SetHoldState(true)
          icon.SpinnerTip:Hide()
          icon.LoadBarGlow:SetAlpha(1)
          icon.feedback:Play()
        end
      end)
    end
  end)
  if ready then return icon end
  icon:Hide()
end

local function stopPrompt()
  if not pressed or not win.holdIcon then return end
  win.holdIcon:EndHold()
  if win.holdIcon.feedback then win.holdIcon.feedback:Reset() end
  -- Stop does not fire OnStop for an already finished animation.
  if win.holdIcon.SetHoldState then win.holdIcon:SetHoldState(false) end
end

-- Compatibility for clients without Blizzard's animated input prompt.
-- Reveal the client's original load bar under its rotating highlight.
-- The indicator includes space for the moving tip. The load bar has
-- less padding, so center it on the rim instead of stretching it to the tip.
-- A clockwise sweep crosses each half-row once, so no triangles overlap.
local TRAIL_ALPHA, RIM_SIZE=.64,22
local function nativeTrail(hold,atlas)
  local size=RIM_SIZE
  local inset=(hold:GetWidth()-size)/2
  local half=size/2
  local u,v=atlas.leftTexCoord,atlas.topTexCoord
  local du,dv=(atlas.rightTexCoord-u)/size,(atlas.bottomTexCoord-v)/size
  local rows={}
  for side=0,1 do
    for y=0,size-1 do
      local t=hold:CreateTexture(nil,"ARTWORK",nil,-1)
      t:SetAtlas("gamepad-press&hold-loadBar")
      t:SetBlendMode("BLEND")
      t:SetAlpha(TRAIL_ALPHA)
      if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
      if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
      t:SetHeight(1)
      t:Hide()
      rows[#rows+1]={t=t,y=y,side=side,width=0}
    end
  end
  local function paint(amount)
    local slope=math.tan(amount*2*math.pi)
    for _,row in ipairs(rows) do
      local phase=amount*2-row.side
      local dy=(half-row.y-.5)*(row.side==0 and 1 or -1)
      local width
      if phase<=0 then width=0
      elseif phase>=1 then width=half
      elseif phase<.5 then width=dy>0 and math.min(half,dy*slope) or 0
      elseif phase==.5 then width=dy>0 and half or 0
      else width=dy>0 and half or math.max(0,half-dy*slope) end
      if width~=row.width then
        row.width=width
        local t=row.t
        if width>.01 then
          local x=row.side==0 and (dy>0 and half or size-width) or (dy>0 and half-width or 0)
          t:ClearAllPoints()
          t:SetPoint("TOPLEFT",hold,"TOPLEFT",inset+x,-inset-row.y)
          t:SetWidth(width)
          t:SetTexCoord(u+x*du,u+(x+width)*du,v+row.y*dv,v+(row.y+1)*dv)
        end
        t:SetShown(width>.01)
      end
    end
  end
  return paint,rows
end

local function slide(t)
  progress = math.max(0, math.min(1, t))
  local x = (win.track:GetWidth() - win.knob:GetWidth()) * progress
  win.knob:ClearAllPoints()
  win.knob:SetPoint("LEFT", win.track, "LEFT", x, 0)
  win.fill:SetWidth(math.max(1, win.track:GetWidth() * progress))
  if win.holdIcon then return end
  local active=(pressed and not yes) or returning
  local amount=active and progress or 0
  local full=pressed and not yes and progress>=1
  -- The native highlight and the painted trail share one clockwise turn.
  local angle=amount*2*math.pi
  if win.nativeRing then win.nativeRing:SetRotation(-angle) end
  if win.disc then win.disc:SetRotation(-angle) end
  if win.flash then win.flash:SetShown(not not full) end
  if win.gold then win.gold:SetAlpha(full and TRAIL_ALPHA or 0) end
  if win.paintTrail then
    win.paintTrail(full and 0 or amount)
    return
  end
  local moving=not win.nativeRing and pressed and not yes and progress<1
  win.spark:SetShown(not not moving)
  if moving then
    win.spark:ClearAllPoints()
    win.spark:SetPoint("CENTER", win.hold, "CENTER", 12 * math.sin(angle), 12 * math.cos(angle))
  end
  local painted=amount*#win.ring
  for i,arc in ipairs(win.ring) do
    local fill=math.max(0,math.min(1,painted-i+1))
    if fill~=win.coverage[i] then
      win.coverage[i]=fill
      arc:SetAlpha(win.nativeRing and TRAIL_ALPHA*fill or (.5+.5*fill))
      if not win.nativeRing then arc:SetVertexColor(.66+.34*fill,.55+.23*fill,.39+.04*fill) end
    end
  end
end

local function paint()
  if not win then return end
  local done = info and info.state == "ok"
  for i, s in ipairs(SPECS) do roleBtns[i]:SetActive(spec == s) end
  local phase2 = info and info.phase == 2
  win.switch:SetShown(phase2)
  win.switchNote:SetShown(phase2)
  win.switchNote:SetText(BT.GamePad.UIActive() and L.declare_hold or L.declare_dkp_note)
  win.phase1:SetShown(not phase2)
  -- the switch: the knob left (No) or right (Yes)
  if not win.dragging and not pressed and not returning then slide(yes and 1 or 0) end
  win.hold:SetShown(phase2 and not done and not sent and BT.GamePad.UIActive())
  win.knobText:SetText(yes and L.yes or L.no)
  win.state:SetText(preview and L.test_hold_note or done and BT.Lf("declare_done", roleIcon(info.spec), L[info.spec] or "?", info.active and L.loot_roll_dkp_on or L.loot_roll_dkp_off)
    or (sent and L.declare_sent) or L.declare_lock_note)
  win.confirm:SetShown(not done)
  win.confirm:SetAlpha(sent and .45 or 1)
end

local function setYes(v)
  if info and info.state == "ok" then return end
  yes = v and true or false
  paint()
end

local function confirm()
  if preview then win:Hide(); return end
  if not info or info.state == "ok" or sent or not spec or pressed or returning then return end
  if BT.LootRoll and BT.LootRoll.Declare and BT.LootRoll.Declare(spec, (info.phase == 2) and yes or false) then
    sent = true
    paint()
  end
end

-- Use the built-in hold artwork without loading the professions window.
local function holdArt(parent, suffix, layer, sub, size)
  local atlas="gamepad-press&hold-"..suffix
  if not C_Texture or not C_Texture.GetAtlasInfo then return end
  local ok,info=pcall(C_Texture.GetAtlasInfo,atlas)
  if not ok or not info then return end
  local t=parent:CreateTexture(nil,layer,nil,sub)
  if size then
    t:SetSize(size,size)
    t:SetPoint("CENTER",parent,"CENTER",0,0)
  else
    t:SetAllPoints(parent)
  end
  if pcall(t.SetAtlas,t,atlas) then return t,info end
  t:Hide()
end
local function build()
  win = UI.Window(ADDON .. "Declare", 420, 384, "declare_title")
  local c = win.content
  win.team = UI.Text(c, BT.Font("GameFontNormalLarge"))
  win.team:SetPoint("TOP", 0, -2)
  win.phase = UI.Text(c, BT.Font("GameFontHighlightSmall"))
  win.phase:SetPoint("TOP", win.team, "BOTTOM", 0, -4)
  win.phase:SetWidth(372)
  -- the role: marked from the roster
  local rl = UI.Text(c, BT.Font("GameFontNormal"), "declare_role")
  rl:SetPoint("TOPLEFT", 4, -50)
  for i, s in ipairs(SPECS) do
    local b = UI.Button(c, 116, 30, nil, function() if not (info and info.state == "ok") and not sent then spec = s; paint() end end)
    b:SetPoint("TOPLEFT", 4 + (i - 1) * 124, -70)
    b:SetLabel(roleIcon(s, 18) .. "  " .. (L[s] or s))
    roleBtns[i] = b
  end
  -- Dad KP: a switch dragged from No to Yes (Phase II)
  win.switch = CreateFrame("Frame", nil, c)
  win.switch:SetPoint("TOPLEFT", 4, -114)
  win.switch:SetSize(372, 60)
  local sl = UI.Text(win.switch, BT.Font("GameFontNormal"), "declare_dkp")
  sl:SetPoint("TOPLEFT", 0, 0)
  win.track = CreateFrame("Frame", nil, win.switch)
  win.track:SetPoint("TOPLEFT", 0, -22)
  win.track:SetSize(372, 30)
  local tb = win.track:CreateTexture(nil, "BACKGROUND")
  tb:SetAllPoints(); tb:SetColorTexture(unpack(UI.colors.field))
  win.fill = win.track:CreateTexture(nil, "BORDER")
  win.fill:SetPoint("TOPLEFT"); win.fill:SetPoint("BOTTOMLEFT"); win.fill:SetWidth(1)
  win.fill:SetColorTexture(.43, .68, .56, .55)
  local lNo = UI.Text(win.track, BT.Font("GameFontDisableSmall")); lNo:SetPoint("LEFT", 10, 0); lNo:SetText(L.no)
  local lYes = UI.Text(win.track, BT.Font("GameFontDisableSmall")); lYes:SetPoint("RIGHT", -10, 0); lYes:SetText(L.yes)
  win.knob = CreateFrame("Button", nil, win.track)
  win.knob:SetSize(90, 30)
  local kb = win.knob:CreateTexture(nil, "ARTWORK"); kb:SetAllPoints(); kb:SetColorTexture(.72, .60, .38, 1)
  win.knobText = UI.Text(win.knob, BT.Font("GameFontNormal")); win.knobText:SetPoint("CENTER")
  win.knobText:SetTextColor(.05, .04, .04)
  -- drag it: let go at the far right for Yes; anywhere else goes back to No
  win.dragging = false
  win.knob:RegisterForDrag("LeftButton")
  win.knob:SetScript("OnMouseDown", function()
    if info and info.state ~= "ok" and not sent and not pressed and not returning then win.dragging = select(1, GetCursorPosition()) / win.track:GetEffectiveScale() end
  end)
  win.knob:SetScript("OnMouseUp", function()
    if not win.dragging then return end
    local left = win.knob:GetLeft() - win.track:GetLeft()
    win.dragging = nil
    setYes(left >= win.track:GetWidth() - win.knob:GetWidth() - 6)
  end)
  win.knob:SetScript("OnUpdate", function()
    if win.dragging then
      local x = select(1, GetCursorPosition()) / win.track:GetEffectiveScale() - win.track:GetLeft() - win.knob:GetWidth() / 2
      x = math.max(0, math.min(win.track:GetWidth() - win.knob:GetWidth(), x))
      win.knob:ClearAllPoints()
      win.knob:SetPoint("LEFT", win.track, "LEFT", x, 0)
      win.fill:SetWidth(math.max(1, x + win.knob:GetWidth()))
    end
  end)
  -- Only this window needs both edges of X. Use its existing override slot.
  local buttonName = ADDON .. "DeclareHold"
  local hold = CreateFrame("Button", buttonName, win.switch)
  win.hold, win.ring = hold, {}
  hold:SetPoint("TOPRIGHT", -2, 8)
  hold:EnableMouse(false)
  hold:SetSize(28, 28)
  win.holdIcon=nativePrompt(hold) or false
  if not win.holdIcon then
    local icon = UI.Text(hold, BT.Font("GameFontNormal"))
    icon:SetPoint("CENTER")
    icon:SetText(UI.PadIcon("PAD3", 21, "X"))
    win.disc=holdArt(hold,"indicator-BG","BACKGROUND",0) or false
    win.nativeRing=holdArt(hold,"indicator","ARTWORK",0) or false
    local gold,atlas=holdArt(hold,"loadBar","ARTWORK",-1,RIM_SIZE)
    win.gold=gold or false
    win.paintTrail=false
    if win.nativeRing and gold and atlas.leftTexCoord and atlas.rightTexCoord
        and atlas.topTexCoord and atlas.bottomTexCoord then
      win.paintTrail,win.trailRows=nativeTrail(hold,atlas)
    end
    win.flash=holdArt(hold,"loadBar-glw-BG","BACKGROUND",1,RIM_SIZE) or false
    if win.gold then win.gold:SetAlpha(0) end
    if win.flash then win.flash:SetAlpha(.35); win.flash:Hide() end
    win.coverage={}
    -- Only clients without usable atlas coordinates need a drawn rim.
    for i = 1, win.paintTrail and 0 or 64 do
      local arc = hold:CreateTexture(nil, "ARTWORK",nil,-1)
      if win.nativeRing then arc:SetVertexColor(.76,.66,.49) end
      local a = (i-.5) * math.pi / 32
      arc:SetSize(1.45, 1.8)
      local radius=win.nativeRing and (RIM_SIZE/2-1) or 12
      arc:SetPoint("CENTER", hold, "CENTER", radius * math.sin(a), radius * math.cos(a))
      arc:SetColorTexture(1, 1, 1, 1)
      arc:SetRotation(-a)
      win.ring[i] = arc
    end
    win.spark = hold:CreateTexture(nil, "OVERLAY", nil, 5)
    win.spark:SetTexture("Interface\\Cooldown\\star4")
    win.spark:SetBlendMode("ADD")
    win.spark:SetVertexColor(1,.86,.55)
    win.spark:SetSize(14,14)
    win.spark:Hide()
  end
  local function reset()
    stopPrompt()
    pressed, returning, win.dragging = nil, nil, false
    slide(yes and 1 or 0)
  end
  local function focused()
    return win:IsShown() and BT.GamePad.HasFocus(win) and not (InCombatLockdown and InCombatLockdown())
  end
  hold:HookScript("OnHide",reset)
  hold:RegisterForClicks("AnyDown", "AnyUp")
  hold:SetScript("OnClick", function(_, _, down)
    if not focused() or not info or info.phase ~= 2 or info.state == "ok" or sent or win.dragging then return end
    if down then
      if pressed then return end
      pressed, returning = GetTime(), nil
      if win.holdIcon and not yes then win.holdIcon:BeginHold(HOLD) end
      slide(yes and 1 or 0)
    elseif pressed then
      local complete = GetTime() - pressed >= HOLD
      stopPrompt()
      pressed = nil
      if yes or not complete then
        yes, returning, origin = false, GetTime(), progress
        paint()
      else
        setYes(true)
      end
    end
  end)
  win.ctx.secure = { ALT = buttonName }
  win:HookScript("OnHide", reset)
  win.switch:SetScript("OnUpdate", function()
    if pressed then
      if not focused() then reset() return end
      if not yes then slide((GetTime() - pressed) / HOLD) end
    elseif returning then
      local t = (GetTime() - returning) / RETURN
      if t >= 1 then reset() else slide(origin * (1 - t)^2) end
    end
  end)
  win.switchNote = UI.Text(c, BT.Font("GameFontHighlightSmall"), "declare_dkp_note")
  win.switchNote:SetPoint("TOPLEFT", 4, -182)
  win.switchNote:SetWidth(372); win.switchNote:SetJustifyH("LEFT")
  win.phase1 = UI.Text(c, BT.Font("GameFontHighlightSmall"), "declare_phase1")
  win.phase1:SetPoint("TOPLEFT", 4, -114)
  win.phase1:SetWidth(372); win.phase1:SetJustifyH("LEFT")
  win.state = UI.Text(c, BT.Font("GameFontHighlightSmall"))
  win.state:SetPoint("TOPLEFT", 4, -240)
  win.state:SetWidth(372); win.state:SetJustifyH("LEFT")
  win.confirm = UI.Button(c, 180, 32, preview and "close" or "declare_confirm", confirm)
  win.confirm:SetPoint("BOTTOM", 0, 2)
  win.confirm:SetPadKey("PAD1")
  win.hintFn = function() return preview and L.test_hold_note or L.declare_hint end
  win.ctx.onAction = function(action)
    if action == "BACK" then win:Hide()
    elseif action == "LEFT" or action == "RIGHT" then
      if info and info.state ~= "ok" and not sent then
        local i = 1
        for k, s in ipairs(SPECS) do if s == spec then i = k end end
        i = math.max(1, math.min(#SPECS, i + (action == "RIGHT" and 1 or -1)))
        spec = SPECS[i]
        paint()
      end
    elseif action == "ACCEPT" then confirm() end
  end
  if preview then return end
  -- a fight hides it; it comes back after the fight while still to answer
  BT.On("PLAYER_REGEN_DISABLED", function()
    if win:IsShown() and not (info and info.state == "ok") then hiddenByFight = true; win:Hide() end
  end)
  BT.On("PLAYER_REGEN_ENABLED", function()
    if hiddenByFight then hiddenByFight = nil; if info and info.state ~= "ok" then win:Show(); paint() end end
  end)
end

-- the master looter asks (or confirms): { ml, phase, crew, spec, state, active }
function D.Ask(i)
  if type(i) ~= "table" then return end
  if not win then build() end
  local fresh = not info or info.crew ~= i.crew or info.state ~= i.state or info.raidId ~= i.raidId or info.ml ~= i.ml or info.phase ~= i.phase
  if fresh then
    stopPrompt()
    pressed, returning, win.dragging = nil, nil, false
  end
  info = i
  if i.state == "ok" then
    spec, yes, sent = i.spec, i.active and true or false, false
    paint()
    if win:IsShown() then BT.After(3, function() if info and info.state == "ok" and win:IsShown() then win:Hide() end end) end
    return
  end
  if fresh or not spec then spec, yes, sent = i.spec or "dps", false, false end
  win.team:SetText(teamText(i.crew))
  win.phase:SetText(BT.Lf("declare_phase", i.phase or 1))
  paint()
  if InCombatLockdown and InCombatLockdown() then hiddenByFight = true return end
  win:Show()
end
function D.Info() return info end
-- the raider's own window again (/bt declare for a raider)
function D.OpenMine()
  if info then
    if not win then build() end
    win.team:SetText(teamText(info.crew)); win.phase:SetText(BT.Lf("declare_phase", info.phase or 1))
    paint(); win:Show()
    return true
  end
  return false
end
function D.Window() return win end
end

setupRaider(D,ADDON,false)
local sample={}
setupRaider(sample,ADDON.."Test",true)
function D.TestHold()
  if InCombatLockdown and InCombatLockdown() then BT.Print(L.combat_wait);return end
  local w=sample.Window()
  if w and w:IsShown() then w:Hide() end
  sample.Ask({phase=2,crew=L.test_hold,spec="dps",state="ask",raidId={}})
  return sample.Window()
end

-- ---------------------------------------------------------------------------
--  The raid runner's board (/bt declare): each raider of the team here, their
--  role (a warning when it isn't the roster's), Dad KP yes / no / waiting
-- ---------------------------------------------------------------------------
local list

-- a raider's name in their class colour (the game's, from their character)
local function className(p)
  local class
  if p.guid and GetPlayerInfoByGUID then
    local ok, _, eng = pcall(GetPlayerInfoByGUID, p.guid)
    class = ok and eng or nil
  end
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  if c and c.r then return ("|cff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255) .. p.name .. "|r" end
  return BT.PlayerTag(p.name, { noLevel = true })
end

local function changeMenu(p)
  local S = BT.RaidPointsSession
  local _, phase = S.QuickPeople()
  local opts = {}
  for _, s in ipairs(SPECS) do
    if phase == 2 then
      opts[#opts + 1] = { text = roleIcon(s, 16) .. " " .. L[s] .. "  ·  " .. L.loot_roll_dkp_on, onClick = function() D.Change(p, s, true) end }
      opts[#opts + 1] = { text = roleIcon(s, 16) .. " " .. L[s] .. "  ·  " .. L.loot_roll_dkp_off, onClick = function() D.Change(p, s, false) end }
    else
      opts[#opts + 1] = { text = roleIcon(s, 16) .. " " .. L[s], onClick = function() D.Change(p, s, false) end }
    end
  end
  opts[#opts + 1] = { text = L.cancel }
  UI.Menu(BT.Lf(p.declared and "declare_change_q" or "declare_set_q", p.name), opts)
end

-- the raid's runner sets or changes a raider's declaration (noted when it changes)
function D.Change(p, s, active)
  local S = BT.RaidPointsSession
  local was, wasActive, declared = p.spec, p.active or false, p.declared
  if not S.QuickDeclare(p.id, s, active, true) then BT.Print(L.raid_ledger_failed) return end
  if declared and (was ~= p.spec or wasActive ~= (p.active or false)) then
    local text = BT.Lf("declare_changed", BT.me or "?", p.name, L[was] or was, L[s] or s,
      wasActive and L.loot_roll_dkp_on or L.loot_roll_dkp_off, p.active and L.loot_roll_dkp_on or L.loot_roll_dkp_off)
    BT.Print(text)
    if BT.LootRoll and BT.LootRoll.SayRaid then BT.LootRoll.SayRaid(text) end
  end
  if BT.LootRoll and BT.LootRoll.Confirm then BT.LootRoll.Confirm(p) end
  D.RefreshBoard()
end

function D.RefreshBoard()
  if not board or not board:IsShown() then return end
  local S = BT.RaidPointsSession
  local people, phase, crew
  if S and S.QuickPeople then people, phase, crew = S.QuickPeople() end
  if not people then board:Hide() return end
  local ready, present = 0, 0
  local rows = {}
  -- first: the Company's other guild with no character here, to decide
  for _, u in ipairs(S and S.QuickUnknown and S.QuickUnknown() or {}) do
    rows[#rows + 1] = { unknown = u, name = u.name }
  end
  local approvals = #rows
  for _, p in ipairs(people or {}) do
    if p.guid then
      present = present + 1
      if p.declared then ready = ready + 1 end
      rows[#rows + 1] = p
    end
  end
  board.phase = phase
  board.summary:SetText(teamText(crew) .. "    " .. BT.Lf("declare_board_line", phase or 1, ready, present))
  board.alert:SetShown(approvals > 0)
  if approvals > 0 then board.alert:SetText(BT.Lf("declare_approval", approvals)) end
  list:SetData(rows, approvals <= (board.pendingCount or 0))
  board.pendingCount = approvals
end

local function buildBoard()
  board = UI.Window(ADDON .. "DeclareBoard", 520, 480, "declare_board_title")
  local c = board.content
  board.summary = UI.Text(c, BT.Font("GameFontHighlightSmall"))
  board.summary:SetPoint("TOPLEFT", 0, 0)
  board.summary:SetWidth(480); board.summary:SetJustifyH("LEFT")
  board.summary:SetHeight(22)
  board.pendingCount = 0
  board.alert = UI.Text(c, BT.Font("GameFontNormal"))
  board.alert:SetPoint("TOPLEFT", 0, -22)
  board.alert:SetTextColor(1, .63, .16)
  board.alert:SetWidth(480)
  board.alert:SetJustifyH("LEFT")
  list = UI.VList(c, { rows = 12, rowH = 26, width = 480,
    cols = { { x = 8, w = 190 }, { x = 202, w = 36 }, { x = 242, w = 196 }, { x = 442, w = 34 } } })
  list.frame:SetPoint("TOPLEFT", 0, -48)
  list.render = function(row, p)
    if not rawget(row, "approvalTint") then
      row.approvalTint = row:CreateTexture(nil, "BACKGROUND")
      row.approvalTint:SetAllPoints()
      row.approvalTint:SetColorTexture(.95, .42, .04, .25)
    end
    row.approvalTint:SetShown(p.unknown ~= nil)
    if p.unknown then
      row.cols[1]:SetText(BT.PlayerTag(p.name, { noLevel = true }))
      row.cols[2]:SetText("|cffff8000[!]|r")
      row.cols[3]:SetText("|cffe3d8c4" .. L.declare_review .. "|r")
      row.cols[4]:SetText("")
      return
    end
    row.cols[1]:SetText(className(p))
    row.cols[2]:SetText(p.declared and roleIcon(p.spec, 18) or ("|cff978f9a" .. roleIcon(p.rosterSpec or p.spec, 14) .. "|r"))
    -- a role other than the roster's: a warning
    local mismatch = p.declared and p.rosterSpec and p.spec ~= p.rosterSpec
    row.cols[3]:SetText(mismatch and ("|cffd8423f" .. BT.Lf("declare_mismatch", L[p.rosterSpec] or p.rosterSpec) .. "|r")
      or (p.declared and board.phase == 2 and (p.active and L.loot_roll_dkp_on or L.loot_roll_dkp_off)) or "")
    row.cols[4]:SetText(p.declared and READY or WAIT)
  end
  list.onClick = function(p)
    if p.unknown then
      local S = BT.RaidPointsSession
      UI.Menu(BT.Lf("loot_roll_unknown_q", p.name, p.unknown.guild or "?"), {
        { text = L.loot_roll_unknown_yes, onClick = function() if BT.LootRoll then BT.LootRoll.Adopt(p.name) end; D.RefreshBoard() end },
        { text = L.loot_roll_unknown_no, onClick = function() S.QuickDecline(p.unknown.key); D.RefreshBoard() end },
        { text = L.cancel } })
      return
    end
    changeMenu(p)
  end
  list.onActivate = list.onClick
  local again = UI.Button(c, 220, 30, "declare_again", function()
    local n = BT.LootRoll and BT.LootRoll.AskDeclare and BT.LootRoll.AskDeclare(true) or 0
    BT.Print(BT.Lf("declare_asked", n))
  end)
  again:SetPoint("BOTTOMLEFT", 0, 2)
  again:SetPadKey("PAD3")
  local mine = UI.Button(c, 220, 30, "declare_mine", function() if not D.OpenMine() and BT.LootRoll then BT.LootRoll.AskDeclare(true) end end)
  mine:SetPoint("BOTTOMRIGHT", 0, 2)
  mine:SetPadKey("PAD4")
  board.hintFn = function() return L.declare_board_hint end
  board.ctx.onAction = function(action)
    if action == "BACK" then board:Hide()
    elseif action == "ALT" then again:Click()
    elseif action == "ALT2" then mine:Click()
    else list:HandleAction(action) end
  end
  if BT.LootRoll and BT.LootRoll.OnChange then BT.LootRoll.OnChange(function() D.RefreshBoard() end) end
end

function D.HideBoard()
  if board then board:Hide() end
end
function D.Board()
  if not board then buildBoard() end
  board:Show()
  D.RefreshBoard()
end
D.READY, D.NOT, D.WAIT = READY, NOT, WAIT

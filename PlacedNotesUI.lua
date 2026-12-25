local ADDON, BT = ...

-- ============================================================================
--  Placed Notes: the notice board and the note form (rules: PlacedNotes.lua)
--
--  The board is a small panel that comes up by itself when the player walks
--  within reach of a note, so it is NOT a Blacktide window: it never takes
--  the controller, the keyboard or Escape, and it stays away during a fight.
--  The form (pin a note / edit one) is opened on purpose and is a window
--  like any other.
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
local confirming          -- the note "Take down" was pressed once for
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

local function buildBoard()
  local f = UI.Box(UIParent)
  board = f
  f:SetSize(360, 380)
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

  f.heading = UI.Text(f, BT.Font("GameFontNormal"), "note_board")
  f.heading:SetPoint("TOPLEFT", 14, -12)
  f.heading:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  f.count = UI.Text(f, BT.Font("GameFontHighlightSmall"))
  f.count:SetPoint("LEFT", f.heading, "RIGHT", 10, 0)
  f.count:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  f.close = UI.Button(f, 22, 22, nil, function() NU.Close() end)
  f.close:SetLabel("×")
  f.close:SetPoint("TOPRIGHT", -8, -8)

  f.title = UI.Text(f, BT.Font("GameFontNormalLarge"))
  f.title:SetPoint("TOPLEFT", 16, -44)
  f.title:SetPoint("RIGHT", -16, 0)
  f.title:SetJustifyH("LEFT")
  f.title:SetWordWrap(true)
  f.title:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  f.meta = UI.Text(f, BT.Font("GameFontHighlightSmall"))
  f.meta:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
  f.meta:SetPoint("RIGHT", -16, 0)
  f.meta:SetJustifyH("LEFT")
  f.meta:SetWordWrap(true)
  f.meta:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  f.sign = UI.Text(f, BT.Font("GameFontHighlight"))
  f.sign:SetPoint("BOTTOMRIGHT", -18, 48)
  f.sign:SetJustifyH("RIGHT")
  f.sign:SetTextColor(C.text[1], C.text[2], C.text[3])

  f.scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
  f.scroll:SetPoint("TOPLEFT", f.meta, "BOTTOMLEFT", 0, -12)
  f.scroll:SetPoint("BOTTOMRIGHT", -34, 92)
  f.page = CreateFrame("Frame", nil, f.scroll)
  f.page:SetSize(300, 10)
  f.scroll:SetScrollChild(f.page)
  f.text = UI.Text(f.page, BT.Font("GameFontHighlight"))
  f.text:SetPoint("TOPLEFT")
  f.text:SetWidth(300)
  f.text:SetJustifyH("LEFT")
  f.text:SetJustifyV("TOP")
  f.text:SetWordWrap(true)
  f.text:SetSpacing(3)
  f.text:SetTextColor(C.text[1], C.text[2], C.text[3])

  f.prev = UI.Button(f, 26, 24, nil, function() NU.Step(-1) end)
  f.prev:SetLabel("<")
  f.prev:SetPoint("BOTTOMLEFT", 12, 12)
  f.next = UI.Button(f, 26, 24, nil, function() NU.Step(1) end)
  f.next:SetLabel(">")
  f.next:SetPoint("LEFT", f.prev, "RIGHT", 4, 0)
  f.edit = UI.Button(f, 60, 24, "note_edit", function()
    if notes[at] then NU.Open(notes[at]) end
  end)
  f.edit:SetPoint("LEFT", f.next, "RIGHT", 8, 0)
  f.del = UI.Button(f, 96, 24, nil, function()
    local note = notes[at]
    if not note then return end
    if confirming ~= note.id then
      confirming = note.id
      f.del:SetLabel(L.note_delete_sure)
      return
    end
    confirming = nil
    local title = note.title
    local ok, err, n = PN.Delete(note.id, PN.Actor(), PN.api.Now())
    if ok then BT.Print(BT.Lf("note_taken_down", PN.Display(title))) else BT.Print(PN.Reason(err, n)) end
  end)
  f.del:SetPoint("LEFT", f.edit, "RIGHT", 4, 0)
  f.pin = UI.Button(f, 120, 24, "note_pin_here", function() NU.Open() end)
  f.pin:SetPoint("BOTTOMRIGHT", -12, 12)
end

local function render()
  local f = board
  local note = notes[at]
  if not note then return end
  local now = PN.api.Now()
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
  f.page:SetHeight(math.max(10, f.text:GetStringHeight() or 10))
  f.scroll:SetVerticalScroll(0)

  -- the name, then rank and guild as the roster has them now
  local sign = PN.Display(note.author)
  local who = BT.roster and BT.roster[note.author]
  local guild = BT.GuildName()
  local under = (who and who.rank and guild) and (who.rank .. ", " .. guild) or guild
  if under then sign = sign .. "\n" .. PN.Display(under) end
  f.sign:SetText(sign)

  f.prev:SetShown(#notes > 1)
  f.next:SetShown(#notes > 1)
  local mine = PN.CanModify(note, PN.Actor())
  f.edit:SetShown(mine)
  f.del:SetShown(mine)
  f.del:SetLabel(L.note_delete)
  confirming = nil
end

local function show()
  if closed or #notes == 0 or UI.InFight() then return end
  if not board then buildBoard() end
  render()
  fadeTo(1)
end

function NU.Step(by)
  if #notes == 0 then return end
  at = (at - 1 + by) % #notes + 1
  render()
end

-- The X: gone for this spot until the player walks away and comes back.
function NU.Close()
  closed = true
  if board then fadeTo(0) end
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
  show()
end, function()
  closed = false
  notes, at = {}, 1
  if board then fadeTo(0) end
end)

-- a fight: the board steps aside and returns when it is over
BT.On("PLAYER_REGEN_DISABLED", function() if board and NU.Showing() then fadeTo(0) end end)
BT.On("PLAYER_REGEN_ENABLED", function() BT.After(0.5, show) end)

-- ---------------------------------------------------------------------------
--  The form: pin a note where the player stands, or edit one
-- ---------------------------------------------------------------------------
local editing     -- the note being edited, or nil for a new one
local place       -- { mapID, x, y } for a new note, taken when the form opens
local radius, expiry

local function expiryLabel()
  if expiry == "keep" then return L.note_expiry_keep end
  local days = EXPIRIES[expiry]
  if days == 0 then return L.note_never end
  if days == 1 then return L.note_in_day end
  return BT.Lf("note_in_days", days)
end

local function refreshForm()
  local w = form
  if not w or not radius then return end
  w.radiusValue:SetText(BT.Lf("note_yards", radius))
  w.expiry:SetLabel(expiryLabel())
  local title, text = PN.Clean(w.titleBox:GetText(), false), PN.Clean(w.text:GetText(), true)
  local tl, xl = PN.MAX_TITLE - PN.Length(title), PN.MAX_TEXT - PN.Length(text)
  w.titleLeft:SetText(tostring(tl))
  w.textLeft:SetText(tostring(xl))
  local bad, dim = C.blood or C.border, C.dim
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
  local days = expiry ~= "keep" and EXPIRIES[expiry] or nil
  local note, err, n
  if editing then
    local f = { title = w.titleBox:GetText(), text = w.text:GetText(), radius = radius }
    if days == 0 then f.expires = false elseif days then f.expires = now + days * DAY end
    focus = editing.id
    note, err, n = PN.Edit(editing.id, f, PN.Actor(), now)
  else
    closed = false           -- the player's own new note brings the board back
    note, err, n = PN.Create({
      mapID = place[1], x = place[2], y = place[3],
      title = w.titleBox:GetText(), text = w.text:GetText(),
      radius = radius, expires = (days and days > 0) and (now + days * DAY) or nil,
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
  show()
end

local function buildForm()
  local w = UI.Window("BlacktideNoteFrame", 480, 430, "note_form_new", { plaqueW = 240 })
  form = w
  w.hintFn = function() return "" end
  local c = w.content

  local tl = UI.Text(c, BT.Font("GameFontNormal"), "note_f_title")
  tl:SetPoint("TOPLEFT", 0, 0)
  tl:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  w.titleLeft = UI.Text(c, BT.Font("GameFontHighlightSmall"))
  w.titleLeft:SetPoint("TOPRIGHT", 0, 0)
  w.titleBox = UI.EditBox(c, 440, 26)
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
  w.text, area = UI.ScrollEditBox(c, 440, 150)
  area:SetPoint("TOPLEFT", 0, -74)
  w.text:SetTextInsets(8, 8, 6, 6)
  w.text:SetScript("OnEnterPressed", nil)                -- Enter = a new line here
  w.text:SetScript("OnTabPressed", function() w.titleBox:SetFocus() end)
  w.text:HookScript("OnTextChanged", refreshForm)

  local rl = UI.Text(c, BT.Font("GameFontNormal"), "note_f_radius")
  rl:SetPoint("TOPLEFT", 0, -240)
  rl:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  w.less = UI.Button(c, 26, 24, nil, function() radius = math.max(PN.MIN_RADIUS, radius - 5); refreshForm() end)
  w.less:SetLabel("-")
  w.less:SetPoint("TOPLEFT", 150, -236)
  w.radiusValue = UI.Text(c, BT.Font("GameFontHighlight"))
  w.radiusValue:SetPoint("LEFT", w.less, "RIGHT", 6, 0)
  w.radiusValue:SetWidth(90)
  w.radiusValue:SetJustifyH("CENTER")
  w.more = UI.Button(c, 26, 24, nil, function() radius = math.min(PN.MAX_RADIUS, radius + 5); refreshForm() end)
  w.more:SetLabel("+")
  w.more:SetPoint("LEFT", w.radiusValue, "RIGHT", 6, 0)

  local el = UI.Text(c, BT.Font("GameFontNormal"), "note_f_expires")
  el:SetPoint("TOPLEFT", 0, -274)
  el:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  w.expiry = UI.Button(c, 154, 24, nil, function()
    if expiry == "keep" then expiry = 1 else expiry = expiry % #EXPIRIES + 1 end
    refreshForm()
  end)
  w.expiry:SetPoint("TOPLEFT", 150, -270)

  w.status = UI.Text(c, BT.Font("GameFontHighlightSmall"), "note_f_local")
  w.status:SetPoint("TOPLEFT", 0, -306)
  w.status:SetWidth(440)
  w.status:SetJustifyH("LEFT")
  w.status:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  w.save = UI.Button(c, 130, 26, "note_f_save", save)
  w.save:SetPoint("BOTTOMRIGHT", 0, 0)
  w.cancel = UI.Button(c, 100, 26, "note_f_cancel", function() w:Hide() end)
  w.cancel:SetPoint("RIGHT", w.save, "LEFT", -8, 0)

  w.ctx.onAction = function(action)
    if action == "BACK" then
      local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
      if f then f:ClearFocus() else w:Hide() end
    elseif action == "ACCEPT" then save() end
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
  w.status:SetText(L.note_f_local)
  w.titleBox:SetText(note and note.title or "")
  w.text:SetText(note and note.text or "")
  radius = math.max(PN.MIN_RADIUS, math.min(PN.MAX_RADIUS, note and note.radius or PN.DEFAULT_RADIUS))
  expiry = (note and note.expires) and "keep" or 1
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
  elseif cmd == "list" then
    local now = PN.api.Now()
    local all = PN.All(now)
    if #all == 0 then BT.Print(L.note_list_none) return end
    BT.Print(BT.Lf("note_list_head", #all))
    for i, n in ipairs(all) do
      local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(n.mapID)
      DEFAULT_CHAT_FRAME:AddMessage(("  %d. %s - %s, %s"):format(i, PN.Display(n.title), PN.Display(n.author),
        info and info.name or ("#" .. n.mapID)))
    end
  elseif cmd == "delete" or cmd == "remove" then
    local now = PN.api.Now()
    local note = PN.All(now)[tonumber(arg) or 0]
    if not note then BT.Print(L.note_err_not_found) return end
    local title = note.title
    local ok, err, n = PN.Delete(note.id, PN.Actor(), now)
    if ok then BT.Print(BT.Lf("note_taken_down", PN.Display(title))) else BT.Print(PN.Reason(err, n)) end
  elseif cmd == "on" or cmd == "off" then
    PN.SetEnabled(cmd == "on")
    BT.Print(cmd == "on" and L.note_on or L.note_off)
  else
    BT.Print(L.help_note)
  end
end

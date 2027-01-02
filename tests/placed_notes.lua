-- Placed Notes (the real PlacedNotes.lua and PlacedNotesUI.lua): what a note
-- may hold, who may change it, what is kept between sessions, when the board
-- comes and goes, and the board, the form and /bt note against stand-in frames.
local noop = function() end
local old = { CreateFrame = CreateFrame, UIParent = UIParent, UnitGUID = UnitGUID, DEFAULT_CHAT_FRAME = DEFAULT_CHAT_FRAME,
  C_Map = C_Map, GetCurrentKeyBoardFocus = GetCurrentKeyBoardFocus }

-- ---------------------------------------------------------------- stand-ins
local function widget()
  local w = { shown = true, alpha = 1, text = "", scripts = {} }
  local m = {}
  function m:SetPadKey(key) self.padKey=key end
  function m:CreateTexture() return widget() end
  function m:SetSize(width,height) self.height=height end
  function m:GetHeight() return self.height end
  function m:SetHeight(h) self.height=h end
  function m:CreateMaskTexture() return widget() end
  function m:SetTexture(file) self.texture=file; return true end
  function m:SetTexCoord(l,r,t,b) self.bottom=b end
  function m:AddMaskTexture(mask) self.mask=mask end
  function m:SetText(t) self.text = tostring(t or ""); if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end end
  function m:GetText() return self.text end
  function m:SetLabel(t) self.label = tostring(t or "") end
  function m:SetScript(k, fn) self.scripts[k] = fn end
  function m:HookScript(k, fn)
    local was = self.scripts[k]
    self.scripts[k] = was and function(...) was(...); fn(...) end or fn
  end
  function m:Show() self.shown = true end
  function m:Hide() self.shown = false end
  function m:SetShown(v) self.shown = v and true or false end
  function m:IsShown() return self.shown end
  function m:SetAlpha(a) self.alpha = a end
  function m:GetAlpha() return self.alpha end
  function m:GetStringHeight() return 40 end
  function m:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
  function m:Click() if self.shown and self.onClick then self.onClick(self) end end
  return setmetatable(w, { __index = function(_, k) return m[k] or noop end })
end
CreateFrame = function() return widget() end
UIParent = widget()
UnitGUID = function() return "Player-1-0000AAAA" end
GetCurrentKeyBoardFocus = function() end
C_Map = { GetMapInfo = function() return { name = "The Barrens" } end }
local chat = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, s) chat[#chat + 1] = s end }

local events, printed, fight = {}, {}, false
local strings = {}
assert(loadfile("Locale.lua"))("Blacktide", strings)
local EN = strings.strings.en
local B = {
  db = {}, me = "Hack Hellfury", roster = { ["Hack Hellfury"] = { rank = "Blood Guard" } },
  L = setmetatable({}, { __index = function(_, k) return EN[k] or k end }),
  Now = function() return 0 end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  U = function(fn, ...) return fn(...) end,
  On = function(e, fn) events[e] = events[e] or {}; table.insert(events[e], fn) end,
  After = function(_, fn) fn() end,
  Err = function(_, e) error(e, 0) end,
  Print = function(s) printed[#printed + 1] = s end,
  Font = function(f) return f end,
  InGuild = function() return true end,
  GuildName = function() return "Blacktide" end,
  IsOfficerSelf = function() return false end,
}
B.Lf = function(k, ...) return B.L[k]:format(...) end
B.UI = {
  colors = { accent = { 1, 1, 1 }, text = { 1, 1, 1 }, dim = { 1, 1, 1 }, blood = { 1, 0, 0 }, border = { 1, 1, 1 } },
  Box = function() return widget() end,
  Text = function(_, _, key) local t = widget(); if key then t.text = B.L[key] end; return t end,
  Button = function(_, _, _, key, onClick) local b = widget(); b.onClick = onClick; b.label = key and B.L[key] or ""; return b end,
  EditBox = function() return widget() end,
  ScrollEditBox = function() return widget(), widget() end,
  Window = function() local w = widget(); w.shown = false; w.content = widget(); w.title = widget(); w.ctx = {}; return w end,
  InFight = function() return fight end,
}
local function fire(e) for _, fn in ipairs(events[e] or {}) do fn(e) end end

assert(loadfile("PlacedNotes.lua"))("Blacktide", B)
local PN = B.PlacedNotes

-- the stand-in world: every map is a square 1000 yards across
local world = { now = 1000000, map = 10, x = 0.9, y = 0.9, instance = false, tickers = {} }
PN.api.Now = function() return world.now end
PN.api.InInstance = function() return world.instance end
PN.api.PlayerMapPosition = function() if world.map then return world.map, world.x, world.y end end
PN.api.WorldPosition = function(map, x, y)
  if world.noWorld then return nil end
  return (map >= 900) and 2 or 1, x * 1000, y * 1000
end
PN.api.Ticker = function(_, fn)
  local t = { fn = fn, Cancel = function(self) self.off = true end }
  world.tickers[#world.tickers + 1] = t
  return t
end
local function tick() for _, t in ipairs(world.tickers) do if not t.off then t.fn() end end end
local function running() local n = 0; for _, t in ipairs(world.tickers) do if not t.off then n = n + 1 end end; return n end

local seen = {}
PN.Watch(function(list)
  local ids = {}
  for i, n in ipairs(list) do ids[i] = n.title end
  seen[#seen + 1] = "in:" .. table.concat(ids, ",")
end, function() seen[#seen + 1] = "out" end)
local function took() local s = table.concat(seen, " "); seen = {}; return s end

local hack = { guid = "Player-1-0000AAAA", name = "Hack Hellfury" }
local grunt = { guid = "Player-1-0000BBBB", name = "Ombra Nox" }
local officer = { guid = "Player-1-0000CCCC", name = "Hux Blackhorn", officer = true }
local DAY = 86400
local function fresh(db)
  db = db or {}
  PN.Open(db, "Blacktide", world.now)
  PN.Refresh(); took()
  return db
end
local function note(over, actor)
  local f = { mapID = 10, x = 0.5, y = 0.5, title = "Muster at dusk", text = "Bring water." }
  for k, v in pairs(over or {}) do f[k] = v end
  return PN.Create(f, actor or hack, world.now)
end

-- ---------------------------------------------------------------- text
check(PN.Clean("|cffff0000Red|r words") == "Red words", "placed notes: colour codes are taken out")
check(PN.Clean("a |TInterface\\Icons\\x:16|t b") == "a  b", "placed notes: textures are taken out")
check(PN.Clean("|Hitem:1234|h[Axe]|h") == "[Axe]", "placed notes: a link keeps only its words")
check(PN.Clean("|Kq1|k hidden") == "hidden", "placed notes: hidden-text codes are taken out")
check(PN.Clean("|c|cffff0000ff00ff00x") == "x", "placed notes: a code made by taking another out goes too")
check(PN.Display(PN.Clean("||cffff0000x")) == "||x", "placed notes: a pipe left over is shown as a pipe")
check(PN.Clean("one\ntwo", false) == "one two", "placed notes: a title is one line")
check(PN.Clean("one\r\ntwo\n\n\n\nthree", true) == "one\ntwo\n\nthree", "placed notes: a note keeps its lines, blank runs shortened")
check(PN.Clean(nil) == "", "placed notes: no text is empty text")
check(PN.Display("a|b |cffff0000c") == "a||b ||cffff0000c", "placed notes: what is shown has every pipe doubled")
check(PN.Length("Fázmahrok") == 9, "placed notes: length counts characters, not bytes")

-- ---------------------------------------------------------------- creating
local db = fresh()
local n1 = note()
check(n1 and n1.id == hack.guid .. ":1", "placed notes: a note's id is its author's GUID and a counter")
check(n1.author == "Hack Hellfury" and n1.radius == 15 and n1.created == world.now and n1.edited == world.now and n1.deleted == false,
  "placed notes: a new note carries its author, the default distance and the time")
check(db.placedNotes.guilds.Blacktide.notes[n1.id] == n1, "placed notes: saved under the guild")
check(note().id == hack.guid .. ":2", "placed notes: the counter goes up")
local _, err, num = note({ title = "   " })
check(err == "note_err_title_empty", "placed notes: an empty title is refused")
_, err = note({ text = "|cffff0000|r" })
check(err == "note_err_text_empty", "placed notes: a note of nothing but colour codes is empty")
_, err, num = note({ title = string.rep("a", 61) })
check(err == "note_err_title_long" and num == 60, "placed notes: a title over 60 characters is refused")
check(note({ title = string.rep("é", 60) }) ~= nil, "placed notes: 60 accented characters fit")
_, err, num = note({ text = string.rep("a", 601) })
check(err == "note_err_text_long" and num == 600, "placed notes: a note over 600 characters is refused")
_, err = note({ x = 1.2 })
check(err == "note_err_place", "placed notes: a position off the map is refused")
_, err = note({ x = 0 / 0 })
check(err == "note_err_place", "placed notes: a position that is not a number is refused")
_, err = note({ mapID = "10" })
check(err == "note_err_place", "placed notes: a map that is not a number is refused")
_, err = note({ radius = 400 })
check(err == "note_err_radius", "placed notes: a distance out of range is refused")
_, err = note({ expires = world.now - 1 })
check(err == "note_err_expiry", "placed notes: an expiry in the past is refused")
_, err = PN.Create({ mapID = 10, x = 0.5, y = 0.5, title = "a", text = "b" }, { name = "Nobody" }, world.now)
check(err == "note_err_not_allowed", "placed notes: no GUID, no note")
check(PN.Reason("note_err_title_long", 60) == EN.note_err_title_long:format(60), "placed notes: a refusal is put in words")

-- ---------------------------------------------------------------- caps
fresh()
local all = true
for _ = 1, 20 do all = all and note() ~= nil end
check(all, "placed notes: twenty notes of one author are pinned")
_, err, num = note()
check(err == "note_err_cap_author" and num == 20, "placed notes: the 21st is refused")
check(note(nil, grunt) ~= nil, "placed notes: another author still may pin")
PN.Delete(hack.guid .. ":1", hack, world.now)
check(note() ~= nil, "placed notes: taking one down makes room")
fresh()
for a = 1, 25 do
  local who = { guid = "Player-1-" .. a, name = "Hero " .. a }
  for _ = 1, 20 do note(nil, who) end
end
check(PN.Count(world.now) == 500, "placed notes: 500 notes in the guild")
_, err, num = note(nil, grunt)
check(err == "note_err_cap_guild" and num == 500, "placed notes: the 501st is refused")

-- ---------------------------------------------------------------- who may change a note
fresh()
local mine = note(nil, grunt)
check(PN.CanModify(mine, grunt), "placed notes: the author may change their note")
check(PN.CanModify(mine, officer), "placed notes: an officer may")
check(not PN.CanModify(mine, hack), "placed notes: another member may not")
check(not PN.CanModify(mine, { guid = "x", officer = "yes" }), "placed notes: only a true officer flag counts")
_, err = PN.Edit(mine.id, { title = "No" }, hack, world.now)
check(err == "note_err_not_allowed", "placed notes: an edit by someone else is refused")
_, err = PN.Delete(mine.id, hack, world.now)
check(err == "note_err_not_allowed", "placed notes: a removal by someone else is refused")

-- ---------------------------------------------------------------- editing and taking down
world.now = world.now + 100
local e = PN.Edit(mine.id, { title = "|cff00ff00New|r title", radius = 25 }, grunt, world.now)
check(e.title == "New title" and e.text == "Bring water." and e.radius == 25, "placed notes: an edit is cleaned and leaves the rest")
check(e.edited == world.now and e.created == world.now - 100, "placed notes: edited moves, created does not")
check(PN.Edit(mine.id, { text = "More." }, grunt, world.now - 500).edited == world.now + 1,
  "placed notes: edited never goes backwards, whatever the clock says")
_, err = PN.Edit(mine.id, { text = "" }, grunt, world.now)
check(err == "note_err_text_empty" and PN.Get(mine.id).text == "More.", "placed notes: an edit to nothing is refused and changes nothing")
PN.Edit(mine.id, { expires = world.now + DAY }, grunt, world.now)
check(mine.expires == world.now + DAY, "placed notes: an expiry is set")
PN.Edit(mine.id, { expires = false }, grunt, world.now)
check(mine.expires == nil, "placed notes: and cleared")
_, err = PN.Edit("nothing", { title = "x" }, grunt, world.now)
check(err == "note_err_not_found", "placed notes: a note that is not there cannot be edited")
local d = PN.Delete(mine.id, officer, world.now)
check(d and d.deleted and d.text == "" and PN.Get(mine.id) ~= nil, "placed notes: an officer takes it down; a tombstone with no words is kept")
check(#PN.ForMap(10, world.now) == 0, "placed notes: it is no longer on the map")
_, err = PN.Delete(mine.id, grunt, world.now)
check(err == "note_err_not_found", "placed notes: it cannot be taken down twice")
_, err = PN.Edit(mine.id, { title = "Back" }, grunt, world.now)
check(err == "note_err_not_found", "placed notes: or edited back to life")

-- ---------------------------------------------------------------- kept between sessions
do
  local saved = fresh()
  local keep, gone, short = note(), note(), note({ expires = world.now + DAY })
  PN.Delete(gone.id, hack, world.now)
  PN.Open(saved, "Blacktide", world.now + 10)                       -- a reload
  check(PN.Get(keep.id) and PN.Get(keep.id).title == "Muster at dusk", "placed notes: a note is there after a reload")
  check(#PN.ForMap(10, world.now + 10) == 2, "placed notes: the map index is rebuilt")
  check(note().id == hack.guid .. ":4", "placed notes: the counter carries on, so no id is used twice")
  check(#PN.ForMap(10, world.now + 2 * DAY) == 2 and PN.Get(short.id) ~= nil, "placed notes: an expired note is hidden but kept for now")
  PN.Open(saved, "Blacktide", world.now + 29 * DAY)
  check(PN.Get(gone.id) ~= nil, "placed notes: a tombstone is kept 29 days on")
  PN.Open(saved, "Blacktide", world.now + 31 * DAY)
  check(PN.Get(gone.id) == nil and PN.Get(short.id) ~= nil, "placed notes: purged after 30; an expired note 30 days past its expiry")
  PN.Open(saved, "Blacktide", world.now + 33 * DAY)
  check(PN.Get(short.id) == nil and PN.Get(keep.id) ~= nil, "placed notes: then purged; a live note never is")
  PN.Open(saved, "The Tide Rises", world.now)
  check(PN.Count(world.now) == 0 and note() ~= nil and PN.Count(world.now) == 1, "placed notes: another guild has its own notes")
  PN.Open(saved, "Blacktide", world.now)
  check(PN.Count(world.now) == 2, "placed notes: and the first guild's are untouched")
  saved.placedNotes.guilds.Blacktide.notes.junk = "not a note"
  saved.placedNotes.guilds.Blacktide.notes.wrong = { id = "other", mapID = 10 }
  PN.Open(saved, "Blacktide", world.now)
  check(PN.Get("junk") == nil and PN.Get("wrong") == nil, "placed notes: damaged saved data is dropped")
  PN.Open(saved, nil, world.now)
  _, err = note()
  check(err == "note_err_no_guild" and #PN.All(world.now) == 0 and not PN.Ready(), "placed notes: outside the guild there are no notes")
end

-- ---------------------------------------------------------------- near a note
world.tickers = {}
fresh()
check(running() == 0 and took() == "", "placed notes: no ticker on a map with no notes")
local a = note({ title = "A" })                       -- at 0.5, 0.5, seen within 15 yards
check(running() == 1 and took() == "", "placed notes: a note on this map starts the ticker; far away shows nothing")
local trackedNote
B.Relic={Sync=function(n) trackedNote=n end}
world.x, world.y = 0.5, 0.514
tick()
check(took() == "in:A", "placed notes: within the distance the board is called")
check(trackedNote==a,"placed notes: nearest note offered to world pin")
tick()
check(took() == "", "placed notes: and not again while nothing changes")
world.y = 0.517
tick()
check(took() == "", "placed notes: just past the edge the board stays")
world.y = 0.519
tick()
check(took() == "out", "placed notes: past the slack it goes")
check(trackedNote==a and not PN.Nearest(),"placed notes: leaving read range keeps the world marker")
world.y=.538;tick()
check(trackedNote==a and not PN.Nearest() and took()=="","visible 38 yards away without opening")
world.y=.545;tick()
check(not trackedNote and not PN.Visual(),"release world marker past visual range")
B.Relic=nil
world.y = 0.517
tick()
check(took() == "", "placed notes: coming back needs the distance itself, not the slack")
world.y = 0.515
tick()
check(took() == "in:A", "placed notes: at the distance it shows again")
world.now = world.now + 5
local b = note({ title = "B", y = 0.52 })
check(took() == "in:A,B", "placed notes: a second note in reach joins, oldest first")
PN.Edit(a.id, { text = "New words." }, hack, world.now)
check(took() == "in:A,B", "placed notes: an edit tells the board again")
PN.Delete(a.id, hack, world.now)
check(took() == "in:B", "placed notes: a note taken down leaves the board")
PN.Delete(b.id, hack, world.now)
check(took() == "out" and running() == 0, "placed notes: the last one taken down closes it and stops the ticker")
a = note({ title = "A", y = 0.515 })
check(took() == "in:A", "placed notes: a note pinned where the player stands shows at once")
world.instance = true
tick()
check(took() == "out" and running() == 0, "placed notes: inside an instance the board goes and the ticker stops")
world.instance = false
fire("ZONE_CHANGED_NEW_AREA")
check(took() == "in:A", "placed notes: back in the world it returns")
world.map = nil
tick()
check(took() == "out" and running() == 1, "placed notes: retry a temporarily unreadable position")
world.map = 11
fire("ZONE_CHANGED")
check(took() == "" and running() == 0, "placed notes: a note on another map is not shown, and no ticker runs there")
world.map = 10
fire("ZONE_CHANGED")
check(took() == "in:A", "placed notes: back on its map it is")
PN.SetEnabled(false)
check(took() == "out" and running() == 0 and B.db.placedNotesOff == true, "placed notes: switched off, the board goes and nothing runs")
PN.SetEnabled(true)
check(took() == "in:A" and B.db.placedNotesOff == nil, "placed notes: switched on, it returns")
PN.Edit(a.id, { expires = world.now + 60 }, hack, world.now); took()
world.now = world.now + 61
tick()
check(took() == "out", "placed notes: a note that expires comes off the board")
fresh()
world.noWorld = true
note({ title = "A" })
check(took() == "" and PN.Here() == nil, "placed notes: with no way to measure yards, nothing is shown or pinned")
world.noWorld = false
local hm, hx, hy = PN.Here()
check(hm == 10 and hx == 0.5 and hy == 0.515, "placed notes: Here gives the map and position")
world.instance = true
check(PN.Here() == nil, "placed notes: but not inside an instance")
world.instance = false

-- ---------------------------------------------------------------- start-up
do
  B.db = {}
  local guild = nil
  B.InGuild = function() return guild ~= nil end
  B.GuildName = function() return guild end
  fire("PLAYER_LOGIN")
  check(not PN.Ready(), "placed notes: at login with the guild not known yet, nothing is open")
  guild = "Blacktide"
  fire("PLAYER_GUILD_UPDATE")
  check(PN.Ready() and B.db.placedNotes.guilds.Blacktide ~= nil, "placed notes: once the guild is known its notes open")
end

-- ---------------------------------------------------------------- the board, the form, /bt note
assert(loadfile("Tidecoin.lua"))("Blacktide",B)
assert(loadfile("PlacedNotesUI.lua"))("Blacktide", B)
local NU = B.PlacedNotesUI
check(NU.Ago(1000, 1030) == EN.note_ago_now and NU.Ago(1000, 1000 + 2 * DAY + 5) == EN.note_ago_days:format(2), "placed notes: how long ago, in words")
check(NU.Until(1000 + 3 * DAY, 1000) == EN.note_in_days:format(3), "placed notes: how long until, in words")
local top,focused
B.UI.padWatchers={}
B.UI.RegisterScroller=noop
B.UI.PadAtlas=function(key) return key end
B.GamePad={
  Top=function() return top end,
  HasFocus=function(f) return focused and top and top.frame==f end,
  ReturnKey=function() return "PADBACK" end,
  UIActive=function() return true end,
  Push=function(ctx) top=ctx;B.UI.padWatchers[1]() end,
  Pop=function(ctx) assert(top==ctx);top=nil;B.UI.padWatchers[1]() end,
}
local made = {}
do   -- catch the two frames as they are built
  local box, win = B.UI.Box, B.UI.Window
  B.UI.Box = function(...) made.board = box(...); return made.board end
  B.UI.Window = function(...) made.form = win(...); return made.form end
end
local function settle() local u = made.board.fader.scripts.OnUpdate; if u then u(made.board.fader, 10) end end
world.map, world.x, world.y = 10, 0.5, 0.5
NU.Slash("pin")
local form = made.form
check(form and form.shown and not form.canSave, "placed notes: /bt note pin opens the form, with nothing to save yet")
form.titleBox:SetText("Muster at dusk")
form.text:SetText("Dynasty riders were seen on the Gold Road again.")
check(form.canSave and form.titleLeft.text == "46", "placed notes: with words it can be saved; the title counts down")
form.choose:Click()
form.save:Click()
local board = made.board
check(not form.shown and board and board.shown, "placed notes: saving closes the form and brings the board")
settle()
check(board.sheet.mask and math.abs(board.sheet.mask.height*.65-board.height-28)<.01 and board.sheet.mask.texture==7163693 and board.sheet.texture:find("journalPage",1,true),
  "placed notes: native map silhouette clips the journal paper")
check(top==board.ctx and top.passive and not board.halo[1].shown,"reader waits for View")
focused=true;B.UI.padWatchers[1]()
check(board.halo[3].shown and board.done.padKey=="PAD1" and board.close.padKey=="PAD2","focused note highlights and labels controls")
focused=false;B.UI.padWatchers[1]()
check(board.alpha == 1 and board.title.text == "Muster at dusk", "placed notes: the board fades in on the new note")
check(board.sign.text == "Hack Hellfury" and board.signRank.text == "Blood Guard, Blacktide", "placed notes: signed by hand with name, then rank and guild")
check(board.edit.shown and not board.like.shown and not board.prev.shown, "placed notes: the author may edit and take down; one note has no stepping")
local first = PN.All(world.now)[1]
local seal
local button = B.UI.Button
B.UI.Button = function(parent, width, height, key, click)
  local b = button(parent, width, height, key, click)
  if key == "note_read" then seal = b end
  return b
end
local oldMini, oldFacing, oldCVar, oldFrame = Minimap, GetPlayerFacing, GetCVar, CreateFrame
local dot, rotate
Minimap = widget()
Minimap.GetWidth = function() return 160 end
Minimap.GetFrameLevel = function() return 2 end
B.GuildMap = { ViewRadius = function() return 80 end }
GetCVar = function() return rotate and "1" or "0" end
GetPlayerFacing = function() return math.pi/2 end
CreateFrame = function(kind, name, parent)
  local f = widget()
  if parent==Minimap then
    dot = f
    f.SetPoint = function(self, a, b, c, x, y) self.x,self.y=x,y end
  end
  return f
end
B.db.noteDiscovery = true
NU.RefreshDiscovery(); settle()
check(seal and seal.shown and not board.shown, "discovery: a seal replaces automatic reading")
world.x = .51; tick()
local nearest, east, north, yards = PN.Nearest()
check(nearest == first and math.abs(yards-10)<.01, "discovery: distance follows movement")
check(dot and dot.shown, "discovery: minimap marker independent of reading")
seal.scripts.OnUpdate(seal,.25)
check(dot.shown and math.abs(dot.x)<.01 and math.abs(dot.y+10)<.01, "discovery: world north and west map to minimap offsets")
rotate=true
tick()
check(math.abs(dot.x+10)<.01 and math.abs(dot.y)<.01, "discovery: rotating minimap follows facing")
seal:Click(); settle()
check(dot.shown, "discovery: pin stays visible while reading")
check(board.shown and not seal.shown, "discovery: click opens the nearby note")
top.onAction("BACK"); settle()
check(not top,"closing releases reader context")
check(seal.shown and not board.shown, "discovery: closing restores the seal")
fight=true; fire("PLAYER_REGEN_DISABLED"); NU.Slash("read")
check(not seal.shown and not board.shown, "discovery: nothing opens in combat")
fight=false; fire("PLAYER_REGEN_ENABLED")
world.x=.539; tick()
check(dot.shown and not seal.shown and not PN.Nearest(), "discovery: minimap outside reading radius")
check(PN.TestPin()==first and not PN.Nearest(),"test marker visible at 39 yards")
world.x=.53; tick()
check(PN.TestPin()==first and not PN.Nearest(),"test pin outside reading radius does not unlock text")
PN.EndTest()
check(PN.Visual()==first and not PN.Nearest(),"normal world pin remains after the test")
B.db.noteMini=false; tick()
check(not dot.shown,"independent minimap preference")
B.db.noteMini=true
world.x=.5; tick(); NU.Slash("read"); settle()
check(board.shown and not seal.shown, "discovery: read command opens the note")
do
  local actor = PN.Actor
  B.db.noteCompass=true
  NU.RefreshDiscovery(); settle()
  check(not PN.OnCompass and not PN.surveying, "no passive zone banner")
  local oldCast,oldScale=OpulentCastingBarsFrame,UIParent.GetEffectiveScale
  UIParent.GetEffectiveScale=function()return 1 end
  OpulentCastingBarsFrame={GetEffectiveScale=function()return 1 end,GetCenter=function()return 300,200 end,
    GetWidth=function()return 322 end,GetHeight=function()return 30 end}
  local own=NU.Slash("discover")
  check(own.castWidth==318,"use the installed cast bar width")
  OpulentCastingBarsFrame,UIParent.GetEffectiveScale=oldCast,oldScale
  local step=own.scripts.OnUpdate
  step(own,3)
  check(own.bearing and own.bearing.mine and not first.readers,"own pin is a fallback without credit")
  local guest={guid="guest-scan",name="Visitor"}
  local pending=note({x=.1},guest)
  world.x=.6
  fire("PLAYER_STARTED_MOVING")
  step(own,4.9)
  check(own.shown and own.bearing.mine and own.bearing.yards==0,"walking does not update the reading")
  step(own,.11)
  check(not own.shown,"reading expires after five seconds")
  world.x=.5
  NU.Slash("discover");step(own,1);fire("PLAYER_STARTED_MOVING")
  check(not own.shown,"movement interrupts the cast")
  NU.Slash("discover");step(own,1);fight=true;fire("PLAYER_REGEN_DISABLED")
  check(not own.shown and not NU.Slash("discover"),"combat interrupts and blocks discovery")
  fight=false;fire("PLAYER_REGEN_ENABLED")
  local speed=GetUnitSpeed
  GetUnitSpeed=function() return 7 end
  check(not NU.Slash("discover"),"cannot cast while running")
  GetUnitSpeed=speed
  NU.Slash("discover");step(own,3)
  check(own.bearing and not own.bearing.mine and math.abs(own.bearing.yards-400)<.01,"unread note takes priority over nearby own pin")
  PN.Delete(pending.id,guest,world.now)
  step(own,.5)
  check(own.bearing and not own.bearing.mine,"changes after resolution do not redirect the compass")
  fire("ZONE_CHANGED_NEW_AREA")
  check(not own.shown and not PN.surveying,"leaving zone stops compass")
  PN.Actor=function() return {guid="reader1", name="Scout"} end
  world.x=.6; tick(); settle()
  check(not own.shown and not seal.shown and not first.readers, "compass: zone presence without proximity")
  local demo=B.Tidecoin.Open(true)
  check(demo.preview and not B.db.tidecoins and B.Tidecoin.Balance()==0,"preview cannot mint coins")
  demo:Hide()
  world.x=.95
  local far=PN.Bearing(world.map)
  check(far and math.abs(far.yards-450)<.01,"scan beyond minimap radius")
  world.x=.6
  local scan=NU.Slash("compass")
  local pulse=scan.scripts.OnUpdate
  pulse(scan,2)
  check(not PN.surveying and not first.readers,"scan needs three seconds and grants no credit")
  pulse(scan,1)
  check(scan.bearing and math.abs(scan.bearing.yards-100)<.01 and scan.bearing.north<0 and not scan.bearing.note,"survey gives a relative bearing only")
  pulse(scan,61)
  check(not PN.surveying and not scan.shown,"survey ends without retaining the display")
  do
    local api,ext,k,hook=TRP3_API,TRP3_Extended,KinshipRP,hooksecurefunc
    local trpUse,kinUse
    TRP3_Extended={Events={TRP3_ITEM_USED="TRP3_ITEM_USED"}}
    TRP3_API={RegisterCallback=function(_,_,fn) trpUse=fn end,
      extended={getClass=function(id) return {BA={NA=id}} end}}
    KinshipRP={Items={Use=noop,Bag=function()return {{def="Blacktide Compass"}} end,
      Get=function(_,id)return {name=id} end}}
    hooksecurefunc=function(_,key,fn) if key=="Use" then kinUse=fn end end
    events.PLAYER_LOGIN[#events.PLAYER_LOGIN]()
    trpUse(nil,"Other item");kinUse(KinshipRP.Items,2)
    check(not scan.shown,"unrelated items ignored")
    trpUse(nil,"Blacktide Compass")
    check(scan.shown and not PN.surveying,"TRP3 item starts the survey")
    pulse(scan,64)
    kinUse(KinshipRP.Items,1)
    check(scan.shown and not PN.surveying,"Kinship item starts the survey")
    pulse(scan,64)
    local bag,created,added={id="main",content={}},0,0
    for i=1,16 do bag.content[tostring(i)]={id="old"} end
    local trp=TRP3_API.extended
    trp.getClass=function(id) return id=="main" and {CO={}} or {BA={NA=id}} end
    trp.tools={getBlankItemData=function() return {} end,createItem=function(item)
      created=created+1
      assert(item.BA.US and item.BA.UN==1 and item.SC[item.US.SC])
      return "compass"
    end}
    TRP3_API.inventory={getInventory=function() return bag end,getItemCount=function() return 0 end,
      addItem=function(dest,id,data,drop,slot)
        assert(dest==bag and not drop and slot=="8" and not bag.content[slot])
        added=added+1;bag.content[slot]={id=id};return 0,1
      end}
    local free,designs,copies=0,0,0
    KinshipRP.db={};KinshipRP.ExtOn=function() return true end
    local items=KinshipRP.Items
    items.FreeSlots=function() return free end
    items.Bag=function() return {} end
    items.SaveDesign=function(_,data)
      designs=designs+1
      assert(not data.consume and data.useText:gsub("[|%s]","")=="")
      return {id="compass"}
    end
    items.Add=function(_,id,count) assert(id=="compass" and count==1);copies=copies+1;return 0 end
    local enter=events.PLAYER_ENTERING_WORLD[#events.PLAYER_ENTERING_WORLD]
    enter()
    check(created==0 and designs==0 and not bag.content["17"],"no designs or quick slot when both bags full")
    bag.content["8"]=nil;free=1
    enter();enter()
    check(created==1 and added==1 and designs==2 and copies==2,"one compass and one Echo scroll per free RP bag slot")
    TRP3_API,TRP3_Extended,KinshipRP,hooksecurefunc=api,ext,k,hook
  end
  NU.Slash("list")
  check(not chat[#chat]:find("Hack",1,true) and not chat[#chat]:find("Muster",1,true), "compass: hidden author and title")
  world.x=.51; world.now=world.now+72; tick()
  check(seal.shown and seal.label==EN.note_read and dot.shown and not first.readers, "compass: no range and no automatic receipt, pin independently visible")
  NU.Slash("read"); settle()
  check(board.shown and not scan.shown,"reading does not trigger the compass")
  NU.Slash("compass");pulse(scan,3)
  check(scan.label.text==EN.note_survey_clear and not scan.bearing,"explicit scan reports completed zone")
  pulse(scan,5.1)
  check(not scan.shown and not PN.surveying,"empty result disappears")
  NU.Slash("compass");world.noWorld=true;pulse(scan,3)
  check(scan.label.text==EN.note_survey_unknown,"missing position never reports an empty zone")
  world.noWorld=false;pulse(scan,64)
  world.now=world.now+10; NU.Slash("read")
  local saved=PN.Library().entries
  check(#saved==1 and saved[1].subtitle==first.author and saved[1].story:find(PN.Display(first.text),1,true),"one private snapshot per discovery")
  check(B.Tidecoin.Balance()==1,"first discovery paid once across repeated reads")
  local names, delay=PN.Readers(first)
  check(#names==1 and names[1]=="Scout" and delay==72, "compass: repeated reads preserve first discovery")
  PN.Actor=function() return {guid="reader2", name="Rider"} end
  check(#PN.Library().entries==0,"private discoveries")
  check(B.Tidecoin.Balance()==0,"separate character wallets")
  local sync,public=B.NoteSync,first.public
  first.public=true
  B.NoteSync={Like=function(n) return n==first end}
  tick(); NU.Slash("read");settle()
  check(board.like.shown and not board.edit.shown,"reader can like but cannot edit")
  board.like:Click();settle()
  check(PN.Hidden(first,"reader2") and #PN.Library().entries==1,"like archives and hides")
  PN.Restore(first)
  first.public,B.NoteSync=public,sync
  PN.Actor=actor
  NU.Slash("mine")
  check(chat[#chat]:find("Rider, Scout",1,true) and chat[#chat]:find("1m 12s",1,true), "compass: author sees local readers and first delay")
  chat={}
  B.db.noteCompass=nil
  world.x=.6; tick(); settle()
  world.x=.5; tick(); NU.Slash("read"); settle()
  check(not scan.shown, "compass remains hidden")
  local originalSound,played=PlaySound
  PlaySound=function(id) played=id end
  board.done:Click();settle()
  PlaySound=originalSound
  check(played==26905 and printed[#printed]==B.Lf("note_archived",first.title),"archive feedback")
  check(#PN.Library().entries==1 and B.Tidecoin.Balance()==0,"own copy has no reward")
  local mine=PN.Library().mine
  check(#mine==1 and mine[1].echo.mapID==first.mapID and mine[1].readers==first.readers,"My Echoes lists live notes by this account with their readers")
  check(not board.shown and not seal.shown and not PN.Nearest() and not PN.Running(),"read: remove active presentation and ticker")
  check(PN.Get(first.id)==first and PN.Hidden(first,actor().guid) and not PN.Hidden(first,"reader2"),"read: keep original and isolate characters")
  PN.Refresh()
  check(not PN.Nearest() and not dot.shown,"read: hidden across visits")
  check(PN.TestPin()==first and PN.Hidden(first,actor().guid) and not PN.Nearest() and dot.shown,"preview hidden note without restoring it")
  PN.EndTest()
  check(not dot.shown and not PN.Running(),"hidden preview cleanup")
  NU.Slash("unread 1")
  check(PN.Nearest()==first and not first.hiddenBy and seal.shown,"read: restore a hidden note")
  NU.Slash("read");settle()
end
B.db.noteAutoOpen=true
B.db.noteCompass=true
world.x=.57;tick();settle()
world.x=.539;tick();settle()
check(not board.shown and PN.Visual()==first and not PN.Nearest(),"world marker first at 39 yards")
world.x=.51;tick();settle()
check(not board.shown and seal.shown,"early prompt at 10 yards")
world.x=.504;tick();settle()
check(board.shown and not seal.shown,"approach opens the note despite compass and discovery settings")
board.close:Click(); settle(); tick(); settle()
check(not board.shown,"closing at point blank does not reopen every second")
world.x=.51;tick();world.x=.501;tick();settle()
check(board.shown,"approach re-arms without leaving reading range")
B.db.noteAutoOpen=false
NU.RefreshDiscovery();settle();tick();settle()
check(not board.shown and seal.shown,"manual reading remains optional")
B.db.noteAutoOpen=nil
B.db.noteCompass=nil
B.db.noteDiscovery = nil
NU.Slash("read");settle()
B.UI.Button = button
check(board.done.label==EN.note_mark_read and board.edit.label==EN.note_edit and
  board.like.label==EN.note_like,
  "placed notes: reopening restores all action labels alongside controller icons")
Minimap, GetPlayerFacing, GetCVar, CreateFrame = oldMini, oldFacing, oldCVar, oldFrame
B.GuildMap=nil
check(first.radius == PN.DEFAULT_RADIUS and first.expires == first.created + 30*DAY, "placed notes: default reading distance and a 30-day expiry")
board.edit:Click()
check(form.shown and form.titleBox.text == "Muster at dusk" and form.title.text == EN.note_form_edit, "placed notes: Edit opens the form on the note")
check(form.remove.shown, "placed notes: editing your own note offers to delete it")
form.titleBox:SetText("Muster at |cffff0000dawn|r")
form.save:Click()
check(board.title.text == "Muster at dawn" and first.expires == first.created + 30*DAY, "placed notes: the board shows the edit; the expiry is kept")
board.close:Click(); settle()
check(not board.shown, "placed notes: the X hides the board")
tick()
check(not board.shown, "placed notes: and it stays hidden while the player stays")
world.now = world.now + 5
NU.Slash("")
form.titleBox:SetText("Second"); form.text:SetText("Words.")
form.save:Click()
check(board.shown and board.title.text == "Second" and board.count.text == "Note 2 of 2" and board.prev.shown,
  "placed notes: a note the player pins brings the board back, on that note")
board.next:Click()
check(board.title.text == "Muster at dawn", "placed notes: stepping wraps round")
fight = true
fire("PLAYER_REGEN_DISABLED"); settle()
check(not board.shown, "placed notes: the board steps aside for a fight")
tick()
check(not board.shown, "placed notes: and stays away during it")
fight = false
fire("PLAYER_REGEN_ENABLED"); settle()
check(board.shown, "placed notes: and returns when the fight ends")
local dialogs, popup = StaticPopupDialogs, StaticPopup_Show
local accept
StaticPopupDialogs = {}
StaticPopup_Show = function(key, title, _, note)
  accept = function() StaticPopupDialogs[key].OnAccept(nil, note) end
end
NU.Slash("delete 1")
check(accept and #PN.All(world.now) == 2, "placed notes: Take down asks first")
accept()
accept = nil
check(#PN.All(world.now) == 1 and board.title.text == "Second", "placed notes: accepting takes it down")
chat = {}
NU.Slash("list")
check(#chat == 1 and chat[1]:find("1. Second - Hack Hellfury, The Barrens", 1, true), "placed notes: /bt note list numbers the notes")
NU.Slash("delete 7")
check(printed[#printed] == EN.note_err_not_found, "placed notes: /bt note delete with a wrong number says so")
NU.Slash("delete 1")
check(accept and #PN.All(world.now) == 1, "placed notes: slash deletion asks first")
accept(); settle()
StaticPopupDialogs, StaticPopup_Show = dialogs, popup
check(#PN.All(world.now) == 0 and not board.shown, "placed notes: /bt note delete takes the last down and the board goes")
NU.Slash("off")
check(B.db.placedNotesOff == true and printed[#printed] == EN.note_off, "placed notes: /bt note off")
NU.Slash("on")
check(B.db.placedNotesOff == nil, "placed notes: /bt note on")
NU.Slash("nonsense")
check(printed[#printed] == EN.help_note, "placed notes: anything else shows the command's help")
world.instance = true
NU.Slash("pin")
check(printed[#printed] == EN.note_err_position, "placed notes: no pinning inside an instance")
world.instance = false

-- every string the feature uses exists in all four languages
do
  assert(loadfile("Locale_frCA.lua"))("Blacktide", strings)
  assert(loadfile("Locale_ptBR.lua"))("Blacktide", strings)
  local missing = {}
  for key, text in pairs(EN) do
    if key:find("^note_") or key == "help_note" then
      for _, lang in ipairs({ "es", "fr", "pt" }) do
        local t = strings.strings[lang][key]
        local function shape(s) local o = {}; for p in s:gmatch("%%[ds]") do o[#o + 1] = p end; return table.concat(o) end
        if not t or shape(t) ~= shape(text) then missing[#missing + 1] = lang .. ":" .. key end
      end
    end
  end
  check(#missing == 0, "placed notes: every string is in all four languages with the same placeholders (" .. table.concat(missing, " ") .. ")")
end

for k, v in pairs(old) do _G[k] = v end
for _, k in ipairs({ "UIParent", "UnitGUID", "DEFAULT_CHAT_FRAME", "C_Map", "GetCurrentKeyBoardFocus" }) do
  if old[k] == nil then _G[k] = nil end
end

local ADDON, BT = ...

-- ============================================================================
--  Placed Notes (/bt note)
--
--  A guild member leaves an in-character note pinned to a spot in the world.
--  Stand near the spot and a notice board appears (PlacedNotesUI.lua); walk
--  away and it fades.
--
--  New notes are guild publications. Pre-existing private notes require
--  explicit publication by their author. Reader receipts stay local.
--
--  Saved as  BT.db.placedNotes = { guilds = { [guild] = { notes = { [id] = note } } },
--                                  counters = { [player GUID] = n } }
--  note = { id, author, authorGUID, mapID, x, y (0..1 on that map), radius
--           (yards), title, text, created, edited, expires (or nil), deleted }
--
--  The rules (limits, cleaning text, who may change what, what is kept) call
--  the game only through PN.api, so tests/placed_notes.lua runs them as they
--  are. Only the "near a note" check reads the player's position.
-- ============================================================================
local L = BT.L
local PN = {}
BT.PlacedNotes = PN

PN.MAX_TITLE = 60          -- characters
PN.MAX_TEXT = 600
PN.MIN_RADIUS = 5          -- yards
PN.MAX_RADIUS = 40
PN.VISUAL_RADIUS = 40  -- yards, independent of the authored reading radius
PN.DEFAULT_RADIUS = 15
PN.CAP_AUTHOR = 20         -- notes up at once, per character
PN.CAP_GUILD = 500
PN.TOMBSTONE_DAYS = 30
PN.HYSTERESIS = 3          -- yards past the radius before the board lets go
PN.INTERVAL = 1            -- seconds between looks, only on a map with notes
local DAY = 86400

-- ---------------------------------------------------------------------------
--  The game, behind one small table (the tests replace it)
-- ---------------------------------------------------------------------------
local function plain(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end
local api = {}
PN.api = api
function api.Now() return BT.Now() end
function api.InInstance()
  if not IsInInstance then return false end
  local ok, inside = pcall(IsInInstance)
  return ok and plain(inside) and inside and true or false
end
-- the map the player stands on and where on it (0..1); nil when unreadable
function api.PlayerMapPosition()
  if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
  local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
  if not ok or type(map) ~= "number" or not plain(map) then return nil end
  local ok2, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
  if not ok2 or not pos or not plain(pos) then return nil end
  local x, y = pos.x, pos.y
  if pos.GetXY then x, y = pos:GetXY() end
  if type(x) ~= "number" or type(y) ~= "number" or not plain(x) or not plain(y) then return nil end
  if x <= 0 and y <= 0 then return nil end
  return map, x, y
end
-- a map position in the world: continent and two coordinates in yards
function api.WorldPosition(map, x, y)
  if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
  local ok, cont, world = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
  if not ok or not cont or not world then return nil end
  local wx, wy = world.x, world.y
  if world.GetXY then wx, wy = world:GetXY() end
  if not plain(wx) or not plain(wy) or type(wx) ~= "number" or type(wy) ~= "number" then return nil end
  return cont, wx, wy
end
function api.Ticker(seconds, fn)
  if C_Timer and C_Timer.NewTicker then return C_Timer.NewTicker(seconds, fn) end
end

-- who is acting: what the rules need to decide what the player may do
function PN.Actor()
  return {
    guid = BT.U(UnitGUID, "player"),
    name = BT.me,
    officer = BT.InGuild() and BT.IsOfficerSelf() or false,
  }
end

-- ---------------------------------------------------------------------------
--  Text
-- ---------------------------------------------------------------------------
-- UTF-8 characters, not bytes
function PN.Length(s)
  local _, n = s:gsub("[^\128-\191]", "")
  return n
end

-- Text as it is kept: the game's codes (colours, textures, links, hidden
-- text) taken out, control characters dropped, line ends made plain.
function PN.Clean(s, multiline)
  if type(s) ~= "string" then return "" end
  s = s:gsub("\r\n?", "\n")
  local before
  repeat
    before = s
    s = s:gsub("|[cC]%x%x%x%x%x%x%x%x", "")
    s = s:gsub("|[cC]n[^:|]*:", "")
    s = s:gsub("|[rR]", "")
    s = s:gsub("|H[^|]*|h", "")
    s = s:gsub("|[Hh]", "")
    s = s:gsub("|T[^|]*|t", "")
    s = s:gsub("|A[^|]*|a", "")
    s = s:gsub("|K[^|]*|k", "")
    s = s:gsub("|[nN]", multiline and "\n" or " ")
  until s == before
  if multiline then
    s = s:gsub("[%z\1-\9\11-\31\127]", "")
    s = s:gsub("\n\n\n+", "\n\n")
  else
    s = s:gsub("[%z\1-\31\127]", " ")
  end
  return BT.Trim(s)
end

-- Text as it is shown: every pipe left is doubled, so the game draws a pipe
-- and can never read one as the start of a code.
function PN.Display(s)
  return (tostring(s or ""):gsub("|", "||"))
end

-- ---------------------------------------------------------------------------
--  The saved notes
-- ---------------------------------------------------------------------------
local store      -- BT.db.placedNotes
local guild      -- store.guilds[<my guild>]
local guildKey
local byMap = {} -- [mapID] = { [id] = note }: live and expired, never tombstones
local changed    -- (below) tells the proximity check and the board

local function index(note)
  if note.deleted then return end
  byMap[note.mapID] = byMap[note.mapID] or {}
  byMap[note.mapID][note.id] = note
end
local function unindex(note)
  local m = byMap[note.mapID]
  if m then
    m[note.id] = nil
    if not next(m) then byMap[note.mapID] = nil end
  end
end

-- Private snapshots survive expiration and edits. No references to live readers.
local function remember(note,guid,at,explicit)
  if not guid or (not explicit and guid==note.authorGUID) or type(at)~="number" or not note.text
    or not note.title or not note.author or not note.x or not note.y then return end
  guild.library=guild.library or {}
  local shelf=guild.library[guid] or {}
  guild.library[guid]=shelf
  if shelf[note.id] then return end
  shelf[note.id]={id=note.id,author=note.author,authorGUID=note.authorGUID,
    title=note.title,text=note.text,mapID=note.mapID,x=note.x,y=note.y,at=at}
  PN.libraryRevision=(PN.libraryRevision or 0)+1
end

function PN.Library()
  local guid=PN.Actor().guid
  local shelf=guild and guild.library and guild.library[guid]
  local rows,mine={},{}
  local function echo(n,id,at)
    local info=C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(n.mapID)
    local live=guild and guild.notes[n.id]
    return {id=id,at=at,title=PN.Display(n.title),subtitle=PN.Display(n.author),
      place=info and info.name or "#"..n.mapID,echo={mapID=n.mapID,x=n.x,y=n.y},
      readers=live and live.readers,story=PN.Display(n.text)}
  end
  for id,n in pairs(shelf or {}) do rows[#rows+1]=echo(n,"note:"..id,n.at) end
  -- Echoes that any character of this account still has standing in the world.
  local own=store and store.characters or {}
  local now=api.Now()
  for id,n in pairs(guild and guild.notes or {}) do
    if type(n)=="table" and own[n.authorGUID] and PN.Live(n,now) then
      mine[#mine+1]=echo(n,"mine:"..id,n.created or 0)
    end
  end
  local function newest(a,b)
    if a.at==b.at then return a.id<b.id end
    return a.at>b.at
  end
  table.sort(rows,newest);table.sort(mine,newest)
  return {entries=rows,mine=mine}
end

-- Tombstones older than 30 days go, and so do notes that came down that long ago.
function PN.Purge(now)
  local limit = now - PN.TOMBSTONE_DAYS * DAY
  local gone = 0
  for id, note in pairs(guild.notes) do
    local dead = type(note) ~= "table" or note.id ~= id or type(note.mapID) ~= "number"
    if not dead and note.deleted and (tonumber(note.edited) or 0) < limit then dead = true end
    if not dead and note.expires and (tonumber(note.expires) or 0) < limit then dead = true end
    if dead then guild.notes[id] = nil; gone = gone + 1 end
  end
  return gone
end

-- Opens the notes of one guild (each guild keeps its own; no guild: nothing).
function PN.Open(db, key, now)
  db.placedNotes = type(db.placedNotes) == "table" and db.placedNotes or {}
  store = db.placedNotes
  store.guilds = type(store.guilds) == "table" and store.guilds or {}
  store.counters = type(store.counters) == "table" and store.counters or {}
  guildKey = key
  PN.libraryRevision=(PN.libraryRevision or 0)+1
  store.characters=type(store.characters)=="table" and store.characters or {}
  local me=PN.Actor().guid
  if me then store.characters[me]=true end
  byMap = {}
  if not key then guild = nil return end
  -- Claim the legacy name-keyed collection once, without publishing it.
  if BT.Identity then
    local scoped=BT.Identity(key)
    if scoped~=key and not store.guilds[scoped] and store.guilds[key] then
      store.guilds[scoped],store.guilds[key]=store.guilds[key],nil
    end
    key=scoped
  end
  store.guilds[key] = type(store.guilds[key]) == "table" and store.guilds[key] or {}
  guild = store.guilds[key]
  guild.notes = type(guild.notes) == "table" and guild.notes or {}
  if not guild.library then
    guild.library={}
    for _,n in pairs(guild.notes) do
      if type(n)=="table" and n.id and n.mapID and type(n.readers)=="table" then
        for guid,r in pairs(n.readers) do
          if type(r)=="table" then remember(n,guid,r.at) end
        end
      end
    end
  end
  PN.Purge(now)
  for _, note in pairs(guild.notes) do index(note) end
end
function PN.Ready() return guild ~= nil end
function PN.CurrentGuild() return guildKey end
function PN.Publications() return guild and guild.notes end

function PN.Live(note, now)
  return note ~= nil and not note.deleted and not (note.expires and note.expires <= now)
end
function PN.Get(id)
  return guild and id ~= nil and guild.notes[id] or nil
end
-- live notes on one map
function PN.ForMap(mapID, now)
  local out = {}
  for _, note in pairs(byMap[mapID] or {}) do
    if PN.Live(note, now) then out[#out + 1] = note end
  end
  return out
end
-- every live note of my guild, by map then oldest first (the order /bt note list numbers them in)
function PN.All(now)
  local out = {}
  if not guild then return out end
  for _, note in pairs(guild.notes) do
    if PN.Live(note, now) then out[#out + 1] = note end
  end
  table.sort(out, function(a, b)
    if a.mapID ~= b.mapID then return a.mapID < b.mapID end
    if a.created ~= b.created then return a.created < b.created end
    return a.id < b.id
  end)
  return out
end
function PN.Count(now, authorGUID)
  local n = 0
  if not guild then return n end
  for _, note in pairs(guild.notes) do
    if PN.Live(note, now) and (not authorGUID or note.authorGUID == authorGUID) then n = n + 1 end
  end
  return n
end

-- A note is changed by its author or by an officer of the guild.
function PN.CanModify(note, actor)
  if not note or not actor then return false end
  if actor.guid and note.authorGUID == actor.guid then return true end
  if note.public then return false end
  return actor.officer == true
end

-- ---------------------------------------------------------------------------
--  Writing. Each answers the note, or nil and the reason (a locale key, and
--  a number for it when it has one).
-- ---------------------------------------------------------------------------
local function checkWords(title, text)
  if title == "" then return "note_err_title_empty" end
  if text == "" then return "note_err_text_empty" end
  if PN.Length(title) > PN.MAX_TITLE then return "note_err_title_long", PN.MAX_TITLE end
  if PN.Length(text) > PN.MAX_TEXT then return "note_err_text_long", PN.MAX_TEXT end
end
local function checkRadius(r)
  if type(r) ~= "number" or r ~= r or r < PN.MIN_RADIUS or r > PN.MAX_RADIUS then return "note_err_radius" end
end
local function unit(v) return type(v) == "number" and v == v and v >= 0 and v <= 1 end

-- f: mapID, x, y, title, text, radius (optional), expires (optional)
function PN.Create(f, actor, now)
  if not guild then return nil, "note_err_no_guild" end
  if not (actor and type(actor.guid) == "string" and actor.guid ~= "" and type(actor.name) == "string" and actor.name ~= "") then
    return nil, "note_err_not_allowed"
  end
  if not (type(f.mapID) == "number" and f.mapID > 0 and f.mapID == math.floor(f.mapID) and unit(f.x) and unit(f.y)) then
    return nil, "note_err_place"
  end
  local title, text = PN.Clean(f.title, false), PN.Clean(f.text, true)
  local radius = f.radius or PN.DEFAULT_RADIUS
  local err, n = checkWords(title, text)
  if not err then err = checkRadius(radius) end
  if err then return nil, err, n end
  if f.expires ~= nil and (type(f.expires) ~= "number" or f.expires <= now) then return nil, "note_err_expiry" end
  if PN.Count(now, actor.guid) >= PN.CAP_AUTHOR then return nil, "note_err_cap_author", PN.CAP_AUTHOR end
  if PN.Count(now) >= PN.CAP_GUILD then return nil, "note_err_cap_guild", PN.CAP_GUILD end

  local count = (tonumber(store.counters[actor.guid]) or 0) + 1
  local id = actor.guid .. ":" .. count
  while guild.notes[id] do count = count + 1; id = actor.guid .. ":" .. count end
  store.counters[actor.guid] = count

  local note = {
    id = id, author = actor.name, authorGUID = actor.guid,
    mapID = f.mapID, x = f.x, y = f.y, radius = radius, model=f.model,
    title = title, text = text,
    created = now, edited = now, expires = f.expires, deleted = false,
    public = BT.NoteSync~=nil,
  }
  guild.notes[id] = note
  index(note)
  changed()
  if note.public and BT.NoteSync then BT.NoteSync.Send(note) end
  return note
end

-- f: any of title, text, radius, expires (false clears the expiry)
function PN.Edit(id, f, actor, now)
  local note = PN.Get(id)
  if not note or note.deleted then return nil, "note_err_not_found" end
  if not PN.CanModify(note, actor) then return nil, "note_err_not_allowed" end
  local title = f.title ~= nil and PN.Clean(f.title, false) or note.title
  local text = f.text ~= nil and PN.Clean(f.text, true) or note.text
  local radius = f.radius ~= nil and f.radius or note.radius
  local err, n = checkWords(title, text)
  if not err then err = checkRadius(radius) end
  if err then return nil, err, n end
  local expires = note.expires
  if f.expires == false then expires = nil
  elseif f.expires ~= nil then
    if type(f.expires) ~= "number" or f.expires <= now then return nil, "note_err_expiry" end
    expires = f.expires
  end
  if note.title~=title or note.text~=text then note.hiddenBy=nil end
  note.model=f.model or note.model
  note.title, note.text, note.radius, note.expires = title, text, radius, expires
  -- "edited" decides which copy wins once notes are shared: it never goes back
  note.edited = math.max(now, (note.edited or 0) + 1)
  changed()
  if note.public and BT.NoteSync then BT.NoteSync.Send(note) end
  return note
end

function PN.CanRemove(note,actor)
  return PN.CanModify(note,actor) or (note and note.public and BT.RealOfficerSelf and BT.RealOfficerSelf())
end

-- A taken-down note stays as a tombstone (no words) so that, once notes are
-- shared between guildmates, the removal can travel too.
function PN.Delete(id, actor, now)
  local note = PN.Get(id)
  if not note or note.deleted then return nil, "note_err_not_found" end
  if not PN.CanRemove(note, actor) then return nil, "note_err_not_allowed" end
  unindex(note)
  note.deleted = true
  note.readers, note.hiddenBy = nil, nil
  note.title, note.text = "", ""
  note.edited = math.max(now, (note.edited or 0) + 1)
  changed()
  if note.public and BT.NoteSync then BT.NoteSync.Send(note) end
  return note
end

-- Only NoteSync supplies validated, guild-authored records here.
function PN.Receive(n)
  if not guild or not n.public then return end
  local old=guild.notes[n.id]
  if old and (old.authorGUID~=n.authorGUID or not old.public or old.deleted or old.edited>=n.edited) then return end
  if n.deleted then
    if not old then return end
    n.mapID,n.x,n.y,n.radius=old.mapID,old.x,old.y,old.radius
    n.title,n.text="",""
  else
    if not unit(n.x) or not unit(n.y) or checkRadius(n.radius) then return end
    n.title,n.text=PN.Clean(n.title,false),PN.Clean(n.text,true)
    if checkWords(n.title,n.text) then return end
    if not old and (PN.Count(api.Now())>=PN.CAP_GUILD or PN.Count(api.Now(),n.authorGUID)>=PN.CAP_AUTHOR) then return end
  end
  if old then
    unindex(old)
    n.readers,n.hiddenBy,n.votes=old.readers,old.hiddenBy,old.votes
  end
  guild.notes[n.id]=n
  index(n)
  changed()
end

function PN.Publish(n)
  if not n or n.public or PN.Get(n.id)~=n or not BT.NoteSync or not PN.Live(n,api.Now())
    or PN.Actor().guid~=n.authorGUID then return end
  n.public=true
  BT.NoteSync.Send(n)
  return true
end

-- the reason a write was refused, in words
function PN.Reason(key, n)
  if n then return BT.Lf(key, n) end
  return L[key]
end

-- ---------------------------------------------------------------------------
--  Near a note? With notes on the player's map, once a second the player's
--  and each note's map positions are turned into world yards and compared.
--  No ticker runs on a map with no notes, in an instance, or switched off.
--  Listeners (PN.Watch): onEnter(notes) whenever the notes in reach change
--  and there are some, onLeave() when there are none left.
-- ---------------------------------------------------------------------------
local ticker
local inside, insideKey = {}, ""
local world = {}      -- [note id] = { map, x, y, cont, wx, wy }: a note's place in yards
local watchers = {}

function PN.Watch(onEnter, onLeave)
  watchers[#watchers + 1] = { onEnter, onLeave }
end
local function tell(i, ...)
  for _, w in ipairs(watchers) do
    local ok, err = pcall(w[i], ...)
    if not ok then BT.Err("placed notes", err) end
  end
end
local function stop()
  if ticker then ticker:Cancel(); ticker = nil end
end
-- Session only. World coordinates are north/west in yards, not map pixels.
local nearest, east, north, distance
function PN.Nearest()
  if nearest then return nearest, east, north, distance end
end
local preview, testing, distant
local function syncPin(note)
  if testing and note then return end
  if BT.Relic then
    local ok,err=pcall(BT.Relic.Sync,note)
    if not ok then BT.Relic.Stop();BT.Err("note pin",err) end
  end
end
-- A test may project an already-read note without putting it back on the
-- board, granting discovery credit or changing the saved read preference.
function PN.Visual()
  if nearest then return PN.Nearest() end
  local row=preview or distant
  if row then return row.note,row.east,row.north,row.yards end
end
local function markers(rows)
  if PN.OnMarkers then
    local ok,err=pcall(PN.OnMarkers,rows)
    if not ok then BT.Err("note minimap",err) end
  end
end
local function leave(keepMap)
  nearest = nil
  if not keepMap then markers(nil);preview,distant=nil,nil end
  syncPin(PN.Visual())
  if next(inside) then
    inside, insideKey = {}, ""
    tell(2)
  end
end
local function notePos(note)
  local w = world[note.id]
  if w and w.x == note.x and w.y == note.y and w.map == note.mapID then return w end
  local cont, wx, wy = api.WorldPosition(note.mapID, note.x, note.y)
  if not cont then return nil end
  w = { map = note.mapID, x = note.x, y = note.y, cont = cont, wx = wx, wy = wy }
  world[note.id] = w
  return w
end

function PN.Enabled() return not (BT.db and BT.db.placedNotesOff) end

-- One look. Answers false when there is nothing to keep looking for here.
-- Local receipts belong to the note, so purge and removal clear them too.
-- Only an explicit reading in range counts. Authors never count themselves.
function PN.Known(note, guid)
  return guid and (note.authorGUID == guid or
    (type(note.readers) == "table" and note.readers[guid] ~= nil))
end

function PN.RecordRead(note)
  local actor, now = PN.Actor(), api.Now()
  if not actor.guid or not actor.name or not note or PN.Get(note.id) ~= note
    or not inside[note.id] or not PN.Live(note, now) or PN.Known(note, actor.guid)
    or not PN.Enabled() or api.InInstance() then return false end
  local archived=guild.library and guild.library[actor.guid] and guild.library[actor.guid][note.id]
  if type(note.readers) ~= "table" then note.readers = {} end
  note.readers[actor.guid] = {name=actor.name, at=now}
  remember(note,actor.guid,now)
  if not archived and BT.Tidecoin then BT.Tidecoin.Discovered(guildKey,actor.guid) end
  return true
end

function PN.Readers(note)
  local names, first = {}, nil
  if type(note.readers) == "table" then
    for _, r in pairs(note.readers) do
      if type(r)=="table" and type(r.name)=="string" and type(r.at)=="number" then
        names[#names+1] = PN.Display(r.name)
        first = math.min(first or r.at, r.at)
      end
    end
  end
  table.sort(names)
  return names, first and math.max(0, first-note.created)
end

-- A receipt records discovery. Hiding is a separate per-character choice.
function PN.Hidden(note,guid)
  return guid and type(note.hiddenBy)=="table" and note.hiddenBy[guid]==true
end
function PN.MarkRead(note)
  local guid=PN.Actor().guid
  if not guid or not note or PN.Get(note.id)~=note or not inside[note.id]
    or not PN.Live(note,api.Now()) or not PN.Enabled() or api.InInstance() then return end
  if PN.Hidden(note,guid) then return end
  PN.RecordRead(note)
  -- Authors can keep their own writing without earning a discovery.
  remember(note,guid,api.Now(),true)
  local saved=guild.library and guild.library[guid] and guild.library[guid][note.id]
  if type(note.hiddenBy)~="table" then note.hiddenBy={} end
  note.hiddenBy[guid]=true
  world[note.id]=nil
  changed()
  return saved~=nil
end
function PN.Restore(note)
  local guid=PN.Actor().guid
  if not note or not PN.Hidden(note,guid) then return false end
  note.hiddenBy[guid]=nil
  if not next(note.hiddenBy) then note.hiddenBy=nil end
  changed()
  return true
end

-- Active surveys only. Never use proximity or open a reader to find a bearing.
-- Search every live note on this map, independently of the 3D/minimap range.
function PN.Bearing(map,testing)
  if not guild or not PN.Enabled() or api.InInstance() then return nil,"stop" end
  local here,x,y=api.PlayerMapPosition()
  if here and here~=map then return nil,"stop" end
  local guid=PN.Actor().guid
  if not here or not guid then return nil,"unknown" end
  local cont,px,py=api.WorldPosition(here,x,y)
  if not cont then return nil,"unknown" end
  local now,best,own,missing=api.Now()
  for _,n in pairs(byMap[map] or {}) do
    local mine=n.authorGUID==guid
    if PN.Live(n,now) and not PN.Hidden(n,guid) and (testing or mine or not PN.Known(n,guid)) then
      local w=notePos(n)
      if w and w.cont==cont then
        local east,north=py-w.wy,w.wx-px
        local d=east*east+north*north
        local fallback=mine and not testing
        if fallback and (not own or d<own.squared) then
          own={east=east,north=north,squared=d,mine=true}
        elseif not fallback and (not best or d<best.squared) then
          best={east=east,north=north,squared=d,mine=mine}
        end
      else missing=true end
    end
  end
  local target=best or own
  if target then target.yards=math.sqrt(target.squared);return target end
  return nil,missing and "unknown" or "empty"
end

function PN.Check()
  if not guild or not PN.Enabled() or api.InInstance() then leave() return false end
  local map, x, y = api.PlayerMapPosition()
  if not map then leave() return next(byMap)~=nil end
  local notes = PN.ForMap(map, api.Now())
  if #notes == 0 then leave() return false end
  local cont, px, py = api.WorldPosition(map, x, y)
  if not cont then leave() return true end

  local guid=PN.Actor().guid
  local rows, candidate, live = {}, nil, false
  nearest = nil
  local now, list = {}, {}
  for _, note in ipairs(notes) do
    local w = notePos(note)
    if w and w.cont == cont then
      local dx, dy = w.wx - px, w.wy - py
      local reach = note.radius + (inside[note.id] and PN.HYSTERESIS or 0)
      local squared = dx * dx + dy * dy
      local hidden=PN.Hidden(note,guid)
      if not hidden then live=true end
      if squared<=300*300 then
        local row={note=note,east=-dy,north=dx,yards=math.sqrt(squared)}
        if not hidden then rows[#rows+1]=row end
        if squared<=PN.VISUAL_RADIUS^2 and (testing or (preview and preview.note==note))
          and (not candidate or row.yards<candidate.yards) then candidate=row end
      end
      if not hidden and squared <= reach * reach then
        local d = math.sqrt(squared)
        if not nearest or d < distance or (d == distance and note.id < nearest.id) then
          nearest, east, north, distance = note, -dy, dx, d
        end
        now[note.id] = true
        list[#list + 1] = note
      end
    end
  end
  if nearest then candidate=nil end
  preview=candidate
  table.sort(rows,function(a,b)
    if a.yards==b.yards then return a.note.id<b.note.id end
    return a.yards<b.yards
  end)
  -- Keep the projected marker a little longer on the way out to avoid flicker.
  local closest=rows[1]
  local slack=distant and closest and distant.note==closest.note and PN.HYSTERESIS or 0
  distant=closest and closest.yards<=PN.VISUAL_RADIUS+slack and closest or nil
  if preview and PN.Hidden(preview.note,guid) then table.insert(rows,1,preview) end
  markers(rows)
  if #list == 0 then leave(true); return live or preview~=nil end
  table.sort(list, function(a, b)
    if a.created ~= b.created then return a.created < b.created end
    return a.id < b.id
  end)
  local ids = {}
  for i, note in ipairs(list) do ids[i] = note.id end
  local key = table.concat(ids, "\n")
  inside = now
  syncPin(nearest)
  if key ~= insideKey then
    insideKey = key
    tell(1, list)
  end
  if PN.OnApproach then PN.OnApproach(nearest,distance) end
  return true
end

-- The place or the notes changed: look now, keep looking only if it is worth it.
function PN.Refresh()
  if PN.Check() then
    if not ticker then
      ticker = api.Ticker(PN.INTERVAL, function()
        local ok, more = pcall(PN.Check)
        if not ok then BT.Err("placed notes", more) end
        if not ok or not more then stop() end
      end)
    end
  else
    stop()
  end
end
function PN.Running() return ticker ~= nil end

function PN.TestPin()
  testing=true
  local ok,err=pcall(PN.Refresh)
  testing=nil
  if not ok then BT.Err("note test",err);return end
  return PN.Visual()
end
function PN.EndTest()
  if preview then preview=nil; PN.Refresh() end
end

changed = function()
  insideKey = ""      -- a note in reach may have new words: the board is told again
  PN.libraryRevision=(PN.libraryRevision or 0)+1  -- My Echoes and read receipts
  PN.Refresh()
end

-- Where the player stands, to pin a note there: map and 0..1 position.
function PN.Here()
  if api.InInstance() then return nil end
  local map, x, y = api.PlayerMapPosition()
  if not map or not api.WorldPosition(map, x, y) then return nil end
  return map, x, y
end

function PN.SetEnabled(on)
  BT.db.placedNotesOff = (not on) or nil
  changed()
  if on and BT.NoteSync then BT.NoteSync.Sync() end
end

-- ---------------------------------------------------------------------------
--  Start-up. The guild is not always known at login: open again when it is.
-- ---------------------------------------------------------------------------
function PN.Load()
  if not BT.db then return end
  local key = BT.InGuild() and BT.GuildName() or nil
  if type(key) ~= "string" or key == "" then key = nil end
  if store and key == guildKey then return end
  PN.Open(BT.db, key, api.Now())
  world = {}
  changed()
end

BT.On("PLAYER_LOGIN", PN.Load)
BT.On("PLAYER_GUILD_UPDATE", PN.Load)
BT.On("PLAYER_ENTERING_WORLD", function() PN.Load(); PN.Refresh() end)
for _, event in ipairs({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }) do
  BT.On(event, function() PN.Refresh() end)
end

local ADDON, BT = ...
-- ============================================================================
--  Blacklist (officers): ex-members to watch, shared by the officers of both
--  guilds of the Company (Blacktide and The Tide Rises).
--
--  * Quick exits: whoever joins the guild and leaves on their own within 24
--    hours. Found in the game's guild event log (GuildLog.lua reads it, on
--    each officer's own PC), so nobody can plant one; each officer finds the
--    ones of their own guild and shares them.
--  * Blacklisted: an officer marks someone (a quick exit or any name), with a
--    reason. An officer can also take someone off the list.
--  * Back: when someone on the list is in the guild's roster again, the
--    officers online get a banner and a chat line.
--
--  Kept in the account's saved data (never in the repository). Shared only by
--  whisper between Company officers: the sender's name is the one thing the
--  game vouches for, and it must be an officer of my guild (the roster) or a
--  signed officer of the other guild (Officers.lua). Members never get it.
--
--  Wire (whispers, officer to officer):
--    BLE  name guild kind joined left inviter class level reason by at
--         kind: q quick exit, b blacklisted, x taken off the list
--    BLV  newest count reply   "this is what I have" (at login): the other
--                              side sends what the first lacks
-- ============================================================================
local B = {}
BT.Blacklist = B
local L = BT.L

local QUICK = 24 * 3600
local MAX = 500

local function now() return BT.Now() end
local function clean(v, n)
  if v == nil or (issecretvalue and issecretvalue(v)) then return "" end
  return BT.Clip((tostring(v):gsub("[%c|%^]", " ")), n or 40)
end
local function keyOf(name)
  -- (a name the game's log gave as "?" or "Unknown" is no one)
  if type(name) ~= "string" or #name < 2 or name:find("^%?") or name == UNKNOWNOBJECT then return nil end
  return name:lower()
end
-- the Company's guilds only (Blacktide, The Tide Rises): never a guild of an
-- officer's other characters
local function companyGuild(g)
  return type(g) == "string" and g ~= "" and BT.GuildCfgByName ~= nil and BT.GuildCfgByName(g) ~= nil
end
B.CompanyGuild = companyGuild

function B.Entries()
  BT.db.blacklist = BT.db.blacklist or {}
  return BT.db.blacklist
end
function B.Get(name) local k = keyOf(name); return k and B.Entries()[k] end

-- Merge one entry (from my log, my hand or another officer). True if it changed.
-- An automatic quick exit never undoes an officer's decision; a NEW quick exit
-- (a later leave) does put a name taken off the list back on as a quick exit.
function B.Merge(e)
  local k = keyOf(e.n)
  if not k or not (e.k == "q" or e.k == "b" or e.k == "x") then return false end
  if e.k == "q" and not companyGuild(e.g) then return false end      -- (a quick exit of another guild)
  local all = B.Entries()
  local old = all[k]
  if old then
    if e.k == "q" then
      if (tonumber(e.l) or 0) <= (tonumber(old.l) or 0) then return false end
      local merged = {}
      for f, v in pairs(old) do merged[f] = v end
      merged.j, merged.l, merged.inv, merged.g, merged.at = e.j, e.l, e.inv, e.g, e.at
      merged.k = old.k == "b" and "b" or "q"
      merged.c, merged.lv = e.c ~= "" and e.c or old.c, (tonumber(e.lv) or 0) > 0 and e.lv or old.lv
      all[k] = merged
      return true
    end
    if (tonumber(e.at) or 0) <= (tonumber(old.at) or 0) then return false end
    e.c = (e.c ~= nil and e.c ~= "") and e.c or old.c
    e.lv = (tonumber(e.lv) or 0) > 0 and e.lv or old.lv
    e.j, e.l, e.inv = e.j or old.j, e.l or old.l, e.inv or old.inv
  else
    local n = 0
    for _ in pairs(all) do n = n + 1 end
    if n >= MAX then return false end
  end
  all[k] = e
  return true
end

-- ---------------------------------------------------------------------------
--  Sharing with the other officers
-- ---------------------------------------------------------------------------
local function officerGuild(name)
  return BT.Officers and BT.Officers.CompanyOfficerGuild and BT.Officers.CompanyOfficerGuild(name) or nil
end
local function targets()
  local out, seen = {}, {}
  local function add(n)
    if type(n) == "string" and not seen[n] and not BT.IsMe(n) then seen[n] = true; out[#out + 1] = BT.WhisperTarget(n) end
  end
  for name, m in pairs(BT.roster or {}) do
    if m.online and BT.IsOfficerName(name) then add(name) end
  end
  if BT.HasSisterGuild and BT.HasSisterGuild() then
    for _, n in ipairs(BT.Fleet and BT.Fleet.SisterOfficersOnline and BT.Fleet.SisterOfficersOnline() or {}) do add(n) end
    for _, n in ipairs(BT.Officers and BT.Officers.SisterInTouch and BT.Officers.SisterInTouch(1800) or {}) do add(n) end
  end
  return out
end
local function fields(e)
  return clean(e.n, 60), clean(e.g, 40), e.k, tostring(tonumber(e.j) or 0), tostring(tonumber(e.l) or 0),
    clean(e.inv, 60), clean(e.c, 12), tostring(tonumber(e.lv) or 0), clean(e.r, 120), clean(e.by, 60), tostring(tonumber(e.at) or 0)
end
local function sendTo(target, e) BT.Comms.Paced(target, 3, "BLE", fields(e)) end
function B.Share(e)
  if not BT.RealOfficerSelf() then return end
  for _, t in ipairs(targets()) do sendTo(t, e) end
end
local function digest()
  local newest, n = 0, 0
  for _, e in pairs(B.Entries()) do
    n = n + 1
    if (tonumber(e.at) or 0) > newest then newest = tonumber(e.at) end
  end
  return newest, n
end
function B.Hello()
  if not BT.db or not BT.RealOfficerSelf() then return end
  local newest, n = digest()
  for _, t in ipairs(targets()) do BT.Comms.Whisper(t, "BLV", tostring(newest), tostring(n), "") end
end

local function fromOfficer(sender, dist, kind)
  if dist ~= "WHISPER" or not BT.db or not BT.RealOfficerSelf() then return nil end
  local g = officerGuild(sender)
  if not g then return nil end
  if not BT.Security.Budget("bl:" .. kind .. ":" .. sender, kind == "BLE" and 600 or 4, 600) then return nil end
  return g
end

BT.Comms.On("BLE", function(sender, dist, gk, n, g, k, j, l, inv, c, lv, r, by, at)
  if not fromOfficer(sender, dist, "BLE") then return end
  local e = { n = clean(n, 60), g = clean(g, 40), k = k, j = tonumber(j) or 0, l = tonumber(l) or 0,
    inv = clean(inv, 60), c = clean(c, 12), lv = tonumber(lv) or 0, r = clean(r, 120), by = clean(by, 60),
    at = math.min(tonumber(at) or 0, now() + 300) }
  if e.n == "" then return end
  if B.Merge(e) and B.Refresh then B.Refresh() end
end)

BT.Comms.On("BLV", function(sender, dist, gk, newest, count, reply)
  if not fromOfficer(sender, dist, "BLV") then return end
  newest, count = tonumber(newest) or 0, tonumber(count) or 0
  local mine, n = digest()
  local target = BT.WhisperTarget(sender)
  -- send what they may lack; ask for what I may lack (one answer, no loops)
  if mine > newest or n > count then
    for _, e in pairs(B.Entries()) do
      if (tonumber(e.at) or 0) > newest or n > count then sendTo(target, e) end
    end
  end
  if reply ~= "r" and (newest > mine or count > n) then
    BT.Comms.Whisper(target, "BLV", tostring(mine), tostring(n), "r")
  end
end)

-- ---------------------------------------------------------------------------
--  Quick exits, from my guild's event log
-- ---------------------------------------------------------------------------
local seenClass = {}          -- class / level of who was in the roster this session
function B.Scan(events, guild)
  guild = guild or BT.GuildName()
  if not guild or type(events) ~= "table" or not BT.RealOfficerSelf() or not companyGuild(guild) then return 0 end
  -- oldest first: pair each departure with the latest arrival before it
  local list = {}
  for _, e in ipairs(events) do list[#list + 1] = e end
  table.sort(list, function(a, b) return a.t < b.t end)
  local joined, inviter, found = {}, {}, 0
  for _, e in ipairs(list) do
    local who = (e.k == "invite") and e.b or e.a
    local k = keyOf(who)
    if k and (e.k == "join" or e.k == "invite") then
      joined[k] = e.t
      if e.k == "invite" then inviter[k] = e.a end
    elseif k and e.k == "quit" then
      local t = joined[k]
      if t and e.t - t <= QUICK and e.t >= t then
        local s = seenClass[k] or {}
        local entry = { n = who, g = guild, k = "q", j = t, l = e.t, inv = inviter[k] or "", c = s.c or "", lv = s.lv or 0,
          r = "", by = BT.me or "", at = now() }
        if B.Merge(entry) then found = found + 1; B.Share(B.Get(who)) end
      end
      joined[k], inviter[k] = nil, nil
    elseif k and e.k == "remove" then
      joined[k], inviter[k] = nil, nil
    end
  end
  if found > 0 then
    BT.Print(BT.Lf("bl_found", found))
    if B.Refresh then B.Refresh() end
  end
  return found
end

-- ---------------------------------------------------------------------------
--  Someone on the list is back in the guild
-- ---------------------------------------------------------------------------
-- One warning per return, kept across logins: a return is told apart by the
-- time they had left (a new quick exit, or a new departure, warns again).
-- Blacklisted: a banner (its chat line says why). A quick exit only: one chat
-- line, no banner or sound.
local warned = {}
local function told()
  BT.db.blacklistTold = type(BT.db.blacklistTold) == "table" and BT.db.blacklistTold or {}
  return BT.db.blacklistTold
end
function B.CheckRoster()
  if not BT.db or not BT.RealOfficerSelf() then return end
  for name, m in pairs(BT.roster or {}) do
    local k = keyOf(name)
    if k then
      seenClass[k] = { c = m.class, lv = m.level }
      local e = B.Entries()[k]
      local left = e and tonumber(e.l) or 0
      -- on the list, and they had left: they are back (here, or in the other guild)
      if e and (e.k == "b" or e.k == "q") and not warned[k] and left > 0 and told()[k] ~= left then
        warned[k] = true
        told()[k] = left
        local who = BT.PlayerTag(name, { noLevel = true })
        local text = BT.Lf(e.k == "b" and "bl_back_black" or "bl_back_quick", who, e.g or "?")
        local line = text .. (e.r and e.r ~= "" and ("  (" .. e.r .. ")") or "") .. "  " .. L.bl_back_hint
        if e.k == "b" then
          BT.Alerts.Push({ title = L.bl_title, text = text, chat = line, kind = "help", sound = "help" })
        else
          BT.Print(line)
        end
      end
    end
  end
end
BT.On("GUILD_ROSTER_UPDATE", function() BT.After(1, B.CheckRoster) end)
BT.On("PLAYER_LOGIN", function() BT.After(90, B.Hello) end)

-- ---------------------------------------------------------------------------
--  Officer actions
-- ---------------------------------------------------------------------------
function B.Mark(name, reason)
  if not BT.RealOfficerSelf() then BT.Print(L.bl_officers_only); return false end
  name = clean(name, 60):gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then return false end
  local old = B.Get(name) or {}
  local r = BT.roster and BT.roster[name]
  local e = { n = old.n or name, g = old.g or BT.GuildName() or "", k = "b", j = old.j, l = old.l, inv = old.inv,
    c = old.c or (r and r.class) or "", lv = old.lv or (r and r.level) or 0, r = clean(reason, 120), by = BT.me or "", at = math.max(now(), (tonumber(old.at) or 0) + 1) }
  B.Merge(e)
  B.Share(B.Get(name))
  BT.Print(BT.Lf("bl_marked", e.n))
  return true
end
function B.Clear(name)
  if not BT.RealOfficerSelf() then BT.Print(L.bl_officers_only); return false end
  local old = B.Get(name)
  if not old then return false end
  local e = {}
  for f, v in pairs(old) do e[f] = v end
  e.k, e.by, e.at = "x", BT.me or "", math.max(now(), (tonumber(old.at) or 0) + 1)
  B.Merge(e)
  B.Share(B.Get(name))
  BT.Print(BT.Lf("bl_cleared", old.n))
  return true
end

-- ---------------------------------------------------------------------------
--  Window (/bt blacklist, War Council)
-- ---------------------------------------------------------------------------
local UI, C = BT.UI, BT.UI and BT.UI.colors
local win, list, nameBox, reasonBox, showCleared
local function hours(e)
  local j, l = tonumber(e.j) or 0, tonumber(e.l) or 0
  if j == 0 or l == 0 then return "" end
  return BT.Lf("bl_stayed", math.max(1, math.floor((l - j) / 3600 + .5)))
end
local function rows()
  local out = {}
  for _, e in pairs(B.Entries()) do
    -- (kept from before: a quick exit of a guild outside the Company, or no name)
    local stray = not keyOf(e.n) or (e.k == "q" and not companyGuild(e.g))
    if not stray and (showCleared or e.k ~= "x") then out[#out + 1] = e end
  end
  table.sort(out, function(a, b)
    if (a.k == "b") ~= (b.k == "b") then return a.k == "b" end
    return (tonumber(a.l) or tonumber(a.at) or 0) > (tonumber(b.l) or tonumber(b.at) or 0)
  end)
  return out
end
function B.Refresh()
  if not win or not win:IsShown() then return end
  local data = rows()
  list:SetData(data, true)
  win.empty:SetShown(#data == 0)
end
local function act(e)
  local items = {
    { text = L.bl_mark, onClick = function() B.Mark(e.n, reasonBox:GetText()); reasonBox:SetText(""); B.Refresh() end },
    { text = L.bl_clear, onClick = function() B.Clear(e.n); B.Refresh() end },
    { text = L.cancel },
  }
  UI.Menu(e.n, items)
end
local function build()
  win = UI.Window("BlacktideBlacklistFrame", 760, 520, "bl_title", { plaqueW = 300 })
  win.hintFn = function() return L.bl_hint end
  local c = win.content
  nameBox = UI.EditBox(c, 190, 26)
  nameBox:SetPoint("TOPLEFT", 0, 0)
  UI.Placeholder(nameBox, "bl_name")
  reasonBox = UI.EditBox(c, 244, 26)
  reasonBox:SetPoint("LEFT", nameBox, "RIGHT", 8, 0)
  reasonBox:SetMaxLetters(120)
  UI.Placeholder(reasonBox, "bl_reason")
  local add = UI.Button(c, 136, 26, "bl_add", function()
    if B.Mark(nameBox:GetText(), reasonBox:GetText()) then nameBox:SetText(""); reasonBox:SetText(""); B.Refresh() end
  end)
  add:SetPoint("LEFT", reasonBox, "RIGHT", 8, 0)
  add:SetPadKey("PAD3")
  local toggle = UI.Button(c, 136, 26, "bl_show_cleared", function()
    showCleared = not showCleared; B.Refresh()
  end)
  toggle:SetPoint("TOPRIGHT", 0, 0)
  toggle:SetPadKey("PAD4")
  local heads = { { "bl_col_who", 8 }, { "bl_col_what", 250 }, { "bl_col_by", 560 } }
  for _, h in ipairs(heads) do
    local fs = UI.Text(c, BT.Font("GameFontNormalSmall"), h[1])
    fs:SetPoint("TOPLEFT", h[2], -36)
    fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  end
  list = UI.VList(c, { rows = 14, rowH = 24, width = 720,
    cols = { { x = 8, w = 238 }, { x = 250, w = 306 }, { x = 560, w = 150 } } })
  list.frame:SetPoint("TOPLEFT", 0, -52)
  list.render = function(row, e)
    local name = BT.PlayerTag(e.n, { class = e.c ~= "" and e.c or nil, level = (tonumber(e.lv) or 0) > 0 and e.lv or nil })
    row.cols[1]:SetText(name .. "  |cff978f9a" .. (e.g or "") .. "|r")
    local kind = e.k == "b" and ("|cffd8423f" .. L.bl_kind_b .. "|r") or e.k == "q" and ("|cffb89a62" .. L.bl_kind_q .. "|r") or L.bl_kind_x
    local when = (tonumber(e.l) or 0) > 0 and date("%d/%m %H:00", e.l) or ""
    row.cols[2]:SetText(kind .. "  " .. when .. "  " .. hours(e))
    row.cols[3]:SetText(e.by or "")
  end
  list.onEnter = function(row, e)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(e.n, 1, 1, 1)
    if (tonumber(e.j) or 0) > 0 then GameTooltip:AddLine(BT.Lf("bl_tip_joined", date("%d/%m/%Y %H:00", e.j)), .8, .8, .8) end
    if (tonumber(e.l) or 0) > 0 then GameTooltip:AddLine(BT.Lf("bl_tip_left", date("%d/%m/%Y %H:00", e.l)), .8, .8, .8) end
    if e.inv and e.inv ~= "" then GameTooltip:AddLine(BT.Lf("bl_tip_invited", e.inv), .8, .8, .8) end
    if e.r and e.r ~= "" then GameTooltip:AddLine(e.r, 1, .82, 0, true) end
    GameTooltip:Show()
  end
  list.onLeave = function() GameTooltip:Hide() end
  list.onClick = act
  list.onActivate = act
  win.empty = UI.Text(c, BT.Font("GameFontHighlight"), "bl_empty")
  win.empty:SetPoint("TOP", 0, -120)
  win.empty:SetWidth(640)
  win.empty:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  local note = UI.Text(c, BT.Font("GameFontHighlightSmall"), "bl_note")
  note:SetPoint("BOTTOMLEFT", 0, 4)
  note:SetWidth(720)
  note:SetJustifyH("LEFT")
  note:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  win.ctx.onAction = function(action)
    local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if action == "BACK" then
      if f then f:ClearFocus() else win:Hide() end
    elseif action == "ALT" then add:Click()
    elseif action == "ALT2" then toggle:Click()
    else list:HandleAction(action) end
  end
end
function B.Open()
  if not BT.db then return end
  if not BT.RealOfficerSelf() then BT.Print(L.bl_officers_only); return end
  if not win then build() end
  win:Show()
  win:Raise()
  if BT.GuildLog and BT.GuildLog.Query then BT.GuildLog.Query() end
  B.Refresh()
end

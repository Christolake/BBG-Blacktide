local ADDON, BT = ...
local X = {}
BT.RaidExport = X
local L = BT.L

-- ============================================================================
--  A raid's summary to share (the guild leader's Discord log channel): who
--  attended, the items given and the Dad KP they cost, and every roll. Read
--  only from the Dad KP journal (RaidPoints.View), so it says exactly what
--  was saved. Two forms: text ready for Discord, and CSV for a spreadsheet.
--  Nothing is sent anywhere: the player copies it (Ctrl+C).
-- ============================================================================

local function itemName(id)
  if not id then return "" end
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local ok, name = false, nil
  if get then ok, name = pcall(get, id) end
  return (ok and type(name) == "string" and name ~= "") and name or ("item " .. id)
end
local function stamp(at, fmt) return (at and date) and date(fmt or "%d/%m/%Y %H:%M", at) or "" end

-- the raids of the journal, newest first: { id, at, team, by, attendees }
function X.Raids(view)
  view = view or (BT.RaidPoints and BT.RaidPoints.View())
  if type(view) ~= "table" then return {} end
  local crewOf = {}
  for _, m in ipairs(view.members or {}) do crewOf[m.id] = m.crew end
  local byId, list = {}, {}
  for _, h in ipairs(view.history or {}) do
    if type(h.raid) == "string" and h.raid ~= "" then
      local r = byId[h.raid]
      if not r then
        r = { id = h.raid, at = h.at, attendees = 0, teams = {} }
        byId[h.raid] = r
        list[#list + 1] = r
      end
      if h.at and (not r.at or h.at > r.at) then r.at = h.at end
      r.by = r.by or h.by
      if h.kind == "present" or h.kind == "standby" then
        r.attendees = r.attendees + 1
        local t = crewOf[h.member]
        if t then r.teams[t] = (r.teams[t] or 0) + 1 end
      end
    end
  end
  for _, r in ipairs(list) do
    local best
    for t, n in pairs(r.teams) do if not best or n > r.teams[best] then best = t end end
    r.team = best
  end
  table.sort(list, function(a, b) return (a.at or 0) > (b.at or 0) end)
  return list
end

-- one raid in detail
function X.Summary(raid, view)
  view = view or (BT.RaidPoints and BT.RaidPoints.View())
  if type(view) ~= "table" or type(raid) ~= "string" then return nil end
  local names = {}
  for _, m in ipairs(view.members or {}) do names[m.id] = m.main end
  local s = { id = raid, attendance = {}, loot = {}, rolls = {} }
  for _, r in ipairs(X.Raids(view)) do
    if r.id == raid then s.at, s.team, s.by = r.at, r.team, r.by end
  end
  for _, h in ipairs(view.history or {}) do
    if h.raid == raid then
      if h.kind == "present" or h.kind == "standby" then
        s.attendance[#s.attendance + 1] = { name = names[h.member] or h.member, kind = h.kind, delta = h.delta, balance = h.balance }
      elseif h.kind == "loot" then
        s.loot[#s.loot + 1] = { name = names[h.member] or h.member, item = h.item, delta = h.delta, balance = h.balance, at = h.at, award = h.award }
      end
    end
  end
  for _, r in ipairs(view.rolls or {}) do
    if r.raid == raid then
      s.rolls[#s.rolls + 1] = { name = names[r.member] or r.member, item = r.item, roll = r.roll, bonus = r.bonus or 0,
        priority = r.priority, result = r.result, tiebreak = r.tiebreak, at = r.at, award = r.award }
    end
  end
  table.sort(s.attendance, function(a, b) return a.name:lower() < b.name:lower() end)
  if #s.attendance == 0 and #s.loot == 0 then return nil end
  s.bosses = X.Bosses(s)
  return s
end

-- The bosses killed during the raid, from this character's own boss records
-- (Raid History): each with its kill time, how long the fight took and the
-- wipes before it. A quick raid starts with its first item; otherwise the
-- raid is taken as the 5 hours before it was saved.
function X.Bosses(s)
  local P = BT.RaidProgress
  if not (P and P.Data and s and s.at) then return {} end
  local from = tonumber(tostring(s.id):match("^q(%d+)$")) or (s.at - 5 * 3600)
  local to = s.at + 300
  local out = {}
  local ok, data = pcall(P.Data)
  for _, raid in pairs(ok and type(data) == "table" and data or {}) do
    for _, b in pairs(type(raid) == "table" and raid.bosses or {}) do
      local kill, wipes = nil, 0
      for _, t in ipairs(b.tries or {}) do
        if t.time and t.time >= from and t.time <= to then
          if t.win then kill = kill or t else wipes = wipes + 1 end
        end
      end
      if kill then out[#out + 1] = { name = b.name or "?", at = kill.time, seconds = kill.seconds, wipes = wipes } end
    end
  end
  table.sort(out, function(a, b) return a.at < b.at end)
  return out
end
local function clock(seconds)
  seconds = tonumber(seconds) or 0
  return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local TIER = { "wishlist", "main spec", "off spec" }

-- text for Discord (markdown it understands, no game markup)
function X.Discord(s)
  local out = {}
  local guild = BT.GuildName and BT.GuildName() or ""
  out[#out + 1] = (s.example and ("[" .. L.loot_roll_example .. "] ") or "") ..
    ("**%s — %s — %s**"):format(guild, s.team or "?", stamp(s.at))
  local present = {}
  local gain
  for _, a in ipairs(s.attendance) do
    present[#present + 1] = a.name .. (a.kind == "standby" and " (standby)" or "")
    gain = gain or a.delta
  end
  if s.provisional then
    out[#out+1] = L.raid_log_live
  else
    out[#out + 1] = ("%s (%d): %s"):format(L.raid_export_attendance, #present, table.concat(present, ", "))
      .. (gain and ("  (+%d Dad KP)"):format(gain) or "")
  end
  if s.bosses and #s.bosses > 0 then
    local parts = {}
    for _, b in ipairs(s.bosses) do
      parts[#parts + 1] = ("%s (%s%s)"):format(b.name, clock(b.seconds),
        b.wipes > 0 and (", " .. (b.wipes == 1 and L.raid_export_wipe or BT.Lf("raid_export_wipes", b.wipes))) or "")
    end
    out[#out + 1] = ("%s (%d): %s"):format(L.raid_export_bosses, #s.bosses, table.concat(parts, ", "))
  end
  if #s.loot > 0 then
    out[#out + 1] = L.raid_export_loot .. ":"
    for _, l in ipairs(s.loot) do
      out[#out + 1] = ("- %s -> %s%s"):format(itemName(l.item), l.name,
        (l.delta and l.delta < 0) and ("  (%d Dad KP, %s %d)"):format(l.delta, L.raid_export_left, l.balance or 0) or "")
    end
  end
  if #s.rolls > 0 then
    out[#out + 1] = L.raid_export_rolls .. ":"
    local byItem, order = {}, {}
    for _, r in ipairs(s.rolls) do
      local key = tostring(r.award or r.item) .. (r.tiebreak and "+" or "")
      if not byItem[key] then byItem[key] = {}; order[#order + 1] = key end
      local t = byItem[key]
      t[#t + 1] = r
    end
    for _, key in ipairs(order) do
      local parts = {}
      for _, r in ipairs(byItem[key]) do
        local total = r.roll + r.bonus
        parts[#parts + 1] = ("%s %s%s%s"):format(r.name,
          r.bonus > 0 and (r.roll .. "+" .. r.bonus .. "=" .. total) or tostring(r.roll),
          r.result == "win" and (" (" .. L.raid_export_won .. ")") or "", r.priority and TIER[r.priority] and (" [" .. TIER[r.priority] .. "]") or "")
      end
      out[#out + 1] = ("- %s%s: %s"):format(itemName(byItem[key][1].item), key:sub(-1) == "+" and " (tie)" or "", table.concat(parts, ", "))
    end
  end
  -- changes the raid's runner made to declarations (kept on that client)
  local notes = BT.db and type(BT.db.raidNotes) == "table" and BT.db.raidNotes[s.id]
  if type(notes) == "table" and #notes > 0 then
    out[#out + 1] = L.raid_export_changes .. ":"
    for _, c in ipairs(notes) do
      out[#out + 1] = ("- " .. L.raid_export_change_line):format(c.by or "?", c.name or "?", L[c.from] or c.from or "?", L[c.to] or c.to or "?",
        c.fromActive and L.loot_roll_dkp_on or L.loot_roll_dkp_off, c.toActive and L.loot_roll_dkp_on or L.loot_roll_dkp_off)
    end
  end
  if s.by then out[#out + 1] = ("_%s %s_"):format(L.raid_export_by, s.by) end
  return table.concat(out, "\n")
end

-- CSV: one row per attendance, item and roll
function X.CSV(s)
  local function q(v)
    v = tostring(v == nil and "" or v)
    if v:find('[,"\n]') then v = '"' .. v:gsub('"', '""') .. '"' end
    return v
  end
  local rows = { "raid,date,team,type,player,item,roll,bonus,total,dad_kp_change,dad_kp_after,result,fight_time,wipes" }
  local function add(...)
    local t = {}
    for i = 1, select("#", ...) do t[i] = q((select(i, ...))) end
    rows[#rows + 1] = table.concat(t, ",")
  end
  local when = stamp(s.at, "%Y-%m-%d %H:%M")
  if s.provisional then add(s.id,when,s.team,"provisional","","","","","","","","","","") end
  for _, b in ipairs(s.bosses or {}) do
    add(s.id, stamp(b.at, "%Y-%m-%d %H:%M"), s.team, "boss", "", b.name, "", "", "", "", "", "kill", clock(b.seconds), b.wipes)
  end
  for _, a in ipairs(s.attendance) do add(s.id, when, s.team, a.kind, a.name, "", "", "", "", a.delta, a.balance, "") end
  for _, l in ipairs(s.loot) do add(s.id, when, s.team, "loot", l.name, itemName(l.item), "", "", "", l.delta, l.balance, "") end
  for _, r in ipairs(s.rolls) do
    add(s.id, when, s.team, r.tiebreak and "reroll" or "roll", r.name, itemName(r.item), r.roll, r.bonus, r.roll + r.bonus, "", "", r.result)
  end
  return table.concat(rows, "\n")
end

-- A made-up Onyxia night of the example team (Spoils of War's example mode).
function X.ExampleSummary()
  local at = BT.Now and BT.Now() or 0
  local start = at - 2 * 3600
  local team = { "Lakertman Thousandtruths", "Roninx Johanthal", "Ripyizu Chakumane", "Cetacon Imperonhy",
    "Elnilo Frostblade", "Mauriñolto Selvayne", "Ahgwstoh Angusan", "Eltatoo Konfuzhan" }
  local D = BT.RaidPointsDemo
  local me = D and D.MeName and D.MeName() or BT.me or "You"
  local s = { id = "example", at = at, team = "Artissanus", by = "Lakertman Thousandtruths", example = true,
    attendance = {}, loot = {}, rolls = {},
    bosses = { { name = "Onyxia", at = start + 3900, seconds = 252, wipes = 1 } } }
  local balance = { 30, 45, 25, 50, 40, 35, 20, 55, 30 }
  for i, name in ipairs(team) do
    s.attendance[#s.attendance + 1] = { name = name, kind = i == 6 and "standby" or "present", delta = 10, balance = balance[i] }
  end
  if me ~= team[1] then s.attendance[#s.attendance + 1] = { name = me, kind = "present", delta = 10, balance = balance[9] } end
  table.sort(s.attendance, function(a, b) return a.name:lower() < b.name:lower() end)
  local function loot(name, item, cost, left) s.loot[#s.loot + 1] = { name = name, item = item, delta = cost > 0 and -cost or 0, balance = left } end
  local function roll(name, item, n, bonus, tier, result) s.rolls[#s.rolls + 1] = { name = name, item = item, roll = n, bonus = bonus, priority = tier, result = result } end
  loot("Cetacon Imperonhy", 18205, 20, 30)      -- Eskhandar's Collar: a contested wish, Dad KP spent
  roll("Cetacon Imperonhy", 18205, 62, 50, 1, "win"); roll("Elnilo Frostblade", 18205, 81, 0, 1, "loss"); roll(me, 18205, 44, 0, 2, "loss")
  loot("Eltatoo Konfuzhan", 17067, 0, 55)       -- Ancient Cornerstone Grimoire: nobody else wanted it
  roll("Eltatoo Konfuzhan", 17067, 37, 0, 1, "win")
  loot("Ahgwstoh Angusan", 18813, 0, 20)        -- Ring of Binding: main spec, plain roll
  roll("Ahgwstoh Angusan", 18813, 90, 0, 2, "win"); roll("Ripyizu Chakumane", 18813, 15, 0, 3, "loss"); roll("Lakertman Thousandtruths", 18813, 58, 0, 2, "loss")
  return s
end

-- ---------------------------------------------------------------------------
--  The window: the raid's text, Discord or CSV, selected to copy
-- ---------------------------------------------------------------------------
local win
function X.Open(raid,live)
  local s = live or (raid == "example" and X.ExampleSummary() or X.Summary(raid))
  if not s then BT.Print(L.raid_export_none); return end
  local UI = BT.UI
  if not win then
    win = UI.Window(ADDON .. "RaidExport", 700, 420, "raid_export_title")
    local note = UI.Text(win.content, BT.Font("GameFontHighlightSmall"), "raid_export_note")
    win.note = note
    note:SetPoint("TOPLEFT", 0, -4); note:SetWidth(660); note:SetJustifyH("LEFT")
    local entry, area = UI.ScrollEditBox(win.content, 660, 270)
    area:SetPoint("TOPLEFT", 0, -36)
    entry:SetMaxLetters(0)
    win.entry = entry
    local function show(kind)
      win.kind = kind
      local text = kind == "csv" and X.CSV(win.summary) or X.Discord(win.summary)
      entry:SetText(text); entry:SetFocus(); entry:HighlightText()
    end
    win.show = show
    local discord = UI.Button(win.content, 200, 26, "raid_export_discord", function() show("discord") end)
    discord:SetPoint("TOPLEFT", 0, -316)
    local csv = UI.Button(win.content, 200, 26, "raid_export_csv", function() show("csv") end)
    csv:SetPoint("LEFT", discord, "RIGHT", 10, 0)
    win.ctx.onAction = function(action)
      if action == "BACK" then win:Hide()
      elseif action == "ACCEPT" then show("discord")
      elseif action == "ALT" then show("csv") end
    end
    win.hintFn = function() return L.raid_export_hint end
    win:HookScript("OnHide", function() entry:SetText(""); entry:ClearFocus() end)
  end
  win.summary = s
  win.note:SetText(live and L.raid_log_live or L.raid_export_note)
  if win.title and win.title.SetText then
    win.title:SetText(s.example and (L.raid_export_title .. " - " .. L.loot_roll_example) or L.raid_export_title)
  end
  win:Show()
  win.show(win.kind or "discord")
end

-- pick one of the latest raids
function X.Menu()
  -- the example mode: the made-up raid, to see what an export looks like
  if BT.RaidPointsDemo and BT.RaidPointsDemo.Previewing() then X.Open("example"); return end
  local list = X.Raids()
  if #list == 0 then BT.Print(L.raid_export_none); return end
  local items = {}
  for i = 1, math.min(#list, 9) do
    local r = list[i]
    items[#items + 1] = { text = ("%s  ·  %s  ·  %d"):format(stamp(r.at, "%d/%m %H:%M"), r.team or "?", r.attendees),
      onClick = function() X.Open(r.id) end }
  end
  items[#items + 1] = { text = L.cancel }
  BT.UI.Menu(L.raid_export_title, items)
end

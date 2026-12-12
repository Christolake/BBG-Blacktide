local ADDON, BT = ...

-- ============================================================================
--  Guild management (Guild Master / officers) + the command helper.
--
--  This client only lets Blizzard's own UI run guild commands: addons, secure
--  buttons and macros are all blocked ("only available to the Blizzard UI").
--  What still works is the officer typing (or pasting) the command in chat.
--  So the addon prepares each command (/ginvite, /gpromote, /gdemote,
--  /gremove, /gmotd) selected in a small window: Ctrl+C, open chat, Ctrl+V,
--  Enter. The game's confirmation message moves it to the next one.
--  (The addon must not put the text in the chat box itself: the game then
--  blocks the command as coming from the addon.)
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local G = {}
BT.Guild = G

-- ============================================================================
--  Command helper
-- ============================================================================
local cw, queue, qi, onSent = nil, {}, 0, nil

local function current() return queue[qi] end

local function showStep()
  local it = current()
  if not it then
    if cw then cw:Hide() end
    return
  end
  cw.step:SetText(BT.Lf("cmd_step", qi, #queue))
  cw.box:SetText(it.cmd)
  cw.box:HighlightText()
end

-- Never touch the chat box: text an addon puts there makes the game treat the
-- command as coming from the addon (blocked). The command waits here,
-- selected; the officer copies it (Ctrl+C) and pastes it in chat (Ctrl+V).
local function selectCmd()
  if not cw or not current() then return end
  cw.box:SetText(current().cmd)
  cw.box:SetFocus()
  cw.box:HighlightText()
end

-- the current command was sent (or the officer pressed Next)
local function advance(sent)
  local it = current()
  if not it then return end
  if sent and onSent then pcall(onSent, it) end
  qi = qi + 1
  if qi > #queue then
    BT.Print(BT.Lf("cmd_done", #queue))
    queue, qi = {}, 0
    if cw then cw.box:ClearFocus(); cw:Hide() end
    if G.Refresh then G.Refresh() end
    return
  end
  showStep()
  BT.After(0.2, selectCmd)
end

-- The game confirms every guild command with a system message naming the
-- player ("You have invited X...", "Y has promoted X to..."); the message of
-- the day fires GUILD_MOTD. That is how the helper knows to move on.
BT.On("CHAT_MSG_SYSTEM", function(_, msg)
  local it = current()
  if not it or not it.name or type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
  if msg:find(it.name, 1, true) then BT.After(0.2, function() if current() == it then advance(true) end end) end
end)
BT.On("GUILD_MOTD", function()
  local it = current()
  if it and not it.name then BT.After(0.2, function() if current() == it then advance(true) end end) end
end)

-- "Copy": the game's CopyToClipboard is restricted - from an addon it does
-- nothing at all on WoW Forever 1.60.1 (no error, the clipboard stays as it
-- was; tested in game, Dec 2026). So the button is off unless
-- BlacktideDB.noClipboard = false (to try again after a patch); Ctrl+C on the
-- selected command is the way.
local copyTried = 0
local function canCopy()
  return CopyToClipboard ~= nil and BT.db ~= nil and BT.db.noClipboard == false
end
local function noCopy()
  if BT.db then BT.db.noClipboard = true end
  if cw and cw.copy then cw.copy:Hide() end
  BT.Print(L.cmd_copy_blocked)
end
local function copyCmd()
  local it = current()
  if not it or not canCopy() then return end
  copyTried = GetTime()
  local ok, n = pcall(CopyToClipboard, it.cmd)
  -- (it says how many characters it copied: 0 = it didn't)
  if ok and (tonumber(n) or 0) > 0 then BT.Print(BT.Lf("cmd_copied", it.cmd)) else noCopy() end
end
for _, e in ipairs({ "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED" }) do
  BT.On(e, function(_, addon, fn)
    if addon == ADDON and type(fn) == "string" and fn:find("CopyToClipboard", 1, true) then noCopy() end
  end)
end

local function buildHelper()
  cw = UI.Window("BlacktideCommandFrame", 480, 196, "cmd_title", { plaqueW = 240 })
  cw:SetFrameStrata("DIALOG")
  cw.hintFn = function() return L.hint_cmd end
  local c = cw.content
  cw.step = UI.Text(c, BT.Font("GameFontNormal"))
  cw.step:SetPoint("TOPLEFT", 0, 0)
  cw.step:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  cw.box = UI.EditBox(c, 320, 26)
  cw.box:SetPoint("TOPLEFT", 0, -20)
  cw.box:SetScript("OnEditFocusGained", function(s) s:HighlightText() end)
  cw.box:SetScript("OnTextChanged", function(s, user)
    if user and current() then s:SetText(current().cmd); s:HighlightText() end   -- read only
  end)
  cw.box:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
  local put = UI.Button(c, 150, 26, "cmd_put", selectCmd)
  put:SetPoint("TOPLEFT", 0, -54)
  -- Copy (A on the controller), when the game lets us
  cw.copy = UI.Button(c, 110, 26, "cmd_copy", copyCmd)
  cw.copy:SetPoint("TOPRIGHT", 0, -18)
  cw.copy:SetPadKey("PAD1")
  cw.copy:SetShown(canCopy())
  local nxt = UI.Button(c, 110, 26, "cmd_next", function() advance(true) end)
  nxt:SetPoint("LEFT", put, "RIGHT", 8, 0)
  nxt:SetPadKey("PAD3")
  local skip = UI.Button(c, 80, 26, "cmd_skip", function() advance(false) end)
  skip:SetPoint("LEFT", nxt, "RIGHT", 8, 0)
  local stop = UI.Button(c, 80, 26, "cmd_stop", function() queue, qi = {}, 0; cw:Hide() end)
  stop:SetPoint("LEFT", skip, "RIGHT", 8, 0)
  local help = UI.Text(c, BT.Font("GameFontHighlightSmall"), "cmd_help")
  help:SetPoint("TOPLEFT", 0, -88)
  help:SetWidth(440)
  help:SetJustifyH("LEFT")
  help:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
  cw.ctx.onAction = function(action)
    if action == "BACK" then queue, qi = {}, 0; cw:Hide()
    elseif action == "ACCEPT" then if canCopy() then copyCmd() end; selectCmd()
    elseif action == "ALT" then advance(true)
    elseif action == "ALT2" then advance(false) end
  end
end

-- items = { { cmd = "/gpromote Name", name = "Name" }, ... }
-- sentFn(item) runs for every command that was sent (or confirmed with Next).
function G.RunCommands(items, sentFn)
  if not items or #items == 0 then return end
  if not cw then buildHelper() end
  queue, qi, onSent = items, 1, sentFn
  showStep()
  cw:Show()
  cw:Raise()
  selectCmd()
end

-- ============================================================================
--  Guild management window
-- ============================================================================
local win, list, motdBox, rankBtn, countText, statusText
local btns = {}
local sel = {}          -- name -> true
local rankFilter = -1   -- -1 = all ranks, else rankIndex
local removeArmed = 0

local function can(fn)
  local f = _G[fn]
  if type(f) ~= "function" then return true end
  local ok, v = pcall(f)
  return ok and v and true or false
end

local function rankNames()
  local out = {}
  local n = GuildControlGetNumRanks and GuildControlGetNumRanks() or 0
  for i = 1, n do out[i - 1] = GuildControlGetRankName and GuildControlGetRankName(i) or ("#" .. i) end
  if n == 0 then
    for _, m in pairs(BT.roster) do if m.rankIndex then out[m.rankIndex] = m.rank end end
  end
  return out, n
end

local function rankLabel(idx)
  if idx < 0 then return L.gm_all_ranks end
  local names = rankNames()
  return BT.Lf("gm_rank_n", idx + 1, UI.RankLabel(names[idx] or "?",idx))
end

local function data()
  local out = {}
  for _, m in pairs(BT.roster) do
    if rankFilter < 0 or m.rankIndex == rankFilter then out[#out + 1] = m end
  end
  table.sort(out, function(a, b)
    if (a.rankIndex or 99) ~= (b.rankIndex or 99) then return (a.rankIndex or 99) < (b.rankIndex or 99) end
    if a.online ~= b.online then return a.online end
    return a.name < b.name
  end)
  return out
end

local function selectedNames()
  local out = {}
  for name in pairs(sel) do
    if BT.roster[name] then out[#out + 1] = name else sel[name] = nil end
  end
  table.sort(out)
  return out
end

function G.Refresh()
  if not win or not win:IsShown() then return end
  list:SetData(data(), true)
  rankBtn:SetLabel("< " .. rankLabel(rankFilter) .. " >")
  local n = #selectedNames()
  countText:SetText(BT.Lf("gm_selected", n))
  btns.promote:SetLabel(BT.Lf("gm_promote_btn", n))
  btns.demote:SetLabel(BT.Lf("gm_demote_btn", n))
  local armed = GetTime() <= removeArmed
  btns.remove:SetLabel(armed and BT.Lf("gm_remove_btn", n) or L.gm_remove_locked)
end
BT.On("GUILD_ROSTER_UPDATE", function() G.Refresh() end)

local function cycleRank(dir)
  local _, n = rankNames()
  if n == 0 then n = 10 end
  rankFilter = rankFilter + dir
  if rankFilter > n - 1 then rankFilter = -1 end
  if rankFilter < -1 then rankFilter = n - 1 end
  G.Refresh()
end

local function selectShown(on)
  for _, m in ipairs(data()) do sel[m.name] = on or nil end
  G.Refresh()
end

local function toggle(m)
  if not m then return end
  sel[m.name] = (not sel[m.name]) or nil
  G.Refresh()
end

-- one command per selected player
local function run(verb)
  local names = selectedNames()
  if #names == 0 then statusText:SetText(L.gm_none_selected) return end
  if verb == "remove" then
    if GetTime() > removeArmed then statusText:SetText(L.gm_remove_locked) return end
    removeArmed = 0
  end
  local items = {}
  for _, n in ipairs(names) do items[#items + 1] = { cmd = "/g" .. verb .. " " .. n, name = n } end
  G.RunCommands(items, function(it)
    if verb == "remove" then sel[it.name] = nil end
    BT.RequestRoster(true)
  end)
end

local function build()
  win = UI.Window("BlacktideGuildFrame", 720, 590, "gm_title", { plaqueW = 300 })
  win.hintFn = function() return L.hint_gm end
  local c = win.content

  -- message of the day
  local ml = UI.Text(c, BT.Font("GameFontNormal"), "gm_motd")
  ml:SetPoint("TOPLEFT", 0, -4)
  ml:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  motdBox = UI.EditBox(c, 460, 26)
  motdBox:SetPoint("TOPLEFT", 120, 0)
  motdBox:SetMaxLetters(128)
  local motdBtn = UI.Button(c, 190, 26, "gm_motd_btn", function()
    G.RunCommands({ { cmd = "/gmotd " .. BT.Clip(BT.Trim(motdBox:GetText()), 128) } })
  end)
  motdBtn:SetPoint("LEFT", motdBox, "RIGHT", 8, 0)

  -- rank filter + selection
  rankBtn = UI.Button(c, 230, 24, nil, function(_, btn) cycleRank(btn == "RightButton" and -1 or 1) end)
  rankBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  rankBtn:SetPoint("TOPLEFT", 0, -38)
  local all = UI.Button(c, 140, 24, "gm_select_shown", function() selectShown(true) end)
  all:SetPoint("LEFT", rankBtn, "RIGHT", 8, 0)
  local none = UI.Button(c, 110, 24, "gm_select_none", function() sel = {}; G.Refresh() end)
  none:SetPoint("LEFT", all, "RIGHT", 8, 0)
  countText = UI.Text(c, BT.Font("GameFontHighlightSmall"))
  countText:SetPoint("LEFT", none, "RIGHT", 12, 0)
  countText:SetTextColor(C.accent[1], C.accent[2], C.accent[3])

  local heads = { { "col_player", 30 }, { "col_rank", 270 }, { "col_level", 450 }, { "col_zone", 500 } }
  for _, h in ipairs(heads) do
    local fs = UI.Text(c, BT.Font("GameFontNormalSmall"), h[1])
    fs:SetPoint("TOPLEFT", h[2], -70)
    fs:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  end

  list = UI.VList(c, {
    rows = 14, rowH = 24, width = 680,
    cols = { { x = 30, w = 236 }, { x = 270, w = 176 }, { x = 446, w = 44, justify = "CENTER" }, { x = 500, w = 160 } },
    buildRow = function(r)
      r.box = r:CreateTexture(nil, "ARTWORK")
      r.box:SetSize(14, 14)
      r.box:SetPoint("LEFT", 8, 0)
      r.mark = r:CreateTexture(nil, "OVERLAY")
      UI.CheckMark(r.mark)
      r.mark:SetSize(20, 20)
      r.mark:SetPoint("CENTER", r.box, "CENTER")
    end,
  })
  list.frame:SetPoint("TOPLEFT", 0, -86)
  list.render = function(row, m)
    row.box:SetColorTexture(unpack(UI.colors.field))
    UI.CheckMark(row.mark)
    row.mark:SetShown(sel[m.name] == true)
    row.cols[1]:SetText(BT.FullName(m.name,BT.ClassHex(m.class)))
    row.cols[2]:SetText(((m.rankIndex or 0) + 1) .. ". " .. UI.RankLabel(m.rank,m.rankIndex))
    row.cols[3]:SetText(m.level)
    row.cols[4]:SetText(m.online and (m.zone or "") or ("|cff978f9a" .. L.offline .. "|r"))
    row.cols[1]:SetAlpha(m.online and 1 or 0.6)
  end
  list.onActivate = toggle
  list.onClick = function(m) toggle(m) end

  -- actions
  btns.promote = UI.Button(c, 190, 26, nil, function() run("promote") end)
  btns.promote:SetPoint("BOTTOMLEFT", 0, 22)
  btns.demote = UI.Button(c, 190, 26, nil, function() run("demote") end)
  btns.demote:SetPoint("LEFT", btns.promote, "RIGHT", 8, 0)
  local unlock = UI.Button(c, 80, 26, "gm_unlock", function()
    removeArmed = GetTime() + 10
    G.Refresh()
    BT.After(10.2, G.Refresh)
  end)
  unlock:SetPoint("LEFT", btns.demote, "RIGHT", 16, 0)
  btns.remove = UI.Button(c, 170, 26, nil, function() run("remove") end)
  btns.remove:SetPoint("LEFT", unlock, "RIGHT", 4, 0)

  statusText = UI.Text(c, BT.Font("GameFontHighlightSmall"))
  statusText:SetPoint("BOTTOMLEFT", 0, 2)
  statusText:SetWidth(680)
  statusText:SetJustifyH("LEFT")

  win.ctx.onAction = function(action)
    if action == "BACK" then
      local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
      if f then f:ClearFocus() else win:Hide() end
      return
    end
    if action == "LEFT" then cycleRank(-1)
    elseif action == "RIGHT" then cycleRank(1)
    elseif action == "PREV" then selectShown(true)
    elseif action == "NEXT" then sel = {}; G.Refresh()
    elseif action == "ALT" then run("promote")
    elseif action == "ALT2" then run("demote")
    else list:HandleAction(action) end
  end
end

function G.CanUse()
  return BT.InGuild() and (BT.IsOfficerSelf() or can("CanGuildPromote") or can("CanEditMOTD"))
end

-- (the roster tools now live in the Quarterdeck: Crew & ranks)
function G.Open()
  if not BT.db then return end
  if not G.CanUse() then BT.Print(L.gm_officers_only) return end
  if BT.Quarterdeck and BT.IsOfficerSelf() then BT.Quarterdeck.Open("crew") return end
  if not win then build() end
  local motd = GetGuildRosterMOTD and GetGuildRosterMOTD() or ""
  if type(motd) == "string" and not (issecretvalue and issecretvalue(motd)) then motdBox:SetText(motd) end
  statusText:SetText(L.gm_help)
  win:Show()
  BT.RequestRoster(true)
  G.Refresh()
end

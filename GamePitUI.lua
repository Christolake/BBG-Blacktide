local ADDON, BT = ...
-- ============================================================================
--  Game Pit in the Campfire: choose a game, open a table or join one, play.
--  Blacktide's look, not a casino's: a dark war table with the guild's crest
--  pressed into it, bone text, the guild's red for what matters.
-- ============================================================================
local G, UI, L = BT.GamePit, BT.UI, BT.L
local R = G.Rules
local win, chosen = nil, 1
local gameBtns = {}
local desc, lobby, lobbyEmpty, lobbyHead, tablePane, list
local head, sub, players, bigNum, bigLabel, lastLine, statusLine, cells, cellSel, strike
local primary, inviteBtn, leaveBtn, openBtn
local BONE, RED, DIM = { .89, .84, .76 }, { .85, .26, .25 }, { .59, .56, .60 }

local function gameName(key) return L["gp_game_" .. key] end
local function tag(name) return BT.PlayerTag(name, { noLevel = true }) end
local function money(copper) return BT.Bounty and BT.Bounty.Money and BT.Bounty.Money(copper) or (math.floor(copper / 10000) .. "g") end
local function text(parent, x, y, w, h, font, color, justify)
  local fs = UI.Text(parent, BT.Font(font or "GameFontHighlight"))
  fs:SetPoint("TOPLEFT", x, -y)
  fs:SetSize(w, h)
  fs:SetJustifyH(justify or "LEFT")
  fs:SetJustifyV("MIDDLE")
  if color then fs:SetTextColor(color[1], color[2], color[3]) end
  return fs
end
local function rect(parent, layer, x, y, w, h, r, g, b, a)
  local t = parent:CreateTexture(nil, layer)
  t:SetPoint("TOPLEFT", x, -y)
  t:SetSize(w, h)
  t:SetColorTexture(r, g, b, a or 1)
  return t
end

-- ---------------------------------------------------------------------------
--  What the table shows
-- ---------------------------------------------------------------------------
local function mark(t, p)
  if t.game == "ttt" then return p == t.players[1] and "|cffd8423fX|r" or "|cffe3d8c4O|r" end
  if t.game == "highlow" then
    local v = t.rolls and t.rolls[p]
    if v then return tostring(v) end
    return (t.wait and t.wait[p] and t.status == "play") and "…" or ""
  end
  return ""
end
local function turnOf(t)
  if t.status ~= "play" then return nil end
  if t.game == "highlow" then return nil end
  return t.players[t.turn]
end
local function myTurn(t)
  if not t or t.status ~= "play" then return false end
  if t.game == "highlow" then return R.RollRange(t, BT.me) ~= nil end
  return BT.IsMe(t.players[t.turn] or "")
end

local function resultText(t)
  if t.status ~= "done" then return nil end
  if not t.winner then return L.gp_draw end
  local line = BT.Lf("gp_won", tag(t.winner))
  if t.loser and (t.owed or 0) > 0 then line = line .. "  ·  " .. BT.Lf("gp_owes", tag(t.loser), money(t.owed), tag(t.winner)) end
  return line
end

local function refreshTable(t)
  head:SetText(gameName(t.game) .. "  ·  " .. BT.Lf("gp_host", tag(t.host)))
  sub:SetText((t.stake or 0) > 0 and BT.Lf("gp_stake", money(t.stake)) or L.gp_no_stake)
  local turn = turnOf(t)
  local rows = {}
  for i, p in ipairs(t.players) do
    rows[i] = ((p == turn) and "|cffd8423f>|r " or "   ") .. tag(p) .. "  " .. mark(t, p)
      .. ((t.status == "done" and p == t.winner) and "  |cffb89a62*|r" or "")
  end
  players:SetText(table.concat(rows, "\n"))
  local ttt = t.game == "ttt"
  for _, c in ipairs(cells) do c:SetShown(ttt) end
  strike:SetShown(false)
  bigNum:SetShown(not ttt); bigLabel:SetShown(not ttt)
  if ttt then
    local board = t.board or "---------"
    for i, c in ipairs(cells) do
      local m = board:sub(i, i)
      c.mark:SetText(m == "X" and "|cffd8423fX|r" or m == "O" and "|cffe3d8c4O|r" or "")
      c.sel:SetShown(i == cellSel and myTurn(t))
    end
    lastLine:SetText("")
  elseif t.status == "open" then
    bigNum:SetText(BT.Lf("gp_seats", #t.players, G.GAME[t.game].max))
    bigLabel:SetText(L.gp_waiting_start)
    lastLine:SetText("")
  else
    local max = t.max or 0
    bigNum:SetText(t.status == "play" and ("1 – " .. max) or (t.lastRoll and tostring(t.lastRoll.value) or ""))
    bigLabel:SetText(t.status == "play" and L.gp_next_roll or "")
    lastLine:SetText(t.lastRoll and BT.Lf("gp_rolled", tag(t.lastRoll.who), t.lastRoll.value) or (t.game == "highlow" and t.status == "play" and L.gp_everyone_rolls) or "")
  end
  local status
  if t.status == "open" then status = G.IsHost() and L.gp_start_when or L.gp_wait_host
  elseif t.status == "play" then
    if myTurn(t) then status = ttt and L.gp_your_move or L.gp_your_roll
    elseif turn then status = BT.Lf("gp_turn_of", tag(turn))
    else status = L.gp_wait_rolls end
  else status = resultText(t) end
  statusLine:SetText(status or "")
  -- the main button: start, roll, play again
  local label, on
  if t.status == "open" then label, on = L.gp_start, G.IsHost() and #t.players >= 2
  elseif t.status == "play" and not ttt then label, on = L.gp_roll, myTurn(t)
  elseif t.status == "done" then label, on = L.gp_again, G.IsHost()
  end
  primary:SetShown(label ~= nil)
  if label then primary:SetLabel(label); primary:SetAlpha(on and 1 or .45); primary.on = on end
  inviteBtn:SetShown(G.IsHost() and t.status == "open")
end

local function refresh()
  if not win or not win:IsVisible() then return end
  if BT.Main then BT.Main.UpdateHint() end
  local t = G.mine
  -- A joined table may be a different game from the last lobby selection.
  if t then
    for i, game in ipairs(G.GAMES) do if game.key == t.game then chosen = i; break end end
  end
  for i, b in ipairs(gameBtns) do
    b:SetActive(i == chosen)
    b:EnableMouse(not t)
    b.label:SetText(gameName(G.GAMES[i].key))
  end
  desc:SetText(L["gp_desc_" .. G.GAMES[chosen].key])
  lobby:SetShown(not t)
  tablePane:SetShown(t ~= nil)
  openBtn:SetShown(not t)
  if t then refreshTable(t) return end
  local rows = {}
  for _, a in ipairs(G.OpenTables()) do
    rows[#rows + 1] = { id = a.id, main = gameName(a.game) .. "  ·  " .. tag(a.host),
      crew = BT.Lf("gp_seats", a.n, a.max) .. "  ·  " .. ((a.stake or 0) > 0 and money(a.stake) or L.gp_no_stake),
      balance = L["gp_status_" .. a.status], open = a.status == "open" }
  end
  list:SetData(rows, true)
  lobbyEmpty:SetShown(#rows == 0)
end
G.OnChange(refresh)

-- ---------------------------------------------------------------------------
--  Actions
-- ---------------------------------------------------------------------------
local function openTable()
  if G.mine then return end
  local key = G.GAMES[chosen].key
  local items = { { text = L.gp_no_stake, onClick = function() G.Open(key, 0) end } }
  for _, gold in ipairs({ 1, 5, 10, 25, 50, 100 }) do
    items[#items + 1] = { text = BT.Lf("gp_stake", money(gold * 10000)), onClick = function() G.Open(key, gold * 10000) end }
  end
  items[#items + 1] = { text = L.cancel }
  UI.Menu(BT.Lf("gp_open_q", gameName(key)), items)
end
local function invite()
  local items = {}
  for name, m in pairs(BT.roster or {}) do
    if m.online and not BT.IsMe(name) and BT.HasAddon and BT.HasAddon(name) then
      items[#items + 1] = { text = BT.FullName(name, BT.ClassHex(m.class)), name = name, onClick = function() G.Invite(name) end }
    end
  end
  -- and the other guild of the Company, online on its shared roster
  for _, g in ipairs(BT.Crew and BT.Crew.SisterGuilds and BT.Crew.SisterGuilds() or {}) do
    for name, m in pairs(BT.Fleet and BT.Fleet.SisterMembers and BT.Fleet.SisterMembers(g) or {}) do
      if type(m) == "table" and m.online and not BT.IsMe(name) then
        items[#items + 1] = { text = BT.FullName(name, BT.ClassHex(m.class)) .. "  |cff978f9a" .. g .. "|r", name = name,
          onClick = function() G.Invite(name) end }
      end
    end
  end
  table.sort(items, function(a, b) return a.name < b.name end)
  while #items > 25 do table.remove(items) end
  if #items == 0 then BT.Print(L.gp_nobody) return end   -- (nobody of the Company online)
  items[#items + 1] = { text = L.cancel }
  UI.Menu(L.gp_invite_title, items)
end
local function primaryAction()
  local t = G.mine
  if not t or not primary.on then return end
  if t.status == "open" then G.Start()
  elseif t.status == "play" then G.Roll()
  elseif t.status == "done" then G.Again() end
end

-- ---------------------------------------------------------------------------
--  Campfire section
-- ---------------------------------------------------------------------------
local function build(c, width)
  win = c
  local rightW = width - 228
  win.refresh = refresh
  -- left: the three games and what each is
  for i, g in ipairs(G.GAMES) do
    local b = UI.Button(c, 200, 46, nil, function() chosen = i; refresh() end)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * 52)
    UI.WarStyle(b)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(30, 30); icon:SetPoint("LEFT", 10, 0); icon:SetTexture(g.icon)
    b.label:ClearAllPoints(); b.label:SetPoint("LEFT", 48, 0); b.label:SetPoint("RIGHT", -6, 0)
    b.label:SetJustifyH("LEFT")
    gameBtns[i] = b
  end
  desc = text(c, 4, 166, 196, 190, "GameFontHighlightSmall", DIM)
  desc:SetJustifyV("TOP")
  openBtn = UI.Button(c, 200, 34, "gp_open", openTable)
  openBtn:SetPoint("TOPLEFT", 0, -372)
  UI.WarStyle(openBtn)
  local divider = c:CreateTexture(nil, "BACKGROUND")
  divider:SetPoint("TOPLEFT", 214, 0); divider:SetSize(1, 408); divider:SetColorTexture(.52, .45, .4, .45)

  -- right, no table yet: the guild's open tables
  lobby = CreateFrame("Frame", nil, c)
  lobby:SetPoint("TOPLEFT", 228, 0); lobby:SetSize(rightW, 408)
  lobbyHead = text(lobby, 0, 0, rightW, 24, "GameFontNormal", nil)
  lobbyHead:SetText(L.gp_tables)
  list = UI.VList(lobby, { rows = 13, rowH = 29, width = rightW,
    cols = { { x = 8, w = rightW - 288 }, { x = rightW - 276, w = 170 }, { x = rightW - 102, w = 76, justify = "RIGHT" } } })
  list.frame:SetPoint("TOPLEFT", 0, -30)
  list.onClick = function(row) if row and row.open then G.Join(row.id) end end
  list.onActivate = list.onClick
  lobbyEmpty = text(lobby, 0, 120, rightW, 60, "GameFontHighlight", DIM, "CENTER")
  lobbyEmpty:SetText(L.gp_none)

  -- right, at a table: the war table
  tablePane = CreateFrame("Frame", nil, c)
  tablePane:SetPoint("TOPLEFT", 228, 0); tablePane:SetSize(rightW, 408)
  head = text(tablePane, 0, 0, rightW, 24, "GameFontNormalLarge")
  sub = text(tablePane, 0, 24, rightW, 18, "GameFontHighlightSmall", DIM)
  local felt = CreateFrame("Frame", nil, tablePane)
  felt:SetPoint("TOPLEFT", 0, -48); felt:SetSize(rightW, 270)
  rect(felt, "BACKGROUND", 0, 0, rightW, 270, .085, .07, .07, .96)                 -- dark oak
  rect(felt, "BORDER", 0, 0, rightW, 2, RED[1], RED[2], RED[3], .8)
  rect(felt, "BORDER", 0, 268, rightW, 2, RED[1], RED[2], RED[3], .8)
  rect(felt, "BORDER", 0, 0, 2, 270, .52, .40, .30, .6)
  rect(felt, "BORDER", rightW - 2, 0, 2, 270, .52, .40, .30, .6)
  local crest = felt:CreateTexture(nil, "BORDER", nil, 1)
  crest:SetTexture(BT.Config.crest); crest:SetSize(210, 210); crest:SetPoint("CENTER", 100, 0); crest:SetAlpha(.07)
  rect(felt, "ARTWORK", 200, 18, 1, 234, .52, .45, .40, .35)                  -- the seats | the game
  players = text(felt, 14, 16, 180, 238, "GameFontHighlight", BONE)
  players:SetJustifyV("TOP"); players:SetSpacing(6)
  bigNum = text(felt, 210, 70, rightW - 220, 60, "GameFontNormalHuge", BONE, "CENTER")
  bigLabel = text(felt, 210, 130, rightW - 220, 20, "GameFontHighlightSmall", DIM, "CENTER")
  lastLine = text(felt, 210, 190, rightW - 220, 40, "GameFontHighlight", BONE, "CENTER")
  -- tic-tac-toe: a carved 3x3 grid
  cells = {}
  local size, x0, y0 = 70, math.floor((rightW + 200 - 222) / 2), 24
  for i = 1, 9 do
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    local b = CreateFrame("Button", nil, felt)
    b:SetSize(size, size); b:SetPoint("TOPLEFT", x0 + col * (size + 6), -(y0 + row * (size + 6)))
    local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(.14, .11, .10, .9)
    b.sel = b:CreateTexture(nil, "BORDER"); b.sel:SetAllPoints(); b.sel:SetColorTexture(RED[1], RED[2], RED[3], .25)
    b.mark = b:CreateFontString(nil, "OVERLAY", BT.Font("GameFontNormalHuge")); b.mark:SetPoint("CENTER")
    b:SetScript("OnClick", function() cellSel = i; G.Cell(i) end)
    cells[i] = b
  end
  cellSel = 5
  strike = rect(felt, "OVERLAY", 0, 0, 1, 1, RED[1], RED[2], RED[3], .9)
  statusLine = text(tablePane, 0, 326, rightW, 26, "GameFontNormal", nil, "CENTER")
  primary = UI.Button(tablePane, 180, 34, "gp_roll", primaryAction)
  primary:SetPoint("TOPLEFT", 0, -366); UI.WarStyle(primary)
  inviteBtn = UI.Button(tablePane, 150, 34, "gp_invite", invite)
  inviteBtn:SetPoint("LEFT", primary, "RIGHT", 10, 0); UI.WarStyle(inviteBtn)
  leaveBtn = UI.Button(tablePane, 150, 34, "gp_leave", function() G.Leave() end)
  leaveBtn:SetPoint("TOPRIGHT", 0, -366); UI.WarStyle(leaveBtn)

  win.hintFn = function() return G.mine and L.gp_hint_table or L.gp_hint_lobby end
  win.onAction = function(action)
    local t = G.mine
    if action == "BACK" then
      if t then G.Leave() else BT.Roleplay.CloseEmbedded("games") end
      return
    end
    if not t then
      if action == "LEFT" or action == "RIGHT" then chosen = (chosen - 1 + (action == "RIGHT" and 1 or -1)) % #G.GAMES + 1; refresh()
      elseif action == "ALT" then openTable()
      else list:HandleAction(action) end
      return
    end
    if t.game == "ttt" and t.status == "play" and (action == "UP" or action == "DOWN" or action == "LEFT" or action == "RIGHT") then
      local col, row = (cellSel - 1) % 3, math.floor((cellSel - 1) / 3)
      if action == "LEFT" then col = (col + 2) % 3 elseif action == "RIGHT" then col = (col + 1) % 3
      elseif action == "UP" then row = (row + 2) % 3 else row = (row + 1) % 3 end
      cellSel = row * 3 + col + 1
      refresh()
    elseif action == "ACCEPT" then
      if t.game == "ttt" and t.status == "play" then G.Cell(cellSel) else primaryAction() end
    elseif action == "ALT" then primaryAction()
    elseif action == "ALT2" and inviteBtn:IsShown() then invite()
    end
  end
end

function G.OpenWindow()
  if not BT.db then return end
  local host, width = BT.Roleplay.Section("games", "gp_title")
  if not host then return end
  if not win then build(host, width) end
  BT.Roleplay.ShowEmbedded("games")
  G.Query()
  return win
end

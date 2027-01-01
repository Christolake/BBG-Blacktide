local ADDON, BT = ...
-- ============================================================================
--  Game Pit in the Campfire: choose a game, open a table or join one, play.
--  Blacktide's look, not a casino's: a dark war table with the guild's crest
--  pressed into it, bone text, the guild's red for what matters.
-- ============================================================================
local G, UI, L = BT.GamePit, BT.UI, BT.L
local Dice = BT.GamePitDice
local stage                       -- the dice show on the table (GamePitDice.lua)
local seen = {}                   -- the rolls already shown: { id, last, prevMax, hl = { player = value } }
local R = G.Rules
local win, chosen = nil, 1
local gameBtns = {}
local desc, lobby, lobbyEmpty, tablePane, list
local head, sub, players, bigNum, bigLabel, lastLine, statusLine, cells, cellSel, strike
local primary, inviteBtn, leaveBtn, openBtn, practiceBtn, logBox, logText, inboxBtn
-- Bluff: the cards on the table, my hand, the answers to a raise, the rules
local bluff, handSel, foldBtn, reraiseBtn, rulesBtn, rulesPane, rulesText = nil, 1, nil, nil, nil, nil, nil
-- the suits wear our role icons: Swords the DPS, Shields the Tank
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
local INK={swords={.55,.10,.08},shields={.16,.12,.30},cups={.06,.32,.15},coins={.48,.26,.035}}
local SUIT = { cups=MEDIA.."roles\\heal", coins=MEDIA.."roles\\hybrid", swords = MEDIA .. "roles\\dps", shields = MEDIA .. "roles\\tank" }
local BONE, RED, DIM = { .89, .84, .76 }, { .85, .26, .25 }, { .59, .56, .60 }

local function formatName(goal, game)
  if R.IsBluff(game) then return BT.Lf("bf_points_goal", goal or 15) end
  if (goal or 1) == 1 then return L.gp_single end
  if G.GAME[game] and G.GAME[game].max > 2 then return BT.Lf("gp_first",goal) end
  return BT.Lf("gp_target", goal, goal*2-1)
end
local function gameName(key) return L["gp_game_" .. key] end
-- at the table, a player is their character's name in their class colour
-- (no roleplay name or title); the practice bot is bone gold
local function classOf(name)
  local short = BT.Short and BT.Short(name) or name
  local r = BT.roster and (BT.roster[short] or BT.roster[name])
  if r and r.class then return r.class end
  if BT.IsMe(name) and UnitClass then return select(2, UnitClass("player")) end
  for _, g in ipairs(BT.Crew and BT.Crew.SisterGuilds and BT.Crew.SisterGuilds() or {}) do
    local list = BT.Fleet and BT.Fleet.SisterMembers and BT.Fleet.SisterMembers(g)
    local m = type(list) == "table" and (list[short] or list[name])
    if type(m) == "table" and m.class then return m.class end
  end
end
-- a player's colour {r,g,b}: their class; a rival of my class a darker shade
local function colourOf(name)
  local class = classOf(name)
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  if not c then return nil end
  local r, g, b = c.r, c.g, c.b
  if not BT.IsMe(name) and UnitClass and class == select(2, UnitClass("player")) then r, g, b = r * .62, g * .62, b * .62 end
  return { r, g, b, dark = not BT.IsMe(name) and class == (UnitClass and select(2, UnitClass("player"))) }
end
G.ColourOf = colourOf
local function tag(name)
  if not name then return "?" end
  local c = colourOf(name)
  local color = c and string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) or "|cffb89a62"
  return color .. (BT.Short and BT.Short(name) or name) .. "|r"
end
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
-- short sounds of the game's own: dice on the table, cards, a win, a loss
local function sfx(name, fallback)
  if not PlaySound or (BT.db and BT.db.gamePitSound == false) then return end
  pcall(PlaySound, SOUNDKIT and SOUNDKIT[name] or fallback, "SFX")
end
BT.GamePitSfx = sfx
G.Sfx = sfx
-- our own (development/gamepit_sounds.py): dice, a die breaking, bell tolls, a win
local function sound(name)
  if not PlaySoundFile or (BT.db and BT.db.gamePitSound == false) then return end
  pcall(PlaySoundFile, MEDIA .. "sounds\\" .. name .. ".ogg", "SFX")
end
BT.GamePitSound = sound
local veiled = {}
local lobbyFocus = "games"        -- the controller in the lobby: the games, or the open tables                 -- High / Low rolls whose dice are still in the air
local function mark(t, p)
  if t.game == "ttt" then return p == t.players[1] and "|cffd8423fX|r" or "|cffe3d8c4O|r" end
  if t.game == "highlow" then
    local v = t.rolls and t.rolls[p]
    if v and veiled[p] then return "…" end
    if v then return tostring(v) end
    return (t.wait and t.wait[p] and t.status == "play") and "…" or ""
  end
  return ""
end
local function diceInAir(t)
  return (t.game == "deathroll" or t.game == "highlow") and stage and Dice.Busy(stage)
end
local function turnOf(t)
  if t.status ~= "play" then return nil end
  if t.game == "highlow" then return nil end
  -- while the dice of a roll are in the air, the turn is still the roller's
  if diceInAir(t) and t.game == "deathroll" and t.lastRoll then return t.lastRoll.who end
  return t.players[t.turn]
end
local function myTurn(t)
  if not t or t.status ~= "play" then return false end
  if diceInAir(t) then return false end
  if t.game == "highlow" then return R.RollRange(t, BT.me) ~= nil end
  return BT.IsMe(t.players[t.turn] or "")
end

local function resultText(t)
  if t.status ~= "done" then return nil end
  if not t.winner then return L.gp_draw end
  local line = BT.Lf(t.complete and (t.goal or 1) > 1 and "gp_match_won" or "gp_won", tag(t.winner))
  if t.loser and (t.owed or 0) > 0 then line = line .. "  ·  " .. BT.Lf("gp_owes", tag(t.loser), money(t.owed), tag(t.winner)) end
  return line
end

-- the four best cards wear WoW's item qualities: the 1 of Swords legendary,
-- the 1 of Shields epic, the 7 of Swords rare, the 7 of Shields uncommon
local RARITY = { [1] = { 1, .50, 0, "LEGEND", "MYTH" }, [11] = { .64, .21, .93, "EPIC", "EPIC" },
  [7] = { 0, .44, .87, "SUPERIOR", "HERO" }, [17] = { .12, 1, 0, "RARE", "RARE" } }
-- a card: parchment, its number large, its suit's icon in the corner
local special={
  [1]={0,.8,1,"OMNI","OMNI"},[11]={.9,.8,.5,"APEX","APEX"},
  [7]=RARITY[1],[37]=RARITY[11],
}
local trio={0,.44,.87,"SUPERIOR","HERO"}
local pair={.12,1,0,"RARE","RARE"}
local function makeCard(parent, w, h, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  local edge = b:CreateTexture(nil, "BACKGROUND"); edge:SetAllPoints(); edge:SetColorTexture(.30, .22, .16, 1)
  local face = b:CreateTexture(nil, "BORDER"); face:SetPoint("TOPLEFT", 2, -2); face:SetPoint("BOTTOMRIGHT", -2, 2)
  face:SetColorTexture(.86, .80, .68, 1)
  b.face, b.edge = face, edge
  b.sel = b:CreateTexture(nil, "OVERLAY"); b.sel:SetPoint("TOPLEFT", -3, 3); b.sel:SetPoint("BOTTOMRIGHT", 3, -3)
  b.sel:SetColorTexture(RED[1], RED[2], RED[3], .35); b.sel:Hide()
  b.suit = b:CreateTexture(nil, "ARTWORK"); b.suit:SetSize(16, 16); b.suit:SetPoint("TOPLEFT", 4, -4)
  b.big = b:CreateTexture(nil, "ARTWORK"); b.big:SetSize(28, 28); b.big:SetPoint("BOTTOM", 0, 12)
  b.rank = b:CreateFontString(nil, "OVERLAY", BT.Font("GameFontNormalSmall")); b.rank:SetPoint("BOTTOM", 0, 3)
  do local file, _, flags = b.rank:GetFont(); if file then b.rank:SetFont(file, 8, "OUTLINE") end end
  b.rank:Hide()
  b.value = b:CreateFontString(nil, "ARTWORK", BT.Font("GameFontNormalHuge")); b.value:SetPoint("TOP", 0, -8)
  b.value:SetTextColor(.16, .09, .06)
  if onClick then b:SetScript("OnClick", onClick) end
  -- the rival's cards a yellower parchment; a card out of play much darker
  -- (v: 0 in play .. 1 out of play)
  function b:ApplyDim(v)
    local r, g, bl = .86, .80, .68
    if self.rival then r, g, bl = .95, .85, .55 end
    local k = 1 - .60 * v
    self.face:SetColorTexture(r * k, g * k, bl * k, 1)
    self.big:SetAlpha(1 - .65 * v); self.suit:SetAlpha(1 - .65 * v); self.value:SetAlpha(1 - .55 * v)
  end
  -- darkening waits a second after the round is decided, then fades in .6 s
  function b:SetDim(dim, instant)
    local goal = dim and 1 or 0
    if instant then
      self.dimNow, self.dimGoal = goal, goal
      self:SetScript("OnUpdate", nil); self:ApplyDim(goal)
      return
    end
    -- a card just put down shows bright first, even the one that closes a round
    if self.dimNow == nil then self.dimNow, self.dimGoal = 0, 0; self:ApplyDim(0) end
    if goal == self.dimGoal then return end
    self.dimGoal, self.dimFrom, self.dimAt = goal, self.dimNow, GetTime() + (goal == 1 and 1 or 0)
    self:SetScript("OnUpdate", function(s)
      local p = (GetTime() - s.dimAt) / .6
      if p < 0 then return end
      p = math.min(1, p)
      s.dimNow = s.dimFrom + (s.dimGoal - s.dimFrom) * p
      s:ApplyDim(s.dimNow)
      if p >= 1 then s:SetScript("OnUpdate", nil) end
    end)
  end
  function b:SetCard(c)
    if c ~= self.card then self.dimNow = nil; self:SetScript("OnUpdate", nil) end   -- (another card: its own shade, at once)
    self.card = c
    if not c then self:Hide() return end
    local game=G.mine and G.mine.game
    self.value:SetText(R.Face(c,game))
    self.value:SetTextColor(unpack(INK[R.CardSuit(c)]))
    self.suit:SetTexture(SUIT[R.CardSuit(c)])
    self.big:SetTexture(SUIT[R.CardSuit(c)])
    local q = RARITY[c]
    if game=="bluffhard" then
      q=special[c] or (R.CardValue(c)==3 and trio or R.CardValue(c)==2 and pair or nil)
    end
    if q then self.edge:SetColorTexture(q[1], q[2], q[3], 1) else self.edge:SetColorTexture(.30, .22, .16, 1) end
    -- its rank's word: the long one when it fits the card, else four letters
    if q then
      self.rank:SetText(q[4]); self.rank:SetTextColor(q[1], q[2], q[3])
      if (self.rank:GetStringWidth() or 0) > self:GetWidth() - 6 then self.rank:SetText(q[5]) end
    end
    self.rank:SetShown(q ~= nil)
    self:Show()
  end
  b:Hide()
  return b
end

-- a card face down: the guild's red, its crest pressed in
local refreshBluff
local function makeBack(parent, w, h)
  local b = CreateFrame("Frame", nil, parent)
  b:SetSize(w, h)
  local edge = b:CreateTexture(nil, "BACKGROUND"); edge:SetAllPoints(); edge:SetColorTexture(.30, .22, .16, 1)
  local face = b:CreateTexture(nil, "BORDER"); face:SetPoint("TOPLEFT", 2, -2); face:SetPoint("BOTTOMRIGHT", -2, 2)
  face:SetColorTexture(.36, .07, .07, 1)
  local line = b:CreateTexture(nil, "ARTWORK"); line:SetPoint("TOPLEFT", 5, -5); line:SetPoint("BOTTOMRIGHT", -5, 5)
  line:SetColorTexture(.89, .84, .76, .16)
  local inner = b:CreateTexture(nil, "ARTWORK", nil, 1); inner:SetPoint("TOPLEFT", 6, -6); inner:SetPoint("BOTTOMRIGHT", -6, 6)
  inner:SetColorTexture(.30, .05, .05, 1)
  local crest = b:CreateTexture(nil, "OVERLAY"); crest:SetSize(w - 10, w - 10); crest:SetPoint("CENTER")
  crest:SetTexture(BT.Config.crest); crest:SetAlpha(.55)
  b:Hide()
  return b
end

local DOT_COLOR = { won = { .35, .80, .45 }, lost = { .85, .26, .25 }, now = { 1, .82, .25 }, later = { .32, .29, .28 },
  draw = { .62, .58, .52 } }
local blinking, blinker = {}, nil
local function paintDot(tex, state)
  local c = DOT_COLOR[state] or DOT_COLOR.later
  tex:SetVertexColor(c[1], c[2], c[3])
  if state == "now" then
    blinking[tex] = true
    if not blinker then
      blinker = CreateFrame("Frame")
      blinker:SetScript("OnUpdate", function(self, dt)
        self.t = (self.t or 0) + dt
        local a = .35 + .65 * math.abs(math.sin(self.t * 3.2))
        for d in pairs(blinking) do if d:IsVisible() then d:SetAlpha(a) end end
      end)
    end
  else
    blinking[tex] = nil
    tex:SetAlpha(1)
  end
end
local function newDot(parent, size)
  local d = parent:CreateTexture(nil, "ARTWORK")
  d:SetTexture(MEDIA .. "games\\dot"); d:SetSize(size, size)
  return d
end
G.NewDot = newDot     -- (build reaches it through G: Lua 5.1 allows a function 60 upvalues)

local function bluffMine(t) return BT.IsMe(t.players[2] or "") and 2 or 1 end
local function stamp(t)
  local st = bluff.stamp
  local now = GetTime and GetTime() or 0
  local kind, who
  if t.pending then
    kind, who = "raise", t.players[t.pending.by]
    st.big:SetText((t.pending.env and L["bf_bid"..t.pending.env] or L.bf_raise):upper() .. "  ·  " .. t.pending.to)
    st.small:SetText(tag(who or "?"))
    st.bg:SetColorTexture(.42, .07, .07, .94)
  elseif (bluff.stampKind == "call" or bluff.stampKind == "fold") and now - (bluff.stampAt or 0) < 3 then
    kind = bluff.stampKind
    st.big:SetText((kind == "call" and L.bf_call or L.bf_fold):upper())
    st.small:SetText(bluff.stampText or "")
    if kind == "call" then st.bg:SetColorTexture(.12, .30, .20, .94) else st.bg:SetColorTexture(.22, .20, .22, .94) end
    if C_Timer then C_Timer.After(3.05, function() if bluff.frame:IsVisible() and G.mine and R.IsBluff(G.mine.game) then refreshBluff(G.mine) end end) end
  end
  st:SetShown(kind ~= nil)
  if kind and st.kind ~= kind .. (t.pending and t.pending.to or "") then
    st.kind = kind .. (t.pending and t.pending.to or "")
    st.t = 0
  end
  if not kind then st.kind = nil end
end
function refreshBluff(t)
  local me = bluffMine(t)
  local other = 3 - me
  bluff.frame:SetShown(true)
  stamp(t)
  bluff.worth:SetText(BT.Lf("bf_worth", t.worth or 1) .. "   ·   " .. BT.Lf("bf_hand_n", t.hand or 1))
  -- as in Truco, each player's cards of the hand stay face up in front of
  -- them, side by side, until the hand ends; then they all go back to the deck
  local history = t.history or {}
  local newHand = #history == 0 and not (t.cards and (t.cards[1] or t.cards[2]))
  if newHand and bluff.gatherHand ~= t.hand and t.status == "play" then
    bluff.gatherHand = t.hand
    local prev = t.prevHistory or {}
    local list = {}
    if (t.hand or 0) > 1 then
      for k, r in ipairs(prev) do
        for i = 1, 2 do
          local g = bluff.ghost[(k - 1) * 2 + i]
          g.rival = not BT.IsMe(t.players[i] or "")
          g:SetCard(r[i]); g:SetAlpha(1)
          -- the round that closed the hand was just played: bright, then it fades
          -- like the others (a second later) while the cards wait to be gathered
          if k == #prev then g.dimNow = nil; g:SetDim(true) else g:SetDim(true, true) end
          list[#list + 1] = { g = g, x = bluff.slotX(i, k, #prev), y = -32 }
        end
      end
      -- what was still in both hands goes back too, face down (mine turn over
      -- at once, with a flip's sound): 3 less the rounds played, each
      local left = math.max(0, 3 - #prev)
      for i = 1, left do
        list[#list + 1] = { g = bluff.ghostHand[i], x = bluff.handX(i), y = -156 }
        list[#list + 1] = { g = bluff.ghostBack[i], x = bluff.backX(i), y = -168 }
      end
      if left > 0 then sfx("IG_ABILITY_PAGE_TURN", 836) end
    end
    local hand = t.hands and t.hands[me] or {}
    for i = 1, 3 do bluff.dealFace[i].rival = false; bluff.dealFace[i]:SetCard(hand[i]); bluff.dealFace[i]:SetDim(false, true) end
    local gather = bluff.gather
    gather.list, gather.t = list, 0
    gather.hold = #list == 0 and 0 or ((t.lastHand and t.lastHand.how == "cards") and 1.8 or .4)
    gather.fly = #list == 0 and 0 or .45
    gather.dealt, gather.flipped = #hand, nil
    bluff.dealing = true
    gather:Show()
  end
  for i = 1, 2 do
    local list = {}
    for _, r in ipairs(history) do list[#list + 1] = { card = r[i], won = r[3] == i } end
    if t.cards and t.cards[i] then list[#list + 1] = { card = t.cards[i], now = true } end
    for k = 1, 3 do
      local c, e = bluff.played[i][k], list[k]
      if e then
        c:ClearAllPoints(); c:SetPoint("TOPLEFT", bluff.slotX(i, k, #list), -32)
        c:SetCard(e.card)
        c.rival = not BT.IsMe(t.players[i] or "")
        c:SetAlpha(1); c:SetDim(not e.now)                   -- a card of a round already decided: darker
        c.sel:Hide()
      else c:SetCard(nil) end
    end
    bluff.names[i]:SetText(tag(t.players[i] or "?"))
  end
  -- the three rounds of the hand, as dots: won green, lost red, the one in
  -- play blinking gold, still to come dim; two won take the hand
  local played = #(t.rounds or {})
  for i, d in ipairs(bluff.roundDots) do
    local r = t.rounds and t.rounds[i]
    paintDot(d, r==0 and "later" or r and (r == me and "won" or "lost") or ((i == played + 1 and t.status == "play") and "now" or "later"))
  end
  bluff.rounds:SetText(L.bf_rounds)
  local hand = t.hands and t.hands[me] or {}
  if handSel > #hand then handSel = math.max(1, #hand) end
  local mine = BT.IsMe(t.players[t.turn] or "") and t.status == "play"
  for i = 1, 3 do
    bluff.hand[i]:SetCard(hand[i])
    bluff.hand[i].sel:Hide()
  end
  local pad = BT.GamePad and BT.GamePad.UIActive and BT.GamePad.UIActive()
  local chosen = mine and not t.pending and pad and hand[handSel] and bluff.hand[handSel]
  bluff.pick:ClearAllPoints()
  if chosen then bluff.pick:SetPoint("TOP", chosen, "BOTTOM", 0, -2) end
  bluff.pick:SetShown(chosen and not bluff.dealing and true or false)
  for i = 1, 3 do
    local c = bluff.hand[i]
    c.picked = chosen == c or nil
    if c.lift then c.lift(c.hover or c.picked) end
  end
  if bluff.dealing then for i = 1, 3 do bluff.hand[i]:Hide() end end
  local left = t.otherCards or (t.hands and t.hands[other] and #t.hands[other]) or 0
  for i = 1, 3 do bluff.backs[i]:SetShown(i <= left and not bluff.dealing) end
  bluff.prevMine, bluff.prevOther = {}, left              -- (what goes back to the deck if a new hand comes)
  for i, c in ipairs(hand) do bluff.prevMine[i] = c end
  bluff.backsLabel:SetText(BT.Lf("bf_rival_hand", tag(t.players[other] or "?")))
end

-- new rolls on the table tumble in as dice; the first look at a table shows none
local function watchRolls(t)
  if not Dice.Busy(stage) and next(veiled) then veiled = {} end
  if t.game ~= "deathroll" and t.game ~= "highlow" then return end
  local fresh = seen.id ~= t.id or seen.round ~= t.round
  if fresh then seen = { id = t.id, round = t.round, hl = {} }; Dice.Clear(stage) end
  if t.status == "open" and Dice.Shown(stage) then Dice.Clear(stage) end    -- (a new game)
  if t.game == "deathroll" then
    local key = t.lastRoll and (t.lastRoll.who .. ":" .. t.lastRoll.value .. ":" .. (t.max or 0)) or nil
    if key and key ~= seen.last and not fresh then
      Dice.Roll(stage, { max = seen.prevMax or 1000, value = t.lastRoll.value, label = tag(t.lastRoll.who), mode = "deathroll",
        tint = colourOf(t.lastRoll.who) })
    end
    seen.last = key
    if t.status == "play" then seen.prevMax = t.max end
  else
    for _, p in ipairs(t.players) do
      local v = t.rolls and t.rolls[p]
      if v and seen.hl[p] ~= v and not fresh then
        veiled[p] = true
        Dice.Roll(stage, { max = t.max or 100, value = v, label = tag(p), mode = "highlow" })
      end
      seen.hl[p] = v
    end
  end
end

-- tic-tac-toe: the three in a row, struck through, drawn from end to end
local WIN = { { 1, 2, 3 }, { 4, 5, 6 }, { 7, 8, 9 }, { 1, 4, 7 }, { 2, 5, 8 }, { 3, 6, 9 }, { 1, 5, 9 }, { 3, 5, 7 } }
local strikeAnim
local function winningLine(board)
  for _, l in ipairs(WIN) do
    local a = board:sub(l[1], l[1])
    if a ~= "-" and a == board:sub(l[2], l[2]) and a == board:sub(l[3], l[3]) then return l end
  end
end
local function drawStrike(t)
  local line = strike
  if not line or not line.SetStartPoint then return end
  local l = t.game == "ttt" and t.status == "done" and t.winner and winningLine(t.board or "")
  if not l then line:Hide(); strikeAnim.key = nil; strikeAnim:Hide() return end
  local key = t.id .. (t.board or "")
  if strikeAnim.key == key then return end
  strikeAnim.key, strikeAnim.t, strikeAnim.l = key, 0, l
  strikeAnim:Show()
  if BT.GamePitSound then BT.GamePitSound("gather") end
end

local lastCell
local TURN_ARROW = "|TInterface\\ChatFrame\\ChatFrameExpandArrow:14:14|t"
local last = {}                   -- the table as last seen: what changed is what someone did
local eventLine, eventGlow, turnGlow
local function cardName(c) return BT.Lf("gp_card_"..R.CardSuit(c),R.Face(c,G.mine and G.mine.game)) end
local function snapshot(t)
  local s = { id = t.id, status = t.status, board = t.board, worth = t.worth, hand = t.hand,
    pending = t.pending and { by = t.pending.by, to = t.pending.to } or nil,
    cards = t.cards and { t.cards[1], t.cards[2] } or {}, rolls = {},
    lastRound = t.lastRound and table.concat(t.lastRound, ".") or nil,
    lastHand = t.lastHand and (t.hand or 0) .. ":" .. t.lastHand.winner .. ":" .. t.lastHand.points or nil,
    roll = t.lastRoll and (t.lastRoll.who .. ":" .. t.lastRoll.value .. ":" .. (t.max or 0)) or nil }
  for p, v in pairs(t.rolls or {}) do s.rolls[p] = v end
  s.game, s.round, s.nRounds = t.game, t.round, #(t.rounds or {})
  return s
end
-- one line: who did what, last
local function describe(t, o)
  if not o or o.id ~= t.id or o.game ~= t.game or t.status == "open" then return nil end
  local P = t.players
  if t.game == "ttt" and t.board and o.board and t.board ~= o.board then
    for i = 1, 9 do
      local m = t.board:sub(i, i)
      if m ~= o.board:sub(i, i) and m ~= "-" then return BT.Lf("gp_ev_mark", tag(m == "X" and P[1] or P[2] or "?"), m), i, "mark" end
    end
  elseif t.game == "deathroll" and t.lastRoll then
    local key = t.lastRoll.who .. ":" .. t.lastRoll.value .. ":" .. (t.max or 0)
    if key ~= o.roll then return BT.Lf("gp_rolled", tag(t.lastRoll.who), t.lastRoll.value) end
  elseif t.game == "highlow" then
    for _, p in ipairs(P) do
      local v = t.rolls and t.rolls[p]
      if v and o.rolls[p] ~= v then return BT.Lf("gp_rolled", tag(p), v) end
    end
    if t.reroll and next(o.rolls) then
      local tied = {}
      for p in pairs(t.wait or {}) do tied[#tied + 1] = tag(p) end
      table.sort(tied)
      return BT.Lf("gp_ev_tie", table.concat(tied, ", "))
    end
  elseif R.IsBluff(t.game) and t.score then
    local handKey = t.lastHand and (t.hand or 0) .. ":" .. t.lastHand.winner .. ":" .. t.lastHand.points or nil
    local roundKey = t.lastRound and table.concat(t.lastRound, ".") or nil
    -- a card that closed a round: the one that wasn't on the table before
    local played
    if roundKey and roundKey ~= o.lastRound and (o.cards[1] or o.cards[2]) then
      local i = o.cards[1] and 2 or 1
      played = BT.Lf("gp_ev_card", tag(P[i] or "?"), cardName(t.lastRound[i]))
        .. "  ·  " .. (t.lastRound[3]==0 and L.tr_draw or BT.Lf("gp_ev_round", tag(P[t.lastRound[3]] or "?")))
    end
    if handKey and handKey ~= o.lastHand then
      local w = t.lastHand.winner
      if t.lastHand.how == "fold" then
        return BT.Lf("gp_ev_fold", tag(P[3 - w] or "?"), tag(P[w] or "?"), t.lastHand.points), nil, "fold"
      end
      return (played and (played .. "  ·  ") or "") .. BT.Lf("gp_ev_hand", tag(P[w] or "?"), t.lastHand.points), nil, "card"
    end
    if played then return played, nil, "card" end
    if t.pending and t.pending.env and (not o.pending or t.pending.by~=o.pending.by) then
      return tag(P[t.pending.by]).." · "..L["bf_bid"..t.pending.env].." +"..t.pending.to,nil,"raise"
    end
    if t.pending and not o.pending then return BT.Lf("gp_ev_raise", tag(P[t.pending.by] or "?"), t.pending.to), nil, "raise" end
    if t.pending and o.pending and t.pending.by ~= o.pending.by then
      return BT.Lf("gp_ev_reraise", tag(P[t.pending.by] or "?"), t.pending.to), nil, "raise"
    end
    if o.pending and not t.pending and (t.worth or 1) > (o.worth or 1) then
      return BT.Lf("gp_ev_call", tag(P[3 - o.pending.by] or "?"), t.worth), nil, "call"
    end
    for i = 1, 2 do
      local c = t.cards and t.cards[i]
      if c and c ~= o.cards[i] then return BT.Lf("gp_ev_card", tag(P[i] or "?"), cardName(c)), nil, "card" end
    end
  end
end

local deferred                     -- a roll's line, waiting for its dice to land
local turnStart, turnKey, resultSound -- the turn's clock (seen here), and the end's sound, once
local handsPanel, standBtn
local ranks = {"A","2","3","4","5","6","7","8","9","10","J","Q","K"}
-- Dead Man's Hand's four suits are the four roles, each its own colour
local roles = {"tank","heal","dps","hybrid"}
local ROLE_INK = { tank = { .14, .22, .50 }, heal = { .10, .38, .16 }, dps = { .55, .10, .08 }, hybrid = { .42, .14, .48 } }
local function showHands(t)
  local mine = BT.IsMe(t.players[1]) and 1 or 2
  -- the shoe and the discards: how many, never which (no counting cards)
  local left = t.deck and #t.deck or t.deckCount or 0
  handsPanel.piles:SetText(BT.Lf("gp_draw_pile", left) .. "\n" .. BT.Lf("gp_discard_pile", t.discard or 0))
  for row = 1,2 do
    local seat = row == 2 and mine or 3-mine
    local hand, line = t.hands[seat], handsPanel[row]
    local hidden = row == 1 and t.status == "play"
    local count = hidden and 2 or #hand
    local gap = math.min(62, (handsPanel.width - 56) / math.max(1,count-1))
    line.name:SetText(tag(t.players[seat]) .. "   " .. (hidden and "?" or R.Total(hand)))
    line.back:SetShown(hidden)
    line.back:ClearAllPoints()
    line.back:SetPoint("TOP", handsPanel, gap/2, -line.y)
    for i,b in ipairs(line.cards) do
      local c = hand[i]
      b:SetShown(c ~= nil and (not hidden or i == 1))
      if b:IsShown() then
        b:ClearAllPoints()
        b:SetPoint("TOP", handsPanel, (i-(count+1)/2)*gap, -line.y)
        -- the same card as Bluff's: the rank up, the role's icon below and in the corner
        local role = roles[math.ceil(c/13)]
        local ink = ROLE_INK[role]
        b.rival = row == 1; b:SetDim(false)                -- (the rival's cards: parchment)
        b.value:SetText(ranks[(c-1)%13+1])
        b.value:SetTextColor(ink[1], ink[2], ink[3])
        b.big:SetTexture(MEDIA .. "roles\\" .. role)
        b.suit:SetTexture(MEDIA .. "roles\\" .. role)
        b.edge:SetColorTexture(.30, .22, .16, 1)
      end
    end
  end
end

local function resultAudio(t)
  if not t.winner or (BT.db and BT.db.gamePitSound == false) then return end
  local won = BT.IsMe(t.winner)
  local mine = won or (t.loser and BT.IsMe(t.loser)) or false
  if t.complete and (t.goal or 1) > 1 then
    -- the match (or a single game) is over: quest completed for the winner;
    -- the loser hears the other faction's battleground victory, or a failed quest
    if won then sfx("IG_QUEST_LIST_COMPLETE", 878) return end
    if not mine and #t.players > 2 then return end
    local horde = UnitFactionGroup and UnitFactionGroup("player") == "Horde"
    local ok, played = PlaySoundFile and pcall(PlaySoundFile, horde and 567408 or 567495, "SFX")
    if not (ok and played) then sfx("IG_QUEST_FAILED", 847) end
  elseif won then sfx("IG_PLAYER_INVITE", 880)                -- a game won: the message of the day's banner
  elseif mine or #t.players == 2 then sfx("IG_QUEST_FAILED", 847) end
end

local function refreshTable(t)
  watchRolls(t)
  -- what the other player (or I) just did, before the table moves on
  local o = last
  local event, cell, kind = describe(t, o)
  local rollGame = t.game == "deathroll" or t.game == "highlow"
  if o.id ~= t.id or o.game ~= t.game then G.log, G.seriesResults = {}, {} end
  G.log = G.log or {}
  if (t.round or 1) == 1 and t.status == "play" and o.round ~= t.round then G.seriesResults = {} end
  if t.status == "play" and o.round and t.round and o.round ~= t.round and ((t.goal or 1) > 1 or t.round > 1) then
    G.log[#G.log + 1] = "|cff978f9a—  " .. BT.Lf("gp_game_n", t.round) .. "  —|r"
  end
  deferred = deferred or {}
  if event and rollGame and Dice.Busy(stage) then deferred[#deferred + 1], event = event, nil end
  if not event and #deferred > 0 and not Dice.Busy(stage) then
    for i = 1, #deferred - 1 do G.log[#G.log + 1] = deferred[i] end
    event = deferred[#deferred]
    deferred = {}
  end
  if event then
    eventLine:SetText(event)
    G.log[#G.log + 1] = event
    eventGlow.t = 0; eventGlow:Show()
    lastCell = cell
  elseif o.id ~= t.id or o.game ~= t.game or t.status == "open" then
    eventLine:SetText(""); lastCell = nil; deferred = {}
  end
  if o.id ~= t.id or o.game ~= t.game then bluff.stampKind = nil end
  eventLine:SetShown(not (rollGame and Dice.Busy(stage)))
  if kind == "raise" or kind == "call" or kind == "fold" then
    bluff.stampKind, bluff.stampAt, bluff.stampText = kind, GetTime and GetTime() or 0, event
  end
  if R.IsBluff(t.game) and t.status == "play" and o.id == t.id and o.hand == t.hand
    and #(t.rounds or {}) > (o.nRounds or 0) and BT.IsMe(t.players[t.rounds[#t.rounds]] or "") then
    sfx("TELL_MESSAGE", 3081)                                -- (a round of the hand won)
  elseif R.IsBluff(t.game) and t.status == "play" and o.id == t.id and o.hand == t.hand
    and #(t.rounds or {}) > (o.nRounds or 0) then
    sfx(nil, 882)                                            -- (a round lost)
  end
  if R.IsBluff(t.game) and t.status == "play" and o.id == t.id and t.lastHand
    and o.lastHand ~= ((t.hand or 0) .. ":" .. t.lastHand.winner .. ":" .. t.lastHand.points) then
    local mine = BT.IsMe(t.players[t.lastHand.winner] or "")
    if mine then sfx("IG_PLAYER_INVITE", 880)
    else sfx(nil, 846) end                               -- (a hand lost: its points go to the rival)
  end
  if kind == "card" or kind == "fold" then sfx("IG_ABILITY_PAGE_TURN", 836)
  elseif kind == "raise" or kind == "call" then sfx("IG_CHAT_EMOTE_BUTTON", 1115)
  elseif kind == "mark" then sfx("IG_MAINMENU_OPTION_CHECKBOX_ON", 856) end
  -- the end: a short win or loss (after the dice, when there are dice)
  -- Tic-tac-toe: its line is drawn first, then the win is told
  local drawing = t.game == "ttt" and t.status == "done" and t.winner and strikeAnim.doneKey ~= (t.id .. (t.board or ""))
  if t.status ~= "done" then resultSound = nil
  elseif not resultSound and not (rollGame and Dice.Busy(stage)) and not drawing then
    resultSound = true
    local final = resultText(t)
    if final then G.log[#G.log + 1] = "|cffb89a62" .. final .. "|r" end
    G.seriesResults = G.seriesResults or {}
    G.seriesResults[#G.seriesResults + 1] = not t.winner and "draw" or (BT.IsMe(t.winner) and "won" or "lost")
    resultAudio(t)
  end
  -- the turn's clock: it starts again whenever the table moves on
  local key = t.status .. ":" .. tostring(t.turn) .. ":" .. (event and "e" or "") .. tostring(t.pending and t.pending.by)
  if event or key ~= turnKey or o.id ~= t.id then
    turnStart = (t.turnAt and BT.Now and G.IsHost()) and (GetTime() - math.max(0, BT.Now() - t.turnAt)) or GetTime()
  end
  turnKey = key:gsub(":e", ":")
  local wasMine = o.id == t.id and o.mine
  last = snapshot(t)
  last.mine = myTurn(t)
  if last.mine and not wasMine and t.status == "play" then
    -- my turn now: a glow under the line that says so
    turnGlow.t = 0; turnGlow:Show()
  end
  local rolling = Dice.Busy(stage)
  local dice = Dice.Shown(stage)          -- the last roll's dice still on the table
  head:SetText(gameName(t.game) .. "  ·  " .. (t.practice and L.gp_practice_head or BT.Lf("gp_host", tag(t.host))))
  -- the bar: the format and which game this is, a dot a game, the stake
  sub:SetText("")
  local goal = t.goal or 1
  local series = sub.series
  local isPoints = R.IsBluff(t.game)
  series.left:SetText(formatName(goal, t.game) .. ((not isPoints and (goal > 1 or (t.round or 1) > 1)) and ("  ·  " .. BT.Lf("gp_game_n", math.max(1, t.round or 1))) or ""))
  -- Bluff: a row of dots for each player, one a point (green mine, red theirs)
  local pts = series.points
  local x0 = series.left:GetStringWidth() + 14
  for row = 1, 2 do
    local seat = row == 1 and (BT.IsMe(t.players[2] or "") and 2 or 1) or (BT.IsMe(t.players[2] or "") and 1 or 2)
    local got = isPoints and t.score and t.score[seat] or 0
    for i = 1, 30 do
      local d = pts[row][i]
      d:SetShown(isPoints and i <= goal)
      if isPoints and i <= goal then
        d:ClearAllPoints(); d:SetPoint("LEFT", series.frame, "LEFT", x0 + (i - 1) * 9, row == 1 and 4 or -4)
        paintDot(d, i <= got and (row == 1 and "won" or "lost") or "later")
      end
    end
  end
  series.right:SetText((t.stake or 0) > 0 and BT.Lf("gp_stake", money(t.stake)) or L.gp_no_stake)
  local results = G.seriesResults or {}
  local slots = #t.players == 2 and (goal * 2 - 1) or math.max(goal, #results + 1)
  if goal == 1 then slots = 1 end
  if isPoints then slots = 0 end
  slots = math.min(#series.dots, slots)
  local x = series.left:GetStringWidth() + 14
  for i, d in ipairs(series.dots) do
    d:SetShown(i <= slots)
    if i <= slots then
      d:ClearAllPoints(); d:SetPoint("LEFT", series.frame, "LEFT", x + (i - 1) * 16, 0)
      local state = results[i]
      if not state then state = (i == #results + 1 and t.status == "play" and not (rolling and t.status == "done")) and "now" or "later" end
      paintDot(d, state)
    end
  end
  local turn = turnOf(t)
  local rows = {}
  for i, p in ipairs(t.players) do
    local score = (R.IsBluff(t.game) and t.score) and ("  |cffb89a62" .. (t.score[i] or 0) .. "|r|cff978f9a / " .. (t.goal or R.BLUFF_GOAL) .. "|r") or ""
    local turnTag = (p == turn) and ("  |cffd8423f" .. L.gp_turn_tag .. "|r") or ""
    rows[i] = ((p == turn) and (TURN_ARROW .. " ") or "     ") .. tag(p) .. "  " .. mark(t, p) .. score .. turnTag
      .. ((not rolling and t.status == "done" and p == t.winner) and "  |cffb89a62*|r" or "")
  end
  players:SetText(table.concat(rows, "\n"))
  local ttt = t.game == "ttt"
  local isBluff = R.IsBluff(t.game) and t.status ~= "open"
  for _, c in ipairs(cells) do c:SetShown(ttt) end
  drawStrike(t)
  bluff.frame:SetShown(false)
  bigNum:SetShown(not ttt and not isBluff and not dice); bigLabel:SetShown(not ttt and not isBluff and not dice)
  lastLine:SetShown(not rolling)
  local cards = t.game == "deadhand" and t.status ~= "open"
  handsPanel:SetShown(cards)
  if cards then
    bigNum:Hide(); bigLabel:Hide(); lastLine:Hide()
    showHands(t)
  elseif isBluff then
    refreshBluff(t)
    lastLine:SetText("")
  elseif ttt then
    local board = t.board or "---------"
    for i, c in ipairs(cells) do
      local m = board:sub(i, i)
      c.mark:SetText(m == "X" and "|cffd8423fX|r" or m == "O" and "|cffe3d8c4O|r" or "")
      c.sel:SetShown(i == cellSel and myTurn(t))
      c.last:SetShown(i == lastCell and t.status == "play")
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
    -- the dice show the roll: under them, what comes next
    if dice and t.game == "deathroll" then lastLine:SetText(t.status == "play" and (L.gp_next_roll .. ":  1 – " .. max) or "")
    elseif dice then lastLine:SetText("") end
  end
  local status
  if t.status == "open" then status = G.IsHost() and L.gp_start_when or L.gp_wait_host
  elseif t.status == "play" and R.IsBluff(t.game) then
    local raiser = t.pending and t.players[t.pending.by]
    if t.pending and t.pending.env then status=tag(raiser).." · "..L["bf_bid"..t.pending.env].." +"..t.pending.to
    elseif myTurn(t) and t.pending then status = BT.Lf("bf_raised", tag(raiser), t.pending.to)
    elseif myTurn(t) then status = L.bf_your_turn
    elseif t.pending then status = BT.Lf("bf_wait_answer", tag(t.players[t.turn] or "?"))
    else status = BT.Lf("gp_turn_of", tag(turn)) end
  elseif t.status == "play" then
    if myTurn(t) then status = (cards or ttt) and L.gp_your_move or L.gp_your_roll
    elseif turn then status = BT.Lf("gp_turn_of", tag(turn))
    else status = L.gp_wait_rolls end
  else status = resultText(t) end
  if (rolling or drawing) and t.status == "done" then status = "" end     -- (the dice, or the line, tell it first)
  if t.envResult and t.status=="play" and not t.pending then
    local who,n=t.envResult:match("^(%d)%.(%d+)$")
    status=L.bf_bid105.." · "..tag(t.players[tonumber(who)] or "?").." +"..n.."   "..(status or "")
  end
  statusLine:SetText(status or "")
  if myTurn(t) then statusLine:SetTextColor(1, .86, .35) else statusLine:SetTextColor(.80, .76, .70) end
  -- the main button: start, roll, play again
  local label, on
  if t.status == "open" then label, on = L.gp_start, G.IsHost() and #t.players >= 2
  elseif t.status == "play" and R.IsBluff(t.game) then
    -- Raise on my turn; Call when the other raised
    if t.pending then label, on = L.bf_call, myTurn(t)
    else label, on = L.bf_raise, myTurn(t) and (t.worth or 1) < 4 and (not t.raiseRight or BT.IsMe(t.players[t.raiseRight] or "")) end
  elseif cards and t.status == "play" then
    label, on = L.gp_hit, myTurn(t) and R.Total(t.hands[t.turn]) < 21
  elseif t.status == "play" and not ttt then label, on = L.gp_roll, myTurn(t)
  elseif t.status == "done" then label, on = t.complete and L.gp_again or L.gp_next, G.IsHost() and #t.players >= 2 and not rolling
  end
  primary:SetShown(label ~= nil and not ((rolling or drawing) and t.status == "done"))
  local key = (R.IsBluff(t.game) and t.status == "play") and "PAD3" or "PAD1"
  if primary.padKeyNow ~= key then primary.padKeyNow = key; primary:SetPadKey(key) end
  if t.game=="bluffhard" and t.status=="play" then
    label=t.pending and L.bf_accept or L["bf_bid"..math.min(4,t.worth+1)]
    if R.CanBid(t,bluffMine(t),107) then label=L.bf_bids end
    foldBtn:SetLabel(L.bf_decline)
    reraiseBtn:SetLabel(L["bf_bid"..math.min(4,t.worth+2)])
  elseif R.IsBluff(t.game) then
    foldBtn:SetLabel(L.bf_fold);reraiseBtn:SetLabel(L.bf_reraise)
  end
  if label then primary:SetLabel(label); primary:SetAlpha(on and 1 or .45); primary.on = on end
  inviteBtn:SetShown(G.IsHost() and t.status == "open")
  local answer = R.IsBluff(t.game) and t.status == "play" and t.pending and myTurn(t)
  standBtn:SetShown(cards and myTurn(t))
  foldBtn:SetShown(answer or false)
  reraiseBtn:SetShown(answer and not t.pending.env and t.pending.to < 4 or false)
end

local function refresh()
  if not win or not win:IsVisible() then return end
  if BT.Main then BT.Main.UpdateHint() end
  local t = G.mine
  -- A joined table may be a different game from the last lobby selection.
  if t then
    for i, game in ipairs(G.GAMES) do if game.key == t.game or game.key=="bluff" and t.game=="bluffhard" then chosen = i; break end end
  end
  if t then UI.PadClear(gameBtns[1])                     -- (at a table: no cursor on the games)
  elseif lobbyFocus ~= "tables" and gameBtns[chosen] then UI.PadPoint(gameBtns[chosen]) end
  for i, b in ipairs(gameBtns) do
    b:SetActive(i == chosen)
    b:EnableMouse(not t)
    b.label:SetText(gameName(G.GAMES[i].key))
  end
  desc:SetText(L["gp_desc_" .. G.GAMES[chosen].key])
  -- at a table, the game's log takes the description's place
  desc:SetShown(not t)
  local count = #G.PendingInvites()
  local extra = count > 0 and 34 or 0
  inboxBtn:SetShown(count > 0)
  inboxBtn:ClearAllPoints()
  inboxBtn:SetPoint("TOPLEFT", 0, t and -74 or -346)
  inboxBtn:SetLabel(L.gp_inbox .. " (" .. count .. ")")
  desc:SetHeight(372 - (#G.GAMES * 34 + 4) - extra)
  logBox:SetShown(t ~= nil)
  -- at a table: only its game stays in the column, Rules under it, and the
  -- log fills the rest down to the foot
  for i, b in ipairs(gameBtns) do
    b:ClearAllPoints()
    if t then
      b:SetShown(i == chosen); b:SetPoint("TOPLEFT", 0, 0)
    else
      b:Show(); b:SetPoint("TOPLEFT", 0, -(i - 1) * 34)
    end
  end
  rulesBtn:ClearAllPoints()
  if t then
    rulesBtn:SetPoint("TOPLEFT", 0, -42); rulesBtn:SetWidth(200)
    logBox:ClearAllPoints(); logBox:SetPoint("TOPLEFT", 0, -74 - extra); logBox:SetHeight(334 - extra)
    logBox.bg:SetHeight(334 - extra)
  else
    rulesBtn:SetPoint("TOPLEFT", 0, -380); rulesBtn:SetWidth(96)
  end
  rulesText:SetText(L["gp_rules_" .. G.GAMES[chosen].key] or L["gp_desc_" .. G.GAMES[chosen].key])
  rulesBtn:SetLabel(rulesPane:IsShown() and L.gp_rules_hide or L.gp_rules)
  if t then rulesPane:Hide() end
  lobby:SetShown(not t and not rulesPane:IsShown())
  tablePane:SetShown(t ~= nil)
  openBtn:SetShown(not t)
  practiceBtn:SetShown(not t)
  if t then
    refreshTable(t)
    local lines, from = {}, math.max(1, #(G.log or {}) - 199)
    for i = from, #(G.log or {}) do lines[#lines + 1] = G.log[i] end
    local file, _, flags = logText:GetFont()
    if file then logText:SetFont(file, 8, flags) end
    logText:SetText(#lines > 0 and table.concat(lines, "\n") or ("|cff978f9a" .. L.gp_log_empty .. "|r"))
    -- the box scrolls; it follows the newest line unless the wheel moved it up
    local h = (logText:GetStringHeight() or 0) + 4
    logBox.child:SetHeight(math.max(1, h))
    if logBox.atBottom ~= false then logBox.scroll:SetVerticalScroll(math.max(0, h - logBox.scroll:GetHeight())) end
    return
  end
  if Dice.Shown(stage) then Dice.Clear(stage) end
  seen, last, deferred = {}, {}, {}
  eventLine:SetText(""); bluff.stampKind = nil
  local rows = {}
  for _, a in ipairs(G.OpenTables()) do
    rows[#rows + 1] = { id = a.id, main = gameName(a.game) .. "  ·  " .. tag(a.host),
      crew = BT.Lf("gp_seats", a.n, a.max) .. "  ·  " .. ((a.stake or 0) > 0 and money(a.stake) or L.gp_no_stake) .. "  ·  " .. formatName(a.goal,a.game),
      balance = L["gp_status_" .. a.status], open = a.status == "open" and a.n < a.max }
  end
  list.showSel = lobbyFocus == "tables"
  list:SetData(rows, true)
  lobbyEmpty:SetShown(#rows == 0)
  if #rows == 0 and lobbyFocus == "tables" then lobbyFocus = "games"; if gameBtns[chosen] then UI.PadPoint(gameBtns[chosen]) end end
end
G.OnChange(refresh)

-- Use the same mouse and controller menu as the host. Leave an existing
-- dialog alone: the invitation is also available in the table list.
function G.ShowInvite(inv, text)
  if (BlacktideMenu and BlacktideMenu:IsShown()) or (InCombatLockdown and InCombatLockdown()) then return end
  local a = G.tables[inv.id]
  if not a then BT.Print(L.gp_join_failed) return end
  local current = G.mine
  text = text or BT.Lf("gp_invite_msg", tag(inv.host), gameName(inv.game))
  local stake = a.stake > 0 and BT.Lf("gp_stake", money(a.stake)) or L.gp_no_stake
  local items = {}
  if not current or current.status == "open" then
    items[1] = { text = current and L.gp_switch or L.gp_accept, onClick = function()
      if G.AnswerInvite(inv, true, current) then G.OpenWindow() else BT.Print(L.gp_join_failed) end
    end }
  else
    text = text .. "\n" .. L.gp_finish_first
  end
  items[#items + 1] = { text = L.join_decline, onClick = function() G.AnswerInvite(inv, false) end }
  items[#items + 1] = { text = L.gp_later }
  UI.Menu(text .. "\n" .. formatName(a.goal, a.game) .. "  ·  " .. stake, items)
end

function G.OpenInvites()
  local pending = G.PendingInvites()
  if #pending == 0 then return end
  if #pending == 1 then G.ShowInvite(pending[1]) return end
  local items = {}
  for _, inv in ipairs(pending) do
    items[#items + 1] = { text = tag(inv.host) .. "  ·  " .. gameName(inv.game),
      onClick = function() G.ShowInvite(inv) end }
  end
  items[#items + 1] = { text = L.cancel }
  UI.Menu(L.gp_inbox, items)
end

-- ---------------------------------------------------------------------------
--  Actions
-- ---------------------------------------------------------------------------
local function mode(fn)
  local key=G.GAMES[chosen].key
  if key~="bluff" then return fn(key) end
  UI.Menu(gameName(key),{
    {text=L.bf_normal,onClick=function() fn("bluff") end},
    {text=gameName("bluffhard"),onClick=function() fn("bluffhard") end},
    {text=L.gp_rules.." · "..gameName("bluffhard"),onClick=function()
      rulesPane:Show();refresh();rulesText:SetText(L.gp_rules_bluffhard)
    end},
    {text=L.cancel}})
end
local function stakes(key)
  local items = {}
  for _, copper in ipairs({ 0, 1000, 2500, 5000, 7500, 10000, 50000, 100000, 250000, 500000 }) do
    local label = copper == 0 and L.gp_no_stake or BT.Lf("gp_stake", money(copper))
    items[#items + 1] = { text = label, onClick = function()
      local formats = {}
      for _, goal in ipairs(R.IsBluff(key) and { 10, 15, 30 } or { 1, 2, 3, 4 }) do
        formats[#formats + 1] = { text = formatName(goal,key), onClick = function() G.Open(key, copper, goal) end }
      end
      formats[#formats + 1] = { text = L.cancel }
      UI.Menu(gameName(key) .. "  ·  " .. label, formats)
    end }
  end
  items[#items + 1] = { text = L.cancel }
  UI.Menu(BT.Lf("gp_open_q", gameName(key)), items)
end
-- practice: one game or a series, as at a real table
local function openTable() if not G.mine then mode(stakes) end end
local function practice(key)
  local items = {}
  for _, goal in ipairs(R.IsBluff(key) and { 10, 15, 30 } or { 1, 2, 3, 4 }) do
    items[#items + 1] = { text = formatName(goal, key), onClick = function() G.Practice(key, goal) end }
  end
  items[#items + 1] = { text = L.cancel }
  UI.Menu(L.gp_practice_head .. "  ·  " .. gameName(key), items)
end
local function invite()
  local items, seen = {}, {}
  local function add(name, class)
    if seen[name] or BT.IsMe(name) then return end
    seen[name] = true
    items[#items + 1] = { text = BT.FullName(name, BT.ClassHex(class)), name = name, onClick = function() G.Invite(name) end }
  end
  for name, m in pairs(BT.roster or {}) do
    if m.online and not BT.IsMe(name) and BT.HasAddon and BT.HasAddon(name) then
      add(name, m.class)
    end
  end
  -- and the other guild of the Company, online on its shared roster
  for _, g in ipairs(BT.Crew and BT.Crew.SisterGuilds and BT.Crew.SisterGuilds() or {}) do
    for name, m in pairs(BT.Fleet and BT.Fleet.SisterMembers and BT.Fleet.SisterMembers(g) or {}) do
      if type(m) == "table" and m.online and G.Member(name) then
        add(name, m.class)
      end
    end
  end
  for name in pairs(G.OnlinePeers()) do add(name, classOf(name)) end
  table.sort(items, function(a, b) return a.name < b.name end)
  if #items == 0 then BT.Print(L.gp_nobody) return end   -- (nobody of the Company online)
  items[#items + 1] = { text = L.cancel }
  UI.Menu(L.gp_invite_title, items)
end
function G.PracticeMenu() if not G.mine then mode(practice) end end
local function primaryAction()
  local t = G.mine
  if not t or not primary.on then return end
  if t.game == "deadhand" and t.status == "play" then G.DrawCard(false) return end
  if t.game=="bluffhard" and t.status=="play" then
    if not R.CanBid(t,t.turn,107) then G.Bluff(t.pending and R.CALL or R.RAISE);return end
    local items={}
    local turn,hand,pending=t.turn,t.hand,t.pending
    local function add(label,value)
      items[#items+1]={text=label,onClick=function()
        if G.mine==t and t.turn==turn and t.hand==hand and t.pending==pending then G.Bluff(value) end
      end}
    end
    if pending then add(L.bf_accept,R.CALL)
    else add(L["bf_bid"..(t.worth+1)],R.RAISE) end
    for value=105,107 do
      if R.CanBid(t,t.turn,value) then add(L["bf_bid"..value],value) end
    end
    items[#items+1]={text=L.cancel}
    UI.Menu(L.bf_bids,items)
    return
  end
  if R.IsBluff(t.game) and t.status == "play" then G.Bluff(t.pending and R.CALL or R.RAISE) return end
  if t.status == "open" then G.Start()
  elseif t.status == "play" then G.Roll()
  elseif t.status == "done" then G.Again() end
end

-- ---------------------------------------------------------------------------
--  Campfire section
-- ---------------------------------------------------------------------------
G.RefreshBluff = function(t) refreshBluff(t) end     -- (for the deal's end, inside build)

-- the controller in the lobby: up / down the games, right into the open
-- tables, left back; A opens a table (or joins the one chosen)
function G.LobbyAction(action)
  if action == "ALT" then openTable()
  elseif action == "ALT2" then rulesPane:Hide(); G.PracticeMenu()
  elseif lobbyFocus == "tables" then
    if action == "LEFT" then lobbyFocus = "games"; refresh()
    else list:HandleAction(action) end
  elseif action == "UP" or action == "DOWN" then
    chosen = math.max(1, math.min(#G.GAMES, chosen + (action == "DOWN" and 1 or -1))); refresh()
  elseif action == "RIGHT" and #(list.data or {}) > 0 then
    lobbyFocus = "tables"; list:Move(0); refresh()
  elseif action == "ACCEPT" then openTable() end
end

local function buildLobby(c, rightW)
  -- Open tables across the Company
  lobby = CreateFrame("Frame", nil, c)
  lobby:SetPoint("TOPLEFT", 228, 0); lobby:SetSize(rightW, 408)
  local lobbyHead = text(lobby, 0, 0, rightW, 24, "GameFontNormal", nil)
  lobbyHead:SetText(L.gp_tables)
  -- Open a table: over the open tables, where it belongs
  openBtn:SetParent(lobby); openBtn:ClearAllPoints()
  openBtn:SetPoint("TOPRIGHT", lobby, "TOPRIGHT", 0, 3); openBtn:SetHeight(28)
  list = UI.VList(lobby, { rows = 13, rowH = 29, width = rightW,
    cols = { { x = 8, w = rightW - 288 }, { x = rightW - 276, w = 170 }, { x = rightW - 102, w = 76, justify = "RIGHT" } } })
  list.frame:SetPoint("TOPLEFT", 0, -30)
  list.render = function(row, item)
    row.cols[1]:SetText(item.main)
    row.cols[2]:SetText(item.crew)
    row.cols[3]:SetText(item.balance)
    row.cols[3]:SetTextColor(unpack(item.open and BONE or DIM))
  end
  list.onClick = function(row) if row and row.open then G.Join(row.id) end end
  list.onActivate = list.onClick
  lobbyEmpty = text(lobby, 0, 120, rightW, 60, "GameFontHighlight", DIM, "CENTER")
  lobbyEmpty:SetText(L.gp_none)
end

local function build(c, width)
  win = c
  local rightW = width - 228
  win.refresh = refresh
  -- left: the three games and what each is
  for i, g in ipairs(G.GAMES) do
    local b = UI.Button(c, 200, 31, nil, function() chosen = i; refresh() end)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * 40)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24); icon:SetPoint("LEFT", 18, 0); icon:SetTexture(g.icon)   -- (inside the button's pointed ends)
    b.label:ClearAllPoints(); b.label:SetPoint("LEFT", 50, 0); b.label:SetPoint("RIGHT", -18, 0)
    b.label:SetJustifyH("LEFT")
    gameBtns[i] = b
  end
  local below = #G.GAMES * 34 + 4
  -- the game's description: the column down to Rules / Try it (Open a table sits over the tables)
  desc = text(c, 4, below, 196, 372 - below, "GameFontHighlightSmall", DIM)
  -- the log of the game being played: small, for reference, newest at the bottom
  logBox = CreateFrame("Frame", nil, c)
  logBox:SetPoint("TOPLEFT", 0, -below); logBox:SetSize(200, 330 - below)
  logBox.bg = rect(logBox, "BACKGROUND", 0, 0, 200, 330 - below, .085, .07, .07, .9)
  rect(logBox, "BORDER", 0, 0, 200, 1, .52, .45, .40, .5)
  local logHead = text(logBox, 6, 4, 188, 14, "GameFontNormalSmall", nil)
  logHead:SetText(L.gp_log)
  local scroll = CreateFrame("ScrollFrame", nil, logBox)
  scroll:SetPoint("TOPLEFT", 4, -20); scroll:SetPoint("BOTTOMRIGHT", -4, 4)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(190, 1)
  scroll:SetScrollChild(child)
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(self, delta)
    local most = math.max(0, child:GetHeight() - self:GetHeight())
    local y = math.max(0, math.min(most, self:GetVerticalScroll() - delta * 24))
    self:SetVerticalScroll(y)
    logBox.atBottom = y >= most - 2
  end)
  logBox.scroll, logBox.child, logBox.atBottom = scroll, child, true
  logText = child:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlightSmall"))
  logText:SetPoint("TOPLEFT", 2, 0); logText:SetWidth(186)
  logText:SetJustifyH("LEFT"); logText:SetJustifyV("TOP"); logText:SetSpacing(2)
  local file, _, flags = logText:GetFont()
  if file then logText:SetFont(file, 9, flags) end
  if logBox.SetClipsChildren then logBox:SetClipsChildren(true) end
  logBox:Hide()
  desc:SetJustifyV("TOP")
  -- the whole rules of the chosen game, in place of the open tables
  rulesBtn = UI.Button(c, 96, 26, "gp_rules", function() rulesPane:SetShown(not rulesPane:IsShown()); refresh() end)
  rulesBtn:SetPoint("TOPLEFT", 0, -380)
  inboxBtn = UI.Button(c, 200, 28, "gp_inbox", G.OpenInvites)
  inboxBtn:SetPadKey("PADRSTICK")
  inboxBtn:SetActive(true)
  inboxBtn:Hide()
  -- try the game alone, against the bot (nothing is sent)
  practiceBtn = UI.Button(c, 100, 26, "gp_practice", function() rulesPane:Hide(); G.PracticeMenu() end)
  practiceBtn:SetPadKey("PAD4")
  practiceBtn:SetPoint("TOPLEFT", 100, -380)
  openBtn = UI.Button(c, 200, 34, "gp_open", openTable)
  openBtn:SetPadKey("PAD3")
  openBtn:SetPoint("TOPLEFT", 0, -372)
  local divider = c:CreateTexture(nil, "BACKGROUND")
  divider:SetPoint("TOPLEFT", 214, 0); divider:SetSize(1, 408); divider:SetColorTexture(.52, .45, .4, .45)

  buildLobby(c, rightW)
  rulesPane = CreateFrame("Frame", nil, c)
  rulesPane:SetPoint("TOPLEFT", 228, 0); rulesPane:SetSize(rightW, 408)
  rect(rulesPane, "BACKGROUND", 0, 0, rightW, 408, .085, .07, .07, .96)
  rect(rulesPane, "BORDER", 0, 0, rightW, 2, RED[1], RED[2], RED[3], .8)
  rulesText = text(rulesPane, 16, 14, rightW - 32, 380, "GameFontHighlight", BONE)
  rulesText:SetJustifyV("TOP"); rulesText:SetSpacing(3)
  rulesPane:Hide()

  -- right, at a table: the war table
  tablePane = CreateFrame("Frame", nil, c)
  tablePane:SetPoint("TOPLEFT", 228, 0); tablePane:SetSize(rightW, 408)
  head = text(tablePane, 0, 0, rightW, 24, "GameFontNormalLarge")
  sub = text(tablePane, 0, 24, rightW, 18, "GameFontHighlightSmall", DIM)
  -- the series bar: across the whole table, over it
  do
    local f = CreateFrame("Frame", nil, tablePane)
    f:SetPoint("TOPLEFT", 0, -25); f:SetSize(rightW, 20)
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(.12, .09, .09, .85)
    local left = f:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlightSmall")); left:SetPoint("LEFT", 8, 0)
    local right = f:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlightSmall")); right:SetPoint("RIGHT", -8, 0)
    right:SetTextColor(.72, .60, .38)
    local dots = {}
    for i = 1, 9 do dots[i] = G.NewDot(f, 11) end
    local points = { {}, {} }
    for row = 1, 2 do for i = 1, 30 do points[row][i] = G.NewDot(f, 7) end end
    sub.series = { frame = f, left = left, right = right, dots = dots, points = points }
  end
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
  eventLine = text(felt, 14, 250, rightW - 28, 16, "GameFontNormal", nil, "CENTER")
  eventLine:SetDrawLayer("OVERLAY", 7)
  eventGlow = CreateFrame("Frame", nil, felt)
  eventGlow:SetPoint("TOPLEFT", 0, -244); eventGlow:SetSize(rightW, 26)
  eventGlow:SetFrameLevel(felt:GetFrameLevel() + 25)
  local eg = eventGlow:CreateTexture(nil, "BACKGROUND")
  eg:SetAllPoints(); eg:SetColorTexture(RED[1], RED[2], RED[3], .35)
  eventGlow:Hide()
  eventGlow:SetScript("OnUpdate", function(self, dt)
    self.t = self.t + dt
    eg:SetAlpha(math.max(0, .9 - self.t / 1.5))
    if self.t > 1.5 then self:Hide() end
  end)
  -- tic-tac-toe: a carved 3x3 grid
  cells = {}
  local size, x0, y0 = 70, math.floor((rightW + 200 - 222) / 2), 24
  for i = 1, 9 do
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    local b = CreateFrame("Button", nil, felt)
    b:SetSize(size, size); b:SetPoint("TOPLEFT", x0 + col * (size + 6), -(y0 + row * (size + 6)))
    local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(.14, .11, .10, .9)
    b.sel = b:CreateTexture(nil, "BORDER"); b.sel:SetAllPoints(); b.sel:SetColorTexture(RED[1], RED[2], RED[3], .25)
    b.last = b:CreateTexture(nil, "BORDER", nil, 1); b.last:SetAllPoints(); b.last:SetColorTexture(1, .82, .3, .16); b.last:Hide()
    b.mark = b:CreateFontString(nil, "OVERLAY", BT.Font("GameFontNormalHuge")); b.mark:SetPoint("CENTER")
    b:SetScript("OnClick", function() cellSel = i; G.Cell(i) end)
    cells[i] = b
  end
  cellSel = 5
  -- Bluff: the round on the table, the rounds so far, my hand
  bluff = { frame = CreateFrame("Frame", nil, felt), played = {}, names = {}, hand = {} }
  local bf, gx, gw = bluff.frame, 210, rightW - 220
  bf:SetPoint("TOPLEFT", 0, 0); bf:SetSize(rightW, 270)
  bluff.worth = text(bf, gx, 8, gw, 20, "GameFontNormal", nil, "CENTER")
  -- the stamp over the round: RAISE until it is answered, then CALL or FOLD
  local stp = CreateFrame("Frame", nil, bf)
  stp:SetSize(gw, 26); stp:SetPoint("TOPLEFT", gx, -4)
  stp:SetFrameLevel(bf:GetFrameLevel() + 30)
  stp.bg = stp:CreateTexture(nil, "BACKGROUND"); stp.bg:SetAllPoints()
  local edge = stp:CreateTexture(nil, "BORDER"); edge:SetPoint("TOPLEFT", 3, -3); edge:SetPoint("BOTTOMRIGHT", -3, 3)
  edge:SetColorTexture(.89, .84, .76, .12)
  stp.big = stp:CreateFontString(nil, "OVERLAY", BT.Font("GameFontNormalLarge")); stp.big:SetPoint("LEFT", 10, 0)
  stp.big:SetTextColor(.95, .90, .80)
  stp.small = stp:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlightSmall"))
  stp.small:SetPoint("LEFT", stp.big, "RIGHT", 12, 0); stp.small:SetPoint("RIGHT", -8, 0)
  stp.small:SetJustifyH("LEFT"); stp.small:SetWordWrap(false)
  stp:Hide()
  stp:SetScript("OnUpdate", function(self, dt)
    -- it comes in with a flash
    self.t = (self.t or 0) + dt
    local p = math.min(1, self.t / .3)
    self:SetAlpha(.3 + .7 * p)
  end)
  bluff.stamp = stp
  -- where a player's k-th card of the hand sits: the newest nearest the middle,
  -- the older ones fanned outwards (the first player to the left, the second right)
  bluff.slotX = function(i, k, n)
    -- side by side, never on top of each other, in the order played, left to
    -- right: the first player's newest nearest the middle, the second's first
    if i == 1 then return gx + gw / 2 - 70 - (n - k) * 60 end
    return gx + gw / 2 + 14 + (k - 1) * 60
  end
  for i = 1, 2 do
    local x = gx + gw / 2 + (i == 1 and -70 or 14)
    bluff.played[i] = {}
    for k = 1, 3 do
      local c = makeCard(bf, 56, 78)
      c:SetFrameLevel(bf:GetFrameLevel() + 2 + k)
      c:EnableMouse(false)
      bluff.played[i][k] = c
    end
    bluff.names[i] = text(bf, x - 20, 112, 96, 14, "GameFontHighlightSmall", DIM, "CENTER")
  end
  bluff.rounds = text(bf, gx + gw / 2 - 90, 132, 80, 14, "GameFontHighlightSmall", DIM, "RIGHT")
  -- the deck, at the side of the round; the last cards of a hand fly back to it
  bluff.deck = {}
  for k = 1, 3 do
    local d = makeBack(bf, 40, 56)
    d:SetPoint("TOPLEFT", gx + 6 + (k - 1) * 2, -34 - (k - 1) * 2); d:Show()
    bluff.deck[k] = d
  end
  bluff.deckLabel = text(bf, gx, 96, 56, 12, "GameFontHighlightSmall", DIM, "CENTER")
  bluff.deckLabel:SetText(L.bf_deck)
  -- the controller's pick in my hand: a yellow arrow under the card, bobbing
  bluff.pick = CreateFrame("Frame", nil, bf)
  bluff.pick:SetSize(44, 28); bluff.pick:SetFrameLevel(bf:GetFrameLevel() + 30)
  do
    local a = bluff.pick:CreateTexture(nil, "OVERLAY")
    if not pcall(a.SetAtlas, a, UI.CursorAtlas()) then a:SetColorTexture(1, .82, .2, 1) end
    local c = _G.GAMEPAD_SMARTNAV_CURSOR_COLOR
    if c and c.GetRGBA then a:SetVertexColor(c:GetRGBA()) end
    a:SetSize(28, 44)
    if a.SetRotation then pcall(a.SetRotation, a, math.pi / 2) end      -- (it points right: turned to point up)
    bluff.pick:SetScript("OnUpdate", function(self)
      a:ClearAllPoints(); a:SetPoint("CENTER", 0, 3 * math.sin(GetTime() * 5))
    end)
  end
  bluff.pick:Hide()
  bluff.ghost = {}
  for i = 1, 6 do
    bluff.ghost[i] = makeCard(bf, 56, 78)
    bluff.ghost[i]:SetFrameLevel(bf:GetFrameLevel() + 20)
    bluff.ghost[i]:EnableMouse(false)
  end
  bluff.handX = function(i) return gx + gw / 2 - 98 + (i - 1) * 70 end
  bluff.backX = function(i) return 14 + (i - 1) * 40 end
  bluff.ghostHand, bluff.ghostBack, bluff.dealBack, bluff.dealFace = {}, {}, {}, {}
  for i = 1, 3 do
    bluff.ghostHand[i] = makeBack(bf, 56, 78)
    bluff.ghostBack[i] = makeBack(bf, 44, 62)
    bluff.dealFace[i] = makeCard(bf, 56, 78); bluff.dealFace[i]:EnableMouse(false)
  end
  for k = 1, 6 do bluff.dealBack[k] = makeBack(bf, 44, 62) end
  for _, f in ipairs({ bluff.ghostHand, bluff.ghostBack, bluff.dealFace, bluff.dealBack }) do
    for _, x in ipairs(f) do x:SetFrameLevel(bf:GetFrameLevel() + 20); x:Hide() end
  end
  bluff.gather = CreateFrame("Frame", nil, bf)
  bluff.gather:Hide()
  bluff.gather:SetScript("OnUpdate", function(self, dt)
    self.t = self.t + dt
    local t, hold, fly = self.t, self.hold or 0, self.fly or 0
    local deckX, deckY = gx + 6, -34
    -- 1. back to the deck
    local p = fly > 0 and math.max(0, math.min(1, (t - hold) / fly)) or 1
    p = p * p
    for _, e in ipairs(self.list or {}) do
      local g = e.g
      g:ClearAllPoints(); g:SetPoint("TOPLEFT", e.x + (deckX - e.x) * p, e.y + (deckY - e.y) * p)
      g:SetScale(1 - .25 * p); g:SetAlpha(1 - p * .9)
      g:SetShown(p < 1)
    end
    -- 2. three to each, one at a time (the rival's, then mine)
    local d0 = hold + fly + (fly > 0 and .15 or 0)
    for k = 1, 6 do
      local f = bluff.dealBack[k]
      local mine = k % 2 == 0
      local slot = math.ceil(k / 2)
      local q = math.max(0, math.min(1, (t - d0 - (k - 1) * .09) / .3))
      local toX, toY = mine and bluff.handX(slot) or bluff.backX(slot), mine and -156 or -168
      local w, h = mine and 56 or 44, mine and 78 or 62
      local flipStart = d0 + 6 * .09 + .3 + .15
      local turning = mine and t >= flipStart
      if q > 0 and not turning and (mine and slot <= (self.dealt or 3) or not mine) then
        q = 1 - (1 - q) ^ 2
        f:ClearAllPoints(); f:SetPoint("TOPLEFT", deckX + (toX - deckX) * q, deckY + (toY - deckY) * q)
        f:SetSize(40 + (w - 40) * q, 56 + (h - 56) * q); f:Show()
      else f:Hide() end
      -- 3. mine turn over, all three at once, with the flip's sound
      if mine and slot <= (self.dealt or 3) then
        local face = bluff.dealFace[slot]
        if t >= flipStart then
          face:ClearAllPoints(); face:SetPoint("TOPLEFT", toX, toY); face:Show()
          f:Hide()
          if not self.flipped then self.flipped = true; G.Sfx("IG_ABILITY_PAGE_TURN", 836) end
        else face:Hide() end
      end
    end
    if t >= d0 + 6 * .09 + .3 + .15 + .5 then
      for _, set in ipairs({ bluff.ghost, bluff.ghostHand, bluff.ghostBack, bluff.dealBack, bluff.dealFace }) do
        for _, x in ipairs(set) do x:Hide(); x:SetScale(1) end
      end
      for i = 1, 3 do bluff.dealFace[i]:SetWidth(56) end
      bluff.dealing = false
      self:Hide()
      if G.mine and R.IsBluff(G.mine.game) and G.RefreshBluff then G.RefreshBluff(G.mine) end
    end
  end)
  -- the three rounds of the hand: three dots
  bluff.roundDots = {}
  for i = 1, 3 do
    local d = G.NewDot(bf, 12)
    d:SetPoint("TOPLEFT", gx + gw / 2 - 4 + (i - 1) * 18, -133)
    bluff.roundDots[i] = d
  end
  bluff.lifter = CreateFrame("Frame", nil, bf)
  bluff.lifter:SetScript("OnUpdate", function(self, dt)
    local moving = false
    for _, c in ipairs(bluff.hand) do
      if c.liftY and c.liftY ~= c.liftGoal then
        local d = c.liftGoal - c.liftY
        c.liftY = math.abs(d) < .2 and c.liftGoal or c.liftY + d * math.min(1, dt * 14)
        c:ClearAllPoints(); c:SetPoint("TOPLEFT", c.liftX, c.liftY)
        moving = true
      end
    end
    if not moving then self:Hide() end
  end)
  for i = 1, 3 do
    bluff.hand[i] = makeCard(bf, 56, 78, function() handSel = i; local c = bluff.hand[i].card; if c then G.Bluff(c) end end)
    bluff.hand[i]:SetPoint("TOPLEFT", gx + gw / 2 - 98 + (i - 1) * 70, -156)
    local card, x = bluff.hand[i], gx + gw / 2 - 98 + (i - 1) * 70
    -- it rises and settles smoothly (bluff.lifter moves it toward liftGoal)
    card.liftX, card.liftY, card.liftGoal = x, -156, -156
    card.lift = function(up) card.liftGoal = up and -150 or -156; bluff.lifter:Show() end
    card:SetScript("OnEnter", function() card.hover = true; card.lift(true) end)
    card:SetScript("OnLeave", function() card.hover = nil; card.lift(card.picked) end)
  end
  -- the rival's hand, face down, under the seats
  bluff.backsLabel = text(bf, 14, 150, 180, 14, "GameFontHighlightSmall", DIM)
  bluff.backs = {}
  for i = 1, 3 do
    bluff.backs[i] = makeBack(bf, 44, 62)
    bluff.backs[i]:SetPoint("TOPLEFT", 14 + (i - 1) * 40, -168)
  end
  bf:Hide()
  -- the line through the winning three (a drawn line where the client has them)
  local over = CreateFrame("Frame", nil, felt)         -- above the cells
  over:SetAllPoints(felt); over:SetFrameLevel(felt:GetFrameLevel() + 10)
  strike = over.CreateLine and over:CreateLine(nil, "OVERLAY") or rect(over, "OVERLAY", 0, 0, 1, 1, RED[1], RED[2], RED[3], .9)
  if strike.SetStartPoint then
    strike:SetThickness(7); strike:SetColorTexture(1, .80, .28, .95)
  end
  strike:Hide()
  strikeAnim = CreateFrame("Frame", nil, felt)
  strikeAnim:Hide()
  strikeAnim:SetScript("OnUpdate", function(self, dt)
    self.t = self.t + dt
    local p = math.min(1, self.t / 1.3)
    p = p < .5 and 2 * p * p or 1 - (-2 * p + 2) ^ 2 / 2
    local a, c = cells[self.l[1]], cells[self.l[3]]
    -- from a little before the first cell to a little past the last
    local ax, ay = a:GetCenter()
    local cx, cy = c:GetCenter()
    if not ax or not cx then return end
    local dx, dy = cx - ax, cy - ay
    local len = math.sqrt(dx * dx + dy * dy)
    local ux, uy = dx / len, dy / len
    local over = 26
    strike:SetStartPoint("CENTER", a, -ux * over, -uy * over)
    strike:SetEndPoint("CENTER", a, -ux * over + (dx + 2 * ux * over) * p, -uy * over + (dy + 2 * uy * over) * p)
    strike:Show()
    if p >= 1 then
      self:Hide()
      self.doneKey = self.key          -- now the win is told (refreshTable waits for it)
      refresh()
    end
  end)
  handsPanel = CreateFrame("Frame", nil, felt)
  handsPanel:SetPoint("TOPLEFT", 210, 0)
  handsPanel.width = rightW - 220
  handsPanel:SetSize(handsPanel.width, 250)
  for row = 1,2 do
    local y = 30 + (row-1)*122
    local line = { y=y, cards={}, back=makeBack(handsPanel,54,76) }
    handsPanel[row] = line
    line.name = text(handsPanel,0,y-24,handsPanel.width,20,"GameFontHighlight",BONE,"CENTER")
    for i = 1,12 do
      local b = makeCard(handsPanel,54,76)
      b:EnableMouse(false)
      b:SetFrameLevel(handsPanel:GetFrameLevel()+i)
      line.cards[i] = b
    end
  end
  handsPanel.piles = text(handsPanel, handsPanel.width - 96, 104, 96, 40, "GameFontHighlightSmall", DIM, "RIGHT")
  handsPanel:Hide()
  stage = Dice.Stage(felt, rightW - 220, 250)
  stage.frame:SetPoint("TOPLEFT", 210, -10)
  stage.onDone = refresh
  -- my turn: a warm glow behind the status line that breathes for a while
  turnGlow = CreateFrame("Frame", nil, tablePane)
  turnGlow:SetPoint("TOPLEFT", 0, -322); turnGlow:SetSize(rightW, 34)
  local tg = turnGlow:CreateTexture(nil, "BACKGROUND")
  tg:SetAllPoints(); tg:SetTexture(MEDIA .. "fx\\glow"); tg:SetBlendMode("ADD"); tg:SetVertexColor(1, .7, .25)
  turnGlow:Hide()
  turnGlow:SetScript("OnUpdate", function(self, dt)
    self.t = self.t + dt
    tg:SetAlpha(.55 * (.5 + .5 * math.cos(self.t * 5)) * math.max(0, 1 - self.t / 4))
    if self.t > 4 then self:Hide() end
  end)
  statusLine = text(tablePane, 0, 326, rightW, 26, "GameFontNormalLarge", nil, "CENTER")
  -- the time left in the turn: a bar that runs out, and the seconds; red at the end
  local clock = CreateFrame("Frame", nil, tablePane)
  clock:SetPoint("TOPLEFT", 0, -354); clock:SetSize(rightW, 4)
  local clockBg = clock:CreateTexture(nil, "BACKGROUND"); clockBg:SetAllPoints(); clockBg:SetColorTexture(.2, .16, .15, .8)
  local clockBar = clock:CreateTexture(nil, "ARTWORK"); clockBar:SetPoint("TOPLEFT"); clockBar:SetHeight(4)
  local clockText = tablePane:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlight"))
  clockText:SetPoint("TOPRIGHT", tablePane, "TOPRIGHT", -4, -330)
  clock:SetScript("OnUpdate", function(self)
    local t = G.mine
    local ticking = t and t.status == "play" and turnStart and (t.game == "highlow" or t.players[t.turn])
    if not ticking or (Dice.Busy(stage) and not R.IsBluff(t.game) and t.game ~= "ttt") then
      clockBar:Hide(); clockText:SetText(""); return
    end
    local left = math.max(0, (R.TURN_TIME or 90) - (GetTime() - turnStart))
    local f = left / (R.TURN_TIME or 90)
    clockBar:Show(); clockBar:SetWidth(math.max(1, rightW * f))
    if left <= 15 then clockBar:SetColorTexture(RED[1], RED[2], RED[3], 1); clockText:SetTextColor(RED[1], RED[2], RED[3])
    else clockBar:SetColorTexture(.72, .60, .38, .9); clockText:SetTextColor(.8, .76, .7) end
    clockText:SetText(string.format("%d:%02d", math.floor(left / 60), math.floor(left % 60)))
  end)
  primary = UI.Button(tablePane, 180, 34, "gp_roll", primaryAction)
  primary:SetPoint("TOPLEFT", 0, -366)
  inviteBtn = UI.Button(tablePane, 150, 34, "gp_invite", invite)
  inviteBtn:SetPadKey("PAD4")
  inviteBtn:SetPoint("LEFT", primary, "RIGHT", 10, 0)
  standBtn = UI.Button(tablePane,150,34,"gp_stand",function() G.DrawCard(true) end)
  standBtn:SetPadKey("PAD3")
  standBtn:SetPoint("LEFT", primary, "RIGHT", 10, 0); standBtn:Hide()
  foldBtn = UI.Button(tablePane, 120, 34, "bf_fold", function() G.Bluff(R.FOLD) end)
  foldBtn:SetPadKey("PAD4")
  foldBtn:SetPoint("LEFT", primary, "RIGHT", 10, 0); foldBtn:Hide()
  reraiseBtn = UI.Button(tablePane, 140, 34, "bf_reraise", function() G.Bluff(R.RERAISE) end)
  reraiseBtn:SetPadKey("PADDUP")
  reraiseBtn:SetPoint("LEFT", foldBtn, "RIGHT", 10, 0); reraiseBtn:Hide()
  leaveBtn = UI.Button(tablePane, 150, 34, "gp_leave", function() G.Leave() end)
  leaveBtn:SetPadKey("PAD2")
  leaveBtn:SetPoint("TOPRIGHT", 0, -366)

  win.hintFn = function()
    local t = G.mine
    if t and t.game == "deadhand" and t.status == "play" then return L.gp_dead_hint end
    if t and R.IsBluff(t.game) and t.status == "play" then return L.bf_hint end
    return t and L.gp_hint_table or L.gp_hint_lobby
  end
  win.onAction = function(action)
    local t = G.mine
    if action == "MENU" and inboxBtn:IsShown() then G.OpenInvites() return end
    if action == "BACK" then
      if t then G.Leave() else BT.Roleplay.CloseEmbedded("games") end
      return
    end
    if not t then G.LobbyAction(action) return end
    if t.game == "deadhand" and t.status == "play" then
      if action == "ACCEPT" then primaryAction()
      elseif action == "ALT" then G.DrawCard(true) end
      return
    end
    if R.IsBluff(t.game) and t.status == "play" then
      -- left / right: a card; A: play it; X: Raise or Call; Y: Fold; menu: Re-raise
      local hand = t.hands and t.hands[bluffMine(t)] or {}
      if action == "LEFT" or action == "RIGHT" then
        if #hand > 0 then handSel = math.max(1, math.min(#hand, handSel + (action == "RIGHT" and 1 or -1))) end
        refresh()
      elseif action == "ACCEPT" then if hand[handSel] and not t.pending then G.Bluff(hand[handSel]) end
      elseif action == "ALT" then primaryAction()
      elseif action == "ALT2" and foldBtn:IsShown() then G.Bluff(R.FOLD)
      elseif action == "UP" and reraiseBtn:IsShown() then G.Bluff(R.RERAISE) end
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

function G.IsVisible() return win and win:IsVisible() end
function G.OpenWindow()
  if not BT.db then return end
  local host, width = BT.Roleplay.Section("games", "gp_title")
  if not host then return end
  if not win then build(host, width) end
  BT.Roleplay.ShowEmbedded("games")
  G.Query()
  return win
end

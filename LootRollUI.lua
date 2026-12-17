local ADDON, BT = ...

-- ============================================================================
--  Loot Roll windows (LootRoll.lua does the work)
--    * the roll window: every group member - Need / Greed / Pass, then Roll
--    * the master loot window: the master looter - items of the loot window,
--      the live ranking and one button for the next step
--  Everything shown comes from the game (item data, unit names) or from
--  LootRoll's own state; nothing a player sent is shown unchecked.
-- ============================================================================
local LR, UI = BT.LootRoll, BT.UI
local L = BT.L
local W = {}
BT.LootRollUI = W

local function refused(why, detail)
  local key = "loot_roll_err_" .. tostring(why or "")
  local text = L[key]
  if text == key then BT.Print(L.loot_roll_err_state) return end
  BT.Print(detail and BT.Lf(key, detail) or text)
end
local function act(fn, ...)
  local ok, why, detail = fn(...)
  if not ok then refused(why, detail) end
  return ok
end

-- ---------------------------------------------------------------------------
--  The example (Spoils of War's example mode): the master loot window and a
--  raider's roll window side by side, on a made-up round. Nothing is sent,
--  rolled in the game or given; closing the master window ends it.
-- ---------------------------------------------------------------------------
local demo
local DEMO_ITEM = 18205   -- Eskhandar's Collar (Onyxia)
local DEMO_RAIDERS = {
  { "Elnilo Frostblade", "need", 72, 35 }, { "Mauriñolto Selvayne", "need", 64, 50 }, { "Betacura Skullcrusher", "greed", 88, 20 },
  { "Roninx Johanthal", "pass" }, { "Eltatoo Konfuzhan", "need", 41, 60 }, { "Cetacon Imperonhy", "greed", 23, 15 },
}
local function demoLink()
  local name, link = GetItemInfo and GetItemInfo(DEMO_ITEM)
  return link or ("[" .. (name or "Eskhandar's Collar") .. "]")
end
local function demoView()
  local d = demo
  local rows = {}
  for _, r in ipairs(DEMO_RAIDERS) do
    rows[#rows + 1] = { key = r[1], name = r[1], choice = r[2], points = r[4],
      roll = (d.phase ~= "choose" and r[3]) or nil }
  end
  -- me, the raider of the other window
  local o = d.offer
  local D = BT.RaidPointsDemo
  rows[#rows + 1] = { key = "me", name = D and D.MeName and D.MeName() or BT.me or "You", choice = o.mine, points = 30,
    roll = d.phase ~= "choose" and o.rolled or nil }
  -- Need before Greed, then roll + Dad KP (the bonus of a contested wish)
  local function score(e) return W.Total(e, true) or 0 end
  table.sort(rows, function(a, b)
    local ta, tb = a.choice == "need" and 1 or a.choice == "greed" and 2 or 3, b.choice == "need" and 1 or b.choice == "greed" and 2 or 3
    if ta ~= tb then return ta < tb end
    return score(a) > score(b)
  end)
  local winner
  if d.phase == "result" or d.phase == "given" then
    winner = rows[1]
    winner.lead = true
  end
  return { id = "example", phase = d.phase, link = demoLink(), item = DEMO_ITEM, session = true,
    winner = winner, recorded = d.phase == "given", rows = rows, example = true }
end
local function demoOffer()
  local d, o = demo, demo.offer
  local v = demoView()
  local D = BT.RaidPointsDemo
  return { id = "example", str = "item:" .. DEMO_ITEM, item = DEMO_ITEM, mlName = D and D.MeName and D.MeName() or BT.me or "You", link = demoLink(),
    icon = "Interface\\Icons\\inv_misc_head_dragon_01",
    phase = d.phase == "choose" and "choose" or d.phase == "roll" and "roll" or "done",
    mine = o.mine, rolled = o.rolled, mayRoll = d.phase == "roll" and o.mine and o.mine ~= "pass",
    winner = v.winner and v.winner.name, choice = v.winner and v.winner.choice, roll = v.winner and v.winner.roll,
    total = v.winner and W.Total(v.winner, true), myRoll = type(o.rolled) == "number" and o.rolled or nil,
    myTotal = type(o.rolled) == "number" and (o.rolled + (o.mine == "need" and 30 or 0)) or nil }
end
local function currentView() if demo then return demoView() end return LR.View() end
-- Roll + Dad KP: the points count for a Need in a raid with Dad KP (a session,
-- or the example); otherwise the total is the roll.
function W.Total(e, session)
  if not e or not e.roll then return nil end
  if e.total then return e.total end            -- (a Dad KP raid: its own rule)
  return e.roll + ((session and e.choice == "need" and e.points) or 0)
end
-- a number with the die it lands on, in that die's colour (DiceRolls)
local function die(n)
  if not n then return "" end
  local D = BT.DiceRolls
  local ok, text = pcall(function() return D and D.Format(n, true, true) end)
  return ok and text and text ~= "" and text or tostring(n)
end
W.Die = die
local function currentOffer() if demo then return demoOffer() end return LR.Offer() end
local function choose(choice)
  if not demo then return act(LR.Choose, choice) end
  local o = demo.offer
  if demo.phase == "choose" or (demo.phase == "roll" and choice == "pass" and not o.rolled) then o.mine = choice end
  if W.RefreshOffer then W.RefreshOffer() end
  if W.RefreshMaster then W.RefreshMaster() end
end
local function roll()
  if not demo then return act(LR.Roll) end
  local o = demo.offer
  if demo.phase == "roll" and o.mine and o.mine ~= "pass" and not o.rolled then o.rolled = math.random(1, 100) end
  W.RefreshOffer(); W.RefreshMaster()
end
local function demoStep()
  local order = { choose = "roll", roll = "result", result = "given", given = "choose" }
  demo.phase = order[demo.phase] or "choose"
  if demo.phase == "choose" then demo.offer = {} end
  W.RefreshOffer(); W.RefreshMaster()
end

local function itemText(str, item, link)
  link = link or (str and LR.ItemLink(str))
  return link or BT.Lf("loot_roll_item", item or 0)
end

-- ---------------------------------------------------------------------------
--  The roll window (every member)
-- ---------------------------------------------------------------------------
local offerWin
local function buildOffer()
  local f = UI.Window(ADDON .. "LootRollOffer", 470, 236, "loot_roll_title")
  local c = f.content
  f.icon = c:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(36, 36)
  f.icon:SetPoint("TOPLEFT", 0, 0)
  f.itemBtn = CreateFrame("Button", nil, c)
  f.itemBtn:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, 0)
  f.itemBtn:SetSize(310, 20)
  f.item = UI.Text(f.itemBtn, BT.Font("GameFontNormal"))
  f.item:SetPoint("LEFT")
  f.item:SetWidth(310)
  f.item:SetJustifyH("LEFT")
  f.itemBtn:SetScript("OnEnter", function(s)
    local o = currentOffer()
    if o and GameTooltip then
      GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
      pcall(GameTooltip.SetHyperlink, GameTooltip, o.str)
      GameTooltip:Show()
    end
  end)
  f.itemBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  f.from = UI.Text(c, BT.Font("GameFontHighlightSmall"))
  f.from:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, -22)
  f.status = UI.Text(c, BT.Font("GameFontHighlight"))
  f.status:SetPoint("TOPLEFT", 0, -50)
  f.status:SetWidth(430)
  f.status:SetJustifyH("LEFT")

  f.need = UI.Button(c, 142, 28, "loot_roll_need", function() choose("need") end)
  f.need:SetPoint("TOPLEFT", 0, -104)
  f.greed = UI.Button(c, 142, 28, "loot_roll_greed", function() choose("greed") end)
  f.greed:SetPoint("LEFT", f.need, "RIGHT", 6, 0)
  f.pass = UI.Button(c, 142, 28, "loot_roll_pass", function() choose("pass") end)
  f.pass:SetPoint("LEFT", f.greed, "RIGHT", 6, 0)
  f.roll = UI.Button(c, 240, 32, "loot_roll_roll", function() roll() end)
  f.roll:SetPoint("TOPLEFT", 0, -104)
  -- a quick raid with Dad KP: my Main Spec and Dad KP for the raid
  f.declare = UI.Button(c, 438, 26, nil, function() W.DeclareMenu() end)
  f.declare:SetPoint("TOPLEFT", 0, -142)
  f.declare:Hide()

  f.ctx.onAction = function(action)
    local o = currentOffer()
    if action == "BACK" then f:Hide()
    elseif action == "UP" and o and o.dkp then W.DeclareMenu()
    elseif o and o.phase == "choose" then
      if action == "ACCEPT" then choose("need")
      elseif action == "ALT" then choose("greed")
      elseif action == "ALT2" then choose("pass") end
    elseif o and o.phase == "roll" then
      if action == "ACCEPT" then roll()
      elseif action == "ALT2" then choose("pass") end
    end
  end
  f.hintFn = function()
    local o = currentOffer()
    return L.loot_roll_hint .. ((o and o.dkp) and ("   " .. L.loot_roll_declare_hint) or "")
  end

  local elapsed = 0
  f:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed >= 0.5 then elapsed = 0; W.RefreshOffer() end
  end)
  return f
end

function W.RefreshOffer()
  local f, o = offerWin, currentOffer()
  if not f or not f:IsShown() then return end
  if not o then f:Hide() return end
  f.item:SetText(itemText(o.str, o.item, o.link))
  f.icon:SetTexture((GetItemIcon and GetItemIcon(o.item)) or o.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  f.from:SetText(BT.Lf("loot_roll_from", o.mlName or "?"))
  local choose, rolling = o.phase == "choose", o.phase == "roll"
  f.need:SetShown(choose)
  f.greed:SetShown(choose)
  f.pass:SetShown(choose or (rolling and not o.rolled and o.mine ~= "pass" and not o.tie))
  if rolling and f.pass:IsShown() then
    f.pass:ClearAllPoints(); f.pass:SetPoint("LEFT", f.roll, "RIGHT", 6, 0)
  else
    f.pass:ClearAllPoints(); f.pass:SetPoint("LEFT", f.greed, "RIGHT", 6, 0)
  end
  f.roll:SetShown(rolling and o.mayRoll and not o.rolled)
  local d = LR.Declared and LR.Declared()
  f.declare:SetShown(o.dkp ~= nil and o.phase ~= "done")
  if o.dkp then
    f.declare:SetLabel(d and BT.Lf("loot_roll_declare_set", L[d.spec] or d.spec, d.active and L.loot_roll_dkp_on or L.loot_roll_dkp_off)
      or L.loot_roll_declare)
  end
  local status
  if choose then
    status = o.mine and BT.Lf("loot_roll_you_chose", L["loot_roll_" .. o.mine]) .. "\n" .. L.loot_roll_wait_start or L.loot_roll_choose
  elseif rolling then
    if o.mine == "pass" then status = L.loot_roll_passed
    elseif o.rolled then
      status = o.myRoll and BT.Lf("loot_roll_rolled_n", die(o.myRoll), die(o.myTotal or o.myRoll)) or L.loot_roll_rolled
    elseif o.mayRoll then status = o.tie and L.loot_roll_tie_you or L.loot_roll_roll_now
    elseif o.tie then status = L.loot_roll_tie_other
    else status = L.loot_roll_no_choice end
  else
    if o.winner then
      status = BT.Lf("loot_roll_won", o.winner, itemText(o.str, o.item, o.link)) ..
        (o.choice and (" (" .. L["loot_roll_" .. o.choice] .. ")") or "") ..
        (o.roll and ("\n" .. die(o.total or o.roll)) or "")
    else
      status = L.loot_roll_no_winner
    end
    if o.closed and GetTime() - o.closed > 12 then f:Hide() end
  end
  if demo then status = "|cffd8423f" .. L.loot_roll_example .. "|r\n" .. status end
  f.status:SetText(status)
end

-- Main Spec, then (Phase II) whether to add my whole Dad KP to my contested wishlist rolls
function W.DeclareMenu()
  local o = currentOffer()
  if not o or not o.dkp then return end
  local function pick(spec)
    if o.dkp ~= 2 then
      if LR.Declare(spec, false) then BT.Print(BT.Lf("loot_roll_declare_sent", L[spec])) end
      return
    end
    UI.Menu(L.loot_roll_dkp_q, {
      { text = L.loot_roll_dkp_yes, onClick = function() if LR.Declare(spec, true) then BT.Print(BT.Lf("loot_roll_declare_sent", L[spec])) end end },
      { text = L.loot_roll_dkp_no, onClick = function() if LR.Declare(spec, false) then BT.Print(BT.Lf("loot_roll_declare_sent", L[spec])) end end },
      { text = L.cancel } })
  end
  UI.Menu(L.loot_roll_declare_title, {
    { text = L.tank, onClick = function() pick("tank") end },
    { text = L.healer, onClick = function() pick("healer") end },
    { text = L.dps, onClick = function() pick("dps") end },
    { text = L.cancel } })
end

-- who runs a quick raid: each raider's Main Spec, Dad KP and standby (for a
-- raider without Blacktide, after asking them; standby approved here)
local function raidersMenu()
  local S = BT.RaidPointsSession
  local people, phase = S and S.QuickPeople and S.QuickPeople()
  if not people then return end
  local items = {}
  for _, p in ipairs(people) do
    local state = (L[p.spec] or p.spec) .. (phase == 2 and ("  ·  " .. (p.active and L.loot_roll_dkp_on or L.loot_roll_dkp_off)) or "")
    if p.altKey then state = state .. "  ·  " .. L.loot_roll_on_alt end
    if p.attendance == "standby" then state = state .. "  ·  " .. L.loot_roll_standby
    elseif S.StandbyAsked(p.id) then state = state .. "  ·  |cffb89a62" .. L.loot_roll_standby_asks .. "|r"
    elseif not p.guid and not p.attendance then state = state .. "  ·  |cff978f9a" .. L.loot_roll_absent .. "|r" end
    if p.locked then state = state .. "  ·  " .. L.loot_roll_locked end
    items[#items + 1] = { text = p.name .. "   " .. state, onClick = function()
      local opts = {}
      if not p.locked and p.guid then
        for _, spec in ipairs({ "tank", "healer", "dps" }) do
          opts[#opts + 1] = { text = L[spec] .. (phase == 2 and ("  ·  " .. L.loot_roll_dkp_on) or ""), onClick = function()
            act(S.QuickDeclare, p.id, spec, phase == 2) end }
          if phase == 2 then
            opts[#opts + 1] = { text = L[spec] .. "  ·  " .. L.loot_roll_dkp_off, onClick = function() act(S.QuickDeclare, p.id, spec, false) end }
          end
        end
      end
      if phase == 2 and not p.guid and p.attendance ~= "standby" then
        opts[#opts + 1] = { text = L.loot_roll_standby_approve, onClick = function() act(S.QuickStandby, p.id) end }
      end
      if #opts == 0 then BT.Print(phase == 2 and L.loot_roll_nothing_to_set or L.loot_roll_standby_p1) return end
      opts[#opts + 1] = { text = L.cancel }
      UI.Menu(p.name, opts)
    end }
  end
  items[#items + 1] = { text = L.cancel }
  UI.Menu(L.loot_roll_raiders, items)
end
W.RaidersMenu = raidersMenu

function LR.ShowOffer()
  if not BT.db or BT.db.lootRollWindow == false then return end
  offerWin = offerWin or buildOffer()
  offerWin:Show()
  W.RefreshOffer()
end
LR.OnChange(function() W.RefreshOffer() end)

-- ---------------------------------------------------------------------------
--  The master loot window (the master looter)
-- ---------------------------------------------------------------------------
local master, list
local function lootMenu()
  local items = {}
  for _, it in ipairs(LR.LootItems()) do
    local slot = it.slot
    items[#items + 1] = { text = it.link, onClick = function() act(LR.Open, slot) end }
  end
  if #items == 0 then BT.Print(L.loot_roll_none) return end
  items[#items + 1] = { text = L.cancel }
  UI.Menu(L.loot_roll_items, items)
end

-- the one button: always the next step of the roll
local function nextStep()
  if demo then return demoStep() end
  local v = LR.View()
  if not v or v.phase == "given" or v.phase == "done" then
    if v and v.session and not v.recorded then
      UI.Menu(L.loot_roll_record_q, {
        { text = L.yes, onClick = function()
          local now=LR.Round()
          if now and now.id==v.id then act(LR.RecordDelivery) end
        end }, { text = L.no } })
      return
    end
    lootMenu()
  elseif v.phase == "choose" then act(LR.StartRolls)
  elseif v.phase == "roll" then act(LR.Close)
  elseif v.phase == "tie" then
    if not act(LR.Reroll) and v.sessionTie then BT.Print(L.loot_roll_session_tie) end
  elseif v.phase == "result" and v.winner then
    local id,key=v.id,v.winner.key
    UI.Menu(BT.Lf("raid_sheet_give_q",v.link,v.winner.name),{
      {text=L.yes,onClick=function()
        local now=LR.Round()
        if now and now.id==id and now.winner and now.winner.key==key then act(LR.Give) end
      end},{text=L.no}})

  end
end

local function stepLabel(v)
  if not v then return L.loot_roll_items end
  if v.phase == "choose" then return L.loot_roll_start end
  if v.phase == "roll" then return L.loot_roll_pick end
  if v.phase == "tie" then return L.loot_roll_reroll end
  if v.phase == "result" then return BT.Lf("loot_roll_give", v.winner and v.winner.name or "?") end
  if v.session and not v.recorded then return L.loot_roll_record end
  return L.loot_roll_items
end

local function moreMenu()
  if demo then return end
  local v = LR.View()
  local items = { { text = L.loot_roll_items, onClick = lootMenu } }
  if v and v.phase == "result" then
    items[#items + 1] = { text = L.loot_roll_announce_only, onClick = function() act(LR.AnnounceWinner) end }
  end
  if LR.QuickRunning and LR.QuickRunning() then
    items[#items + 1] = { text = L.loot_roll_raiders, onClick = raidersMenu }
    items[#items + 1] = { text = L.loot_roll_end_raid, onClick = function()
      UI.Menu(L.loot_roll_end_raid_q, { { text = L.yes, onClick = function()
        if act(LR.EndRaid) then
          BT.Print(L.raid_ledger_saved)
          -- the raid's summary, ready to copy for Discord
          local X = BT.RaidExport
          local last = X and X.Raids()[1]
          if last then X.Open(last.id) end
        end
      end }, { text = L.no } })
    end }
  end
  if v and v.phase ~= "given" and v.phase ~= "done" then
    items[#items + 1] = { text = L.loot_roll_cancel, onClick = function()
      UI.Menu(L.loot_roll_cancel_q, { { text = L.yes, onClick = function() act(LR.Cancel) end }, { text = L.no } })
    end }
  end
  items[#items + 1] = { text = L.cancel }
  UI.Menu(L.loot_roll_master_title, items)
end

local function buildMaster()
  local f = UI.Window(ADDON .. "LootRollMaster", 620, 480, "loot_roll_master_title")
  local c = f.content
  f.status = UI.Text(c, BT.Font("GameFontHighlight"))
  f.status:SetPoint("TOPLEFT", 0, 0)
  f.status:SetWidth(580)
  f.status:SetJustifyH("LEFT")
  f.mode = UI.Text(c, BT.Font("GameFontHighlightSmall"))
  f.mode:SetPoint("TOPLEFT", 0, -38)
  f.mode:SetWidth(580)
  f.mode:SetJustifyH("LEFT")
  local cols = { { x = 8, w = 168 }, { x = 180, w = 146 }, { x = 330, w = 62 }, { x = 396, w = 52 }, { x = 452, w = 64 }, { x = 520, w = 60 } }
  for i, key in ipairs({ "col_player", "loot_roll_col_choice", "loot_roll_col_roll", "loot_roll_col_points", "loot_roll_col_total", "loot_roll_col_state" }) do
    local h = UI.Text(c, BT.Font("GameFontNormalSmall"), key)
    h:SetPoint("TOPLEFT", cols[i].x, -76)
    h:SetWidth(cols[i].w)
    h:SetJustifyH("LEFT")
  end
  list = UI.VList(c, { rows = 10, rowH = 22, width = 580, cols = cols })
  list.frame:SetPoint("TOPLEFT", 0, -94)
  list.render = function(row, e)
    -- (the example's raiders in their colours; a real raider as the game names them)
    local shown = demo and BT.PlayerTag and BT.PlayerTag(e.name, { noLevel = true }) or e.name
    row.cols[1]:SetText(e.lead and ("|cff6fae8f" .. e.name .. "|r") or shown)
    local choice = e.choice and L["loot_roll_" .. e.choice] or "-"
    if e.manual then choice = choice .. " " .. L.loot_roll_manual end
    if e.unsettled then choice = choice .. " *" end
    row.cols[2]:SetText(choice)
    row.cols[3]:SetText(e.roll and die(e.roll) or "")
    row.cols[4]:SetText(e.points and tostring(e.points) or "")
    row.cols[5]:SetText(e.roll and die(W.Total(e, list.session)) or "")
    row.cols[6]:SetText(e.lead and ("|cff6fae8f" .. L.loot_roll_leader .. "|r") or "")
  end
  -- a plain /roll (no answer in Blacktide) counts as Greed: the master
  -- looter can make it Need when that player asks in raid chat
  local function rowMenu(e)
    if not e or not e.manual then return end
    UI.Menu(e.name, {
      { text = L.loot_roll_need, onClick = function() act(LR.SetChoice, e.key, "need") end },
      { text = L.loot_roll_greed, onClick = function() act(LR.SetChoice, e.key, "greed") end },
      { text = L.cancel },
    })
  end
  list.onActivate = rowMenu
  list.onClick = rowMenu
  f.step = UI.Button(c, 300, 30, nil, nextStep)
  f.step:SetPoint("TOPLEFT", 0, -340)
  local more = UI.Button(c, 120, 30, "loot_roll_more", moreMenu)
  more:SetPoint("LEFT", f.step, "RIGHT", 8, 0)
  local note = UI.Text(c, BT.Font("GameFontHighlightSmall"), "loot_roll_master_note")
  f.note = note
  note:SetPoint("TOPLEFT", 0, -378)
  note:SetWidth(580)
  note:SetJustifyH("LEFT")
  f.ctx.onAction = function(action)
    if action == "BACK" then f:Hide()
    elseif action == "ALT" then nextStep()
    elseif action == "ALT2" then moreMenu()
    else list:HandleAction(action) end
  end
  f.hintFn = function() return L.loot_roll_master_hint end
  local elapsed = 0
  f:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed >= 0.5 then elapsed = 0; W.RefreshMaster() end
  end)
  return f
end

local lastKey
function W.RefreshMaster()
  local f = master
  if not f or not f:IsShown() then return end
  local v = currentView()
  f.step:SetLabel(demo and v.phase == "given" and L.loot_roll_example_again or stepLabel(v))
  if not v then
    f.status:SetText(LR.IAmMasterLooter() and L.loot_roll_master_idle or L.loot_roll_err_master)
    f.mode:SetText("")
    if lastKey then list:SetData({}, true); lastKey = nil end
    return
  end
  list.session = v.session
  f.status:SetText(itemText(nil, v.item, v.link) .. "  -  " .. (L["loot_roll_phase_" .. v.phase] or v.phase))
  f.mode:SetText(v.example and ("|cffd8423f" .. L.loot_roll_example .. "|r  " .. L["loot_roll_ex_" .. v.phase])
    or v.session and L.loot_roll_mode_session or L.loot_roll_mode_plain)
  f.note:SetText(v.example and L.loot_roll_example_note or L.loot_roll_master_note)
  local parts = { v.id, v.phase }
  for _, e in ipairs(v.rows) do
    parts[#parts + 1] = table.concat({ e.key, e.choice or "", tostring(e.roll or ""), tostring(e.points or ""), e.lead and "1" or "" }, ":")
  end
  local key = table.concat(parts, "|")
  if key ~= lastKey then list:SetData(v.rows, true); lastKey = key end
end

function LR.ShowMaster()
  master = master or buildMaster()
  if demo then demo = nil; if offerWin then offerWin:Hide() end end
  master:Show()
  W.RefreshMaster()
end
LR.OnChange(function() W.RefreshMaster() end)

-- the example: both windows, the raider's beside the master looter's
function W.Example()
  demo = { phase = "choose", offer = {} }
  master = master or buildMaster()
  if not master.exampleHook then
    master.exampleHook = true
    master:HookScript("OnHide", function()
      if demo then demo = nil; if offerWin then offerWin:Hide() end end
    end)
  end
  master:Show()
  offerWin = offerWin or buildOffer()
  offerWin:ClearAllPoints()
  offerWin:SetPoint("TOPLEFT", master, "TOPRIGHT", 12, 0)
  offerWin:Show()
  W.RefreshMaster(); W.RefreshOffer()
end
function W.ExampleActive() return demo ~= nil end

-- /bt loot
function W.Slash()
  if LR.IAmMasterLooter() or LR.Round() then LR.ShowMaster()
  elseif LR.Offer() then LR.ShowOffer()
  else BT.Print(L.loot_roll_none) end
end

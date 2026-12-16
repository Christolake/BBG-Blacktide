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

local function itemText(str, item, link)
  link = link or (str and LR.ItemLink(str))
  return link or BT.Lf("loot_roll_item", item or 0)
end

-- ---------------------------------------------------------------------------
--  The roll window (every member)
-- ---------------------------------------------------------------------------
local offerWin
local function buildOffer()
  local f = UI.Window(ADDON .. "LootRollOffer", 400, 236, "loot_roll_title")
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
    local o = LR.Offer()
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
  f.status:SetWidth(360)
  f.status:SetJustifyH("LEFT")

  f.need = UI.Button(c, 116, 28, "loot_roll_need", function() act(LR.Choose, "need") end)
  f.need:SetPoint("TOPLEFT", 0, -104)
  f.greed = UI.Button(c, 116, 28, "loot_roll_greed", function() act(LR.Choose, "greed") end)
  f.greed:SetPoint("LEFT", f.need, "RIGHT", 6, 0)
  f.pass = UI.Button(c, 116, 28, "loot_roll_pass", function() act(LR.Choose, "pass") end)
  f.pass:SetPoint("LEFT", f.greed, "RIGHT", 6, 0)
  f.roll = UI.Button(c, 240, 32, "loot_roll_roll", function() act(LR.Roll) end)
  f.roll:SetPoint("TOPLEFT", 0, -104)

  f.ctx.onAction = function(action)
    local o = LR.Offer()
    if action == "BACK" then f:Hide()
    elseif o and o.phase == "choose" then
      if action == "ACCEPT" then act(LR.Choose, "need")
      elseif action == "ALT" then act(LR.Choose, "greed")
      elseif action == "ALT2" then act(LR.Choose, "pass") end
    elseif o and o.phase == "roll" then
      if action == "ACCEPT" then act(LR.Roll)
      elseif action == "ALT2" then act(LR.Choose, "pass") end
    end
  end
  f.hintFn = function() return L.loot_roll_hint end

  local elapsed = 0
  f:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed >= 0.5 then elapsed = 0; W.RefreshOffer() end
  end)
  return f
end

function W.RefreshOffer()
  local f, o = offerWin, LR.Offer()
  if not f or not f:IsShown() then return end
  if not o then f:Hide() return end
  f.item:SetText(itemText(o.str, o.item))
  f.icon:SetTexture((GetItemIcon and GetItemIcon(o.item)) or "Interface\\Icons\\INV_Misc_QuestionMark")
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
  local status
  if choose then
    status = o.mine and BT.Lf("loot_roll_you_chose", L["loot_roll_" .. o.mine]) .. "\n" .. L.loot_roll_wait_start or L.loot_roll_choose
  elseif rolling then
    if o.mine == "pass" then status = L.loot_roll_passed
    elseif o.rolled then status = L.loot_roll_rolled
    elseif o.mayRoll then status = o.tie and L.loot_roll_tie_you or L.loot_roll_roll_now
    elseif o.tie then status = L.loot_roll_tie_other
    else status = L.loot_roll_no_choice end
  else
    if o.winner then
      status = BT.Lf("loot_roll_won", o.winner, itemText(o.str, o.item)) ..
        (o.choice and (" (" .. L["loot_roll_" .. o.choice] .. (o.roll and (", " .. o.roll) or "") .. ")") or "")
    else
      status = L.loot_roll_no_winner
    end
    if o.closed and GetTime() - o.closed > 12 then f:Hide() end
  end
  f.status:SetText(status)
end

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
  local v = LR.View()
  local items = { { text = L.loot_roll_items, onClick = lootMenu } }
  if v and v.phase == "result" then
    items[#items + 1] = { text = L.loot_roll_announce_only, onClick = function() act(LR.AnnounceWinner) end }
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
  list = UI.VList(c, { rows = 12, rowH = 22, width = 580,
    cols = { { x = 8, w = 190 }, { x = 202, w = 150 }, { x = 356, w = 60 }, { x = 420, w = 60 }, { x = 484, w = 90 } } })
  list.frame:SetPoint("TOPLEFT", 0, -62)
  list.render = function(row, e)
    row.cols[1]:SetText(e.lead and ("|cff6fae8f" .. e.name .. "|r") or e.name)
    local choice = e.choice and L["loot_roll_" .. e.choice] or "-"
    if e.manual then choice = choice .. " " .. L.loot_roll_manual end
    if e.unsettled then choice = choice .. " *" end
    row.cols[2]:SetText(choice)
    row.cols[3]:SetText(e.roll and tostring(e.roll) or "")
    row.cols[4]:SetText(e.points and tostring(e.points) or "")
    row.cols[5]:SetText(e.lead and L.loot_roll_leader or "")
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
  local v = LR.View()
  f.step:SetLabel(stepLabel(v))
  if not v then
    f.status:SetText(LR.IAmMasterLooter() and L.loot_roll_master_idle or L.loot_roll_err_master)
    f.mode:SetText("")
    if lastKey then list:SetData({}, true); lastKey = nil end
    return
  end
  f.status:SetText(itemText(nil, v.item, v.link) .. "  -  " .. (L["loot_roll_phase_" .. v.phase] or v.phase))
  f.mode:SetText(v.session and L.loot_roll_mode_session or L.loot_roll_mode_plain)
  local parts = { v.id, v.phase }
  for _, e in ipairs(v.rows) do
    parts[#parts + 1] = table.concat({ e.key, e.choice or "", tostring(e.roll or ""), tostring(e.points or ""), e.lead and "1" or "" }, ":")
  end
  local key = table.concat(parts, "|")
  if key ~= lastKey then list:SetData(v.rows, true); lastKey = key end
end

function LR.ShowMaster()
  master = master or buildMaster()
  master:Show()
  W.RefreshMaster()
end
LR.OnChange(function() W.RefreshMaster() end)

-- /bt loot
function W.Slash()
  if LR.IAmMasterLooter() or LR.Round() then LR.ShowMaster()
  elseif LR.Offer() then LR.ShowOffer()
  else BT.Print(L.loot_roll_none) end
end

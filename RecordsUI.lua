local ADDON, BT = ...

-- ============================================================================
--  Guild Records: the page (/bt records). Records.lua holds the numbers.
--  A list of views on the left, grouped (Records.GROUPS); the ranking on the
--  right.
-- ============================================================================
local R, UI, L = BT.Records, BT.UI, BT.L
local P = {}
BT.RecordsUI = P

local VIEWS = {}
for _, g in ipairs(R.GROUPS) do
  for _, v in ipairs(g.views) do VIEWS[#VIEWS + 1] = v end
end
local win, list
local view = 1
local buttons = {}

local function num(n)
  n = tonumber(n) or 0
  return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

-- a member of my guild as everywhere else; of the other guild, with its name
local function who(r)
  if r.own then return BT.PlayerTag(r.name) end
  return r.name .. " |cff978f9a<" .. tostring(r.guild) .. ">|r"
end

local function render(row, r)
  local v = VIEWS[view]
  if v == "species" then
    row.cols[1]:SetText("")
    row.cols[2]:SetText(L["rec_sp_" .. r.species])
    row.cols[3]:SetText(r.name and (BT.Lf("rec_lb", r.value) .. "  " .. who(r)) or ("|cff777777" .. L.rec_none .. "|r"))
    return
  end
  row.cols[1]:SetText(tostring(r.rank or ""))
  row.cols[2]:SetText(who(r))
  row.cols[3]:SetText(v == "big" and R.FishName(r.item) or num(r.value))
end

local function refresh()
  if not (win and win:IsShown()) then return end
  local v = VIEWS[view]
  for i, b in ipairs(buttons) do if b.SetActive then b:SetActive(i == view) end end
  win.heading:SetText(L["rec_tab_" .. v])
  if R.IsTotal(v) then
    local guild, all = R.Totals(v)
    local company = BT.HasSisterGuild and BT.HasSisterGuild()
    win.summary:SetText(company and BT.Lf("rec_summary", num(guild), num(all)) or BT.Lf("rec_summary_solo", num(guild)))
  else
    win.summary:SetText("")
  end
  local rows = R.List(v)
  list:SetData(rows, true)
  win.empty:SetShown(#rows == 0)
end

local function show(i)
  if i < 1 then i = #VIEWS elseif i > #VIEWS then i = 1 end
  view = i
  if list then list.offset, list.sel = 0, 1 end
  refresh()
end

function P.Open()
  if not win then
    win = UI.Window(ADDON .. "Records", 760, 470, "rec_title")
    local c = win.content
    -- left: the views, by group
    local y, i = 0, 0
    for _, g in ipairs(R.GROUPS) do
      local label = UI.Text(c, BT.Font("GameFontDisableSmall"), "rec_grp_" .. g.key)
      label:SetPoint("TOPLEFT", 4, -y)
      y = y + 16
      for _, v in ipairs(g.views) do
        i = i + 1
        local index = i
        local b = UI.Button(c, 170, 22, "rec_tab_" .. v, function() show(index) end)
        b:SetPoint("TOPLEFT", 0, -y)
        buttons[index] = b
        y = y + 25
      end
      y = y + 8
    end
    -- right: the ranking
    win.heading = UI.Text(c, BT.Font("GameFontNormalLarge"))
    win.heading:SetPoint("TOPLEFT", 190, 0)
    win.summary = UI.Text(c, BT.Font("GameFontHighlightSmall"))
    win.summary:SetPoint("TOPLEFT", 190, -24)
    list = UI.VList(c, { rows = 13, rowH = 24, width = 525, cols = { { x = 8, w = 36 }, { x = 48, w = 230 }, { x = 284, w = 225 } } })
    list.frame:SetPoint("TOPLEFT", 186, -46)
    list.render = render
    win.empty = UI.Text(c, BT.Font("GameFontDisable"), "rec_empty")
    win.empty:SetPoint("TOP", list.frame, "TOP", 0, -40)
    win.ctx.onAction = function(action)
      if action == "BACK" then win:Hide()
      elseif action == "LEFT" then show(view - 1)
      elseif action == "RIGHT" then show(view + 1)
      else list:HandleAction(action) end
    end
    win.hintFn = function() return L.hint_records end
    -- (also when it comes back after a fight hid it: UI.Window)
    win.OnWindowShow = refresh
    R.Refresh = refresh
  end
  win:Show()
  refresh()
end

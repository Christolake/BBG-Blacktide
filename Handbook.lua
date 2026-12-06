local ADDON, BT = ...

-- ============================================================================
--  The Officer's Handbook (Quarterdeck) and the Crew Guide (Rigging): how to
--  do things, by task, with a search box - and, on top, what needs doing NOW
--  (worked out from the addon's own state: the officer list about to expire,
--  officers that changed, characters with no main, a bank not read...).
--  Each answer has buttons that do it, so nobody has to remember commands
--  (they are shown under the answer, for reference only).
--
--  Entries: { id, section, who = "officer" | "member" | "both", cmd, actions }
--  Texts: L.hb_<id>_t (question) and L.hb_<id>_b (answer).
-- ============================================================================
local H = {}
BT.Handbook = H
local L = BT.L
local UI = BT.UI
local C = UI.colors

local function quarterdeck(view) return function() if BT.Quarterdeck then BT.Quarterdeck.Open(view) end end end
local function tab(key) return function() if BT.Main then BT.Main.OpenTab(key) end end end

local ACTIONS = {
  officers_status  = { "hb_a_officers_status", function() BT.Officers.Status() end },
  officers_publish = { "hb_a_officers_publish", function() BT.Officers.Publish() end },
  authority        = { "hb_a_authority", function() BT.Security.OpenKeyWindow() end },
  announce         = { "hb_a_announce", quarterdeck("announce") },
  bank_log         = { "hb_a_bank_log", function() BT.Bank.OpenLog() end },
  bank_board       = { "hb_a_bank_board", function() BT.Bank.OpenBoard() end },
  unlinked         = { "hb_a_unlinked", function() BT.Links.OpenUnlinked() end },
  my_chars         = { "hb_a_my_chars", function() BT.Links.OpenMine() end },
  crew             = { "hb_a_crew", function() BT.Crew.Open() end },
  armada           = { "hb_a_armada", tab("network") },
  captains_cabin   = { "hb_a_captains_cabin", quarterdeck("guild") },
  test_banner      = { "hb_a_test_banner", function() if BT.Alerts.TestAnnouncements then BT.Alerts.TestAnnouncements() end end },
  departures       = { "hb_a_departures", function() BT.Ranks.ShowFiltered({ departed = true }); if BT.Quarterdeck then BT.Quarterdeck.Open("crew") end end },
  rules            = { "hb_a_rules", quarterdeck("rules") },
  fleet_new        = { "hb_a_fleet_new", function() BT.Fleet.New() end },
  fleet_sync       = { "hb_a_fleet_sync", function() BT.Fleet.Status() end },
  rivals           = { "hb_a_rivals", function() BT.Rivals.Open() end },
  grudges          = { "hb_a_grudges", function() BT.GrudgeLink.Show() end },
  hunters          = { "hb_a_hunters", function() BT.Rivals.Open("hunters") end },
  unpaid           = { "hb_a_unpaid", function() BT.Rivals.Open("unpaid") end },
  gow_events       = { "hb_a_gow_events", function() BT.Voyages.OpenGoWEvents() end },
}

local SECTIONS = { "fleet", "officers", "announce", "bank", "links", "armada", "chars", "crew", "rivals", "chat" }

local ENTRIES = {
  { id = "fleet",        section = "fleet",    who = "both" },
  { id = "fleet_channel", section = "fleet",   who = "officer", cmd = "/bt fleet  -  /bt fleet new", actions = { "fleet_new" } },
  { id = "fleet_sync",   section = "fleet",    who = "member", cmd = "/bt fleet", actions = { "fleet_sync" } },
  { id = "sign",         section = "officers", who = "officer", cmd = "/bt authority  -  /bt officers publish", actions = { "authority", "officers_publish" } },
  { id = "renew",        section = "officers", who = "officer", cmd = "/bt officers", actions = { "officers_status", "officers_publish" } },
  { id = "resign",       section = "officers", who = "officer", cmd = "/bt officers", actions = { "officers_status", "officers_publish" } },
  { id = "key",          section = "officers", who = "officer", cmd = "/bt authority", actions = { "authority" } },
  { id = "rank",         section = "officers", who = "officer", actions = { "captains_cabin" } },
  { id = "announce",     section = "announce", who = "officer", actions = { "announce", "test_banner" } },
  { id = "seal",         section = "announce", who = "both", actions = { "test_banner" } },
  { id = "bank_read",    section = "bank",     who = "officer", cmd = "/bt bank check", actions = { "bank_log" } },
  { id = "bank_audit",   section = "bank",     who = "officer", cmd = "/bt bank log", actions = { "bank_log" } },
  { id = "donors",       section = "bank",     who = "both", cmd = "/bt bank", actions = { "bank_board" } },
  { id = "unlinked",     section = "links",    who = "officer", cmd = "/bt alts", actions = { "unlinked" } },
  { id = "notes",        section = "links",    who = "officer", actions = { "unlinked" } },
  { id = "departures",   section = "links",    who = "officer", actions = { "departures", "unlinked" } },
  { id = "rankbymain",   section = "links",    who = "officer", actions = { "rules" } },
  { id = "crew_sync",    section = "crew",     who = "officer", cmd = "/bt crew", actions = { "crew" } },
  { id = "channel",      section = "armada",   who = "officer", cmd = "/bt channel", actions = { "armada" } },
  { id = "approve",      section = "armada",   who = "officer", cmd = "/bt authority", actions = { "armada", "authority" } },
  { id = "my_chars",     section = "chars",    who = "member", cmd = "/bt main", actions = { "my_chars" } },
  { id = "relog",        section = "chars",    who = "member", cmd = "/bt main debug", actions = { "my_chars" } },
  { id = "crew",         section = "crew",     who = "member", cmd = "/bt crew", actions = { "crew" } },
  { id = "chat",         section = "chat",     who = "both" },
  { id = "rivals",       section = "rivals",     who = "both", cmd = "/bt rivals", actions = { "rivals" } },
  { id = "grudgekeeper", section = "rivals",     who = "both", cmd = "/bt grudges", actions = { "grudges" } },
  { id = "bountynews",   section = "rivals",     who = "both", cmd = "/bt bounty" },
  { id = "bountypay",    section = "rivals",     who = "both", cmd = "/bt unpaid", actions = { "unpaid" } },
  { id = "hunters",      section = "rivals",     who = "both", cmd = "/bt hunters", actions = { "hunters" } },
  { id = "gowcalendar",  section = "announce",   who = "officer", cmd = "/bt voyages calendar", actions = { "gow_events" } },
}
local byId = {}
for _, e in ipairs(ENTRIES) do byId[e.id] = e end

-- ---------------------------------------------------------------------------
--  What needs doing now: { text, entry id, action }
-- ---------------------------------------------------------------------------
local DAY = 86400
function H.Pending(officer)
  local out = {}
  local O = BT.Officers
  if officer and BT.HasSisterGuild() then
    if not O.HasList() then
      out[#out + 1] = { text = L.hb_p_no_list, entry = "sign" }
    else
      local exp = O.ExpiresAt()
      if exp then
        local left = math.ceil((exp - BT.Now()) / DAY)
        if left <= 0 then out[#out + 1] = { text = L.hb_p_expired, entry = "renew" }
        elseif left <= (tonumber(BT.Config.officersRemindDays) or 15) then
          out[#out + 1] = { text = BT.Lf("hb_p_expires", left), entry = "renew" }
        end
      end
      local changed = O.ChangedGuilds()
      if #changed > 0 then out[#out + 1] = { text = BT.Lf("hb_p_changed", table.concat(changed, ", ")), entry = "resign" } end
    end
  end
  if officer and BT.Links.IsAltGuild(BT.GuildName()) then
    local n = #BT.Links.Unlinked()
    if n > 0 then out[#out + 1] = { text = BT.Lf("hb_p_unlinked", n), entry = "unlinked" } end
    local gone = #BT.Links.Departures()
    if gone > 0 then out[#out + 1] = { text = BT.Lf("hb_p_departures", gone), entry = "departures" } end
  end
  if officer and BT.Bank.Available() then
    local d = BT.Bank.Data(BT.GuildName())
    local read = d and d.readAt
    if not read or BT.Now() - read > 7 * DAY then out[#out + 1] = { text = L.hb_p_bank, entry = "bank_read" } end
  end
  if officer and not BT.Network.ChannelName() then out[#out + 1] = { text = L.hb_p_channel, entry = "channel" } end
  if officer and BT.HasSisterGuild() and not BT.Fleet.ChannelName() then out[#out + 1] = { text = L.hb_p_fleet, entry = "fleet_channel" } end
  -- a roster sync with an officer of the other ship stayed incomplete (retried twice)
  if officer and BT.Crew and BT.Crew.FailedSyncs then
    local failed = BT.Crew.FailedSyncs()
    if #failed > 0 then out[#out + 1] = { text = BT.Lf("hb_p_sync", table.concat(failed, ", ")), entry = "crew_sync" } end
  end
  -- Guilds of WoW events I can add that aren't in the game calendar yet
  if officer and type(BT.Voyages) == "table" and BT.Voyages.GowMissing then
    local n = #BT.Voyages.GowMissing()
    if n > 0 then out[#out + 1] = { text = BT.Lf("hb_p_gowcal", n), entry = "gowcalendar" } end
  end
  -- members: my Fleet channel waits for an officer
  if not officer and BT.HasSisterGuild() and BT.Fleet.Waiting() then out[#out + 1] = { text = L.hb_p_fleet_wait, entry = "fleet_sync" } end
  -- everyone: my own characters
  for _, c in ipairs(BT.Links.MyChars()) do
    if BT.Links.Behind and BT.Links.Behind(c.name) then
      out[#out + 1] = { text = BT.Lf("hb_p_relog", BT.Short(c.name)), entry = "relog" }
      break
    end
  end
  return out
end

-- ---------------------------------------------------------------------------
--  The window (one for both: mode "officer" or "member")
-- ---------------------------------------------------------------------------
local win, list, search, title, body, cmdLine, actBtns
local mode = "member"

-- officers see everything; members their own topics
local function visible(e)
  if mode == "officer" or e.who == "both" then return true end
  return e.who == "member"
end

local function textOf(e) return (L["hb_" .. e.id .. "_t"] or e.id), (L["hb_" .. e.id .. "_b"] or "") end

local function rows()
  local q = (search and search:GetText() or ""):lower()
  local out = {}
  local pend = H.Pending(mode == "officer")
  local function hit(t, b) return q == "" or t:lower():find(q, 1, true) or b:lower():find(q, 1, true) end
  local shownP = {}
  for _, p in ipairs(pend) do
    local e = byId[p.entry]
    local t, b = textOf(e)
    if hit(p.text, b) then shownP[#shownP + 1] = { kind = "pending", text = p.text, e = e } end
  end
  out[#out + 1] = { kind = "head", text = L.hb_s_pending }
  if #shownP == 0 then out[#out + 1] = { kind = "ok", text = L.hb_all_good } end
  for _, r in ipairs(shownP) do out[#out + 1] = r end
  for _, s in ipairs(SECTIONS) do
    local items = {}
    for _, e in ipairs(ENTRIES) do
      if e.section == s and visible(e) then
        local t, b = textOf(e)
        if hit(t, b) then items[#items + 1] = { kind = "entry", text = t, e = e } end
      end
    end
    if #items > 0 then
      out[#out + 1] = { kind = "head", text = L["hb_s_" .. s] }
      for _, it in ipairs(items) do out[#out + 1] = it end
    end
  end
  return out
end

local function show(it)
  if not win then return end
  local e = it and it.e
  for _, b in ipairs(actBtns) do b:Hide() end
  if not e then
    title:SetText(it and it.text or "")
    body:SetText(it and it.kind == "ok" and L.hb_all_good_b or "")
    cmdLine:SetText("")
    return
  end
  local t, b = textOf(e)
  title:SetText(it.kind == "pending" and it.text or t)
  body:SetText(b)
  cmdLine:SetText(e.cmd and ("|cff999999" .. BT.Lf("hb_cmd", e.cmd) .. "|r") or "")
  for i, a in ipairs(e.actions or {}) do
    local def, btn = ACTIONS[a], actBtns[i]
    if def and btn then
      btn:SetLabel(L[def[1]] or def[1])
      btn.run = def[2]
      btn:Show()
    end
  end
end

function H.Refresh()
  if not win or not win:IsShown() then return end
  local data = rows()
  list:SetData(data, true)
  if not list.data[list.sel] or list.data[list.sel].kind == "head" then
    list.sel = list:NearestSelectable(1, 1) or 1
    list:Refresh()
  end
  show(list.data[list.sel])
end

local function run(i)
  local b = actBtns[i]
  if b and b:IsShown() and b.run then b.run() end
end

function H.Open(asOfficer)
  if not BT.db then return end
  mode = (asOfficer and BT.IsOfficerSelf()) and "officer" or "member"
  if not win then
    win = UI.Window("BlacktideHandbookFrame", 900, 580, nil, { plaqueW = 320 })
    win.hintFn = function() return L.hint_handbook end
    local c = win.content
    search = UI.EditBox(c, 300, 24)
    search:SetPoint("TOPLEFT", 0, 0)
    UI.Placeholder(search, "hb_search")
    search:SetScript("OnTextChanged", function() H.Refresh() end)
    list = UI.VList(c, {
      rows = 16, rowH = 26, width = 320,
      cols = { { x = 8, w = 300 } },
    })
    list.frame:SetPoint("TOPLEFT", 0, -32)
    list.canSelect = function(it) return it.kind ~= "head" end
    list.render = function(row, it)
      if it.kind == "head" then
        row.headBg:Show()
        row.cols[1]:SetText("|cffffd100" .. it.text .. "|r")
      elseif it.kind == "pending" then
        row.cols[1]:SetText("|cffff9933! |r" .. it.text)
      elseif it.kind == "ok" then
        row.cols[1]:SetText("|cff66dd66" .. it.text .. "|r")
      else
        row.cols[1]:SetText("   " .. it.text)
      end
    end
    list.onSelect = function(it) show(it) end
    list.onClick = function(it) show(it) end
    list.onActivate = function() run(1) end

    -- the answer
    title = UI.Text(c, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 340, -2)
    title:SetWidth(510)
    title:SetJustifyH("LEFT")
    body = UI.Text(c, "GameFontHighlight")
    body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
    body:SetWidth(510)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    body:SetSpacing(3)
    cmdLine = UI.Text(c, "GameFontHighlightSmall")
    cmdLine:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 340, 52)
    cmdLine:SetWidth(510)
    cmdLine:SetJustifyH("LEFT")
    actBtns = {}
    for i = 1, 2 do
      local b = UI.Button(c, 220, 26, nil, function() run(i) end)
      b:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 340 + (i - 1) * 232, 14)
      b:SetPadKey(i == 1 and "PAD3" or "PAD4")
      b:Hide()
      actBtns[i] = b
    end

    win.ctx.onAction = function(action)
      local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
      if action == "BACK" then if f then f:ClearFocus() else win:Hide() end return end
      if action == "ALT" then run(1) return end
      if action == "ALT2" then run(2) return end
      if action == "MENU" then search:SetFocus() return end
      list:HandleAction(action)
    end
  end
  win.title:SetText(mode == "officer" and L.hb_title_officer or L.hb_title_member)
  win:Show()
  win:Raise()
  list.sel = 1
  H.Refresh()
end

-- what the Quarterdeck card shows: how many things need doing
function H.PendingCount() return #H.Pending(BT.IsOfficerSelf()) end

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
  bst_setup = { "hb_a_bst_setup", function() if type(BT.TrustSetup)=="table" and type(BT.TrustSetup.Open)=="function" then BT.TrustSetup.Open() end end },
  officers_status  = { "hb_a_officers_status", function() BT.Officers.Status() end },
  officers_publish = { "hb_a_officers_publish", function() BT.Officers.Publish() end },
  authority        = { "hb_a_authority", function() BT.Security.OpenKeyWindow() end },
  announce         = { "hb_a_announce", quarterdeck("announce") },
  bank_log         = { "hb_a_bank_log", function() BT.Bank.OpenLog() end },
  vault            = { "hb_a_vault", function() BT.Vault.Open() end },
  bank_board       = { "hb_a_bank_board", function() BT.Bank.OpenBoard() end },
  unlinked         = { "hb_a_unlinked", function() BT.Links.OpenUnlinked() end },
  my_chars         = { "hb_a_my_chars", function() BT.Links.OpenMine() end },
  crew             = { "hb_a_crew", function() BT.Crew.Open() end },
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
  spoils           = { "hb_a_spoils", tab("spoils") },
  spoils_admin     = { "hb_a_spoils", tab("spoils") },      -- (its actions sit under each section now)
  spoils_example   = { "hb_a_spoils_example", function()
    local D = BT.RaidPointsDemo
    if D and not D.Previewing() then D.Preview(true, BT.me) end
    if BT.Main then BT.Main.OpenTab("spoils") end
  end },
  loot_example     = { "hb_a_loot_example", function()
    local D = BT.RaidPointsDemo
    if D and not D.Previewing() then D.Preview(true, BT.me) end
    if BT.LootRollUI and BT.LootRollUI.Example then BT.LootRollUI.Example() end
  end },
  spoils_export    = { "hb_a_spoils_export", function() if BT.RaidExport then BT.RaidExport.Menu() end end },
}

local SECTIONS = { "spoils", "fleet", "officers", "announce", "bank", "links", "chars", "crew", "rivals", "chat" }

local ENTRIES = {
  { id = "bst_setup", section = "officers", who = "officer", cmd = "/bt bst setup", actions = { "bst_setup" } },
  { id = "fleet",        section = "fleet",    who = "both" },
  { id = "fleet_channel", section = "fleet",   who = "officer", cmd = "/bt chat  -  /bt chat new", actions = { "fleet_new" } },
  { id = "fleet_sync",   section = "fleet",    who = "member", cmd = "/bt chat", actions = { "fleet_sync" } },
  { id = "sign",         section = "officers", who = "officer", cmd = "/bt authority  -  /bt officers publish", actions = { "authority", "officers_publish" } },
  { id = "renew",        section = "officers", who = "officer", cmd = "/bt officers", actions = { "officers_status", "officers_publish" } },
  { id = "resign",       section = "officers", who = "officer", cmd = "/bt officers", actions = { "officers_status", "officers_publish" } },
  { id = "key",          section = "officers", who = "officer", cmd = "/bt authority", actions = { "authority" } },
  { id = "rank",         section = "officers", who = "officer", actions = { "captains_cabin" } },
  { id = "announce",     section = "announce", who = "officer", actions = { "announce", "test_banner" } },
  { id = "seal",         section = "announce", who = "both", actions = { "test_banner" } },
  { id = "bank_read",    section = "bank",     who = "officer", cmd = "/bt bank check", actions = { "bank_log" } },
  { id = "bank_audit",   section = "bank",     who = "officer", cmd = "/bt bank log", actions = { "bank_log" } },
  { id = "vault",        section = "bank",     who = "both", cmd = "/bt vault", actions = { "vault" } },
  { id = "donors",       section = "bank",     who = "both", cmd = "/bt bank", actions = { "bank_board" } },
  { id = "unlinked",     section = "links",    who = "officer", cmd = "/bt alts", actions = { "unlinked" } },
  { id = "notes",        section = "links",    who = "officer", actions = { "unlinked" } },
  { id = "departures",   section = "links",    who = "officer", actions = { "departures", "unlinked" } },
  { id = "rankbymain",   section = "links",    who = "officer", actions = { "rules" } },
  { id = "crew_sync",    section = "crew",     who = "officer", cmd = "/bt members", actions = { "crew" } },
  { id = "my_chars",     section = "chars",    who = "member", cmd = "/bt main", actions = { "my_chars" } },
  { id = "relog",        section = "chars",    who = "member", cmd = "/bt main debug", actions = { "my_chars" } },
  { id = "crew",         section = "crew",     who = "member", cmd = "/bt members", actions = { "crew" } },
  { id = "chat",         section = "chat",     who = "both" },
  { id = "rivals",       section = "rivals",     who = "both", cmd = "/bt rivals", actions = { "rivals" } },
  { id = "grudgekeeper", section = "rivals",     who = "both", cmd = "/bt grudges", actions = { "grudges" } },
  { id = "bountynews",   section = "rivals",     who = "both", cmd = "/bt bounty" },
  { id = "bountypay",    section = "rivals",     who = "both", cmd = "/bt unpaid", actions = { "unpaid" } },
  { id = "hunters",      section = "rivals",     who = "both", cmd = "/bt hunters", actions = { "hunters" } },
  { id = "gowcalendar",  section = "announce",   who = "officer", cmd = "/bt musters calendar", actions = { "gow_events" } },
  -- Spoils of War: the raid leader's manual (Iron Lords and officers), and the raiders'
  { id = "spoils_setup",  section = "spoils", who = "leader", cmd = "/bt spoils", actions = { "spoils_admin" } },
  { id = "spoils_raid",   section = "spoils", who = "leader", cmd = "/bt loot", actions = { "loot_example" } },
  { id = "spoils_adjust", section = "spoils", who = "leader", actions = { "spoils" } },
  { id = "spoils_export", section = "spoils", who = "leader", cmd = "/bt spoils export", actions = { "spoils_export" } },
  { id = "spoils_points", section = "spoils", who = "both", actions = { "spoils" } },
  { id = "spoils_roll",   section = "spoils", who = "both", actions = { "loot_example" } },
  { id = "spoils_try",    section = "spoils", who = "both", cmd = "/bt spoils example", actions = { "spoils_example", "loot_example" } },
}
local byId = {}
for _, e in ipairs(ENTRIES) do byId[e.id] = e end

-- ---------------------------------------------------------------------------
--  What needs doing now: { text, entry id, action }
-- ---------------------------------------------------------------------------
local DAY = 86400
local function bst() return type(BT.Trust)=="table" and BT.Trust.Enabled() end
function H.Pending(officer)
  local out = {}
  local O = BT.Officers
  if officer and bst() and type(BT.TrustSetup)=="table" and type(BT.TrustSetup.Role)=="function" and type(BT.TrustSetup.State)=="function" and BT.TrustSetup.Role() and not BT.TrustSetup.State().ready then
    out[#out+1]={text=L.hb_p_bst_setup,entry="bst_setup"}
  end
  if officer and BT.HasSisterGuild() and not bst() then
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
    if type(BT.Ranks) == "table" and BT.Ranks.MainRankReviews then
      for _, review in ipairs(BT.Ranks.MainRankReviews()) do
        out[#out + 1] = { entry = "rankbymain", member = review.name, review = review,
          text = BT.Lf("hb_p_rank_review", review.name, review.current, BT.Short(review.main), review.expected) }
      end
    end
  end
  if officer and BT.Bank.Available() then
    local d = BT.Bank.Data(BT.GuildName())
    local read = d and d.readAt
    if not read or BT.Now() - read > 7 * DAY then out[#out + 1] = { text = L.hb_p_bank, entry = "bank_read" } end
  end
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
-- Search and dismissed notice keys use plain text. Tint only the two
-- rank labels when rendering the list and the selected title.
function H.ReviewText(review)
  return BT.Lf("hb_p_rank_review",review.name,UI.RankLabel(review.current),
    BT.Short(review.main),UI.RankLabel(review.expected,nil,"Blacktide"))
end

local function newHandbook(parent)
local win, list, search, title, body, cmdLine, actBtns
local mode = "member"
local sectionFilter

-- officers see everything; members their own topics
local function visible(e)
  if e.id=="bst_setup" then return mode=="officer" and type(BT.TrustSetup)=="table" and type(BT.TrustSetup.Role)=="function" and BT.TrustSetup.Role()~=nil end
  if bst() and (e.id=="sign" or e.id=="renew" or e.id=="resign" or e.id=="key") then return false end
  if mode == "officer" or e.who == "both" then return true end
  -- the raid leader's topics: Iron Lords too (and officers, above)
  if e.who == "leader" then return BT.RaidTeams and BT.RaidTeams.CanAdminister and BT.RaidTeams.CanAdminister() or false end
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
    if hit(p.text, b) then
      shownP[#shownP + 1] = { kind = "pending", text = p.review and H.ReviewText(p.review) or p.text, e = e, member = p.member }
    end
  end
  out[#out + 1] = { kind = "head", text = L.hb_s_pending }
  if #shownP == 0 then out[#out + 1] = { kind = "ok", text = L.hb_all_good } end
  for _, r in ipairs(shownP) do out[#out + 1] = r end
  if mode=="officer" and BT.Quarterdeck and BT.Quarterdeck.NoticeCount("handbook")>0 then
    out[#out+1]={kind="dismiss",text=L.dismiss_notification}
  end
  for _, s in ipairs(SECTIONS) do
    local items = {}
    for _, e in ipairs(ENTRIES) do
      if (not sectionFilter or s==sectionFilter) and e.section == s and visible(e) then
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
    body:SetText(it and (it.kind=="ok" and L.hb_all_good_b or it.kind=="dismiss" and L.dismiss_notification_help) or "")
    cmdLine:SetText("")
    return
  end
  local t, b = textOf(e)
  title:SetText(it.kind == "pending" and it.text or t)
  body:SetText(b)
  cmdLine:SetText(e.cmd and ("|cff978f9a" .. BT.Lf("hb_cmd", e.cmd) .. "|r") or "")
  if it.member then
    local btn = actBtns[1]
    btn:SetLabel(L.hb_a_review_rank)
    btn.run = function()
      if BT.Ranks.OpenMainRankReview(it.member) and not parent then win:Hide() end
    end
    btn:Show()
    return
  end
  for i, a in ipairs(e.actions or {}) do
    local def, btn = ACTIONS[a], actBtns[i]
    if def and btn then
      btn:SetLabel(L[def[1]] or def[1])
      btn.run = def[2]
      btn:Show()
    end
  end
end

local function refresh()
  if not win or not win:IsShown() then return end
  if parent then mode=BT.IsOfficerSelf() and "officer" or "member" end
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
  if mode=="officer" and not BT.IsOfficerSelf() then return end
  if b and b:IsShown() and b.run then b.run() end
end

local function open(asOfficer)
  if not BT.db then return end
  mode = (asOfficer and BT.IsOfficerSelf()) and "officer" or "member"
  if not win then
    if parent then
      win=CreateFrame("Frame",nil,parent)
      win:SetAllPoints(parent)
      win.ctx={}
    else
      win=UI.Window("BlacktideHandbookFrame",900,580,nil,{plaqueW=320})
      win.hintFn=function() return L.hint_handbook end
    end
    local c=parent and win or win.content
    local left=parent and 280 or 340
    local detail=parent and 446 or 510
    search = UI.EditBox(c, left-40, 24)
    search:SetPoint("TOPLEFT", 0, 0)
    UI.Placeholder(search, "hb_search",function()
      local items={{text=L.clear,onClick=function() sectionFilter=nil;search:SetText("");refresh() end}}
      for _,section in ipairs(SECTIONS) do
        for _,e in ipairs(ENTRIES) do
          if e.section==section and visible(e) then
            items[#items+1]={text=L["hb_s_"..section],onClick=function() sectionFilter=section;refresh() end}
            break
          end
        end
      end
      UI.Menu(L.menu_filters,items)
    end)
    search:SetScript("OnTextChanged", function() refresh() end)
    list = UI.VList(c, {
      rows = 16, rowH = 26, width = left-20,
      cols = { { x = 8, w = left-40 } },
    })
    list.frame:SetPoint("TOPLEFT", 0, -32)
    list.canSelect = function(it) return it.kind ~= "head" end
    list.render = function(row, it)
      if it.kind == "head" then
        row.headBg:Show()
        row.cols[1]:SetText("|cffe3d8c4" .. it.text .. "|r")
      elseif it.kind == "pending" then
        row.cols[1]:SetText("|cffb89a62! |r" .. it.text)
      elseif it.kind == "dismiss" then
        UI.DismissRow(row,it.text)
      elseif it.kind == "ok" then
        row.cols[1]:SetText("|cff6fae8f" .. it.text .. "|r")
      else
        row.cols[1]:SetText("   " .. it.text)
      end
    end
    list.onSelect = function(it) show(it) end
    local function dismiss(it)
      if it and it.kind=="dismiss" and BT.Quarterdeck then
        BT.Quarterdeck.DismissNotice("handbook"); refresh(); return true
      end
    end
    list.onClick = function(it) if not dismiss(it) then show(it) end end
    list.onActivate = function(it) if not dismiss(it) then run(1) end end

    -- the answer
    title = UI.Text(c, BT.Font("GameFontNormalLarge"))
    title:SetPoint("TOPLEFT", left, -2)
    title:SetWidth(detail)
    title:SetJustifyH("LEFT")
    body = UI.Text(c, BT.Font("GameFontHighlight"))
    body:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
    body:SetWidth(detail)
    body:SetJustifyH("LEFT")
    body:SetJustifyV("TOP")
    body:SetSpacing(3)
    cmdLine = UI.Text(c, BT.Font("GameFontHighlightSmall"))
    cmdLine:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", left, parent and 68 or 52)
    cmdLine:SetWidth(detail)
    cmdLine:SetJustifyH("LEFT")
    actBtns = {}
    for i = 1, 2 do
      local b = UI.Button(c, parent and 214 or 220, 26, nil, function() run(i) end)
      if parent then UI.OfficerAction(b) end          -- (the Officer's Handbook in War Council)
      b:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", left + (i - 1) * (parent and 222 or 232), parent and 30 or 14)
      b:SetPadKey(i == 1 and "PAD3" or "PAD4")
      b:Hide()
      actBtns[i] = b
    end

    win.ctx.onAction = function(action)
      local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
      if action == "BACK" then if f then f:ClearFocus() elseif not parent then win:Hide() end return end
      if action == "ALT" then run(1) return end
      if action == "ALT2" then run(2) return end
      if action == "MENU" then search:SetFocus() return end
      list:HandleAction(action)
    end
  end
  if not parent then
    win.title:SetText(mode == "officer" and L.hb_title_officer or L.hb_title_member)
    win:Show()
    win:Raise()
  end
  list.sel = 1
  refresh()
  return win
end
return {open=open,refresh=refresh}
end
local standalone=newHandbook()
function H.Open(asOfficer) standalone.open(asOfficer) end
function H.Refresh() standalone.refresh(); if H.embedded then H.embedded.refresh() end end
function H.BuildOfficer(parent)
  H.embedded=newHandbook(parent)
  local f=H.embedded.open(true)
  f.Refresh=H.embedded.refresh
  f.onAction=f.ctx.onAction
  f:Hide()
  return f
end

-- what the Quarterdeck card shows: how many things need doing
function H.PendingCount() return #H.Pending(BT.IsOfficerSelf()) end

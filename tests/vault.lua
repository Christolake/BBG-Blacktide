-- Guild vault (the real Vault.lua) against a pretend guild bank: what is saved,
-- when an empty tab is believed, and what the window's list and search give.
local now, timers, handlers, prints = 1800000000, {}, {}, {}
local frames, currentGuild = {}, "Blacktide"
local old = {}
local function global(k, v) old[k] = { _G[k] }; _G[k] = v end

local function widget(kind)
  local w = { kind = kind, shown = true, scripts = {} }
  w.IsVisible = function(s) return s.shown end
  w.IsShown = w.IsVisible
  w.Show = function(s) s.shown = true end
  w.Hide = function(s) s.shown = false; if rawget(s.scripts, "OnHide") then s.scripts.OnHide(s) end end
  w.SetShown = function(s, v) s.shown = not not v end
  w.SetText = function(s, t) s.text = t end
  w.GetText = function(s) return rawget(s, "text") or "" end
  w.SetLabel = w.SetText
  w.SetScript = function(s, e, f) s.scripts[e] = f end
  w.HookScript = w.SetScript
  return setmetatable(w, { __index = function() return function() end end })
end
local list
local UI = { colors = setmetatable({}, { __index = function() return { 1, 1, 1 } end }) }
function UI.Window(name) local w = widget("window"); w.name, w.content, w.ctx = name, widget("frame"), {}; frames.win = w; return w end
function UI.EditBox() frames.search = widget("edit"); return frames.search end
function UI.Button(_, _, _, _, click) local b = widget("button"); b.click = click; frames.tab = b; return b end
function UI.Text() return widget("text") end
function UI.Placeholder() end
function UI.VList() list = widget("list"); list.frame, list.rows, list.offset = widget("frame"), {}, 0
  list.SetData = function(s, d) s.data = d end
  list.HandleAction = function(s, a) s.action = a end
  return list end

local V, BT
local function fresh()
  timers, handlers = {}, {}
  BT = {
    UI = UI, L = setmetatable({}, { __index = function(_, k) return k end }), db = BT and BT.db or {}, me = "Niknak",
    Lf = function(k, ...) return k .. "(" .. table.concat({ ... }, ",") .. ")" end,
    On = function(e, f) handlers[e] = f end,
    After = function(s, f) timers[#timers + 1] = { at = now + s, f = f } end,
    Now = function() return now end, GuildName = function() return currentGuild end,
    Clip = function(s, n) return tostring(s):sub(1, n) end, Print = function(s) prints[#prints + 1] = s end,
    FullName = function(n) return n .. " Padiwak" end, Font = function(f) return f end,
    Bounty = { Ago = function(t) return tostring(now - t) end },
  }
  assert(loadfile("Vault.lua"))("Blacktide", BT)
  V = BT.Vault
end
local function pass(seconds)
  local stop = now + seconds
  while true do
    local best
    for i, t in ipairs(timers) do if t.at <= stop and (not best or t.at < timers[best].at) then best = i end end
    if not best then break end
    local t = table.remove(timers, best)
    now = math.max(now, t.at)
    t.f()
  end
  now = stop
end

-- the pretend bank: the server's tabs, and what this client has been sent
local function link(id, name) return "|cffffffff|Hitem:" .. id .. "::::|h[" .. name .. "]|h|r" end
local LINEN, WOOL, ORE = link(2589, "Linen Cloth"), link(2592, "Wool Cloth"), link(2770, "Copper Ore")
local server, sent, asks, silent = nil, {}, {}, {}
local function bank()
  server = {
    { name = "Cloth", view = true, slots = { [1] = { LINEN, 20 }, [2] = { LINEN, 5 }, [98] = { WOOL, 1 } } },
    { name = "Officers", view = false, slots = { [1] = { ORE, 10 } } },
    { name = "Mining", view = true, slots = { [3] = { ORE, 7 } } },
    { name = "", view = true, slots = {} },
  }
  sent, asks, silent = {}, {}, {}
end
global("MAX_GUILDBANK_SLOTS_PER_TAB", nil)
global("GetNumGuildBankTabs", function() return #server end)
global("GetCurrentGuildBankTab", function() return 3 end)
global("GetGuildBankTabInfo", function(t) local s = server[t]; return s.name, 100 + t, s.view end)
global("QueryGuildBankTab", function(t)
  asks[#asks + 1] = t
  if silent[t] then return end
  BT.After(0.2, function() sent[t] = true; handlers.GUILDBANKBAGSLOTS_CHANGED() end)
end)
global("GetGuildBankItemInfo", function(t, s) local i = sent[t] and server[t].slots[s]; if i then return 55, i[2] end end)
global("GetGuildBankItemLink", function(t, s) local i = sent[t] and server[t].slots[s]; return i and i[1] or nil end)
global("GameTooltip", widget("tooltip"))
global("Enum", { PlayerInteractionType = { GuildBanker = 10 } })
global("issecretvalue", nil)
local function visitBank(seconds) handlers.GUILDBANKFRAME_OPENED(); pass(seconds or 30) end
local function leave() handlers.GUILDBANKFRAME_CLOSED() end
local function find(rows, name) for _, r in ipairs(rows) do if r.name == name then return r end end end
local function t(ok, what) check(ok, "vault: " .. what) end

fresh(); bank()
t(V.Available() and #V.Rows("Blacktide") == 0 and V.Summary("Blacktide") == "vault_never", "nothing before the first visit")
visitBank(); handlers.PLAYER_INTERACTION_MANAGER_FRAME_SHOW(nil, 10); pass(5)
t(table.concat(asks, ",") == "3,1,4", "asks once for each tab I may view, the open one first: " .. table.concat(asks, ","))
local rows = V.Rows("Blacktide")
t(#rows == 3 and find(rows, "Linen Cloth").n == 25 and find(rows, "Wool Cloth").n == 1, "stacks of an item add up, to the last slot")
t(not find(V.Rows("Blacktide", 2), "Copper Ore") and BT.db.vault.Blacktide.tabs[2] == nil, "a tab I may not view is never saved")
t(rows[1].name == "Linen Cloth" and rows[3].tabName == "Mining", "in the bank's order, then by name")
local tabs = V.Tabs("Blacktide")
t(#tabs == 3 and tabs[3].name == "vault_tab_n(4)" and #BT.db.vault.Blacktide.tabs[4].items == 0, "an empty tab without a name is saved as empty")
t(V.Summary("Blacktide"):find("Niknak Padiwak", 1, true) ~= nil, "says who saw it")
t(#V.Rows("Blacktide", nil, "CLOTH linen") == 1 and #V.Rows("Blacktide", nil, "mining") == 1 and #V.Rows("Blacktide", nil, "%a") == 0, "search: every word, item or tab, plain text")
t(#V.Rows("blacktide") == 3 and #V.Rows("The Tide Rises") == 0, "each guild has its own")

-- the same item, whatever the link says about this copy of it
do
  local keep = server[1].slots
  local function link(s, name) return "|cff0070dd|Hitem:" .. s .. "|h[" .. name .. "]|h|r" end
  server[1].slots = {
    { link("7085::::::::20:::::", "Pattern"), 1 }, { link("7085:0:0:0:0:0:0:771:60:70::11", "Pattern"), 1 },
    { link("7085::::::::20::::::Player-7057-00AA9014:", "Pattern"), 1 },
    { link("9000::::::-5:771:60", "Belt"), 1 }, { link("9000::::::-5:772:60", "Belt"), 1 },
    { link("9000:22:::::::60", "Belt"), 1 }, { link("9001::::::::60", "Belt"), 1 } }
  handlers.GUILDBANKBAGSLOTS_CHANGED(); pass(3)
  local got = V.Rows("Blacktide", 1)
  t(find(got, "Pattern").n == 3, "copies of one item add up though their links differ")
  t(#got == 5, "another suffix roll, enchantment or item stays apart: " .. #got)
  server[1].slots = keep; handlers.GUILDBANKBAGSLOTS_CHANGED(); pass(3)
end

-- while I look
server[1].slots[2] = nil; handlers.GUILDBANKBAGSLOTS_CHANGED(); pass(3)
t(find(V.Rows("Blacktide"), "Linen Cloth").n == 20, "a withdrawal while the bank is open is seen")
server[3].slots = {}; handlers.GUILDBANKBAGSLOTS_CHANGED(); pass(3)
t(#V.Rows("Blacktide", 3) == 0, "the last item taken: the tab is empty")
leave()
local at, first = BT.db.vault.Blacktide.at, BT.db.vault.Blacktide.tabs[1].at
server[1].slots = {}; handlers.GUILDBANKBAGSLOTS_CHANGED(); pass(10)
t(BT.db.vault.Blacktide.at == at and #V.Rows("Blacktide", 1) == 2, "away from the bank nothing is read")

-- a tab with no answer keeps its snapshot; one left early too
fresh(); bank(); silent[1] = true; visitBank()
t(#V.Rows("Blacktide", 1) == 2 and BT.db.vault.Blacktide.tabs[1].at == first, "no answer: the older snapshot stays, with its own date")
t(#V.Rows("Blacktide", 3) == 1 and BT.db.vault.Blacktide.tabs[3].at > at, "and the next tabs are still read")
leave(); bank(); local before = #asks
handlers.GUILDBANKFRAME_OPENED(); pass(0.5); leave(); pass(10)
t(#asks == before, "closed at once: nothing is asked")
handlers.GUILDBANKFRAME_OPENED(); pass(1.1); leave(); server[1].slots = {}; pass(20)
t(#V.Rows("Blacktide", 1) == 2, "closed half way: no half-read tab is saved")

-- an answer that arrives before its contents is read again
fresh(); bank()
local real = QueryGuildBankTab
QueryGuildBankTab = function(tab) asks[#asks + 1] = tab
  BT.After(0.1, function() handlers.GUILDBANKBAGSLOTS_CHANGED() end)
  BT.After(1, function() sent[tab] = true end) end
visitBank()
t(#V.Rows("Blacktide", 1) == 2 and #V.Rows("Blacktide", 3) == 1, "an answer without contents is read a second time")
QueryGuildBankTab = real; leave()

-- not named yet, secret values, fewer tabs
fresh(); bank(); server[1].slots[5] = { nil, 1 }; visitBank()
t(#V.Rows("Blacktide", 1) == 2 and V.Summary("Blacktide", 1):find("vault_missing(1)", 1, true) ~= nil, "a slot that can't be read is counted, not hidden")
leave(); fresh(); bank()
issecretvalue = function(v) return v == WOOL end; visitBank(); issecretvalue = nil
t(not find(V.Rows("Blacktide", 1), "Wool Cloth") and find(V.Rows("Blacktide", 1), "Linen Cloth") ~= nil, "a secret value is never kept")
leave(); bank(); server[4] = nil; visitBank()
t(#V.Tabs("Blacktide") == 2, "a tab that no longer exists goes"); leave()

-- the window
V.Slash("")
t(frames.win.name == "BlacktideVaultFrame" and #list.data == 3 and frames.tab.text == "vault_tab_btn(vault_all)", "/bt vault opens the list")
frames.win.ctx.onAction("RIGHT"); t(#list.data == 2 and frames.tab.text == "vault_tab_btn(Cloth)", "right: the first tab")
frames.win.ctx.onAction("LEFT"); frames.win.ctx.onAction("LEFT"); t(#list.data == 1 and list.data[1].tab == 3, "left wraps round to the last")
frames.win.ctx.onAction("ALT2"); t(#list.data == 3, "and back to every tab")
frames.search.text = "wool"; frames.search.scripts.OnTextChanged(); t(#list.data == 1, "typing narrows it")
frames.search.text = "zzz"; frames.search.scripts.OnTextChanged(); t(#list.data == 0 and frames.win.empty.text == "vault_no_match" and frames.win.empty.shown, "no match says so")
frames.win.ctx.onAction("DOWN"); t(list.action == "DOWN", "the pad moves the list")
frames.win.ctx.onAction("BACK"); t(not frames.win.shown, "B closes it")
currentGuild = nil; V.Slash(""); t(prints[#prints] == "vault_no_guild" and not frames.win.shown, "without a guild it says so"); currentGuild = "Blacktide"

-- a client that lacks the functions
QueryGuildBankTab = nil; fresh(); BT.db = {}; handlers.GUILDBANKFRAME_OPENED(); pass(10)
t(not V.Available() and BT.db.vault == nil, "without the game's functions nothing happens")
V.Slash("check"); t(prints[#prints]:find("missing: QueryGuildBankTab", 1, true) ~= nil, "/bt vault check names what is missing")
V.Open(); t(frames.win.empty.text == "vault_unavailable", "and the window says it")

for k, v in pairs(old) do _G[k] = v[1] end

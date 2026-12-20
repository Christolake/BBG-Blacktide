-- Call for help after a PvP death (the real HelpCall.lua): who may send one,
-- what the others see, and the death window's buttons.
local noop = function() end
local frames = {}
local function frame()
  local f = { shown = false, scripts = {} }
  frames[#frames + 1] = f
  return setmetatable(f, { __index = function(t, k)
    if k == "Show" then return function(s) if not s.shown then s.shown = true; if s.scripts.OnShow then s.scripts.OnShow(s) end end end end
    if k == "Hide" then return function(s) if s.shown then s.shown = false; if s.scripts.OnHide then s.scripts.OnHide(s) end end end end
    if k == "SetShown" then return function(s, v) s.shown = not not v end end
    if k == "IsShown" then return function(s) return s.shown end end
    if k == "SetText" then return function(s, v) s.text = v end end
    if k == "GetText" then return function(s) return s.text end end
    if k == "SetScript" then return function(s, name, fn) s.scripts[name] = fn end end
    if k == "SetAlpha" then return function(s, a) s.alpha = a end end
    if k == "SetFocused" then return function(s, on) s.focused = on end end
    if k == "Click" then return function(s) s.onClick() end end
    if k == "Enable" then return function(s) s.disabled = false end end
    if k == "Disable" then return function(s) s.disabled = true end end
    return noop
  end })
end
local oldCF = CreateFrame
CreateFrame = function() return frame() end
local padStack, padFocus = {}, false
local old = { GetTime = GetTime, UnitClass = UnitClass, UnitLevel = UnitLevel, IsInInstance = IsInInstance, C_Map = C_Map, GetRealZoneText = GetRealZoneText }
local now = 1000
GetTime = function() return now end
UnitClass = function() return "Paladin", "PALADIN" end
UnitLevel = function() return 40 end
IsInInstance = function() return false end
GetRealZoneText = function() return "Ashenvale" end
C_Map = { GetBestMapForUnit = function() return 1440 end,
  GetPlayerMapPosition = function() return { x = 0.4321, y = 0.5678 } end }

local handlers, sent, pushed, pins, printed = {}, {}, {}, {}, {}
local evs = {}
local budget = {}
local bt = setmetatable({
  db = {}, me = "Demo", roster = { Mate = {} },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k, ...) return k .. ":" .. table.concat({ ... }, ",") end,
  Short = function(n) return (tostring(n):gsub("%-.*$", "")) end,
  IsMe = function(n) return n == "Demo" end,
  InGuild = function() return true end,
  GuildName = function() return "Blacktide" end,
  HasSisterGuild = function() return true end,
  IsSisterGuild = function(g) return g == "The Tide Rises" end,
  GuildCfgByName = function(g) if g == "The Tide Rises" then return { displayName = "The Tide Rises" } end end,
  PlayerTag = function(n) return "<" .. tostring(n) .. ">" end,
  Print = function(s) printed[#printed + 1] = s end,
  After = noop, On = function(e, f) evs[e] = f end, Font = function(f) return f end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
  Alerts = { Push = function(a) pushed[#pushed + 1] = a end },
  Bounty = { Lookup = function() return { class = "ROGUE", level = 38 } end },
  Roleplay = {},
  GamePad = {
    Push = function(ctx) padStack[#padStack + 1] = ctx end,
    Pop = function(ctx) for i = #padStack, 1, -1 do if padStack[i] == ctx then table.remove(padStack, i) end end end,
    HasFocus = function() return padFocus end, UIActive = function() return true end,
    ReturnKey = function() return "PADBACK" end,
  },
  GuildMap = { SetHelp = function(name, map, x, y, info) pins[#pins + 1] = { name = name, map = map, x = x, y = y, info = info } end },
  UI = {
    EdgeBackdrop = function() return {} end, colors = { border = { 1, 1, 1 } },
    PadText = function(s) return s end, PadIcon = function(k) return "<" .. k .. ">" end,
    Text = function() return frame() end,
    Button = function(_, _, _, key, fn) local b = frame(); b.key, b.onClick, b.shown = key, fn, true; return b end,
    AddFocus = noop,
  },
}, { __index = function() return noop end })
bt.Comms = {
  On = function(k, fn) handlers[k] = fn end,
  Broadcast = function(kind, ...) sent[#sent + 1] = { "GUILD", kind, ... } end,
  Fleet = function(kind, ...) sent[#sent + 1] = { "FLEET", kind, ... } end,
}
assert(loadfile("Security.lua"))("Blacktide", bt)
bt.Security.Budget = function(key, n) budget[key] = (budget[key] or 0) + 1; return budget[key] <= n end
assert(loadfile("HelpCall.lua"))("Blacktide", bt)
local H = bt.HelpCall

-- the death window: Ask for help only, then with the poster too
H.OnDeath({ killer = "Grimgor", zone = "Ashenvale" })
local win
for _, f in ipairs(frames) do if rawget(f, "ctx") then win = f end end
assert(win and win.shown, "the window opens after a PvP death")
local ask, bounty, close
for _, f in ipairs(frames) do
  local k = rawget(f, "key")
  if k == "help_ask" then ask = f elseif k == "help_bounty" then bounty = f elseif k == "help_close" then close = f end
end
assert(ask.shown and not bounty.shown and close.shown, "no streak yet: Ask for help and Close")
assert(#sent == 0, "nothing is sent on its own")
-- small, see-through, and it never takes the controller by itself
assert(win.ctx.passive == true and padStack[#padStack] == win.ctx and win.ctx.frame == win, "the controller: a passive window (GamePad.lua)")
assert(not ask.focused and win.pad.text == "<PADBACK> help_focus", "unfocused: no button lit, the hint says how to reach it")
win.scripts.OnUpdate(win, 1)
assert(win.alpha < 1, "see-through while nobody uses it")
padFocus = true
win.scripts.OnUpdate(win, 1)
assert(win.alpha == 1 and ask.focused and win.pad.text == "hint_helpcall", "with the controller on it: solid, the first button lit")
padFocus = false

-- Ask for help: guild and Company, with my position to 1 % of the map
win.ctx.onAction("ACCEPT")
assert(#sent == 2 and sent[1][1] == "GUILD" and sent[2][1] == "FLEET" and sent[1][2] == "HLP", "the call goes to the guild and the Company")
local f = sent[1]
assert(f[3] == "Ashenvale" and f[4] == 1440 and f[5] == 4300 and f[6] == 5700 and f[7] == "Grimgor" and f[10] == "PALADIN" and f[11] == 40,
  "zone, map, rounded position, killer, my class and level")
assert(ask.disabled, "the button is spent")
H.OnDeath({ killer = "Grimgor", zone = "Ashenvale" })
H.Send()
assert(#sent == 2 and printed[#printed]:find("^help_wait"), "one call a minute")
now = now + 61

-- the streak: Create bounty opens the poster
local poster
bt.Roleplay = { OfferAutoBounty = function(info) poster = info end }
H.OnDeath({ killer = "Grimgor", zone = "Ashenvale", bounty = { target = "Grimgor", class = "ROGUE" } })
assert(bounty.shown, "after the streak: Create bounty too")
bounty:Click()
assert(poster and poster.target == "Grimgor" and not win.shown, "Create bounty opens the WANTED poster")
H.OnDeath({ killer = "Grimgor", zone = "Ashenvale" })
win.ctx.onAction("BACK")
assert(not win.shown and #padStack == 0, "B closes the window and gives the controller back")

-- fewer than three deaths in a row to the same enemy: no window at all
H.OnDeath({ killer = "Grimgor", zone = "Ashenvale" })
assert(win.shown, "a death that may ask for help opens the window")
H.OnDeath({ killer = "Skarn", zone = "Ashenvale", help = false })
assert(not win.shown, "not enough deaths to this enemy: no window, an older one closes")
assert(H.Send() == false, "and nothing can be sent for that death")
-- the zone's bounty streak without the help streak: Create bounty only
H.OnDeath({ killer = "Skarn", zone = "Ashenvale", help = false, bounty = { target = "Grimgor", class = "ROGUE" } })
assert(win.shown and not ask.shown and bounty.shown and close.shown, "the poster is still offered, without Ask for help")
H.OnDeath({ killer = "Grimgor", zone = "Ashenvale", help = true })
assert(win.shown and ask.shown and not bounty.shown, "the third death in a row: Ask for help is back")
win.ctx.onAction("BACK")

-- receiving: a guildmate, a verified Company member; never a stranger or myself
handlers.HLP("Mate", "GUILD", "x", "Ashenvale", 1440, 4300, 5700, "Grimgor", "ROGUE", 38, "MAGE", 30)
assert(#pushed == 1 and pushed[1].kind == "help" and pushed[1].text:find("Grimgor", 1, true) and pushed[1].guild == nil, "a guildmate's call: a banner")
assert(#pins == 1 and pins[1].map == 1440 and math.abs(pins[1].x - 0.43) < 1e-9 and pins[1].info.killer == "Grimgor", "... and a skull on the map")
handlers.HLP("Stranger", "GUILD", "x", "Ashenvale", 1440, 4300, 5700, "Grimgor", "ROGUE", 38, "MAGE", 30)
handlers.HLP("Demo", "GUILD", "x", "Ashenvale", 1440, 4300, 5700, "Grimgor", "ROGUE", 38, "MAGE", 30)
assert(#pushed == 1, "not from outside the guild, not my own echo")
bt.Comms.fromChannel, bt.Comms.fromVerified, bt.Comms.fromOwn, bt.Comms.fromGuild = "fleet", true, false, "The Tide Rises"
handlers.HLP("Tide", "CHANNEL", "x", "Ashenvale", 0, -1, -1, "", "", 0, "WARRIOR", 25)
assert(#pushed == 2 and pushed[2].guild == "The Tide Rises" and pushed[2].text:find("^help_text_nokiller") and #pins == 1,
  "a Company member's call: their guild's tag; no killer, no position, no skull")
bt.Comms.fromVerified = false
handlers.HLP("Fake", "CHANNEL", "x", "Ashenvale", 0, -1, -1, "", "", 0, "WARRIOR", 25)
assert(#pushed == 2, "not from an unverified sender on the channel")
bt.Comms.fromVerified = true
handlers.HLP("Tide", "CHANNEL", "x", "Ashenvale", 0, -1, -1, "", "", 0, "WARRIOR", 25)
handlers.HLP("Tide", "CHANNEL", "x", "Ashenvale", 0, -1, -1, "", "", 0, "WARRIOR", 25)
assert(#pushed == 3, "at most two calls per sender in two minutes")
handlers.HLP("Mate", "GUILD", "x", "Ashenvale|cffff0000", 99999999, 50000, 5700, "Bad|Name", "rogue", 999, "MAGE", 30)
assert(#pushed == 4 and not pushed[4].text:find("|c", 1, true) and #pins == 1, "bad fields are cleaned or dropped")

-- the spot of the death, not where the button is pressed; a map pin in chat
now = now + 500
C_Map.GetPlayerMapPosition = function() return { x = 0.10, y = 0.20 } end
evs.PLAYER_DEAD()
C_Map.GetPlayerMapPosition = function() return { x = 0.90, y = 0.90 } end   -- (released: the ghost walks away)
now = now + 5
bt.HelpCall.OnDeath({ killer = "Grimgor", zone = "Hillsbrad Foothills" })
sent = {}
bt.Comms.Broadcast = function(kind, ...) sent[#sent + 1] = { "GUILD", kind, ... } end
local okSend = bt.HelpCall.Send()
assert(okSend and sent[1][4] == 1440 and sent[1][5] == 1000 and sent[1][6] == 2000, "the call carries where I died")
local link = bt.HelpCall.PinLink(1440, 1000, 2000)
assert(link:find("|Hworldmap:1440:1000:2000|h", 1, true) and link:find("help_pin_link", 1, true), "a map pin link")
bt.roster.Pal = {}
handlers.HLP("Pal", "GUILD", "x", "Hillsbrad Foothills", 1440, 1000, 2000, "Grimgor", "ROGUE", 38, "MAGE", 30)
assert(pushed[#pushed].chat and pushed[#pushed].chat:find("|Hworldmap:1440:1000:2000|h", 1, true)
  and not pushed[#pushed].text:find("|H", 1, true), "the chat line has the pin, the banner doesn't")

GetTime, UnitClass, UnitLevel, IsInInstance, C_Map, GetRealZoneText = old.GetTime, old.UnitClass, old.UnitLevel, old.IsInInstance, old.C_Map, old.GetRealZoneText
CreateFrame = oldCF
print("Call for help OK")

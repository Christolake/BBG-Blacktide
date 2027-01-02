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
local padStack, padFocus, padUI = {}, false, true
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
    HasFocus = function() return padFocus end, UIActive = function() return padUI end,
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
local registry,click=EventRegistry
EventRegistry={RegisterCallback=function(_,event,fn)assert(event=="SetItemRef");click=fn end}
bt.WhisperTarget=function(name)return name.."-Realm" end
assert(loadfile("HelpCall.lua"))("Blacktide", bt)
EventRegistry=registry
local H = bt.HelpCall

local function window()
  for _, f in ipairs(frames) do if rawget(f, "ctx") then return f end end
end
local function button(key)
  for _, f in ipairs(frames) do if rawget(f, "key") == key then return f end end
end

padUI = false                                          -- (mouse and keyboard first)
-- one death (or two): no window, no chat line, nothing to send
H.OnDeath({ killer = "Grimgor", zone = "Ashenvale", help = false, streak = 1 })
assert(not window() and #printed == 0, "no streak: no window and no chat line")
assert(H.Send() == false and #sent == 0 and printed[#printed] == "help_none", "/bt sos without a streak: nothing is sent")

-- the third death in a row: a chat line only, nothing sent on its own
H.OnDeath({ killer = "Grimgor", zone = "Ashenvale", help = true, streak = 3 })
assert(printed[#printed] == "help_prompt:3", "the chat line gives the count")
assert(not window() and #sent == 0, "chat only: no window, and nothing is sent on its own")

-- /bt sos: guild and Company, with my position to 1 % of the map
assert(H.Send() == true, "/bt sos sends the call")
assert(#sent == 2 and sent[1][1] == "GUILD" and sent[2][1] == "FLEET" and sent[1][2] == "HLP", "the call goes to the guild and the Company")
local f = sent[1]
assert(f[3] == "Ashenvale" and f[4] == 1440 and f[5] == 4300 and f[6] == 5700 and f[7] == "Grimgor" and f[10] == "PALADIN" and f[11] == 40,
  "zone, map, rounded position, killer, my class and level")
now = now + 61
assert(H.Send() == false and #sent == 2 and printed[#printed] == "help_none", "one call per death: /bt sos again sends nothing")
now = now - 61
H.OnDeath({ killer = "Grimgor", zone = "Ashenvale", help = true, streak = 4 })
H.Send()
assert(#sent == 2 and printed[#printed]:find("^help_wait"), "one call a minute")
now = now + 61
-- a death inside an instance ends an earlier suggestion
IsInInstance = function() return true end
H.OnDeath({ killer = "Grimgor", zone = "Warsong Gulch", help = true, streak = 5 })
IsInInstance = function() return false end
assert(H.Send() == false and #sent == 2 and printed[#printed] == "help_none", "inside an instance: no call, and the earlier one is gone")
-- a later death below the limit: the suggestion is gone
H.OnDeath({ killer = "Skarn", zone = "Ashenvale", help = false, streak = 1 })
assert(H.Send() == false and #sent == 2 and printed[#printed] == "help_none", "a death below the limit: nothing to call about")
-- the suggestion doesn't last
H.OnDeath({ killer = "Grimgor", zone = "Ashenvale", help = true, streak = 3 })
now = now + 301
assert(H.Send() == false and #sent == 2 and printed[#printed] == "help_none", "/bt sos long after the death: nothing is sent")

padUI = true                                           -- (the controller hints of the window below)
-- the zone's streak: the window, for the poster only
local poster
bt.Roleplay = { OfferAutoBounty = function(info) poster = info end }
H.OnDeath({ killer = "Grimgor", zone = "Ashenvale", bounty = { target = "Grimgor", class = "ROGUE" } })
local win, bounty, close = window(), button("help_bounty"), button("help_close")
local ask = button("help_ask")
assert(win and win.shown and bounty.shown and close.shown and not ask.shown, "the window: Create bounty and Close, no Ask for help")
-- small, see-through, and it never takes the controller by itself
assert(win.ctx.passive == true and padStack[#padStack] == win.ctx and win.ctx.frame == win, "the controller: a passive window (GamePad.lua)")
assert(not bounty.focused and win.pad.text == "<PADBACK> help_focus", "unfocused: no button lit, the hint says how to reach it")
win.scripts.OnUpdate(win, 1)
assert(win.alpha < 1, "see-through while nobody uses it")
padFocus = true
win.scripts.OnUpdate(win, 1)
assert(win.alpha == 1 and bounty.focused and win.pad.text == "hint_helpcall", "with the controller on it: solid, the first button lit")
padFocus = false
bounty:Click()
assert(poster and poster.target == "Grimgor" and not win.shown, "Create bounty opens the WANTED poster")
H.OnDeath({ killer = "Grimgor", zone = "Ashenvale", bounty = { target = "Grimgor", class = "ROGUE" } })
win.ctx.onAction("BACK")
assert(not win.shown and #padStack == 0, "B closes the window and gives the controller back")
H.OnDeath({ killer = "Grimgor", zone = "Ashenvale", bounty = { target = "Grimgor", class = "ROGUE" } })
H.OnDeath({ killer = "Skarn", zone = "Ashenvale" })
assert(not win.shown, "a later death with no poster closes the window")

-- with a controller: the call gets a button, since /bt sos can't be typed
now = now + 61
local before = #sent
H.OnDeath({ killer = "Skarn", zone = "Ashenvale", help = true, streak = 3 })
assert(printed[#printed] == "help_prompt:3" and win.shown and ask.shown and not bounty.shown and close.shown,
  "controller: the chat line, and a window with Ask for help")
assert(#sent == before, "still nothing sent on its own")
ask:Click()
assert(#sent == before + 2 and sent[#sent][2] == "HLP" and ask.disabled, "the button sends the call once")
win.ctx.onAction("BACK")
padUI = false
now = now + 61
H.OnDeath({ killer = "Skarn", zone = "Ashenvale", help = true, streak = 4 })
assert(not win.shown, "mouse and keyboard: chat only")
padUI = true

-- Eligibility can change between the suggestion and the command.
local nBefore = #sent
IsInInstance = function() return true end
assert(not H.Send() and #sent == nBefore, "entering an instance cancels the pending call")
IsInInstance = function() return false end
H.OnDeath({ killer = "Skarn", zone = "Ashenvale", help = true, streak = 5 })
bt.InGuild = function() return false end
assert(not H.Send() and #sent == nBefore, "leaving the guild cancels the pending call")
bt.InGuild = function() return true end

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
bt.HelpCall.OnDeath({ killer = "Grimgor", zone = "Hillsbrad Foothills", help = true, streak = 3 })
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

do
  local chat,party=C_ChatInfo,C_PartyInfo
  local replies,requests=0,0
  C_ChatInfo={SendChatMessage=function(msg,kind,_,target)
    assert(kind=="WHISPER" and target=="Pal-Realm" and msg=="sos_link_coming")
    replies=replies+1
  end}
  C_PartyInfo={RequestInviteFromUnit=function(name)assert(name=="Pal-Realm");requests=requests+1 end}
  local line=pushed[#pushed].chat
  local w=line:match("|H(addon:Blacktide:help:%d+:w:%d+)|h")
  local j=line:match("|H(addon:Blacktide:help:%d+:j:%d+)|h")
  assert(w and j)
  click(nil,w);click(nil,w);click(nil,j);click(nil,j)
  assert(replies==1 and requests==1)
  H.Preview()
  click(nil,pushed[#pushed].chat:match("|H(addon:Blacktide:help:%d+:w:%d+)|h"))
  assert(replies==1)
  now=now+301;click(nil,j)
  assert(printed[#printed]=="sos_link_expired")
  C_ChatInfo,C_PartyInfo=chat,party
end
GetTime, UnitClass, UnitLevel, IsInInstance, C_Map, GetRealZoneText = old.GetTime, old.UnitClass, old.UnitLevel, old.IsInInstance, old.C_Map, old.GetRealZoneText
CreateFrame = oldCF
print("Call for help OK")

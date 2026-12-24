-- Whispers to someone who went offline (stand-alone: the real Comms.lua)
local noop = function() end
local stub = function() return setmetatable({}, { __index = function() return noop end }) end
CreateFrame = stub
local clock = 100
GetTime = function() return clock end
GetNormalizedRealmName = function() if SIM_REALM then return "Realm" end end
GetRealmName = function() return SIM_REALM and "Realm" or "" end
ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
local tickers, sent, events, filters = {}, {}, {}, {}
C_Timer = { After = noop, NewTicker = function(s, fn) local t = { fn = fn, Cancel = function(self) self.dead = true end }; tickers[#tickers + 1] = t; return t end }
C_ChatInfo = { SendAddonMessage = function(prefix, msg, dist, target) sent[#sent + 1] = { dist = dist, target = target, msg = msg } end }
ChatFrame_AddMessageEventFilter = function(ev, fn) filters[ev] = fn end
local function tick(n) for _ = 1, n do for _, t in ipairs(tickers) do if not t.dead then t.fn() end end; clock = clock + 0.4 end end
BT = setmetatable({
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,   -- (Core.lua: a unit call, no secrets here)
  db = { versions = {} }, roster = {},
  Config = { addonPrefix = "BLKT", version = "1.3.0-beta4", community = { lobby = "BBGLobby" } },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Short = function(n) return (tostring(n):gsub("%-[^%-]*$", "")) end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
  InGuild = function() return true end,
  GuildName = function() return "Blacktide" end,
  RealOfficerSelf = function() return true end,
  SameGuild = function(a,b) return a~=nil and a==b end,
  Officers = { Full = function(n) return n end, CompanyOfficerGuild = function() return "Blacktide" end },
  On = function(ev, fn) events[ev] = fn end,
  Err = function(w, e) print("ERR", w, e) end,
}, { __index = function() return noop end })
assert(loadfile("Security.lua"))("Blacktide", BT)
assert(loadfile("Comms.lua"))("Blacktide", BT)
local C = BT.Comms
local function to(name) local n = 0; for _, s in ipairs(sent) do if s.target == name then n = n + 1 end end return n end

for i = 1, 50 do C.Paced("Gone Officer", 1, "XR", i) end
C.Paced("Still Here", 1, "XR", 1)
tick(3)
local before = to("Gone Officer")
check(before > 0, "gone: the officers' sync starts")
-- the game answers: not online
local msg = "No player named 'Gone Officer' is currently playing."
events.CHAT_MSG_SYSTEM(nil, msg)
check(filters.CHAT_MSG_SYSTEM(nil, "CHAT_MSG_SYSTEM", msg) == true, "gone: the game's 'not playing' answer to our own whisper is hidden")
tick(20)
check(to("Gone Officer") == before, "gone: nothing more is sent to someone who went offline (" .. to("Gone Officer") .. " of 51)")
check(to("Still Here") == 1, "gone: the others still get theirs")
C.Whisper("Gone Officer", "LS", 1)
tick(2)
check(to("Gone Officer") == before, "gone: for a minute, no new whisper to them either")
clock = clock + 120
C.Whisper("Gone Officer", "LS", 1)
tick(2)
check(to("Gone Officer") == before + 1, "gone: after a minute they can be whispered again")
check(filters.CHAT_MSG_SYSTEM(nil, "CHAT_MSG_SYSTEM", "No player named 'Somebody Else' is currently playing.") == false,
  "gone: the answer to a whisper the player typed is never hidden")
C.Whisper("Late Departure", "LS", 1)
tick(2)
local alternate = '"late departure" is not currently playing'
check(filters.CHAT_MSG_SYSTEM(nil, "CHAT_MSG_SYSTEM", alternate) and C.OnNotFound(alternate)
  and C.IsGone("Late Departure"), "gone: the short quoted offline notice is matched to a recent addon whisper")
check(not filters.CHAT_MSG_SYSTEM(nil, "CHAT_MSG_SYSTEM", '"Somebody Else" is not currently playing'),
  "gone: the alternate notice stays visible without a recent addon whisper")
BT.me="Hunter"
BT.AltClaims={CanSend=function(target,id,rev,at)
  return target=="Reviewer" and id=="abc" and rev==12 and at==34
end}
C.Whisper("Reviewer","BAC","abc",12,34,"Wanted","Alt","Zone")
C.Whisper("Reviewer","BAC","abc",13,34,"Wanted","Alt","Zone")
tick(3)
check(to("Reviewer")==1,"only the selected report can leave the queue")
C.Whisper("Reviewer","BAC","abc",12,34,"Wanted","Alt","Zone")
BT.me="Other"
tick(2)
check(to("Reviewer")==1,"switching characters cancels a queued report")
BT = nil

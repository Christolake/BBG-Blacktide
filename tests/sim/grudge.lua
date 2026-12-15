-- Working with Grudgekeeper (stand-alone: the real GrudgeLink.lua)
local noop = function() end
local stub = function() return setmetatable({}, { __index = function() return noop end }) end
CreateFrame = stub
C_Timer = { After = noop, NewTicker = stub }
GetTime = function() return 100 end
GetNormalizedRealmName = function() if SIM_REALM then return "Realm" end end
GetRealmName = function() return SIM_REALM and "Realm" or "" end
local NOW = 1800000000
local gkLoaded, sentOut, claims, printed = false, {}, {}, {}
C_AddOns = { IsAddOnLoaded = function(n) return n == "Grudgekeeper" and gkLoaded end }
C_ChatInfo = { RegisterAddonMessagePrefix = noop, SendAddonMessage = function(p, msg, dist) sentOut[#sentOut + 1] = { p = p, msg = msg, dist = dist } end }
local events = {}
local inWorld = true
BT = setmetatable({
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,   -- (Core.lua: a unit call, no secrets here)
  db = {}, roster = { Me = {}, Dale = {}, Zedra = {}, Rip = {} }, me = "Me",
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k) return k end,
  Now = function() return NOW end,
  Clip = function(s, n) s = tostring(s or ""); return s:sub(1, n) end,
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  Short = function(n) return (tostring(n):gsub("%-[^%-]*$", "")) end,
  IsMe = function(n) return n == "Me" end,
  InGuild = function() return true end,
  Print = function(m) printed[#printed + 1] = m end,
  On = function(ev, fn) events[ev] = fn end,
  Err = function(w, e) print("ERR", w, e) end,
}, { __index = function() return noop end })
local ours = { id = "b1", target = "Grimgor Bloodfang", status = "active" }
local allied = { id = "b2", target = "Snik Toby", status = "active", from = "Sea Wolves" }
BT.Bounty = {
  ForTarget = function(n) if n == "Grimgor Bloodfang" then return ours elseif n == "Snik Toby" then return allied end end,
  ClaimUnconfirmed = function(b, who, zone, label) claims[#claims + 1] = { b = b, who = who, label = label } return true end,
  Money = function(c) return c .. "c" end,
}
BT.Rivals = { InWorld = function() return inWorld end }
assert(loadfile("Security.lua"))("Blacktide", BT)
assert(loadfile("GrudgeLink.lua"))("Blacktide", BT)
local G = BT.GrudgeLink
BT.db.grudgeLink = true
local function hear(sender, text, dist) events.CHAT_MSG_ADDON(nil, "Grudgekeeper", text, dist or "GUILD", sender) end
local function order(id, target, guid, reward, exp, note)
  return table.concat({ "C", "1", id, target, "ROGUE", "Orc", "53", guid or "", reward or 0, NOW - 100, exp or (NOW + 86400), "o", "", note or "", "", "Orc", "2" }, ";")
end

-- 1. reading their orders: guildmates only, on the guild channel, checked
hear("Dale", order(1, "Jefix Valor", "Player-1-0A1B", 22500, nil, "attacked us |cffff0000bad|r"))
local o = G.Orders()[1]
check(o and o.target == "Jefix Valor" and o.poster == "Dale" and o.reward == 22500 and not o.note:find("|", 1, true), "gk: a guildmate's order is read, its note without escapes")
hear("Stranger", order(2, "Other One"))
hear("Zedra", order(3, "Other Two"), "WHISPER")
hear("Zedra", order(4, "Rip"))
hear("Zedra", "C;2;5;Future Format;;;;;;;;o")
check(#G.Orders() == 1, "gk: not from outside the guild, not by whisper, never on a guildmate, never another format")
hear("Zedra", order(6, "Far Away", nil, 999999999999, NOW + 999 * 86400))
local far
for _, x in ipairs(G.Orders()) do if x.target == "Far Away" then far = x end end
check(far and far.reward <= 100000000 and far.exp <= NOW + 14 * 86400, "gk: rewards and lengths are capped")
for i = 10, 25 do hear("Rip", order(i, "Spam" .. i)) end
local rip = 0
for _, x in ipairs(G.Orders()) do if x.poster == "Rip" then rip = rip + 1 end end
check(rip == 10, "gk: at most 10 open orders per poster (" .. rip .. ")")
-- AceComm's parts
local long = order(30, "Long Note", nil, 100, nil, string.rep("x", 70))
hear("Zedra", "\001" .. long:sub(1, 40)); hear("Zedra", "\002" .. long:sub(41, 80)); hear("Zedra", "\003" .. long:sub(81))
local ln
for _, x in ipairs(G.Orders()) do if x.target == "Long Note" then ln = x end end
check(ln ~= nil, "gk: a message cut in parts is put back together")
-- a pot share
hear("Zedra", "T;1;Dale;1;100")
check(G.Total(o) == 22600, "gk: a guildmate's share adds to the bounty")

-- 2. my kill on their order's target: the F their addon would send
local n0 = #sentOut
G.OnMyKill("Jefix Valor", "Player-1-0A1B")
local f = sentOut[#sentOut]
check(#sentOut == n0 + 1 and f.p == "Grudgekeeper" and f.dist == "GUILD" and f.msg == "F;1;Dale;1;;", "gk: my kill on an order's target sends F in my name, no zone")
G.OnMyKill("Jefix Valor", "Player-1-0A1B")
check(#sentOut == n0 + 1, "gk: once per order")
hear("Dale", order(40, "Second Target", "Player-1-0C2D"))
G.OnMyKill("Second Target", "Player-1-FFFF")
check(#sentOut == n0 + 1, "gk: a different GUID than the order's is not its target")
gkLoaded = true
G.OnMyKill("Second Target", "Player-1-0C2D")
check(#sentOut == n0 + 1, "gk: never while I run Grudgekeeper (it speaks for itself)")
gkLoaded = false
inWorld = false
G.OnMyKill("Second Target", "Player-1-0C2D")
check(#sentOut == n0 + 1, "gk: never in instances or battlegrounds")
inWorld = true
G.SetProtoSeen(NOW - 30 * 86400)
G.OnMyKill("Second Target", "Player-1-0C2D")
check(#sentOut == n0 + 1, "gk: never when their format was not heard lately")
G.SetProtoSeen(NOW)
BT.db.grudgeLink = false
G.OnMyKill("Second Target", "Player-1-0C2D")
check(#sentOut == n0 + 1, "gk: never when turned off")
BT.db.grudgeLink = true
G.OnMyKill("Second Target", "Player-1-0C2D")
check(#sentOut == n0 + 2, "gk: and sent once it may")

-- 3. their kill on one of OUR bounties: an unconfirmed claim only
hear("Zedra", "K;1;Grimgor Bloodfang;WARRIOR;Orc;60;Hillsbrad;5;0;1;Orc;2;1")
check(#claims == 1 and claims[1].b == ours and claims[1].who == "Zedra" and claims[1].label == "Grudgekeeper", "gk: a Grudgekeeper kill on our bounty is an unconfirmed claim")
hear("Zedra", "K;1;Snik Toby;WARRIOR;Orc;60;Hillsbrad;5;0;1;Orc;2;1")
hear("Stranger", "K;1;Grimgor Bloodfang;WARRIOR;Orc;60;Hillsbrad;5;0;1;Orc;2;1")
check(#claims == 1, "gk: never on an allied guild's bounty, never from outside the guild")
-- 4. on our Bounty Board: read-only copies, never where we already have a bounty
hear("Dale", order(50, "Grimgor Bloodfang"))
local items = G.BoardItems()
local jv, gb
for _, x in ipairs(items) do if x.target == "Jefix Valor" then jv = x end; if x.target == "Grimgor Bloodfang" then gb = x end end
check(#items > 0 and items[1].gk == true and gb == nil, "gk board: their orders show as read-only cards, never over a bounty of ours on the same player")
BT.db.grudgeLink = false
check(#G.BoardItems() == 0, "gk board: none when turned off")
-- Local imports are separate even with passive integration switched off.
local oldDB=GrudgekeeperDB
local guild="Fixture"
BT.GuildName=function() return guild end
gkLoaded=true
local original={id=200,n="Grimgor Bloodfang",by="Dale",t=NOW-90,exp=NOW+60,state="o",
  note="test|Tescape",c="ROGUE",l=53,reward=12345,pot={Me=5}}
local function copy(by,id,state,exp)
  return {id=id,n=original.n,by=by,t=original.t,exp=exp or original.exp,state=state,reward=2}
end
GrudgekeeperDB={guilds={Fixture={orders={original,original,copy("Rip",201,"o"),
  copy("Me",202,"x"),copy("Stranger",203,"o"),copy("Me",204,"o",NOW-1)}},
  Other={orders={copy("Me",205,"o")}}}}
local sent=#sentOut
check(G.ToggleImport() and not G.Enabled(),"gk: explicit local import does not enable communications")
local cards=G.BoardItems()
check(#cards==2 and cards[1].by=="Dale" and cards[2].by=="Rip" and cards[1].target==ours.target,"gk: preserve original posters for same target, deduplicate own IDs")
check(cards[1].reward==12350 and not cards[1].reason:find("|",1,true) and cards[1].gkLocal,"gk: total, clean note and provenance")
cards[1].reason="edited"
check(original.note=="test|Tescape" and #sentOut==sent and not BT.db.gkOrders["dale#200"],"gk: local view is isolated from source, saved orders and traffic")
original.state="d"
check(#G.BoardItems()==1,"gk: locally completed orders disappear")
guild="Other"
check(not G.Imported() and #G.BoardItems()==0,"gk: no imports follow a guild change")
guild="Fixture"
check(not G.ToggleImport() and #G.BoardItems()==0,"gk: end import")
BT.db.grudgeLink=true
local passive=#G.BoardItems()
check(G.ToggleImport() and G.Enabled() and #G.BoardItems()==1,"gk: manual view takes precedence without double counting")
check(not G.ToggleImport() and G.Enabled() and #G.BoardItems()==passive,"gk: return to passive view unchanged")
BT.db.grudgeLink=false
gkLoaded=false
check(not G.ToggleImport() and not G.Imported(),"gk: cannot import without Grudgekeeper loaded")
GrudgekeeperDB=oldDB
BT = nil

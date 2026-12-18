-- Workshop (Professions.lua): the crafters list survives a login on a character
-- of the Company's other guild, and the two guilds' crafters are combined
-- (stand-alone: the real Professions.lua)
local noop = function() end
local stub = function() return setmetatable({}, { __index = function() return noop end }) end
CreateFrame = stub
C_Timer = { After = noop, NewTicker = stub }
local clock = 100
GetTime = function() return clock end
local handlers, events, sent = {}, {}, {}
local guild = "Blacktide"
local sisterRoster = { ["Tide Smith"] = true }
BT = setmetatable({
  U = function(fn, ...) if type(fn) == "function" then return (fn(...)) end end,   -- (Core.lua: a unit call, no secrets here)
  db = { prof = {}, notes = {}, recipes = {}, favorites = {}, favoriteCrafters = {} },
  roster = { Me = {}, Smith = {} }, rosterCount = 2, me = "Me",
  Config = { guilds = {
    blacktide = { displayName = "Blacktide" }, tiderises = { displayName = "The Tide Rises" }, other = { displayName = "Sea Wolves" } } },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Lf = function(k) return k end,
  GuildName = function() return guild end,
  SameGuild = function(a, b) return a and b and a:lower() == b:lower() end,
  HasSisterGuild = function() return true end,
  IsSisterGuild = function(g) return (guild == "Blacktide" and g == "The Tide Rises") or (guild == "The Tide Rises" and g == "Blacktide") end,
  On = function(ev, fn) events[ev] = fn end,
  After = function(_, fn) fn() end,
  RequestRoster = noop,
  Security = { CleanText = function(s, n) return tostring(s or ""):sub(1, n or 60) end, Allow = function() return true end,
               Budget = function() return true end },
  Alerts = { PROF_MASTER = 300, AnnounceProfession = noop, ProfessionReached = noop },
  Network = { AllyColor = function() return "abcdef" end },
  UI = setmetatable({ colors = {} }, { __index = function() return noop end }),
  Err = function(w, e) print("ERR", w, e) end,
}, { __index = function() return noop end })
BT.Fleet = { Member = function(g, name)
  if g == "The Tide Rises" then return sisterRoster[name] == true end
  if g == "Blacktide" then return name == "Smith" end
end }
BT.Comms = setmetatable({ On = function(k, fn) handlers[k] = fn end,
  Broadcast = function(k) sent[#sent + 1] = "guild:" .. k end,
  Fleet = function(k) sent[#sent + 1] = "company:" .. k; return true end,
  Whisper = function(to, k) sent[#sent + 1] = "whisper:" .. to .. ":" .. k end },
  { __index = function() return noop end })
assert(loadfile("Professions.lua"))("Blacktide", BT)
local P = BT.Professions
local function shown(name) return P.Shown(name) end

-- A login or a Workshop refresh can deliver yesterday's skill increase.
local received,reached=0,0
BT.Alerts.AnnounceProfession=function() received=received+1 end
BT.Alerts.ProfessionReached=function(id,rank)
  assert(id==164 and rank==300)
  reached=reached+1
end
for _,dist in ipairs({"GUILD","WHISPER"}) do
  handlers.P("Smith",dist,"x",185,299,300,"Cooking",1,"101")
  handlers.P("Smith",dist,"x",185,300,300,"Cooking",1,"101")
  handlers.P("Smith",dist,"x",185,300,300,"Cooking",2,"102")
  check(received==0 and BT.db.prof.Smith[185].rank==300 and #BT.db.prof.Smith[185].ids==2,
    "workshop: "..dist.." updates saved recipes without replaying mastery")
end
local oldAPI,level,pid=C_TradeSkillUI,300,185
C_TradeSkillUI={
  GetBaseProfessionInfo=function() return {professionID=pid,skillLevel=level,professionName=pid==185 and "Cooking" or "Blacksmithing"} end,
  GetAllRecipeIDs=function() return {101} end,
  GetRecipeInfo=function() return {learned=true} end,
}
BT.db.prof.Me={[185]={rank=299,ids={101}}}
events.TRADE_SKILL_SHOW()
check(reached==0,"workshop: first local scan ignores stale saved rank")
pid=164;level=299;events.TRADE_SKILL_LIST_UPDATE()
level=300;events.TRADE_SKILL_LIST_UPDATE();events.TRADE_SKILL_LIST_UPDATE()
check(reached==1,"workshop: live local transition still detected once")
do
  local oldGet, oldInfo, broadcast = GetProfessions, GetProfessionInfo, BT.Comms.Broadcast
  local second, snapshot = nil, nil
  GetProfessions = function() return 1, 2 end
  GetProfessionInfo = function(i)
    return "Skill", nil, 1, 300, 0, 0, i == 1 and 171 or second
  end
  BT.Comms.Broadcast = function(k, id, rank, max, name, idx, ids)
    if k == "P" and id == 0 then snapshot = ids end
  end
  events.PLAYER_LOGIN()
  check(not snapshot and BT.db.prof.Me[164], "workshop: unresolved slot prevents cleanup")
  second = 182
  events.PLAYER_LOGIN()
  check(snapshot == "171,182" and not BT.db.prof.Me[164] and BT.db.prof.Me[185],
    "workshop: login drops abandoned primary and keeps cooking")
  events.TRADE_SKILL_SHOW()
  check(not BT.db.prof.Me[164], "workshop: cannot scan an unowned primary")
  pid = 171
  C_TradeSkillUI.IsTradeSkillLinked = function() return true end
  events.TRADE_SKILL_SHOW()
  check(not BT.db.prof.Me[171], "workshop: linked recipes are not mine")
  handlers.P("Smith","GUILD","x",164,300,300,"Blacksmithing",1,"101")
  handlers.P("Smith","GUILD","x",0,0,0,"primary1",1,"171,999")
  check(BT.db.prof.Smith[164], "workshop: unknown slot cannot clear recipes")
  handlers.P("Smith","WHISPER","x",0,0,0,"primary1",1,snapshot)
  check(not P.BuildIndex()[164] and BT.db.prof.Smith[185], "workshop: refresh removes stale crafter")
  GetProfessions, GetProfessionInfo, BT.Comms.Broadcast = oldGet, oldInfo, broadcast
end
C_TradeSkillUI=oldAPI
BT.db.prof.Me=nil

-- a guildmate's recipes, on the guild channel
handlers.P("Smith", "GUILD", "x", 164, 300, 300, "Blacksmithing", 1, "101,102")
check(BT.db.prof.Smith[164] and P.Owners().Smith == "Blacktide", "workshop: a guildmate's recipes are kept with their guild")
-- a stranger's whisper is never taken
handlers.P("Stranger", "WHISPER", "x", 164, 300, 300, "Blacksmithing", 1, "999")
check(BT.db.prof.Stranger == nil, "workshop: a whisper from outside the guild is ignored")
-- the Company's other guild: only answering my own request, only its members
handlers.P("Tide Smith", "WHISPER", "x", 197, 280, 300, "Tailoring", 1, "201")
check(BT.db.prof["Tide Smith"] == nil, "workshop: the other guild's recipes are taken only after I asked")
P.RequestSync()
local askedCompany = false
for _, s in ipairs(sent) do if s == "company:PS" then askedCompany = true end end
check(askedCompany, "workshop: Refresh also asks the Company's other guild")
handlers.P("Tide Smith", "WHISPER", "x", 197, 280, 300, "Tailoring", 1, "201")
check(BT.db.prof["Tide Smith"] and P.Owners()["Tide Smith"] == "The Tide Rises", "workshop: a member of the other guild answers by whisper")
handlers.P("Impostor", "WHISPER", "x", 197, 300, 300, "Tailoring", 1, "666")
check(BT.db.prof.Impostor == nil, "workshop: not on the other guild's roster: ignored")
check(shown("Smith") and shown("Tide Smith"), "workshop: both guilds' crafters are listed")
check(P.GuildTag("Tide Smith"):find("The Tide Rises", 1, true) and P.GuildTag("Smith") == "", "workshop: the other guild's crafters carry its tag")
clock = clock + 1000
handlers.P("Late", "WHISPER", "x", 197, 280, 300, "Tailoring", 1, "201")
check(BT.db.prof.Late == nil, "workshop: an answer long after the request is ignored")

-- logging in on a character of the other guild keeps my guild's list
guild = "The Tide Rises"
BT.roster, BT.rosterCount, BT.me = { ["Tide Smith"] = {}, Alt = {} }, 2, "Alt"
events.GUILD_ROSTER_UPDATE()
check(BT.db.prof.Smith ~= nil, "workshop: a login in the other guild doesn't erase my guild's crafters")
check(shown("Smith") and shown("Tide Smith"), "workshop: seen from the other guild, the list is the same")
-- someone leaves the guild whose roster I'm reading: forgotten
BT.roster = { Alt = {} }
sisterRoster["Tide Smith"] = nil
events.GUILD_ROSTER_UPDATE()
check(BT.db.prof["Tide Smith"] == nil, "workshop: a crafter who left their guild is forgotten")
check(BT.db.prof.Smith ~= nil, "workshop: ... only them")

-- back on Blacktide: Smith left; and data from before the guild tag
guild = "Blacktide"
BT.roster, BT.rosterCount, BT.me = { Me = {} }, 1, "Me"
BT.db.prof.Old = { [171] = { ids = { 1 }, t = time() } }
BT.db.prof.Ancient = { [171] = { ids = { 1 }, t = time() - 90 * 86400 } }
BT.Fleet.Member = function() return nil end
events.GUILD_ROSTER_UPDATE()
check(BT.db.prof.Smith == nil, "workshop: a guildmate who left is forgotten")
check(BT.db.prof.Old ~= nil and BT.db.prof.Ancient == nil, "workshop: untagged old data waits for its roster, 60 days at most")
check(not shown("Old"), "workshop: untagged data of someone not in my roster isn't listed")
BT.roster.Old = {}
events.GUILD_ROSTER_UPDATE()
check(P.Owners().Old == "Blacktide" and shown("Old"), "workshop: untagged data takes the guild of the roster that has the player")
-- recipe names in the colour of what they make
do
  local oldItem, oldColors = C_Item, ITEM_QUALITY_COLORS
  ITEM_QUALITY_COLORS = { [2] = { hex = "|cff1eff00" }, [4] = { hex = "|cffa335ee" } }
  local quality = { [9001] = 4, [9002] = 2 }
  C_Item = { GetItemQualityByID = function(id) return quality[id] end, RequestLoadItemDataByID = function() end }
  BT.db.recipes[501] = { out = 9001, r = "" }
  BT.db.recipes[502] = { out = 9002, r = "" }
  BT.db.recipes[503] = { out = 0, r = "" }
  check(P.ColoredName(501, "Epic Sword") == "|cffa335eeEpic Sword|r", "workshop: an epic item's recipe in purple")
  check(P.ColoredName(502, "Green Belt") == "|cff1eff00Green Belt|r", "workshop: an uncommon item's recipe in green")
  check(P.ColoredName(503, "Enchant Boots") == "Enchant Boots", "workshop: an enchant (no item) keeps the list's colour")
  C_Item, ITEM_QUALITY_COLORS = oldItem, oldColors
end
BT = nil

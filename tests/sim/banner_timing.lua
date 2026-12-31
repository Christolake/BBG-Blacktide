-- Guild banners reach everyone together: the send queue puts them ahead of bulk
-- syncs (Comms.lua), and banners waiting behind another play shorter (Alerts.lua).

-- ---------------------------------------------------------------------------
--  1. Send queue order (the real Comms.lua queue and pump)
-- ---------------------------------------------------------------------------
do
  local ticks, sent = {}, {}
  local BT = { db = {}, Config = { addonPrefix = "BLKT", community = { lobby = "BBGLobby" } }, roster = {},
    Trust = { Enabled = function() return false end, Domain = function() return nil end,
      Status = function() return { active = false, version = 1 } end },
    Fleet = { Id = function() return nil end, TrustStamp = function() return nil end },
    Officers = { CompanyOfficerGuild = function() return nil end, Full = function(n) return n end },
    GuildName = function() return "Blacktide" end, MyGuildCfg = function() return { key = "blacktide" } end,
    SameGuild = function(a, b) return a ~= nil and a == b end, IsSisterGuild = function() return false end,
    InGuild = function() return true end, HasSisterGuild = function() return false end,
    RealOfficerSelf = function() return false end, SafeName = function(s) return s end, Err = function() end,
    On = function() end, After = function() end, Clip = function(s, n) return s:sub(1, n) end }
  local oldTimer, oldSend, oldChat, oldTime = C_Timer, SendAddonMessage, C_ChatInfo, GetTime
  C_ChatInfo = nil
  C_Timer = { NewTicker = function(_, fn)
    local t = { fn = fn }; t.Cancel = function() t.dead = true end; ticks[#ticks + 1] = t; return t
  end }
  SendAddonMessage = function(_, msg) sent[#sent + 1] = msg:match("^([^%^]+)") end
  GetTime = function() return 10 end
  assert(loadfile("Comms.lua"))("Blacktide", BT)
  local C = BT.Comms
  local function tick() for _, t in ipairs(ticks) do if not t.dead then t.fn() end end end
  local function drain() for _ = 1, 400 do tick() end end
  local function pos(kind) for i, k in ipairs(sent) do if k == kind then return i end end end

  check(C.PriorityOf ~= nil and C.PriorityOf("GP2") == 0 and C.PriorityOf("BTQ") == 1 and C.PriorityOf("ZZ") == 3,
    "queue priorities: chat, trust and bulk unchanged in order")
  for _, kind in ipairs({ "L", "LR", "E", "M", "S", "PM", "XF", "A", "AP", "AC" }) do
    check(C.PriorityOf ~= nil and C.PriorityOf(kind) == 2, "banner kind " .. kind .. " sorts between trust and bulk")
  end

  -- a banner queued behind a long bulk sync goes out first
  for i = 1, 40 do C.Broadcast("ZZ", i) end
  C.Broadcast("L", 60)
  tick()
  check(sent[1] == "L", "level banner leaves before 40 queued bulk messages")
  drain()
  check(#sent == 41, "every bulk message still sent afterwards")

  sent = {}
  for i = 1, 200 do C.Broadcast("ZZ", i) end
  C.Broadcast("GPO", "table1")
  C.Broadcast("GPO", "table1")
  C.Whisper("Guest", "GPI", "table1")
  tick()
  check(sent[1] == "GPO" and sent[2] == "GPI", "one current table and invitation leave on the first tick before 200 bulk messages")
  drain()
  check(#sent == 202, "redundant table snapshots are coalesced without losing bulk traffic")
  sent = {}
  C.Broadcast("GPO", "table2")
  C.Broadcast("GPC", "table2")
  drain()
  check(#sent == 1 and sent[1] == "GPC", "close cancels a queued open table")

  -- busy chat relay: the spare slot (one in nine) goes to the banner, not bulk
  sent = {}
  for i = 1, 5 do C.Broadcast("ZZ", i) end
  for i = 1, 30 do C.Broadcast("GP2", i) end
  C.Broadcast("PM", "Fishing", 300, 356)
  drain()
  check(pos("PM") == 9, "banner takes the first non-chat slot during busy chat (got " .. tostring(pos("PM")) .. ")")
  check(pos("ZZ") and pos("ZZ") > pos("PM"), "bulk waits behind the banner")
  check(pos("GP2") == 1, "chat relay still goes first")
  check(#sent == 36, "nothing lost")

  -- banners among themselves stay in order
  sent = {}
  C.Broadcast("E", 4, 100); C.Broadcast("M", "basic"); C.Broadcast("XF", "Darnassus")
  drain()
  check(sent[1] == "E" and sent[2] == "M" and sent[3] == "XF", "banners keep their own order")

  C_Timer, SendAddonMessage, C_ChatInfo, GetTime = oldTimer, oldSend, oldChat, oldTime
end

-- ---------------------------------------------------------------------------
--  2. Banner display timing (the real Alerts.lua queue)
-- ---------------------------------------------------------------------------
do
  local clock = 0
  local oldTime, oldFrame, oldSound, oldCombat, oldTimer = GetTime, CreateFrame, PlaySound, InCombatLockdown, C_Timer
  GetTime = function() return clock end
  InCombatLockdown = function() return false end
  C_Timer = { NewTicker = function() return {} end, After = function() end }
  local lastText,animated,rotations,failGradient=nil,nil,0,false
  local sweep={}
  local stub
  stub = function()                                      -- (frames, textures, font strings)
    return setmetatable({}, { __index = function(_, k)
      if not k:match("^%u") then return nil end           -- (lower case: a data field, e.g. f.angle)
      if k=="SetText" then return function(s,v)
        lastText=v;s.text=v;s.writes=(s.writes or 0)+1
        if v:find("Éñá",1,true) then animated=s;s.hiddenAtWrite=s.hidden and s.alpha==0 end
      end end
      if k=="SetPoint" then return function(_,anchor,_,edge,x,y)
        if anchor=="CENTER" and (edge=="TOP" or edge=="BOTTOM") and y==0 then sweep[edge]=x end
      end end
      if k=="SetRotation" then return function() rotations=rotations+1 end end
      if k=="Hide" then return function(s) s.hidden=true end end
      if k=="Show" then return function(s) s.hidden=false end end
      if k=="GetText" then return function(s) return s.text end end
      if k=="CreateFontString" then return function(s) local fs=stub();fs.parent=s;return fs end end
      if k=="SetAlpha" then return function(s,a) s.alpha=a end end
      if k=="SetAlphaGradient" then return function(s,start,width)
        if failGradient or width<=0 then error("invalid gradient") end
        s.start=start;s.width=width
      end end
      if k:match("^Is") then return function() return nil end end   -- (IsShown etc.: false)
      return function() if k:match("^Create") then return stub() end return 0 end
    end })
  end
  CreateFrame = function() return stub() end
  local started = {}                                      -- banner start times, by sound id
  PlaySound = function(id) started[#started + 1] = { id = id, at = clock } return true end
  local noop = function() end
  local BT = setmetatable({
    db = { alerts = true, alertChat = false, alertSound = true, alertHideCombat = true, alertDuration = 6,
      announced = {}, seeded = {}, shownMilestones = {} },
    roster = {}, Config = { guilds = {} },
    L = setmetatable({}, { __index = function(_, k) return k end }),
    Lf = function(k) return k end,
    UI = { colors = { edge = { 1, 1, 1 }, text = { 1, 1, 1 }, accent = { 1, 1, 1 } } },
    Skins = { Current = function() return {} end },
    Network = {}, Comms = { On = noop, Broadcast = noop },
    On = noop, After = noop, Print = noop, Err = function(w, e) print("ERR", w, e) end,
  }, { __index = function() return noop end })
  local events={}
  BT.On=function(event, fn) events[event]=fn end
  assert(loadfile("Alerts.lua"))("Blacktide", BT)
  local A = BT.Alerts
  local frame = stub()
  local function runTo(t) while clock < t - 1e-9 do clock = clock + 0.05; A.OnUpdate(frame, 0.05) end end
  local n = 0
  local function push(sound, text)
    n = n + 1
    A.Push({ title = "T" .. n, text = text or "x", sound = sound })
  end
  local function gapOf(a, b) return started[b] and started[a] and started[b].at - started[a].at end
  local function near(a, b) return a and math.abs(a - b) < 0.11 end

  -- a lone banner keeps its full time
  push("level"); runTo(7)
  push("level"); runTo(20)
  check(#started == 2 and near(started[2].at, 7), "a lone banner plays its full 6 s")

  -- three at once: the first two are cut to the minimum, the last plays in full
  started, clock = {}, 100
  push("level"); push("level"); push("level")
  runTo(130)
  check(#started == 3, "all three banners shown")
  local gap1, gap2 = started[2] and started[2].at - started[1].at, started[3] and started[3].at - started[2].at
  check(near(gap1, 3.15) and near(gap2, 3.15), "waiting banners play about 3 s, not 6 (gaps " .. tostring(gap1) .. ", " .. tostring(gap2) .. ")")

  -- a banner arriving while one shows cuts the one showing short
  started, clock = {}, 200
  push("level"); runTo(201); push("level"); runTo(230)
  check(#started == 2 and near(started[2].at - 200, 3.15), "banner arriving mid-show waits about 3 s, not 6")

  -- arriving near the end: the one showing is never stretched
  started, clock = {}, 300
  push("level"); runTo(305.5); push("level"); runTo(330)
  check(#started == 2 and near(started[2].at - 300, 6), "the banner showing is never made longer")

  -- arriving during its fade-in: it still finishes fading in and out
  started, clock = {}, 400
  push("level"); runTo(400.2); push("level"); runTo(430)
  check(#started == 2 and started[2].at - 400 >= 3.1, "a hurried banner still gets its minimum time")

  -- held in combat: the queue starts after combat and still hurries
  started, clock = {}, 500
  InCombatLockdown = function() return true end
  push("level"); push("level")
  runTo(510)
  check(#started == 0, "banners wait while in combat")
  InCombatLockdown = function() return false end
  A.Next(); runTo(540)
  check(#started == 2 and near(started[2].at - started[1].at, 3.15), "after combat the waiting banners play short")

  -- officer announcements always play in full
  started, clock = {}, 600
  push("officer"); push("level"); runTo(630)
  check(#started == 2 and near(gapOf(1, 2), 6), "an officer announcement is never cut short")

  -- a test banner never cuts a real one short
  started, clock = {}, 700
  push("level"); A.AsTest(function() push("level") end)(); runTo(730)
  check(#started == 2 and near(gapOf(1, 2), 6), "a test banner waits for the real one in full")
  started, clock = {}, 750
  A.AsTest(function() push("level") end)(); push("level"); runTo(780)
  check(#started == 2 and near(gapOf(1, 2), 3.15), "a test banner showing is cut short for a real one")

  -- long text keeps time to read it (240 characters: 9 s planned, 8 s hurried)
  started, clock = {}, 800
  push("level", string.rep("y", 240)); push("level"); runTo(840)
  check(#started == 2 and near(gapOf(1, 2), 8), "long text is cut no shorter than its reading time (gap " .. tostring(gapOf(1, 2)) .. ")")

  -- the player's banner length: 4 s saves too little to cut, 10 s becomes 5 s
  BT.db.alertDuration = 4
  started, clock = {}, 900
  push("level"); push("level"); runTo(930)
  check(#started == 2 and near(gapOf(1, 2), 4), "4 s banners are not cut")
  BT.db.alertDuration = 10
  started, clock = {}, 1000
  push("level"); push("level"); runTo(1040)
  check(#started == 2 and near(gapOf(1, 2), 5), "10 s banners are cut to 5 s when another waits")
  BT.db.alertDuration = 6

  local prefix="Hi!\n\n"
  local bulletin="Éñá"..string.rep("a",50).."|Ticon:14|t"
  A.Push({kind="welcome",text=prefix..bulletin,typeFrom=#prefix+1})
  check(lastText=="Hi!" and animated.text==bulletin and animated.alpha==0,"greeting and complete hidden bulletin laid out separately")
  check(animated.hiddenAtWrite and animated.hidden,"bulletin hidden before text assignment")
  local writes=animated.writes
  local before=rotations
  runTo(1040.20)
  check(animated.parent.alpha==0 and rotations>before,"rays animate while bulletin is hidden")
  runTo(1040.30)
  check(animated.parent.alpha>0 and animated.parent.alpha<1 and animated.width>1,"first characters fade in")
  runTo(1040.65)
  check(animated.start>0 and animated.width==9 and animated.writes==writes,"moving gradient without text reflow")
  runTo(1043)
  check(animated.alpha==1 and animated.width==1 and animated.start==#bulletin and animated.text==bulletin and animated.writes==writes,"finished bulletin preserves inline art and layout")
  runTo(1060)
  for _,case in ipairs({{4,10,4},{6,104,8},{10,240,16}}) do
    BT.db.alertDuration=case[1]
    started={}
    local msg=string.rep("é",case[2])
    failGradient=case[1]==4
    before=rotations
    A.Push({kind="welcome",text=prefix..msg,typeFrom=#prefix+1})
    push("level")
    sweep={}
    runTo(clock+.9)
    local top,bottom=sweep.TOP,sweep.BOTTOM
    runTo(clock+.5)
    check(top and bottom and sweep.TOP>top and sweep.BOTTOM<bottom,"both glints sweep while writing")
    runTo(clock+.6)
    check(rotations>before and not animated.hidden and animated.alpha==1,"welcome effects survive text updates")
    runTo(clock+30)
    check(near(gapOf(1,2),case[3]),"welcome reading time for "..case[2].." characters with a queued alert")
  end
  do
    local oldChat=DEFAULT_CHAT_FRAME
    local lines=0
    DEFAULT_CHAT_FRAME={AddMessage=function() lines=lines+1 end}
    local example=A.BalanceBanner(-20,5)
    A.RaidSample(example)
    check(example.localSample and example.bannerOnly and example.test and A.Busy() and lines==0,
      "Dad KP sample uses only the local overlay")
    A.StopRaidSample()
    check(not A.Busy(),"stop dismisses the practice overlay")
    push("level")
    A.RaidSample(A.BalanceBanner(5,30))
    A.StopRaidSample()
    check(A.Busy() and lines==1,"stopping a queued sample preserves a real banner")
    runTo(clock+30)
    DEFAULT_CHAT_FRAME=oldChat
  end
  do
    local join,leave=ERR_GUILD_JOIN_S,ERR_GUILD_LEAVE_S
    ERR_GUILD_JOIN_S,ERR_GUILD_LEAVE_S="%s joined.","%s left."
    local guild,delayed,shown="One",{},{}
    BT.GuildName=function() return guild end
    BT.MyGuildCfg=function() return {displayName=guild} end
    BT.Short=function(n) return n end
    BT.PlayerTag,BT.FullName=BT.Short,BT.Short
    BT.Lf=function(_,name) return name end
    BT.After=function(s,fn) if s==2 then delayed[#delayed+1]=fn end end
    A.Push=function(a) shown[#shown+1]=a.text end
    local function line(msg) events.CHAT_MSG_SYSTEM(nil,msg) end
    local function flush()
      A.FlushJoins()
      for _,fn in ipairs(delayed) do fn() end
      delayed={}
    end
    BT.rosterCount=2
    BT.db.joinBatch=10
    line("River Stone joined.")
    line("River Stone joined.")
    line("River Oak joined.")
    line("River Oak joined.")
    flush()
    check(#shown==2 and shown[1]=="River Stone" and shown[2]=="River Oak","join wave deduplicates the first and queued names separately")
    BT.db.joinBatch=0
    line("River Stone joined.")
    flush()
    check(#shown==2,"join cooldown works with grouping off")
    line("River Stone left.")
    line("River Stone joined.")
    flush()
    check(#shown==3,"an observed departure allows a genuine rejoin")
    clock=clock+61
    line("River Stone joined.")
    flush()
    check(#shown==4,"join cooldown expires")
    line("Other joined.")
    line("Other left.")
    flush()
    check(#shown==4,"leave cancels an undelivered welcome")
    line("New joined.")
    guild="Two"
    events.PLAYER_GUILD_UPDATE()
    line("New joined.")
    flush()
    check(#shown==5 and shown[5]=="New","a guild change drops old welcomes and resets the cooldown")
    ERR_GUILD_JOIN_S,ERR_GUILD_LEAVE_S=join,leave
  end
  GetTime, CreateFrame, PlaySound, InCombatLockdown, C_Timer = oldTime, oldFrame, oldSound, oldCombat, oldTimer
end

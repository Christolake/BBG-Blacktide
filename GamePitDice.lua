local ADDON, BT = ...
-- ============================================================================
--  Game Pit dice: a roll tumbles in and lands; the dice that don't count burst
--  into dust, the ones left slide together into one block - the number itself
--  - and stay on the table until the next roll (GamePitUI.lua).
--
--  Death Roll (and any range), D.Plan:
--   * up to 20: one die with at least that many faces - a coin (2, flipping),
--     d4, d6, d8, d10, d12 or d20.
--   * more: one die a digit, like percentile dice: units and tens on d10s
--     (0-9), the first digit on the smallest die that holds it (0-1 a coin,
--     0-3 a d4, 0-5 a d6, 0-7 a d8, else a d10). The leading zeros don't
--     count: those dice burst. 7 of 1000 lands 0 0 7 and leaves the 7.
--   * all zeros are the top of a 10/100/1000 range, as with real percentile
--     dice ("00" is 100): 1000 lands 0 0 0, and a golden coin with a 1 joins
--     them in front.
--  High / Low on 1..100, D.PlanHighLow: five of Spoils of War's d20s, poor to
--  epic (1-20, 21-40, 41-60, 61-80, 81-100). The ones above the roll break
--  before they stop; the ones left land on faces that add up to the roll,
--  and then the sum counts up under them. Other ranges (a gold stake) roll
--  as Death Roll does.
--  The art: development/gamepit_dice_assets.py (Media/games) and
--  development/dice_assets.py (Media/dice).
-- ============================================================================
local D = {}
BT.GamePitDice = D
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
-- where the number sits on each picture (from the centre, in die sizes) and how large
D.SHAPE = {
  coin = { y = 0, size = .44 }, d4 = { y = -.3, size = .3 }, d6 = { y = 0, size = .44 }, d8 = { y = -.03, size = .34 },
  d10 = { y = .02, size = .36 }, d12 = { y = -.02, size = .36 }, d20 = { y = .02, size = .32 },
  spoils = { y = .03, size = .34 },
}
local SIDES = { { 2, "coin" }, { 4, "d4" }, { 6, "d6" }, { 8, "d8" }, { 10, "d10" }, { 12, "d12" }, { 20, "d20" } }
local SPOILS = { "iron", "marble", "jade", "sapphire", "amethyst" }   -- poor, common, uncommon, rare, epic
local function dieFor(n)          -- the smallest die with at least n faces
  for _, s in ipairs(SIDES) do if n <= s[1] then return s[2] end end
  return "d20"
end

-- a roll of value in 1..max: { dice = { { kind, low, high, face, keep } }, crown, golden, sum }
function D.Plan(max, value)
  max, value = math.max(1, math.floor(tonumber(max) or 1)), math.floor(tonumber(value) or 1)
  if max <= 20 then
    return { dice = { { kind = dieFor(max), low = 1, high = max, face = value, keep = true } } }
  end
  local pow = 10 ^ math.floor(math.log(max) / math.log(10) + 1e-9)
  local round = pow == max                                  -- 100, 1000: the top is all zeros
  local n = #tostring(max) - (round and 1 or 0)
  local digits = string.format("%0" .. n .. "d", value % (10 ^ n))
  local lead = round and 9 or math.floor(max / 10 ^ (n - 1))
  local golden = round and value == max
  local dice, counting = {}, golden
  for i = 1, n do
    local high = i == 1 and lead or 9
    local face = tonumber(digits:sub(i, i))
    counting = counting or face ~= 0 or i == n
    dice[i] = { kind = i == 1 and dieFor(high + 1) or "d10", low = 0, high = high, face = face, keep = counting }
  end
  return { dice = dice, golden = golden, crown = golden and { kind = "coin", low = 1, high = 1, face = 1, keep = true } or nil }
end

function D.PlanHighLow(max, value, rng)
  max, value = math.floor(tonumber(max) or 0), math.floor(tonumber(value) or 1)
  if max ~= 100 or value < 1 or value > 100 then return D.Plan(max, value) end
  rng = rng or math.random
  local k = math.ceil(value / 20)
  local faces = {}
  for i = 1, k do faces[i] = 1 end
  local left = value - k
  while left > 0 do               -- spread the rest at random, 20 at most a die
    local i = rng(k)
    local add = math.min(left, 20 - faces[i], rng(1, 8))
    faces[i], left = faces[i] + add, left - add
  end
  local dice = {}
  for i = 1, 5 do
    dice[i] = { kind = "spoils", tex = SPOILS[i], low = 1, high = 20, face = faces[i] or rng(1, 20), keep = i <= k,
      early = i > k }
  end
  return { dice = dice, sum = true }
end

-- 1..12: how near a Death Roll range is to 1 (1000 is 1, 1 is 12)
function D.Tension(value)
  value = math.max(1, math.min(1000, tonumber(value) or 1000))
  return math.max(1, math.min(12, math.floor((1 - math.log(value) / math.log(1000)) * 11 + .5) + 1))
end

function D.Texture(plan)
  if plan.kind == "spoils" then return MEDIA .. "dice\\" .. plan.tex end
  return MEDIA .. "games\\" .. plan.kind
end

-- ---------------------------------------------------------------------------
--  The show (frames; nothing here decides anything)
-- ---------------------------------------------------------------------------
local SPARK, GLOW = MEDIA .. "fx\\spark", MEDIA .. "fx\\glow"
local TUMBLE, SETTLE, BURST, MERGE, COUNT, HOLD = 1.1, .4, .45, .4, .55, .5
local SHARDS = 7
local DIE_Y = 30                  -- the dice sit above the middle; the sum under them

function D.Stage(parent, w, h)
  local st = { frame = CreateFrame("Frame", nil, parent), dice = {}, queue = {} }
  local f = st.frame
  f:SetSize(w, h)
  f:SetFrameLevel(parent:GetFrameLevel() + 20)
  st.flash = f:CreateTexture(nil, "BACKGROUND")
  st.flash:SetTexture(GLOW); st.flash:SetBlendMode("ADD"); st.flash:SetSize(300, 170); st.flash:SetPoint("CENTER", 0, DIE_Y)
  st.number = f:CreateFontString(nil, "OVERLAY", BT.Font("GameFontNormalHuge"))
  st.number:SetPoint("CENTER", 0, DIE_Y - 66)
  st.label = f:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlight"))
  st.label:SetPoint("TOP", 0, -2)
  f:Hide()
  return st
end

local function px(fs, size, flags)
  local file, _, old = fs:GetFont()
  if file then fs:SetFont(file, size, flags or old) end
end
local function rot(tex, a) if tex.SetRotation then pcall(tex.SetRotation, tex, a) end end

local function die(st, i)
  local d = st.dice[i]
  if d then return d end
  d = CreateFrame("Frame", nil, st.frame)
  d.tex = d:CreateTexture(nil, "ARTWORK")
  d.tex:SetAllPoints()
  d.num = d:CreateFontString(nil, "OVERLAY", BT.Font("GameFontNormalHuge"))
  d.shards = {}
  for k = 1, SHARDS do
    local s = st.frame:CreateTexture(nil, "OVERLAY")
    s:Hide()
    d.shards[k] = s
  end
  d.dust = st.frame:CreateTexture(nil, "OVERLAY")
  d.dust:SetTexture(SPARK); d.dust:SetBlendMode("ADD"); d.dust:Hide()
  st.dice[i] = d
  return d
end

local function setFace(d, face)
  d.num:SetText(face)
  if d.plan.kind == "spoils" or d.light then d.num:SetTextColor(1, 1, 1) else d.num:SetTextColor(.22, .12, .08) end
end

local function dress(st, d, plan, size)
  d.plan, d.size = plan, size
  local shape = D.SHAPE[plan.kind]
  d:SetSize(size, size)
  d.tex:SetTexture(D.Texture(plan)); d.tex:SetAlpha(1); d.tex:SetVertexColor(1, 1, 1); rot(d.tex, 0)
  d.num:ClearAllPoints(); d.num:SetPoint("CENTER", d, "CENTER", 0, shape.y * size)
  px(d.num, math.floor(size * shape.size), plan.kind == "spoils" and "OUTLINE" or "")
  d.num:SetAlpha(1); d.num:Show()
  setFace(d, plan.face)
  d.spin = (math.random() < .5 and -1 or 1) * (9 + math.random() * 5)
  d.flick, d.gone, d.burstAt, d.light = 0, nil, nil, nil
  for k, s in ipairs(d.shards) do
    s:SetTexture(D.Texture(plan))
    local cx, cy = (k - 1) % 3, math.floor((k - 1) / 3) % 3
    s:SetTexCoord(cx / 3, (cx + 1) / 3, cy / 3, (cy + 1) / 3)
    s:SetSize(size / 3, size / 3)
    local a = (k / SHARDS) * math.pi * 2 + math.random() * .6
    s.vx, s.vy, s.spin = math.cos(a) * (90 + math.random() * 80), math.sin(a) * (90 + math.random() * 80) + 60, (math.random() - .5) * 14
    s:Hide()
  end
  d.dust:SetSize(size * 1.6, size * 1.6); d.dust:Hide()
  d:Show()
end

-- play one roll: { max, value, label, mode }
local function play(st, roll)
  local plan = roll.mode == "highlow" and D.PlanHighLow(roll.max, roll.value) or D.Plan(roll.max, roll.value)
  local n = #plan.dice
  local size = (plan.sum and 70) or (n == 1 and 92) or 74
  local gap = size + 14
  local w = st.frame:GetWidth()
  for _, d in ipairs(st.dice) do d:Hide(); d.plan = nil end
  -- where each die lands, and where the ones that count close up
  local kept = {}
  if plan.crown then kept[#kept + 1] = "crown" end
  for i, p in ipairs(plan.dice) do if p.keep then kept[#kept + 1] = i end end
  local tight = size * .8
  local compact = {}
  for j, i in ipairs(kept) do compact[i] = (j - (#kept + 1) / 2) * tight end
  local maxDelay = (n - 1) * .09
  local late = false
  for i, p in ipairs(plan.dice) do
    local d = die(st, i)
    dress(st, d, p, size)
    d.x = (i - (n + 1) / 2) * gap
    d.cx = compact[i] or d.x
    d.from = -w / 2 - size - (n - i) * 30
    d.delay = (i - 1) * .09
    if p.early then d.burstAt = d.delay + TUMBLE * (.45 + math.random() * .2)
    elseif not p.keep then late = true end
  end
  st.t1 = TUMBLE + maxDelay + SETTLE                       -- everything landed and seen
  for _, d in ipairs(st.dice) do if d.plan and not d.plan.keep and not d.plan.early then d.burstAt = st.t1 end end
  st.t2 = st.t1 + (late and BURST or 0)                    -- the rest close up
  st.t3 = st.t2 + MERGE                                    -- the sum counts up
  st.crown = nil
  if plan.crown then
    local c = die(st, n + 1)
    dress(st, c, plan.crown, size)
    c.x, c.cx, c.from, c.delay = compact.crown, compact.crown, compact.crown, 0
    c:Hide()
    st.crown = c
  end
  st.label:SetText(roll.label or "")
  st.number:SetText(""); st.number:SetAlpha(0)
  st.flash:SetAlpha(0)
  -- the roller's colour on bone dice (a rival of my class, darker): numbers stay readable
  if roll.tint then
    local c = roll.tint
    for _, d in ipairs(st.dice) do
      if d.plan and d.plan.kind ~= "spoils" and d.plan.kind ~= "coin" then
        d.light = c.dark or nil
        if c.dark then d.tex:SetVertexColor(c[1] * 1.2, c[2] * 1.2, c[3] * 1.2)
        else d.tex:SetVertexColor(c[1] * .65 + .35, c[2] * .65 + .35, c[3] * .65 + .35) end
      end
    end
  end
  st.plan, st.value, st.size, st.t, st.landed, st.mode = plan, roll.value, size, 0, nil, roll.mode
  st.brokeEarly, st.brokeLate = nil, nil
  -- the throw: dice on the table, and a coin's flip when a coin is among them
  -- (a coin alone: only its flip)
  local dice, coins = 0, 0
  for _, p in ipairs(plan.dice) do if p.kind == "coin" then coins = coins + 1 else dice = dice + 1 end end
  if BT.GamePitSound then
    if dice > 0 then BT.GamePitSound("dice_roll") end
    if coins > 0 then BT.GamePitSound("coin") end
  end
  st.crownSounded = nil
  st.frame:Show()
end

local function finish(st)
  st.playing = nil
  local next = table.remove(st.queue, 1)
  if next then st.playing = true; play(st, next) return end
  if st.onDone then pcall(st.onDone) end
end

local function burst(st, d, b)
  d.tex:SetAlpha(1 - math.min(1, b * 4))
  d.num:SetAlpha(1 - math.min(1, b * 3))
  d.dust:Show(); d.dust:ClearAllPoints(); d.dust:SetPoint("CENTER", d, "CENTER")
  d.dust:SetAlpha((1 - b) * .9); d.dust:SetSize(d.size * (1 + b * 1.4), d.size * (1 + b * 1.4))
  for _, s in ipairs(d.shards) do
    s:Show(); s:ClearAllPoints()
    s:SetPoint("CENTER", d, "CENTER", s.vx * b * .5, s.vy * b * .5 - 120 * b * b)
    s:SetAlpha(1 - b); rot(s, s.spin * b)
  end
  if b >= 1 then
    d.gone = true
    d:Hide(); d.dust:Hide()
    for _, s in ipairs(d.shards) do s:Hide() end
  end
end

local function place(st, d, x, y) d:ClearAllPoints(); d:SetPoint("CENTER", st.frame, "CENTER", x, DIE_Y + y) end

local function update(st, dt)
  if not st.playing then return end
  st.t = st.t + dt
  local t = st.t
  for _, d in ipairs(st.dice) do
    if d.plan and not d.gone and d ~= st.crown then
      local coin = d.plan.kind == "coin"
      if d.burstAt and t >= d.burstAt then
        -- one crack for the dice breaking together
        local group = d.plan.early and "brokeEarly" or "brokeLate"
        if not st[group] then st[group] = true; if BT.GamePitSound then BT.GamePitSound("dice_break") end end
        burst(st, d, math.min(1, (t - d.burstAt) / BURST))
      elseif t < d.delay + TUMBLE then
        local p = math.max(0, (t - d.delay) / TUMBLE)
        local ease = 1 - (1 - p) ^ 3
        local bounce = math.abs(math.sin(p * math.pi * 3)) * (1 - p) * 46
        place(st, d, d.from + (d.x - d.from) * ease, bounce)
        if coin then
          -- the coin flips: it narrows to its edge and shows the other face
          local a = d.spin * (1 - ease) * 2.2
          local c = math.cos(a)
          d:SetWidth(d.size * math.max(.06, math.abs(c)))
          d.num:SetShown(math.abs(c) > .35)
          setFace(d, c >= 0 and d.plan.face or (d.plan.low == d.plan.high and d.plan.face or (d.plan.low + d.plan.high - d.plan.face)))
        else
          rot(d.tex, d.spin * (1 - ease))
          d.flick = d.flick - dt
          if d.flick <= 0 then
            d.flick = .06 + p * .1
            setFace(d, math.random(d.plan.low, d.plan.high))
          end
        end
      else
        rot(d.tex, 0)
        if coin then d:SetWidth(d.size); d.num:Show() end
        setFace(d, d.plan.face)
        local m = t > st.t2 and math.min(1, (t - st.t2) / MERGE) or 0
        m = 1 - (1 - m) ^ 2
        place(st, d, d.x + (d.cx - d.x) * m, 0)
      end
    end
  end
  -- 1000: the golden coin with its 1 flips in front of the zeros
  local c = st.crown
  if c and t >= st.t2 and not st.crownSounded then
    st.crownSounded = true
    if BT.GamePitSound then BT.GamePitSound("coin") end
  end
  if c and t >= st.t2 then
    local m = math.min(1, (t - st.t2) / MERGE)
    c:Show(); place(st, c, c.cx, (1 - m) * 40)
    local a = (1 - m) * 9
    c:SetWidth(c.size * math.max(.06, math.abs(math.cos(a)))); c.num:SetShown(math.abs(math.cos(a)) > .35)
  end
  if st.plan.golden and t >= st.t2 then
    st.flash:SetVertexColor(1, .75, .2)
    st.flash:SetAlpha(.9 * (1 - math.min(1, (t - st.t2) / (MERGE + COUNT + HOLD))))
  end
  -- High / Low: now the faces add up, under the dice
  if st.plan.sum and t >= st.t3 then
    local r = math.min(1, (t - st.t3) / COUNT)
    st.number:SetAlpha(1)
    st.number:SetText("= " .. math.floor(st.value * r + .5))
    st.number:SetTextColor(.95, .90, .80)
    px(st.number, math.floor(30 + 8 * math.sin(r * math.pi)))
    if r < 1 then
      st.flash:SetVertexColor(.9, .85, .75); st.flash:SetAlpha(.35 * r)
    else
      st.flash:SetAlpha(math.max(0, .35 - (t - st.t3 - COUNT) / HOLD * .35))
    end
  end
  if not st.landed and t >= math.max(TUMBLE + SETTLE, 1.6) then
    st.landed = true
    -- Death Roll: a darker bell with more dissonance near 1
    if st.mode == "deathroll" and BT.GamePitSound then
      BT.GamePitSound(("harp_%02d"):format(D.Tension(st.value)))
    end
  end
  if t >= st.t3 + COUNT + HOLD then finish(st) end
end

-- queue a roll: { max, value, label, mode = "highlow" | nil }
function D.Roll(st, roll)
  if not st.frame:GetScript("OnUpdate") then st.frame:SetScript("OnUpdate", function(_, dt) update(st, dt) end) end
  if st.playing then st.queue[#st.queue + 1] = roll return end
  st.playing = true
  play(st, roll)
end
-- off the table (a new table, back to the lobby, a new game)
function D.Clear(st)
  wipe(st.queue)
  st.frame:Hide()
  st.playing = nil
end
function D.Busy(st) return st.playing and true or false end
-- the dice of the last roll still on the table
function D.Shown(st) return st.frame:IsShown() end

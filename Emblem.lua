local ADDON, BT = ...

-- ============================================================================
--  Emblem: puts the guild logo in chat and speech bubbles.
--
--  Rules (see Config.lua):
--    * "Blacktide" / "Black Tide"           -> logo right after the word
--    * "Tide" + "Rise/Rising/Rises" in the
--      same sentence                         -> logo at the end of the sentence
--  Item links, textures and colored text are never touched.
--  Logo size: "emblemSize" for chat frames (guild chat too), "emblemBubbleSize" for speech
--  bubbles ("shield" = the small shield icon at text height, one line; 1 normal, 2 large, 3 huge).
-- ============================================================================
local Emblem = {}
BT.Emblem = Emblem

local MAX_LOGOS = 3
local SIZES = { 0, 30, 44 }   -- 0 = same height as the text

local function protect(msg)
  local saved, n = {}, 0
  local function stash(s)
    n = n + 1
    saved[n] = s
    return "\1" .. n .. "\2"
  end
  msg = msg:gsub("|c%x%x%x%x%x%x%x%x.-|r", stash)
  msg = msg:gsub("|H.-|h.-|h", stash)
  msg = msg:gsub("|T.-|t", stash)
  msg = msg:gsub("|A.-|a", stash)
  -- A bracketed guild label is metadata. Keep later prose eligible.
  msg = msg:gsub("%[%s*%a+%s*%a*%s*%]", function(label)
    if label:lower():gsub("%s+", "")=="[blacktide]" then return stash(label) end
  end)
  return msg, saved
end

local function restore(msg, saved)
  return (msg:gsub("\1(%d+)\2", function(i) return saved[tonumber(i)] end))
end

local function wordHit(seg, words)
  local bs, be
  for _, w in ipairs(words) do
    local pat = "%f[%a]" .. (w:gsub(" ", "%%s+")) .. "%f[%A]"
    local s, e = seg:find(pat)
    if s and (not bs or s < bs) then bs, be = s, e end
  end
  return bs, be
end

local function sentences(s)
  local out, init = {}, 1
  while true do
    local a, b = s:find("[^%.!%?]+[%.!%?]*", init)
    if not a then break end
    out[#out + 1] = { a, b }
    init = b + 1
  end
  return out
end

local function quickReject(lower)
  for _, cfg in pairs(BT.Config.guilds) do
    local quick = cfg.emblem and cfg.emblem.quick or {}
    for _, q in ipairs(quick) do
      if lower:find(q, 1, true) then return false end
    end
  end
  return true
end

-- Returns the processed text (same text when nothing matched).
function Emblem.Process(msg, bubble)
  if BT.db and ((bubble and BT.db.emblemBubbles==false) or (not bubble and BT.db.emblemChat==false)) then return msg end
  if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return msg end
  if msg == "" then return msg end
  local lower0 = msg:lower()
  if quickReject(lower0) then return msg end
  if msg:find("Media\\logo", 1, true) or msg:find("Media\\BlacktideIcon", 1, true) then return msg end

  local prot, saved = protect(msg)
  local lower = prot:lower()
  local segs = sentences(lower)
  local ins, count = {}, 0
  local size = BT.db and BT.db.emblemSize
  if bubble and BT.db and BT.db.emblemBubbleSize then size = BT.db.emblemBubbleSize end
  local shield = (size == "shield")
  local px = shield and 0 or (SIZES[size or 3] or 44)

  for key, cfg in pairs(BT.Config.guilds) do
    local em = cfg.emblem
    if em then
      local art = (key == "blacktide" or cfg.key == "blacktide") and BT.Config.icon or (shield and (cfg.icon or BT.Config.icon) or (cfg.chatLogo or cfg.logo))   -- shield: one line, like the minimap button
      local tag = " |T" .. art .. ":" .. px .. "|t"   -- (chatLogo: transparent margin = a gap between lines)
      for _, sp in ipairs(segs) do
        if count >= MAX_LOGOS then break end
        local seg = lower:sub(sp[1], sp[2])
        local done = false
        if em.direct then
          local a, b = wordHit(seg, em.direct)
          if a then
            local pos = sp[1] + b - 1
            if not ins[pos] then ins[pos] = tag; count = count + 1 end
            done = true
          end
        end
        if not done and em.pairs then
          for _, pair in ipairs(em.pairs) do
            if wordHit(seg, pair[1]) and wordHit(seg, pair[2]) then
              local e = sp[2]
              while e > sp[1] and lower:sub(e, e):match("%s") do e = e - 1 end
              if not ins[e] then ins[e] = tag; count = count + 1 end
              break
            end
          end
        end
      end
    end
  end

  if count == 0 then return msg end

  local positions = {}
  for pos in pairs(ins) do positions[#positions + 1] = pos end
  table.sort(positions)
  local parts, last = {}, 1
  for _, pos in ipairs(positions) do
    parts[#parts + 1] = prot:sub(last, pos)
    parts[#parts + 1] = ins[pos]
    last = pos + 1
  end
  parts[#parts + 1] = prot:sub(last)
  return restore(table.concat(parts), saved)
end

-- ---------------------------------------------------------------------------
--  Chat filter
-- ---------------------------------------------------------------------------
local CHAT_EVENTS = {
  "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
  "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
  "CHAT_MSG_RAID_WARNING", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
  "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_CHANNEL",
}

local function chatFilter(_, _, msg, ...)
  if not BT.db or not BT.db.emblemChat then return false end
  if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return false end
  local ok, newMsg = pcall(Emblem.Process, msg)
  if ok and type(newMsg) == "string" and not (issecretvalue and issecretvalue(newMsg)) and newMsg ~= msg then
    return false, newMsg, ...
  end
  return false
end

BT.On("PLAYER_LOGIN", function()
  -- first time with separate sizes: bubbles start at the size chosen for chat
  if BT.db and not BT.db.emblemBubbleSize then BT.db.emblemBubbleSize = BT.db.emblemSize or 3 end
  -- 1.3.13: chat starts at the one-line shield. Saves still on the old
  -- default (huge) move to it once; bubbles keep their size.
  if BT.db and not BT.db.emblemShieldDefault then
    if BT.db.emblemSize == 3 then BT.db.emblemSize = "shield" end
    BT.db.emblemShieldDefault = true
  end
  if not ChatFrame_AddMessageEventFilter then return end
  for _, ev in ipairs(CHAT_EVENTS) do
    pcall(ChatFrame_AddMessageEventFilter, ev, chatFilter)
  end
end)

-- ---------------------------------------------------------------------------
--  Speech bubbles
-- ---------------------------------------------------------------------------
local processed = setmetatable({}, { __mode = "k" })

local function findString(bubble)
  local kids = { bubble:GetChildren() }
  for _, c in ipairs(kids) do
    if c.String then return c.String end
  end
  local regions = { bubble:GetRegions() }
  for _, r in ipairs(regions) do
    if r.GetObjectType and r:GetObjectType() == "FontString" then return r end
  end
end

local function scanBubbles()
  if not BT.db or not BT.db.emblemBubbles then return end
  if not (C_ChatBubbles and C_ChatBubbles.GetAllChatBubbles) then return end
  local ok, bubbles = pcall(C_ChatBubbles.GetAllChatBubbles, false)
  if not ok or type(bubbles) ~= "table" then return end
  for _, b in ipairs(bubbles) do
    local fs = findString(b)
    if fs then
      local text = fs:GetText()
      if type(text) == "string" and not (issecretvalue and issecretvalue(text)) and processed[b] ~= text then
        local newText = Emblem.Process(text, true)
        if newText ~= text then
          fs:SetText(newText)
          processed[b] = fs:GetText()
        else
          processed[b] = text
        end
      end
    end
  end
end

local function queueScan()
  BT.After(0.05, scanBubbles)
  BT.After(0.3, scanBubbles)
end

for _, ev in ipairs({ "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
                      "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_YELL" }) do
  BT.On(ev, queueScan)
end

local ADDON, BT = ...

-- ============================================================================
--  Security: every trust decision of the addon in one place.
--
--  The rule: trust what the game server vouches for (the sender's character
--  name, the guild channel, my own guild roster) and nothing a message says
--  about itself. The community channel is open to anyone (its name ships in
--  the addon), so a message there can claim any guild.
--
--  The one thing that must work across guilds, the list of community guilds,
--  is therefore SIGNED: Blacktide (Config.authority) holds a private key that
--  never leaves its leaders' computers; every copy of the addon has the
--  matching public key and checks the signature. Nobody without the private
--  key can make a list that any client accepts.
--
--    Signature: RSA (PKCS#1 v1.5) over SHA-256, written here in plain Lua
--    (the game has no crypto). Verifying costs ~20 multiplications;
--    signing (only the key holder, rarely) runs over a few frames.
-- ============================================================================
local S = {}
BT.Security = S

-- ---------------------------------------------------------------------------
--  Small helpers: who is who
-- ---------------------------------------------------------------------------
-- on my guild roster (server data)
function S.IsGuildmate(name) return name ~= nil and BT.roster[name] ~= nil end

-- officer of my guild (server data: rank)
function S.IsOfficer(name) return name ~= nil and BT.IsOfficerName(name) end

-- ---------------------------------------------------------------------------
--  Limits: rate limiting and bounded tables (so invented names can't make
--  lists grow forever)
-- ---------------------------------------------------------------------------
local buckets = {}

-- true when `key` may act now (at most once every `seconds` per bucket)
function S.Allow(bucket, key, seconds)
  local b = buckets[bucket]
  if not b then b = { n = 0, t = {} }; buckets[bucket] = b end
  local now = GetTime()
  local last = b.t[key]
  if last and now - last < seconds then return false end
  if not last then b.n = b.n + 1 end
  b.t[key] = now
  if b.n > 300 then           -- forget old keys
    for k, t in pairs(b.t) do
      if now - t > seconds then b.t[k] = nil; b.n = b.n - 1 end
    end
  end
  return true
end

-- at most `max` hits per `window` seconds per key (per-sender message budget)
local budgets, nBudgets = {}, 0
function S.Budget(key, max, window)
  local now = GetTime()
  local b = budgets[key]
  if not b or now - b.s >= window then
    if not b then
      nBudgets = nBudgets + 1
      if nBudgets > 3000 then budgets, nBudgets = {}, 1 end
    end
    b = { s = now, n = 0 }
    budgets[key] = b
  end
  b.n = b.n + 1
  return b.n <= max
end

-- keep at most `max` entries in tbl, dropping the oldest (by field `field`)
function S.Cap(tbl, max, field)
  local list = {}
  for k, v in pairs(tbl) do list[#list + 1] = { k = k, t = (type(v) == "table" and tonumber(v[field or "t"])) or 0 } end
  if #list <= max then return end
  table.sort(list, function(a, b) return a.t < b.t end)
  for i = 1, #list - max do tbl[list[i].k] = nil end
end

-- ---------------------------------------------------------------------------
--  Cleaning received text
-- ---------------------------------------------------------------------------
-- plain text: no escape sequences at all
function S.CleanText(s, max)
  s = BT.Trim((tostring(s or ""):gsub("%c", " "):gsub("|", "/")))
  return max and BT.Clip(s, max) or s
end

-- names (guilds / characters): also no separators of our own formats
function S.CleanName(s, max)
  return BT.Clip(BT.Trim((tostring(s or ""):gsub("[%c|%^;~:]", ""))), max or 40)
end

-- chat lines from other guilds: only WELL-FORMED item / spell / enchant /
-- quest links are rebuilt (color + numeric data + [name]); every other "|"
-- (colors, textures, other links, broken links) becomes a plain "/", so an
-- ally can't fake system or officer lines.
local SAFE_LINKS = { item = true, spell = true, enchant = true, quest = true }

-- Security review 0.8.3, #4: a link's color and [text] are the sender's to
-- write, so a forged link could read like a system or officer line. Each
-- link is REBUILT from the game's own data: the item's real name and quality
-- color, the spell's real name, the quest's real title. When the game doesn't
-- know an item or a quest yet, use a numeric label until the client can load it.
local function itemInfo(id)
  local api = C_Item
  local function lookup(get)
    if not get then return end
    local ok,name,_,quality=pcall(get,id)
    if ok and type(name)=="string" and name~="" and not name:find("[|%c]") then return name,quality end
  end
  local name,quality=lookup(api and api.GetItemInfo)
  if not name and (not api or api.GetItemInfo~=GetItemInfo) then name,quality=lookup(GetItemInfo) end
  if not name and api then name=lookup(api.GetItemNameByID) end
  return name,quality
end

-- The quest's title as this client knows it; never the sender's.
local QUEST_PENDING = "Quest #"
S.QUEST_PENDING = QUEST_PENDING
local function questTitle(id)
  local api = C_QuestLog
  if not api then return end
  for i=1,2 do
    local get = i==1 and api.GetTitleForQuestID or i==2 and api.GetQuestInfo
    local ok,title=pcall(get,id)
    if ok and type(title)=="string" and title~="" and not title:find("[|%c%[%]]") then return title end
  end
end

local function rebuildLink(kind, data, request)
  local id = tonumber(data:match("^:(%-?%d+)"))
  if not id or id<1 or id>2147483647 then return nil end
  if kind == "item" then
    local name,quality=itemInfo(id)
    if not name then
      if request~=false and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
      return "|cffffffff|Hitem:"..id.."|h[#"..id.."]|h|r"
    end
    local hex = "ffffffff"
    local qc = _G.ITEM_QUALITY_COLORS and quality and _G.ITEM_QUALITY_COLORS[quality]
    if qc then
      local candidate = type(qc.hex) == "string" and qc.hex:gsub("^|c", "")
      if candidate and candidate:match("^%x%x%x%x%x%x%x%x$") then
        hex = candidate
      elseif type(qc.r) == "number" and type(qc.g) == "number" and type(qc.b) == "number" then
        local function byte(n) return math.floor(math.max(0, math.min(1, n)) * 255 + 0.5) end
        hex = string.format("ff%02x%02x%02x", byte(qc.r), byte(qc.g), byte(qc.b))
      end
    end
    return "|c" .. hex .. "|Hitem" .. data .. "|h[" .. name .. "]|h|r"
  elseif kind == "spell" or kind == "enchant" then
    local name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id))
    if type(name) ~= "string" or name == "" then return nil end
    return "|cff71d5ff|H" .. kind .. data .. "|h[" .. name .. "]|h|r"
  elseif kind == "quest" then
    local title = questTitle(id)
    if not title then
      -- Like an item the game has not loaded: still a real link to click,
      -- under a numeric label until the client knows the quest's own title.
      local ask = C_QuestLog and C_QuestLog.RequestLoadQuestByID
      if request~=false and ask then pcall(ask, id) end
      return "|cffffff00|Hquest" .. data .. "|h[" .. QUEST_PENDING .. id .. "]|h|r"
    end
    return "|cffffff00|Hquest" .. data .. "|h[" .. title .. "]|h|r"
  end
end

-- A line holds a link still under its numeric label, which the client may
-- yet name. Quests only count where the client can be asked to load one.
function S.LinksPending(text)
  if text:find("|h[#",1,true) then return true end
  return text:find("|h["..QUEST_PENDING,1,true)~=nil and C_QuestLog~=nil and C_QuestLog.RequestLoadQuestByID~=nil
end

-- Only replace item and quest links already sanitized by CleanChat. This also
-- relabels saved links after a client language change, leaving ordinary
-- [#123] alone.
function S.RefreshChatItems(text,request)
  local missing=false
  local function again(kind)
    return function(data)
      if #data>240 then return end
      local link=rebuildLink(kind,data,request==true)
      if link and S.LinksPending(link) then missing=true end
      return link
    end
  end
  local result=text:gsub("|c%x%x%x%x%x%x%x%x|Hitem(:%d+[:%-%d]*)|h%[[^|%[%]]*%]|h|r",again("item"))
  result=result:gsub("|c%x%x%x%x%x%x%x%x|Hquest(:%d+[:%-%d]*)|h%[[^|%[%]]*%]|h|r",again("quest"))
  return result,missing
end

function S.CleanChat(s)
  -- no control characters at all: a forged "\n" would start a fake line of its own
  s = tostring(s or ""):gsub("%c", " "):gsub("|0$", "")
  local keep = {}
  -- Modern clients use named colors (|cnIQ1:) and item links may include
  -- a Player GUID. Neither the remote color nor the remote label is trusted.
  -- Some clients remove the surrounding color when relaying a link.
  s = s:gsub("|cn[%w_]+:(|H)", "%1"):gsub("|c%x%x%x%x%x%x%x%x(|H)", "%1")
  s = s:gsub("(|h)|r", "%1")
  s = s:gsub("|H(%a+)(:[^|]*)|h(%[[^|%[%]]*%])|h", function(kind, data, text)
    if not SAFE_LINKS[kind] then return text end
    if #data > 240 then return text end
    -- Allow only numeric fields and, for items, a complete Player GUID field.
    -- Remove the crafter GUID before rebuilding: it is not needed to inspect
    -- the item and we must not pass untrusted identifiers through to the UI.
    if kind == "item" then
      data = (data .. ":"):gsub(":Player%-%d+%-%x+:", "::"):sub(1, -2)
    end
    if not data:match("^:%d+[:%-%d]*$") then return text end
    local ok, link = pcall(rebuildLink, kind, data)
    if not ok or not link then return text end           -- (unknown to the game: plain text, no link, no color)
    keep[#keep + 1] = link
    return "\1" .. #keep .. "\2"
  end)
  -- A link cut by transport limits must not expose its serialized payload.
  s = s:gsub("|H[^|]*|h(%[[^|%[%]]*%])|h", "%1")
  s = s:gsub("|H[^|]*|h", "")
  s = s:gsub("|H[^|]*$", "")
  s = s:gsub("|", "/")
  s = s:gsub("\1(%d+)\2", function(i) return keep[tonumber(i)] or "" end)
  return s
end

-- ============================================================================
--  SHA-256
-- ============================================================================
local bit = bit
local MOD32 = 4294967296
local band, bor, bxor, bnot, rshift, lshift = bit.band, bit.bor, bit.bxor, bit.bnot, bit.rshift, bit.lshift
local function u(x) return x % MOD32 end
local function rrot(x, n) return u(bor(rshift(x, n), lshift(x, 32 - n))) end
local function x3(a, b, c) return bxor(bxor(a, b), c) end   -- 2-argument calls only (every client)

local K = {
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
}

-- hex SHA-256 of a string (bytes)
function S.SHA256(msg, checkpoint)
  local len = #msg
  msg = msg .. "\128" .. string.rep("\0", (55 - len) % 64)
  local bits = len * 8
  local tail = {}
  for i = 7, 0, -1 do
    tail[#tail + 1] = string.char(math.floor(bits / 2 ^ (8 * i)) % 256)
  end
  msg = msg .. table.concat(tail)
  local h0, h1, h2, h3 = 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a
  local h4, h5, h6, h7 = 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
  local w = {}
  for chunk = 1, #msg, 64 do
    for i = 0, 15 do
      local p = chunk + i * 4
      local b1, b2, b3, b4 = msg:byte(p, p + 3)
      w[i + 1] = ((b1 * 256 + b2) * 256 + b3) * 256 + b4
    end
    for j = 17, 64 do
      local x, y = w[j - 15], w[j - 2]
      local s0 = x3(rrot(x, 7), rrot(x, 18), rshift(x, 3))
      local s1 = x3(rrot(y, 17), rrot(y, 19), rshift(y, 10))
      w[j] = u(w[j - 16] + u(s0) + w[j - 7] + u(s1))
    end
    local a, b, c, d, e, f, g, h = h0, h1, h2, h3, h4, h5, h6, h7
    for j = 1, 64 do
      local S1 = u(x3(rrot(e, 6), rrot(e, 11), rrot(e, 25)))
      local ch = u(bxor(band(e, f), band(u(bnot(e)), g)))
      local t1 = u(h + S1 + ch + K[j] + w[j])
      local S0 = u(x3(rrot(a, 2), rrot(a, 13), rrot(a, 22)))
      local maj = u(x3(band(a, b), band(a, c), band(b, c)))
      local t2 = u(S0 + maj)
      h, g, f, e, d, c, b, a = g, f, e, u(d + t1), c, b, a, u(t1 + t2)
    end
    h0, h1, h2, h3 = u(h0 + a), u(h1 + b), u(h2 + c), u(h3 + d)
    h4, h5, h6, h7 = u(h4 + e), u(h5 + f), u(h6 + g), u(h7 + h)
    if checkpoint and ((chunk-1)/64+1)%4==0 then checkpoint() end
  end
  -- each word as two 16-bit halves: %x on numbers above 2^31 is not safe in every Lua build
  local out = {}
  for _, v in ipairs({ h0, h1, h2, h3, h4, h5, h6, h7 }) do
    out[#out + 1] = string.format("%04x%04x", math.floor(v / 65536), v % 65536)
  end
  return table.concat(out)
end

-- ============================================================================
--  Big numbers (base 2^24 limbs, little endian, 1-based) + Montgomery
-- ============================================================================
local B = 16777216.0        -- 2^24: limb products stay below 2^53 (exact)
local floor = math.floor

local function fromHex(hex, k)
  hex = hex:gsub("^0x", ""):lower()
  local x, i = {}, #hex
  while i > 0 do
    local s = math.max(1, i - 5)
    x[#x + 1] = tonumber(hex:sub(s, i), 16) + 0.0     -- float, like the game's Lua
    i = s - 1
  end
  for j = #x + 1, k or #x do x[j] = 0 end
  return x
end

local function toHex(x, nbytes)
  local parts = {}
  for i = #x, 1, -1 do parts[#parts + 1] = string.format("%06x", x[i]) end
  local h = table.concat(parts):gsub("^0+", "")
  if #h < nbytes * 2 then h = string.rep("0", nbytes * 2 - #h) .. h end
  return h
end

local function geq(a, b, k)
  for i = k, 1, -1 do
    if a[i] ~= b[i] then return a[i] > b[i] end
  end
  return true
end

local function subInPlace(a, b, k)
  local borrow = 0
  for i = 1, k do
    local v = a[i] - b[i] - borrow
    if v < 0 then v = v + B; borrow = 1 else borrow = 0 end
    a[i] = v
  end
end

-- -n^-1 mod 2^24 (n odd)
local function negInv(n0)
  local x = n0
  for _ = 1, 5 do
    -- reduce between steps so every product stays below 2^53 (exact)
    local t = (2 - (n0 * x) % B) % B
    x = (x * t) % B
  end
  return (B - x) % B
end

-- a * b * R^-1 mod n  (CIOS Montgomery multiplication)
local function montMul(a, b, n, np, k)
  local t = {}
  for i = 1, k + 2 do t[i] = 0 end
  for i = 1, k do
    local ai, c = a[i], 0
    for j = 1, k do
      local s = t[j] + ai * b[j] + c
      c = floor(s / B)
      t[j] = s - c * B
    end
    local s = t[k + 1] + c
    c = floor(s / B)
    t[k + 1] = s - c * B
    t[k + 2] = t[k + 2] + c
    local m = (t[1] * np) % B
    s = t[1] + m * n[1]
    c = floor(s / B)
    for j = 2, k do
      s = t[j] + m * n[j] + c
      c = floor(s / B)
      t[j - 1] = s - c * B
    end
    s = t[k + 1] + c
    c = floor(s / B)
    t[k] = s - c * B
    t[k + 1] = t[k + 2] + c
    t[k + 2] = 0
  end
  local r = {}
  for i = 1, k do r[i] = t[i] end
  if t[k + 1] > 0 or geq(r, n, k) then subInPlace(r, n, k) end
  return r
end

local ctxCache = {}
local function context(nHex)
  local c = ctxCache[nHex]
  if c then return c end
  local n = fromHex(nHex)
  local k = #n
  -- R^2 mod n, R = B^k: start at 1 and double 2*24*k times
  local x = {}
  for i = 1, k do x[i] = 0 end
  x[1] = 1
  for _ = 1, 2 * 24 * k do
    local carry = 0
    for i = 1, k do
      local v = x[i] * 2 + carry
      if v >= B then x[i] = v - B; carry = 1 else x[i] = v; carry = 0 end
    end
    if carry == 1 or geq(x, n, k) then subInPlace(x, n, k) end
  end
  c = { n = n, k = k, np = negInv(n[1]), r2 = x, bytes = #nHex / 2 }
  ctxCache[nHex] = c
  return c
end

-- base ^ exp mod n (exp as hex). yieldEvery: inside a coroutine, yield
-- every that many multiplications so long work spreads over frames.
local function modPow(baseHex, expHex, nHex, yieldEvery)
  local c = context(nHex)
  local k, n, np = c.k, c.n, c.np
  local base = fromHex(baseHex, k)
  local bm = montMul(base, c.r2, n, np, k)
  local one = { 1 }
  for i = 2, k do one[i] = 0 end
  local r = montMul(one, c.r2, n, np, k)        -- R mod n (Montgomery 1)
  local count = 0
  expHex = expHex:gsub("^0+", "")
  for i = 1, #expHex do
    local d = tonumber(expHex:sub(i, i), 16)
    for bitPos = 3, 0, -1 do
      r = montMul(r, r, n, np, k)
      if floor(d / 2 ^ bitPos) % 2 == 1 then r = montMul(r, bm, n, np, k) end
      count = count + 1
      if yieldEvery and count % yieldEvery == 0 then coroutine.yield() end
    end
  end
  r = montMul(r, one, n, np, k)
  return toHex(r, c.bytes)
end

-- ============================================================================
--  RSA PKCS#1 v1.5 with SHA-256
-- ============================================================================
local DIGEST_INFO = "3031300d060960864801650304020105000420"

local function encoded(msg, nbytes)
  local h = S.SHA256(msg)
  local pad = nbytes - 3 - #DIGEST_INFO / 2 - 32
  return "0001" .. string.rep("ff", pad) .. "00" .. DIGEST_INFO .. h
end

function S.Verify(msg, sigHex, nHex, eHex)
  if type(sigHex) ~= "string" or not sigHex:match("^%x+$") or #sigHex ~= #nHex then return false end
  local ok, out = pcall(modPow, sigHex, eHex or "010001", nHex)
  return ok and out == encoded(msg, #nHex / 2)
end

-- synchronous signing (used by tests; in game use SignAsync)
function S.Sign(msg, dHex, nHex)
  return modPow(encoded(msg, #nHex / 2), dHex, nHex)
end

-- signs over several frames, then calls done(sigHex) (or done(nil, err))
local signer
function S.SignAsync(msg, dHex, nHex, done)
  local co = coroutine.create(function()
    -- a pause every few multiplications: each costs (bits/1024)^2 as much, so a
    -- 2048-bit key pauses 4x as often and each frame stays light (no freeze)
    local every = math.max(4, math.floor(40 * (256 / #nHex) ^ 2))
    return modPow(encoded(msg, #nHex / 2), dHex, nHex, every)
  end)
  signer = signer or CreateFrame("Frame")
  signer:SetScript("OnUpdate", function(self)
    local ok, res = coroutine.resume(co)
    if not ok then
      self:SetScript("OnUpdate", nil)
      done(nil, res)
    elseif coroutine.status(co) == "dead" then
      self:SetScript("OnUpdate", nil)
      done(res)
    end
  end)
end

-- ============================================================================
--  The community authority (Blacktide)
-- ============================================================================
local function authority() return BT.Config.authority or {} end

function S.AuthorityGuild() return authority().guild end

function S.IsAuthorityGuild(g)
  local a = authority().guild
  return a ~= nil and g ~= nil and g:lower() == a:lower()
end

-- Public keys with explicit capabilities. Unknown roles cannot sign documents.
local function ring()
  local a = authority()
  if type(a.keys) == "table" then return a.keys end
  if a.n then return { { name = "Authority", n = a.n, role = "gm" } } end    -- (one key, old config)
  return {}
end
S.Ring = ring

-- The private key (imported by Blacktide's leaders only, /bt authority):
-- { d = private exponent, n = the matching public key, name = which key }.
-- It lives in MEMORY for this session only: saved variables are plain text
-- on disk and readable by every other addon, so it is never saved there
-- (copies saved by 0.8.0 - 0.8.3 are wiped). Import it again after a reload.
local sessionKey

function S.WipeSavedKey()
  if BT.db and BT.db.authorityKey ~= nil then
    BT.db.authorityKey = nil
    return true
  end
end

local function myKey()
  S.WipeSavedKey()
  local k = sessionKey
  if type(k) == "table" and k.d and k.n then
    for _, r in ipairs(ring()) do
      if r.n == k.n then k.role = r.role; return k end           -- still in the ring (not revoked)
    end
  end
  return nil
end

function S.HasKey() return myKey() ~= nil end
function S.KeyName() local k = myKey(); return k and k.name end
function S.KeyRole()
  local k = myKey()
  return k and k.role
end

local function documentRole(msg, role)
  if type(msg) ~= "string" then return false end
  if msg:match("^BBG%-REGISTRY%-1|") then return role == "gm" end
  if msg:match("^BBG%-OFFICERS%-1|") then return role == "gm" or role == "officer" end
  return false
end

-- may this character sign community lists? (key + officer of the authority guild)
local function bst() return type(BT.Trust)=="table" and BT.Trust.Enabled() end
function S.CanRule()
  if bst() then return false end
  if S.KeyRole() ~= "gm" or not S.IsAuthorityGuild(BT.GuildName()) or not BT.IsOfficerSelf() then return false end
  if not GetGuildInfo then return false end
  local _, _, rank = GetGuildInfo("player")
  if issecretvalue and issecretvalue(rank) then return false end
  return type(rank) == "number" and rank >= 0 and rank <= 1
end

-- The signed list of Fleet officers: an officer of ANY ship of the Fleet
-- holding the key (the Armada's own list stays with the authority guild).
-- The key is what counts - a check here only keeps the button from a
-- character that has no business signing.
function S.CanSignOfficers()
  if bst() then return false end
  if (S.KeyRole() ~= "gm" and S.KeyRole() ~= "officer") or not BT.IsOfficerSelf() then return false end
  local g = BT.GuildName()
  if S.IsAuthorityGuild(g) then return true end
  local fleet = BT.CompanyOf and BT.CompanyOf(g)
  return fleet ~= nil and fleet == BT.CompanyOf(authority().guild)
end

-- Removing a guild from the whole BBG Armada: on top of that, only the real
-- guild ranks 0 and 1 (Guild Master, Warchief) - not every officer rank.
function S.CanRemoveGuild()
  if not S.CanRule() then return false end
  local _, _, rankIndex = GetGuildInfo("player")
  return rankIndex ~= nil and rankIndex <= 1
end

-- Verify the exact signed document type against the permitted key roles.
function S.VerifyAuthority(msg, sigHex)
  local e = authority().e
  for _, r in ipairs(ring()) do
    if documentRole(msg, r.role) and type(sigHex) == "string" and #sigHex == #r.n and S.Verify(msg, sigHex, r.n, e) then
      return true, r.name
    end
  end
  return false
end

function S.SignAuthority(msg, done)
  if bst() then done(nil,"bst_offline_signing") return end
  local k = myKey()
  if not k or not documentRole(msg, k.role) then done(nil, "not_authority") return end
  if (msg:match("^BBG%-REGISTRY%-1|") and not S.CanRule()) or (msg:match("^BBG%-OFFICERS%-1|") and not S.CanSignOfficers()) then done(nil, "not_authority") return end
  S.SignAsync(msg, k.d, k.n, done)
end

-- Import a private key (hex). It must belong to one of the ring's public
-- keys: for each, sign a test message and verify it.
function S.ImportKey(dHex, done)
  if bst() then done(false);return end
  dHex = tostring(dHex or ""):gsub("%s", ""):lower()
  local keys = ring()
  if not dHex:match("^%x+$") or #keys == 0 then done(false) return end
  local test, e = "blacktide-key-check", authority().e
  local i = 0
  local function try()
    i = i + 1
    local r = keys[i]
    if not r then done(false) return end
    S.SignAsync(test, dHex, r.n, function(sig)
      if sig and S.Verify(test, sig, r.n, e) then
        sessionKey = { d = dHex, n = r.n, name = r.name, role = r.role }
        done(true, r.name)
      else
        try()
      end
    end)
  end
  try()
end

function S.ForgetKey() sessionKey = nil; S.WipeSavedKey() end

-- ---------------------------------------------------------------------------
--  Key import window (Blacktide leaders): /bt authority
-- ---------------------------------------------------------------------------
local kw
function S.OpenKeyWindow()
  local UI, L, C = BT.UI, BT.L, BT.UI.colors
  if not kw then
    kw = UI.Window("BlacktideAuthorityFrame", 520, 300, "auth_title", { plaqueW = 260 })
    kw.hintFn = function() return "" end
    local c = kw.content
    kw.info = UI.Text(c, BT.Font("GameFontHighlight"))
    kw.info:SetPoint("TOPLEFT", 0, 0)
    kw.info:SetWidth(480)
    kw.info:SetJustifyH("LEFT")
    -- The key is NEVER shown: its text is invisible (a screenshot of this
    -- window must not leak it) and kept inside a clipped frame (a long key
    -- can't spill over the buttons); a line counts what was pasted.
    local holder = CreateFrame("Frame", nil, c, "BackdropTemplate")
    holder:SetSize(480, 60)
    holder:SetPoint("TOPLEFT", 0, -84)
    if holder.SetClipsChildren then holder:SetClipsChildren(true) end
    kw.box = UI.EditBox(holder, 480, 60)
    kw.box:SetPoint("TOPLEFT", 0, 0)
    kw.box:SetMultiLine(true)
    kw.box:SetMaxLetters(4096)            -- a 2048-bit key is 512 characters (with spaces / line breaks: more)
    kw.box:SetTextInsets(8, 8, 6, 6)
    kw.box:SetTextColor(0, 0, 0, 0)
    kw.box:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    kw.count = UI.Text(kw.box, BT.Font("GameFontHighlightSmall"))      -- (on the box itself, above its background)
    kw.count:SetPoint("TOPLEFT", 10, -22)
    kw.count:SetWidth(460)
    kw.count:SetJustifyH("LEFT")
    kw.box:SetScript("OnTextChanged", function(s)
      local n = #((s:GetText() or ""):gsub("%s", ""))
      kw.count:SetText(n > 0 and ("|cffddd6cc" .. BT.Lf("auth_pasted", n) .. "|r") or ("|cff978f9a" .. L.auth_paste_here .. "|r"))
    end)
    kw.box:GetScript("OnTextChanged")(kw.box)
    local imp = UI.Button(c, 160, 26, "auth_import", function()
      kw.status:SetText(L.auth_checking)
      S.ImportKey(kw.box:GetText(), function(ok, keyName)
        kw.box:SetText("")
        kw.status:SetText(ok and ("|cff6fae8f" .. BT.Lf("auth_ok", keyName or "?") .. "|r") or ("|cffd8423f" .. L.auth_bad .. "|r"))
        if ok and BT.Network then BT.Network.Refresh() end
      end)
    end)
    imp:SetPoint("TOPLEFT", 0, -160)
    local forget = UI.Button(c, 160, 26, "auth_forget", function()
      S.ForgetKey()
      kw.status:SetText(L.auth_forgotten)
    end)
    forget:SetPoint("LEFT", imp, "RIGHT", 8, 0)
    kw.status = UI.Text(c, BT.Font("GameFontHighlight"))
    kw.status:SetPoint("TOPLEFT", 0, -196)
    kw.status:SetWidth(480)
    kw.status:SetJustifyH("LEFT")
  end
  kw.info:SetText(BT.Lf("auth_info", S.AuthorityGuild() or "?") .. "\n" ..
    (S.HasKey() and ("|cff6fae8f" .. BT.Lf("auth_has_key", S.KeyName() or "?") .. "|r") or ("|cffddd6cc" .. L.auth_no_key .. "|r")))
  kw.status:SetText("")
  kw:Show()
end

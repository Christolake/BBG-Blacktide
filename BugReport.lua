local ADDON, BT = ...

-- ============================================================================
--  Bug report (/bt bug, or Settings)
--
--  An addon can't send anything over the internet. So the report is turned
--  into ONE link: a new GitHub issue with the title and all the details
--  already filled in. The player copies it (Ctrl+C), pastes it in a browser
--  and presses Submit. The address is Config.bugReport.url (change it there
--  to send reports somewhere else later).
--
--  Included: addon version, game build, language, gamepad mode, whether the
--  player is in a community guild, the addon's last errors and the player's
--  own description. NOT included: character, guild or other players' names.
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local BR = {}
BT.BugReport = BR

-- GitHub refuses a link over about 8,000 characters. A player who is not
-- signed in is sent through the sign-in page first, which encodes the link
-- again (every "%" becomes "%25"), so the budget counts that longer form.
local MAX_URL = 6000
local MAX_ERRORS = 10         -- newest first
local MAX_ERROR_LEN = 360

-- cut to n bytes without splitting a UTF-8 character
local function clip(s, n)
  if #s <= n then return s end
  while n > 0 do
    local b = s:byte(n + 1)
    if b < 0x80 or b >= 0xC0 then break end
    n = n - 1
  end
  return s:sub(1, n)
end

-- bytes that are not valid UTF-8 become "?" (GitHub rejects them). Strict:
-- no overlong form (C0, C1, E0 80-9F, F0 80-8F), no surrogate (ED A0-BF),
-- nothing above U+10FFFF (F4 90+, F5-FF), no character cut short.
local function utf8clean(s)
  if not s:find("[\128-\255]") then return s end
  local out, i, n = {}, 1, #s
  while i <= n do
    local b = s:byte(i)
    local len = b < 0x80 and 1 or (b >= 0xC2 and b <= 0xDF) and 2 or (b >= 0xE0 and b <= 0xEF) and 3
      or (b >= 0xF0 and b <= 0xF4) and 4 or 0
    local ok = len > 0 and i + len - 1 <= n
    if ok and len > 1 then
      -- the second byte's range depends on the first; the others are 80-BF
      local lo, hi = 0x80, 0xBF
      if b == 0xE0 then lo = 0xA0 elseif b == 0xED then hi = 0x9F elseif b == 0xF0 then lo = 0x90 elseif b == 0xF4 then hi = 0x8F end
      local c = s:byte(i + 1)
      if c < lo or c > hi then ok = false end
      for j = i + 2, i + len - 1 do
        c = s:byte(j)
        if c < 0x80 or c > 0xBF then ok = false end
      end
    end
    if ok then out[#out + 1] = s:sub(i, i + len - 1); i = i + len
    else out[#out + 1] = "?"; i = i + 1 end
  end
  return table.concat(out)
end

-- plain text only: no game colour, texture or link codes, no control bytes
function BR.Clean(s, oneLine)
  s = tostring(s or ""):gsub("\1", "")
  s = s:gsub("||", "\1")                               -- a typed "|" (put back below)
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|[rR]", "")
  s = s:gsub("|T[^|]*|t", ""):gsub("|A[^|]*|a", ""):gsub("|K[^|]*|k", "")
  s = s:gsub("|H[^|]*|h", ""):gsub("|h", ""):gsub("|n", "\n")
  s = s:gsub("\r\n?", "\n"):gsub("\t", " ")
  if oneLine then s = s:gsub("\n", " ") end
  s = s:gsub("%z", ""):gsub("[\2-\9\11-\31\127]", ""):gsub("\1", "|")
  return utf8clean(s)
end

-- percent-encode (UTF-8 bytes) for a URL
local function enc(s)
  return (tostring(s or ""):gsub("[^%w%-%._~]", function(c) return string.format("%%%02X", c:byte()) end))
end

-- the addon's own errors: this session first, then the saved ones
local function errorLines()
  local out, seen = {}, {}
  for i = #BT.errors, 1, -1 do
    local e = BT.errors[i]
    if not seen[e] then seen[e] = true; out[#out + 1] = e end
    if #out >= MAX_ERRORS then break end
  end
  for i = #(BT.db.errorLog or {}), 1, -1 do
    if #out >= MAX_ERRORS then break end
    local x = BT.db.errorLog[i]
    if x and x.e and not seen[x.e] then
      seen[x.e] = true
      out[#out + 1] = x.e .. "  (v" .. tostring(x.v) .. ", " .. (date and date("%Y-%m-%d %H:%M", x.t or 0) or "?") .. ")"
    end
  end
  -- never send names: my name, my guild, my guildmates, community / allied
  -- guilds and players seen in other guilds are replaced (longest first)
  local names = {}
  local function add(n, tag)
    if type(n) == "string" and #n >= 3 then names[#names + 1] = { n = n, tag = tag } end
  end
  add(BT.me, "<me>")
  add(BT.GuildName(), "<guild>")
  for n in pairs(BT.roster or {}) do add(n, "<player>") end
  if BT.Registry then for _, g in ipairs(BT.Registry.Members()) do add(g, "<guild>") end end
  for g in pairs(BT.db.communitySeen or {}) do add(g, "<guild>") end
  for n in pairs(BT.db.versions or {}) do add(n, "<player>") end
  for _, r in pairs((BT.Network and BT.Network.allyRoster) or {}) do
    for _, m in ipairs(r.members or {}) do add(m.name, "<player>") end
  end
  table.sort(names, function(a, b) return #a.n > #b.n end)
  for i, e in ipairs(out) do
    -- plain text first: a name with a game code inside it ("Na|rme") would
    -- pass the replacement and be whole again once the code is removed
    e = BR.Clean(e, true)
    for _, x in ipairs(names) do
      e = e:gsub((x.n:gsub("%p", "%%%0")), x.tag)
    end
    out[i] = clip(e, MAX_ERROR_LEN)
  end
  return out
end

-- the report as plain text (shown to the player, and the issue body)
-- errs / keep: (from BR.Link) the error lines, and how many of the newest fit
function BR.Text(description, errs, keep)
  local _, build, _, iface = GetBuildInfo()
  if not errs then description = BT.Trim(BR.Clean(description)) end
  local lines = {
    "**What happened**",
    description ~= "" and description or "(no description)",
    "",
    "**Details**",
    "- Addon version: " .. BT.Config.version,
    "- Game: build " .. tostring(build) .. ", interface " .. tostring(iface),
    "- Language: " .. tostring(GetLocale and GetLocale() or "?") .. " / addon " .. tostring(BT.db.lang),
    "- Gamepad mode: " .. tostring(BT.db.gamepad) .. (BT.GamePad and BT.GamePad.UIActive() and " (active)" or ""),
    "- In a configured guild: " .. (BT.InGuild() and "yes" or "no") ..
      (BT.Registry and (" | Legacy registry v" .. tostring(BT.Registry.Version())) or ""),
    "- Recovery channel: " .. (BT.Comms.CommunityId() and "connected" or "not connected") ..
      " | lobby: " .. (BT.Comms.LobbyId() and "connected" or "not connected"),
    "",
    "**Recent addon errors**",
  }
  if type(BT.Network)=="table" and BT.Network.ChatDiagnostics then
    local ok,info=pcall(BT.Network.ChatDiagnostics)
    if ok and type(info)=="string" then table.insert(lines,#lines-1,"- Company status: "..BR.Clean(info,true)) end
  end
  errs = errs or errorLines()
  keep = math.min(keep or #errs, #errs)
  if #errs == 0 then lines[#lines + 1] = "(none recorded)" end
  for i = 1, keep do lines[#lines + 1] = "    " .. errs[i] end
  if keep < #errs then lines[#lines + 1] = "(" .. (#errs - keep) .. " older left out)" end
  return table.concat(lines, "\n")
end

-- the ready-to-paste link
-- returns the link, the report text, and true when the report was shortened
function BR.Link(title, description)
  local base = (BT.Config.bugReport and BT.Config.bugReport.url) or ""
  title = BT.Trim(BR.Clean(title, true))
  title = clip(title ~= "" and title or BT.L.bug_default_title, 200)
  description = BT.Trim(BR.Clean(description))
  local errs = errorLines()
  local keep, body, url = #errs
  local head = base .. "?title=" .. enc("[" .. BT.Config.version .. "] " .. title) .. "&body="
  -- the length the sign-in page gives the link: 2 more for every "%"
  local function cost(s)
    local _, escapes = s:gsub("%%", "")
    return #s + 2 * escapes
  end
  local function make()
    body = BR.Text(description, errs, keep)
    url = head .. enc(body)
    return cost(url) <= MAX_URL
  end
  local fits = make()
  -- too long: leave out the oldest errors and shorten the description, but
  -- keep the two newest errors and the start of the description to the last
  local full = description
  local function shrink(minKeep, minLen)
    while not fits and keep > minKeep do keep = keep - 1; fits = make() end
    while not fits and #description > minLen do
      description = clip(description, math.max(minLen, math.floor(#description * 0.8)))
      fits = make()
    end
  end
  shrink(2, 300)
  shrink(0, 40)
  -- still too long (the details alone): cut the text where the link is full,
  -- between two characters, so the link is never over the limit
  local hardCut = not fits
  if hardCut then
    local room, n = MAX_URL - cost(head), 0
    for i = 1, #body do
      room = room - (body:find("^[%w%-%._~]", i) and 1 or 5)         -- ("%XX", and 2 more for its "%")
      if room < 0 then break end
      n = i
    end
    body = clip(body, n)
    url = head .. enc(body)
  end
  return url, body, hardCut or keep < #errs or description ~= full
end

-- ---------------------------------------------------------------------------
--  Window
-- ---------------------------------------------------------------------------
local w

local function selectAll(box)
  box:SetFocus()
  box:HighlightText()
end

local function build()
  w = UI.Window("BlacktideBugFrame", 560, 470, "bug_title", { plaqueW = 260 })
  w.hintFn = function() return "" end
  local c = w.content

  local intro = UI.Text(c, BT.Font("GameFontHighlight"), "bug_intro")
  intro:SetPoint("TOPLEFT", 0, 0)
  intro:SetWidth(520)
  intro:SetJustifyH("LEFT")

  local tl = UI.Text(c, BT.Font("GameFontNormal"), "bug_title_lbl")
  tl:SetPoint("TOPLEFT", 0, -46)
  tl:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  w.titleBox = UI.EditBox(c, 420, 24)
  w.titleBox:SetPoint("TOPLEFT", 100, -42)
  w.titleBox:SetMaxLetters(80)

  local dl = UI.Text(c, BT.Font("GameFontNormal"), "bug_desc_lbl")
  dl:SetPoint("TOPLEFT", 0, -78)
  dl:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  w.desc = UI.EditBox(c, 520, 110)
  w.desc:SetPoint("TOPLEFT", 0, -96)
  w.desc:SetMultiLine(true)
  w.desc:SetMaxLetters(800)
  w.desc:SetTextInsets(8, 8, 6, 6)
  w.desc:SetScript("OnEnterPressed", nil)          -- Enter = new line here

  local make = UI.Button(c, 200, 26, "bug_make", function()
    local url, _, cut = BR.Link(w.titleBox:GetText(), w.desc:GetText())
    w.link:SetText(url)
    selectAll(w.link)
    w.status:SetText("|cff6fae8f" .. L.bug_copy_now .. (cut and (" " .. L.bug_shortened) or "") .. "|r")
  end)
  make:SetPoint("TOPLEFT", 0, -216)

  local ll = UI.Text(c, BT.Font("GameFontNormal"), "bug_link_lbl")
  ll:SetPoint("TOPLEFT", 0, -254)
  ll:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  w.link = UI.EditBox(c, 520, 26)
  w.link:SetPoint("TOPLEFT", 0, -272)
  w.link:SetScript("OnEditFocusGained", function(s) s:HighlightText() end)
  w.link:SetScript("OnTextChanged", function(s, user) if user and w.url then s:SetText(w.url); s:HighlightText() end end)
  w.link:HookScript("OnTextChanged", function(s, user) if not user then w.url = s:GetText() end end)

  w.status = UI.Text(c, BT.Font("GameFontHighlightSmall"))
  w.status:SetPoint("TOPLEFT", 0, -306)
  w.status:SetWidth(520)
  w.status:SetJustifyH("LEFT")

  local privacy = UI.Text(c, BT.Font("GameFontHighlightSmall"), "bug_privacy")
  privacy:SetPoint("BOTTOMLEFT", 0, 0)
  privacy:SetWidth(520)
  privacy:SetJustifyH("LEFT")
  privacy:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

  w.ctx.onAction = function(action)
    if action == "BACK" then
      local f = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
      if f then f:ClearFocus() else w:Hide() end
    elseif action == "ACCEPT" and w.url then selectAll(w.link) end
  end
end

function BR.Open()
  if not BT.db then return end
  if not w then build() end
  w.titleBox:SetText("")
  w.desc:SetText("")
  w.link:SetText("")
  w.url = nil
  w.status:SetText(#BT.errors > 0 and BT.Lf("bug_errors_found", #BT.errors) or "")
  w:Show()
end

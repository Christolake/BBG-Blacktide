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

local MAX_URL = 7000          -- browsers / GitHub accept a bit more; stay safe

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
  end
  for i = #(BT.db.errorLog or {}), 1, -1 do
    local x = BT.db.errorLog[i]
    if x and x.e and not seen[x.e] then
      seen[x.e] = true
      out[#out + 1] = x.e .. "  (v" .. tostring(x.v) .. ", " .. (date and date("%Y-%m-%d %H:%M", x.t or 0) or "?") .. ")"
    end
    if #out >= 10 then break end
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
    for _, x in ipairs(names) do
      e = e:gsub((x.n:gsub("%p", "%%%0")), x.tag)
    end
    out[i] = e
  end
  return out
end

-- the report as plain text (shown to the player, and the issue body)
function BR.Text(description)
  local _, build, _, iface = GetBuildInfo()
  local lines = {
    "**What happened**",
    BT.Trim(description) ~= "" and BT.Trim(description) or "(no description)",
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
    if ok and type(info)=="string" then table.insert(lines,#lines-1,"- Company status: "..info) end
  end
  local errs = errorLines()
  if #errs == 0 then lines[#lines + 1] = "(none recorded)" end
  for _, e in ipairs(errs) do lines[#lines + 1] = "    " .. e end
  return table.concat(lines, "\n")
end

-- the ready-to-paste link
function BR.Link(title, description)
  local base = (BT.Config.bugReport and BT.Config.bugReport.url) or ""
  title = BT.Trim(title) ~= "" and BT.Trim(title) or BT.L.bug_default_title
  local body = BR.Text(description)
  local url = base .. "?title=" .. enc("[" .. BT.Config.version .. "] " .. title) .. "&body=" .. enc(body)
  -- too long: drop the oldest errors until it fits
  while #url > MAX_URL and #body > 200 do
    body = body:sub(1, math.floor(#body * 0.8)) .. "\n(...cut)"
    url = base .. "?title=" .. enc("[" .. BT.Config.version .. "] " .. title) .. "&body=" .. enc(body)
  end
  return url, body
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
    local url = BR.Link(w.titleBox:GetText(), w.desc:GetText())
    w.link:SetText(url)
    selectAll(w.link)
    w.status:SetText("|cff6fae8f" .. L.bug_copy_now .. "|r")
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

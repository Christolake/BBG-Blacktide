-- Bug report link (the real BugReport.lua): GitHub must be able to open it.
-- Plain text only, valid UTF-8, short enough even after the sign-in page
-- encodes it again, and the newest errors and the description kept first.
local oldBuild, oldLocale = GetBuildInfo, GetLocale
GetBuildInfo = function() return "1.15.0", "12345", "Jan 1 2026", 11500 end
GetLocale = function() return "enUS" end
local B = {
  UI = { colors = {} },
  L = setmetatable({}, { __index = function(_, k) return k end }),
  Config = { version = "9.9.9", bugReport = { url = "https://example.invalid/issues/new" } },
  Trim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end,
  me = "Testchar", roster = { Matey = {} },
  GuildName = function() return "Test Guild" end,
  InGuild = function() return true end,
  Comms = { CommunityId = function() return 1 end, LobbyId = function() end },
  Network = { ChatDiagnostics = function() return "channel=|cff00ff00joined|r\n| remote=ok" end },
  errors = {}, db = { errorLog = {} },
}
assert(loadfile("BugReport.lua"))("Blacktide", B)
local BR = B.BugReport

local function decode(url)
  local body = url:match("&body=(.*)$") or ""
  return (body:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end
-- Strict UTF-8, checked another way than the addon does: decode each
-- character to its number, then refuse a number that a shorter form could
-- write (overlong), a surrogate, or one past the last character.
local function validUtf8(s)
  local i, n = 1, #s
  while i <= n do
    local b = s:byte(i)
    local extra, value, least
    if b < 128 then extra, value, least = 0, b, 0
    elseif b >= 192 and b < 224 then extra, value, least = 1, b - 192, 128
    elseif b >= 224 and b < 240 then extra, value, least = 2, b - 224, 2048
    elseif b >= 240 and b < 248 then extra, value, least = 3, b - 240, 65536
    else return false end                              -- (a continuation byte first, or F8-FF)
    for j = 1, extra do
      local c = s:byte(i + j)
      if not c or c < 128 or c > 191 then return false end   -- (cut short)
      value = value * 64 + (c - 128)
    end
    if value < least or value > 1114111 or (value >= 55296 and value <= 57343) then return false end
    i = i + extra + 1
  end
  return true
end
local function bytes(...) return string.char(...) end
-- the checker itself, on known vectors
check(validUtf8("plain") and validUtf8(bytes(0xC3, 0xA9)) and validUtf8(bytes(0xE6, 0xBC, 0xA2)) and validUtf8(bytes(0xF0, 0x9F, 0x98, 0x80)),
  "bug report (checker): valid characters of 1 to 4 bytes pass")
check(not validUtf8(bytes(0xC0, 0x80)) and not validUtf8(bytes(0xE0, 0x80, 0x80)) and not validUtf8(bytes(0xED, 0xA0, 0x80))
  and not validUtf8(bytes(0xF4, 0x90, 0x80, 0x80)) and not validUtf8(bytes(0xE6, 0xBC)) and not validUtf8(bytes(0x80)),
  "bug report (checker): overlong, surrogate, too large and cut short fail")
-- the link as the sign-in page carries it: every "%" becomes "%25"
local function cost(url)
  local _, escapes = url:gsub("%%", "")
  return #url + 2 * escapes
end

-- game codes and control bytes
check(BR.Clean("|cffff0000Red|r |Hitem:1:2|h[Sword]|h |TInterface\\Icons\\x:16|t ok") == "Red [Sword]  ok",
  "bug report: colour, link and texture codes are removed")
check(BR.Clean("a||b") == "a|b", "bug report: a typed | is kept once")
check(BR.Clean("|cnRED_FONT_COLOR:Red|r and |cnPURE_GREEN_COLOR:green|r |cnIQ1:x|r") == "Red and green x", "bug report: named colours are removed")
check(BR.Clean("a||cnRED_FONT_COLOR:b |cn: c |cnRED FONT:d") == "a|cnRED_FONT_COLOR:b |cn: c |cnRED FONT:d", "bug report: only a colour code is removed, typed text is kept")
check(BR.Clean("a\0b\r\nc\27d", true) == "ab cd", "bug report: control bytes are removed")
check(BR.Clean("ok \195\169 \195 \255 end") == "ok \195\169 ? ? end", "bug report: broken UTF-8 bytes are replaced")
-- byte by byte: { what, the bytes, what must come out } ("?" = 63)
local Q = 63
local vectors = {
  { "2 bytes, lowest (U+0080)", { 0xC2, 0x80 }, { 0xC2, 0x80 } },
  { "2 bytes, highest (U+07FF)", { 0xDF, 0xBF }, { 0xDF, 0xBF } },
  { "3 bytes, lowest (U+0800)", { 0xE0, 0xA0, 0x80 }, { 0xE0, 0xA0, 0x80 } },
  { "last before the surrogates (U+D7FF)", { 0xED, 0x9F, 0xBF }, { 0xED, 0x9F, 0xBF } },
  { "first after the surrogates (U+E000)", { 0xEE, 0x80, 0x80 }, { 0xEE, 0x80, 0x80 } },
  { "3 bytes, highest (U+FFFF)", { 0xEF, 0xBF, 0xBF }, { 0xEF, 0xBF, 0xBF } },
  { "4 bytes, lowest (U+10000)", { 0xF0, 0x90, 0x80, 0x80 }, { 0xF0, 0x90, 0x80, 0x80 } },
  { "4 bytes, highest (U+10FFFF)", { 0xF4, 0x8F, 0xBF, 0xBF }, { 0xF4, 0x8F, 0xBF, 0xBF } },
  { "overlong 2 bytes (C0 80)", { 0xC0, 0x80 }, { Q, Q } },
  { "overlong 2 bytes (C1 BF)", { 0xC1, 0xBF }, { Q, Q } },
  { "overlong 3 bytes (E0 80 80)", { 0xE0, 0x80, 0x80 }, { Q, Q, Q } },
  { "overlong 3 bytes (E0 9F BF)", { 0xE0, 0x9F, 0xBF }, { Q, Q, Q } },
  { "overlong 4 bytes (F0 80 80 80)", { 0xF0, 0x80, 0x80, 0x80 }, { Q, Q, Q, Q } },
  { "overlong 4 bytes (F0 8F BF BF)", { 0xF0, 0x8F, 0xBF, 0xBF }, { Q, Q, Q, Q } },
  { "first surrogate (ED A0 80)", { 0xED, 0xA0, 0x80 }, { Q, Q, Q } },
  { "last surrogate (ED BF BF)", { 0xED, 0xBF, 0xBF }, { Q, Q, Q } },
  { "past the last character (F4 90 80 80)", { 0xF4, 0x90, 0x80, 0x80 }, { Q, Q, Q, Q } },
  { "no such first byte (F5)", { 0xF5, 0x80, 0x80, 0x80 }, { Q, Q, Q, Q } },
  { "no such byte (FF)", { 0xFF }, { Q } },
  { "a continuation byte alone", { 0x80 }, { Q } },
  { "2 bytes cut short at the end", { 0xC3 }, { Q } },
  { "3 bytes cut short at the end", { 0xE6, 0xBC }, { Q, Q } },
  { "4 bytes cut short at the end", { 0xF0, 0x9F, 0x98 }, { Q, Q, Q } },
  { "3 bytes cut short before a letter", { 0xE6, 0xBC, 0x41 }, { Q, Q, 0x41 } },
  { "2 bytes cut short before another character", { 0xC3, 0xC3, 0xA9 }, { Q, 0xC3, 0xA9 } },
}
for _, v in ipairs(vectors) do
  local got = BR.Clean("a" .. bytes(unpack(v[2])) .. "z")
  check(got == "a" .. bytes(unpack(v[3])) .. "z" and validUtf8(got), "bug report, UTF-8: " .. v[1])
end

-- a short report is left whole
B.errors = { "EVENT: Interface/AddOns/Blacktide/Core.lua:1: |cffff0000boom|r from Testchar of Test Guild" }
local url, body, cut = BR.Link("Title", "It broke.")
check(not cut and body:find("It broke.", 1, true) and decode(url) == body, "bug report: a short report is whole")
check(body:find("boom from <me> of <guild>", 1, true) and not body:find("|c", 1, true),
  "bug report: error lines are plain text without names")
check(body:find("Company status: channel=joined | remote=ok", 1, true), "bug report: the status line is plain text")
-- a name with a game code or a control byte inside it is still a name
B.errors = { "A: Test|cffff0000char|r hit Mat|rey", "B: Test\2char of Test |TInterface\\x:0|tGuild", "C: Te|Hitem:1|hstchar|h and Testchar" }
url, body, cut = BR.Link("Title", "It broke.")
check(not body:find("Testchar", 1, true) and not body:find("Matey", 1, true) and not body:find("Test Guild", 1, true),
  "bug report: a name split by a game code is not put back together")
check(body:find("A: <me> hit <player>", 1, true) and body:find("B: <me> of <guild>", 1, true) and body:find("C: <me> and <me>", 1, true),
  "bug report: and is replaced like any other name")
check(decode(url) == body and not cut, "bug report: (that report is whole)")
B.errors = { "EVENT: Interface/AddOns/Blacktide/Core.lua:1: |cffff0000boom|r from Testchar of Test Guild" }
url, body, cut = BR.Link("Title", "It broke.")
check(url:find("title=%%5B9%.9%.9%%5D%%20Title&body=") ~= nil, "bug report: the title carries the version")
check(not url:find("[^%w%-%._~%%:/%?&=]"), "bug report: the link has only URL-safe characters")

-- an error line is cut at 360 bytes, never inside a character
for _, v in ipairs({ { 359, "\195\169", 359 }, { 358, "\195\169", 360 }, { 358, "\230\188\162", 358 }, { 359, "\240\159\152\128", 359 },
                     { 357, "\240\159\152\128", 357 }, { 356, "\240\159\152\128", 360 } }) do
  B.errors = { string.rep("a", v[1]) .. v[2] .. "tail" }
  url, body, cut = BR.Link("Title", "It broke.")
  local line = body:match("\n    (a[^\n]*)$")
  local want = v[3] == 360 and string.rep("a", v[1]) .. v[2] or string.rep("a", v[3])
  check(line == want and validUtf8(body) and decode(url) == body,
    "bug report: an error line is cut at 360 bytes on a character (" .. v[1] .. " + " .. #v[2] .. ": " .. #(line or "") .. ")")
end
B.errors = {}

-- at most 10 errors, the newest: this session's first, then the saved ones
B.errors = {}
for i = 1, 12 do B.errors[i] = string.format("SESSION%02d: x", i) end
for i = 1, 3 do B.db.errorLog[i] = { t = 0, v = "9.9.8", e = "SAVED" .. i .. ": y" } end
url, body, cut = BR.Link("Many", "errors")
do
  local _, session = body:gsub("SESSION%d%d: x", "")
  check(not cut and session == 10 and body:find("SESSION12:", 1, true) ~= nil and body:find("SESSION03:", 1, true) ~= nil
    and not body:find("SESSION02:", 1, true) and not body:find("SAVED", 1, true),
    "bug report: a short report lists the 10 newest errors, no more (" .. session .. ")")
  B.errors = { "SESSION01: x", "SESSION02: x" }
  for i = 1, 12 do B.db.errorLog[i] = { t = 0, v = "9.9.8", e = string.format("SAVED%02d: y", i) } end
  url, body, cut = BR.Link("Many", "errors")
  local _, saved = body:gsub("SAVED%d%d: y", "")
  check(not cut and saved == 8 and body:find("SAVED12:", 1, true) ~= nil and not body:find("SAVED04:", 1, true),
    "bug report: saved errors fill what is left of the 10 (" .. saved .. ")")
  B.errors, B.db.errorLog = {}, {}
end

-- far too much: many long errors (newest last in the session list) and a long accented description
B.errors = {}
for i = 1, 40 do
  B.errors[i] = "EVENT" .. i .. ": |cffff0000" .. string.rep("\195\177x ", 400) .. "|r\0"
end
for i = 1, 15 do B.db.errorLog[i] = { t = 0, v = "9.9.8", e = "SAVED" .. i .. ": " .. string.rep("y", 280) } end
local longDesc = string.rep("canci\195\179n ", 300)
url, body, cut = BR.Link(string.rep("\195\169", 80), longDesc)
check(cost(url) <= 6000, "bug report: a huge report still fits the link limit (" .. cost(url) .. ")")
check(#url < 8000 and #body < 65536, "bug report: under GitHub's own limits")
check(cut == true, "bug report: says the report was shortened")
check(validUtf8(decode(url)) and decode(url) == body, "bug report: a shortened report is still valid UTF-8")
check(not body:find("%z") and not body:find("|c", 1, true), "bug report: a shortened report has no codes or control bytes")
check(body:find("EVENT40:", 1, true) ~= nil and not body:find("EVENT1:", 1, true) and not body:find("SAVED", 1, true),
  "bug report: the newest error is kept and the oldest are left out")
check(body:find("older left out", 1, true) ~= nil, "bug report: notes that older errors were left out")
check(body:find("canci\195\179n", 1, true) ~= nil and body:find("**Details**", 1, true) ~= nil,
  "bug report: the description and the details stay")

-- a description too long for the link on its own is shortened last
B.errors, B.db.errorLog = {}, {}
url, body, cut = BR.Link("", string.rep("\230\188\162", 800))
check(cost(url) <= 6000 and cut and validUtf8(decode(url)), "bug report: a very long description is cut on a character")
check(url:find("bug_default_title", 1, true) ~= nil, "bug report: an empty title gets the default one")
check(body:find("(none recorded)", 1, true) and not body:find("left out", 1, true) and body:find("\230\188\162", 1, true),
  "bug report: with no errors only the description is shortened, and its start is kept")

-- the details alone are too long (nothing left to leave out): the text is
-- cut where the link is full, on a character, never over the limit
local oldDiag = B.Network.ChatDiagnostics
for _, filler in ipairs({ "\230\188\162", "\195\177x", "plain-text", "\240\159\152\128 " }) do
  B.Network.ChatDiagnostics = function() return string.rep(filler, 4000) end
  url, body, cut = BR.Link("T", "It broke.")
  check(cost(url) <= 6000 and cost(url) > 6000 - 20, "bug report: details too long for the link are cut to the limit (" .. cost(url) .. ")")
  check(cut == true and decode(url) == body and validUtf8(body), "bug report: that cut is on a character and is reported")
  check(body:find("It broke.", 1, true) ~= nil, "bug report: the description comes first and stays")
end
B.Network.ChatDiagnostics = function() return string.rep("\230\188\162", 4000) end
B.errors = { "EVENT: boom" }
url, body, cut = BR.Link(string.rep("\230\188\162", 300), string.rep("\195\177", 3000))
check(cost(url) <= 6000 and cut and validUtf8(decode(url)) and decode(url) == body,
  "bug report: a long title, description and details together still fit (" .. cost(url) .. ")")
local titleText = url:match("title=(.-)&body=")
check(titleText and validUtf8((titleText:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))),
  "bug report: a long title is cut on a character")
B.Network.ChatDiagnostics = oldDiag
B.errors = {}

-- a description cut on its own: the report says so (the window's line is about the report, not the errors)
url, body, cut = BR.Link("Title", string.rep("word ", 2000))
check(cut == true and cost(url) <= 6000 and not body:find("older left out", 1, true), "bug report: a long description alone is reported as shortened")

GetBuildInfo, GetLocale = oldBuild, oldLocale

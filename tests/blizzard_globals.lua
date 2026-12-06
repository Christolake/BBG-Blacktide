-- Prevent known taint triggers: assigning Blizzard-owned globals, even to
-- themselves. Registering only our own dialog/command/frame entries is allowed.
local globals={"StaticPopupDialogs","SlashCmdList","UISpecialFrames","UIPanelWindows","hash_SlashCmdList"}
local function reassigned(source)
  -- Ignore comments; the scanner is intentionally conservative.
  source=source:gsub("%-%-%[%[.-%]%]",""):gsub("%-%-[^\n]*","")
  for _,name in ipairs(globals) do
    if source:match("%f[%w_]"..name.."%f[^%w_]%s*=[^=]")
      or source:match("_G%s*%[%s*['\"]"..name.."['\"]%s*%]%s*=[^=]") then
      return name
    end
  end
end
assert(reassigned("StaticPopupDialogs = StaticPopupDialogs or {}")=="StaticPopupDialogs")
assert(reassigned("_G[\"UISpecialFrames\"] = {}")=="UISpecialFrames")
assert(not reassigned("if StaticPopupDialogs == nil then return end"))
assert(not reassigned("StaticPopupDialogs.MY_DIALOG = {}"))
assert(not reassigned("SlashCmdList['MY_ADDON'] = function() end"))
local files=0
for path in io.lines("Blacktide.toc") do
  path=path:gsub("\r$","")
  if path:match("^[^#].*%.lua$") then
    local f=assert(io.open(path));local source=f:read("*a");f:close()
    assert(not reassigned(source),path.." reassigns a Blizzard global")
    files=files+1
  end
end
assert(files>=30,"TOC scan incomplete")
for _,name in ipairs({"Sandbox","TestEngine","TestCenter","TestNetwork","TestSimulation","TestMVP","TestPilot"}) do
  local path="development/"..name..".lua"
  local f=assert(io.open(path));local source=f:read("*a");f:close()
  assert(not reassigned(source),path.." reassigns a Blizzard global")
end
print("Blizzard global assignment guard OK")

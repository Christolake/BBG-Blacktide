-- Profession icons: every profession with art has both sizes in Media, and the
-- banner and the Workshop ask for them by the game's skill line id.
local names = { "alchemy", "blacksmithing", "cooking", "enchanting", "engineering", "firstaid",
  "fishing", "herbalism", "leatherworking", "mining", "skinning", "tailoring" }
for _, n in ipairs(names) do
  for _, dir in ipairs({ "Media/professions/", "Media/professions/small/" }) do
    local f = io.open(dir .. n .. ".tga", "rb")
    check(f ~= nil, "profession icon " .. dir .. n)
    if f then f:close() end
  end
end
local core = io.open("Core.lua"):read("*a")
check(core:find("function BT.ProfessionIcon", 1, true) ~= nil, "profession icon lookup")
check(io.open("Alerts.lua"):read("*a"):find("icon = BT.ProfessionIcon", 1, true) ~= nil, "profession banners use the profession's badge")

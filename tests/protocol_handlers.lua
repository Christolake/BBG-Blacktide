local seen = {}
for line in io.lines("Blacktide.toc") do
  local path = line:match("^([^#%s]+%.lua)%s*$")
  if path then
    local f=assert(io.open(path,"r")); local source=f:read("*a"); f:close()
    for kind in source:gmatch('%.On%s*%(%s*"([A-Z][A-Z0-9]*)"%s*,') do
      -- Event registrations are long underscore-delimited names; the wire
      -- kinds are plain upper-case alphanumeric tokens.
      if #kind <= 4 then
        assert(not seen[kind], "duplicate wire kind " .. kind .. " in " .. path .. " and " .. tostring(seen[kind]))
        seen[kind]=path
      end
    end
  end
end
assert(seen.RD=="Registry.lua" and seen.RDE=="Rivals.lua")
assert(seen.BPC=="BountyPay.lua")
print("Wire registration audit OK")

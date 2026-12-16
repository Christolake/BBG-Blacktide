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

-- Every kind a file sends on the Company channel by name must be one that
-- channel accepts (Comms.lua FLEET_KINDS): a kind missing there is sent and
-- then dropped by every receiver, silently.
do
  local f=assert(io.open("Comms.lua","r")); local comms=f:read("*a"); f:close()
  local block=assert(comms:match("local FLEET_KINDS = (%b{})"), "FLEET_KINDS not found")
  local accepted,n={},0
  for kind in block:gsub("%-%-[^\n]*",""):gmatch("([A-Z][A-Z0-9]*)%s*=%s*true") do accepted[kind]=true;n=n+1 end
  assert(n>20 and accepted.L and accepted.GP2, "FLEET_KINDS parsed")
  for line in io.lines("Blacktide.toc") do
    local path = line:match("^([^#%s]+%.lua)%s*$")
    if path then
      local h=assert(io.open(path,"r")); local source=h:read("*a"); h:close()
      for _,call in ipairs({ 'Comms%.Fleet%s*%(%s*"([A-Z][A-Z0-9]*)"', 'toCompany%s*%(%s*"([A-Z][A-Z0-9]*)"' }) do
        for kind in source:gmatch(call) do
          assert(accepted[kind], path .. " sends " .. kind .. " on the Company channel, which does not accept it")
        end
      end
    end
  end
  print("Company channel kinds audit OK")
end

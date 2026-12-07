-- Temporary preview must never ship in a published version.
local manifest=assert(io.open("Blacktide.toc","r")); local toc=manifest:read("*a"); manifest:close()
assert(not toc:find("HeraldryUI.lua",1,true), "Remove temporary Warcrest Forge preview before publishing")
-- Publication gate, not a QA test. Never invent an authority revision.
local BT={}
assert(loadfile("Config.lua"))("Blacktide", BT)
local c=BT.Config
local function positive(v) return type(v)=="number" and v>0 and v==math.floor(v) end
assert(positive(c.authority.minVersion), "Registry baseline must be provisioned")
if c.trust.enabled then
  local domain="US:RPPVP:Horde:blacktide"
  assert(positive(c.trust.policyMinVersion[domain]), "Production policy baseline must be provisioned")
  local epoch=c.trust.recoveryMinEpoch[domain]
  assert(type(epoch)=="number" and epoch>=0 and epoch<=999 and epoch==math.floor(epoch), "Recovery baseline must be explicitly provisioned")
else
  assert(positive(c.authority.officersMinVersion), "Production officer baseline must be provisioned")
end
print("Release configuration validated")

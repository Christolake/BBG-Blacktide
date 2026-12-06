-- Python console -> actual addon verifier. All inputs are synthetic and temporary.
bit=bit or bit32 or require("bit")
unpack=unpack or table.unpack
local root=arg[1]
local function read(p)
  local f=assert(io.open(root.."/"..p,"rb"));local v=f:read("*a");f:close();return v
end
local g="Blacktide"
local BT={db={},roster={},Now=function()return 1800000000 end,
  Trim=function(s)return s:match("^%s*(.-)%s*$") end,
  GuildName=function()return g end,Identity=function()return "US:RPPVP:Horde:blacktide" end,
  On=function()end,After=function()end,Comms={On=function()end}}
assert(loadfile("Config.lua"))("Blacktide",BT)
BT.Config.authority.keys={{name="Guild Master",n=read("gm.txt")},{name="Backup (offline)",n=read("backup.txt")}}
BT.Config.trust.rootKeys.gm=read("gm.txt")
BT.Config.trust.recoveryKey=read("backup.txt")
BT.Config.trust.enabled=true
function BT.GuildCfgByName(name)
  for _,c in pairs(BT.Config.guilds) do if c.displayName==name then return c end end
end
BT.MyGuildCfg=function()return BT.GuildCfgByName(g)end
assert(loadfile("Security.lua"))("Blacktide",BT)
assert(loadfile("Trust.lua"))("Blacktide",BT)
assert(loadfile("Officers.lua"))("Blacktide",BT)
local T=BT.Trust
assert(T.ImportSigned(read("initial/01-company-policy.txt")))
assert(T.ImportSigned(read("initial/02-blacktide-officers.txt")))
assert(T.ImportSigned(read("initial/03-tiderises-officers.txt")))
assert(T.Status().active and T.RosterStatus("The Tide Rises").active)
assert(T.ImportSigned(read("recovery/00-recovery.txt")))
assert(not T.Status().active)
assert(not T.ImportSigned(read("initial/01-company-policy.txt")))
assert(T.ImportSigned(read("replacement/01-company-policy.txt")))
assert(T.ImportSigned(read("replacement/02-blacktide-officers.txt")))
assert(T.ImportSigned(read("replacement/03-tiderises-officers.txt")))
assert(T.Status().active and T.RosterStatus("Blacktide").active)
print("Console documents accepted by actual BST verifier")

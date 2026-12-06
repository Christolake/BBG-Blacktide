-- BST foundation: use actual RSA verification, with throw-away public fixtures.
local F = dofile("tests/trust_fixture.lua")
local now, guild, domain = F.now, "Blacktide", "US:RPPVP:Horde:blacktide"
local BT = { db={}, Now=function() return now end, Trim=function(s) return s:match("^%s*(.-)%s*$") end,
  GuildName=function() return guild end, Identity=function() return domain end,
  On=function() end, After=function() end }
assert(loadfile("Config.lua"))("Blacktide", BT)
BT.Config.trust.requireMembership=false
local function guildCfg(g)
  for _,c in pairs(BT.Config.guilds) do if c.displayName == g then return c end end
end
BT.MyGuildCfg=function() return guildCfg(guild) end
BT.CompanyOf=function(g) local c=guildCfg(g); return c and c.company end
assert(loadfile("Security.lua"))("Blacktide",BT)
assert(loadfile("Trust.lua"))("Blacktide",BT)
local T=BT.Trust
local p=F.policies
local function install(k) return T.InstallPolicy(p[k].raw,p[k].sig,"gm") end
check(not T.Status().active and not install("v1"),"BST production default inactive")
BT.Config.trust.enabled=true
check(not install("v1"),"without configured root, fail closed")
BT.Config.trust.rootKeys.gm=F.root
check(not install("wrongdomain"),"root-signed policy cannot cross domains")
check(not install("outsider"),"signed policy cannot admit a standalone guild")
check(not install("rootdelegate"),"root key cannot be reused as delegate")
check(not install("bad_scope"),"unknown delegation scope refused")
check(not install("future"),"future policy refused")
check(not T.InstallPolicy(p.v1.raw,p.v2.sig,"gm"),"wrong signature refused")
check(not T.InstallPolicy(p.v1.raw,p.v1.sig,"unknown"),"unconfigured root refused")
check(install("v1") and T.Status().active,"valid signed policy active")
check(install("v1"),"identical policy idempotent")
check(not install("conflict"),"same revision different policy denied")
local record={domain=domain,policy=1,delegate="council",scope="officer-roster",guild="tiderises",
  subject="Dora",issued=now-10,expires=now+100,sequence=1,payload="example roster payload"}
check(T.VerifyDelegated(record,F.recordSig),"valid delegate record and actual signature")
local function changed(k,v)
  local old=record[k];record[k]=v
  local ok=T.VerifyDelegated(record,F.recordSig)
  record[k]=old
  return ok
end
check(not changed("scope","all"),"no permission expansion")
check(not changed("guild","blacktide"),"no permission across guilds")
check(not changed("subject","Alice"),"no subject substitution")
check(not changed("domain","EU:RPPVP:Horde:blacktide"),"no cross-domain record")
check(not changed("payload","different"),"payload tampering rejected")
check(not changed("sequence",2),"sequence is signed")
check(not changed("policy",2),"policy revision is signed")
check(not changed("expires",now+200),"expiry is signed")
guild="The Tide Rises"
check(T.VerifyDelegated(record,F.recordSig),"same domain on another linked guild")
guild="Artissanus Gherræ"
check(not T.Status().active and not T.VerifyDelegated(record,F.recordSig),"sandbox isolated")
guild="Blacktide"
domain="?:RPPVP:Horde:blacktide"
check(not T.Status().active and not install("v1"),"unknown domain denied")
domain=record.domain
now=F.now+100
check(not T.VerifyDelegated(record,F.recordSig),"expired record denied")
now=F.now+1000
check(not T.Status().active and not T.VerifyDelegated(record,F.recordSig),"expired policy denies privileges")
now=F.now
check(install("v2"),"new root-signed policy revokes missing delegate")
check(not T.VerifyDelegated(record,F.recordSig),"revoked credential denied")
check(not install("v1"),"rollback rejected")
-- Reload verifies saved signature and retains version barrier.
assert(loadfile("Trust.lua"))("Blacktide",BT); T=BT.Trust
check(T.Status().version==2 and not install("v1"),"saved revocation survives reload")
BT.Config.trust.policyMinVersion[domain]=3
check(not T.Status().active and not install("v2"),"configured minimum blocks old policy on fresh install")
BT.Config.trust.policyMinVersion[domain]=0
BT.Config.trust.rootKeys.gm=nil
check(not T.Status().active,"removed root no longer trusted")

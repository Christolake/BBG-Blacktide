-- Actual Console output through isolated game trust and synchronization.
bit=bit or bit32 or require("bit")
unpack=unpack or table.unpack
local root=arg[1]
local function read(name)
  local f=assert(io.open(root.."/"..name,"rb"));local s=f:read("*a");f:close();return s
end
local real={db={untouched=true}}
assert(loadfile(root.."/TestFactories.lua"))("BlacktideDev",real)
assert(loadfile("development/PracticeContext.lua"))("BlacktideDev",real)
local P=real.DevPracticeContext
local wall,elapsed=1800000000,0
local jobs={}
local function after(delay,fn)jobs[#jobs+1]={at=elapsed+delay,fn=fn}end
local function advance(seconds)
  local limit=elapsed+seconds
  while true do
    local best
    for i,j in ipairs(jobs) do if j.at<=limit and (not best or j.at<jobs[best].at) then best=i end end
    if not best then break end
    local j=table.remove(jobs,best);elapsed=j.at;j.fn()
  end
  elapsed=limit
end
local clients={}
local keys={gm=read("gm.txt"),backup=read("backup.txt")}
local function new(role,store)
  local b=P.New(role,store,keys,function()return wall end,function()return elapsed end,after,function(kind,...)
    local args={...};for i,v in ipairs(args)do args[i]=tostring(v)end
    local other=role=="primary" and "officer" or "primary"
    after(.01,function()if clients[other] then clients[other].Receive(role,kind,unpack(args))end end)
    return true
  end,function()end)
  b.Security.SignAsync=function(msg,d,n,done)done(b.Security.Sign(msg,d,n))end
  clients[role]=b
  return b
end
local a,b=new("primary",{}),new("officer",{})
assert(a.Trust.ExportOwnRoster()==read("primary-roster.txt"))
assert(b.Trust.ExportOwnRoster()==read("officer-roster.txt"))
local function importAll(t,dir)
  for _,name in ipairs({"01-company-policy.txt","02-blacktide-officers.txt","03-tiderises-officers.txt"})do
    assert(t.ImportSigned(read(dir.."/"..name)),name)
  end
end
local function sync(source)
  for _=1,4 do source.TrustSync.Announce();advance(90) end
end
local policy=read("initial/01-company-policy.txt")
local function hex(raw)
  return "BSTHEX1:"..raw:gsub(".",function(c)return string.format("%02x",string.byte(c))end)
end
assert(not a.Trust.ImportSigned(policy.."x"))
assert(not a.Trust.ImportPasted(hex(policy.."x"),true))
assert(not a.Trust.ImportPasted("BSTHEX1:xyz",true))
assert(a.Trust.ImportPasted((policy:gsub("|","||")),false))
-- Escaped/normalized paste and portable one-line encoding must verify the
-- original signatures, never bypass the strict signed document import.
assert(a.Trust.Status().active)
assert(a.Trust.ImportPasted(hex(read("initial/02-blacktide-officers.txt")),false))
assert(a.Trust.ImportPasted("\239\187\191"..read("initial/03-tiderises-officers.txt"):gsub("\n","\r\n").."\r\n",false))

assert(not b.Trust.Status().active)
sync(a)
assert(b.Trust.Status().active and b.Trust.RosterStatus("Blacktide").active and b.Trust.RosterStatus("The Tide Rises").active)
assert(a.Officers.CompanyOfficerGuild("QA Tide Guard")=="The Tide Rises")
assert(b.Officers.CompanyOfficerGuild("QA Blacktide Guard")=="Blacktide")
assert(a.Trust.LocalDelegation() and b.Trust.LocalDelegation())
b.db.demoted=true;b.UpdateRoster();assert(not b.Trust.LocalDelegation())
b.db.demoted=nil;b.db.revoked=true;b.UpdateRoster()
assert(b.Trust.LocalRosterChange()=="revocation")
local ok
assert(b.Trust.SignOwnRoster(read("officer-key.txt"),function(v)ok=v end));assert(ok)
sync(b)
assert(not a.Officers.CompanyOfficerGuild("QA Tide Guard"))
assert(not a.Trust.ImportSigned(read("initial/03-tiderises-officers.txt")))
local store=a.db
a=new("primary",store)
assert(a.Trust.Status().active and not a.Officers.CompanyOfficerGuild("QA Tide Guard"))
a.db.offset=89*86400
assert(a.Trust.LocalRosterChange()=="renewal")
a.db.offset=181*86400
assert(not a.Trust.RosterStatus("Blacktide").active)
a.db.offset=0
assert(a.Trust.ImportSigned(read("recovery/00-recovery.txt")))
assert(not a.Trust.Status().active)
assert(not a.Trust.ImportSigned(read("initial/01-company-policy.txt")))
importAll(a.Trust,"replacement")
sync(a)
assert(b.Trust.Status().active and b.Trust.Status().version==1000000001)
assert(a.Trust.Status().active and b.Trust.RosterStatus("Blacktide").active and b.Trust.RosterStatus("The Tide Rises").active)
assert(real.db.untouched and real.Trust==nil and real.Config==nil)
print("Practice: real Console output, two-client sync, rank, revocation, reload, expiry and recovery passed")

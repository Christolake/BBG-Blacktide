-- Independent histories of equal size, and a large identical group.
local a=makeClient("Alice","Blacktide",{Alice={rankIndex=0}},0)
local b=makeClient("Tia","The Tide Rises",{Tia={rankIndex=0}},0)
local member=makeClient("Member","Blacktide",{Member={rankIndex=7}},7)
local function seed(c,who,amt,n)
  local t=math.floor(c.BT.Now()/3600)*3600-3600
  local entries={}
  for i=1,n do entries[i]={t=t,age=3600,k="deposit",who=who,amt=amt,sig="deposit|"..who.."|"..amt} end
  c.BT.Bank.Merge("Blacktide","money",entries)
end
local function count(c) local d=c.BT.Bank.Data("Blacktide");return d and #d.money or 0 end
seed(a,"TestOne",10000,1);seed(b,"TestTwo",20000,1)
a.BT.Ledger.Hello();run(600)
check(count(a)==2 and count(b)==2,"ledger content reconciliation: equal-sized divergent histories converge")
seed(a,"TestRepeat",10000,20)
a.BT.Ledger.Hello();run(600)
check(count(a)==22 and count(b)==22,"ledger cumulative multiplicity survives packet boundaries")
a.BT.Ledger.Hello();run(600)
check(count(a)==22 and count(b)==22,"ledger replay does not inflate multiplicity")
local r=a.BT.Bank.Data("Blacktide").money[#a.BT.Bank.Data("Blacktide").money]
b.BT.Officers.Met("Alice")
local payload=a.BT.Ledger.Encode("money",r)
deliver("Tia","LD2","WHISPER","Alice",table.pack("Blacktide","m",20,payload))
check(count(b)==22,"ledger repeated cumulative observation is idempotent")
deliver("Tia","LD2","WHISPER","Member",table.pack("Blacktide","m",30,payload))
deliver("Member","LD2","WHISPER","Alice",table.pack("Blacktide","m",20,payload))
check(count(b)==22 and count(member)==0,"ledger new protocol preserves private officer-only transport")

-- Large distinct history in a single period forces many SHA blocks.
local t=math.floor(a.BT.Now()/3600)*3600-3600
local rows={}
for i=1,650 do rows[i]={t=t,age=3600,k="deposit",who="Large"..i,amt=i,sig="deposit|Large"..i.."|"..i} end
a.BT.Bank.Merge("Blacktide","money",rows)
a.BT.Ledger.Hello();run(600)
a.BT.Ledger.Hello();run(600)
check(count(a)==672 and count(b)==672,"cooperative ledger reconciles large distinct period across pages")

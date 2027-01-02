-- Fleet Intelligence: real module, simulated roster and transport.
local btRoster = { Alice={rankIndex=0,online=true}, ["Lakhae Sunblight"]={rankIndex=6,online=true}, Offline={rankIndex=6,online=false} }
local trRoster = { Tia={rankIndex=0,online=true}, Tre={rankIndex=3,online=true} }
local A=makeClient("Alice","Blacktide",btRoster,0)
local M=makeClient("Lakhae Sunblight","Blacktide",btRoster,6)
local T=makeClient("Tia","The Tide Rises",trRoster,0)
local X=makeClient("Tre","The Tide Rises",trRoster,3)
local function install(c)
  c.BT.Identity=function(g) return "US:RPPVP:Horde:"..g:lower() end
  c.BT.rosterCount=0
  for _ in pairs(c.BT.roster) do c.BT.rosterCount=c.BT.rosterCount+1 end
  c.BT.RequestRoster=function()
    for _,fn in ipairs(c.events.GUILD_ROSTER_UPDATE or {}) do
      -- Only run Intel's own handler; harness is not a full client.
      if fn==c.intelRoster then fn() end
    end
  end
  assert(loadfile("CompanyIntelligence.lua"))("Blacktide",c.BT)
  c.intelRoster=c.events.GUILD_ROSTER_UPDATE[#c.events.GUILD_ROSTER_UPDATE]
  c.events.PLAYER_LOGIN[#c.events.PLAYER_LOGIN]()
end
for _,c in ipairs({A,M,T,X}) do install(c) end
check(not M.BT.Intelligence.CanView() and not M.BT.RealOfficerSelf(),"developer name does not bypass production authorization")
check(not X.BT.Intelligence.CanView(),"ordinary player cannot view")
check(M.BT.Intelligence.Summary("own",7).observed==0,"before observation nothing is zero-filled")
run(35)
local own=M.BT.Intelligence.Summary("own",7)
local sister=M.BT.Intelligence.Summary("sister",7)
local union=M.BT.Intelligence.Summary("company",7)
check(own.observed==1 and own.average==2,"includes online non-addon characters, excludes offline")
check(sister.observed==1 and sister.average==2,"signed sister officer delivers aggregate")
check(union.observed==1 and union.average==4 and union.possible==672,"combined view uses aligned slots")
local day=math.floor(M.BT.Now()/86400)
local slot=math.floor(M.BT.Now()/900)%96
local function payload(count,shift)
  local a={}
  for i=0,95 do a[i+1]="--" end
  a[slot+1+(shift or 0)]=count
  return table.concat(a)
end
local function foreign(name,p,d)
  deliver(M.me,"FIA","CHANNEL",name,table.pack("tiderises",d or day,p),{guild="The Tide Rises",ch="fleet"})
end
foreign("Tre",payload("zz"))
foreign("Tre",payload("01",-1))
check(M.BT.Intelligence.Summary("sister",7).observed==1,"non-officer cannot forge sister data")
foreign("Tia",payload("01",1))
foreign("Tia",payload("01"),day+1)
foreign("Tia",payload("zz",-1))
foreign("Tia","bad")
check(M.BT.Intelligence.Summary("sister",7).observed==1,"reject malformed, future and oversized values")
foreign("Tia",payload("01",-1))
check(M.BT.Intelligence.Summary("sister",7).observed==2,"valid older slots are merged")
check(M.BT.Intelligence.Summary("company",7).observed==1,"missing other observation excluded")
foreign("Tia",payload("09"))
check(M.BT.Intelligence.Summary("company",7).average==4,"duplicate reports cannot overwrite same-trust history")
deliver(M.me,"FIA","GUILD","Lakhae Sunblight",table.pack("tiderises",day,payload("01",-2)))
check(M.BT.Intelligence.Summary("sister",7).observed==2,"non-officer cannot relay sister")
-- history requested by a guildmate: new client with no data receives the
-- saved own-guild observations from an online peer.
local R=makeClient("Offline","Blacktide",btRoster,6)
install(R)
deliver("Alice","FIQ","GUILD","Offline",table.pack("blacktide","Alice",7))
run(5)
check(R.BT.Intelligence.Summary("own",7).observed==0,"non-officer cannot request history")
btRoster.Offline.rankIndex=0
R.BT.roster.Offline.rankIndex=0
A.BT.roster.Offline.rankIndex=0
deliver("Alice","FIQ","GUILD","Offline",table.pack("blacktide","Alice",7))
run(5)
check(R.BT.Intelligence.Summary("own",7).observed>=1,"officer history sync fills past observations")
check(maxLen<=250,"wire packets stay under 250 bytes")

-- Exercise actual deferred Comms sending, not the simulated network shortcut.
local ticks,sent={},{}
local stamp,policy,officer,peer="generation-1",1,true,true
local domain="US:RPPVP:Horde:blacktide"
local peerGuild="The Tide Rises"
local BT={db={},Config={addonPrefix="BLKT",community={lobby="BBGLobby"}},roster={},
  Trust={Enabled=function() return true end,Domain=function() return domain end,
    Status=function() return {active=true,version=policy} end},
  Fleet={Id=function() return 7 end,TrustStamp=function() return stamp end},
  Officers={CompanyOfficerGuild=function() return peer and peerGuild or nil end,Full=function(n) return n end},
  GuildName=function() return "Blacktide" end,MyGuildCfg=function() return {key="blacktide"} end,
  SameGuild=function(a,b) return a~=nil and b~=nil and a==b end,
  IsSisterGuild=function(g) return g=="The Tide Rises" end,
  InGuild=function() return true end,HasSisterGuild=function() return true end,
  RealOfficerSelf=function() return officer end,SafeName=function(s) return s end,Err=function() end,
  On=function() end,After=function() end,Clip=function(s,n) return s:sub(1,n) end}
local oldTimer,oldSend,oldChat,oldTime=C_Timer,SendAddonMessage,C_ChatInfo,GetTime
C_ChatInfo=nil
C_Timer={NewTicker=function(delay,fn)
  local t={fn=fn};t.Cancel=function() t.dead=true end;ticks[#ticks+1]=t;return t
end}
SendAddonMessage=function(_,msg,dist,target) sent[#sent+1]={msg=msg,dist=dist,target=target} end
local clock=10
GetTime=function() return clock end
assert(loadfile("Comms.lua"))("Blacktide",BT)
local C=BT.Comms
local function drain()
  -- (time moves on between ticks: the Company channel is paced, Comms.lua)
  for _=1,5 do clock=clock+2; for _,t in ipairs(ticks) do if not t.dead then t.fn() end end end
end
C.Fleet("GP2","id",1,1,"text");stamp="generation-2";drain()
check(#sent==0,"queued Company chat discarded after rotation")
C.Fleet("GP2","id",1,1,"valid");drain()
check(#sent==1,"current generation chat delivered")
C.Paced("Dora",1,"LD","payload");peer=false;drain()
check(#sent==1,"queued officer data discarded after recipient revocation")
peer=true
C.Whisper("Dora","FC2",domain,policy,1,"BBGFtest","password","nonce");officer=false;drain()
check(#sent==1,"credential send discarded after local demotion")
officer=true
C.Fleet("AP","message");policy=2;drain()
check(#sent==1,"queued announcement discarded after policy replacement")
C.Paced("Dora",1,"LD","valid");drain()
check(#sent==2,"current authorized officer data delivered")
C.Paced("Dora",1,"LD2","valid");peer=false;drain()
check(#sent==2,"queued new ledger data discarded after recipient revocation")
peer=true
C.Paced("Dora",1,"LS2","valid");policy=3;drain()
check(#sent==2,"queued new ledger summary discarded on policy replacement")
C.Paced("Dora",1,"LD2","valid");drain()
check(#sent==3,"new ledger data delivered under current policy")
-- Legacy officer-only recovery also needs send-time guild/rank checks.
BT.Trust.Enabled=function() return false end
local guild="Blacktide"
BT.GuildName=function() return guild end
C.Broadcast("FK",1,"BBGFtest","password")
C.Broadcast("CK",1,"BBGtest","password")
C.Broadcast("KQ",0)
guild="The Tide Rises";drain()
check(#sent==3,"queued legacy recovery cannot leak to a different guild")
C.Broadcast("FK",1,"BBGFtest","password")
C.Broadcast("CK",1,"BBGtest","password")
officer=false;drain()
check(#sent==3,"queued legacy credentials discarded after demotion")
officer=true
C.Broadcast("FK",1,"BBGFtest","password")
C.Broadcast("CK",1,"BBGtest","password")
drain()
check(#sent==5,"current guild credentials from current officer sent normally")
-- Legacy private messages must survive neither demotion nor revocation.
guild="Blacktide"
for _,kind in ipairs({"FK","LS","LD","LS2","LD2","LKR","XR","XM"}) do
  local before=#sent
  C.Paced("Dora",1,kind,"valid");peer=false;drain()
  check(#sent==before,"legacy "..kind.." discarded after peer revocation")
  peer=true
  C.Whisper("Dora",kind,"valid");officer=false;drain()
  check(#sent==before,"legacy "..kind.." discarded after local demotion")
  officer=true
  C.Paced("Dora",1,kind,"valid");drain()
  check(#sent==before+1,"legacy "..kind.." delivered to authorized officer")
end
local before=#sent
C.Paced("Dora",1,"LD2","valid");guild="The Tide Rises";drain()
check(#sent==before,"legacy private sync discarded after guild change")
guild="Blacktide"
C.Paced("Dora",1,"LD2","valid");peerGuild="Blacktide";drain()
check(#sent==before,"legacy private sync discarded after peer guild change")
peerGuild="The Tide Rises"
C.Paced("Dora",1,"LD2","valid")
for _,t in ipairs(ticks) do if not t.dead then t.fn();break end end
peer=false;drain()
check(#sent==before,"legacy private sync rechecked immediately before transmission")
C.Paced("Dora",1,"LD2","valid");peer=true;drain()
check(#sent==before,"legacy private sync requires authorization at enqueue")
C.Whisper("Dora","FIA","aggregate");officer=false;drain()
check(#sent==before+1,"legacy member intelligence reply remains allowed")
officer=true
before=#sent
C.Paced("Dora",1,"LD2","valid");BT.Trust.Enabled=function() return true end;drain()
check(#sent==before,"legacy private sync discarded when BST mode changes")
BT.Trust.Enabled=function() return false end
peerGuild="Blacktide"
C.Whisper("Dora","FK","credential");drain()
check(#sent==before,"legacy Fleet credential whisper requires sister officer")
BT.rosterFull={["dora-connected"]="Dora"}
BT.Officers.CompanyOfficerGuild=function(n) return n=="Dora" and "Blacktide" or nil end
C.Whisper("Dora-Connected","LS2","valid");drain()
check(#sent==before+1,"connected realm officer matched by exact roster target")
C.Whisper("Dora-Unrelated","LS2","valid");drain()
check(#sent==before+1,"unrelated realm namesake never authorized")
local relayActive = true
BT.ChatRelay = { Guard = function()
  if relayActive then return function() return relayActive end end
end }
before = #sent
C.FleetRelayed("GP", 1, 1, "", "", "relay", "Member", "1")
relayActive = false
drain()
check(#sent == before, "outbound relay policy is checked at real queue send time")
C.Fleet("GP", 1, 1, "", "", "direct", "Member", "0")
drain()
check(#sent == before + 1, "outbound relay policy does not gate direct chat")
-- The kept invitations (GuildLog.lua): officer to officer of ONE guild, in
-- either mode, and only while the guild log lets them go.
do
  local officers,mayGo={Dora=true,["Dana Reef"]=true},true
  BT.IsOfficerName=function(n) return officers[n]==true end
  BT.rosterFull={["dana reef-other"]="Dana Reef"}
  BT.GuildLog={CanSend=function() return mayGo end}
  guild,officer="Blacktide",true
  for _,mode in ipairs({true,false}) do
    BT.Trust.Enabled=function() return mode end
    local name=mode and "trust" or "legacy"
    for _,kind in ipairs({"GIV","GIE"}) do
      local before=#sent
      C.Whisper("Dora",kind,"valid");C.Paced("Dana Reef-Other",4,kind,"valid");drain()
      check(#sent==before+2,name.." "..kind.." delivered to officers of my guild, a connected realm included")
      before=#sent
      C.Paced("Mara",4,kind,"valid");C.Whisper("Dora-Elsewhere",kind,"valid");drain()
      check(#sent==before,name.." "..kind.." never leaves for a member or a namesake of another realm")
      C.Paced("Dora",4,kind,"valid");mayGo=false;drain()
      check(#sent==before,name.." "..kind.." discarded once the setting is off")
      mayGo=true
      C.Paced("Dora",4,kind,"valid");officer=false;drain()
      check(#sent==before,name.." "..kind.." discarded after local demotion")
      officer=true
      C.Paced("Dora",4,kind,"valid");officers.Dora=nil;drain()
      check(#sent==before,name.." "..kind.." discarded after the peer's demotion")
      officers.Dora=true
      C.Paced("Dora",4,kind,"valid");guild="The Tide Rises";drain()
      check(#sent==before,name.." "..kind.." discarded after a guild change")
      guild="Blacktide"
    end
  end
end
C_Timer,SendAddonMessage,C_ChatInfo,GetTime=oldTimer,oldSend,oldChat,oldTime

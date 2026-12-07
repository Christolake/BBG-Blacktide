-- Exercise actual deferred Comms sending, not the simulated network shortcut.
local ticks,sent={},{}
local stamp,policy,officer,peer="generation-1",1,true,true
local domain="US:RPPVP:Horde:blacktide"
local BT={db={},Config={addonPrefix="BLKT",community={lobby="BBGLobby"}},roster={},
  Trust={Enabled=function() return true end,Domain=function() return domain end,
    Status=function() return {active=true,version=policy} end},
  Fleet={Id=function() return 7 end,TrustStamp=function() return stamp end},
  Officers={CompanyOfficerGuild=function() return peer and "The Tide Rises" or nil end,Full=function(n) return n end},
  GuildName=function() return "Blacktide" end,MyGuildCfg=function() return {key="blacktide"} end,
  InGuild=function() return true end,HasSisterGuild=function() return true end,
  RealOfficerSelf=function() return officer end,SafeName=function(s) return s end,Err=function() end,
  On=function() end,After=function() end,Clip=function(s,n) return s:sub(1,n) end}
local oldTimer,oldSend,oldChat,oldTime=C_Timer,SendAddonMessage,C_ChatInfo,GetTime
C_ChatInfo=nil
C_Timer={NewTicker=function(delay,fn)
  local t={fn=fn};t.Cancel=function() t.dead=true end;ticks[#ticks+1]=t;return t
end}
SendAddonMessage=function(_,msg,dist,target) sent[#sent+1]={msg=msg,dist=dist,target=target} end
GetTime=function() return 10 end
assert(loadfile("Comms.lua"))("Blacktide",BT)
local C=BT.Comms
local function drain()
  for _=1,5 do for _,t in ipairs(ticks) do if not t.dead then t.fn() end end end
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
C_Timer,SendAddonMessage,C_ChatInfo,GetTime=oldTimer,oldSend,oldChat,oldTime

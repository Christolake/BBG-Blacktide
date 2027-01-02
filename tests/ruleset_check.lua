local function client(hc)
  local c={now=0,id=3,lines={},sent={},SlashCmdList={},StaticPopupDialogs={}}
  local env=setmetatable(c,{__index=_G})
  c.GetLocale=function() return "enUS" end
  c.GetTime=function() return c.now end
  c.GetChannelName=function() return c.id,"BTProbe482613" end
  c.UnitName=function() return "Self" end
  c.GetBuildInfo=function() return "1.60.2","1","",16002 end
  c.Enum={GameRule={HardcoreRuleset=1,RPRuleset=2,PvPRuleset=3}}
  c.C_GameRules={IsGameRuleActive=function(key) return key==1 and hc end}
  c.C_Timer={After=function(_,fn) c.finish=fn end}
  c.C_ChatInfo={
    RegisterAddonMessagePrefix=function(p) c.prefix=p; return true end,
    SendAddonMessage=function(...) table.insert(c.sent,{...});return true end,
  }
  c.CreateFrame=function() return {RegisterEvent=function() end,SetScript=function(_,_,fn) c.event=fn end} end
  c.StaticPopup_Show=function(key,_,_,data)
    c.accept=function() c.StaticPopupDialogs[key].OnAccept(nil,data) end
  end
  c.print=function(...) table.insert(c.lines,table.concat({...}," ")) end
  setfenv(assert(loadfile("development/RulesetCheck/RulesetCheck.lua")),env)()
  c.event(nil,"PLAYER_LOGIN")
  c.run=c.SlashCmdList.RULESETCHECK
  return c
end
local tx,rx=client(true),client(false)
rx.run("")
rx.run("listen 482613")
tx.run("send 482613")
check(#tx.sent==0 and #rx.sent==0,"ruleset check waits for consent")
tx.id=4
tx.accept()
check(#tx.sent==0,"ruleset check refuses a changed channel")
tx.run("send 482613")
tx.now=21
tx.accept()
check(#tx.sent==0,"ruleset check expires consent")
tx.run("send 482613")
tx.accept()
tx.accept()
local packet=tx.sent[1]
check(#tx.sent==1 and packet[1]==rx.prefix and packet[2]=="P1:482613:HC" and packet[3]=="CHANNEL" and packet[4]==4,"one fixed test signal")
local function deliver(text,id,sender)
  rx.event(nil,"CHAT_MSG_ADDON",packet[1],text,"CHANNEL",sender or "Peer",nil,nil,id)
end
local before=#rx.lines
deliver("P1:482613:OTHER",3)
deliver("P1:482614:HC",3)
deliver(packet[2],4)
deliver(packet[2],3,"Self-Realm")
check(#rx.lines==before,"ruleset check ignores malformed, unrelated and own signals")
deliver(packet[2],3)
deliver(packet[2],3)
check(#rx.lines==before+1 and rx.lines[#rx.lines]:find("HC -> PVE",1,true) and #rx.sent==0,"one local receipt without reply")
rx.run("listen 482613")
rx.now=121
before=#rx.lines
deliver(packet[2],3)
rx.finish()
check(#rx.lines==before+1 and rx.lines[#rx.lines]:find("No signal"),"ruleset check ignores late delivery")

-- Two clients, one live raid. No writes to the points journal.
local sent = {}
local function client(me)
  local b = {me=me,L=setmetatable({},{__index=function(_,k) return k end}),
    Now=function() return 1800000000 end, RaidPoints={View=function() return {raids={}} end},
    RaidLedger={Practicing=function() return false end},
    LootRoll={IAmMasterLooter=function() return me=="Lead" end,
      UnitOf=function(n) return n=="Hand" end,IsMasterLooter=function(n) return n=="Lead" end},
    RaidTeams={TeamsLedBy=function(n) if n=="Lead" or n=="Hand" then return {red=true} end end,
      Info=function() return {leaders={"Lead"}} end,SetBy=function() return {l="Lead",s="Hand"} end}}
  b.Comms={On=function(_,fn) b.receive=fn end,Whisper=function(to,k,...)
    assert(to=="Hand" and k=="RLG")
    sent[#sent+1]={...}
  end}
  b.UI={Menu=function(_,options) b.options=options end}
  assert(loadfile("RaidExport.lua"))("Blacktide",b)
  assert(loadfile("RaidLog.lua"))("Blacktide",b)
  b.open=b.RaidLog.Open
  b.RaidLog.Open=function(s) b.summary=s end
  return b
end
local lead,hand=client("Lead"),client("Hand")
local j=lead.RaidLog
local s={crew="Red",id="q1800000000",people={a={name="Ana",balance=10}}}
-- Rehearsals stay local, even when both clients have live team roles.
lead.RaidLedger.Practicing=function() return true end
j.Start(s)
j.Delivery(s,{item=123,id="drop-1"},s.people.a,20)
check(#sent==0 and not s.logSeq and not j.CanSend("Red","Hand"),"raid log: practice never publishes")
lead.RaidLedger.Practicing=function() return false end
j.Start(s)
j.Scores(s,{item=123,drop="drop-1"},{{member="a",activated=true,balance=30,roll=77}},{"a"})
j.Delivery(s,{item=123,id="drop-1"},s.people.a,20)
check(#sent==3 and not j.CanSend("Blue","Hand"),"raid log: whispers scoped to the team's second")
local master=lead.LootRoll.IAmMasterLooter
lead.LootRoll.IAmMasterLooter=function() return false end
check(not j.CanSend("Red","Hand"),"raid log: stop sharing after master loot changes")
lead.LootRoll.IAmMasterLooter=master
hand.RaidLedger.Practicing=function() return true end
hand.receive("Lead","WHISPER","x",unpack(sent[1]))
hand.RaidLedger.Practicing=function() return false end
hand.receive("Other","WHISPER","x",unpack(sent[1]))
hand.receive("Lead","GUILD","x",unpack(sent[1]))
hand.RaidLog.Menu()
check(#hand.options==1,"raid log: reject non-master and non-whisper")
for _,p in ipairs(sent) do
  for i=1,2 do hand.receive("Lead","WHISPER","x",unpack(p)) end
end
hand.RaidLog.Menu()
hand.options[1].onClick()
local summary=hand.summary
check(#summary.rolls==1 and #summary.loot==1,"raid log: replay ignored")
check(hand.RaidLog.Text(summary):find("77 + 30 = 107",1,true),"raid log: full bonus")
local spent=hand.RaidLog.Text(summary,function(r) return r.delta and r.delta<0 end)
check(spent:find("30 → 10",1,true) and not spent:find("107"),"raid log: confirmed debit filter")
check(hand.RaidExport.CSV(summary):find("provisional") and hand.RaidExport.Discord(summary):find("raid_log_live"),
  "raid log: provisional exports")
local function widget()
  return setmetatable({SetText=function(self,t) self.text=t end},{__index=function() return function() end end})
end
local windows,buttons={},{}
hand.UI.Window=function(_,_,_,key)
  local w=widget()
  w.title,w.content,w.ctx=widget(),widget(),{}
  windows[key]=w
  return w
end
hand.UI.Button=function(_,_,_,key,fn) buttons[key]=fn;return widget() end
hand.UI.Text=widget
hand.UI.ScrollEditBox=function() return widget(),widget() end
hand.Font=function(key) return key end
hand.open(summary)
windows.raid_log_title.ctx.onAction("ACCEPT")
check(hand.options[2].text=="raid_log_spent","raid log: controller opens filters")
hand.options[2].onClick()
buttons.raid_export_title()
local export=windows.raid_export_title
check(export.entry.text:find("77+30=107",1,true),"raid log: export includes the full raid despite filter")
export.ctx.onAction("ALT")
check(export.entry.text:find(",loot,Ana,",1,true),"raid log: controller switches export to CSV")
hand.RaidPoints.View=function() return {raids={[s.id]=true}} end
hand.RaidLog.Saved()
hand.RaidLog.Menu()
check(#hand.options==1,"raid log: saved journal supersedes the provisional entry")

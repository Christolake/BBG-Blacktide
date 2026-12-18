local ADDON, BT = ...
local L, X = BT.L, BT.RaidExport
local date = date or os.date
local J = {}
BT.RaidLog = J

-- Provisional observations only. The saved ledger always supersedes this cache.
local live, refresh, win
local function leads(team, who)
  local teams = BT.RaidTeams.TeamsLedBy(who)
  return teams and teams[team:lower()]
end

function J.CanSend(team, target)
  local lr = BT.LootRoll
  return team and lr and lr.IAmMasterLooter() and lr.UnitOf(target)
    and not BT.RaidLedger.Practicing() and leads(team,target)
end

local function append(team,id,at,seq,item,drop,name,kind,a,b,result)
  if not live or live.id ~= id or live.team ~= team then
    live = {team=team,id=id,rolls={},loot={},attendance={},seen={},provisional=true}
  end
  if live.seen[seq] then return end
  live.seen[seq] = true
  live.at = math.max(live.at or 0,at)
  local row = {at=at,item=item,award=drop,name=name,seq=seq}
  if kind == "S" then return end
  if kind == "D" then
    row.delta,row.balance = -a,b
    live.loot[#live.loot+1] = row
  else
    row.roll,row.bonus,row.result,row.tiebreak = a,b,result,kind=="T"
    -- A reviewed choice can replace the first result before delivery.
    if kind=="R" then
      for i,old in ipairs(live.rolls) do
        if old.award==drop and old.name==name and not old.tiebreak then
          if old.seq>seq then return end
          table.remove(live.rolls,i)
          break
        end
      end
    end
    live.rolls[#live.rolls+1] = row
  end
  if refresh then refresh() end
end

local function publish(s,item,drop,name,kind,a,b,result)
  if BT.RaidLedger.Practicing() then return end
  s.logSeq = (s.logSeq or 0)+1
  local fields = {s.crew,s.id,BT.Now(),s.logSeq,item,drop,name,kind,a,b,result}
  append(unpack(fields))
  local info = BT.RaidTeams.Info(s.crew)
  local appointed = BT.RaidTeams.SetBy(s.crew)
  local targets = {}
  for _,who in ipairs(info and info.leaders or {}) do targets[who]=true end
  if appointed then
    targets[appointed.l]=true
    if appointed.s then targets[appointed.s]=true end
  end
  for target in pairs(targets) do
    if target ~= BT.me and J.CanSend(s.crew,target) then
      BT.Comms.Whisper(target,"RLG",unpack(fields))
    end
  end
end

function J.Start(s)
  publish(s,0,"drop-0",BT.me,"S",0,0,"start")
end

function J.Scores(s,record,candidates,winners)
  local won = {}
  for _,id in ipairs(winners) do won[id] = #winners==1 and "win" or "tie" end
  for _,c in ipairs(candidates) do
    publish(s,record.item,record.drop,s.people[c.member].name,record.tiebreak and "T" or "R",
      c.roll,c.activated and c.balance or 0,won[c.member] or "loss")
  end
end

function J.Delivery(s,r,p,debit)
  publish(s,r.item,r.id,p.name,"D",debit,p.balance,"win")
end

local function valid(n,lo,hi)
  return n and n%1==0 and n>=lo and n<=hi
end

BT.Comms.On("RLG",function(sender,dist,_,team,id,at,seq,item,drop,name,kind,a,b,result)
  if dist~="WHISPER" or not result or not BT.LootRoll.IsMasterLooter(sender)
    or BT.RaidLedger.Practicing() or not leads(team,BT.me)
    or #id>64 or not id:match("^[%w_-]+$") or not drop:match("^drop%-%d%d?%d?$")
    or #name>60 or name=="" or name:find("[|%c]") or name:match("^%s*[=+@%-]") then return end
  at,seq,item,a,b = tonumber(at),tonumber(seq),tonumber(item),tonumber(a),tonumber(b)
  local now = BT.Now()
  if not valid(at,now-300,now+30) or not valid(seq,1,20500) or not valid(item,0,99999999)
    or not valid(b,0,60) or (live and live.id~=id and live.at>=at) then return end
  if kind=="S" then
    if seq~=1 or item~=0 or result~="start" then return end
  elseif item==0 then return
  elseif kind=="D" then
    if not valid(a,0,20) or result~="win" then return end
  elseif (kind~="R" and kind~="T") or not valid(a,1,100)
    or (result~="win" and result~="tie" and result~="loss") then return end
  append(team,id,at,seq,item,drop,name,kind,a,b,result)
end)

local function itemName(id)
  local get = C_Item and C_Item.GetItemInfo or GetItemInfo
  return (get and get(id)) or ("#"..id)
end

-- Boss filters are time windows between local kill records, not loot attribution.
local function events(s)
  local rows = {}
  for _,list in ipairs({s.rolls,s.loot}) do
    for _,r in ipairs(list) do rows[#rows+1] = r end
  end
  table.sort(rows,function(a,b)
    if a.at~=b.at then return (a.at or 0)>(b.at or 0) end
    if a.seq and b.seq then return a.seq>b.seq end
    if (a.delta~=nil)~=(b.delta~=nil) then return a.delta~=nil end
    return a.name<b.name
  end)
  return rows
end

function J.Text(s,filter)
  local lines = {}
  for _,r in ipairs(events(s)) do
    if not filter or filter(r) then
      local detail
      if r.delta then
        detail = ("%s   %d Dad KP   (%d → %d)"):format(L.raid_export_loot,r.delta,r.balance-r.delta,r.balance)
      else
        detail = ("%s   %d + %d = %d   %s"):format(r.tiebreak and L.raid_log_tie or L.raid_export_rolls,
          r.roll,r.bonus,r.roll+r.bonus,r.result=="win" and L.raid_export_won or r.result=="tie" and L.raid_log_tie or "")
      end
      lines[#lines+1] = ("%s   %s   %s   %s"):format(r.at and date("%H:%M:%S",r.at) or "",itemName(r.item),r.name,detail)
    end
  end
  return #lines>0 and table.concat(lines,"\n") or L.raid_log_empty
end

function J.Saved()
  if not live or BT.RaidLedger.Practicing() then return end
  local view=BT.RaidPoints.View()
  if not (view and view.raids and view.raids[live.id]) then return end
  local previous=live
  live=nil
  if win and win:IsShown() and win.summary==previous then
    local saved=X.Summary(previous.id,view)
    if saved then J.Open(saved) else win:Hide() end
  end
end

local function filters(s,apply)
  local options = {{text=L.raid_log_all,onClick=function() apply(nil) end},
    {text=L.raid_log_spent,onClick=function() apply(function(r) return r.delta and r.delta<0 end) end}}
  for _,field in ipairs({"name","item"}) do
    local choices,seen = {},{}
    for _,r in ipairs(events(s)) do
      local value = r[field]
      if not seen[value] then
        seen[value] = true
        choices[#choices+1] = {text=field=="name" and value or itemName(value),
          onClick=function() apply(function(row) return row[field]==value end) end}
      end
    end
    if #choices>0 then
      local label = field=="name" and L.raid_log_player or L.raid_export_loot
      options[#options+1] = {text=label,onClick=function() BT.UI.Menu(label,choices) end}
    end
  end
  local bosses = X.Bosses(s)
  for i,boss in ipairs(bosses) do
    local from,to = boss.at,bosses[i+1] and bosses[i+1].at
    options[#options+1] = {text=L.raid_log_after.." "..boss.name,onClick=function()
      apply(function(r) return r.at and r.at>=from and (not to or r.at<to) end)
    end}
  end
  BT.UI.Menu(L.raid_log_filter,options)
end

function J.Open(s)
  local UI = BT.UI
  if not win then
    win = UI.Window(ADDON.."RaidLog",700,420,"raid_log_title")
    local entry,area = UI.ScrollEditBox(win.content,660,290)
    area:SetPoint("TOPLEFT",0,-8)
    entry:EnableMouse(false)
    entry:SetMaxLetters(0)
    local function draw()
      entry:SetText(J.Text(win.summary,win.filter))
      entry:SetCursorPosition(0)
      entry:ClearFocus()
    end
    win.draw = draw
    local function choose()
      filters(win.summary,function(f) win.filter=f;draw() end)
    end
    local function export()
      X.Open(win.summary.id,win.summary.provisional and win.summary or nil)
    end
    UI.Button(win.content,205,26,"raid_log_filter",choose):SetPoint("TOPLEFT",0,-312)
    UI.Button(win.content,205,26,"raid_export_title",export):SetPoint("TOPLEFT",220,-312)
    UI.Button(win.content,205,26,"spoils_raid_history",J.Menu):SetPoint("TOPLEFT",440,-312)
    win.ctx.onAction=function(action)
      if action=="BACK" then win:Hide()
      elseif action=="ACCEPT" then choose()
      elseif action=="ALT" then export()
      elseif action=="ALT2" then J.Menu()
      elseif action=="UP" or action=="DOWN" then
        local y=area:GetVerticalScroll()+(action=="UP" and -60 or 60)
        area:SetVerticalScroll(math.max(0,math.min(y,area:GetVerticalScrollRange())))
      end
    end
    win.hintFn=function() return "[A] "..L.raid_log_filter.."   [X] "..L.raid_export_title.."   [Y] "..L.spoils_raid_history end
    win:HookScript("OnHide",function() refresh=nil;entry:ClearFocus() end)
  end
  win.summary,win.filter=s,nil
  win.title:SetText((s.provisional and L.raid_log_live or L.raid_log_title).." · "..(s.team or "?").." · "..date("%d/%m",s.at))
  win:Show()
  win.draw()
  refresh=function()
    if win.summary~=live or win.pending then return end
    win.pending=true
    BT.After(0.4,function() win.pending=nil;if win:IsShown() then win.draw() end end)
  end
end

function J.Menu()
  local view=BT.RaidPoints.View()
  local items={}
  if live and BT.Now()-live.at<43200 and not (view and view.raids and view.raids[live.id])
    and (leads(live.team,BT.me) or BT.LootRoll.IAmMasterLooter()) then
    items[#items+1]={text=L.raid_log_live.." · "..live.team,onClick=function() J.Open(live) end}
  end
  for _,r in ipairs(X.Raids(view)) do
    local id=r.id
    items[#items+1]={text=date("%d/%m %H:%M",r.at).." · "..(r.team or "?"),onClick=function()
      local s=X.Summary(id)
      if s then J.Open(s) end
    end}
  end
  items[#items+1]={text=L.raid_export_title,onClick=X.Menu}
  BT.UI.Menu(L.raid_log_title,items)
end

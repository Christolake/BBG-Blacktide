local _,BT=...
local W={}
BT.DevPractice=W
local K=BT.DevPracticeKeys
local context,role,win,field,viewport,status,hint,signBtn
local signing=false
local secretField=false
local serial=0
local queue,receiving={},nil
local function say(s)BT.Print("[BST PRACTICE] "..s)end
local function allowed()return BT.DevAuthenticated() and context~=nil end
local function clear()
  if field then
    field:SetText("");field:ClearFocus();field:SetPassword(false);field:SetMultiLine(true)
    field:SetHeight(116);viewport:SetVerticalScroll(0);secretField=false
  end
end
local function refresh()
  if not allowed() then return end
  local t=context.Trust
  local p=t.Status()
  local a,b=t.RosterStatus("Blacktide"),t.RosterStatus("The Tide Rises")
  local function info(v)
    return (v.active and "VERIFIED" or (v.reason or "missing"))..
      (v.expires and (" | "..math.max(0,math.ceil((v.expires-context.Now())/86400)).."d") or "")
  end
  local other=role=="primary" and "officer" or "primary"
  local guard=BT.DevPracticeContext.Roles[other].guard
  local remote=context.Officers.CompanyOfficerGuild(guard)
  local msg=role.." | "..context.me.." | "..(BT.DevNetwork.IsPaired() and "paired" or "not paired")..
    "\nApproval: "..info(p).." | revision "..tostring(p.version or "-")..
    "\nBlacktide list: "..info(a).."\nThe Tide Rises list: "..info(b)..
    "\nOther guild guard: "..(remote and "AUTHORIZED" or "DENIED")..
    " | Your update key: "..(t.LocalDelegation() and "ELIGIBLE" or "DENIED")..
    "\nYour list: "..(t.LocalRosterChange() or "unavailable").." | Clock +"..math.floor((context.db.offset or 0)/86400).."d"
  if status then status:SetText(msg)end
  if signBtn then signBtn:SetEnabled(not signing and t.LocalDelegation()~=nil)end
  say(msg:gsub("\n"," | "))
end
local function notice(s)if hint then hint:SetText(s)end;say(s)end
local function send(kind,...)
  if queue[1] and queue[1].generation~=BT.DevNetwork.Generation() then queue={} end
  if not allowed() or not BT.DevNetwork.IsPaired() or #queue>96 then return false end
  local fields={kind}
  for i=1,select("#",...) do fields[#fields+1]=tostring(select(i,...)) end
  local data=table.concat(fields,"~")
  if #data>200 or data:find("[|;%c]") then return false end
  serial=serial%999999+1
  local n=math.ceil(#data/76)
  for i=1,n do
    queue[#queue+1]={generation=BT.DevNetwork.Generation(),text="BST;"..role..";"..serial..";"..i..";"..n..";"..data:sub((i-1)*76+1,i*76)}
  end
  return true
end
-- One paced FIFO, only paired peers; stale packets never survive re-pairing.
local pumping=false
local function pump()
  if pumping or not allowed() then return end
  pumping=true
  local instance=context
  local function tick()
    if context~=instance then return end
    if not allowed() then pumping=false;return end
    local item=table.remove(queue,1)
    if item and item.generation==BT.DevNetwork.Generation() then BT.DevNetwork.SendPractice(item.text) end
    BT.After(.32,tick)
  end
  tick()
end
function W.Receive(payload)
  if not allowed() or not BT.DevNetwork.IsPaired() or type(payload)~="string" then return end
  local other,id,i,n,data=payload:match("^BST;(%a+);(%d+);(%d+);(%d+);(.+)$")
  i,n=tonumber(i),tonumber(n)
  if not BT.DevPracticeContext.Roles[other] or other==role or not i or not n or n<1 or n>3 or i<1 or i>n or #data>76 then return end
  local g=BT.DevNetwork.Generation()
  if i==1 then receiving={id=id,role=other,n=n,parts={},g=g}end
  local a=receiving
  if not a or a.g~=g or a.id~=id or a.role~=other or a.n~=n or #a.parts+1~=i then receiving=nil;return end
  a.parts[i]=data
  if i~=n then return end
  receiving=nil
  local fields={}
  for v in table.concat(a.parts):gmatch("[^~]+")do fields[#fields+1]=v end
  local kind=table.remove(fields,1)
  local counts={BTA=6,BTR=2,BTD=4}
  if not counts[kind] or #fields~=counts[kind] then return end
  context.Receive(other,kind,unpack(fields))
end
local function openRole(newRole)
  if signing then say("Wait until the test signature is finished.");return false end
  if not BT.DevAuthenticated() or not BT.DevPracticeContext.Roles[newRole] then return false end
  if role==newRole and context then return true end
  if win then win:Hide()end
  BT.db.bstPractice=BT.db.bstPractice or {}
  local all=BT.db.bstPractice
  if all.kit~=K.id then all={kit=K.id};BT.db.bstPractice=all end
  all[newRole]=all[newRole] or {}
  role=newRole;queue={};receiving=nil;pumping=false
  local b
  local function after(delay,fn)
    BT.After(delay,function()if allowed() and context==b then fn()end end)
  end
  b=BT.DevPracticeContext.New(role,all[role],K,BT.Now,GetTime,after,send,say,BT.Security.SignAsync)
  local eligible=b.RealOfficerSelf
  b.RealOfficerSelf=function()return context==b and BT.DevAuthenticated() and eligible()end
  context=b;pump()
  return true
end
local function doSign()
  if not allowed() or signing then return end
  local t=context.Trust
  if not secretField then
    clear();field:SetMultiLine(false);field:SetPassword(true);secretField=true;field:SetFocus()
    notice("Paste ONLY this fictional delegate's private update key. Click Sign again.")
    return
  end
  local key=field:GetText();clear()
  signing=true
  local b=context
  t.SignOwnRoster(key,function(ok)
    signing=false
    if allowed() and b==context then notice(ok and "QA list signed." or "QA signing refused.");refresh() end
  end)
  key=nil
end
local function build()
  local U=BT.UI
  win=U.Window("BlacktidePractice",690,545,nil,{crest=true,plaqueW=350,contentTop=90})
  win.title:SetText("BST Practice | FICTIONAL ONLY")
  local c=win.content
  local function text(y)
    local f=U.Text(c,"GameFontHighlightSmall");f:SetPoint("TOPLEFT",12,y);f:SetWidth(630);f:SetJustifyH("LEFT");return f
  end
  status=text(0);hint=text(-130)
  field,viewport=U.ScrollEditBox(c,630,116);viewport:SetPoint("TOPLEFT",12,-165)
  field:SetMaxLetters(50056);field:SetAutoFocus(false)
  local function button(label,x,y,fn)
    local b=U.Button(c,145,29,nil,function()if allowed()then fn()end end)
    b:SetPoint("BOTTOMLEFT",x,y);b:SetLabel(label);return b
  end
  button("Copy officer list",12,76,function()
    clear();local raw=context.Trust.ExportOwnRoster()
    if raw then field:SetText(raw);field:SetFocus();field:HighlightText();notice("Copy selected fictional list (Ctrl+C).")else notice("Export denied.")end
  end)
  button("Add public file",167,76,function()
    if secretField then clear();notice("Use the public file field, not a private key.");return end
    local raw=field:GetText()
    clear()
    local ok,reason=context.Trust.ImportPasted(raw,true)
    if ok then
      notice("Public document accepted.")
    else
      local kind=raw:sub(1,1)
      local issued=kind=="P" and tonumber(raw:match("\nBST2|[^|]+|%d+|(%d+)|")) or nil
      local sig=kind=="P" and raw:match("^P\n[^\n]+\n([^\n]+)\n") or nil
      local why=issued and issued>context.Now()+300 and "Document clock is ahead of game time."
        or kind=="P" and (not sig or #sig~=512) and "Incomplete approval: copy the entire file."
        or "Check that this file was signed with the same practice kit and imported in order."
      notice("Public document refused. "..why)
      if reason then say("Verifier: "..tostring(reason)) end
      say("Clipboard: "..#raw.." bytes | SHA256 "..context.Security.SHA256(raw):sub(1,12)..
        " | game time "..tostring(context.Now()))
    end
    refresh()
  end)
  button("Sync with peer",322,76,function()
    if not BT.DevNetwork.IsPaired() then notice("Pair both clients first.");return end
    context.TrustSync.Announce()
    notice("Offered signed QA documents. Wait up to 45 seconds; repeat for each missing document.")
  end)
  button("Check status",477,76,refresh)
  button("Remove guard",12,38,function()context.db.revoked=true;context.UpdateRoster();refresh()end)
  signBtn=button("Sign update",167,38,doSign)
  button("Advance 89 days",322,38,function()context.db.offset=89*86400;context.Trust.CheckRenewal();refresh()end)
  button("Expire list",477,38,function()context.db.offset=181*86400;context.Trust.CheckRenewal();refresh()end)
  button("Restore clock",12,0,function()context.db.offset=0;refresh()end)
  button("Demote self",167,0,function()context.db.demoted=true;context.UpdateRoster();refresh()end)
  button("Restore roster",322,0,function()context.db.revoked=nil;context.db.demoted=nil;context.UpdateRoster();refresh()end)
  button("Close",477,0,function()win:Hide()end)
  win:HookScript("OnHide",clear)
  win.ctx.onAction=function(a)if a=="BACK"then win:Hide()end end
end
function W.Stop()
  if win then win:Hide()end
  context,role=nil,nil;queue={};receiving=nil;pumping=false
end
function W.Command(input)
  if not BT.DevAuthenticated() then say("Authenticate with /btdev dev first.");return end
  if InCombatLockdown and InCombatLockdown()then say("Open out of combat.");return end
  local cmd=(input or ""):lower():match("^%s*(%S*)")
  if cmd=="reset" then
    if signing then say("Wait for signing to finish.");return end
    W.Stop();BT.db.bstPractice=nil;say("Fictional practice data reset. Open a role again.");return
  end
  if cmd=="status" then refresh();return end
  if cmd=="primary" or cmd=="officer" then
    if not openRole(cmd)then return end
  elseif not context then say("/btdev practice primary | officer | status | reset");return end
  if not win then build()end
  clear();win:Show();refresh()
end

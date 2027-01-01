local ADDON,BT=...
local UI,L=BT.UI,BT.L
local P={}
BT.Previews=P

-- Only local examples belong here. Never dispatch arbitrary slash commands:
-- several commands start real sessions, send messages or change preferences.
local pages={"tests_raid","tests_banners","tests_chat","tests_effects"}
local window,list,page

local function examples(index)
  local rows={}
  local function add(key,cmd,run)
    rows[#rows+1]={label=L[key],command=cmd,run=run}
  end
  if index==1 then
    for _,mode in ipairs({"boss","fight","gain","spend","stop"}) do
      local choice=mode
      add("raid_test_"..choice,"raidtest "..choice,function() BT.BossKills.Trial(choice) end)
    end
    add("raid_demo_title","spoils demo",function() BT.RaidPointsDemo.Open() end)
    add("test_hold","test gamepad",function()
      if window then window:Hide() end
      BT.DeclareUI.TestHold()
    end)
    add("alertkind_boss","test boss",function() BT.Alerts.Preview("boss") end)
  elseif index==2 then
    add("alertkind_welcome","test welcome",function() BT.Alerts.Test() end)
    add("tidecoin_title","test coin",function() BT.Tidecoin.Open(true) end)
    add("opt_test_announce","test announce",function() BT.Alerts.TestAnnouncements() end)
    add("alert_ravager_title","test ravager",function() BT.Alerts.Preview("ravager") end)
    add("opt_test_bounty","test bounty",function() BT.Bounty.TestBanners() end)
    add("opt_preview_update","test update",function() BT.Alerts.UpdateNotice("1.3.99",true) end)
    for _,kind in ipairs(BT.Alerts.KINDS) do
      local k=kind
      if k~="welcome" and k~="boss" and k~="dadkp" and k~="streak" then
        add("alertkind_"..k,"test "..k,function() BT.Alerts.Preview(k) end)
      end
    end
  elseif index==3 then
    add("tests_chat_line","ctest",function() BT.Network.TestChat(nil,"") end)
    add("community_test_banner_btn","test ally",function() BT.Alerts.AsTest(BT.Network.TestBanner)() end)
    add("wm_mention_test","mention",function() BT.Mentions.Preview(false) end)
    add("tests_rank","mention rank",function() BT.Mentions.Preview(true) end)
    add("opt_discord_labels","test discord",function() BT.Alerts.Preview("discord") end)
    add("tests_rules","test rules",function()
      local version,_,_,toc=GetBuildInfo()
      BT.Print(BT.Lf("tests_rules_info",BT.Ruleset() or "?",version or "?",tostring(toc or "?")))
    end)
  else
    for _,v in ipairs({"up","down","reset"}) do
      local opt=v
      add("relic_"..opt,"test relic "..opt,function()
        BT.Relic.Adjust(opt=="up" and 1 or opt=="down" and -1 or 0)
      end)
    end
    add("relic_title","test relic",function() if window then window:Hide() end; BT.Relic.Toggle(false) end)
    add("alertkind_streak","streak",function() BT.KillStreak.Test() end)
    for _,value in ipairs({70,90,110,130,155}) do
      local n=value
      add("opt_sec_dice","dice "..n,function() BT.DiceRolls.Preview(n,n) end)
      rows[#rows].label=rows[#rows].label.." · "..n
    end
    add("opt_alert_sound","test sound",function() BT.PlaySound("welcome") end)
    if BT.LoreUI and BT.DeedsSamples and BT.ExperimentalVisible("deeds") then
      add(BT.WebDeeds and "lore_web" or "lore_samples","test deeds",function() BT.LoreUI.Open(not BT.WebDeeds) end)
    end
    add("opt_notice_effect","test minimap",function() P.Notices() end)
  end
  return rows
end

-- Use a sample badge only. No unread counters or saved settings change.
function P.Notices()
  if not window then P.Open() end
  window:Show()
  local nextIndex=(window.effectIndex or 0)%#BT.Settings.noticeEffects+1
  window.effectIndex=nextIndex
  local value=BT.Settings.noticeEffects[nextIndex]
  window.sample:SetEffect(value)
  window.sample:Show()
  window.note:SetText(BT.Settings.NoticeLabel(value))
end

local function selectPage(index)
  page=(index-1)%#pages+1
  for i,button in ipairs(window.tabs) do button:SetFocused(i==page) end
  window.sample:Hide()
  window.note:SetText(L.tests_note)
  list:SetData(examples(page))
end

local function build()
  window=UI.Window(ADDON.."Previews",650,440,"tests_title")
  local c=window.content
  window.tabs={}
  window.effectIndex=0
  for i,k in ipairs(pages) do
    local index=i
    local b=UI.Button(c,145,30,k,function() selectPage(index) end)
    b:SetPoint("TOPLEFT",4+(i-1)*152,-6)
    UI.AddFocus(b,2)
    window.tabs[i]=b
  end
  list=UI.VList(c,{width=606,rows=8,rowH=32,cols={{x=10,w=402},{x=416,w=170,justify="RIGHT"}}})
  window.list=list
  list.frame:SetPoint("TOPLEFT",2,-50)
  list.render=function(row,item)
    row.cols[1]:SetWordWrap(true)
    row.cols[1]:SetText(item.label)
    row.cols[2]:SetText("/bt "..item.command)
    row.cols[2]:SetTextColor(unpack(UI.colors.accent))
  end
  local function run(item)
    if item.command=="raidtest fight" or item.command=="spoils demo" then window:Hide() end
    item.run()
  end
  list.onClick,list.onActivate=run,run
  window.note=UI.Text(c,BT.Font("GameFontHighlightSmall"))
  window.note:SetWidth(520)
  window.note:SetJustifyH("LEFT")
  window.note:SetPoint("LEFT",c,"BOTTOMLEFT",10,30)
  window.sample=BT.Main.BuildNoticeSample(c)
  window.sample:SetPoint("BOTTOMRIGHT",-22,6)
  UI.AddAlert(window.sample,window.sample,0,true)
  window.sample:SetAlert(3)
  window.hintFn=function() return L.tests_hint end
  window.ctx.onAction=function(a)
    if a=="BACK" then window:Hide()
    elseif a=="LEFT" or a=="RIGHT" then selectPage(page+(a=="RIGHT" and 1 or -1))
    else list:HandleAction(a) end
  end
end

function P.Open(rest)
  rest=(rest or ""):lower()
  if rest=="relic pin" or rest=="relic off" then
    if window then window:Hide() end
    if rest=="relic off" then BT.Relic.Stop() else BT.Relic.Toggle(true) end
    return
  end
  if rest~="" then
    for i=1,#pages do
      for _,item in ipairs(examples(i)) do
        if item.command=="test "..rest then item.run();return end
      end
    end
  end
  if not window then build() end
  selectPage(page or 1)
  window:Show()
  return window
end

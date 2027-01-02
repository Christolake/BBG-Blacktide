local ADDON, BT = ...
local UI, L = BT.UI, BT.L
local W = {}
local discordInvite = "https://discord.gg/JSdTSmZdA"
BT.Welcome = W

-- The local guide follows the game's rank. The Company wizard independently
-- checks eligibility again, including its separate primary-guild rules.
function W.Role()
  if not BT.RealOfficerSelf or not BT.MyGuildCfg or not BT.MyGuildCfg() then return end
  local guild,_,rank=GetGuildInfo("player")
  if issecretvalue and (issecretvalue(rank) or issecretvalue(guild)) then return end
  if not guild or guild~=BT.GuildName() or type(rank)~="number" or not BT.RealOfficerSelf() then return end
  return rank==0 and "gm" or "officer"
end

local guide
local function current()
  return guide and W.Role()==guide.role and BT.GuildName()==guide.guild
    and BT.me==guide.character
end

local function selectAction(i)
  local n=#guide.actions
  guide.index=(i-1)%n+1
  for j,b in ipairs(guide.buttons) do b:SetFocused(j==guide.index) end
  UI.PadPoint(guide.buttons[guide.index],guide)
end

local function perform(i)
  if not current() then guide:Hide();BT.Print(L.setup_rank_wait);return end
  local item=guide.actions[i]
  if not item then return end
  if item.available and not item.available() then W.Officer();return end
  if not item.stay then guide:Hide() end
  item.run()
end

local function company()
  return BT.TrustSetup and BT.TrustSetup.Role()~=nil
end
local function renewal()
  return company() and BT.TrustRenewal and BT.Trust and BT.Trust.Enabled()
end
local function actions()
  local rows={}
  local function add(label,run,available,stay)
    if not available or available() then
      rows[#rows+1]={label=label,run=run,available=available,stay=stay}
    end
  end
  if company() then add(BT.TrustSetup.Label(),function() BT.TrustSetup.Open() end,company) end
  if renewal() then add(BT.TrustRenewal.Label(),function() BT.TrustRenewal.Open() end,renewal) end
  if guide.role=="gm" then add(L.qd_guild_sub,function() BT.Quarterdeck.Open("guild") end) end
  add(L.hb_title_officer,function() BT.Handbook.Open(true) end)
  add(L.tab_announce,function() BT.Quarterdeck.Open("hub") end)
  if BT.Vault then add(L.vault_title,function() BT.Vault.Open() end) end
  add(L.setup_tasks.." · "..(BT.db.councilBookNotices~=false and L.on or L.off),function()
    BT.db.councilBookNotices=BT.db.councilBookNotices==false
    BT.Quarterdeck.UpdateAlert()
    BT.Settings.RefreshPreferences()
    W.Officer()
  end,nil,true)
  return rows
end

local function updateGuide()
  if not current() then guide:Hide();return end
  local summary,nextStep
  if company() and BT.TrustSetup.Overview then
    summary,nextStep=BT.TrustSetup.Overview()
  else
    summary=L["setup_"..guide.role.."_hint"]
    nextStep=L.setup_local_only
  end
  guide.status:SetText(summary)
  guide.nextStep:SetText(nextStep)
end
local function buildGuide()
  local w=UI.Window(ADDON.."OfficerGuide",628,570,nil,{plaqueW=380})
  guide=w
  local function text(top,height,font)
    local f=UI.Text(w.content,BT.Font(font))
    f:SetPoint("TOPLEFT",12,-top)
    f:SetSize(564,height)
    f:SetJustifyH("LEFT")
    f:SetJustifyV("TOP")
    f:SetWordWrap(true)
    return f
  end
  w.who=text(5,24,"GameFontNormalLarge")
  w.status=text(37,132,"GameFontHighlight")
  w.status:SetSpacing(4)
  w.nextStep=text(175,54,"GameFontNormal")
  w.buttons={}
  for i=1,7 do
    local b=UI.Button(w.content,560,30,nil,function() perform(i) end)
    b:SetPoint("TOPLEFT",14,-(237+(i-1)*36))
    UI.AddFocus(b,2)
    w.buttons[i]=b
  end
  w.ctx.onAction=function(action)
    if action=="BACK" then w:Hide()
    elseif action=="UP" then selectAction(w.index-1)
    elseif action=="DOWN" then selectAction(w.index+1)
    elseif action=="ACCEPT" then perform(w.index) end
  end
  w.hintFn=function() return L.setup_guide_hint end
  local elapsed=0
  w:HookScript("OnUpdate",function(_,dt)
    elapsed=elapsed+dt
    if elapsed>=5 then elapsed=0;updateGuide() end
  end)
  local function changed()
    if w:IsShown() and not current() then w:Hide() end
  end
  BT.On("PLAYER_GUILD_UPDATE",changed)
  BT.On("GUILD_ROSTER_UPDATE",changed)
end

function W.Officer()
  local role=W.Role()
  if not role then BT.Print(L.setup_rank_wait);return end
  if not guide then buildGuide() end
  local w=guide
  local index=w:IsShown() and current() and w.index or 1
  w.role,w.guild,w.character=role,BT.GuildName(),BT.me
  w.title:SetText(L["setup_"..role])
  w.who:SetText((BT.me or "").."  ·  "..w.guild)
  w.actions=actions()
  for i,b in ipairs(w.buttons) do
    local item=w.actions[i]
    b:SetShown(item~=nil)
    if item then b:SetLabel(item.label) end
  end
  updateGuide()
  w:Show()
  w:Raise()
  selectAction(index)
  return w
end

-- A draft keeps sharing, controls and the real minimap unchanged until Save.
local window, draft, selected
function W.IsOpen() return (window and window:IsShown()) or (guide and guide:IsShown()) end
local function toggle(v) return v and L.on or L.off end
local choices = {
  { "lang", "opt_lang", {"auto","en","es","fr","pt"}, function(v) return L["lang_"..v] end },
  { "skin", "opt_skin", BT.Skins.Ids(), BT.Skins.Name },
  { "gamepad", "opt_gamepad", {"auto","on","off"}, function(v) return L[v] end },
  { "guildMap", "setup_map", {false,true}, toggle },
  { "minimap", "opt_minimap", {true,false}, toggle },
  { "noticeEffect", "opt_notice_effect", BT.Settings.noticeEffects, BT.Settings.NoticeLabel },
  { "alerts", "opt_alerts", {true,false}, toggle },
  { "alertSound", "opt_alert_sound", {true,false}, toggle },
  { "alertChannel", "opt_alert_channel", BT.SOUND_CHANNELS, function(v) return L["sound_ch_"..v] end },
}

local function read(name)
  local get = C_CVar and C_CVar.GetCVar or GetCVar
  if not get then return end
  local ok, v = pcall(get, "Sound_"..name)
  if ok and not (issecretvalue and issecretvalue(v)) then return tonumber(v) end
end

-- Configured sliders, not a signal meter. Never write WoW's sound settings.
local function audio()
  if not window or not window:IsShown() then return end
  local master, enabled = read("MasterVolume"), read("EnableAllSound")
  for i, channel in ipairs(BT.SOUND_CHANNELS) do
    local volume = read(channel.."Volume")
    local state = enabled
    if channel ~= "Master" then state = read("Enable"..channel) end
    local muted = master == 0 or enabled == 0 or state == 0 or volume == 0
    local label = volume and (math.floor(volume*100+.5).."%") or L.setup_unknown
    if muted then label = label.." · "..L.setup_mute
    elseif not state or not enabled or not volume or not master then label = label.." · ?" end
    local cell = window.channels[i]
    cell:SetText(L["sound_ch_"..channel].."\n"..label)
    local color = channel == draft.alertChannel and UI.colors.accent or UI.colors.text
    cell:SetTextColor(unpack(color))
  end
end
BT.On("CVAR_UPDATE", audio)

-- Rise from the lower edge and settle into the window's emblem.
function W.AttachKraken(w,logo,size)
  local stage=CreateFrame("Frame",nil,w.content)
  stage:SetAllPoints(w.content)
  stage:EnableMouse(false)
  stage:Hide()
  local beast=stage:CreateTexture(nil,"OVERLAY")
  beast:SetTexture(BT.Config.logo)
  beast:SetSize(size,size)
  local elapsed,distance=0,0
  function w:FinishIntro()
    if not stage:IsShown() then return end
    stage:SetScript("OnUpdate",nil)
    stage:Hide()
    logo:SetAlpha(.86)
    return true
  end
  local function step(_,dt)
    elapsed=elapsed+dt
    if elapsed>=.86 then w:FinishIntro();return end
    local u=elapsed/.86
    beast:ClearAllPoints()
    beast:SetPoint("CENTER",logo,"CENTER",0,-distance*(1-u)^3)
    beast:SetAlpha(.86*math.min(1,u*3))
  end
  function w:StartIntro()
    elapsed=0
    if GetCVarBool and GetCVarBool("reducedMotion") then return end
    local y=logo.GetBottom and logo:GetBottom()
    distance=(y or w.content:GetHeight())+size
    logo:SetAlpha(0)
    stage:Show()
    step(stage,0)
    stage:SetScript("OnUpdate",step)
  end
  w.intro=stage
end

local roleCodes={"T","H","D","Y"}
local roleKeys={"tank","healer","dps","hybrid"}
local roleDraft,rolesChanged
local pages={
  {title="setup_link",body="setup_link_body",options={1,12,20}},
  {title="setup_community",body="setup_community_body",options={13,14}},
  {title="setup_controls",body="setup_controls_body",options={2,3}},
  {title="setup_notices",body="setup_notices_body",options={4,5,6}},
  {title="setup_sounds",body="setup_sounds_body",options={7,8,9}},
  {title="setup_roles",body="setup_roles_body",options={16,17,18,19}},
}
local page,order
local function status()
  local w=window
  if page==1 then
    local links=BT.Links
    local main,chosen
    if links and links.MyMain then main,chosen=links.MyMain() end
    local confirmed=0
    if chosen then
      for _,char in ipairs(links.MyChars()) do
        local m,state=links.MainOf(char.name)
        if state=="confirmed" and m==main then confirmed=confirmed+1 end
      end
    end
    w.detail:SetText(chosen and BT.Lf("setup_link_status",main,confirmed) or L.setup_link_pending)
  elseif page==2 then
    local mode=({"vc_talk","vc_listen","vc_text","vc_none"})[BT.db.voiceMode or 4]
    w.detail:SetText(L.vc_title.."  ·  "..L[mode or "vc_none"])
  else
    w.detail:SetText("")
  end
end

local function refresh()
  local w,p=window,pages[page]
  w.heading:SetText(L[p.title])
  -- page 1 has a third button (another account): its status sits lower
  w.detail:ClearAllPoints();w.detail:SetPoint("TOPLEFT",302,page==1 and -306 or -278)
  w.detail:SetHeight(page==1 and 64 or 92)
  w.description:SetText(L[p.body])
  w.counter:SetText(("%02d   /   %02d"):format(page,#pages))
  for i,tab in ipairs(w.tabs) do
    tab:SetLabel((i==page and "|cffe3d8c4" or "|cff978f9a")..i.."    "..L[pages[i].title].."|r")
  end
  for i,row in ipairs(w.rows) do
    row:Hide()
    if w.labels[i] then w.labels[i]:Hide() end
    if roleCodes[i-15] then
      local n=i-15
      local on=roleDraft:find(roleCodes[n],1,true)
      row:SetLabel(L[roleKeys[n]].."   ·   "..(on and L.on or L.off))
      row:SetActive(on~=nil)
    end
    if choices[i] then row:SetLabel(choices[i][4](draft[choices[i][1]])) end
  end
  order={}
  local function show(i,x,y)
    local row=w.rows[i]
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT",x,-y)
    row:Show()
    order[#order+1]=i
  end
  for k,i in ipairs(p.options) do
    local y=138+(k-1)*64
    if choices[i] then
      local label=w.labels[i]
      label:ClearAllPoints()
      label:SetPoint("TOPLEFT",302,-y)
      label:Show()
      show(i,520,y)
    else show(i,302,y) end
  end
  if page>1 then show(15,302,397) end
  w.rows[10]:SetLabel(page==#pages and L.setup_save or L.setup_next)
  show(10,520,397)
  show(11,414,438)
  for i,row in ipairs(w.rows) do row:SetFocused(i==selected) end
  w.sample:SetEffect(draft.noticeEffect)
  w.sample:SetShown(page==4 and draft.minimap)
  w.reload:SetShown(page==3 and draft.skin~=BT.Skins.Current().id)
  w.audio:SetShown(page==5)
  for _,cell in ipairs(w.channels) do cell:SetShown(page==5) end
  w.discord:SetShown(page==2)
  w.invite:SetShown(page==2)
  status()
  audio()
end

local function go(i)
  page=i
  selected=pages[i].options[1]
  refresh()
end
local function save()
  local db = BT.db
  local mapChanged = draft.guildMap ~= db.guildMap
  local padChanged = draft.gamepad ~= db.gamepad
  for k,v in pairs(draft) do db[k] = v end
  if rolesChanged then BT.Players.SetMyRoles(roleDraft) end
  db.setupPending = nil
  db.hordeSkinOptIn = db.skin == "horde" or nil
  if mapChanged then db.guildMapConsent = db.guildMap == true end
  window:Hide()
  BT.Main.UpdateMinimap()
  BT.Settings.RefreshPreferences()
  if mapChanged and BT.GuildMap then BT.GuildMap.Apply() end
  if padChanged then BT.GamePad.Reapply(); BT.Main.UpdateHint() end
  if db.skin ~= BT.Skins.Current().id then BT.Print(L.skin_reload) end
  if W.Role() then W.Officer() end
end

local function change(i, dir)
  selected = i
  local option = choices[i]
  if not option then
    if i==10 then
      if page==#pages then save() else go(page+1) end
    elseif i==11 then window:Hide()
    elseif i==12 then BT.Links.OpenMine()
    elseif i==20 then BT.Links.PromptLinkOther()
    elseif i==13 then
      window.invite:SetFocus()
      window.invite:HighlightText()
    elseif i==14 then BT.Voice.Open()
    elseif i==15 and page>1 then go(page-1)
    elseif roleCodes[i-15] then
      local code=roleCodes[i-15]
      if roleDraft:find(code,1,true) then roleDraft=roleDraft:gsub(code,"")
      else roleDraft=roleDraft..code end
      rolesChanged=true
      refresh()
    end
    return
  end
  local key, values = option[1], option[3]
  for j, value in ipairs(values) do
    if value == draft[key] then
      draft[key] = values[(j-1+dir)%#values+1]
      break
    end
  end
  if key == "lang" then BT.SetLanguage(draft.lang) end
  refresh()
end

local function build()
  local w=UI.Window(ADDON.."WelcomeFrame",760,550,"setup_title")
  window=w
  local c=w.content
  local function text(key,font,x,y,width,height,align)
    local label=UI.Text(c,BT.Font(font),key)
    label:SetPoint("TOPLEFT",x,-y)
    label:SetSize(width,height)
    label:SetJustifyH(align or "LEFT")
    label:SetJustifyV("MIDDLE")
    return label
  end
  local panel=c:CreateTexture(nil,"BACKGROUND")
  panel:SetPoint("TOPLEFT")
  panel:SetSize(278,480)
  panel:SetColorTexture(.08,.015,.033,.84)
  local logo=c:CreateTexture(nil,"ARTWORK")
  logo:SetTexture(BT.Config.logo)
  logo:SetSize(254,254)
  logo:SetPoint("TOPLEFT",12,-2)
  logo:SetAlpha(.86)
  w.tabs={}
  for i=1,#pages do
    local index=i
    local tab=UI.Button(c,254,32,nil,function() go(index) end)
    tab:SetPoint("TOPLEFT",12,-(260+36*(i-1)))
    w.tabs[i]=tab
  end
  w.counter=text(nil,"GameFontHighlightSmall",302,2,408,20)
  w.heading=text(nil,"GameFontNormalLarge",302,23,408,36)
  w.description=text(nil,"GameFontHighlight",302,60,408,72)
  w.detail=text(nil,"GameFontNormal",302,278,408,92,"CENTER")
  w.discord=c:CreateTexture(nil,"ARTWORK")
  w.discord:SetTexture("Interface\\AddOns\\"..ADDON.."\\Media\\Discord")
  w.discord:SetPoint("TOPRIGHT",-10,-2)
  w.discord:SetSize(38,38)
  w.invite=UI.EditBox(c,408,32)
  w.invite:SetPoint("TOPLEFT",302,-253)
  w.invite:SetText(discordInvite)
  w.invite:SetScript("OnEditFocusGained",function(s) s:HighlightText() end)
  w.invite:SetScript("OnTextChanged",function(s,user)
    if user then s:SetText(discordInvite); s:HighlightText() end
  end)
  w.invite:SetScript("OnHide",function(s) s:ClearFocus() end)
  w.reload=text("skin_reload","GameFontHighlightSmall",302,288,408,70)
  w.rows,w.labels={},{}
  local function button(i,key,width)
    local b=UI.Button(c,width or 190,36,key,function() change(i,1) end)
    UI.AddFocus(b,2)
    w.rows[i]=b
  end
  for i,option in ipairs(choices) do
    w.labels[i]=text(option[2],"GameFontHighlight",302,0,i==6 and 158 or 208,52)
    button(i)
  end
  button(10)
  button(11,"setup_later")
  button(12,"setup_pick_main",408)
  button(13,"setup_discord",408)
  button(14,"setup_voice",408)
  button(15,"setup_prev")
  button(20,"setup_link_other",408)          -- a character of another game account
  for n,code in ipairs(roleCodes) do
    button(15+n,nil,408)
    local icon=w.rows[15+n]:CreateTexture(nil,"ARTWORK")
    icon:SetPoint("LEFT",16,0)
    icon:SetSize(22,22)
    BT.SetRoleIcon(icon,code)
  end
  w.sample=BT.Main.BuildNoticeSample(c)
  w.sample:SetPoint("RIGHT",w.rows[6],"LEFT",-7,0)
  UI.AddAlert(w.sample,w.sample,0,true)
  w.sample:SetAlert(3)
  w.audio=text("setup_audio","GameFontNormal",302,321,408,22)
  w.channels={}
  for i=1,#BT.SOUND_CHANNELS do
    w.channels[i]=text(nil,"GameFontHighlightSmall",302+(i-1)*82,345,82,58,"CENTER")
  end
  W.AttachKraken(w,logo,254)
  w.hintFn=function() return L.setup_nav end
  w.ctx.onAction=function(action)
    if w:FinishIntro() then return end
    if action=="BACK" then
      if page>1 then go(page-1) else w:Hide() end
    elseif action=="ACCEPT" then change(selected,1)
    elseif action=="UP" or action=="DOWN" then
      for i,id in ipairs(order) do
        if selected==id then selected=order[(i-1+(action=="UP" and -1 or 1))%#order+1];break end
      end
      refresh()
    elseif action=="LEFT" or action=="RIGHT" then
      local dir=action=="LEFT" and -1 or 1
      if choices[selected] then change(selected,dir)
      elseif pages[page+dir] then go(page+dir) end
    end
  end
  local elapsed=0
  w:HookScript("OnUpdate",function(_,dt)
    elapsed=elapsed+dt
    if elapsed>=.6 then elapsed=0; status() end
  end)
  w.OnWindowShow=function()
    if draft.lang~=BT.db.lang then BT.SetLanguage(draft.lang) end
    refresh()
    if w.playIntro then w.playIntro=false; w:StartIntro() end
  end
  w:HookScript("OnHide",function()
    w:FinishIntro()
    if draft.lang~=BT.db.lang then BT.SetLanguage(BT.db.lang) end
  end)
end

function W.Open()
  if not BT.db or (window and window:IsShown()) then return end
  if not window then build() end
  draft, selected, page = {}, 1, 1
  roleDraft,rolesChanged=(BT.db.roles and BT.db.roles[BT.me]) or "",false
  window.playIntro=true
  for _, option in ipairs(choices) do
    local key, values = option[1], option[3]
    draft[key] = values[1]
    for _,v in ipairs(values) do if BT.db[key] == v then draft[key] = v end end
  end
  window:Show()
  return window
end

BT.On("PLAYER_LOGIN", function()
  if BT.db and BT.db.setupPending then
    BT.After(1, function() if BT.db.setupPending then W.Open() end end)
  end
end)

local ADDON, BT = ...
local UI, L = BT.UI, BT.L
local W = {}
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

local function refresh()
  for i, row in ipairs(window.rows) do
    row:SetFocused(i == selected)
    local option = choices[i]
    if option then row:SetLabel(option[4](draft[option[1]])) end
  end
  window.sample:SetEffect(draft.noticeEffect)
  window.sample:SetShown(draft.minimap)
  window.reload:SetShown(draft.skin ~= BT.Skins.Current().id)
  audio()
end

local function save()
  local db = BT.db
  local mapChanged = draft.guildMap ~= db.guildMap
  local padChanged = draft.gamepad ~= db.gamepad
  for k,v in pairs(draft) do db[k] = v end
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
    if i == #choices+1 then save() else window:Hide() end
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
  local w = UI.Window(ADDON.."WelcomeFrame", 600, 558, "setup_title")
  window = w
  local c = w.content
  local function text(key, font, x, y, width)
    local label = UI.Text(c, BT.Font(font), key)
    label:SetPoint("TOPLEFT", x, -y)
    label:SetWidth(width)
    label:SetJustifyH("CENTER")
    return label
  end
  text("setup_intro", "GameFontNormalLarge", 0, 6, 560)
  w.reload = text("skin_reload", "GameFontHighlightSmall", 0, 30, 560)
  w.rows = {}
  local function button(i, key, x, y)
    local b = UI.Button(c, 202, 28, key, function() change(i, 1) end)
    b:SetPoint("TOPLEFT", x, -y)
    UI.AddFocus(b, 2)
    w.rows[i] = b
  end
  for i, option in ipairs(choices) do
    local y = 54+(i-1)*35
    local label = text(option[2], "GameFontHighlight", 8, y, 275)
    label:SetJustifyH("LEFT")
    label:SetHeight(28)
    button(i, nil, 348, y)
  end
  w.sample = BT.Main.BuildNoticeSample(c)
  w.sample:SetPoint("RIGHT", w.rows[6], "LEFT", -10, 0)
  UI.AddAlert(w.sample, w.sample, 0, true)
  w.sample:SetAlert(3)
  text("setup_audio", "GameFontNormal", 0, 374, 560)
  w.channels = {}
  for i=1,#BT.SOUND_CHANNELS do
    w.channels[i] = text(nil, "GameFontHighlightSmall", (i-1)*112, 397, 112)
  end
  button(#choices+1, "setup_save", 70, 453)
  button(#choices+2, "setup_later", 288, 453)
  w.ctx.onAction = function(action)
    if action == "BACK" then w:Hide()
    elseif action == "ACCEPT" then change(selected, 1)
    elseif action == "UP" or action == "DOWN" then
      selected = (selected-1+(action=="UP" and -1 or 1))%#w.rows+1
      refresh()
    elseif action == "LEFT" or action == "RIGHT" then
      if choices[selected] then change(selected, action=="LEFT" and -1 or 1)
      else selected = selected == #choices+1 and #choices+2 or #choices+1; refresh() end
    end
  end
  w.OnWindowShow = function()
    if draft.lang ~= BT.db.lang then BT.SetLanguage(draft.lang) end
    refresh()
  end
  w:HookScript("OnHide", function()
    if draft.lang ~= BT.db.lang then BT.SetLanguage(BT.db.lang) end
  end)
end

function W.Open()
  if not BT.db or (window and window:IsShown()) then return end
  if not window then build() end
  draft, selected = {}, 1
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

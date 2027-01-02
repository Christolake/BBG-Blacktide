local ADDON, BT = ...

-- ============================================================================
--  Settings tab + Announce tab (officers)
--  Both are plain lists: every option can be changed with A (or Left/Right)
--  on a gamepad, no sliders or dropdowns needed.
-- ============================================================================
local UI = BT.UI
local L = BT.L
local C = UI.colors
local S = {}
BT.Settings = S

-- ---------------------------------------------------------------------------
--  Options
-- ---------------------------------------------------------------------------
local function toggle(key, labelKey, after)
  return {
    label = function() return L[labelKey] end,
    value = function() return BT.db[key] and L.on or L.off end,
    change = function()
      BT.db[key] = not BT.db[key]
      if after then after() end
    end,
  }
end

-- Personal badge preferences; both settings surfaces edit the same saved keys.
-- Turning off an indicator does not discard a task, request or unread bounty.
local function noticeOptions(includeCouncil)
  local function notice(key,label,officer)
    return {
      label=function() return L[label] end,
      value=function() return BT.db[key]~=false and L.on or L.off end,
      change=function()
        if officer and not BT.IsOfficerSelf() then return end
        BT.db[key]=BT.db[key]==false
        if BT.Main and BT.Main.UpdateBountyAlert then BT.Main.UpdateBountyAlert() end
        if BT.Quarterdeck and BT.Quarterdeck.UpdateAlert then BT.Quarterdeck.UpdateAlert() end
      end,
    }
  end
  local out={notice("bountyNotices","opt_bounty_notices")}
  if includeCouncil and BT.IsOfficerSelf() then
    out[#out+1]=notice("councilBookNotices","opt_notice_book",true)
  end
  return out
end

-- Officers: keep who invited whom apart from the guild log (GuildLog.lua), and show it.
local function inviteOption()
  return {
    label=function() return L.opt_invite_record end,
    value=function() return BT.db.inviteRecord~=false and L.on or L.off end,
    change=function() BT.GuildLog.ToggleInvites() end,
  }
end

local function cycle(key, labelKey, values, labelOf, after)
  return {
    label = function() return L[labelKey] end,
    value = function() return labelOf(BT.db[key]) end,
    change = function(dir)
      local idx = 1
      for i, v in ipairs(values) do if v == BT.db[key] then idx = i end end
      idx = idx + (dir or 1)
      if idx > #values then idx = 1 end
      if idx < 1 then idx = #values end
      BT.db[key] = values[idx]
      if after then after() end
    end,
  }
end

local function action(labelKey, fn, featured)
  return { label = function() return L[labelKey] end, value = function() return "" end, change = function() fn() end,
           isAction = true, featured = featured }
end

-- a number on a horizontal slider (mouse: drag / click / wheel; controller:
-- Left / Right step it)
local function slider(key, labelKey, min, max, step, default, after, suffix)
  local function get()
    local fallback = type(default)=="function" and default() or default
    return math.max(min,math.min(max,tonumber(BT.db[key]) or fallback))
  end
  local function set(v)
    v = math.max(min, math.min(max, v))
    if v == get() then return end
    BT.db[key] = v
    if after then after() end
  end
  return {
    label = function() return L[labelKey] end,
    value = function() return tostring(get()) .. (suffix or "%") end,
    change = function(dir) set(get() + (dir or 1) * step) end,
    slider = { min = min, max = max, step = step, get = get, set = set },
  }
end

local function header(labelKey)
  return { label = function() return "|cffe3d8c4" .. L[labelKey] .. "|r" end, value = function() return "" end,
           change = function() end, isHeader = true, section = labelKey }
end

-- one kind of guild alert: on / off, and an example banner (X / the button)
local function alertKind(kind)
  return {
    label = function() return L["alertkind_" .. kind] end,
    value = function() return BT.Alerts.KindOn(kind) and L.on or L.off end,
    change = function() BT.Alerts.SetKind(kind, not BT.Alerts.KindOn(kind)) end,
    preview = function() BT.Alerts.Preview(kind) end,
  }
end

-- Small flag in front of the language name (for "auto": the language it resolves to)
local FLAGS = { en = "us", es = "ar", fr = "ca", pt = "br" }
local function langFlag(v)
  local code = FLAGS[v == "auto" and BT.ResolveLang("auto") or v]
  if not code then return "" end
  return "|TInterface\\AddOns\\Blacktide\\Media\\flags\\" .. code .. ":12:18|t "
end

local options
local plateSample
local function refreshPlates()
  if plateSample then plateSample:Refresh() end
  BT.Plates.RefreshAll()
end
local EMBLEM_SIZES = { "shield", 1, 2, 3 }
-- The switch and size picker share a flag. Hiding preserves the chosen size.
local function emblemSize(key,enabled,label)
  return {
    label=function() return L[label] end,
    value=function()
      if BT.db[enabled]==false then return L.opt_hide end
      return L["esize_"..tostring(BT.db[key] or BT.db.emblemSize or 3)]
    end,
    change=function(dir)
      local i=0
      if BT.db[enabled]~=false then
        for n,size in ipairs(EMBLEM_SIZES) do
          if size==(BT.db[key] or BT.db.emblemSize or 3) then i=n end
        end
      end
      i=(i+(dir or 1))%(#EMBLEM_SIZES+1)
      BT.db[enabled]=i~=0
      if i~=0 then BT.db[key]=EMBLEM_SIZES[i] end
    end,
  }
end

S.noticeEffects = { "glow", "off", "tentacles", "swirl" }
function S.NoticeLabel(value)
  return L["opt_notice_" .. (value or "glow")]
end

local function buildOptions()
  local setupAction=action("setup_title",function() BT.Welcome.Open() end)
  local main = BT.Links and BT.Links.ChosenMain and BT.Links.ChosenMain()
  local chooseMain = action("opt_my_chars", function() BT.Links.OpenMine() end, true)
  if main then
    chooseMain.label = function()
      return BT.Lf("opt_main_character", BT.ClassHex(main.class) .. main.name .. "|r")
    end
  end
  options = {
    header("opt_sec_general"),
    action("opt_crew_guide", function() BT.Handbook.Open(false) end, true),
    chooseMain,
    slider("bgOpacity", "opt_bg_opacity", 50, 100, 5, 90, function() UI.RefreshTheme() end),
    toggle("reopenLast", "opt_reopen_last"),
    cycle("lang", "opt_lang", { "auto", "en", "es", "fr", "pt" }, function(v) return langFlag(v) .. L["lang_" .. v] end, function()
      BT.SetLanguage(BT.db.lang)
    end),
    cycle("gamepad", "opt_gamepad", { "auto", "on", "off" }, function(v) return L[v] end, function()
      BT.GamePad.Reapply()
      if BT.Main then BT.Main.UpdateHint() end
    end),
    cycle("skin", "opt_skin", BT.Skins.Ids(), BT.Skins.Name, function()
      BT.db.hordeSkinOptIn = BT.db.skin=="horde" or nil
      if BT.db.skin~=BT.Skins.Current().id then BT.Print(L.skin_reload) end
    end),
    setupAction,
    action("news_title",function() BT.News.Open() end),
    action("tests_title", function() BT.Previews.Open() end),
    action("opt_bug", function() BT.BugReport.Open() end),
    action("opt_move", function() BT.Alerts.SetUnlocked(not BT.Alerts.unlocked) end),
    action("opt_bindings", function() BT.Print(L.gamepad_hint_bindings) end),

    header("opt_sec_notices"),
  }
  -- The RP profile and the diary's recording controls sit under the main/alt link.
  local personal = {}
  if BT.NativeRP then personal[#personal+1] = action("native_edit", function() BT.NativeRP.Open() end, true) end
  if BT.Journal then
    personal[#personal+1] = {
      label = function() return L.opt_diary_record end,
      value = function() return BT.Journal.View().paused and L.off or L.on end,
      change = function() BT.Journal.Toggle() end,
    }
    personal[#personal+1] = action("journal_clear", function()
      UI.Menu(L.journal_confirm, {
        { text = L.journal_cancel, onClick = function() end },
        { text = L.journal_clear, onClick = function() BT.Journal.Clear() end },
      })
    end)
  end
  -- Purely cosmetic: how the chronicle and the diary write their dates.
  personal[#personal+1] = cycle("loreDates", "opt_lore_dates", { "modern", "moon" },
    function(v) return L["opt_lore_dates_" .. (v or "modern")] end,
    function() if BT.LoreUI and BT.LoreUI.Refresh then BT.LoreUI.Refresh() end end)
  -- Off by default: dates written inside the chronicle's text follow the style too.
  personal[#personal+1] = toggle("loreTextDates", "opt_lore_text_dates",
    function() if BT.LoreUI and BT.LoreUI.Refresh then BT.LoreUI.Refresh() end end)
  for i = #personal, 1, -1 do table.insert(options, 4, personal[i]) end
  local guideRole=BT.Welcome and BT.Welcome.Role and BT.Welcome.Role()
  if guideRole then
    for i,o in ipairs(options) do
      if o==setupAction then
        table.insert(options,i+1,action("setup_"..guideRole,BT.Welcome.Officer))
        break
      end
    end
  end
  local effect = cycle("noticeEffect", "opt_notice_effect", S.noticeEffects,
    S.NoticeLabel)
  effect.preview = function() BT.Main.PreviewNotice() end
  effect.noticeSample = true
  options[#options+1] = effect
  for _, o in ipairs(noticeOptions()) do options[#options+1]=o end
  options[#options+1] = toggle("bountyAlerts", "opt_bounty_alerts")
  options[#options+1] = action("opt_test_bounty", function() BT.Bounty.TestBanners() end)
  local mapPin = cycle("gmapStyle", "opt_gmap_style", { "emblem", "dot" },
    function(v) return L["gmap_style_" .. (v or "emblem")] end,
    function()
      if not BT.GuildMap then return end
      BT.GuildMap.RefreshMap()
      BT.GuildMap.RefreshMinimap()
    end)
  mapPin.mapPin = true
  options[#options+1]=header("opt_sec_alerts")
  for _, kind in ipairs(BT.Alerts.KINDS) do options[#options + 1] = alertKind(kind) end
  local discord = toggle("discordLabels","opt_discord_labels")
  discord.preview = function() BT.Alerts.Preview("discord") end
  local quotes = toggle("quoteHighlight","opt_quote_highlight")
  quotes.preview = discord.preview
  local rest = {
    header("opt_sec_alertdisp"),
    { isReadOnly=true, label=function() return L.opt_alert_chat end, value=function() return "" end },
    toggle("alerts", "opt_alerts"),
    action("opt_preview_update", function() BT.Alerts.UpdateNotice("1.3.99",true) end),
    toggle("alertSound", "opt_alert_sound"),
    cycle("alertChannel", "opt_alert_channel", BT.SOUND_CHANNELS, function(v) return L["sound_ch_" .. (v or "Master")] end,
      function() BT.PlaySound("welcome") end),          -- (a sample, on the new channel)
    discord,
    toggle("voiceReminders","vc_reminders"),
    quotes,
    toggle("alertSilent", "opt_alert_silent"),
    cycle("companyAlerts", "opt_company_alerts", { "banner", "chat", "off" }, function(v)
      return (v == "chat" and L.company_alerts_chat) or (v == "off" and L.off) or L.company_alerts_banner
    end),
    toggle("alertHideCombat", "opt_alert_combat"),
    slider("alertScale", "opt_alert_height", 50, 150, 5, 100, function() if BT.Alerts.ApplySize then BT.Alerts.ApplySize() end end),
    slider("alertWidth", "opt_alert_width", 50, 200, 5, 100, function() if BT.Alerts.ApplySize then BT.Alerts.ApplySize() end end),
    cycle("alertPos", "opt_alert_pos", { 1, 2, 3 }, function(v) return L["pos_" .. v] end, function() BT.Alerts.ResetPosition() end),
    cycle("bossPosition", "opt_boss_position", { 0, 1, 2, 3 }, function(v)
      return v and v~=0 and L["pos_"..v] or L.opt_alert_pos
    end),
    toggle("bossCompact", "opt_boss_compact"),
    cycle("alertDuration", "opt_alert_duration", { 4, 6, 8, 10 }, function(v) return v .. "s" end),
    cycle("joinBatch", "opt_join_batch", { 0, 5, 10, 20, 25 }, function(v) return (v or 0) == 0 and L.off or tostring(v) end),

    header("opt_sec_chat"),
    toggle("emblemChat", "opt_emblem_chat"),
    emblemSize("emblemSize","emblemChat","opt_emblem_size"),
    toggle("emblemBubbles", "opt_emblem_bubbles"),
    emblemSize("emblemBubbleSize","emblemBubbles","opt_emblem_bubble_size"),
    toggle("mentionHighlight", "opt_mention_highlight"),
    toggle("mentionPlain", "opt_mention_plain"),
    toggle("mentionNotice", "opt_mention_notice"),
    toggle("mentionSound", "opt_mention_sound"),
    toggle("communityChat", "opt_community_chat"),
    toggle("chatBridgeFullName", "opt_chat_via"),
    toggle("bstLiveConfirm", "opt_bst_live_confirm"),
    toggle("bstLiveProgress", "opt_bst_live_progress"),
    toggle("bstLiveErrors", "opt_bst_live_errors"),
    toggle("bstLiveRelay", "opt_bst_live_relay"),
    toggle("wmPanel", "opt_wm_panel", function() if BT.WhisperLink then BT.WhisperLink.Setup() end end),
    toggle("wmNotify", "opt_wm_notify", function() if BT.WhisperLink then BT.WhisperLink.Setup() end end),
    toggle("wmMentions", "opt_wm_mentions", function() if BT.WhisperLink then BT.WhisperLink.Setup() end end),
    action("wm_mention_test", function() BT.Mentions.Preview(false) end),
    toggle("wmHistory", "opt_wm_history", function() if BT.WhisperLink then BT.WhisperLink.UpdateHistory() end end),

    header("opt_sec_dice"),
    toggle("diceColor", "opt_dice_color"),
    toggle("diceIcons", "opt_dice_icons"),
    toggle("diceBonus", "opt_dice_bonus"),
    toggle("diceAnimate", "opt_dice_animate"),
    toggle("diceSound", "opt_dice_sound"),
    toggle("diceOthers", "opt_dice_others"),
    toggle("lootRollAnnounce", "opt_loot_announce"),
    toggle("lootRollAuto", "opt_loot_auto"),

    header("opt_sec_map"),
    toggle("minimap", "opt_minimap", function() if BT.Main then BT.Main.UpdateMinimap() end end),
    toggle("guildMap", "opt_guild_map", function() BT.db.guildMapConsent = BT.db.guildMap == true; if BT.GuildMap then BT.GuildMap.Apply() end end),
    toggle("guildMapMini", "opt_guild_minimap", function() if BT.GuildMap then BT.GuildMap.RefreshMinimap() end end),
    mapPin,
    {
      label = function() return L.opt_nearby_notes end,
      value = function() return BT.PlacedNotes.Enabled() and L.on or L.off end,
      change = function() BT.PlacedNotes.SetEnabled(not BT.PlacedNotes.Enabled()) end,
    },

    {
      label = function() return L.opt_note_world end,
      value = function() return BT.db.noteWorldPin~=false and L.on or L.off end,
      change = function()
        BT.db.noteWorldPin=BT.db.noteWorldPin==false
        BT.Relic.Sync(nil)
        BT.PlacedNotesUI.RefreshDiscovery()
      end,
    },
    toggle("noteMini", "opt_note_mini", function() BT.PlacedNotes.Refresh() end),
    toggle("noteCompass", "opt_note_compass", function() BT.PlacedNotesUI.RefreshDiscovery() end),
    toggle("noteAutoOpen", "opt_note_auto", function() BT.PlacedNotesUI.RefreshDiscovery() end),
    toggle("noteDiscovery", "opt_note_discovery", function() BT.PlacedNotesUI.RefreshDiscovery() end),

    header("opt_sec_plates"),
    toggle("plateTags", "opt_plate_tags", function() if BT.Plates then refreshPlates() end end),
    cycle("plateGuilds", "opt_plate_guilds", { "all", "allies", "own" }, function(v) return L["plate_guilds_" .. (v or "allies")] end,
      function() if BT.Plates then refreshPlates() end end),
    cycle("platePvPWho", "opt_plate_pvp", { "all", "enemy", "off" }, function(v) return L["plate_pvp_" .. (v or "all")] end,
      function() if BT.Plates then BT.Plates.RefreshPvP(); refreshPlates() end end),
    cycle("platePvPShow", "opt_plate_pvp_show", { "both", "faction", "rank" }, function(v) return L["plate_pvp_show_" .. (v or "both")] end,
      function() if BT.Plates then BT.Plates.RefreshPvP(); refreshPlates() end end),

  }
  for _, o in ipairs(rest) do options[#options + 1] = o end
  if BT.Plates and BT.Plates.crestOptions then
    for _,spec in ipairs(BT.Plates.crestOptions) do
      local visible=spec[1]=="plateCrestVisible"
      local default=spec[5]
      if visible then
        default=function()
          local t=BT.Plates.MyTabard()
          return t and t.style and 100 or 60
        end
      end
      options[#options+1]=slider(spec[1],spec[2],spec[3],spec[4],1,default,refreshPlates,visible and "%" or " px")
    end
    options[#options+1]=cycle("plateCrestColor","opt_crest_color",{"white","tabard","off"},
      function(v) return v=="off" and L.opt_hide or v=="tabard" and L.crest_tabard or L.crest_white end,refreshPlates)
    local reset=action("opt_crest_reset",function()
      for _,spec in ipairs(BT.Plates.crestOptions) do BT.db[spec[1]]=nil end
      BT.db.plateCrestColor=nil
      refreshPlates()
    end)
    options[#options+1]=reset
  end
  if BT.Plates and BT.Plates.pvpOptions then
    local function moved() BT.Plates.RefreshPvP(); refreshPlates() end
    options[#options+1]=cycle("platePvPSide","opt_pvp_side",BT.Plates.PVP_SIDES,
      function(v) return L["opt_pvp_side_"..(v or "right")] end,moved)
    for _,spec in ipairs(BT.Plates.pvpOptions) do
      options[#options+1]=slider(spec[1],spec[2],spec[3],spec[4],1,spec[5],moved," px")
    end
    local reset=action("opt_pvp_reset",function()
      for _,spec in ipairs(BT.Plates.pvpOptions) do BT.db[spec[1]]=nil end
      BT.db.platePvPSide=nil
      moved()
    end)
    options[#options+1]=reset
  end
  local bounties = {
    header("opt_sec_bounty"),
    toggle("bountyBoard", "opt_bounty_board", function() if BT.Roleplay and BT.Roleplay.RefreshHub then BT.Roleplay.RefreshHub() end end),
    toggle("voyagesOn", "opt_voyages", function() if BT.Roleplay and BT.Roleplay.RefreshHub then BT.Roleplay.RefreshHub() end end),
    toggle("bountyWarn", "opt_bounty_warn"),
    toggle("grudgeLink", "opt_grudge_link"),
    toggle("bountySay", "opt_bounty_say"),
    toggle("bountyShot", "opt_bounty_shot"),
    cycle("autoBounty", "opt_auto_bounty", { 0, 2, 3, 4, 5 }, function(v)
      return (v or 0) == 0 and L.off or BT.Lf("n_deaths", v)
    end),
    action("opt_bounty_clear", function() SlashCmdList["BLACKTIDE"]("bounty clear") end),

  }
  for _, o in ipairs(bounties) do options[#options + 1] = o end
  -- Credits: its own page (picture, names, thanks, version), plain text with
  -- nothing to select: see buildCredits below
  options[#options+1]=header("opt_sec_credits")
end

-- Credits, top to bottom: a heading (locale key) and its names, centred
S.CREDITS = {
  { "credits_h_lead",    { "Lakhae Sunblight" } },
  { "credits_h_devs",    { "Koffin Karl", "Hack Hellfury", "Reaves Ashenmoore" } },
  { "credits_h_testers", { "Thraxus Bloodrayne", "Tyjin Gravespeaker", "Hux Blackhorn" } },
}
S.REPOSITORY = "github.com/Christolake/BBG-Blacktide"
local CREDITS_KEY = "opt_sec_credits"

-- the addon's version and date (Blacktide.toc: ## Version, ## X-Date)
function S.VersionLine()
  local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  local v = get and get(ADDON, "Version")
  local d = get and get(ADDON, "X-Date")
  v = (type(v) == "string" and v ~= "") and v or "?"
  -- (the packager writes the day it built the release, as an ISO date and time;
  -- a copy that wasn't packaged has no date and shows the version alone)
  d = type(d) == "string" and d:match("^(%d%d%d%d%-%d%d%-%d%d)")
  if d then
    return BT.Lf("credits_version_date", v, d) .. "  ·  " .. S.REPOSITORY
  end
  return BT.Lf("credits_version", v) .. "  ·  " .. S.REPOSITORY
end

local function framedBox(parent)
  local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  if box.SetBackdrop then
    box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    box:SetBackdropColor(0.08, 0.07, 0.09, 0.85)
    box:SetBackdropBorderColor(0.42, 0.36, 0.30, 0.9)
  end
  return box
end

-- ---------------------------------------------------------------------------
--  The picture comes alive: light added over it (additive blending) - sparks
--  rising from the fire, lightning about the shaman's hammer, glints on the
--  paladin's armour, the priest's staff and the other glows pulsing. Runs
--  only while the Credits page shows (an OnUpdate on a hidden frame does
--  nothing). Points are in the picture as shown (520x293), from its top left.
-- ---------------------------------------------------------------------------
local FX = "Interface\\AddOns\\" .. ADDON .. "\\Media\\fx\\"
local FIRE, HAMMER, PRIEST, DRUID = { 283, 172 }, { 155, 70 }, { 356, 62 }, { 25, 55 }
local GLINTS = { { 237, 92 }, { 305, 92 }, { 245, 57 }, { 272, 130 }, { 222, 150 } }
local HANDS = { { 244, 112 }, { 296, 124 } }                       -- the paladin's hands

-- the warlocks' demons (the skull by the warlock, the demon behind the troll):
-- their glowing eyes, and where their fel smoke rises from
local DEMON_EYES = { { 491, 77 }, { 498, 76 }, { 105, 76 }, { 111, 76 } }
local DEMONS = { { 107, 74 }, { 500, 70 } }
local AXE_EDGE = { { 396, 144 }, { 390, 157 }, { 388, 170 }, { 392, 183 } }   -- the warrior's axe
local AXE = { 396, 163 }                                                        -- the warrior's axe blade
-- x, y, size, r, g, b, speed, base alpha, swing, flicker (random) instead of a pulse
local PULSES = {
  { 107, 72, 62, 0.7, 0.3, 1,    1.3, 0.50, 0.30 },          -- warlock's skull
  { 507, 65, 72, 0.7, 0.25, 1,   1.0, 0.45, 0.30 },          -- the demon
  { 25, 52, 44,  0.4, 1, 0.4,    0.9, 0.40, 0.25 },          -- druid's staff
  { 500, 180, 34, 1, 0.85, 0.3,  0,   0.45, 0.30, true },    -- lantern
  { 356, 62, 64, 1, 0.8, 0.35,   1.6, 0.60, 0.35 },          -- priest's staff
  { 155, 70, 52, 0.35, 0.6, 1,   2.2, 0.35, 0.25 },          -- shaman's hammer
}
local function creditsFx(p, art)
  local fx = CreateFrame("Frame", nil, p)
  fx:SetAllPoints(art)
  if fx.SetClipsChildren then fx:SetClipsChildren(true) end
  local function tex(file, blend)
    local t = fx:CreateTexture(nil, "OVERLAY")
    t:SetTexture(FX .. file)
    t:SetBlendMode(blend or "ADD")
    return t
  end
  local function at(t, x, y, w, h)
    t:ClearAllPoints()
    t:SetPoint("CENTER", fx, "TOPLEFT", x, -y)
    t:SetSize(w, h or w)
  end
  local function rotate(t, r) if t.SetRotation then t:SetRotation(r) end end
  local pulses = {}
  for i, d in ipairs(PULSES) do
    local t = tex("glow.tga")
    at(t, d[1], d[2], d[3])
    t:SetVertexColor(d[4], d[5], d[6])
    pulses[i] = { t = t, d = d, ph = math.random() * 6.28 }
  end
  local fireGlow = tex("glow.tga")
  at(fireGlow, FIRE[1], FIRE[2] - 6, 120, 90)
  fireGlow:SetVertexColor(1, 0.55, 0.15)
  -- particles: a texture that rises from a point, sways, (spins,) fades
  local function particles(n, file, from, spread, setup)
    local list = {}
    for i = 1, n do
      local q = { t = tex(file) }
      local function launch()
        q.x, q.y = from[1] + (math.random() - 0.5) * spread, from[2] + (math.random() - 0.3) * spread * 0.4
        setup(q)
        q.life, q.ph = 0, math.random() * 6.28
      end
      q.launch = launch
      launch()
      q.life = math.random() * q.max
      list[i] = q
    end
    return list
  end
  local sparks = particles(16, "spark.tga", FIRE, 30, function(q)
    q.vy, q.vx, q.sway = 28 + math.random() * 30, 0, (math.random() - 0.5) * 16
    q.size, q.max, q.spin = 2 + math.random() * 3, 1.6 + math.random() * 1.6, 0
    q.t:SetVertexColor(1, 0.7, 0.25)
  end)
  -- the druid's staff: magic leaves drifting up and out, turning
  local leaves = particles(9, "leaf.tga", DRUID, 14, function(q)
    q.vy, q.vx, q.sway = 10 + math.random() * 14, (math.random() - 0.3) * 14, 6 + math.random() * 6
    q.size, q.max, q.spin = 8 + math.random() * 5, 2.2 + math.random() * 1.6, (math.random() - 0.5) * 4
    q.t:SetVertexColor(0.45 + math.random() * 0.2, 1, 0.35 + math.random() * 0.2)
  end)
  -- the paladin's hands: something wicked - a black and dark red aura (normal
  -- blending: it darkens), dark embers and smoke rising, and small bolts of
  -- holy yellow lightning crackling on the hands alone
  local hands, motes = {}, {}
  for h, hand in ipairs(HANDS) do
    local dark = tex("glow.tga", "BLEND")
    at(dark, hand[1], hand[2], 50)
    dark:SetVertexColor(0.1, 0, 0.02)
    local red = tex("glow.tga")
    at(red, hand[1], hand[2], 30)
    red:SetVertexColor(0.65, 0.04, 0.04)
    local zap = tex("bolts_soft.tga")
    zap:SetVertexColor(1, 0.9, 0.35)
    zap:SetAlpha(0)
    hands[h] = { dark = dark, red = red, zap = zap, x = hand[1], y = hand[2], t = 0, next = math.random(), on = false }
    for _, q in ipairs(particles(8, "spark.tga", hand, 10, function(q)
      q.vy, q.vx, q.sway = 10 + math.random() * 12, 0, (math.random() - 0.5) * 10
      q.size, q.max, q.spin = 3 + math.random() * 3, 1 + math.random() * 0.9, 0
      q.t:SetVertexColor(0.55 + math.random() * 0.25, 0.03, 0.03)
    end)) do motes[#motes + 1] = q end
    for _, q in ipairs(particles(4, "glow.tga", hand, 10, function(q)
      q.vy, q.vx, q.sway = 8 + math.random() * 8, 0, 4 + math.random() * 4
      q.size, q.max, q.spin = 10 + math.random() * 8, 1.4 + math.random() * 1, 0
      q.t:SetBlendMode("BLEND")
      q.t:SetVertexColor(0.08, 0, 0.02)
    end)) do motes[#motes + 1] = q end
  end
  local function moveParticles(list, e, clock, glow)
    for _, q in ipairs(list) do
      q.life = q.life + e
      if q.life >= q.max then q.launch() end
      local k = q.life / q.max
      at(q.t, q.x + q.vx * q.life + math.sin(clock * 2 + q.ph) * q.sway * k, q.y - q.vy * q.life, q.size * (1 - k * 0.4))
      q.t:SetAlpha((k < 0.15 and k / 0.15 or 1) * (1 - k) * (glow or 0.95))
      if q.spin ~= 0 then rotate(q.t, q.ph + q.spin * q.life) end
    end
  end
  -- lightning: a short flash now and then, one of four bolts
  local bolt = tex("bolts.tga")
  at(bolt, HAMMER[1], HAMMER[2] + 4, 30, 34)
  bolt:SetVertexColor(0.55, 0.75, 1)
  bolt:SetAlpha(0)
  local boltT, boltNext, boltOn = 0, 1, false
  -- glints: one at a time, on the paladin's armour
  local glint = tex("star.tga")
  glint:SetVertexColor(1, 0.92, 0.7)
  glint:SetAlpha(0)
  local gT, gNext, gi = 0, 0.8, 1
  -- the priest's staff: a bright star and a slow turning ray
  local priestStar, priestRays = tex("star.tga"), tex("star.tga")
  at(priestStar, PRIEST[1], PRIEST[2], 34)
  priestStar:SetVertexColor(1, 0.88, 0.55)
  at(priestRays, PRIEST[1], PRIEST[2], 54)
  priestRays:SetVertexColor(1, 0.8, 0.4)
  -- the demons: fel smoke rising, motes circling them, their eyes burning
  local smoke, orbits, eyes = {}, {}, {}
  for _, dm in ipairs(DEMONS) do
    for _, q in ipairs(particles(7, "glow.tga", dm, 22, function(q)
      q.vy, q.vx, q.sway = 8 + math.random() * 10, (math.random() - 0.5) * 6, 5 + math.random() * 5
      q.size, q.max, q.spin = 10 + math.random() * 10, 1.8 + math.random() * 1.4, 0
      if math.random() < 0.3 then q.t:SetVertexColor(0.95, 0.3, 0.85) else q.t:SetVertexColor(0.6, 0.2, 1) end
    end)) do smoke[#smoke + 1] = q end
    for i = 1, 4 do
      local t = tex("spark.tga")
      t:SetVertexColor(0.8, 0.45, 1)
      orbits[#orbits + 1] = { t = t, c = dm, a = i * 1.57, r = 16 + math.random() * 6, s = 1.2 + math.random() * 0.8 }
    end
  end
  for i, eye in ipairs(DEMON_EYES) do
    local t = tex("spark.tga")
    at(t, eye[1], eye[2], 7)
    t:SetVertexColor(0.85, 0.5, 1)
    eyes[i] = t
  end
  -- the orc warrior's axe: the blade heating red, embers coming off its edge
  local heat = tex("glow.tga")
  at(heat, AXE[1], AXE[2], 40, 52)
  heat:SetVertexColor(1, 0.3, 0.08)
  local axeEmbers = particles(8, "spark.tga", AXE, 14, function(q)
    q.x = AXE[1] - 6 + (math.random() - 0.5) * 6
    q.vy, q.vx, q.sway = 16 + math.random() * 16, -(2 + math.random() * 6), (math.random() - 0.5) * 8
    q.size, q.max, q.spin = 2 + math.random() * 2.5, 0.9 + math.random() * 1, 0
    q.t:SetVertexColor(1, 0.35 + math.random() * 0.25, 0.08)
  end)
  -- the warrior's axe: light running down the edge
  local edge = tex("star.tga")
  edge:SetVertexColor(1, 0.95, 0.85)
  edge:SetAlpha(0)
  local aT, aNext = 0, 2
  local clock = 0
  fx:SetScript("OnUpdate", function(_, e)
    e = math.min(e or 0, 0.1)
    clock = clock + e
    for _, q in ipairs(pulses) do
      local d = q.d
      local a = d[10] and (d[8] + d[9] * math.random()) or (d[8] + d[9] * math.sin(clock * d[7] + q.ph))
      q.t:SetAlpha(math.max(0, a))
    end
    fireGlow:SetAlpha(0.35 + 0.12 * math.sin(clock * 7) + 0.08 * math.random())
    moveParticles(sparks, e, clock)
    moveParticles(leaves, e, clock, 0.9)
    moveParticles(motes, e, clock, 1)
    -- the hands: the dark aura breathes, the red throbs, holy bolts crackle
    for h, hd in ipairs(hands) do
      hd.dark:SetAlpha(0.6 + 0.25 * math.sin(clock * 1.6 + h))
      hd.red:SetAlpha(0.35 + 0.25 * math.sin(clock * 4 + h) + 0.1 * math.random())
      -- a soft, blurred holy flicker: fades in and out over half a second
      hd.t = hd.t + e
      if hd.t >= hd.next then
        local k = (hd.t - hd.next) / 0.5
        if not hd.on then
          hd.on = true
          local f = math.random(0, 3)
          hd.zap:SetTexCoord(f / 4, (f + 1) / 4, 0, 1)
          at(hd.zap, hd.x + (math.random() - 0.5) * 6, hd.y - 3 + (math.random() - 0.5) * 4, 22, 26)
        end
        if k >= 1 then
          hd.on, hd.t, hd.next = false, 0, 0.4 + math.random() * 1.4
          hd.zap:SetAlpha(0)
        else
          hd.zap:SetAlpha(math.sin(k * math.pi) * 0.55)
        end
      end
    end
    boltT = boltT + e
    if boltT >= boltNext then
      if boltT < boltNext + 0.12 then
        if not boltOn then
          boltOn = true
          local f = math.random(0, 3)
          bolt:SetTexCoord(f / 4, (f + 1) / 4, 0, 1)
        end
        bolt:SetAlpha(0.6 + 0.4 * math.random())
      else
        boltOn, boltT, boltNext = false, 0, 0.5 + math.random() * 2.2
        bolt:SetAlpha(0)
      end
    end
    gT = gT + e
    if gT >= gNext then
      local k = (gT - gNext) / 0.7
      if k >= 1 then
        gT, gNext, gi = 0, 1 + math.random() * 2, gi % #GLINTS + 1
        glint:SetAlpha(0)
      else
        local g, s = GLINTS[gi], math.sin(k * math.pi)
        at(glint, g[1], g[2], 10 + 18 * s)
        glint:SetAlpha(s)
      end
    end
    priestStar:SetAlpha(0.6 + 0.35 * math.sin(clock * 2.3))
    priestRays:SetAlpha(0.35 + 0.15 * math.sin(clock * 1.7))
    rotate(priestRays, clock * 0.4)
    moveParticles(smoke, e, clock, 0.55)
    for _, o in ipairs(orbits) do
      local ang = o.a + clock * o.s
      at(o.t, o.c[1] + math.cos(ang) * o.r, o.c[2] + math.sin(ang) * o.r * 0.45, 4)
      o.t:SetAlpha(0.55 + 0.45 * math.sin(ang))            -- (brighter in front)
    end
    for i, t in ipairs(eyes) do t:SetAlpha(0.65 + 0.35 * math.sin(clock * 3 + i)) end
    heat:SetAlpha(0.35 + 0.2 * math.sin(clock * 2.2) + 0.08 * math.random())
    moveParticles(axeEmbers, e, clock, 1)
    aT = aT + e
    if aT >= aNext then
      local k = (aT - aNext) / 0.6
      if k >= 1 then
        aT, aNext = 0, 3 + math.random() * 2.5
        edge:SetAlpha(0)
      else
        -- along the edge, point to point
        local seg = k * (#AXE_EDGE - 1)
        local i = math.min(#AXE_EDGE - 1, math.floor(seg) + 1)
        local f, a, b = seg - (i - 1), AXE_EDGE[i], AXE_EDGE[i + 1]
        at(edge, a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, 8 + 10 * math.sin(k * math.pi))
        edge:SetAlpha(math.sin(k * math.pi))
      end
    end
  end)
  return fx
end

-- The Credits page: the creators' picture fading into one box with everyone
-- who made the addon (each heading centred, its names under it), the thanks
-- and, at the bottom right, the version and the repository. Text only: the
-- controller never steps into it.
local function buildCredits(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetSize(530, 451)
  local art = p:CreateTexture(nil, "ARTWORK")
  art:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\credits.tga")
  art:SetSize(520, 293)                        -- (the picture is the top 512x288 of a 512x512 texture)
  art:SetTexCoord(0, 1, 0, 288 / 512)
  art:SetPoint("TOP", 0, 0)
  p.art = art
  p.fx = creditsFx(p, art)
  local box = framedBox(p)
  box:SetPoint("TOPLEFT", 24, -232)            -- (under the picture: all of it shows)
  box:SetPoint("TOPRIGHT", -24, -232)
  p.box = box
  local inner, lineH, y = 458, 19, -8
  -- one point smaller than the font object (names and headings)
  local function smaller(fs)
    local file, size, flags = fs:GetFont()
    if file and size then fs:SetFont(file, size - 1, flags or "") end
  end
  p.headings, p.names = {}, {}
  for g, group in ipairs(S.CREDITS) do
    local h = UI.Text(box, BT.Font("GameFontHighlightSmall"))
    smaller(h)
    h:SetPoint("TOP", 0, y)
    h:SetWidth(inner)
    h:SetJustifyH("CENTER")
    p.headings[g] = h
    y = y - lineH
    -- the names: one centred line, the same gap and a dot between each
    -- (equal spacing whatever the names' lengths)
    local fs = UI.Text(box, BT.Font("GameFontHighlightLarge"))
    smaller(fs)
    fs:SetWordWrap(false)
    fs:SetPoint("TOP", 0, y)
    fs:SetWidth(inner)
    fs:SetJustifyH("CENTER")
    p.names[g] = fs
    y = y - lineH - 4 - (g < #S.CREDITS and 6 or 0)
  end
  box:SetHeight(-y + 8)
  -- one thanks, as plain text, whole
  local thanks = UI.Text(p, BT.Font("GameFontHighlightSmall"))
  thanks:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 4, -10)
  thanks:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", -4, -10)
  thanks:SetJustifyH("CENTER")
  thanks:SetWordWrap(true)
  p.thanks = thanks
  local version = UI.Text(p, BT.Font("GameFontDisableSmall"))
  version:SetPoint("BOTTOMRIGHT", -8, 4)
  version:SetJustifyH("RIGHT")
  p.version = version
  function p:Refresh()
    for g, group in ipairs(S.CREDITS) do
      self.headings[g]:SetText("|cffe3d8c4" .. L[group[1]] .. "|r")
      local parts = {}
      for i, name in ipairs(group[2]) do parts[i] = "|cffb89a62" .. name .. "|r" end
      self.names[g]:SetText(table.concat(parts, "  |cff978f9a·|r  "))
    end
    self.thanks:SetText(L.credits_thanks)
    self.version:SetText(S.VersionLine())
  end
  p:Hide()
  return p
end

local settingsPanel, settingsList, categoryList, creditsPage
local categories, categoryKey, detailFocus

-- ---------------------------------------------------------------------------
--  Search: type in the box above the sections and both lists narrow to the
--  settings that match. Every word must be found in a setting's label, its
--  section's name or its current value; case and accents are ignored. A word
--  may be a Lua pattern ("name.*plate", "^chat"); one that is not a valid
--  pattern (a half-typed "[") is looked for as plain text.
-- ---------------------------------------------------------------------------
local SEARCH_ALL = "settings_search_all"
local searchBox, searchClear
local query, searchWords, beforeSearch = "", {}, nil
local resetPosition, restorePosition
local FOLD = {}
for plain, set in pairs({ a = "áàâãäå", e = "éèêë", i = "íìîï", o = "óòôõö", u = "úùûü", c = "ç", n = "ñ",
  A = "ÁÀÂÃÄÅ", E = "ÉÈÊË", I = "ÍÌÎÏ", O = "ÓÒÔÕÖ", U = "ÚÙÛÜ", C = "Ç", N = "Ñ" }) do
  for ch in set:gmatch("[\195][\128-\191]") do FOLD[ch] = plain end
end
local function unaccent(text) return (text:gsub("[\195][\128-\191]", FOLD)) end
-- what a setting reads as: no colours, icons or accents, lower case
function S.SearchText(text)
  text = tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
  return unaccent(text):lower()
end
-- the words typed: lower case, but never the letter after "%" (a pattern class)
function S.SearchWords(text)
  local words = {}
  text = unaccent(tostring(text or "")):gsub("%%?.", function(c) return c:sub(1, 1) == "%" and c or c:lower() end)
  for word in text:gmatch("%S+") do words[#words + 1] = word end
  return words
end
function S.SearchMatches(text, words)
  for _, word in ipairs(words) do
    -- Plain text first: "pop-up" is a word before it is a pattern. A word with
    -- more than two repeats is never run as a pattern (it could take seconds).
    local hit = text:find(word, 1, true)
    if not hit and select(2, word:gsub("[%*%+%-%?]", "")) <= 2 then
      local ok, found = pcall(string.find, text, word)
      hit = ok and found
    end
    if not hit then return false end
  end
  return true
end
local function searchResults(all)
  local everything = { key = SEARCH_ALL, options = {}, count = 0 }
  local found = { everything }
  for _, category in ipairs(all) do
    local section = S.SearchText(L[category.key])
    local hits, rows = { category.options[1] }, 0
    for i = 2, #category.options do
      local o = category.options[i]
      rows = rows + 1
      -- (a value that cannot be read right now is simply not searched)
      local okLabel, label = pcall(o.label)
      local okValue, value = pcall(o.value)
      if S.SearchMatches(S.SearchText(okLabel and label) .. " " .. section .. " " .. S.SearchText(okValue and value), searchWords) then
        hits[#hits + 1] = o
      end
    end
    -- (a page with no rows of its own, Credits, is found by its name)
    if #hits > 1 or (rows == 0 and S.SearchMatches(section, searchWords)) then
      found[#found + 1] = { key = category.key, options = hits, count = #hits - 1 }
      for _, o in ipairs(hits) do everything.options[#everything.options + 1] = o end
      everything.count = everything.count + #hits - 1
    end
  end
  if #found == 1 then
    everything.options[1] = { label = function() return L.settings_search_none end, value = function() return "" end,
      change = function() end, isReadOnly = true }
  end
  return found
end

local function showCategory(category, keepPosition)
  categoryKey = category.key
  -- Reserve the last four rows for the mock plate, including its PvP badges.
  -- SetData clamps scrolling and selection against the new viewport.
  local plates = plateSample and categoryKey=="opt_sec_plates"
  settingsList.nRows = #settingsList.rows - (plates and 4 or 0)
  settingsList.frame:SetHeight(settingsList.rowH * settingsList.nRows)
  settingsList:SetData(category.options, keepPosition)
  -- Credits: its own page in place of the list
  local credits = categoryKey == CREDITS_KEY and creditsPage ~= nil
  settingsList.frame:SetShown(not credits)
  if creditsPage then
    creditsPage:SetShown(credits)
    if credits then creditsPage:Refresh() end
  end
  if plateSample then
    plateSample:SetShown(plates)
    if plates then plateSample:Refresh() end
  end
end

local function focusDetails(active)
  if active and categoryKey == CREDITS_KEY then active = false end   -- (Credits: nothing to step into)
  if active and settingsList.canSelect then                          -- (nor a search with nothing to change)
    local any = false
    for _, o in ipairs(settingsList.data) do if settingsList.canSelect(o) then any = true break end end
    active = any
  end
  detailFocus = active
  categoryList.showSel = not active
  settingsList.showSel = active
  categoryList:Refresh()
  settingsList:Refresh()
end

local function refreshSettings()
  if not settingsPanel or not settingsPanel:IsVisible() then return end
  buildOptions()
  categories = {}
  local category, selected
  for _, option in ipairs(options) do
    if option.section then
      category = { key = option.section, options = {} }
      categories[#categories+1] = category
      if category.key == categoryKey then selected = #categories end
    end
    category.options[#category.options+1] = option
  end
  if #searchWords > 0 then
    categories, selected = searchResults(categories), nil
    for i, found in ipairs(categories) do if found.key == categoryKey then selected = i end end
  end
  categoryList:SetData(categories, true)
  categoryList.sel = selected or 1
  categoryList:EnsureVisible()
  categoryList:Refresh()
  showCategory(categories[categoryList.sel], not resetPosition)
  resetPosition = nil
  if restorePosition then
    -- (the search is over: the section left behind, where it was left)
    settingsList.sel, settingsList.offset = restorePosition.sel, restorePosition.offset
    restorePosition = nil
    settingsList:SetData(settingsList.data, true)
  end
end
S.Refresh = refreshSettings

-- the text in the search box changed (also: cleared, or the tab was left)
local function setSearch(text)
  text = BT.Trim(tostring(text or ""))
  if text == query then return end
  local searching = #searchWords > 0
  query, searchWords = text, S.SearchWords(text)
  if #searchWords > 0 then
    if not searching then
      beforeSearch = { key = categoryKey, sel = settingsList and settingsList.sel, offset = settingsList and settingsList.offset }
    end
    categoryKey = SEARCH_ALL                               -- (a new search opens on all its results,
    resetPosition = true                                   --  from their top)
  elseif searching then
    local was = beforeSearch or {}
    categoryKey, beforeSearch = was.key, nil               -- (back to the section left behind)
    if was.sel then restorePosition = was end
  end
  if searchClear then searchClear:SetShown(text ~= "") end
  refreshSettings()
end
function S.Search(text)
  if searchBox then searchBox:SetText(text or "") end
  setSearch(text)
end

function S.RefreshPreferences()
  if settingsList then settingsList:Refresh() end
end

function S.BuildSettings()
  buildOptions()
  settingsPanel = CreateFrame("Frame")
  local status, refreshStatus = BT.Quarterdeck.BuildChatStatus(settingsPanel)
  categoryList = UI.VList(settingsPanel, {
    rows = 10, rowH = 36, width = 190, sidebarSelection = true, persistentSelection = true,
    cols = { { x = 8, w = 169, font = BT.Font("GameFontHighlightSmall") } },
    buildRow = function(row) row.cols[1]:SetWordWrap(false) end,
  })
  searchBox = UI.EditBox(settingsPanel, 164, 24)
  searchBox:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, 0)
  searchBox:SetMaxLetters(40)
  UI.Placeholder(searchBox, "settings_search")
  searchBox:SetScript("OnTextChanged", function(self) setSearch(self:GetText()) end)
  searchBox:SetScript("OnEscapePressed", function(self)
    if (self:GetText() or "") ~= "" then self:SetText(""); setSearch("") else self:ClearFocus() end
  end)
  searchClear = UI.Button(settingsPanel, 24, 24, nil, function() S.Search("") end)
  searchClear:SetText("x")
  searchClear:SetPoint("LEFT", searchBox, "RIGHT", 2, 0)
  searchClear:Hide()
  S.SearchBox = searchBox
  settingsPanel:SetScript("OnHide", function() if query ~= "" then S.Search("") end end)
  categoryList.frame:SetPoint("TOPLEFT", searchBox, "BOTTOMLEFT", 0, -6)
  categoryList.render = function(row, category)
    row.cols[1]:SetText(L[category.key] .. (category.count and (" |cff978f9a(" .. category.count .. ")|r") or ""))
  end
  categoryList.onSelect = function(category) showCategory(category, false) end
  categoryList.onActivate = function() focusDetails(true) end
  categoryList.onClick = function(category) showCategory(category, false); focusDetails(false) end
  settingsList = UI.VList(settingsPanel, {
    rows = 11, rowH = 41, width = 530,
    cols = { { x = 8, w = 280 }, { x = 290, w = 95, justify = "RIGHT" } },
    buildRow = function(r)
      -- "Show example" for the guild alerts (X on the controller)
      r.example = UI.Button(r, 130, 20, "opt_example", function() if r.item and r.item.preview then r.item.preview() end end)
      r.example:SetPoint("RIGHT", -8, 0)
      r.example:Hide()
      r.cols[1]:SetWordWrap(true)
      r.cols[1]:SetHeight(36)
      r.cols[1]:SetJustifyV("MIDDLE")
      r.cols[2]:SetWordWrap(false)
      r.pinShadow = r:CreateTexture(nil, "ARTWORK")
      r.pinShadow:SetSize(21, 21)
      r.pinShadow:SetPoint("RIGHT", -15, 0)
      r.pin = r:CreateTexture(nil, "OVERLAY")
      r.pin:SetSize(18, 18)
      r.pin:SetPoint("CENTER", r.pinShadow, "CENTER")
      -- the slider of number options (opacity, banner width / height)
      r.slider = UI.Slider(r, 180, 0, 100, 1, function(v)
        local o = r.item
        if o and o.slider then
          o.slider.set(v)
          r.cols[2]:SetText(o.value())
        end
      end)
      r.slider:SetPoint("RIGHT", r, "RIGHT", -24, 0)
      r.slider:Hide()
    end,
  })
  settingsList.frame:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 200, 0)
  creditsPage = buildCredits(settingsPanel)
  creditsPage:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 200, 0)
  S.CreditsPage = creditsPage
  if BT.Plates and BT.Plates.BuildPreview then
    plateSample=BT.Plates.BuildPreview(settingsPanel)
    plateSample:SetSize(settingsList.frame:GetWidth(),4*settingsList.rowH-8)
    plateSample:SetPoint("TOPLEFT",settingsList.frame,"BOTTOMLEFT",0,-8)
  end
  local noticeSample = BT.Main and BT.Main.BuildNoticeSample and BT.Main.BuildNoticeSample(settingsList.frame)
  if noticeSample then
    UI.AddAlert(noticeSample, noticeSample, 0, true)
    noticeSample:SetAlert(3)
    noticeSample:Hide()
  end
  settingsList.render = function(row, o)
    row.cols[1]:SetText(o.label())
    row.cols[2]:SetText(o.value())
    row.cols[1]:ClearAllPoints()
    row.cols[1]:SetPoint("LEFT", 8, 0)
    row.cols[1]:SetWidth((o.isHeader or o.isAction or o.isReadOnly) and 495 or o.slider and 205
      or o.preview and not o.noticeSample and 282 or 297)
    row.cols[2]:ClearAllPoints()
    row.cols[2]:SetPoint("LEFT", o.slider and 216 or o.preview and not o.noticeSample and 302 or 316, 0)
    row.cols[2]:SetWidth(o.slider and 76 or o.preview and not o.noticeSample and 60 or 142)
    if o.isAction then row.cols[1]:SetTextColor(C.accent[1], C.accent[2], C.accent[3]) end
    if o.featured then row.headBg:Show() end
    row.cols[2]:SetTextColor(unpack(UI.colors.accent))
    row.example:SetShown(o.preview ~= nil and not o.noticeSample)
    row.pin:Hide(); row.pinShadow:Hide()
    if o.mapPin and BT.GuildMap and BT.GuildMap.PaintPreview then
      BT.GuildMap.PaintPreview(row.pin, row.pinShadow)
      row.pin:Show()
    end
    if o.slider then
      row.slider:SetMinMaxValues(o.slider.min, o.slider.max)
      row.slider:SetValueStep(o.slider.step)
      row.slider:SetQuiet(o.slider.get())
      row.slider:Show()
    else
      row.slider:Hide()
    end
  end
  if noticeSample then
    local refresh = settingsList.Refresh
    function settingsList:Refresh()
      refresh(self)
      noticeSample:Hide()
      for _, row in ipairs(self.rows) do
        if row.item and row.item.noticeSample then
          noticeSample:SetEffect(BT.db.noticeEffect or "glow")
          noticeSample:ClearAllPoints()
          noticeSample:SetPoint("RIGHT", row, "RIGHT", -4, 0)
          noticeSample:Show()
          break
        end
      end
    end
  end
  local function change(o, dir)
    if not o or not o.change then return end
    o.change(dir)
    settingsList:Refresh()
  end
  settingsList.canSelect = function(o) return not o.isHeader and not o.isReadOnly end   -- headings and credits are read-only
  settingsList.onActivate = function(o) change(o, 1) end
  settingsList.onAlt = function(o) if o and o.preview then o.preview() end end
  settingsList.onClick = function(o, idx, btn)
    focusDetails(true)
    if not o.slider then change(o, btn == "RightButton" and -1 or 1) end
  end
  settingsList.onLeft = function(o) if o and not o.isAction and not o.isHeader then change(o, -1) end end
  settingsList.onRight = function(o) if o and not o.isAction and not o.isHeader then change(o, 1) end end
  settingsPanel.OnShowTab = function()
    refreshStatus()
    refreshSettings()
    focusDetails(detailFocus == true)
  end
  settingsPanel.onAction = function(a)
    if a == "ALT2" then focusDetails(not detailFocus)
    elseif detailFocus then settingsList:HandleAction(a)
    else categoryList:HandleAction(a == "RIGHT" and "ACCEPT" or a) end
  end
  settingsPanel.hintFn = function() return L.hint_settings .. "   " .. L.hint_settings_switch end
  UI.OnRefresh(refreshSettings)
  return settingsPanel
end


-- ---------------------------------------------------------------------------
--  Officer tab: announcements, guild tools, BBG Community link
--  One list in three sections (gamepad: Up/Down + A). The "How to link
--  guilds" guide shows on mouse-over (info button or its row) and is printed
--  in chat when the row is activated (gamepad).
-- ---------------------------------------------------------------------------
local annPanel, annList, annBox, annNote, annInfo, annTitle

local annCommunity = false   -- chosen at send time: guild only / whole BBG Community
-- The Quarterdeck hub (Quarterdeck.lua) shows one section of this list at a time.
local annSection = "announce"

local function annItems()
  local items = {}
  if annSection == "announce" then
    items[#items + 1] = { text = L.announce_custom, kind = "custom" }
    for _, text in ipairs(L.presets) do
      items[#items + 1] = { text = text, kind = "preset" }
    end
  elseif annSection == "guild" then
    if BT.TrustSetup and BT.TrustSetup.Role() then
      items[#items + 1] = { kind = "bstsetup", text = BT.TrustSetup.Label() }
      if BT.Trust.Enabled() then items[#items+1]={kind="bstrenew",text=BT.TrustRenewal.Label()} end
    end
    items[#items + 1] = { kind = "motd", text = L.qd_motd_item }
    if BT.Skins.Current().colorMode ~= "fixed" then items[#items + 1] = { kind = "gcolor" } end
    items[#items + 1] = { kind = "orank" }
    if type(BT.ChatRelay) == "table" and BT.HasSisterGuild() then
      items[#items + 1] = { kind = "chatrelay" }
    end
    items[#items + 1] = { kind = "glog", text = L.glog_item }
    if BT.GuildLog and BT.GuildLog.CanView and BT.GuildLog.CanView() then items[#items + 1] = { kind = "notice", option = inviteOption() } end
    items[#items + 1] = { kind = "blacklist", text = L.bl_item }
    if BT.GameCan and BT.GameCan("invite") and BT.Links.CanReview() then items[#items + 1] = { kind = "memberInvite", text = L.links_invite_member } end
    items[#items + 1] = { kind = "unlinked", text = L.links_unlinked_item }
    items[#items + 1] = { kind = "header", text = L.opt_sec_notices }
    for _,o in ipairs(noticeOptions(true)) do items[#items+1]={kind="notice",option=o} end
    if BT.Quarterdeck and BT.Quarterdeck.NoticeCount("guild")>0 then
      items[#items+1]={kind="dismiss",text=L.dismiss_notification}
    end
  elseif annSection == "bank" then
    items[#items + 1] = { kind = "bankinfo" }
    items[#items + 1] = { kind = "bankboard", text = L.bank_board_item }
    items[#items + 1] = { kind = "banklog", text = L.bank_log_item }
  else
    items[#items + 1] = { kind = "channel" }
    items[#items + 1] = { kind = "howto", text = L.off_howto_item }
  end
  return items
end

local function confirmSend(text)
  if not text or text:gsub("%s", "") == "" then BT.Print(L.off_box_empty) return end
  local linked = BT.RealOfficerSelf() and BT.HasSisterGuild()
  UI.Menu(linked and L.announce_confirm_all or L.announce_confirm, {
    { text = L.yes, onClick = function()
        if BT.Alerts.SendAnnouncement(text, false) then BT.Print(L.announce_sent) end
      end },
    { text = L.no },
  })
end

local function relayMenu()
  local relay = BT.ChatRelay
  if not relay.CanSet() then BT.Print(L.chat_relay_gm_only); return end
  local identity = BT.Identity()
  local function apply(mode, confirmed)
    if BT.Identity() == identity and relay.SetMode(mode, confirmed) then annList:Refresh() end
  end
  local items = {}
  for _, mode in ipairs(relay.modes) do
    local choice = mode
    items[#items + 1] = { text = L["chat_relay_" .. choice], onClick = function()
      if choice == "forever" then
        UI.Menu(L.chat_relay_forever_warning, {
          { text = L.chat_relay_agree, onClick = function() apply(choice, true) end },
          { text = L.cancel },
        })
      else
        apply(choice)
      end
    end }
  end
  for _,key in ipairs(relay.options or {}) do
    local option=key
    items[#items+1]={text=L["chat_option_"..option].."  "..(relay.Option(option) and L.on or L.off),onClick=function()
      if BT.Identity()~=identity then return end
      if relay.Toggle(option) then annList:Refresh(); relayMenu()
      else BT.Print(L.chat_option_policy) end
    end}
  end
  UI.Menu(L.chat_relay_menu, items)
end

local function showHowTo(owner)
  GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
  GameTooltip:SetText(L.off_howto_title, 1, 0.82, 0)
  for _, line in ipairs(L.off_howto_steps) do
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(line, 0.95, 0.9, 0.8, true)
  end
  GameTooltip:Show()
end

local function printHowTo()
  BT.Print("|cffe3d8c4" .. L.off_howto_title .. "|r")
  for _, line in ipairs(L.off_howto_steps) do BT.Print(line) end
end

-- community channel actions (same as /bt channel ...)
local function channelMenu()
  local N = BT.Network
  local items = {}
  if not N.ChannelName() then
    items[#items + 1] = { text = L.off_chan_new, onClick = function() N.NewChannel(); annList:Refresh() end }
  else
    items[#items + 1] = { text = L.off_chan_show, onClick = function() N.ShowChannel() end }
  end
  items[#items + 1] = { text = L.off_chan_join, onClick = function()
      local name, pw = (annBox:GetText() or ""):match("^%s*(%S+)%s+(%S+)%s*$")
      if not name then BT.Print(L.off_chan_join_help) return end
      if N.SetChannel(name, pw) then annBox:SetText("") end
      annList:Refresh()
    end }
  if N.ChannelName() then
    items[#items + 1] = { text = L.off_chan_clear, onClick = function()
        UI.Menu(L.off_chan_clear_q, {
          { text = L.yes, onClick = function() N.ClearChannel(); annList:Refresh() end },
          { text = L.no },
        })
      end }
  end
  items[#items + 1] = { text = L.cancel }
  UI.Menu(L.off_chan_title, items)
end

local function refreshAnnounce()
  if not annPanel or not annPanel:IsVisible() then return end
  local officer = BT.IsOfficerSelf()
  local visible = officer or (BT.CouncilObserver and BT.CouncilObserver()) or false
  annNote:SetText(visible and "" or L.announce_officers_only)
  annList.frame:SetShown(visible)
  -- the text box: the announcement, the message of the day, or "channel password"
  annBox:SetShown(officer and annSection ~= "bank")
  annTitle.labelKey = nil                -- (the section's name, not a fixed label)
  annTitle:SetText(L["qd_" .. annSection] or "")
  annTitle:SetShown(visible)
  annInfo:SetShown(officer and (annSection == "announce" or annSection == "armada"))   -- linking guilds: officers only
  annList:SetData(visible and annItems() or {}, true)
end

function S.RefreshAnnounce() refreshAnnounce() end

function S.ShowSection(section)
  annSection = section or "announce"
  if annList then annList:SetData(annItems(), false) end
  refreshAnnounce()
end

function S.BuildAnnounce()
  annPanel = CreateFrame("Frame")

  annNote = UI.Text(annPanel, BT.Font("GameFontNormal"))
  annNote:SetPoint("TOPLEFT", 8, -40)
  annNote:SetPoint("RIGHT", -8, 0)
  annNote:SetJustifyH("LEFT")

  annTitle = UI.Text(annPanel, BT.Font("GameFontNormalLarge"), "off_title")
  annTitle:SetPoint("TOPLEFT", 8, -4)
  annTitle:SetTextColor(C.accent[1], C.accent[2], C.accent[3])

  -- info button: mouse over = how to link guilds; click = same in chat
  annInfo = UI.Button(annPanel, 210, 24, nil, function() printHowTo() end)
  annInfo:SetPoint("TOPRIGHT", -4, 0)
  annInfo:SetLabel("|cffe3d8c4(i)|r  " .. L.off_howto_button)
  annInfo:HookScript("OnEnter", function(s) showHowTo(s) end)
  annInfo:HookScript("OnLeave", function() GameTooltip:Hide() end)

  annBox = UI.EditBox(annPanel, 730, 28)
  annBox:SetPoint("TOPLEFT", 0, -30)
  annBox:SetMaxLetters(180)
  UI.Placeholder(annBox, "off_box_placeholder")

  annList = UI.VList(annPanel, {
    rows = 15, rowH = 24, width = 730,
    cols = { { x = 8, w = 690 } },
  })
  annList.frame:SetPoint("TOPLEFT", 0, -64)
  annList.canSelect = function(it) return it.kind ~= "header" end   -- (the cursor skips headings)
  annList.render = function(row, it)
    local t = row.cols[1]
    if it.kind == "header" then
      t:SetText("|cffe3d8c4" .. it.text .. "|r")
      return
    elseif it.kind == "dismiss" then
      UI.DismissRow(row,it.text)
      return
    elseif it.kind == "notice" then
      t:SetText("   "..it.option.label().."  |cffe3d8c4< "..it.option.value().." >|r")
    elseif it.kind == "target" then
      t:SetText("   " .. L.announce_target .. "  |cffe3d8c4< " .. (annCommunity and L.announce_to_community or L.announce_to_guild) .. " >|r")
    elseif it.kind == "channel" then
      local name = BT.Network.ChannelName()
      t:SetText("   " .. L.off_chan_item .. "  " .. (name and ("|cff6fae8f" .. L.off_chan_on .. "|r") or ("|cffd8423f" .. L.off_chan_off .. "|r")))
    elseif it.kind == "bankinfo" then
      t:SetText("   |cffddd6cc" .. BT.Bank.Summary() .. "|r")
      return
    elseif it.kind == "gcolor" then
      local hex = BT.Network.OwnColor()
      local name = (BT.Network.OwnColorChoice() == "tabard") and L.off_gcolor_tabard
        or (hex and BT.Network.ColorName(hex)) or L.off_gcolor_none
      t:SetText("   " .. L.off_gcolor .. "  |cffe3d8c4<|r " .. (hex and ("|cff" .. hex .. name .. "|r") or name) .. " |cffe3d8c4>|r")
      return
    elseif it.kind == "chatrelay" then
      local mode = BT.ChatRelay.Mode()
      t:SetText("   " .. L.chat_relay_policy .. "  |cffe3d8c4" ..
        (mode and L["chat_relay_" .. mode] or L.company_status_policy_wait) .. "|r")
    elseif it.kind == "orank" then
      local N = BT.Network
      local max = BT.OfficerMaxRank()
      local txt = UI.RankLabel(N.RankName(0),0) .. " - " .. UI.RankLabel(N.RankName(max),max)
      if N.CanSetOfficerRank() then
        t:SetText("   " .. L.off_orank .. "  |cffe3d8c4<|r " .. txt .. " |cffe3d8c4>|r")
      else
        t:SetText("   " .. L.off_orank .. "  |cffddd6cc" .. txt .. "|r")
      end
      return
    elseif it.kind == "preset" then
      t:SetText("      " .. it.text)
      return
    else
      t:SetText("   " .. it.text)
    end
    t:SetTextColor(C.accent[1], C.accent[2], C.accent[3])
  end
  -- a view-only rank: what it can't do is grey
  local render = annList.render
  annList.render = function(row, it)
    render(row, it)
    if it.kind ~= "header" and BT.CouncilObserver and BT.CouncilObserver()
      and not (BT.ObserverSelf() and (it.kind == "unlinked" or it.kind == "memberInvite" or it.kind == "howto")) then
      row.cols[1]:SetTextColor(.5, .48, .52)
    end
  end
  local function pick(it)
    if not it then return end
    if it.kind == "memberInvite" then
      if BT.Links.CanReview() and BT.GameCan("invite") and ChatFrame_OpenChat then ChatFrame_OpenChat("/ginvite ") end
      return
    end
    if not BT.IsOfficerSelf() then
      -- a view-only rank: what the game lets it do, the rest says why
      if not (BT.ObserverSelf and BT.ObserverSelf()) then return end
      if it.kind == "unlinked" then BT.Links.OpenUnlinked() return end
      if it.kind == "howto" then printHowTo() return end
      if it.kind ~= "header" then BT.Print(L.observer_no_rank) end
      return
    end
    if it.kind == "dismiss" then BT.Quarterdeck.DismissNotice("guild"); refreshAnnounce()
    elseif it.kind == "notice" then it.option.change(); refreshAnnounce(); refreshSettings()
    elseif it.kind == "preset" then confirmSend(it.text)
    elseif it.kind == "custom" then confirmSend(annBox:GetText())
    elseif it.kind == "bstsetup" then BT.TrustSetup.Open()
    elseif it.kind == "bstrenew" then BT.TrustRenewal.Open()
    elseif it.kind == "motd" then
      local text = BT.Clip(BT.Trim(annBox:GetText() or ""), 128)
      if text == "" then
        annBox:SetText(BT.Alerts.CurrentMotd() or "")
        BT.Print(L.qd_motd_help)
        return
      end
      BT.Guild.RunCommands({ { cmd = "/gmotd " .. text } })
    elseif it.kind == "channel" then channelMenu()
    elseif it.kind == "howto" then printHowTo()
    elseif it.kind == "gcolor" then
      local items = {
        { text = L.off_gcolor_tabard, onClick = function() BT.Network.SetOwnColor("tabard"); annList:Refresh() end },
      }
      for _, p in ipairs(BT.Network.PALETTE) do
        items[#items + 1] = { text = "|cff" .. p.hex .. p.name .. "|r", onClick = function()
          BT.Network.SetOwnColor(p.hex); annList:Refresh()
        end }
      end
      UI.Menu(L.off_gcolor_menu, items)
    elseif it.kind == "chatrelay" then relayMenu()
    elseif it.kind == "orank" then
      if BT.Network.OfficerRankFixed() then BT.Print(L.off_orank_fixed) return end
      if not BT.Network.CanSetOfficerRank() then BT.Print(L.off_orank_locked) return end
      local N = BT.Network
      local items = {}
      for i = 1, N.OfficerRankCap() do
        items[#items + 1] = { text = UI.RankLabel(N.RankName(0),0) .. " - " .. UI.RankLabel(N.RankName(i),i), onClick = function()
          N.SetOfficerRank(i); annList:Refresh()
        end }
      end
      UI.Menu(L.off_orank_menu, items)
    elseif it.kind == "bankinfo" then BT.Print(L.bank_how)
    elseif it.kind == "glog" then BT.GuildLog.Open()
    elseif it.kind == "blacklist" then BT.Blacklist.Open()
    elseif it.kind == "unlinked" then BT.Links.OpenUnlinked()
    elseif it.kind == "bankboard" then BT.Bank.OpenBoard()
    elseif it.kind == "banklog" then BT.Bank.OpenLog()
    elseif it.kind == "target" then
      annCommunity = not annCommunity
      annList:Refresh()
    end
  end
  annList.onActivate = pick
  annList.onLeft = function(it)
    if not BT.IsOfficerSelf() then return end
    if it and (it.kind == "target" or it.kind == "notice") then pick(it) end
    if it and it.kind == "gcolor" then BT.Network.CycleOwnColor(-1); annList:Refresh() end
    if it and it.kind == "orank" then BT.Network.CycleOfficerRank(-1); annList:Refresh() end
  end
  annList.onRight = function(it)
    if not BT.IsOfficerSelf() then return end
    if it and (it.kind == "target" or it.kind == "notice") then pick(it) end
    if it and it.kind == "gcolor" then BT.Network.CycleOwnColor(1); annList:Refresh() end
    if it and it.kind == "orank" then BT.Network.CycleOfficerRank(1); annList:Refresh() end
  end
  annList.onClick = function(it) pick(it) end
  annList.onEnter = function(row, it)
    if it and it.kind == "howto" then showHowTo(row) end
    if it and it.kind == "gcolor" then
      GameTooltip:SetOwner(row, "ANCHOR_LEFT")
      GameTooltip:SetText(L.off_gcolor, 1, 0.82, 0)
      GameTooltip:AddLine(L.off_gcolor_tip, 0.95, 0.9, 0.8, true)
      GameTooltip:Show()
    end
    if it and it.kind == "orank" then
      GameTooltip:SetOwner(row, "ANCHOR_LEFT")
      GameTooltip:SetText(L.off_orank, 1, 0.82, 0)
      GameTooltip:AddLine(BT.Network.OfficerRankFixed() and L.off_orank_fixed or L.off_orank_tip, 0.95, 0.9, 0.8, true)
      GameTooltip:Show()
    end
    if it and it.kind == "bankinfo" then
      GameTooltip:SetOwner(row, "ANCHOR_LEFT")
      GameTooltip:SetText(L.off_sec_bank, 1, 0.82, 0)
      GameTooltip:AddLine(L.bank_how, 0.95, 0.9, 0.8, true)
      GameTooltip:Show()
    end
  end
  annList.onLeave = function() GameTooltip:Hide() end

  annPanel.OnShowTab = function()
    BT.RequestRoster()
    refreshAnnounce()
  end
  annPanel.onAction = function(a) annList:HandleAction(a) end
  annPanel.hintKey = "hint_announce"
  UI.OnRefresh(refreshAnnounce)
  return annPanel
end

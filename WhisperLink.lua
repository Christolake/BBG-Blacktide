local ADDON, BT = ...

-- ============================================================================
--  Whisper Messenger (by F0rty_tw0): a "Fleet" panel in its window - the
--  guild chat of both ships of the Fleet as one list, each line under its
--  real author and ship (its own Guild conversation shows the bridge's copies
--  under whoever wrote them, which no API of theirs lets us change).
--
--  Its public API (WhisperMessengerAPI, v1): Connect(our name) and
--  RegisterPanel(id, { title, onShow(frame), onHide, badge, onMarkAllRead }).
--  Nothing is sent, nothing of theirs is read; the lines
--  are the ones our addon already took and checked (Network.lua, fleetLog);
--  "(?)" marks the unconfirmed ones as in the chat. A player who turned
--  integrations off in Whisper Messenger gets nothing (their API refuses),
--  and Settings > Chat turns it off on our side (wmPanel).
-- ============================================================================
local W = {}
BT.WhisperLink = W
local L = BT.L

local PANEL = "blacktide_fleet"
local api, conn, frame
local unread, shown, empty = 0, false, true
local mentions,unreadScope=0,nil
local statusText, surface, refreshChatStatus
local firstInSession = {}
local HISTORY_LIMIT, HISTORY_AGE = 400, 7 * 86400
-- Search: only the lines whose author or words contain the query (no case,
-- no colours or link markup); new lines that don't match wait outside.
local query
local function plain(s)
  return ((s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""))
end
local function matches(e)
  if not query then return true end
  if not e or e.alert then return false end
  local hay = (plain(e.author) .. " " .. plain(e.full) .. " " .. plain(e.g) .. " " .. plain(e.text)):lower()
  return hay:find(query, 1, true) ~= nil
end
W.Matches = function(e, q) local old = query; query = q and q:lower() or nil; local ok = matches(e); query = old; return ok end

local function on() return BT.db and BT.db.wmPanel ~= false end
local function notify() return on() and BT.db.wmNotify == true end
local function mentionBadge() return on() and BT.db.wmMentions~=false end

local function scope()
  if BT.ChannelAccess and BT.ChannelAccess(BT.GuildName(),BT.me)~=true then return nil end
  return BT.Network.CompanyChatScope and BT.Network.CompanyChatScope()
end

local function pruneHistory(now)
  local all = BT.db.wmCompanyHistory
  for id, history in pairs(all or {}) do
    while #history.lines > 0 and (history.lines[1].at < now - HISTORY_AGE or #history.lines > HISTORY_LIMIT) do
      table.remove(history.lines, 1)
    end
    if #history.lines == 0 then all[id] = nil; firstInSession[id] = nil end
  end
end

local function saveLine(e)
  if e.preview or e.alert then return end
  if not on() or not BT.db.wmHistory or e.unverified or not e.scope or e.scope ~= scope() then return end
  pruneHistory(e.at)
  local all = BT.db.wmCompanyHistory or {}
  BT.db.wmCompanyHistory = all
  local history = all[e.scope] or { lines = {}, next = 1, read = 0 }
  all[e.scope] = history
  firstInSession[e.scope] = firstInSession[e.scope] or history.next
  local id = history.next
  history.next = id + 1
  local lines = history.lines
  lines[#lines + 1] = { id = id, at = e.at, g = e.g, author = e.author, class = e.class, text = e.text, via = e.via, full = e.full, race = e.race, sex = e.sex }
  if #lines > HISTORY_LIMIT then table.remove(lines, 1) end
  if shown then history.read = id end
end

-- The original author and item links stay intact. Rank is presentation only.
local function lineText(e,body)
  local cfg = BT.GuildCfgByName and BT.GuildCfgByName(e.g)
  -- the guild's real name (chatTag is only for the bridge's lines in guild chat)
  local tag = e.g or (cfg and cfg.displayName) or "?"
  local color = (BT.Network.AllyColor and BT.Network.AllyColor(e.g)) or "ffd100"
  local name = BT.Network.ChatAuthor and BT.Network.ChatAuthor(e.author,e.class,e.full,e.unverified,true,e.race,e.sex)
    or (e.author or "?")
  local tint, highlight, personal, kit
  local badge = ""
  if not e.unverified and type(BT.Mentions)=="table" then
    body,personal=BT.Mentions.Render(body,e.author)
  end
  if not e.unverified and BT.Fleet and BT.Fleet.ChatRank then
    local rank,index = BT.Fleet.ChatRank(e.g,e.author)
    tint,highlight,kit = BT.UI.RankColor(rank,index,cfg and cfg.key)
    -- the author's rank icon, right after the name (only here, in Whisper Messenger)
    local icon = BT.UI.RankInline and BT.UI.RankInline(rank,index,e.g) or ""
    if icon ~= "" then badge = " " .. icon end
  end
  local shade = personal and "b89a62" or (highlight and tint)
  if kit and kit.text then tint=kit.text end
  if tint then
    body = "|cff"..tint..body:gsub("|r", "|r|cff"..tint).."|r"
  end
  local when = date and date("%H:%M", e.at or 0) or ""
  local prefix=BT.Network.RulesetPrefix and BT.Network.RulesetPrefix(e.g) or ""
  return "|cff978f9a" .. when .. "|r " .. prefix .. "|cff" .. color .. "[" .. tostring(tag) .. "]|r " .. name .. badge ..
    (e.via and BT.Network.RelayMarker(e.via) or "") ..
    (e.unverified and " |cffb89a62(?)|r" or "") .. ": " .. body, shade, not personal and kit or nil
end

-- Fade away from the speaker's edge without inserting markup into links.
local function shadeColor(hex,alpha)
  return CreateColor(tonumber(hex:sub(1,2),16)/255,tonumber(hex:sub(3,4),16)/255,tonumber(hex:sub(5,6),16)/255,alpha)
end

local function shadeLine(f,row)
  local tex,kit=f.wmShade,row.kit
  local fx=f.rankEffects
  if fx.active then fx.active(8); fx.active=nil end
  if fx.tail then fx.tail:Hide() end
  tex:Hide()
  if not row.shade or not CreateColor or not tex.SetGradient then return end
  local edge,clear=shadeColor(row.shade,.16),shadeColor(row.shade,0)
  tex:ClearAllPoints()
  tex:SetColorTexture(1,1,1,1)
  if kit and kit.gradient then
    local side=row.mine and "RIGHT" or "LEFT"
    local middle=shadeColor(kit.gradient,.115)
    clear=shadeColor(kit.gradient,0)
    fx.tail=fx.tail or f:CreateTexture(nil,"BACKGROUND")
    local tail=fx.tail
    tail:ClearAllPoints()
    tail:SetColorTexture(1,1,1,1)
    tex:SetPoint("TOP"..side,f,"TOP"..side)
    tex:SetPoint("BOTTOM"..side,f,"BOTTOM"..side)
    tex:SetWidth(f:GetWidth()*.46)
    local other=row.mine and "LEFT" or "RIGHT"
    tail:SetPoint("TOP"..side,tex,"TOP"..other)
    tail:SetPoint("BOTTOM"..other,f,"BOTTOM"..other)
    if not pcall(tail.SetGradient,tail,"HORIZONTAL",row.mine and clear or middle,row.mine and middle or clear) then return end
    tail:Show()
    clear=middle
  else
    tex:SetAllPoints(f)
  end
  if not pcall(tex.SetGradient,tex,"HORIZONTAL",row.mine and clear or edge,row.mine and edge or clear) then
    if fx.tail then fx.tail:Hide() end
    return
  end
  tex:Show()
  if kit and kit.shine then
    fx[kit.id]=fx[kit.id] or BT.UI.RankReflection(f,kit.shine,nil,1)
    fx.active=fx[kit.id]
  end
end

local viewport, content, bar, stamp, jump, measure, font
local rows, pool = {}, {}
local offset, limit, syncing = 0, 0, false
local stick, captured = 0, false
local padR, driver, bound, returnToLatest

-- Rounded ends drawn with short horizontal strips, independent of UI scale.
local function pill(kind, label, r,g,b)
  local f = CreateFrame(kind, nil, surface)
  local text = f:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlight"))
  text:SetPoint("CENTER")
  f.label = text
  local function strip(top, bottom, inset)
    local t = f:CreateTexture(nil, "BACKGROUND")
    t:SetPoint("TOPLEFT", inset, -top)
    t:SetPoint("BOTTOMRIGHT", -inset, bottom)
    t:SetColorTexture(r,g,b,1)
  end
  strip(12,12,0)
  for i=0,11 do
    local inset = 12 - math.sqrt(144 - (11.5-i)^2)
    strip(i,25-i,inset)
    strip(25-i,i,inset)
  end
  text:SetText(label)
  f:SetSize(math.max(96,(text:GetStringWidth() or 0)+32),26)
  return f
end

local function updateDate()
  if not date then return end
  local at
  for _,row in ipairs(rows) do
    if row.bottom > offset and row.at then at = row.at; break end
  end
  if not at then stamp:Hide(); return end
  local day = date("%x",at)
  stamp.label:SetText(day == date("%x",BT.Now()) and L.wm_today or day)
  stamp:SetWidth(math.max(96,(stamp.label:GetStringWidth() or 0)+30))
  stamp:Show()
end

-- Override only Y while browsing history. Combat releases the binding even
-- if the host panel disappears before the next update.
local function bindJump(enable)
  if not SetOverrideBindingClick or not RegisterStateDriver or not ClearOverrideBindings then return end
  if InCombatLockdown and InCombatLockdown() then enable = false end
  if enable == bound then return end
  if enable then
    if not driver then
      driver = CreateFrame("Frame","BlacktideMessengerDriver",UIParent,"SecureHandlerStateTemplate")
      driver:SetAttribute("_onstate-btcombat",[[if newstate == "c" then self:ClearBindings() end]])
      RegisterStateDriver(driver,"btcombat","[combat] c; n")
      local button = CreateFrame("Button","BlacktideMessengerLatest",UIParent)
      button:RegisterForClicks("AnyUp")
      button:SetScript("OnClick",function()
        if shown and captured and bound and jump:IsShown() then returnToLatest() end
      end)
    end
    enable = pcall(SetOverrideBindingClick,driver,true,"PAD4","BlacktideMessengerLatest")
  elseif driver and not (InCombatLockdown and InCombatLockdown()) then
    ClearOverrideBindings(driver)
  end
  bound = enable
  local icon = bound and BT.UI.PadIcon and BT.UI.PadIcon("PAD4",20,"Y")
  jump.label:SetText(icon and (icon.." "..L.wm_present) or L.wm_present)
  jump:SetWidth(math.max(96,(jump.label:GetStringWidth() or 0)+32))
end

-- Keep one animation clock for the panel. Only visible rows participate.
local visibleEffects={}
local function scroll(y)
  offset = math.max(0,math.min(limit,y))
  viewport:SetVerticalScroll(offset)
  for i=#visibleEffects,1,-1 do
    local fx=visibleEffects[i].rankEffects
    if fx.active then fx.active(8) end
    visibleEffects[i]=nil
  end
  local bottom=offset+(viewport:GetHeight() or 1)
  local lo,hi=1,#rows
  while lo<=hi do
    local mid=math.floor((lo+hi)/2)
    if rows[mid].bottom<=offset then lo=mid+1 else hi=mid-1 end
  end
  for i=lo,#rows do
    local row=rows[i]
    if row.top>=bottom then break end
    if pool[i].rankEffects.active then
      visibleEffects[#visibleEffects+1]=pool[i]
    end
  end
  syncing = true
  bar:SetValue(offset)
  syncing = false
  if offset < limit-1 then jump:Show() else jump:Hide() end
  bindJump(captured and offset < limit-1)
  updateDate()
end

returnToLatest = function()
  stick = 0
  scroll(limit)
end

local function capture(enable)
  if not viewport.EnableGamePadStick or captured == enable then return end
  if enable and InCombatLockdown and InCombatLockdown() then return end
  stick = 0
  if pcall(viewport.EnableGamePadStick,viewport,enable) then captured = enable end
  local atlas = captured and BT.UI.StickAtlas and BT.UI.StickAtlas()
  if atlas then padR:SetAtlas(atlas); padR:Show() else padR:Hide() end
  bindJump(captured and offset < limit-1)
end

local function updateCapture()
  local gp = BT.GamePad
  capture(shown and on() and limit>0 and type(gp)=="table" and gp.UIActive and gp.UIActive()
    and not (InCombatLockdown and InCombatLockdown())
    and not (gp.Top and gp.Top()) and true or false)
end

local function newLine()
  local f = CreateFrame("ScrollingMessageFrame",nil,content)
  f.wmShade = f:CreateTexture(nil,"BACKGROUND")
  f.rankEffects={}
  f:SetFontObject(font)
  f:SetFading(false)
  f:SetMaxLines(1)
  f:SetHyperlinksEnabled(true)
  f:SetScript("OnHyperlinkClick", function(_,link,text,button)
    if SetItemRef then pcall(SetItemRef,link,text,button) end
  end)
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel",function(_,delta) scroll(offset-delta*72) end)
  return f
end

-- Keep the first visible message in place across wrapping changes and
-- arrivals, even when an older row falls out of the bounded history.
local function readerPosition()
  if offset >= limit-1 then return true end
  for _,row in ipairs(rows) do
    if row.bottom > offset then return false,row,offset-row.top end
  end
  return false
end

local function layout(follow, anchor, inset)
  local width = math.max(1,viewport:GetWidth() or 1)
  local height = math.max(1,viewport:GetHeight() or 1)
  content:SetWidth(width)
  local y = 0
  for i,row in ipairs(rows) do
    local f = pool[i] or newLine()
    pool[i] = f
    local w = row.heading and width or math.max(1,math.floor(width*.88))
    if row.width ~= w then
      measure:SetWidth(w)
      measure:SetText(row.text)
      row.height = math.max(20,math.ceil(measure:GetStringHeight() or 0)+3)
      row.width = w
    end
    if row.dirty or row ~= f.entry or row.top ~= y or f:GetWidth() ~= w then
      local side = row.mine and "TOPRIGHT" or "TOPLEFT"
      f:ClearAllPoints()
      f:SetPoint(side,content,side,0,-y)
      f:SetSize(w,row.height)
      f:SetJustifyH(row.heading and "CENTER" or row.mine and "RIGHT" or "LEFT")
      if row.dirty or row ~= f.entry or f.rankEffects.width~=w then
        shadeLine(f,row)
        f.rankEffects.width=w
      end
      if row.dirty or row ~= f.entry then
        f:Clear()
        f:AddMessage(row.text)
        f.entry = row
        row.dirty = nil
      end
      f:Show()
    end
    if row == anchor then offset = y+math.min(inset,row.height-1) end
    row.top, row.bottom = y, y+row.height+5
    y = row.bottom
  end
  for i=#rows+1,#pool do
    local f=pool[i]
    if f.entry then f:Clear(); f.entry=nil; f:Hide() end
  end
  content:SetHeight(math.max(height,y))
  limit = math.max(0,y-height)
  syncing = true
  bar:SetMinMaxValues(0,math.max(1,limit))
  syncing = false
  if limit>0 then bar:Show() else bar:Hide() end
  scroll(follow and limit or offset)
  updateCapture()
end

local function append(e, heading)
  local mine = e and not e.alert and not e.unverified and BT.IsMe and BT.IsMe(e.author)
    and BT.SameGuild(e.g,BT.GuildName())
  local text, shade, missing, kit = heading, nil, false
  if e and e.alert then
    text=e.text
  elseif e then
    local body=e.text or ""
    if body:find("|Hitem:",1,true) or body:find("|Hquest:",1,true) then body,missing=BT.Security.RefreshChatItems(body,true) end
    text,shade,kit = lineText(e,body)
  end
  rows[#rows+1] = { text=text, shade=shade, kit=kit, at=e and e.at, mine=mine, heading=heading, pending=missing and e }
  if #rows > HISTORY_LIMIT+3 then table.remove(rows,1) end
end

-- Rebuild from the sanitized body, never from the rank-colored display line.
-- Coalesce item events and retain the reader's anchor across new line wraps.
local refreshScheduled=false
local function itemLoaded(event,id)
  if not shown or refreshScheduled or not id then return end
  local needle=event=="QUEST_DATA_LOAD_RESULT" and "|Hquest:"..tostring(id).."[:|]" or "|Hitem:"..tostring(id).."|h"
  for _,line in ipairs(rows) do
    if line.pending and line.text:find(needle) then
      refreshScheduled=true
      BT.After(.05,function()
        refreshScheduled=false
        if not shown then return end
        local changed=false
        for _,row in ipairs(rows) do
          local e=row.pending
          if e then
            local body,missing=BT.Security.RefreshChatItems(e.text)
            local text,shade,kit=lineText(e,body)
            if text~=row.text then
              row.text,row.shade,row.kit,row.width,row.dirty=text,shade,kit,nil,true
              changed=true
            end
            if not missing then row.pending=nil end
          end
        end
        if changed then layout(readerPosition()) end
      end)
      return
    end
  end
end
BT.On("GET_ITEM_INFO_RECEIVED",itemLoaded)
BT.On("ITEM_DATA_LOAD_RESULT",itemLoaded)
BT.On("QUEST_DATA_LOAD_RESULT",itemLoaded)

local function build(parent)
  frame = parent
  local C = BT.UI.colors
  surface = CreateFrame("Frame", nil, parent)
  surface:SetAllPoints(parent)
  local bg = surface:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(unpack(C.bg))
  local title = surface:CreateFontString(nil, "OVERLAY", BT.Font("GameFontNormalLarge"))
  title:SetPoint("TOPLEFT", 16, -14)
  title:SetText(L.wm_fleet_title)
  title:SetTextColor(unpack(C.accent))
  statusText = surface:CreateFontString(nil, "OVERLAY", BT.Font("GameFontHighlightSmall"))
  statusText:SetPoint("TOPRIGHT", -16, -17)
  statusText:SetTextColor(unpack(C.dim))
  local search = BT.UI.EditBox and BT.UI.EditBox(surface, 200, 24)
  if search then
    search:SetPoint("RIGHT", statusText, "LEFT", -14, 0)
    search:SetMaxLetters(40)
    if BT.UI.Placeholder then BT.UI.Placeholder(search, "wm_search") end
    search:SetScript("OnTextChanged", function(self)
      local q = BT.Trim and BT.Trim(self:GetText() or "") or (self:GetText() or "")
      q = q ~= "" and q:lower() or nil
      if q ~= query then query = q; W.Refresh() end
    end)
    search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    W.search = search
  end
  local rule = surface:CreateTexture(nil, "ARTWORK")
  rule:SetPoint("TOPLEFT", 16, -44)
  rule:SetPoint("TOPRIGHT", -16, -44)
  rule:SetHeight(2)
  rule:SetColorTexture(unpack(C.tabOnBorder))
  local chatStatus
  chatStatus, refreshChatStatus = BT.Quarterdeck.BuildChatStatus(surface)
  chatStatus:ClearAllPoints()
  chatStatus:SetPoint("TOPLEFT", 6, -47)
  chatStatus:SetPoint("TOPRIGHT", -6, -47)
  stamp = pill("Frame",L.wm_today,.19,.17,.21)
  stamp:SetPoint("TOP",chatStatus,"BOTTOM",0,-5)
  jump = pill("Button",L.wm_present,.48,.09,.12)
  jump:SetPoint("BOTTOM",0,44)
  jump:SetScript("OnClick",returnToLatest)
  jump:SetScript("OnEnter",function() jump.label:SetTextColor(unpack(C.accent)) end)
  jump:SetScript("OnLeave",function() jump.label:SetTextColor(1,1,1) end)

  viewport = CreateFrame("ScrollFrame",nil,surface)
  viewport:SetPoint("TOPLEFT",chatStatus,"BOTTOMLEFT",10,-36)
  viewport:SetPoint("BOTTOMRIGHT",-32,76)
  -- write here: the line goes to my guild chat, and the bridge carries it to
  -- the other guild like anything typed there (Network.lua)
  local input = BT.UI.EditBox and BT.UI.EditBox(surface, 10, 28)
  if input then
  input:SetPoint("BOTTOMLEFT",16,10)
  input:SetPoint("BOTTOMRIGHT",-16,10)
  input:SetMaxLetters(255)
  if BT.UI.Placeholder then BT.UI.Placeholder(input,"wm_write") end
  input:SetScript("OnEnterPressed",function(self)
    local text = self:GetText() or ""
    if W.Send(text) then self:SetText("") end
    self:ClearFocus()
  end)
  W.input = input
  end
  content = CreateFrame("Frame",nil,viewport)
  content:SetSize(1,1)
  viewport:SetScrollChild(content)
  font = _G[BT.Font("GameFontHighlightLarge")] or GameFontHighlightLarge or ChatFontNormal or GameFontHighlight
  measure = content:CreateFontString(nil,"ARTWORK")
  measure:SetFontObject(font)
  measure:SetWordWrap(true)
  if measure.SetNonSpaceWrap then measure:SetNonSpaceWrap(true) end
  measure:Hide()

  bar = CreateFrame("Slider",nil,surface)
  bar:SetOrientation("VERTICAL")
  bar:SetWidth(16)
  bar:SetPoint("TOPRIGHT",viewport,"TOPRIGHT",22,0)
  bar:SetPoint("BOTTOMRIGHT",viewport,"BOTTOMRIGHT",22,0)
  local track = bar:CreateTexture(nil,"BACKGROUND")
  track:SetPoint("TOP",0,0)
  track:SetPoint("BOTTOM",0,0)
  track:SetWidth(4)
  track:SetColorTexture(.22,.20,.24,1)
  local thumb = bar:CreateTexture(nil,"ARTWORK")
  thumb:SetSize(8,32)
  thumb:SetColorTexture(unpack(C.accent))
  bar:SetThumbTexture(thumb)
  padR = bar:CreateTexture(nil,"OVERLAY")
  padR:SetSize(26,26)
  padR:SetPoint("CENTER",thumb,"CENTER")
  padR:Hide()
  bar:SetScript("OnValueChanged",function(_,v) if not syncing then scroll(v) end end)
  viewport:EnableMouseWheel(true)
  viewport:SetScript("OnMouseWheel",function(_,delta) scroll(offset-delta*72) end)
  viewport:SetScript("OnSizeChanged",function() layout(readerPosition()) end)
  viewport:SetScript("OnGamePadStick",function(_,axis,x,y)
    if not captured or (axis~="Right" and axis~="Camera") then return true end
    stick = tonumber(y) or 0
    return false
  end)
  if viewport.EnableGamePadStick then viewport:EnableGamePadStick(false) end
  viewport:SetScript("OnHide",function() capture(false) end)
  local elapsed, clock, shineTime = 0, 0, 0
  viewport:SetScript("OnUpdate",function(_,dt)
    if not shown then return end
    elapsed,clock = elapsed+dt,clock+dt
    shineTime=(shineTime+dt)%8
    for i,f in ipairs(visibleEffects) do
      local effect=f.rankEffects.active
      if effect then effect((shineTime+(i-1)*1.37)%8,f.entry.mine) end
    end
    if elapsed>=.2 then updateCapture(); elapsed=0 end
    if clock>=30 then updateDate(); clock=0 end
    if captured and math.abs(stick)>.15 then
      local tilt = math.min(1,(math.abs(stick)-.15)/.85)
      local speed = 100+850*tilt+1600*tilt*tilt
      scroll(offset+(stick>0 and -1 or 1)*speed*math.min(dt,.1))
    end
  end)
end

local function fill()
  if not viewport then return end
  refreshChatStatus()
  rows = {}
  statusText:SetText(not on() and L.off or (notify() and L.wm_notify_on or mentionBadge() and L.wm_mentions_only or L.wm_quiet))
  empty = true
  if not on() or not BT.HasSisterGuild() then layout(true); return end
  local results
  if query then append(nil, ""); results = rows[#rows] end
  local found = 0
  local id = scope()
  if not id then layout(true); return end
  local history
  if BT.db.wmHistory and id then
    pruneHistory(BT.Now())
    history = BT.db.wmCompanyHistory and BT.db.wmCompanyHistory[id]
  end
  if history then
    local first = firstInSession[id] or history.next
    local heading, unreadHeading
    for _, e in ipairs(history.lines) do
      if e.id < first and (BT.SameGuild(e.g, BT.GuildName()) or BT.IsSisterGuild(e.g)) and matches(e) then
        found = found + 1
        if not heading then append(nil,"|cff978f9a" .. L.wm_history_saved .. "|r"); heading = true end
        if e.id > history.read and not unreadHeading then
          append(nil,"|cff978f9a" .. L.wm_history_unread .. "|r")
          unreadHeading = true
        end
        append(e)
        empty = false
      end
    end
    if not empty and not query then append(nil,"|cff978f9a" .. L.wm_history_current .. "|r") end
    history.read = history.next - 1
  end
  for _, e in ipairs(BT.Network.fleetLog or {}) do
    if e.scope == id and (not e.alert or e.g==BT.GuildName()) and matches(e) then append(e); empty = false; found = found + 1 end
  end
  if results then
    results.text = "|cffb89a62" .. (found > 0 and BT.Lf("wm_search_found", found, query) or BT.Lf("wm_search_none", query)) .. "|r"
  elseif empty then append(nil,"|cff978f9a" .. L.wm_fleet_empty .. "|r") end
  layout(true)
end

function W.Refresh() if shown then fill() end end

local function refreshBadge()
  if conn and conn.RefreshPanelBadge then pcall(conn.RefreshPanelBadge, PANEL) end
end

local function badge()
  if unreadScope~=scope() then return 0 end
  if mentionBadge() and mentions>0 then return mentions end
  return notify() and unread or 0
end

local function markRead()
  local changed=unread>0 or mentions>0
  unread,mentions,unreadScope=0,0,nil
  if changed then refreshBadge() end
end

-- a new line of the Fleet's chat
local function onLine(e)
  saveLine(e)
  if not conn or not on() or not e.scope or e.scope~=scope() then return end
  if shown and viewport then
    if query and not matches(e) then return end
    if empty then rows = {}; empty = false end
    local follow, anchor, inset = readerPosition()
    append(e)
    layout(follow,anchor,inset)
  else
    if unreadScope~=e.scope then unread,mentions,unreadScope=0,0,e.scope end
    local before=badge()
    if notify() then unread=1 end
    if mentionBadge() and not e.alert and not e.unverified and type(BT.Mentions)=="table" then
      local _,_,hit=BT.Mentions.Render(e.text,e.author)
      if hit then mentions=mentions+1 end
    end
    if badge()~=before then refreshBadge() end
  end
end

-- Already formatted by Alerts. Keep these in session order without assigning
-- a player, matching mentions, or persisting the line as Company chat.
function W.Alert(text)
  if not on() or not text or text=="" then return end
  local id,guild=scope(),BT.GuildName()
  if not id or not guild then return end
  local log=BT.Network.fleetLog
  local entry={alert=true,text=text,g=guild,scope=id,at=BT.Now()}
  log[#log+1]=entry
  if #log>HISTORY_LIMIT then table.remove(log,1) end
  onLine(entry)
end

-- Send a line from the panel's box to my guild chat. Plain text and links only.
function W.Send(text)
  if type(text) ~= "string" then return false end
  text = text:gsub("[\r\n]", " "):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" or not BT.InGuild() then return false end
  if text:sub(1,1) == "/" then BT.Print(L.wm_write_command); return false end
  SendChatMessage(text, "GUILD")
  return true
end

-- Shift-click on an item while the box has the cursor puts its link there.
if hooksecurefunc and rawget(_G, "ChatEdit_InsertLink") then
  hooksecurefunc("ChatEdit_InsertLink", function(link)
    local box = W.input
    if box and link and box:HasFocus() then box:Insert(link) end
  end)
end

function W.UpdateHistory()
  if not BT.db.wmHistory then
    BT.db.wmCompanyHistory = nil
    firstInSession = {}
  end
  if shown then fill() end
end

function W.Setup()
  if BT.db and BT.db.wmHistory then pruneHistory(BT.Now()) end
  if conn then
    local previous=math.max(unread,mentions)
    if not notify() then unread=0 end
    if not mentionBadge() then mentions=0 end
    if previous~=badge() then refreshBadge() end
    if shown then fill() end
    return
  end
  if not on() or not BT.HasSisterGuild() then return end
  api = rawget(_G, "WhisperMessengerAPI")
  if type(api) ~= "table" then return end
  local ok, c = pcall(function() return api.Connect and api.Connect("Blacktide") or api end)
  if not ok or type(c) ~= "table" or type(c.RegisterPanel) ~= "function" then return end
  local okReg, done = pcall(c.RegisterPanel, PANEL, {
    title = L.wm_fleet_title,
    onShow = function(f)
      if not viewport then build(f)
      elseif frame ~= f then frame = f; surface:SetParent(f); surface:ClearAllPoints(); surface:SetAllPoints(f) end
      shown = true
      markRead()
      fill()
    end,
    onHide = function() shown = false; capture(false) end,
    badge = badge,
    onMarkAllRead = markRead,
  })
  if okReg and done then
    conn = c
  end
end

function W.AccessChanged()
  if unreadScope~=scope() then markRead() end
  W.Refresh()
end
BT.Network.OnFleetLog(onLine)
BT.On("PLAYER_LOGIN", function() BT.After(6, W.Setup) end)
BT.On("PLAYER_GUILD_UPDATE", function()
  if unreadScope~=scope() then markRead() end
  if shown then fill() end
  BT.After(5, W.Setup)
end)

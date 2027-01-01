local ADDON,BT=...
local R,UI,L=BT.RaidPoints,BT.UI,BT.L
local win, destination, reader
local function readCopy()
  if BT.RealOfficerSelf() or not BT.ExperimentalVisible("spoils") then return end
  if not reader then
    reader=UI.Window(ADDON.."RaidPointsReader",660,350,"raid_read_copy")
    local note=UI.Text(reader.content,BT.Font("GameFontHighlight"),"raid_read_note")
    note:SetPoint("TOPLEFT",0,0);note:SetWidth(600)
    local input,area=UI.ScrollEditBox(reader.content,600,110)
    area:SetPoint("TOPLEFT",0,-50)
    input:SetMaxLetters((R.MaxBytes+514)*2+10)
    UI.Placeholder(input,"raid_points_paste")
    local function check()
      if R.ReadCopy(input:GetText()) then reader:Hide()
      else BT.Print(L.raid_points_rejected) end
    end
    local button=UI.Button(reader.content,220,26,"raid_read_copy",check)
    button:SetPoint("TOPLEFT",0,-172)
    reader.ctx.onAction=function(action)
      if action=="BACK" then reader:Hide()
      elseif action=="ACCEPT" then check()
      elseif action=="ALT2" then input:SetFocus() end
    end
    reader.hintFn=function() return L.raid_read_hint end
    reader:HookScript("OnHide",function() input:ClearFocus();input:SetText("") end)
    reader:SetScript("OnUpdate",function()
      if BT.RealOfficerSelf() or not BT.ExperimentalVisible("spoils") then reader:Hide() end
    end)
  end
  reader:Show()
end
-- Read-only projections of Guilds of WoW. Never load its private files or run
-- roster syncing, invites, officer-note edits, or wishlist mutation helpers.
local function plain(v)
  if (issecretvalue and issecretvalue(v)) or type(v)~="string" then return "" end
  return (v:gsub("[|%c]"," "))
end
local function itemName(id)
  local get=C_Item and C_Item.GetItemInfo or GetItemInfo
  local name=get and get(id)
  return name or ("#"..id)
end

-- a wished item as the list shows it: its icon and name in its quality's
-- colour, where it goes (slot, armour), and the tag GoW gave it (BiS ...)
local TAG_COLOR = { BIS = "6fae8f", NEED = "ff8000", GREED = "b89a62", MINOR = "6f9bd8", TRANSMOG = "ddd6cc", OFFSPEC = "978f9a" }
local function wishRow(id, item)
  local get = C_Item and C_Item.GetItemInfo or GetItemInfo
  local name, _, quality, _, _, _, subType, _, equipLoc, icon = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
  if get then name, _, quality, _, _, _, subType, _, equipLoc, icon = get(id) end
  local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] and ITEM_QUALITY_COLORS[quality].hex
  icon = icon or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
  local main = (icon and ("|T" .. icon .. ":18:18|t  ") or "") .. (color or "") .. (name or ("#" .. id)) .. (color and "|r" or "")
  local slot = equipLoc and equipLoc ~= "" and _G[equipLoc] or nil
  local where = slot and (subType and subType ~= "" and subType ~= MISCELLANEOUS and (slot .. "  ·  " .. subType) or slot) or nil
  local boss = plain(item.sourceBossName)
  local tag = type(item.tag) == "string" and item.tag:upper() or ""
  local label = TAG_COLOR[tag] and ("|cff" .. TAG_COLOR[tag] .. (L["gow_tag_" .. tag] or tag) .. "|r") or plain(item.tag)
  local raid = plain(item.sourceInstanceName)
  return { main = main, crew = where or "—", col4 = boss ~= "" and boss or "—", col5 = raid ~= "" and raid or "—",
    balance = label, item = id }
end

-- A teammate's wishlist: from my own Guilds of WoW (the guild's wishlists it
-- exported: tags, bosses), else what that member shared (GoWShare: the items).
function R.MemberWishlist(name)
  local rows, seen = {}, {}
  local same = BT.GoWShare and BT.GoWShare.SameCharacter
  local function isThem(n)
    if not same then return plain(n):lower() == name:lower() end
    local ok, r = pcall(same, plain(n), name)
    return ok and r == true
  end
  local function include(item)
    local id = tonumber(item.itemId)
    if not id or id <= 0 or id > 99999999 or id % 1 ~= 0 or item.isObtained or seen[id] then return end
    seen[id] = true
    rows[#rows + 1] = wishRow(id, item)
  end
  local gow = rawget(_G, "GuildsOfWow")
  local data = gow and gow.Wishlists and gow.Wishlists.state and gow.Wishlists.state.guildWishlistData
  if type(data) == "table" and data.guild == BT.GuildName() then
    for _, entry in ipairs(data.wishlists or {}) do
      if type(entry) == "table" and isThem(entry.name) then
        for _, item in ipairs(entry.wishlist or {}) do if type(item) == "table" then include(item) end end
      end
    end
  end
  if #rows == 0 then
    local items = BT.GoWShare and BT.GoWShare.Wishes(name)
    for _, id in ipairs(items or {}) do include({ itemId = id }) end
  end
  return rows
end

-- ---------------------------------------------------------------------------
--  Teams as cards: two columns, up to six (more: the list). Each card: crest,
--  name in the team's colour, Iron Lord, second, members, and "your team".
-- ---------------------------------------------------------------------------
R.cards, R.cardSel = {}, 1
function R.HideTeamCards()
  for _, c in ipairs(R.cards) do c:Hide() end
  R.cardsShown = 0
end
function R.ShowTeamCards(host, rows, onClick)
  local Teams = BT.RaidTeams
  local W, H, GAP = math.floor((host.width - 12) / 2), 98, 10
  R.HideTeamCards()
  for i, r in ipairs(rows) do
    if i > 6 then break end
    local c = R.cards[i]
    if not c then
      c = CreateFrame("Button", nil, host.content)
      c:SetSize(W, H)
      local bg = c:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(unpack(UI.colors.field))
      c.edge = c:CreateTexture(nil, "BORDER"); c.edge:SetPoint("TOPLEFT"); c.edge:SetPoint("BOTTOMLEFT"); c.edge:SetWidth(5)
      local line = c:CreateTexture(nil, "BORDER"); line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT"); line:SetHeight(1)
      line:SetColorTexture(.61, .42, .24, .6)
      c.crest = Teams.Crest(c, 48); c.crest:SetPoint("LEFT", 14, 0)
      local function text(font, top)
        local fs = UI.Text(c, BT.Font(font))
        fs:SetPoint("TOPLEFT", 74, -top); fs:SetWidth(W - 82); fs:SetJustifyH("LEFT"); fs:SetWordWrap(false)
        return fs
      end
      c.name = text("GameFontNormalLarge", 10)
      c.l1 = text("GameFontHighlightSmall", 38)
      c.l2 = text("GameFontHighlightSmall", 54)
      c.l3 = text("GameFontHighlightSmall", 74)
      UI.AddFocus(c, 2)
      c:SetScript("OnEnter", function(s) s:SetFocused(true) end)
      c:SetScript("OnLeave", function(s) s:SetFocused(R.padCards and R.cardSel == s.index) end)
      R.cards[i] = c
    end
    c.index = i
    local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", host.content, "TOPLEFT", host.x + col * (W + 12), -(145 + row * (H + GAP)))
    local info = Teams.Info(r.team, r.leaders) or {}
    local color = info.outline or info.color or { .7, .2, .2 }
    c.edge:SetColorTexture(color[1], color[2], color[3], 1)
    c.crest:SetTeam(r.team, info.leader)
    c.name:SetText(Teams.Hex(r.team) .. r.team .. "|r")
    c.l1:SetText(info.leader and (L.team_leader .. "  " .. BT.PlayerTag(info.leader, { noLevel = true })
      .. (info.pending and ("  |cff978f9a" .. L.team_leader_pending .. "|r") or "")) or ("|cff978f9a" .. L.team_noLeader .. "|r"))
    c.l2:SetText(info.second and (L.team_second .. "  " .. BT.PlayerTag(info.second, { noLevel = true })) or "")
    c.l3:SetText(r.balance .. (r.mine and ("   ·   |cff6fae8f" .. L.team_yours .. "|r") or ""))
    c:SetScript("OnClick", function() R.cardSel = i; onClick(r) end)
    c:SetFocused(R.padCards and R.cardSel == i)
    c:Show()
    R.cardsShown = i
  end
  if R.cardSel > R.cardsShown then R.cardSel = math.max(1, R.cardsShown) end
end
-- the controller on the cards: up / down / right move, A opens
function R.TeamCardNav(action)
  local n = R.cardsShown or 0
  if n == 0 then return false end
  if action == "UP" or action == "DOWN" or action == "RIGHT" then
    R.padCards = true
    R.cardSel = (R.cardSel - 1 + (action == "UP" and -1 or 1)) % n + 1
    for i = 1, n do R.cards[i]:SetFocused(i == R.cardSel) end
    return true
  elseif action == "ACCEPT" and R.padCards then
    R.cards[R.cardSel]:Click()
    return true
  end
  return false
end

local function personalWishlist()
  local gow=rawget(_G,"GuildsOfWow")
  local w=gow and gow.Wishlists
  local state=w and w.state
  local rows={}
  local me=plain(BT.me):lower()
  if not state or me=="" then return rows end
  local realm=plain(GetNormalizedRealmName and GetNormalizedRealmName()):lower()
  -- On Forever GoW exports the ruleset ("RPPvP"), not the in-game realm, and
  -- matches by name alone there; do the same.
  local helper=type(gow.Helper)=="table" and gow.Helper
  local okR,rulesets=pcall(function() return helper and helper.IsRulesetsEnabled and helper:IsRulesetsEnabled() end)
  local function sameRealm(r) return (okR and rulesets==true) or plain(r):lower()==realm end
  -- Forever names have a surname: GoW says "Lakhae Sunblight" for Lakhae.
  local function sameName(n)
    local share=BT.GoWShare
    if type(share)=="table" and type(share.SameCharacter)=="function" then
      local ok,same=pcall(share.SameCharacter,plain(n),BT.me)
      if ok then return same==true end
    end
    return plain(n):lower()==me
  end
  local seen={}
  local function include(item)
    local id=tonumber(item.itemId)
    if not id or id<=0 or id>99999999 or id%1~=0 or item.isObtained or seen[id] then return end
    seen[id]=true
    rows[#rows+1]=wishRow(id,item)
  end
  for _,item in ipairs(state.allItems or {}) do
    if sameName(item.characterName) and sameRealm(item.characterRealmNormalized) then include(item) end
  end
  local data=state.guildWishlistData
  if data and data.guild==BT.GuildName() and sameRealm(data.guildRealmNormalized)
    and data.guildRegionId==GetCurrentRegion() then
    for _,entry in ipairs(data.wishlists or {}) do
      if sameName(entry.name) and sameRealm(entry.realmNameNormalized) then
        for _,item in ipairs(entry.wishlist or {}) do include(item) end
      end
    end
  end
  return rows
end

-- The public wishlist helpers expose team names and roster keys. GoW supplies
-- roles and specs only when its own Teams view renders an authorized roster.
local captured,hooked={},nil
local function observeTeams()
  local gow=rawget(_G,"GuildsOfWow")
  local teams=gow and gow.teams
  if not teams or hooked==teams or not hooksecurefunc or type(teams.AppendTeam)~="function" then return end
  hooksecurefunc(teams,"AppendTeam",function(_,team)
    if type(team)=="table" and type(team.members)=="table" and tonumber(team.id) and tonumber(team.id)>0 then
      captured[tostring(team.id)]=team
    end
  end)
  hooked=teams
end
if type(BT.On)=="function" then
  BT.On("PLAYER_LOGIN",observeTeams)
  BT.On("PLAYER_GUILD_UPDATE",function() captured={} end)
end

-- (no team from Guilds of WoW yet: an empty list and a note, never a made-up roster)
local function teamSnapshot()
  return {}
end

-- a member's item level as the team list shows it, and the enchants missing
local function gearCell(name)
  local G=BT.Gear
  local e=G and G.Of(name)
  if not e then return "|cff978f9a—|r" end
  local lvl,unknown=G.ItemLevel(e.slots)
  local text=("%d"):format(math.floor(lvl+.5))..(unknown>0 and "|cff978f9a+|r" or "")
  local n=#G.Missing(e.slots,e.level)
  if n>0 then text=text.."   |cffd8423f"..BT.Lf("gear_missing_n",n).."|r" end
  return text
end
-- one member's gear: a row a slot - the item, the slot, its enchant, its item level
local function gearRows(name)
  local G=BT.Gear
  local e=G and G.Of(name)
  if not e then return {},nil end
  local get=C_Item and C_Item.GetItemInfo or GetItemInfo
  local rows={}
  for _,slot in ipairs(G.SLOTS) do
    local g=e.slots[slot]
    if g then
      local itemName,_,quality,ilvl,_,_,_,_,_,icon=nil,nil,nil,nil,nil,nil,nil,nil,nil,nil
      if get then itemName,_,quality,ilvl,_,_,_,_,_,icon=get(G.Link(g)) end
      if not itemName and get then itemName,_,quality,ilvl,_,_,_,_,_,icon=get(g.item) end
      local color=quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] and ITEM_QUALITY_COLORS[quality].hex
      local enchant=""
      if (g.enchant or 0)>0 then enchant="|cff6fae8f"..L.gear_enchanted.."|r"
      elseif G.Enchantable(slot,g.item,e.level) then enchant="|cffd8423f"..L.gear_no_enchant.."|r" end
      rows[#rows+1]={main=(icon and ("|T"..icon..":18:18|t  ") or "")..(color or "")..(itemName or ("#"..g.item))..(color and "|r" or ""),
        crew=G.SlotName(slot),col4=enchant~="" and enchant or " ",balance=ilvl and tostring(ilvl) or "",item=g.item,link=G.Link(g)}
    else
      rows[#rows+1]={main="|cff978f9a—|r",crew=G.SlotName(slot),col4=" ",balance=""}
    end
  end
  return rows,e
end

-- the Guilds of WoW teams and their members: { name = { members } }, and mine
local function gowTeams()
  local ok,teams=pcall(function() return BT.GoWBridge and BT.GoWBridge.Teams() or {} end)
  local out,mine={},nil
  local same=BT.GoWShare and BT.GoWShare.SameCharacter
  for _,t in ipairs(ok and teams or {}) do
    local name=plain(t.name)
    local okM,members=pcall(BT.GoWBridge.Members,t.id)
    members=okM and type(members)=="table" and members or {}
    if name~="" then out[name]=members end
    for _,m in ipairs(members) do
      if not mine and ((same and same(m.name,BT.me or "")) or (BT.IsMe and BT.IsMe(m.name))) then mine=name end
    end
  end
  return out,mine
end

-- where the list's columns sit: { x, width } for main, crew, balance, then the 4th and 5th
local LAYOUT3={{8,258},{273,275},{550,126}}
local LAYOUT4={{8,258},{273,122},{550,126},{405,140}}
local LAYOUT5={{8,206},{218,112},{604,82},{334,128},{466,134}}


-- The wishlist of the raid: what the players in my raid group want, item by
-- item, with who wants it and where it drops. Their items come from what each
-- shared (GoWShare), mine from my own GoW; the boss from any GoW data this
-- client holds. Not in a group: my team's members (from GoW), so it can be read
-- before the raid. Returns rows, and whether they are the group (else the team).
local function groupNames()
  local out = {}
  if not (IsInGroup and IsInGroup()) then return nil end
  local n = GetNumGroupMembers and GetNumGroupMembers() or 0
  local raid = IsInRaid and IsInRaid()
  for i = 1, n do
    local unit = raid and ("raid" .. i) or (i == n and "player" or ("party" .. i))
    local name = BT.UnitFullName and BT.UnitFullName(unit) or (UnitName and UnitName(unit))
    if type(name) == "string" and not (issecretvalue and issecretvalue(name)) then out[#out + 1] = name end
  end
  return out
end
function R.RaidWishRows()
  local names, fromGroup = groupNames(), true
  if not names then
    fromGroup = false
    local teams, mine = gowTeams()
    names = {}
    for _, m in ipairs(mine and teams[mine] or {}) do names[#names + 1] = m.name end
  end
  -- where each item drops, from whatever GoW data this client has
  local where = {}
  local g = rawget(_G, "GuildsOfWow")
  local state = type(g) == "table" and type(g.Wishlists) == "table" and g.Wishlists.state
  local function note(item)
    local id = type(item) == "table" and tonumber(item.itemId)
    if id and not where[id] then where[id] = { boss = plain(item.sourceBossName), raid = plain(item.sourceInstanceName) } end
  end
  local guildLists = {}
  if type(state) == "table" then
    for _, item in ipairs(type(state.allItems) == "table" and state.allItems or {}) do note(item) end
    local d = state.guildWishlistData
    for _, e in ipairs(type(d) == "table" and type(d.wishlists) == "table" and d.wishlists or {}) do
      if type(e) == "table" then
        guildLists[#guildLists + 1] = e
        for _, item in ipairs(type(e.wishlist) == "table" and e.wishlist or {}) do note(item) end
      end
    end
  end
  local same = BT.GoWShare and BT.GoWShare.SameCharacter
  local wanted, order = {}, {}
  local function want(id, who)
    id = tonumber(id)
    if not id then return end
    local w = wanted[id]
    if not w then w = { id = id, who = {} }; wanted[id] = w; order[#order + 1] = w end
    for _, n in ipairs(w.who) do if n == who then return end end
    w.who[#w.who + 1] = who
  end
  for _, name in ipairs(names) do
    local ids
    if BT.IsMe and BT.IsMe(name) then
      local ok, mine = pcall(personalWishlist)
      ids = {}
      for _, r in ipairs(ok and mine or {}) do ids[#ids + 1] = r.item end
    else
      ids = BT.GoWShare and BT.GoWShare.Wishes(name)
      if not ids then
        -- an officer's GoW may hold the guild's wishlists
        for _, e in ipairs(guildLists) do
          if same and same(plain(e.name), name) then
            ids = {}
            for _, item in ipairs(type(e.wishlist) == "table" and e.wishlist or {}) do
              if not item.isObtained then ids[#ids + 1] = item.itemId end
            end
          end
        end
      end
    end
    for _, id in ipairs(ids or {}) do want(id, name) end
  end
  local rows = {}
  for _, w in ipairs(order) do
    local row = wishRow(w.id, { sourceBossName = where[w.id] and where[w.id].boss, sourceInstanceName = where[w.id] and where[w.id].raid })
    local who = {}
    for _, n in ipairs(w.who) do who[#who + 1] = BT.PlayerTag(n, { noLevel = true }) end
    rows[#rows + 1] = { main = row.main, item = w.id, crew = table.concat(who, ", "),
      balance = (where[w.id] and where[w.id].boss) or "—", boss = where[w.id] and where[w.id].boss or "~", n = #w.who }
  end
  table.sort(rows, function(a, b)
    if a.boss ~= b.boss then return a.boss < b.boss end
    if a.n ~= b.n then return a.n > b.n end
    return a.item < b.item
  end)
  return rows, fromGroup
end

local function teamsView(index,reports,personal)
  local teams=BT.GoWBridge and BT.GoWBridge.Teams() or {}
  local guild=BT.GuildName()
  local realm=plain(GetNormalizedRealmName and GetNormalizedRealmName()):lower()
  local function matches(t)
    return t and t.guild==guild and plain(t.guildRealmNormalized):lower()==realm and t.guildRegionId==GetCurrentRegion()
  end
  local ids,choices={},{}
  for _,t in ipairs(teams) do
    ids[t.id]=true
    choices[#choices+1]={id=t.id,name=t.name,data=matches(captured[t.id]) and captured[t.id] or nil}
  end
  for id,t in pairs(captured) do
    if not ids[id] and matches(t) then choices[#choices+1]={id=id,name=plain(t.name),data=t} end
  end
  table.sort(choices,function(a,b) return a.id<b.id end)
  local example=BT.RaidPointsDemo and BT.RaidPointsDemo.PreviewTeam()
  if example then choices={{id=example.id,name=example.name,data=example}} end
  if personal or not index or not choices[index] then
    index=nil
    local same=BT.GoWShare and BT.GoWShare.SameCharacter
    for i,t in ipairs(choices) do
      local found=false
      for _,m in ipairs(t.data and t.data.members or BT.GoWBridge.Members(t.id) or {}) do
        if (same and same(m.name,BT.me or "")) or (BT.IsMe and BT.IsMe(m.name)) then found=true;break end
      end
      if found then index=i;break end
    end
    if not index and personal and not example and #choices>0 then
      return {},L.team_change_noTeam,0
    end
    index=index or 1
  end
  local team=choices[index]
  if not team then
    return teamSnapshot(),L.rewards_teamMissing,0
  end
  local rows,counts,specs,classes,armor={}, {}, {}, {}, {}
  local armorByClass={[1]="plate",[2]="plate",[3]="mail",[4]="leather",[5]="cloth",[7]="mail",[8]="cloth",[9]="cloth",[11]="leather"}
  local function member(name,role,spec,class)
    local label=L["raid_crew_"..(({[1]="tank",[2]="healer",[3]="dps"})[role] or "unknown")]
    counts[label]=(counts[label] or 0)+1
    if spec~="" then specs[spec]=(specs[spec] or 0)+1 end
    if class and class~="" then classes[class]=(classes[class] or 0)+1 end
    rows[#rows+1]={main=name,mine=BT.IsMe and BT.IsMe(name),crew=spec,balance=label,role=role or 4,who=name,col4=gearCell(name)}
  end
  if team.data then
    for _,m in ipairs(team.data.members) do
      local class=m.classId and GetClassInfo and GetClassInfo(m.classId)
      local kind=armorByClass[tonumber(m.classId)]
      if kind then
        local label=L["rewards_"..kind]
        armor[label]=(armor[label] or 0)+1
      end
      member(plain(m.name),tonumber(m.specRoleId),plain(m.spec),class)
    end
  else
    for _,m in ipairs(BT.GoWBridge.Members(team.id) or {}) do
      local r=BT.roster and BT.roster[m.name]
      member(m.name,nil,"",r and r.class)
    end
  end
  table.sort(rows,function(a,b)
    if a.role==b.role then return a.main<b.main end
    return a.role<b.role
  end)
  local total=#rows
  if reports then
    rows={}
    local function breakdown(title,values)
      local keys={}
      for key in pairs(values) do keys[#keys+1]=key end
      table.sort(keys,function(a,b)
        if values[a]==values[b] then return a<b end
        return values[a]>values[b]
      end)
      for _,key in ipairs(keys) do
        local n=values[key]
        rows[#rows+1]={main=title,crew=key,balance=("%d · %.0f%%"):format(n,n*100/total),health=n*100/total}
      end
    end
    breakdown(L.rewards_roles,counts)
    breakdown(L.rewards_armor,armor)
    breakdown(L.rk_st_class,classes)
    breakdown(L.rewards_spec,specs)
  end
  local title=team.name.."  ·  "..total
  if team.data and plain(team.data.purpose)~="" then title=title.."  ·  "..plain(team.data.purpose) end
  return rows,title,#choices,team.id,team.data and plain(team.data.description) or "",index
end

local raidArt={
  {"The Barrow Deeps","cavernas",8},{"Hyjal Summit","hyjal",11},{"Onyxia's Lair","onyxia",1}
}
local function raidImage(name)
  local lower=name:lower()
  for _,data in ipairs(raidArt) do
    if lower==data[1]:lower() or lower:find(data[2],1,true) or (data[2]=="cavernas" and lower:find("barrow deeps",1,true)) then return data[2] end
  end
end

-- The raid's picture: the game's own loading screen for it (the paths are the
-- client's, found in game). No other addon's art is used. /bt spoils screens
-- says which ones this client has. aspect: the picture's width / height.
-- The newer screens go by their file id (their paths don't load by name on
-- this client). y: the middle of the band, 0 top .. 1 bottom; zoom: how much
-- of the width shows (1 all of it, 2 half, around x).
local SCREENS="Interface\\Glues\\LoadingScreens\\"
local loadScreens={
  onyxia={file=SCREENS.."LoadScreenRaid",aspect=4/3,y=.35,x=.5,zoom=1},
  hyjal={file=7963778,aspect=16/9,y=.55,x=.5,zoom=1},
  cavernas={file=7963774,aspect=16/9,y=.45,x=.5,zoom=1},
}
local function loadScreen(key) return loadScreens[key] end
-- the band of the picture this raid's banner shows (/bt spoils band to try others)
local function band(key)
  local s=loadScreens[key]
  local o=BT.db and BT.db.raidBand and BT.db.raidBand[key] or {}
  return o.y or s.y,o.zoom or s.zoom,o.x or s.x
end
local function paintBanner(tex,key)
  local s=key and loadScreens[key]
  tex:SetTexCoord(0,1,0,1)
  if not s or tex:SetTexture(s.file)==false then tex:SetColorTexture(.23,.16,.16,1);return end
  local y,zoom,x=band(key)
  local w=1/zoom
  local h=(86/700)*s.aspect*w
  local left=math.max(0,math.min(1-w,x-w/2))
  local top=math.max(0,math.min(1-h,y-h/2))
  tex:SetTexCoord(left,left+w,top,top+h)
end
function R.LoadScreens()
  for _,data in ipairs(raidArt) do
    local s=loadScreens[data[2]]
    local y,zoom,x=band(data[2])
    BT.Print(("%s: %s  (y %.2f, zoom %.2f, x %.2f)"):format(data[1],tostring(s.file):match("[^\\]+$") or "?",y,zoom,x))
  end
end
-- /bt spoils band onyxia 0.30 [zoom] [x]: try another band of the picture (saved
-- on this PC until "reset"); the numbers go into loadScreens once they look right
function R.Band(args)
  local key,y,zoom,x=(args or ""):match("^(%S+)%s*(%S*)%s*(%S*)%s*(%S*)")
  if not key or not loadScreens[key] then BT.Print("onyxia / hyjal / cavernas  y  [zoom]  [x]") return end
  BT.db.raidBand=BT.db.raidBand or {}
  if y=="reset" then BT.db.raidBand[key]=nil
  else
    local o=BT.db.raidBand[key] or {}
    o.y=tonumber(y) or o.y;o.zoom=tonumber(zoom) or o.zoom;o.x=tonumber(x) or o.x
    BT.db.raidBand[key]=o
  end
  R.LoadScreens()
  if R.RefreshOpen then R.RefreshOpen() end
end

-- Manual Dad KP (the officers' journal): from the roster, a raider's menu.
-- Amounts and reasons are picked from lists (mouse or controller), then confirmed.
function R.CanAdjust()
  if BT.RaidPointsDemo and BT.RaidPointsDemo.Previewing() then
    return BT.RaidTeams and BT.RaidTeams.CanAdminister and BT.RaidTeams.CanAdminister() or false
  end
  local G=BT.RaidLedger
  return G~=nil and G.CanEdit() or false
end
function R.AdjustMenu(item,history)
  local name=item.main or "?"
  local items={{text=L.raid_adjust_history,onClick=history}}
  for _,n in ipairs({5,10,20,-5,-10,-20}) do
    local amount=("%+d"):format(n)
    items[#items+1]={text=BT.Lf(n>0 and "raid_adjust_give" or "raid_adjust_take",math.abs(n)),onClick=function()
      local reasons={}
      for _,code in ipairs(R.AdjustReasons) do
        local why=L["raid_adjust_"..code]
        reasons[#reasons+1]={text=why,onClick=function()
          UI.Menu(BT.Lf("raid_adjust_q",amount,name,why),{
            {text=L.yes,onClick=function()
              if BT.RaidPointsDemo and BT.RaidPointsDemo.Previewing() then BT.Print(L.raid_adjust_example);return end
              local ok,err=BT.RaidLedger.Adjust(item.id,n,code)
              BT.Print(ok and BT.Lf("raid_adjust_done",amount,name,why) or (err=="team" and L.raid_ledger_not_team) or L.raid_ledger_failed)
            end},
            {text=L.no}})
        end}
      end
      reasons[#reasons+1]={text=L.cancel}
      UI.Menu(BT.Lf("raid_adjust_why",amount,name),reasons)
    end}
  end
  items[#items+1]={text=L.cancel}
  UI.Menu(name,items)
end

-- The Dad KP book's status, part by part:
--   Status:  Phase: 1 of 2  ·  Raids: 3 of 8  ·  Changes: 12  ·  Kept by: Officers
function R.StatusLine(view,temporary)
  local function part(key,value) return "|cffb89a62"..L[key].."|r  "..value end
  local raids=0
  for _ in pairs(view.raids or {}) do raids=raids+1 end
  local kept=view.officers and L.status_officers or temporary and L.status_signed or L.status_saved
  return table.concat({
    "|cffb89a62"..L.status_label.."|r",
    part("status_phase",BT.Lf("status_of",view.phase or 1,2)),
    part("status_raids",view.phase==1 and BT.Lf("status_of",view.phaseOneRaids or 0,8) or tostring(raids)),
    part("status_changes",tostring(view.sequence or 0)),
    part("status_kept",kept),
  },"   ·   ")
end

function R.AddRaiders()
  local G=BT.RaidLedger
  if BT.RaidPointsDemo and BT.RaidPointsDemo.Previewing() then BT.Print(L.raid_adjust_example);return end
  if not G or not G.CanEdit() then BT.Print(L.raid_error_authority);return end
  local ok,n=G.AddRaiders(G.TeamRaiders())
  if ok then BT.Print(BT.Lf("raid_ledger_added",n))
  elseif n=="none" then BT.Print(L.raid_ledger_none)
  else BT.Print(L.raid_ledger_failed) end
  if R.RefreshOpen then R.RefreshOpen() end
end

local function build(panel, content)
  local P=BT.RaidProgress
  local state={crew=""}
  local section=1
  local rolls,localRolls=false,nil
  local historyMode,wishes,reports=false,false,false
  local teamIndex,teamCount,personalTeam=nil,0,false
  local viewTeam,myTeamName,gowDetail=nil,nil,false
  local gearOf                    -- a team member whose gear is open
  local filter,lastKey,refresh,switch,selectedEntry
  local sidebar={}
  local x,width=218,700
  local function label(parent,key,left,top,w,font)
    local fs=UI.Text(parent,BT.Font(font or "GameFontHighlight"),key)
    fs:SetPoint("TOPLEFT",left,-top);fs:SetWidth(w);fs:SetJustifyH("LEFT")
    return fs
  end
  -- the section's emblem only in the Horde skin: the Blacktide look has no icon here
  local flat=BT.Skins and BT.Skins.Current and BT.Skins.Current().chrome=="flat"
  if not flat then
    local path="Interface\\AddOns\\"..ADDON.."\\Media\\spoils\\spoilsOfWar"
    local icon=content:CreateTexture(nil,"ARTWORK")
    icon:SetPoint("TOPLEFT",0,0);icon:SetSize(48,48);icon:SetTexture(path)
    local fill=content:CreateTexture(nil,"ARTWORK",nil,1)
    fill:SetAllPoints(icon);fill:SetTexture(path.."Fill")
    local function tint() fill:SetVertexColor(UI.ArtAccent()) end
    tint();UI.OnRefresh(tint)
  end
  local title=label(content,"tab_spoils",flat and 4 or 54,11,flat and 196 or 146,"GameFontNormal")
  -- officers and Iron Lords: Administration, at the top of the column
  local adminButton=UI.Button(content,flat and 194 or 146,32,"raid_admin_title",function()
    if BT.RaidPointsAdministration then BT.RaidPointsAdministration.Open() end
  end)
  adminButton:SetPoint("TOPLEFT",flat and 0 or 48,-8)
  -- (only the GM-signed mode needs that window: its list to paste and copy;
  -- otherwise each action sits under its own section in the column)
  local function adminAccess()
    local ok=BT.RaidPointsAdministration and BT.RaidPointsAdministration.Allowed() or false
    if R.OfficerMode and R.OfficerMode() then ok=false end
    adminButton:SetShown(ok);title:SetShown(not ok)
  end
  adminAccess()
  BT.On("GUILD_ROSTER_UPDATE",adminAccess)
  BT.On("PLAYER_GUILD_UPDATE",adminAccess)
  local divider=content:CreateTexture(nil,"BACKGROUND")
  divider:SetPoint("TOPLEFT",204,0);divider:SetSize(1,432);divider:SetColorTexture(.52,.45,.4,.45)
  local status=label(content,nil,x,0,width)
  status:SetHeight(48);status:SetJustifyV("TOP")
  -- Raids: the three raids as banners, always in view, each with its
  -- attempts and victories; choosing one opens its bosses under its banner
  -- (the hero), and the hero takes you back to the three.
  local raidDetail,cardSel=false,1
  R.RefreshOpen=function() if panel:IsVisible() then lastKey=nil;refresh(true) end end
  if BT.Gear then BT.Gear.OnChange=function() if section==3 and panel:IsVisible() then refresh(true) end end end
  local function banner(top)
    local b=CreateFrame("Button",nil,content)
    b:SetPoint("TOPLEFT",x,-top);b:SetSize(width,86)
    b.art=b:CreateTexture(nil,"BACKGROUND");b.art:SetAllPoints()
    local shade=b:CreateTexture(nil,"BORDER");shade:SetAllPoints();shade:SetColorTexture(0,0,0,.46)
    b.edge=b:CreateTexture(nil,"OVERLAY");b.edge:SetPoint("TOPLEFT");b.edge:SetPoint("BOTTOMLEFT");b.edge:SetWidth(4)
    b.edge:SetColorTexture(UI.ArtAccent());b.edge:Hide()
    b.title=label(b,nil,16,13,540,"GameFontNormalLarge")
    b.detail=label(b,nil,16,48,660)
    return b
  end
  local function paint(b,key,headline,attempts,score)
    paintBanner(b.art,key)
    b.title:SetText(headline)
    for _,raid in ipairs(raidArt) do
      if key==raid[2] then score=tostring(score):gsub("/%?$","/"..raid[3]) end
    end
    b.detail:SetText(BT.Lf("rp_tries",attempts or 0).."   ·   "..L.rp_kill.."  "..score)
  end
  local hero=banner(50)
  local cards={}
  for i=1,#raidArt do cards[i]=banner(50+(i-1)*96) end
  -- Public encounter history, separate from the private raid log.
  local function showCards(rows)
    for i,data in ipairs(raidArt) do
      local header
      for _,r in ipairs(rows) do
        if r.raidName and raidImage(r.raidName)==data[2] then header=r;break end
      end
      local c=cards[i]
      paint(c,data[2],header and header.title or data[1],header and header.attempts or 0,header and header.balance or ("—/"..data[3]))
      c.edge:SetShown(i==cardSel)
      c:SetScript("OnClick",function()
        cardSel=i
        if header and header.action then
          state.raid=nil
          header.action()                                  -- (opens this raid)
          raidDetail=true
        else
          BT.Print(BT.Lf("rp_no_attempts",data[1]))
        end
        refresh(true)
      end)
      c:Show()
    end
  end
  -- one raid open: its banner on top (back to the three) and its bosses
  local function showRaid(rows)
    local chosen
    for _,r in ipairs(rows) do if r.raidName and r.open then chosen=r end end
    if not chosen then raidDetail=false;return false end
    local key=raidImage(chosen.raidName)
    paint(hero,key,chosen.title,chosen.attempts,chosen.balance)
    hero:SetScript("OnClick",function()
      state.raid=false;raidDetail=false
      refresh(true)
    end)
    return true
  end
  local teamURL=UI.EditBox(content,width,28)
  teamURL:SetPoint("TOPLEFT",x,-55)
  teamURL:SetScript("OnEditFocusGained",function(self) self:HighlightText() end)
  local teamNote=label(content,"rewards_webNote",x,94,width)
  local list=UI.VList(content,{rows=13,rowH=26,width=width,
    cols={{x=8,w=258},{x=273,w=275},{x=550,w=126,justify="RIGHT"}}})
  list.frame:SetPoint("TOPLEFT",x,-145)
  list.render=function(row,m)
    row.cols[1]:SetText(m.mine and ("› "..(m.label or m.main)) or (m.label or m.main))
    row.cols[2]:SetText(m.crew)
    row.cols[3]:SetText(tostring(m.balance))
    -- extra columns: a 4th (the team roster's wishlist count, the gear's enchant)
    -- and a 5th (the wishlist: slot, boss and raid each their own)
    local function cell(key)
      if not row[key] then
        local fs=row:CreateFontString(nil,"OVERLAY",BT.Font("GameFontHighlight"))
        fs:SetJustifyH("LEFT");fs:SetWordWrap(false)
        row[key]=fs
      end
      return row[key]
    end
    local L5=m.col5 and LAYOUT5 or (m.col4 and LAYOUT4) or LAYOUT3
    for i=1,3 do
      local c=L5[i]
      row.cols[i]:ClearAllPoints();row.cols[i]:SetPoint("LEFT",c[1],0);row.cols[i]:SetWidth(c[2])
    end
    if m.col4 then
      local b=cell("boss");b:ClearAllPoints();b:SetPoint("LEFT",L5[4][1],0);b:SetWidth(L5[4][2])
      b:SetText(m.col4);b:Show()
    elseif row.boss then row.boss:Hide() end
    if m.col5 then
      local r=cell("raid");r:ClearAllPoints();r:SetPoint("LEFT",L5[5][1],0);r:SetWidth(L5[5][2])
      r:SetText(m.col5);r:Show()
    elseif row.raid then row.raid:Hide() end
    if m.crestTeam then
      if not row.crest then
        row.crest=BT.RaidTeams.Crest(row,22)
        row.crest:SetPoint("LEFT",6,0)
      end
      row.crest:SetTeam(m.crestTeam);row.crest:Show()
    elseif row.crest then row.crest:Hide() end
    if m.health and m.health>0 then
      if not row.healthBar then
        row.healthBar=row:CreateTexture(nil,"ARTWORK")
        row.healthBar:SetPoint("BOTTOMLEFT",555,1)
        row.healthBar:SetColorTexture(UI.ArtAccent())
      end
      row.healthBar:SetSize(math.max(1,120*m.health/100),3)
      row.healthBar:Show()
    elseif row.healthBar then row.healthBar:Hide() end
  end
  local Teams=BT.RaidTeams
  local profile=CreateFrame("Frame",nil,content)
  profile:SetPoint("TOPLEFT",x,0);profile:SetSize(width,78)
  local function profileTexture(layer,left,top,w,h,...)
    local t=profile:CreateTexture(nil,layer)
    t:SetPoint("TOPLEFT",left,-top);t:SetSize(w,h);t:SetColorTexture(...)
    return t
  end
  profileTexture("BACKGROUND",0,0,width,78,unpack(UI.colors.field))
  profileTexture("BORDER",0,0,width,1,.61,.42,.24,.75)
  profileTexture("BORDER",0,77,width,1,.61,.42,.24,.75)
  for _,left in ipairs({384,470,562}) do profileTexture("BORDER",left,12,1,54,.82,.70,.54,.24) end
  local trim=profileTexture("BORDER",0,1,4,76,UI.ArtAccent())
  -- Dad KP donut: 60 beads around a ring, filled clockwise from the top
  local SEGS,RING=60,30                -- (the same ring as UI.Donut: 7 px beads)
  local donut=CreateFrame("Frame",nil,profile)
  donut:SetSize(72,72);donut:SetPoint("LEFT",10,0)
  local beads={}
  for i=1,SEGS do
    local a=math.pi/2-(i-.5)/SEGS*2*math.pi
    local t=donut:CreateTexture(nil,"ARTWORK")
    t:SetSize(7,7);t:SetPoint("CENTER",donut,"CENTER",math.cos(a)*RING,math.sin(a)*RING)
    beads[i]=t
  end
  local balance=UI.Text(donut,BT.Font("GameFontHighlightLarge"))
  balance:SetPoint("CENTER",0,5)
  local capText=UI.Text(donut,BT.Font("GameFontDisableSmall"))
  capText:SetPoint("TOP",balance,"BOTTOM",0,-1)
  local function fillDonut(value,cap)
    local lit=cap and cap>0 and math.floor(SEGS*math.min(1,math.max(0,value)/cap)+.5) or 0
    for i,t in ipairs(beads) do
      if i<=lit then t:SetColorTexture(.86,.62,.30,1) else t:SetColorTexture(.22,.18,.16,1) end
    end
  end
  -- who: name in class colour, team crest and name, Iron Lord
  local player=label(profile,nil,94,6,284,"GameFontNormalLarge")
  player:SetWordWrap(false)
  local crest=Teams.Crest(profile,20)
  crest:SetPoint("TOPLEFT",92,-26)
  local teamName=label(profile,nil,116,29,262)
  teamName:SetWordWrap(false)
  -- the team's Iron Lord and their second, each on a line
  local leader=label(profile,nil,94,47,284,"GameFontHighlightSmall")
  leader:SetWordWrap(false)
  local second=label(profile,nil,94,61,284,"GameFontHighlightSmall")
  second:SetWordWrap(false)
  -- raid roles: icons only
  local rolesHead=label(profile,"team_roles",394,9,74,"GameFontNormalSmall")
  local mainRole=label(profile,nil,394,30,74,"GameFontHighlightSmall")
  local offRole=label(profile,nil,394,52,74,"GameFontHighlightSmall")
  for _,fs in ipairs({rolesHead,mainRole,offRole}) do fs:SetWordWrap(false) end
  -- earned / spent
  local amounts,captions={}, {}
  for i,key in ipairs({"raid_sheet_earned","raid_sheet_spent"}) do
    local top=(i-1)*34
    captions[i]=label(profile,key,480,8+top,78,"GameFontHighlightSmall")
    amounts[i]=label(profile,nil,480,22+top,78,"GameFontNormalLarge")
  end
  -- team change request
  local changeTarget
  local changeButton=UI.Button(profile,124,26,"team_change",function(b)
    if b.disabled then if b.reason then BT.Print(L[b.reason]) end;return end
    local example=BT.RaidPointsDemo and BT.RaidPointsDemo.Previewing()
    if Teams.Request(b.team,changeTarget,example) then refresh(true) end
  end)
  changeButton:SetPoint("TOPLEFT",570,-33)
  changeButton:SetHeight(24)
  -- since when I'm a member (two lines: the date, how long)
  local memberSince=label(profile,nil,570,4,width-576,"GameFontHighlightSmall")
  memberSince:SetHeight(28);memberSince:SetJustifyV("TOP");memberSince:SetWordWrap(true)
  local changeNote=label(profile,nil,570,60,width-576,"GameFontHighlightSmall")
  changeNote:SetHeight(16);changeNote:SetJustifyV("TOP");changeNote:SetWordWrap(false)
  UI.OnRefresh(function() trim:SetColorTexture(UI.ArtAccent()) end)
  local verified=label(profile,nil,3,83,width-6,"GameFontHighlightSmall")
  verified:SetHeight(32);verified:SetJustifyV("TOP")
  -- what each part of that line means (the Dad KP book: phase, who keeps it, changes saved)
  local verifiedTip=CreateFrame("Frame",nil,profile)
  verifiedTip:SetPoint("TOPLEFT",verified,"TOPLEFT",0,0)
  verifiedTip:SetSize(width-6,16)
  verifiedTip:EnableMouse(true)
  verifiedTip:SetScript("OnEnter",function(s)
    if not GameTooltip then return end
    GameTooltip:SetOwner(s,"ANCHOR_BOTTOMLEFT")
    GameTooltip:SetText(L.raid_book_title,1,.82,0)
    for _,key in ipairs({"raid_book_phase","raid_book_raids","raid_book_changes","raid_book_kept"}) do
      GameTooltip:AddLine(L[key],1,1,1,true)
    end
    GameTooltip:Show()
  end)
  verifiedTip:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
  local cap
  local function updateProfile(view,mine,earned,spent,team,members)
    cap=view and (view.phase==1 and 40 or 60)
    local myTeam=mine and mine.crew or select(2,gowTeams())
    local other=team and team~=myTeam
    local info=Teams.Info(team or myTeam)
    if other then
      -- a team I'm not in: its average, its leader, its totals
      local sum=0
      for _,m in ipairs(members) do sum=sum+m.balance end
      local avg=#members>0 and math.floor(sum/#members+.5) or 0
      fillDonut(avg,cap)
      balance:SetText(tostring(avg))
      capText:SetText(L.team_average.." / "..(cap or 40))
      player:SetText(Teams.Hex(team)..team.."|r")
      -- (Dad KP's list, or Guilds of WoW's team before anyone has points)
      local gow=gowTeams()
      teamName:SetText(BT.Lf("team_members",math.max(#members,gow[team] and #gow[team] or 0)))
    else
      fillDonut(mine and mine.balance or 0,cap)
      -- no points yet reads 0 of the cap, never a dash
      balance:SetText(tostring(mine and mine.balance or 0))
      capText:SetText("/ "..(cap or 40))           -- (phase 1 until the signed list says phase 2)
      player:SetText(BT.PlayerTag(mine and mine.main or BT.me or UnitName("player") or "—",{noLevel=true,class=mine and mine.class}))
      teamName:SetText(myTeam and (Teams.Hex(myTeam)..myTeam.."|r") or L.team_change_noTeam)
    end
    crest:SetTeam(team or myTeam,info and info.leader)
    leader:SetText(info and info.leader and (L.team_leader.."  "..BT.PlayerTag(info.leader,{noLevel=true})
      ..(info.pending and ("  |cff978f9a"..L.team_leader_pending.."|r") or "")) or "")
    second:SetText(info and info.second and (L.team_second.."  "..BT.PlayerTag(info.second,{noLevel=true})) or "")
    local main,off
    if mine then
      if mine.role1 then main,off=mine.role1,mine.role2 else main,off=Teams.Roles(mine.main,mine.class) end
    end
    local function icon(code) return code and ("|T"..BT.RoleTexture(code)..":16:16|t") or "—" end
    mainRole:SetText(L.team_role_main.."  "..icon(main))
    offRole:SetText(L.team_role_off.."  "..icon(off))
    amounts[1]:SetText(view and ("+"..earned) or "—")
    amounts[2]:SetText(view and ("−"..spent) or "—")
    -- my team: since when I'm a member, and the change request (greyed until
    -- 4 raid weeks have passed); another team: joined on Guilds of WoW
    changeTarget=nil
    changeButton.team=myTeam
    changeButton:SetLabel(L.team_change)
    local example=BT.RaidPointsDemo and BT.RaidPointsDemo.Previewing()
    if other or not myTeam then
      changeButton:Hide()
      memberSince:SetText(other and L.team_join_gow or L.team_change_noTeam)
      memberSince:SetHeight(64)
      changeNote:SetText("")
    else
      changeButton:Show()
      memberSince:SetHeight(28)
      local since=Teams.TeamSince and Teams.TeamSince(myTeam)
      if since and since>0 then
        local now=(GetServerTime and GetServerTime()) or time()
        local days=math.max(0,math.floor((now-since)/86400))
        local length=days>=7 and BT.Lf("team_weeks",math.floor(days/7)) or BT.Lf("team_days",days)
        memberSince:SetText(BT.Lf("team_member_since",date("%d/%m/%y",since)).."\n"..length)
      else
        memberSince:SetText(L.team_member_old)
      end
      local ok,why=Teams.CanRequest(myTeam,nil,example)
      local pending=not example and Teams.Pending()
      changeButton.disabled,changeButton.reason=not ok,why
      changeButton:SetAlpha(ok and 1 or .45)
      changeNote:SetText(pending and BT.Lf(pending.acked and "team_change_noted" or "team_change_waiting",
        pending.target~="" and pending.target or L.team_change_any)
        or (why=="team_change_recent" and L.team_change_wait) or (why and L[why]) or "")
    end
  end
  local extra=label(content,nil,x+6,112,width-10)
  extra:SetHeight(29);extra:SetJustifyV("TOP")
  local heads={}
  for i,col in ipairs({{8,258},{273,275},{550,126}}) do
    local h=label(content,nil,x+col[1],121,col[2],"GameFontNormalSmall")
    if i==3 then h:SetJustifyH("RIGHT") end
    heads[i]=h
  end
  heads[4]=label(content,nil,x+405,121,140,"GameFontNormalSmall")
  heads[5]=label(content,nil,x+466,121,134,"GameFontNormalSmall")
  local function columns(a,b,c,d,e)
    local lay=e and LAYOUT5 or (d and LAYOUT4) or LAYOUT3
    for i,text in ipairs({a,b,c,d or "",e or ""}) do
      local h,col=heads[i],lay[i]
      if col then h:ClearAllPoints();h:SetPoint("TOPLEFT",x+col[1],-121);h:SetWidth(col[2]) end
      h:SetText(text);h:SetShown(text~="")
    end
    extra:Hide()
  end
  local clearRolls
  local history,demo,planner,sessionButton,wishlist,masterButton,rollButton,mineButton
  local function showItem(row)
    if row.item and GameTooltip then
      GameTooltip:SetOwner(list.frame,"ANCHOR_RIGHT")
      GameTooltip:SetHyperlink(row.link or ("item:"..row.item))
    end
  end
  list.onLeave=function() if GameTooltip then GameTooltip:Hide() end end
  list.onEnter=function(_,row) if row and row.item then showItem(row) end end
  local function ledger(view)
    local rows,names,mine={},{}
    for _,m in ipairs(view and view.members or {}) do
      names[m.id]=BT.PlayerTag(m.main,{noLevel=true,class=m.class})
      if m.id=="you" or m.main==BT.me or (not mine and BT.IsMe and BT.IsMe(m.main)) then mine=m end
    end
    -- the team on screen: the one picked in Teams, else mine (from the signed
    -- list, else from Guilds of WoW)
    local gowMine=select(2,gowTeams())
    local myCrew=(mine and mine.crew) or gowMine
    local team=viewTeam or myCrew
    local members,inTeam={}, {}
    for _,m in ipairs(view and view.members or {}) do
      if not team or m.crew==team then members[#members+1]=m;inTeam[m.id]=true end
    end
    local other=team and team~=myCrew
    local earned,spent=0,0
    for _,h in ipairs(view and view.history or {}) do
      if (other and inTeam[h.member]) or (not other and mine and h.member==mine.id) then
        if h.delta>0 then earned=earned+h.delta else spent=spent-h.delta end
      end
    end
    myTeamName=myCrew
    updateProfile(view,mine,earned,spent,team,members)
    extra:Show()
    for _,h in ipairs(heads) do h:Hide() end
    if rolls then
      local records=view and view.rolls or {}
      for i=#records,1,-1 do
        local r=records[i]
        if mine and r.member==mine.id then
          local tier=L["raid_session_"..({"wish","main","off"})[r.priority]]
          rows[#rows+1]={main=itemName(r.item),item=r.item,
            crew=date("%d/%m/%y %H:%M",r.at).."  ·  "..tier.."  ·  "..L["raid_sheet_"..r.result],
            balance=("%d + %d = "):format(r.roll,r.bonus)..BT.DiceRolls.Format(r.roll+r.bonus,true,true)}
        end
      end
      if localRolls==nil then localRolls=#rows==0 end
      demo:SetLabel(localRolls and L.raid_sheet_signed or L.raid_sheet_local)
      extra:SetText(localRolls and L.raid_sheet_local or L.raid_sheet_signed)
      if localRolls then
        rows={}
        local log=BT.LootRoll and BT.LootRoll.MyRolls() or {}
        planner:Hide()
        clearRolls:SetShown(#log>0)
        for i=#log,1,-1 do
          local r=log[i]
          rows[#rows+1]={main=itemName(r.item),item=r.item,
            crew=date("%d/%m/%y %H:%M",r.at).."  ·  "..(r.tie and L.raid_sheet_tie or L["loot_roll_"..(r.choice or "need")]),
            balance=BT.DiceRolls.Format(r.roll,true,true)}
        end
        columns(L.raid_session_item,L.raid_sheet_when,L.raid_sheet_roll)
      elseif #rows==0 then extra:SetText(L.raid_sheet_noRolls)
      else columns(L.raid_session_item,L.raid_sheet_when.."  ·  "..L.rewards_result,L.raid_sheet_total) end
      return rows
    end
    extra:SetText(wishes and "Guilds of WoW" or (filter and names[filter]) or (historyMode and (L.rewards_result.."  »  "..L.rewards_balance) or L.raid_points_history))
    if R.raidWishes then
      local ok,rows,fromGroup=pcall(R.RaidWishRows)
      if not ok then rows,fromGroup={},true end
      columns(L.rewards_wl_item,fromGroup and L.spoils_wanted_by or L.spoils_wanted_team,L.rewards_wl_boss)
      if #rows==0 then extra:SetText(L.spoils_rw_empty);extra:Show() end
      return rows
    end
    if wishes then
      local ok,items
      if R.wishOf then
        ok,items=pcall(R.MemberWishlist,R.wishOf)
        extra:SetText(BT.Lf("spoils_wishlist_of",BT.PlayerTag(R.wishOf,{noLevel=true})))
        if not ok or #items==0 then extra:SetText(BT.Lf("spoils_wishlist_none",BT.PlayerTag(R.wishOf,{noLevel=true})));return {} end
      else
        ok,items=pcall(personalWishlist)
      end
      if not ok or #items==0 then extra:SetText(L.rewards_missing);return {} end
      columns(L.rewards_wl_item,L.rewards_wl_slot,L.rewards_wl_tag,L.rewards_wl_boss,L.rewards_wl_raid)
      return items
    end
    if not historyMode then
      -- the team's roster: roles, Dad KP (0 without the signed list) and how
      -- many items each still wishes for (what they shared from Guilds of WoW)
      columns(L.col_player,L.col_class,L.rewards_balance,L.team_roles,L.rewards_wl_count.."  ·  "..L.attune_head)
      local Teams=BT.RaidTeams
      local seen={}
      local function wishCount(name)
        if BT.IsMe and BT.IsMe(name) then
          local ok,items=pcall(personalWishlist)
          if ok then return #items end
        end
        local items=BT.GoWShare and BT.GoWShare.Wishes(name)
        return items and #items or nil
      end
      local function add(name,m)
        if type(name)~="string" or name=="" or seen[name:lower()] then return end
        seen[name:lower()]=true
        local class=m and m.class or (BT.roster and BT.roster[name] and BT.roster[name].class)
        local main,off
        if m then main,off=m.role1,m.role2 end
        if not main then main,off=Teams.Roles(name,class) end
        local roles=main and ("|T"..BT.RoleTexture(main)..":16:16|t"
          ..(off and ("  |T"..BT.RoleTexture(off)..":16:16|t") or "")) or "—"
        local D=BT.RaidPointsDemo
        local className=(D and D.ExampleTitle and D.ExampleTitle(name)) or (class and ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class])
          or (class:sub(1,1)..class:sub(2):lower()))) or "—"
        local tag=BT.PlayerTag(name,{noLevel=true,class=class})
        local hex=tag:match("^(|c%x%x%x%x%x%x%x%x)")
        local balance=m and m.balance or 0
        local n=wishCount(name)
        rows[#rows+1]={id=m and m.id,main=name,label=m and names[m.id] or BT.PlayerTag(name,{noLevel=true,class=class}),
          crew=hex and (hex..className.."|r") or className,col4=roles,balance=balance,mine=(m and m==mine) or (BT.IsMe and BT.IsMe(name)) or false,
          health=100*balance/(cap or 40),col5=(n and tostring(n) or "|cff978f9a—|r")..
            -- (each raid that asks for an attunement: green attuned, red not; nothing when unknown)
            (BT.Attunement and BT.Attunement.Cell(name) and ("   "..BT.Attunement.Cell(name)) or "")}
      end
      for _,m in ipairs(members) do add(m.main,m) end
      local gow=gowTeams()
      for _,g in ipairs(team and gow[team] or {}) do add(g.name) end
      return rows
    end
    if not view then return rows end
    if filter=="@me" then filter=mine and mine.id or "@me" end
    if not selectedEntry then columns(L.col_player,L.raid_sheet_when,L.rewards_balance) end
    if selectedEntry then
      local h=view.history[selectedEntry]
      if h and (not filter or h.member==filter) then
        extra:SetText(h.raid.."  "..(h.award or "").."  "..(h.item and itemName(h.item) or ""))
      end
    end
    for i=#view.history,1,-1 do
      local h=view.history[i]
      if (not filter or filter==h.member) and (filter or not team or inTeam[h.member]) then
        local at=h.at and date("%d/%m/%Y %H:%M",h.at) or L.rewards_old
        local reason=L["raid_points_"..h.kind]
        if h.kind=="adjust" then reason=reason..": "..L["raid_adjust_"..(h.reason or "other")] end
        -- my own history needn't repeat my name on every row
        -- (the officers' journal says who made each change)
        rows[#rows+1]={main=(filter and reason or names[h.member].."  ·  "..reason),crew=at.."  ·  "..(h.item and itemName(h.item) or h.raid~="" and h.raid or L.raid_points_adjust)..(not filter and h.by and ("  ·  "..h.by) or ""),
          index=i,balance=("%+d"):format(h.delta)..(h.balance and "  »  "..h.balance or ""),item=h.item,entry=h}
      end
    end
    if #rows==0 then
      for _,h in ipairs(heads) do h:Hide() end
      extra:Show();extra:SetText(L.raid_sheet_noHistory)
    end
    return rows
  end
  local function currentView(officer)
    local example=BT.RaidPointsDemo and BT.RaidPointsDemo.PreviewView()
    if example then return example,nil,true end
    if officer then local v=R.View();return v end
    return R.MemberView()
  end
  -- Teams: every team of the guild, from the points list, the settings, the
  -- example and Guilds of WoW. Choosing one shows Dad KP for that team.
  local function teamRows(view)
    local Teams=BT.RaidTeams
    local counts,order,leaders,mine={}, {}, {}, nil
    local function add(name,leader)
      if type(name)~="string" or name=="" then return end
      if not counts[name] then counts[name]=0;order[#order+1]=name end
      if leader then leaders[name]=leader end
    end
    for _,m in ipairs(view and view.members or {}) do
      if m.crew then
        add(m.crew);counts[m.crew]=counts[m.crew]+1
        if m.id=="you" or m.main==BT.me or (BT.IsMe and BT.IsMe(m.main)) then mine=m.crew end
      end
    end
    for _,t in ipairs(BT.Config.spoilsTeams or {}) do add(t.name,t.leader) end
    local example=BT.RaidPointsDemo and BT.RaidPointsDemo.PreviewTeams()
    for _,t in ipairs(example or {}) do add(t.name,t.leader) end
    if not example then
      local gow,gowMine=gowTeams()
      for name,members in pairs(gow) do
        add(name)
        if counts[name]==0 then counts[name]=#members end
      end
      mine=mine or gowMine
    end
    local rows={}
    for _,name in ipairs(order) do
      local info=Teams.Info(name,leaders[name])
      rows[#rows+1]={main="        "..Teams.Hex(name)..name.."|r",crestTeam=name,team=name,mine=name==mine,leaders=leaders[name],
        crew=Teams.LeaderText(info) or L.team_noLeader,
        balance=counts[name]>0 and BT.Lf("team_members",counts[name]) or "—"}
    end
    return rows,mine
  end
  local updateIndicator
  refresh=function(force)
    if not BT.ExperimentalVisible("spoils") then return end
    local officer=BT.RealOfficerSelf()
    local raids,points,teams=section==2,section==1,section==3
    if not teams or not gowDetail then gearOf=nil end
    hero:SetShown(raids and raidDetail)
    for _,c in ipairs(cards) do c:SetShown(raids and not raidDetail) end
    list.frame:SetShown(not raids or raidDetail)
    if not (teams and not gowDetail) then R.HideTeamCards() end
    profile:SetShown(points);status:SetShown(not points)
    if not points then
      extra:Hide()
      for _,h in ipairs(heads) do h:Hide() end
    end
    masterButton:SetShown(BT.LootRoll and (officer or BT.LootRoll.IAmMasterLooter()) or false)
    sessionButton:SetShown(points or officer)
    if not teams then demo:Show();history:Show() end
    teamURL:SetShown(teams);teamNote:SetShown(teams)
    sessionButton:SetLabel(officer and L.raid_open_session or L.raid_read_copy)
    clearRolls:Hide()
    planner:SetShown(not points or officer)
    if teams and not gowDetail then
      local rows,mine=teamRows((currentView(officer)))
      myTeamName=mine
      teamURL:Hide();teamNote:Show();teamNote:SetHeight(46)
      teamNote:SetText(L.team_list_note)
      status:SetText(L.team_list_title
        ..(BT.RaidPointsDemo and BT.RaidPointsDemo.Previewing() and ("\n|cffd8423f"..L.raid_preview_note.."|r") or ""))
      history:Show();history:SetLabel("Guilds of WoW")
      demo:Hide();planner:Hide()
      if #rows>0 and #rows<=6 then
        list.frame:Hide()
        R.ShowTeamCards({content=content,x=x,width=width},rows,list.onClick)
      else
        R.HideTeamCards()
        list:SetData(rows,true)
      end
    elseif teams then
      R.HideTeamCards()
      observeTeams()
      local ok,rows,heading,n,id,description,selectedTeam=pcall(teamsView,teamIndex,reports,personalTeam)
      if not ok then rows,heading,n,id={},L.rewards_teamMissing,0,nil end
      if personalTeam and n==0 then myTeamName=nil;gearOf=nil end
      teamCount=n
      teamIndex=selectedTeam
      teamNote:SetText(not id and L.rewards_schedule.."  "..L.rewards_webNote
        or (description and description~="" and description or L.rewards_webNote))
      teamNote:SetHeight(46)
      demo:SetShown(n>0)
      history:SetShown(not personalTeam and n>1)
      status:SetText(heading
        ..(BT.RaidPointsDemo and BT.RaidPointsDemo.Previewing() and ("\n|cffd8423f"..L.raid_preview_note.."|r") or ""))
      local url="https://guildsofwow.com/bigbillygamesblacktide"..(tonumber(id) and tonumber(id)>0 and ("/team/"..tostring(id)) or "")
      if teamURL:GetText()~=url then teamURL:SetText(url) end
      history:SetLabel(L.rewards_teams.."  "..(n>0 and teamIndex.."/"..n or "—"))
      demo:SetLabel(reports and L.rewards_roster or L.rewards_reports)
      planner:SetLabel(L.rewards_web)
      if gearOf then
        -- one member's gear, from what they shared
        local gear,e=gearRows(gearOf)
        rows=gear
        local G=BT.Gear
        if e then
          local lvl=G.ItemLevel(e.slots)
          local n=#G.Missing(e.slots,e.level)
          status:SetText(BT.Lf("gear_title",gearOf,("%.1f"):format(lvl))
            ..(n>0 and ("   |cffd8423f"..BT.Lf("gear_missing_n",n).."|r") or "   |cff6fae8f"..L.gear_all_enchanted.."|r")
            .."\n|cff978f9a"..BT.Lf("gear_updated",date("%d/%m %H:%M",e.at)).."|r")
        else
          status:SetText(BT.Lf("gear_none",gearOf))
        end
        history:SetLabel(L.gear_back);history:Show()
      end
      list:SetData(rows,true)
    elseif raids then
      if P.RequestHistory then P.RequestHistory() end
      local sync=""
      if P.HistoryStatus then
        local k,a,b=P.HistoryStatus()
        if k then sync=BT.Lf(k,a,b) end
      end
      local key=table.concat({"progress",tostring(officer),P.revision,BT.Identity(),UnitGUID("player") or "",math.floor(BT.Now()/60),sync},":")
      if not force and lastKey==key then return end
      lastKey=key
      if not raidDetail then state.raid=false end
      local rows=P.Rows(state)
      local open=raidDetail and showRaid(rows)
      status:SetText(#rows==0 and (L.rp_empty..(sync~="" and "\n"..sync or "")) or (officer and L.rp_note or L.rp_member_note))
      hero:SetShown(open or false)
      list.frame:SetShown(open or false)
      for _,c in ipairs(cards) do c:SetShown(not open) end
      if open then
        local bosses={}
        for _,r in ipairs(rows) do if not r.raidName then bosses[#bosses+1]=r end end
        rows=bosses
      else
        showCards(rows)
        rows={}
      end
      local _,week=P.Week()
      history:SetLabel(state.week and week or L.bank_all_time)
      demo:SetLabel(state.crew=="" and L.rp_company or state.crew)
      planner:SetLabel(L.rp_firsts)
      list:SetData(rows,true)
    else
      local view,temporary,example=currentView(officer)
      local key=(example and "example" or "")..tostring(viewTeam)..(view and tostring(view.sequence) or "inactive")..tostring(officer)..tostring(BT.GuildName and BT.GuildName())
      if not force and lastKey==key and not wishes and not (rolls and localRolls) then return end
      verified:SetText(example and ("|cffd8423f"..L.raid_preview_note.."|r") or view and R.StatusLine(view,temporary)
        or (officer and L.raid_points_unverified or L.raid_read_note))
      history:SetLabel((historyMode or wishes or rolls) and L.raid_show_balances or L.raid_show_history)
      demo:SetLabel(L.raid_demo_new)
      demo:SetShown(rolls and true or false)          -- (the demo raid: /bt spoils demo)
      planner:SetLabel(L.raid_crew_title)
      lastKey=key
      list:SetData(ledger(view),true)
    end
    updateIndicator()
  end
  history=UI.Button(content,222,30,"raid_points_history",function()
    if BT.RaiderCard and BT.RaiderCard.Shown() then BT.RaiderCard.Hide();refresh(true);return end
    if section==2 then
      state={crew=state.crew,week=not state.week,raid=state.raid}
    elseif section==3 and gearOf then gearOf=nil
    elseif section==3 and not gowDetail then gowDetail=true;personalTeam=false
    elseif section==3 and not personalTeam then teamIndex=(teamIndex or 1)%math.max(teamCount,1)+1
    else
      historyMode=not wishes and not rolls and not historyMode
      filter,wishes,selectedEntry,rolls=nil,false,nil,false
      R.wishOf=nil
    end
    switch(section)
  end)
  history:SetPoint("TOPLEFT",x,-498)
  if BT.RaiderCard and BT.RaiderCard.Embed then BT.RaiderCard.Embed(content,x,width,490,history) end
  -- B on a card: back to the list
  local onBack=panel.onBack
  panel.onBack=function()
    if BT.RaiderCard and BT.RaiderCard.Shown() then history:Click() return true end
    return onBack and onBack() or false
  end
  demo=UI.Button(content,222,30,"raid_demo_new",function()
    if section==2 then state={crew=P.NextCrew(state.crew),week=state.week,raid=state.raid}
    elseif section==3 then reports=not reports
    elseif rolls then localRolls=not localRolls
    else
      local D=BT.RaidPointsDemo
      UI.Menu(L.raid_demo_new,{
        {text=L.raid_demo_title,onClick=D.Open},
        {text=D.Previewing() and L.raid_preview_off or L.raid_preview_on,onClick=function()
          D.Preview(not D.Previewing(),BT.me);localRolls=nil;refresh(true)
        end},
        {text=L.cancel},
      })
      return
    end
    list:SetData({});refresh(true)
  end)
  demo:SetPoint("LEFT",history,"RIGHT",10,0)
  planner=UI.Button(content,232,30,"raid_crew_title",function()
    if section==2 then BT.Bank.OpenBoard(true)
    elseif section==3 then teamURL:SetFocus();teamURL:HighlightText()
    elseif BT.RealOfficerSelf() and BT.RaidCrewPlanner then BT.RaidCrewPlanner.Open() end
  end)
  planner:SetPoint("LEFT",demo,"RIGHT",10,0)
  clearRolls=UI.Button(content,232,30,"raid_rolls_clear",function()
    if section~=1 or not rolls or not localRolls then return end
    local clear=BT.LootRoll.PrepareClearMyRolls()
    if not clear then return end
    UI.Menu(L.raid_rolls_clear_q,{
      {text=L.cancel},
      {text=L.raid_rolls_clear,onClick=function()
        if section~=1 or not rolls or not localRolls then return end
        if not clear() then BT.Print(L.raid_rolls_changed) end
        refresh(true)
      end},
    })
  end)
  clearRolls:SetPoint("LEFT",demo,"RIGHT",10,0)
  clearRolls:Hide()
  sessionButton=UI.Button(content,194,34,nil,function()
    if not BT.ExperimentalVisible("spoils") then return end
    if BT.RealOfficerSelf() then BT.RaidPointsSessionUI.Open() else readCopy() end
  end)
  sessionButton:SetPoint("TOPLEFT",0,-390)
  -- the guild website's call-to-action look
  switch=function(id)
    if BT.RaiderCard then BT.RaiderCard.Hide() end
    section=id
    selectedEntry=nil
    teamURL:ClearFocus()
    list:SetData({})
    for k,b in pairs(sidebar) do b:SetActive(section==k and not (k==1 and (wishes or rolls or historyMode))) end
    rollButton:SetActive(section==1 and rolls)
    mineButton:SetActive(section==1 and historyMode)
    wishlist:SetActive(section==1 and wishes)
    if R.NavLayout then R.NavLayout() end
    refresh(true)
    if panel==win then win:UpdateHint() end
    if BT.Main and BT.Main.UpdateHint then BT.Main.UpdateHint() end
  end
  for i,id in ipairs({1,2,3}) do
    local key=({"rewards_points","rewards_raids","rewards_teams"})[id]
    local b=UI.Button(content,194,43,key,function()
      if id==1 then wishes=false;historyMode=false;rolls=false;filter=nil end
      if id==3 then gowDetail=false end
      switch(id)
    end)
    b.label:SetWordWrap(true)
    b:SetPoint("TOPLEFT",0,-({57,222,271})[i])
    sidebar[id]=b
  end
  wishlist=UI.Button(content,194,32,"rewards_wishlist",function()
    R.wishOf=nil
    wishes=true;rolls=false;historyMode=false;filter=nil;switch(1)
  end)
  wishlist:SetPoint("TOPLEFT",0,-181)
  mineButton=UI.Button(content,194,32,"raid_sheet_mine",function()
    wishes,rolls,historyMode,filter=false,false,true,"@me"
    switch(1)
  end)
  mineButton:SetPoint("TOPLEFT",0,-105)
  rollButton=UI.Button(content,194,32,"raid_sheet_rolls",function()
    localRolls=nil
    wishes,rolls,historyMode,filter=false,true,false,nil
    switch(1)
  end)
  rollButton:SetPoint("TOPLEFT",0,-143)
  masterButton=UI.Button(content,194,34,"loot_roll_master_title",function()
    -- the example mode shows both windows on a made-up round
    if BT.LootRollUI and BT.RaidPointsDemo and BT.RaidPointsDemo.Previewing() then BT.LootRollUI.Example()
    elseif BT.LootRollUI and (BT.RealOfficerSelf() or BT.LootRoll.IAmMasterLooter()) then BT.LootRollUI.Slash()
    else BT.Print(L.loot_roll_not_master) end   -- (say why, never a button that does nothing)
  end)
  masterButton:SetPoint("TOPLEFT",0,-349)
  -- which team is on screen; a click goes back to mine, or to the list
  local indicator=CreateFrame("Button",nil,content)
  indicator:SetPoint("TOPLEFT",0,-317);indicator:SetSize(194,30)
  local indCrest=BT.RaidTeams.Crest(indicator,26)
  indCrest:SetPoint("LEFT",2,0)
  local indText=label(indicator,nil,32,2,160,"GameFontHighlightSmall")
  indText:SetHeight(26);indText:SetJustifyV("MIDDLE")
  indicator:SetScript("OnClick",function()
    if viewTeam and viewTeam~=myTeamName then viewTeam=nil;switch(1)
    else gowDetail=false;switch(3) end
  end)
  updateIndicator=function()
    local t=viewTeam or myTeamName
    indicator:SetShown(t~=nil)
    if not t then return end
    indCrest:SetTeam(t)
    local other=viewTeam and viewTeam~=myTeamName
    indText:SetText(L.team_viewing.."  "..BT.RaidTeams.Hex(t)..t.."|r"..(other and ("\n|cff978f9a"..L.team_back.."|r") or ""))
  end
  list.onClick=function(item)
    if not BT.ExperimentalVisible("spoils") then return end
    if section==2 and item.action then item.action();refresh(true)
    elseif section==3 and gowDetail and item.who and not gearOf then
      gearOf=item.who;refresh(true)
    elseif section==3 and gearOf and item.item then showItem(item)
    elseif section==3 and item.team then
      viewTeam=(not item.mine) and item.team or nil
      wishes,historyMode,rolls,filter,selectedEntry=false,false,false,nil,nil
      switch(1)
    elseif item.entry then
      selectedEntry=item.index
      refresh(true)
      if item.item then showItem(item) end
    elseif item.item then showItem(item)
    elseif section==1 and not historyMode and not wishes and item.main then
      local function history() filter=item.id;historyMode=true;R.memberHistory=true;switch(1) end
      local opts={{text=L.spoils_view_wishlist,onClick=function()
        -- a teammate: their card (gear and wishlist); me: my own wishlist here
        if not item.mine and BT.RaiderCard and BT.RaiderCard.Show(item.main) then return end
        R.wishOf=(not item.mine) and item.main or nil;wishes=true;rolls=false;historyMode=false;filter=nil;switch(1)
      end}}
      if item.id then
        opts[#opts+1]={text=L.spoils_view_history,onClick=history}
        if R.CanAdjust() then opts[#opts+1]={text=L.spoils_adjust,onClick=function() R.AdjustMenu(item,history) end} end
      end
      opts[#opts+1]={text=L.cancel}
      UI.Menu(BT.PlayerTag(item.main,{noLevel=true}),opts)
    elseif section==1 and item.id then
      local function history() filter=item.id;historyMode=true;R.memberHistory=true;switch(1) end
      if not historyMode and R.CanAdjust() then R.AdjustMenu(item,history) else history() end
    end
  end
  list.onActivate=list.onClick
  panel.hintFn=function()
    if section==2 then return (L.rp_hint:gsub("Dad KP",L.rewards_section)) end
    if section==3 and not gowDetail then return L.team_list_hint end
    if section==3 then return teamCount==0 and ("[←/→] "..L.rewards_section.."  [A] "..L.rewards_web) or L.rewards_teamHint end
    if clearRolls:IsShown() then return L.rewards_itemHint.."  [Menu] "..L.raid_rolls_clear end
    if historyMode or wishes or rolls then return L.rewards_itemHint end
    return "[←/→] "..L.rewards_section.."  [A] "..(BT.RealOfficerSelf() and L.raid_open_session or L.raid_read_copy).."  [Menu] "..L.rewards_wishlist.."  "..L.raid_points_read_hint
  end
  UI.OnRefresh(function() if panel:IsVisible() then switch(section) end end)
  panel.onAction=function(action)
    -- a teammate's card: Up / Down / Right inside it; Y (the Back button) closes it
    if BT.RaiderCard and BT.RaiderCard.Shown() then
      if action=="LEFT" and R.Nav and R.Nav(action) then return end
      if action=="ALT2" then history:Click() return end
      if BT.RaiderCard.Action(action) then return end
    end
    if R.Nav and R.Nav(action) then return end
    if section==3 and not gowDetail and R.TeamCardNav(action) then return end
    -- the three raid banners: up / down to choose, A to open
    if section==2 and not raidDetail and (action=="UP" or action=="DOWN" or action=="ACCEPT") then
      if action=="ACCEPT" then cards[cardSel]:Click()
      else cardSel=(cardSel-1+(action=="DOWN" and 1 or -1))%#cards+1;refresh(true) end
      return
    end
    if action=="ACCEPT" and section==3 then planner:Click()
    elseif action=="ACCEPT" and section==1 and not wishes and not historyMode and not rolls then sessionButton:Click()
    elseif action=="MENU" and section==1 then
      local items={}
      for _,pair in ipairs({{"rewards_wishlist",wishlist},{"raid_sheet_mine",mineButton},{"raid_sheet_rolls",rollButton},
        {"raid_crew_title",planner},{"loot_roll_master_title",masterButton},{"raid_admin_title",adminButton}}) do
        local b=pair[2]
        if b:IsShown() then items[#items+1]={text=L[pair[1]],onClick=function() b:Click() end} end
      end
      if clearRolls:IsShown() then
        items[#items+1]={text=L.raid_rolls_clear,onClick=function() clearRolls:Click() end}
      end
      UI.Menu(L.tab_spoils,items)
    elseif action=="MENU" and section==2 then hero:Click()
    elseif action=="ALT" then demo:Click()
    elseif action=="ALT2" then history:Click()
    else list:HandleAction(action) end
  end
  -- The left column, in three groups (the guild leader's layout):
  --   My raid (everyone): my Dad KP, my wishlist, my rolls, my team (and,
  --     for a member, the points list an officer gives them)
  --   Raid session (Iron Lords and officers): the raid's wishlist, master
  --     loot, the Spoils session (officers)
  --   Administration (Iron Lords and officers): Dad KP, teams, private raid log
  -- The old buttons stay as the actions, out of sight.
  do
    local hidden=CreateFrame("Frame",nil,content);hidden:Hide()
    for _,b in ipairs({sidebar[1],sidebar[2],sidebar[3],mineButton,rollButton,wishlist,masterButton,sessionButton,indicator}) do
      b:SetParent(hidden)
    end
    local function leader() return BT.RaidTeams and BT.RaidTeams.CanAdminister and BT.RaidTeams.CanAdminister() or BT.RealOfficerSelf() end
    local function clear() R.raidWishes=false;R.memberHistory=false end
    local defs={
      {group="mine",key="spoils_my_points",go=function() clear();mineButton:Click() end,on=function() return section==1 and historyMode and not R.memberHistory end},
      {group="mine",key="spoils_my_wishlist",go=function() clear();wishlist:Click() end,on=function() return section==1 and wishes end},
      {group="mine",key="spoils_my_rolls",go=function() clear();rollButton:Click() end,on=function() return section==1 and rolls end},
      {group="mine",key="spoils_my_team",go=function() clear();gowDetail=true;personalTeam=true;viewTeam=nil;teamIndex=nil;gearOf=nil;reports=false;switch(3) end,
        on=function() return section==3 and gowDetail and personalTeam end},
      {group="mine",key="rewards_raids",go=function() clear();switch(2) end,on=function() return section==2 end},
      {group="mine",key="raid_read_copy",go=function() sessionButton:Click() end,show=function() return not BT.RealOfficerSelf() and not (R.OfficerMode and R.OfficerMode()) end},
      {group="session",key="spoils_raid_wishlist",go=function()
        R.raidWishes=true;wishes,rolls,historyMode,filter=false,false,false,nil;switch(1) end,on=function() return section==1 and R.raidWishes end},
      {group="session",key="loot_roll_master_title",go=function() masterButton:Click() end},
      {group="session",key="raid_open_session",go=function() sessionButton:Click() end,
        show=function() return BT.RealOfficerSelf() or (BT.RaidLedger and BT.RaidLedger.CanEdit()) or false end},
      {group="admin",key="spoils_dkp",go=function() clear();sidebar[1]:Click() end,
        on=function() return section==1 and not (wishes or rolls or R.raidWishes) and (not historyMode or R.memberHistory) end},
      {group="admin",key="raid_ledger_add",sub=true,go=function() R.AddRaiders() end,
        show=function()
          return section==1 and not (wishes or rolls or R.raidWishes) and (not historyMode or R.memberHistory)
            and R.OfficerMode and R.OfficerMode() and BT.RaidLedger and BT.RaidLedger.CanEdit() or false
        end},
      {group="admin",key="rewards_teams",go=function() clear();sidebar[3]:Click() end,on=function() return section==3 and not gowDetail end},
      {group="admin",key="team_set_leader",sub=true,go=function() if BT.RaidTeams then BT.RaidTeams.LeaderMenu() end end,
        show=function() return section==3 and not gowDetail and BT.RealOfficerSelf() and BT.RaidTeams~=nil or false end},
      {group="admin",key="raid_crew_title",sub=true,go=function() if BT.RaidCrewPlanner then BT.RaidCrewPlanner.Open() end end,
        show=function() return section==3 and not gowDetail and BT.RealOfficerSelf() and BT.RaidCrewPlanner~=nil or false end},
      {group="admin",key="raid_log_title",sub=true,go=function() BT.RaidLog.Menu() end,
        show=function() return section==2 and BT.RaidLog~=nil end},
    }
    local heads={}
    for _,g in ipairs({"mine","session","admin"}) do
      local h=content:CreateFontString(nil,"OVERLAY",BT.Font("GameFontNormalSmall"))
      h:SetText(L["spoils_g_"..g]);h:SetJustifyH("LEFT");h:SetWidth(194)
      heads[g]=h
    end
    for _,d in ipairs(defs) do
      d.button=UI.Button(content,d.sub and 180 or 194,26,d.key,function() R.navAt=nil;d.go();R.NavLayout() end)
    end
    -- which entries this player has, in order (the controller walks these)
    R.NavVisible=function()
      local out={}
      for _,d in ipairs(defs) do
        if (d.group=="mine" or leader()) and (not d.show or d.show()) then out[#out+1]=d end
      end
      return out
    end
    R.NavLayout=function()
      local y,lastGroup=48,nil
      for _,h in pairs(heads) do h:Hide() end
      for _,d in ipairs(defs) do d.button:Hide() end
      for _,d in ipairs(R.NavVisible()) do
        if d.group~=lastGroup then
          if lastGroup then y=y+6 end
          heads[d.group]:ClearAllPoints();heads[d.group]:SetPoint("TOPLEFT",4,-y);heads[d.group]:Show()
          y=y+17;lastGroup=d.group
        end
        d.button:ClearAllPoints();d.button:SetPoint("TOPLEFT",d.sub and 14 or 0,-y);d.button:Show()   -- (a section's action: indented under it)
        d.button:SetActive(d.on and d.on() or false)
        y=y+29
      end
    end
    -- the controller's place in the column: a page shows as it is reached; an
    -- action (master loot, the session, the points list) waits for A
    local function at()
      local list=R.NavVisible()
      if R.navAt and list[R.navAt] then return R.navAt,list end
      for i,d in ipairs(list) do if d.on and d.on() then return i,list end end
      return 1,list
    end
    R.navFocus="side"
    R.Nav=function(action)
      if R.navFocus~="content" then
        if action=="UP" or action=="DOWN" then
          local i,entries=at()
          local j=math.max(1,math.min(#entries,i+(action=="DOWN" and 1 or -1)))
          R.navAt=j
          if entries[j].on then entries[j].go() end
          R.NavLayout();UI.PadPoint(entries[j].button)
          return true
        elseif action=="ACCEPT" then
          local i,entries=at()
          if entries[i] and not entries[i].on then entries[i].go();return true end
          R.navFocus="content"
          if section~=2 or raidDetail then list:Move(0) else refresh(true) end
          return true
        elseif action=="RIGHT" then
          R.navFocus="content"
          if section~=2 or raidDetail then list:Move(0) else refresh(true) end
          return true
        end
      elseif action=="LEFT" then
        local i,lst=at()
        R.navFocus="side";UI.PadPoint(lst[i].button)
        return true
      end
      return false
    end
    R.NavHome=function()
      R.navFocus,R.navAt="side",nil
      -- a raider starts on their own Dad KP
      if not leader() and section==1 and not (wishes or rolls or historyMode or R.raidWishes) then mineButton:Click() end
      R.NavLayout()
      local i,lst=at()
      if lst[i] then UI.PadPoint(lst[i].button) end
    end
    -- straight into a section's content (1 Dad KP, 2 Raids, 3 Teams), as right would
    R.ShowSection=function(id)
      R.raidWishes,R.navAt=false,nil
      if id==3 then gowDetail=false end              -- (Teams: the list, as its button)
      switch(id);R.navFocus="content"
    end
    BT.On("GUILD_ROSTER_UPDATE",function() if R.NavLayout then R.NavLayout() end end)
  end
  panel.hintKey="raid_points_read_hint"
  -- the hint: how to move first (the column, or the list), then what the section does
  do
    local base=panel.hintFn
    panel.hintFn=function()
      local h=base and base() or ""
      h=h:gsub("^%[←/→%][^%[]*","")
      return (R.navFocus=="content" and L.rewards_nav_list or L.rewards_nav_side).."   "..h
    end
  end
  panel.OnShowTab=function()
    if destination and P then
      state={raid=destination.raid,boss=destination.id,crew=""}
      raidDetail=true
      destination=nil
      switch(2)
      for i,row in ipairs(list.data) do if row.focus then list:Move(i-1);break end end
    else switch(section) end
    if R.NavHome then R.NavHome() end                -- (the controller starts on the left column)
  end
  local elapsed=0
  panel:SetScript("OnUpdate",function(_,dt)
    if not BT.ExperimentalVisible("spoils") then
      list:SetData({},true);lastKey=nil
      status:SetText("");extra:SetText("");hero:Hide()
      profile:Hide()
      state={crew=""}
      if panel==win then panel:Hide() end
      return
    end
    elapsed=elapsed+dt
    if elapsed>=2 then elapsed=0;refresh() end
  end)
  return panel
end

function R.Build()
  local panel=CreateFrame("Frame")
  return build(panel,panel)
end

function R.OpenProgress(item)
  if not BT.ExperimentalVisible("spoils") then return end
  destination=item
  R.Open()
  destination=nil
end

function R.Open()
  if not BT.ExperimentalVisible("spoils") then return end
  if BT.Main and BT.Main.OpenTab then return BT.Main.OpenTab("spoils") end
  if not win then
    win=UI.Window(ADDON.."RaidPoints",970,550,"raid_points_title")
    build(win,win.content)
    win.hintFn=win.hintFn or function() return L.raid_points_read_hint end
    win.ctx.onAction=function(action)
      if action=="BACK" then win:Hide() else win.onAction(action) end
    end
  end
  win.OnShowTab()
  win:Show()
end

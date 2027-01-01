local ADDON,BT=...
local UI,L=BT.UI,BT.L
local T={}
BT.Tidecoin=T

-- Local collection only. Item uses and previews can inspect but never award.
local goals={{1,1},{5,3},{10,5}}
local window
local function wallet(guild,guid,create)
  if not guild or not guid or not BT.db then return end
  local all=BT.db.tidecoins
  if create then
    all=all or {}
    BT.db.tidecoins=all
    all[guild]=all[guild] or {}
    all[guild][guid]=all[guild][guid] or {found=0,balance=0}
  end
  return all and all[guild] and all[guild][guid]
end

function T.Balance()
  local w=wallet(BT.GuildName(),BT.PlacedNotes.Actor().guid)
  return w and w.balance or 0,w and w.found or 0
end

-- Called only when the reader creates a new receipt for another author's note.
function T.Discovered(guild,guid)
  local w=wallet(guild,guid,true)
  if not w then return end
  w.found=w.found+1
  for _,goal in ipairs(goals) do
    if w.found==goal[1] then
      w.balance=w.balance+goal[2]
      BT.Print(BT.Lf("tidecoin_earned",goal[2],w.balance))
      break
    end
  end
  if window and window:IsShown() and not window.preview then T.Open() end
end

local function build()
  local w=UI.Window(ADDON.."Tidecoin",422,322,"tidecoin_title")
  local c=w.content
  local coin=c:CreateTexture(nil,"ARTWORK")
  coin:SetTexture("Interface\\AddOns\\"..ADDON.."\\Media\\games\\coin")
  coin:SetSize(76,76);coin:SetPoint("TOPLEFT",8,-4)
  local function label(x,y,width,big)
    local t=UI.Text(c,BT.Font(big and "GameFontNormalLarge" or "GameFontHighlight"))
    t:SetPoint("TOPLEFT",x,-y);t:SetWidth(width);t:SetJustifyH("LEFT")
    return t
  end
  w.amount=label(99,13,265,true)
  w.amount:SetTextColor(1,.79,.32)
  w.scope=label(99,43,265)
  w.caption=label(10,94,360)
  w.rows={}
  for i=1,#goals do
    local y=132+(i-1)*34
    w.rows[i]={label(10,y,222),label(235,y,130)}
  end
  return w
end

function T.Open(preview)
  if UI.InFight() or not BT.db then return end
  if not preview and not BT.PlacedNotes.Ready() then BT.Print(L.note_err_no_guild);return end
  window=window or build()
  local w=window
  w.preview=preview==true
  local amount,found=T.Balance()
  if w.preview then amount,found=4,5 end
  w.amount:SetText(amount.."  Tidecoin")
  w.scope:SetText(w.preview and L.tidecoin_preview or (BT.me or "").." · "..(BT.GuildName() or ""))
  w.caption:SetText(L.tidecoin_notes)
  for i,goal in ipairs(goals) do
    local row=w.rows[i]
    row[1]:SetText(math.min(found,goal[1]).." / "..goal[1])
    row[1]:SetTextColor(1,.91,.74)
    row[2]:SetText("+"..goal[2].." Tidecoin")
    if found>=goal[1] then row[2]:SetTextColor(.43,.89,.51)
    else row[2]:SetTextColor(.70,.64,.58) end
  end
  w:Show()
  return w
end

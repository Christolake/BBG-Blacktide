local ADDON,BT=...
local UI,L=BT.UI,BT.L
local T={}
BT.Tidecoin=T

-- Wallets stay local. Never accept a balance or reward amount from the wire.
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

local function award(guild,guid,likes)
  local w=wallet(guild,guid,true)
  if not w then return end
  local amount=likes and 3 or 1
  if likes then w.likes=(w.likes or 0)+1 else w.found=w.found+1 end
  w.balance=w.balance+amount
  BT.Print(BT.Lf("tidecoin_earned",amount,w.balance))
  if T.Refresh then T.Refresh() end
  if window and window:IsShown() and not window.preview then T.Open() end
end
function T.Discovered(guild,guid) award(guild,guid,false) end
function T.Liked(guild,guid) award(guild,guid,true) end

-- small: a compact balance the caller places itself.
function T.Attach(parent,anchor,small)
  local b=CreateFrame("Button",nil,parent)
  b:SetSize(small and 150 or 200,small and 24 or 36)
  if anchor then b:SetPoint("TOP",anchor,"BOTTOM",0,-6) end
  local icon=b:CreateTexture(nil,"ARTWORK")
  icon:SetSize(small and 20 or 34,small and 20 or 34)
  icon:SetPoint(small and "RIGHT" or "LEFT",small and -4 or 12,0)
  icon:SetTexture("Interface\\AddOns\\"..ADDON.."\\Media\\games\\tidecoin")
  local balance=UI.Text(b,BT.Font(small and "GameFontNormal" or "GameFontNormalLarge"))
  if small then balance:SetPoint("RIGHT",icon,"LEFT",-6,0) else balance:SetPoint("LEFT",52,0) end
  balance:SetTextColor(1,.79,.32)
  T.Refresh=function() balance:SetText(T.Balance().."  Tidecoin") end
  b:SetScript("OnShow",T.Refresh)
  b:SetScript("OnClick",function() T.Open() end)
  T.Refresh()
  return b
end

local function build()
  local w=UI.Window(ADDON.."Tidecoin",422,322,"tidecoin_title")
  local c=w.content
  local coin=c:CreateTexture(nil,"ARTWORK")
  coin:SetTexture("Interface\\AddOns\\"..ADDON.."\\Media\\games\\tidecoin")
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
  for i=1,2 do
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
  if w.preview then amount,found=4,1 end
  w.amount:SetText(amount.."  Tidecoin")
  w.scope:SetText(w.preview and L.tidecoin_preview or (BT.me or "").." · "..(BT.GuildName() or ""))
  w.caption:SetText(L.tidecoin_notes)
  local account=wallet(BT.GuildName(),BT.PlacedNotes.Actor().guid)
  local likes=w.preview and 1 or account and account.likes or 0
  w.rows[1][1]:SetText(L.tidecoin_found.." ("..found..")")
  w.rows[1][2]:SetText("+1 Tidecoin")
  w.rows[2][1]:SetText(L.tidecoin_likes.." ("..likes..")")
  w.rows[2][2]:SetText("+3 Tidecoin")
  w:Show()
  return w
end

local ADDON,BT=...
local W={}
BT.TrustRenewal=W
local T=BT.Trust
local DAY=86400
local words={
 en={title="The Renewal of the Oath", broken="The Broken Seal", policy="Company seal", roster="Officer register",
  days="days remaining", hours="hours remaining", expired="Expired or missing", current="Current", changed="Your officer roster changed.",
  revoke="An officer lost authority. Publish the updated register promptly.", renew="Your officer register needs renewal.",
  sign="Seal updated register", refresh="Refresh", success="Register signed. Synchronization will follow.",
  fail="Not signed: check your delegated key, rank and current register.", working="Signing…",
  denied="Only the nominated delegate can sign this register.", secret="Only your delegated private key. Never use GM, Officer or Backup keys here.",
  close="Close", inactive="BST is not active.", note="The Company seal is renewed offline by Blacktide leadership. Local registers are renewed by their nominated delegate."},
 es={title="La Renovación del Juramento", broken="El Sello Roto", policy="Sello de la Compañía", roster="Registro de oficiales",
  days="días restantes", hours="horas restantes", expired="Vencido o ausente", current="Vigente", changed="Cambió tu lista de oficiales.",
  revoke="Un oficial perdió autoridad. Publicá cuanto antes el registro actualizado.", renew="Tu registro de oficiales necesita renovación.",
  sign="Sellar registro actualizado", refresh="Actualizar", success="Registro firmado. Se sincronizará.",
  fail="No firmado: revisá tu clave delegada, rango y registro actual.", working="Firmando…",
  denied="Solo el delegado designado puede firmar este registro.", secret="Solo tu clave privada delegada. Nunca uses aquí las claves GM, Officer o Backup.",
  close="Cerrar", inactive="BST no está activo.", note="El mando de Blacktide renueva el sello de la Compañía fuera del juego. Cada delegado renueva el registro local."},
 fr={title="Le Renouvellement du Serment", broken="Le Sceau brisé", policy="Sceau de la Compagnie", roster="Registre des officiers",
  days="jours restants", hours="heures restantes", expired="Expiré ou manquant", current="Valide", changed="La liste des officiers a changé.",
  revoke="Un officier a perdu son autorité. Publie rapidement le registre à jour.", renew="Le registre des officiers doit être renouvelé.",
  sign="Sceller le registre", refresh="Actualiser", success="Registre signé. La synchronisation suivra.",
  fail="Non signé : vérifie la clé déléguée, le rang et le registre.", working="Signature…",
  denied="Seul le délégué désigné peut signer ce registre.", secret="Uniquement ta clé privée déléguée. Jamais les clés GM, Officer ou Backup.",
  close="Fermer", inactive="BST est inactif.", note="Le commandement renouvelle le sceau hors jeu. Chaque délégué renouvelle son registre local."},
 pt={title="A Renovação do Juramento", broken="O Selo Rompido", policy="Selo da Companhia", roster="Registro de oficiais",
  days="dias restantes", hours="horas restantes", expired="Expirado ou ausente", current="Válido", changed="A lista de oficiais foi alterada.",
  revoke="Um oficial perdeu autoridade. Publique o registro atualizado rapidamente.", renew="O registro de oficiais precisa de renovação.",
  sign="Selar registro atualizado", refresh="Atualizar", success="Registro assinado. A sincronização virá.",
  fail="Não assinado: confira a chave delegada, o cargo e o registro.", working="Assinando…",
  denied="Somente o delegado designado pode assinar este registro.", secret="Somente sua chave privada delegada. Nunca use aqui as chaves GM, Officer ou Backup.",
  close="Fechar", inactive="BST não está ativo.", note="O comando renova o selo fora do jogo. Cada delegado renova seu registro local."}
}
local function L() return words[BT.ResolveLang(BT.db and BT.db.lang)] or words.en end
function W.Label() return L().title end
local function eligible() return T.Enabled() and T.Domain() and BT.RealOfficerSelf() end
function W.Stage(expires,now)
  if type(expires)~="number" or expires<=now then return 0 end
  local n=(expires-now)/DAY
  for _,d in ipairs({1,3,7,15,30}) do if n<=d then return d end end
end
local function remaining(s)
  local l=L()
  if not s.active or type(s.expires)~="number" then return l.expired end
  local n=s.expires-BT.Now()
  if n<=0 then return l.expired end
  if n<DAY then return math.max(1,math.ceil(n/3600)).." "..l.hours end
  return math.ceil(n/DAY).." "..l.days
end
local function changeText(change)
  local l=L()
  return change=="revocation" and l.revoke or change=="changed" and l.changed
    or (change=="renewal" or change=="missing") and l.renew or l.current
end
-- Once per warning threshold per character per signed version; no secrets.
local function notice(key,stage,title,msg)
  if stage==nil or not BT.db then return end
  local k=(T.Domain() or "").."|"..(BT.me or "").."|"..key
  local all=BT.db.bstRenewalNotices
  if type(all)~="table" then all={};BT.db.bstRenewalNotices=all end
  local old=all[k]
  if old==stage then return end
  local n=0
  for _ in pairs(all) do n=n+1 end
  if n>200 then all={};BT.db.bstRenewalNotices=all end
  all[k]=stage
  BT.Print(title..": "..msg)
  if BT.Alerts and BT.Alerts.Push then BT.Alerts.Push({title=title,text=msg,kind="bst",sound="officer"}) end
end
local lastChange, lastChangeAt
function W.Check()
  if not eligible() then return end
  local l=L()
  local now=BT.Now()
  local s=T.Status()
  notice("policy:"..tostring(s.version),s.active and W.Stage(s.expires,now) or (not s.active and 0 or nil),l.title,l.policy..": "..remaining(s))
  if s.active then
    for _,c in pairs(BT.Config.guilds) do
      if c.company=="blacktide" and T.IsAdmitted(c.displayName) then
        local r=T.RosterStatus(c.displayName)
        notice("roster:"..c.key..":"..tostring(r.expires),r.active and W.Stage(r.expires,now) or (not r.active and 0 or nil),
          l.title,c.displayName..": "..remaining(r))
      end
    end
    local change=T.LocalRosterChange()
    if change=="current" then lastChange=nil
    elseif change and change~="renewal" and (lastChange~=change or not lastChangeAt or now-lastChangeAt>=DAY) then
      lastChange,lastChangeAt=change,now
      local title=change=="revocation" and l.broken or l.title
      BT.Print(title..": "..changeText(change))
      if BT.Alerts and BT.Alerts.Push then BT.Alerts.Push({title=title,text=changeText(change),kind="bst",sound="officer"}) end
    end
  end
end
local win,body,field,action,status,busy
local function clear() if field then field:SetText("");field:ClearFocus() end end
local function render()
  if not eligible() then win:Hide();return end
  local l=L()
  local change=T.LocalRosterChange()
  win.title:SetText(change=="revocation" and l.broken or l.title)
  local lines={l.note,"",l.policy..": "..remaining(T.Status())}
  for _,c in pairs(BT.Config.guilds) do
    if c.company=="blacktide" and T.IsAdmitted(c.displayName) then
      lines[#lines+1]=c.displayName.." — "..l.roster..": "..remaining(T.RosterStatus(c.displayName))
    end
  end
  lines[#lines+1]="";lines[#lines+1]=changeText(change)
  local delegate=T.LocalDelegation()
  lines[#lines+1]=delegate and l.secret or l.denied
  body:SetText(table.concat(lines,"\n"))
  local can=delegate and change and change~="current" and not busy
  field:SetShown(can and true or false)
  action:SetEnabled(can and true or false)
  action:SetLabel(l.sign)
end
local function sign()
  if busy or not eligible() or not T.LocalDelegation() then clear();return end
  local raw=field:GetText()
  clear();busy=true;render();status:SetText(L().working)
  T.SignOwnRoster(raw,function(ok)
    busy=false
    if win:IsShown() then render();status:SetText(ok and L().success or L().fail) end
    if ok then W.Check() end
  end)
  raw=nil
end
local function build()
  local UI=BT.UI
  win=UI.Window("BlacktideTrustRenewal",650,430,nil,{crest=true,plaqueW=350,contentTop=52})
  local c=win.content
  body=UI.Text(c,"GameFontHighlight");body:SetPoint("TOPLEFT",10,0);body:SetWidth(590);body:SetJustifyH("LEFT")
  field=UI.EditBox(c,590,30);field:SetPoint("BOTTOMLEFT",10,70);field:SetMaxLetters(1024);field:SetPassword(true)
  field:SetScript("OnEnterPressed",function() sign() end)
  status=UI.Text(c,"GameFontHighlightSmall");status:SetPoint("BOTTOMLEFT",10,42);status:SetWidth(590)
  action=UI.Button(c,250,30,nil,sign);action:SetPoint("BOTTOMLEFT",10,0);action:SetPadKey("PAD1")
  local refresh=UI.Button(c,140,30,nil,function() clear();render() end);refresh:SetPoint("BOTTOMRIGHT",-10,0);refresh:SetLabel(L().refresh);refresh:SetPadKey("PAD3")
  win.ctx.onAction=function(a)
    if a=="BACK" then win:Hide()
    elseif a=="ACCEPT" and action:IsEnabled() then sign()
    elseif a=="ALT" then clear();render() end
  end
  win:HookScript("OnHide",clear)
end
function W.Open()
  if not eligible() then BT.Print(L().inactive);return end
  if InCombatLockdown and InCombatLockdown() then return end
  if not win then build() end
  clear();status:SetText("");render();win:Show()
end
local queued=false
local function changed()
  if win and win:IsShown() and not eligible() then win:Hide() end
  if queued or not eligible() then return end
  queued=true;BT.After(2,function()
    queued=false;W.Check()
    if win and win:IsShown() then clear();render() end
  end)
end
BT.On("GUILD_ROSTER_UPDATE",changed)
BT.On("PLAYER_GUILD_UPDATE",changed)

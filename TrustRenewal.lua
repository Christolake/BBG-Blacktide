local ADDON,BT=...
local W={}
BT.TrustRenewal=W
local T=BT.Trust
local DAY=86400
local words={
 en={title="Officer List & Renewal", broken="Officer Access Changed", policy="Company approval", roster="Officer list",
  days="days remaining", hours="hours remaining", expired="Expired or missing", current="All up to date. Nothing to do.", changed="Your officer list changed. Update it.",
  revoke="An officer lost access. Update the list now.", renew="Your officer list needs an update.",
  sign="Sign & Share Officer List", refresh="Check Again", success="List updated. It will be shared with the Company.",
  fail="Could not update. Check your update key and ask your guild leader if needed.", working="Updating…",
  denied="Ask the officer chosen to update your guild's list.", secret="Enter your officer-list update key below. Never use GM, Officer or Backup keys here.",
  close="Close", inactive="Company approval is off.", note="Blacktide leadership renews Company approval in Blacktide Console (outside WoW). The chosen officer updates their own guild's list here.",
  waiting="Not ready. Wait for the Company approval and guild list.",
  checked="Status checked. The guild list refreshes when available."},
 es={title="Lista de oficiales y renovación", broken="Cambió el acceso de un oficial", policy="Aprobación de la Compañía", roster="Lista de oficiales",
  days="días restantes", hours="horas restantes", expired="Vencido o faltante", current="Todo al día. No tenés que hacer nada.", changed="Cambió tu lista de oficiales. Actualizala.",
  revoke="Un oficial perdió acceso. Actualizá la lista ahora.", renew="Tu lista de oficiales necesita actualizarse.",
  sign="Firmar y compartir lista de oficiales", refresh="Comprobar", success="Lista actualizada. Se compartirá con la Compañía.",
  fail="No se pudo actualizar. Revisá tu clave y consultá al líder si hace falta.", working="Actualizando…",
  denied="Pedile al oficial elegido que actualice la lista de tu hermandad.", secret="Ingresá abajo tu clave para actualizar la lista. Nunca uses claves GM, Officer o Backup acá.",
  close="Cerrar", inactive="La aprobación de la Compañía está desactivada.", note="El mando de Blacktide renueva la aprobación de la Compañía en Blacktide Console (fuera de WoW). El oficial elegido actualiza acá la lista de su hermandad.",
  waiting="Aún no está listo. Esperá la aprobación y la lista de tu hermandad.",
  checked="Estado comprobado. La lista se actualiza cuando esté disponible."},
 fr={title="Liste des officiers et renouvellement", broken="Accès d'un officier modifié", policy="Approbation de la Compagnie", roster="Liste des officiers",
  days="jours restants", hours="heures restantes", expired="Expiré ou manquant", current="Tout est à jour. Rien à faire.", changed="Ta liste a changé. Mets-la à jour.",
  revoke="Un officier a perdu son accès. Mets la liste à jour.", renew="Ta liste d'officiers doit être mise à jour.",
  sign="Signer et partager la liste des officiers", refresh="Vérifier", success="Liste mise à jour. Elle sera partagée avec la Compagnie.",
  fail="Échec. Vérifie ta clé et demande au chef au besoin.", working="Mise à jour…",
  denied="Demande à l'officier choisi de mettre la liste à jour.", secret="Saisis ta clé de mise à jour. Jamais les clés GM, Officer ou Backup ici.",
  close="Fermer", inactive="L'approbation de la Compagnie est désactivée.", note="Le commandement de Blacktide renouvelle l'approbation de la Compagnie dans Blacktide Console (hors de WoW). L'officier choisi met ici à jour la liste de sa guilde.",
  waiting="Pas encore prêt. Attends l'approbation et la liste.",
  checked="État vérifié. La liste se met à jour lorsqu'elle est disponible."},
 pt={title="Lista de oficiais e renovação", broken="Acesso de oficial alterado", policy="Aprovação da Companhia", roster="Lista de oficiais",
  days="dias restantes", hours="horas restantes", expired="Expirado ou ausente", current="Tudo em dia. Nada a fazer.", changed="Sua lista mudou. Atualize-a.",
  revoke="Um oficial perdeu acesso. Atualize a lista agora.", renew="Sua lista de oficiais precisa ser atualizada.",
  sign="Assinar e compartilhar lista de oficiais", refresh="Verificar", success="Lista atualizada. Será compartilhada com a Companhia.",
  fail="Não foi possível atualizar. Confira sua chave e consulte o líder.", working="Atualizando…",
  denied="Peça ao oficial escolhido para atualizar a lista da guilda.", secret="Digite abaixo sua chave de atualização. Nunca use as chaves GM, Officer ou Backup aqui.",
  close="Fechar", inactive="A aprovação da Companhia está desativada.", note="O comando da Blacktide renova a aprovação da Companhia no Blacktide Console (fora do WoW). O oficial escolhido atualiza aqui a lista da guilda.",
  waiting="Ainda não está pronto. Aguarde a aprovação e a lista.",
  checked="Situação verificada. A lista é atualizada quando disponível."}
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
  return not change and l.waiting or change=="revocation" and l.revoke or change=="changed" and l.changed
    or (change=="renewal" or change=="missing") and l.renew or l.current
end
-- Expired and missing are one outage even if sync replaces the local record.
-- Keep normal renewal thresholds separate from urgent access changes.
local function due(key,version,stage,now)
  if stage==nil or not BT.db then return false end
  local scope=T.Domain().."|"..(BT.me or "").."|"..key
  local k=scope..":"..(stage==0 and "unavailable" or tostring(version))
  local all=BT.db.bstRenewalNotices
  if type(all)~="table" then all={};BT.db.bstRenewalNotices=all end
  local old=all[k]
  if stage==0 then
    if type(old)=="number" and now>=old and now-old<DAY then return false end
  elseif old==stage then return false end
  local n=0
  for _ in pairs(all) do n=n+1 end
  if n>200 then
    for id in pairs(all) do
      if not id:match(":unavailable$") then all[id]=nil end
    end
  end
  all[k]=stage==0 and now or stage
  return true
end
local function notify(title,msg)
  local push=BT.Alerts and BT.Alerts.Push
  if not push or not BT.db.alertChat then BT.Print(title..": "..msg) end
  if push then push({title=title,text=msg,kind="bst",sound="officer"}) end
end
local lastChange,lastChangeAt
function W.Check()
  if not eligible() or not BT.db then return end
  local l,now=L(),BT.Now()
  local messages={}
  local function inspect(key,version,label,state)
    local stage=0
    if state.active then stage=W.Stage(state.expires,now) end
    if due(key,version,stage,now) then
      messages[#messages+1]=label..": "..remaining(state)
    end
  end
  local s=T.Status()
  inspect("policy",s.version,l.policy,s)
  if s.active then
    for _,c in pairs(BT.Config.guilds) do
      if c.company=="blacktide" and T.IsAdmitted(c.displayName) then
        local r=T.RosterStatus(c.displayName)
        inspect("roster:"..c.key,r.expires,c.displayName,r)
      end
    end
    local change=T.LocalRosterChange()
    if change=="current" then lastChange=nil
    elseif (change=="changed" or change=="revocation") and
      (lastChange~=change or not lastChangeAt or now-lastChangeAt>=DAY) then
      lastChange,lastChangeAt=change,now
      if change=="revocation" then notify(l.broken,l.revoke)
      else messages[#messages+1]=l.changed end
    end
  end
  if #messages>0 then notify(l.title,table.concat(messages," / ")) end
end
local win,body,field,action,status,busy,refresh,close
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
  if change and change~="current" then lines[#lines+1]=delegate and l.secret or l.denied end
  body:SetText(table.concat(lines,"\n"))
  local can=delegate and change and change~="current" and not busy
  field:SetShown(can and true or false)
  action:SetEnabled(can and true or false)
  action:SetLabel(l.sign)
  refresh:SetLabel(l.refresh);close:SetLabel(l.close)
  refresh:SetEnabled(not busy)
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
local function refreshStatus()
  if busy or not eligible() then return end
  clear();render()
  BT.RequestRoster(false)
  status:SetText(L().checked)
end
local function build()
  local UI=BT.UI
  win=UI.Window("BlacktideTrustRenewal",650,468,nil,{crest=true,plaqueW=350,contentTop=90})
  local c=win.content
  body=UI.Text(c,BT.Font("GameFontHighlight"));body:SetPoint("TOPLEFT",10,0);body:SetWidth(590);body:SetJustifyH("LEFT")
  field=UI.EditBox(c,590,30);field:SetPoint("BOTTOMLEFT",10,70);field:SetMaxLetters(1024);field:SetPassword(true)
  field:SetScript("OnEnterPressed",function() sign() end)
  status=UI.Text(c,BT.Font("GameFontHighlightSmall"));status:SetPoint("BOTTOMLEFT",10,42);status:SetWidth(590);status:SetJustifyH("LEFT")
  action=UI.Button(c,250,30,nil,sign);action:SetPoint("BOTTOMLEFT",10,0);action:SetPadKey("PAD1")
  refresh=UI.Button(c,140,30,nil,refreshStatus);refresh:SetPoint("LEFT",action,"RIGHT",10,0);refresh:SetPadKey("PAD3")
  close=UI.Button(c,115,30,nil,function() win:Hide() end);close:SetPoint("BOTTOMRIGHT",-10,0);close:SetPadKey("PAD2")
  win.ctx.onAction=function(a)
    if a=="BACK" then win:Hide()
    elseif a=="ACCEPT" and action:IsEnabled() then sign()
    elseif a=="ALT" then refreshStatus() end
  end
  win:HookScript("OnHide",clear)
end
function W.Open()
  if not eligible() then BT.Print(L().inactive);return end
  if InCombatLockdown and InCombatLockdown() then return end
  if not win then build() end
  clear();status:SetText("");render();win:Show()
end
-- TrustSync performs the first automatic check after the login sync window.
local queued,started=false,false
BT.On("PLAYER_LOGIN",function() BT.After(90,function() started=true end) end)
local function changed()
  if win and win:IsShown() and not eligible() then win:Hide() end
  if queued or not eligible() or (not started and not (win and win:IsShown())) then return end
  queued=true;BT.After(2,function()
    queued=false;W.Check()
    if win and win:IsShown() then clear();render() end
  end)
end
BT.On("GUILD_ROSTER_UPDATE",changed)
BT.On("PLAYER_GUILD_UPDATE",changed)

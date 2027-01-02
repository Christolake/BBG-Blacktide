local ADDON, BT = ...
local W = {}
BT.TrustSetup = W

-- Presentation only. Neither the wizard nor its saved reminder grants authority.
local words = {
  en = {
    title="Company Setup", label="Set Up Company Access", step="Step %d of 5",
    primary="Blacktide leader", officer="Officer", denied="This guide is for eligible Company officers.",
    combat="Open this guide when you are out of combat.", disabled="Preview only: Company access isn't switched on in this version.",
    back="Back", next="Next", later="Finish Later", done="Close", export="Select Officer List", import="Add Pasted File", refresh="Check Status",
    ready="Verified", pending="Pending", policy="Company approval", own="You are on the officer list", channel="Shared chat (your game)", notadmitted="Not approved",
    good="Your setup is ready. Test shared chat with the other guild.",
    wait="Some steps are still missing. You can come back later.",
    exported="List selected. Press Ctrl+C and send it privately to Blacktide leadership.",
    noexport="The guild roster is not ready. Wait a moment and try again.",
    accepted="File added.", rejected="Could not add this file. Ask Blacktide leadership for the correct file.",
    heading={"Welcome to the Company","Get your officer list","Create or get the files","Add the files in WoW","Check your setup"},
    welcome="Blacktide and The Tide Rises march as one Company. This guide helps officers set up shared chat and officer access. You can stop and return later.",
    roster="Click Select Officer List. Press Ctrl+C, then send the list privately to Blacktide leadership. It contains names and ranks only.",
    sign="1. Get both officer lists. Each GM needs a separate update key; an additional officer is optional.\n2. Open Blacktide Console outside WoW. Choose Set up / renew.\n3. Send the three finished public files to the officers.",
    receive="Ask Blacktide leadership for the three public files.\nIf you were picked to update your guild's officer list, use the Create update key tab in Console first and send only its public file to leadership.",
    secrets="Never enter your GM, Officer or Backup private key here.",
    paste="Open each public text file. Copy all its contents and paste below. Add the Company approval first, then the two officer lists.",
    check="These are the checks on your own game. The other guild must receive the files too."
  },
  es = {
    title="Preparar la Compañía", label="Preparar acceso a la Compañía", step="Paso %d de 5",
    primary="Mando de Blacktide", officer="Oficial", denied="Esta guía es para oficiales habilitados de la Compañía.",
    combat="Abrí esta guía cuando estés fuera de combate.", disabled="Solo vista previa: el acceso a la Compañía no está activado en esta versión.",
    back="Atrás", next="Siguiente", later="Terminar después", done="Cerrar", export="Seleccionar lista de oficiales", import="Agregar archivo pegado", refresh="Comprobar estado",
    ready="Verificado", pending="Pendiente", policy="Aprobación de la Compañía", own="Estás en la lista de oficiales", channel="Chat compartido (tu juego)", notadmitted="No aprobada",
    good="Todo listo en tu juego. Probá el chat con la otra hermandad.",
    wait="Faltan algunos pasos. Podés volver más tarde.",
    exported="Lista seleccionada. Presioná Ctrl+C y enviala en privado al mando de Blacktide.",
    noexport="La lista de la hermandad no está lista. Esperá un momento y volvé a intentar.",
    accepted="Archivo agregado.", rejected="No se pudo agregar el archivo. Pedile al mando de Blacktide el archivo correcto.",
    heading={"Bienvenido a la Compañía","Obtené tu lista de oficiales","Creá o recibí los archivos","Agregá los archivos en WoW","Comprobá tu acceso"},
    welcome="Blacktide y The Tide Rises marchan como una sola Compañía. Esta guía te ayuda a preparar el chat compartido y el acceso de oficiales. Podés volver más tarde.",
    roster="Hacé clic en Seleccionar lista de oficiales. Presioná Ctrl+C y enviala en privado al mando de Blacktide. Solo contiene nombres y rangos.",
    sign="1. Reuní ambas listas. Cada GM necesita su clave de actualización; un oficial adicional es opcional.\n2. Abrí Blacktide Console fuera de WoW. Elegí Set up / renew.\n3. Seguí los pasos y enviá los tres archivos públicos a los oficiales.",
    receive="Pedile al mando de Blacktide los tres archivos públicos.\nSi te eligieron para actualizar la lista de tu hermandad, usá primero la pestaña Create update key de Console y enviá solo su archivo público al mando.",
    secrets="Nunca ingreses acá tu clave privada GM, Officer o Backup.",
    paste="Abrí cada archivo de texto público. Copiá todo su contenido y pegalo abajo. Agregá primero la aprobación de la Compañía y luego las dos listas.",
    check="Estas comprobaciones son de tu juego. La otra hermandad también debe recibir los archivos."
  },
  fr = {
    title="Préparer la Compagnie", label="Préparer l'accès à la Compagnie", step="Étape %d sur 5",
    primary="Chef de Blacktide", officer="Officier", denied="Ce guide est réservé aux officiers admissibles de la Compagnie.",
    combat="Ouvre ce guide hors combat.", disabled="Aperçu seulement : l'accès à la Compagnie n'est pas activé dans cette version.",
    back="Retour", next="Suivant", later="Finir plus tard", done="Fermer", export="Sélectionner la liste des officiers", import="Ajouter le fichier collé", refresh="Vérifier l'état",
    ready="Vérifié", pending="En attente", policy="Approbation de la Compagnie", own="Tu es sur la liste des officiers", channel="Clavardage partagé (ton jeu)", notadmitted="Non approuvée",
    good="Ton jeu est prêt. Teste le clavardage avec l'autre guilde.",
    wait="Il manque des étapes. Tu peux revenir plus tard.",
    exported="Liste sélectionnée. Appuie sur Ctrl+C et envoie-la en privé au commandement de Blacktide.",
    noexport="La liste de guilde n'est pas prête. Attends un instant et réessaie.",
    accepted="Fichier ajouté.", rejected="Impossible d'ajouter ce fichier. Demande le bon fichier au commandement de Blacktide.",
    heading={"Bienvenue dans la Compagnie","Obtiens ta liste d'officiers","Crée ou reçois les fichiers","Ajoute les fichiers dans WoW","Vérifie ton accès"},
    welcome="Blacktide et The Tide Rises marchent dans une seule Compagnie. Ce guide aide à préparer le clavardage partagé et l'accès des officiers. Tu peux revenir plus tard.",
    roster="Clique sur Sélectionner la liste des officiers. Appuie sur Ctrl+C et envoie-la en privé au commandement. Elle contient seulement les noms et les rangs.",
    sign="1. Rassemble les deux listes. Chaque GM a besoin de sa clé de mise à jour; un officier supplémentaire est facultatif.\n2. Ouvre Blacktide Console hors de WoW et choisis Set up / renew.\n3. Suis les étapes et envoie les trois fichiers publics aux officiers.",
    receive="Demande les trois fichiers publics au commandement de Blacktide.\nSi tu dois mettre à jour la liste de ta guilde, utilise d'abord l'onglet Create update key de Console et envoie seulement son fichier public.",
    secrets="Ne saisis jamais ici ta clé privée GM, Officer ou Backup.",
    paste="Ouvre chaque fichier texte public. Copie tout son contenu et colle-le ci-dessous. Ajoute d'abord l'approbation de la Compagnie, puis les deux listes.",
    check="Ces vérifications concernent ton jeu. L'autre guilde doit aussi recevoir les fichiers."
  },
  pt = {
    title="Preparar a Companhia", label="Preparar acesso à Companhia", step="Etapa %d de 5",
    primary="Líder da Blacktide", officer="Oficial", denied="Este guia é para oficiais habilitados da Companhia.",
    combat="Abra este guia fora de combate.", disabled="Apenas prévia: o acesso à Companhia não está ativado nesta versão.",
    back="Voltar", next="Avançar", later="Concluir depois", done="Fechar", export="Selecionar lista de oficiais", import="Adicionar arquivo colado", refresh="Verificar situação",
    ready="Verificado", pending="Pendente", policy="Aprovação da Companhia", own="Você está na lista de oficiais", channel="Chat compartilhado (seu jogo)", notadmitted="Não aprovada",
    good="Seu jogo está pronto. Teste o chat com a outra guilda.",
    wait="Faltam algumas etapas. Você pode voltar depois.",
    exported="Lista selecionada. Pressione Ctrl+C e envie em privado ao comando da Blacktide.",
    noexport="A lista da guilda não está pronta. Aguarde e tente novamente.",
    accepted="Arquivo adicionado.", rejected="Não foi possível adicionar o arquivo. Peça o arquivo correto ao comando da Blacktide.",
    heading={"Bem-vindo à Companhia","Obtenha sua lista de oficiais","Crie ou receba os arquivos","Adicione os arquivos no WoW","Verifique seu acesso"},
    welcome="Blacktide e The Tide Rises marcham como uma só Companhia. Este guia ajuda a preparar o chat compartilhado e o acesso de oficiais. Você pode voltar depois.",
    roster="Clique em Selecionar lista de oficiais. Pressione Ctrl+C e envie em privado ao comando. A lista só contém nomes e patentes.",
    sign="1. Reúna as duas listas. Cada GM precisa de uma chave de atualização; um oficial adicional é opcional.\n2. Abra Blacktide Console fora do WoW e escolha Set up / renew.\n3. Siga as etapas e envie os três arquivos públicos aos oficiais.",
    receive="Peça os três arquivos públicos ao comando da Blacktide.\nSe você foi escolhido para atualizar a lista da guilda, use primeiro a aba Create update key do Console e envie apenas o arquivo público.",
    secrets="Nunca digite aqui sua chave privada GM, Officer ou Backup.",
    paste="Abra cada arquivo de texto público. Copie todo o conteúdo e cole abaixo. Adicione primeiro a aprovação da Companhia e depois as duas listas.",
    check="Estas verificações são do seu jogo. A outra guilda também precisa receber os arquivos."
  }
}
local function L() return words[BT.ResolveLang(BT.db and BT.db.lang)] or words.en end
function W.Label() return L().label end
function W.Help() return "/bt bst setup - "..L().label end
function W.Role()
  if not BT.Trust.Domain() or not BT.RealOfficerSelf() then return nil end
  local _,_,rank = GetGuildInfo("player")
  local c = BT.MyGuildCfg()
  return c and c.key=="blacktide" and (rank==0 or rank==1) and "primary" or "officer"
end
function W.State()
  local t=BT.Trust
  local s={policy=t.Status().active, guilds={}, channel=false}
  local all=s.policy
  for _,c in pairs(BT.Config.guilds) do
    if c.company=="blacktide" then
      local admitted=t.IsAdmitted(c.displayName)
      if admitted or c.key=="blacktide" or c.displayName=="The Tide Rises" then
        local active=admitted and t.RosterStatus(c.displayName).active
        s.guilds[#s.guilds+1]={name=c.displayName, admitted=admitted, active=active}
        all=all and active
      end
    end
  end
  table.sort(s.guilds,function(a,b) return a.name<b.name end)
  local selfName=BT.Officers.Full(BT.me)
  s.own=false
  if selfName then
    for _,name in ipairs(t.RosterNames(BT.GuildName()) or {}) do
      if name:lower()==selfName:lower() then s.own=true;break end
    end
  end
  s.channel=t.Enabled() and BT.Fleet.TrustStamp()~=nil and BT.Fleet.Id()~=nil
  s.ready=t.Enabled() and all and s.own and s.channel
  return s
end
function W.ImportPublic(raw)
  if not W.Role() or not BT.Trust.Enabled() or type(raw)~="string" then return false end
  local ok=BT.Trust.ImportPasted(raw,false)
  if ok and BT.TrustSync then BT.TrustSync.Announce() end
  return ok
end
local function reminderKey()
  local d=BT.Trust.Domain()
  if not d or not BT.me or not BT.GuildName() then return end
  return d.."|"..BT.GuildName().."|"..BT.me
end
function W.ShouldAuto()
  local k=reminderKey()
  return k and W.Role() and BT.Trust.Enabled() and BT.db
    and not (type(BT.db.bstSetupSeen)=="table" and BT.db.bstSetupSeen[k])
    and not (InCombatLockdown and InCombatLockdown())
end
local win, heading, subtitle, body, notice, entry, entryScroll, action, back, nextBtn, later
local page=1
local function clear()
  entry:SetText(""); entry:ClearFocus()
end
local function statusLine(name,ok,absent)
  return name..": "..(ok and "|cff6fae8f"..L().ready or "|cffb89a62"..(absent and L().notadmitted or L().pending)).."|r"
end
-- Shared read-only diagnostics. The wizard and renewal tool keep their
-- own permission checks. Viewing this page never acknowledges a reminder.
function W.Overview()
  if not W.Role() then return BT.L.setup_rank_wait,"" end
  local l=L()
  if not BT.Trust.Enabled() then return l.disabled,BT.L.setup_local_only end
  local s=W.State()
  local lines={statusLine(l.policy,s.policy)}
  local nextStep
  local expires=BT.Trust.Status().expires
  if not s.policy then nextStep=BT.L.setup_check_policy end
  for _,g in ipairs(s.guilds) do
    lines[#lines+1]=statusLine(g.name,g.active,s.policy and not g.admitted)
    if not g.active and not nextStep then nextStep=BT.Lf("setup_check_roster",g.name) end
    local untilAt=BT.Trust.RosterStatus(g.name).expires
    if untilAt and (not expires or untilAt<expires) then expires=untilAt end
  end
  lines[#lines+1]=statusLine(l.own,s.own)
  local channel=BT.Network and BT.Network.CompanyChatStatus and BT.Network.CompanyChatStatus()
  lines[#lines+1]=statusLine(l.channel,s.channel)..(channel and "  ·  "..BT.L["company_status_"..channel] or "")
  if not nextStep and not s.own then nextStep=BT.L.setup_check_self end
  if not nextStep and not s.channel then nextStep=BT.L.setup_check_chat end
  if expires and expires>BT.Now() then
    lines[#lines+1]=BT.Lf("setup_valid_until",date("%Y-%m-%d %H:%M",expires))
    if not nextStep and expires-BT.Now()<=7*86400 then nextStep=BT.L.setup_check_renew end
  end
  return table.concat(lines,"\n"),nextStep or l.good
end
local function render()
  local role=W.Role()
  if not role then win:Hide(); return end
  local l=L()
  clear()
  win.title:SetText(l.title)
  subtitle:SetText(string.format(l.step,page).."  |  "..BT.GuildName().."  |  "..l[role])
  heading:SetText(l.heading[page])
  notice:SetText(not BT.Trust.Enabled() and "|cffb89a62"..l.disabled.."|r" or "")
  local msg=({l.welcome,l.roster,role=="primary" and l.sign or l.receive,l.paste,l.check})[page]
  if page==3 or page==4 then msg=msg.."\n\n"..l.secrets end
  if page==5 then
    local s=W.State()
    local lines={msg,"",statusLine(l.policy,s.policy)}
    for _,g in ipairs(s.guilds) do lines[#lines+1]=statusLine(g.name,g.active,s.policy and not g.admitted) end
    lines[#lines+1]=statusLine(l.own,s.own)
    lines[#lines+1]=statusLine(l.channel,s.channel)
    msg=table.concat(lines,"\n")
    if BT.Trust.Enabled() then notice:SetText(s.ready and "|cff6fae8f"..l.good.."|r" or l.wait) end
  end
  body:SetText(msg)
  entryScroll:SetShown(page==2 or (page==4 and BT.Trust.Enabled()))
  action:SetShown(page==2 or page==4 or page==5)
  action:SetEnabled(page~=4 or BT.Trust.Enabled())
  action:SetLabel(page==2 and l.export or page==4 and l.import or l.refresh)
  back:SetEnabled(page>1); back:SetLabel(l.back)
  nextBtn:SetLabel(page==5 and l.done or l.next)
  later:SetLabel(l.later)
end
local function advance()
  if page==5 then win:Hide() else page=page+1;render() end
end
local function perform()
  if not W.Role() then win:Hide();return end
  if page==2 then
    local raw=BT.Trust.ExportOwnRoster()
    if not raw then BT.RequestRoster(true);notice:SetText(L().noexport);return end
    entry:SetText(raw);entry:SetFocus();entry:HighlightText();notice:SetText(L().exported)
  elseif page==4 then
    local raw=entry:GetText()
    clear()
    local ok=W.ImportPublic(raw)
    notice:SetText(ok and L().accepted or L().rejected)
  elseif page==5 then render() end
end
local function build()
  local UI=BT.UI
  win=UI.Window("BlacktideTrustSetup",650,528,nil,{crest=true,plaqueW=350,contentTop=90})
  local c=win.content
  local function line(font,y)
    local f=UI.Text(c,font);f:SetPoint("TOPLEFT",12,y);f:SetWidth(586);f:SetJustifyH("LEFT");return f
  end
  subtitle=line(BT.Font("GameFontHighlightSmall"),0)
  heading=line(BT.Font("GameFontNormalLarge"),-27)
  body=line(BT.Font("GameFontHighlight"),-60)
  notice=line(BT.Font("GameFontHighlightSmall"),-305)
  entry,entryScroll=UI.ScrollEditBox(c,586,105);entryScroll:SetPoint("TOPLEFT",12,-188);entry:SetMaxLetters(50056)
  back=UI.Button(c,105,30,nil,function() if page>1 then page=page-1;render() end end)
  back:SetPoint("BOTTOMLEFT",12,0)
  later=UI.Button(c,155,30,nil,function() win:Hide() end);later:SetPoint("LEFT",back,"RIGHT",7,0)
  nextBtn=UI.Button(c,115,30,nil,advance);nextBtn:SetPoint("BOTTOMRIGHT",-12,0)
  action=UI.Button(c,220,30,nil,perform);action:SetPoint("BOTTOM",0,38)
  nextBtn:SetPadKey("PAD1");back:SetPadKey("PAD3");action:SetPadKey("PAD4");later:SetPadKey("PAD2")
  win.ctx.onAction=function(a)
    if a=="ACCEPT" then advance()
    elseif a=="ALT" and page>1 then page=page-1;render()
    elseif a=="ALT2" and action:IsShown() and action:IsEnabled() then perform()
    elseif a=="BACK" then win:Hide() end
  end
  win:HookScript("OnHide",clear)
end
function W.Open()
  if not W.Role() then BT.Print(L().denied);return false end
  if InCombatLockdown and InCombatLockdown() then BT.Print(L().combat);return false end
  if not win then build() end
  page=1;render();win:Show()
  local k=reminderKey()
  if k and BT.Trust.Enabled() and BT.db then
    if type(BT.db.bstSetupSeen)~="table" then BT.db.bstSetupSeen={} end
    BT.db.bstSetupSeen[k]=true
  end
  return true
end
local started=false
local function auto()
  if win and win:IsShown() and not W.Role() then win:Hide() end
  if started and W.ShouldAuto() and not (BT.Welcome and BT.Welcome.IsOpen()) then W.Open() end
end
BT.On("PLAYER_LOGIN",function() BT.After(35,function() started=true;auto() end) end)
BT.On("PLAYER_REGEN_ENABLED",auto)
BT.On("PLAYER_GUILD_UPDATE",auto)
BT.On("GUILD_ROSTER_UPDATE",auto)

local ADDON, BT = ...
local W = {}
BT.TrustSetup = W

-- Presentation only. Neither the wizard nor its saved reminder grants authority.
local words = {
  en = {
    title="The Company's Oath", label="Company trust setup", step="Step %d of 5",
    primary="Blacktide leadership", officer="Company officer", denied="This guide is for eligible Company officers.",
    combat="Open this guide when you are out of combat.", disabled="Preparation only: trust is not active in this build.",
    back="Back", next="Next", later="Finish later", done="Close", export="Prepare roster", import="Verify document", refresh="Check again",
    ready="Verified", pending="Pending", policy="Company seal", own="Your signed officer entry", channel="Company chat (this client)", notadmitted="Not admitted",
    good="Your local setup is ready. Confirm shared chat with an officer of the other guild.",
    wait="Not ready yet. You can return whenever the remaining seals arrive.",
    exported="Copy the selected roster (Ctrl+C). Send it privately to Blacktide leadership.",
    noexport="The guild roster is not ready. Wait a moment and try again.",
    accepted="Seal accepted.", rejected="Document not accepted. Ask leadership for the correct signed document.",
    heading={"Gather at the War Council","The Roll of Officers","The Warchief's Seal","Present the Seals","Stand as One"},
    welcome="Blacktide and The Tide Rises march as one Company. We verify which guilds and officers may act in its name. You can leave this guide and return at any time.",
    roster="Prepare your guild's officer list. It contains character names and ranks, not officer notes. Send the list privately to Blacktide leadership.",
    sign="As Blacktide leadership, collect each guild's roster and use the offline signing tool supplied by the developer to sign the Company policy and officer lists. Distribute only the signed documents.",
    receive="Your task is to prepare your roster and obtain the signed Company policy and officer lists from Blacktide leadership. Ordinary officers do not need a signing key. If leadership nominates you as a delegate, use /bt bst renew to maintain your guild's register.",
    secrets="Never enter or share a GM, Officer or Backup private key here. The GM and Backup sign offline. Delegated roster signing has its own window.",
    paste="Paste one signed public document at a time: Company policy first, then the officer lists. Click Verify document for each one.",
    check="These checks reflect this character's actual state, not a simulation. They do not prove that the other guild has received the documents."
  },
  es = {
    title="El Juramento de la Compañía", label="Preparar la confianza de la Compañía", step="Paso %d de 5",
    primary="Mando de Blacktide", officer="Oficial de la Compañía", denied="Esta guía es para oficiales habilitados de la Compañía.",
    combat="Abrí esta guía cuando estés fuera de combate.", disabled="Solo preparación: la confianza está desactivada en esta build.",
    back="Atrás", next="Siguiente", later="Terminar después", done="Cerrar", export="Preparar lista", import="Verificar documento", refresh="Comprobar de nuevo",
    ready="Verificado", pending="Pendiente", policy="Sello de la Compañía", own="Tu registro de oficial firmado", channel="Chat de la Compañía (este cliente)", notadmitted="No admitida",
    good="Tu preparación local está lista. Confirmá el chat con un oficial de la otra hermandad.",
    wait="Aún no está listo. Podés volver cuando lleguen los sellos restantes.",
    exported="Copiá la lista seleccionada (Ctrl+C). Enviala en privado al mando de Blacktide.",
    noexport="La lista de la hermandad no está lista. Esperá un momento y volvé a intentar.",
    accepted="Sello aceptado.", rejected="Documento rechazado. Pedile al mando el documento firmado correcto.",
    heading={"Reunión del Consejo de Guerra","El Registro de Oficiales","El Sello del Jefe de Guerra","Presentá los Sellos","Marchamos como Uno"},
    welcome="Blacktide y The Tide Rises marchan como una sola Compañía. Verificamos qué hermandades y oficiales pueden actuar en su nombre. Podés salir y regresar a esta guía cuando quieras.",
    roster="Prepará la lista de oficiales de tu hermandad. Contiene nombres de personajes y rangos, no notas de oficiales. Enviala en privado al mando de Blacktide.",
    sign="Como mando de Blacktide, reuní las listas de cada hermandad y usá la herramienta de firma fuera del juego que entrega el desarrollador para firmar la política de la Compañía y las listas. Distribuí solo los documentos firmados.",
    receive="Tu tarea es preparar tu lista y obtener la política y listas firmadas del mando de Blacktide. Los oficiales ordinarios no necesitan clave de firma. Si el mando te designa delegado, usá /bt bst renew para mantener el registro de tu hermandad.",
    secrets="Nunca ingreses ni compartas aquí una clave privada GM, Officer o Backup. GM y Backup firman fuera del juego. Los delegados firman registros en su propia ventana.",
    paste="Pegá un documento público firmado a la vez: primero la política de la Compañía y luego las listas de oficiales. Pulsá Verificar documento para cada uno.",
    check="Estas comprobaciones reflejan el estado real de este personaje, no una simulación. No demuestran que la otra hermandad haya recibido los documentos."
  },
  fr = {
    title="Le Serment de la Compagnie", label="Préparer la confiance de la Compagnie", step="Étape %d sur 5",
    primary="Commandement de Blacktide", officer="Officier de la Compagnie", denied="Ce guide est réservé aux officiers admissibles de la Compagnie.",
    combat="Ouvre ce guide hors combat.", disabled="Préparation seulement : la confiance est désactivée dans cette version.",
    back="Retour", next="Suivant", later="Finir plus tard", done="Fermer", export="Préparer la liste", import="Vérifier le document", refresh="Vérifier de nouveau",
    ready="Vérifié", pending="En attente", policy="Sceau de la Compagnie", own="Ton inscription signée", channel="Clavardage de la Compagnie (ce client)", notadmitted="Non admise",
    good="La préparation locale est terminée. Confirme le clavardage avec un officier de l'autre guilde.",
    wait="Pas encore prêt. Reviens lorsque les sceaux manquants seront arrivés.",
    exported="Copie la liste sélectionnée (Ctrl+C). Envoie-la en privé au commandement de Blacktide.",
    noexport="La liste de guilde n'est pas prête. Attends un instant et réessaie.",
    accepted="Sceau accepté.", rejected="Document refusé. Demande au commandement le bon document signé.",
    heading={"Au Conseil de guerre","Le Registre des officiers","Le Sceau du Chef de guerre","Présente les sceaux","Marchons comme un seul"},
    welcome="Blacktide et The Tide Rises marchent dans une seule Compagnie. Nous vérifions quelles guildes et quels officiers peuvent agir en son nom. Tu peux revenir à ce guide en tout temps.",
    roster="Prépare la liste des officiers de ta guilde. Elle contient les noms des personnages et les rangs, sans notes d'officiers. Envoie-la en privé au commandement de Blacktide.",
    sign="Au commandement de Blacktide, rassemble les listes de chaque guilde et utilise l'outil de signature hors jeu fourni par le développeur pour signer la politique et les listes. Distribue seulement les documents signés.",
    receive="Prépare ta liste et obtiens la politique et les listes signées du commandement de Blacktide. Les officiers ordinaires n'ont pas besoin de clé. Si tu es délégué, utilise /bt bst renew pour maintenir le registre de ta guilde.",
    secrets="Ne saisis ni ne partage ici une clé privée GM, Officer ou Backup. GM et Backup signent hors jeu. Les délégués signent les registres dans leur fenêtre.",
    paste="Colle un document public signé à la fois : la politique de la Compagnie, puis les listes d'officiers. Clique sur Vérifier le document pour chacun.",
    check="Ces vérifications montrent l'état réel de ce personnage, pas une simulation. Elles ne prouvent pas que l'autre guilde a reçu les documents."
  },
  pt = {
    title="O Juramento da Companhia", label="Preparar a confiança da Companhia", step="Etapa %d de 5",
    primary="Comando da Blacktide", officer="Oficial da Companhia", denied="Este guia é para oficiais habilitados da Companhia.",
    combat="Abra este guia fora de combate.", disabled="Apenas preparação: a confiança está desativada nesta versão.",
    back="Voltar", next="Avançar", later="Concluir depois", done="Fechar", export="Preparar lista", import="Verificar documento", refresh="Verificar novamente",
    ready="Verificado", pending="Pendente", policy="Selo da Companhia", own="Seu registro de oficial assinado", channel="Chat da Companhia (este cliente)", notadmitted="Não admitida",
    good="Sua preparação local está pronta. Confirme o chat com um oficial da outra guilda.",
    wait="Ainda não está pronto. Volte quando os selos restantes chegarem.",
    exported="Copie a lista selecionada (Ctrl+C). Envie-a em privado ao comando da Blacktide.",
    noexport="A lista da guilda não está pronta. Aguarde e tente novamente.",
    accepted="Selo aceito.", rejected="Documento recusado. Peça ao comando o documento assinado correto.",
    heading={"Reunião do Conselho de Guerra","O Registro dos Oficiais","O Selo do Chefe Guerreiro","Apresente os Selos","Marchamos como Um"},
    welcome="Blacktide e The Tide Rises marcham como uma só Companhia. Verificamos quais guildas e oficiais podem agir em seu nome. Você pode sair e voltar a este guia quando quiser.",
    roster="Prepare a lista de oficiais da sua guilda. Ela contém nomes e patentes dos personagens, sem notas de oficiais. Envie-a em privado ao comando da Blacktide.",
    sign="Como comando da Blacktide, reúna as listas de cada guilda e use a ferramenta de assinatura fora do jogo fornecida pelo desenvolvedor para assinar a política e as listas. Distribua apenas os documentos assinados.",
    receive="Prepare sua lista e obtenha a política e as listas assinadas do comando da Blacktide. Oficiais comuns não precisam de chave. Se for delegado, use /bt bst renew para manter o registro da guilda.",
    secrets="Nunca digite nem compartilhe aqui uma chave privada GM, Officer ou Backup. GM e Backup assinam fora do jogo. Os delegados assinam registros em sua própria janela.",
    paste="Cole um documento público assinado por vez: primeiro a política da Companhia, depois as listas de oficiais. Clique em Verificar documento para cada um.",
    check="Estas verificações mostram o estado real deste personagem, não uma simulação. Elas não provam que a outra guilda recebeu os documentos."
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
  if raw:sub(1,2)~="P\n" and raw:sub(1,2)~="R\n" then return false end
  local ok=BT.Trust.ImportSigned(raw)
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
local win, heading, subtitle, body, notice, entry, action, back, nextBtn, later
local page=1
local function clear()
  entry:SetText(""); entry:ClearFocus()
end
local function statusLine(name,ok,absent)
  return name..": "..(ok and "|cff70df78"..L().ready or "|cffffcc66"..(absent and L().notadmitted or L().pending)).."|r"
end
local function render()
  local role=W.Role()
  if not role then win:Hide(); return end
  local l=L()
  clear()
  win.title:SetText(l.title)
  subtitle:SetText(string.format(l.step,page).."  |  "..BT.GuildName().."  |  "..l[role])
  heading:SetText(l.heading[page])
  notice:SetText(not BT.Trust.Enabled() and "|cffffcc66"..l.disabled.."|r" or "")
  local msg=({l.welcome,l.roster,role=="primary" and l.sign or l.receive,l.paste,l.check})[page]
  if page==3 or page==4 then msg=msg.."\n\n"..l.secrets end
  if page==5 then
    local s=W.State()
    local lines={msg,"",statusLine(l.policy,s.policy)}
    for _,g in ipairs(s.guilds) do lines[#lines+1]=statusLine(g.name,g.active,s.policy and not g.admitted) end
    lines[#lines+1]=statusLine(l.own,s.own)
    lines[#lines+1]=statusLine(l.channel,s.channel)
    msg=table.concat(lines,"\n")
    if BT.Trust.Enabled() then notice:SetText(s.ready and "|cff70df78"..l.good.."|r" or l.wait) end
  end
  body:SetText(msg)
  entry:SetShown(page==2 or (page==4 and BT.Trust.Enabled()))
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
  win=UI.Window("BlacktideTrustSetup",650,490,nil,{crest=true,plaqueW=350,contentTop=52})
  local c=win.content
  local function line(font,y)
    local f=UI.Text(c,font);f:SetPoint("TOPLEFT",12,y);f:SetWidth(586);f:SetJustifyH("LEFT");return f
  end
  subtitle=line("GameFontHighlightSmall",0)
  heading=line("GameFontNormalLarge",-27)
  body=line("GameFontHighlight",-60)
  notice=line("GameFontHighlightSmall",-305)
  entry=UI.EditBox(c,586,105);entry:SetPoint("TOPLEFT",12,-188);entry:SetMultiLine(true);entry:SetMaxLetters(25024)
  back=UI.Button(c,105,30,nil,function() if page>1 then page=page-1;render() end end)
  back:SetPoint("BOTTOMLEFT",12,0)
  later=UI.Button(c,155,30,nil,function() win:Hide() end);later:SetPoint("LEFT",back,"RIGHT",7,0)
  nextBtn=UI.Button(c,115,30,nil,advance);nextBtn:SetPoint("BOTTOMRIGHT",-12,0)
  action=UI.Button(c,180,30,nil,perform);action:SetPoint("BOTTOM",0,38)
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
  if started and W.ShouldAuto() then W.Open() end
end
BT.On("PLAYER_LOGIN",function() BT.After(35,function() started=true;auto() end) end)
BT.On("PLAYER_REGEN_ENABLED",auto)
BT.On("PLAYER_GUILD_UPDATE",auto)
BT.On("GUILD_ROSTER_UPDATE",auto)

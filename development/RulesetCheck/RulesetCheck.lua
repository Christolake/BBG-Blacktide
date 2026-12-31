-- Standalone PTR diagnostic. Never join a channel, persist data or answer a packet.
local prefix = "BTRULETEST1"
local locale = GetLocale()
local function tr(en, es, fr, pt)
  if locale=="esES" or locale=="esMX" then return es end
  if locale=="frFR" or locale=="frCA" then return fr end
  if locale=="ptBR" then return pt end
  return en
end
local unavailable = tr("Test unavailable.", "Prueba no disponible.", "Test non disponible.", "Teste indisponível.")
local waiting = tr("Listening for 120 seconds.", "Escuchando por 120 segundos.", "Écoute de 120 secondes.", "Escutando por 120 segundos.")
local expired = tr("No signal received.", "No llegó ninguna señal.", "Aucun signal reçu.", "Nenhum sinal recebido.")
local sent = tr("Signal submitted. Check the receiver.", "Se solicitó el envío. Revisá el receptor.", "Envoi demandé. Vérifiez le récepteur.", "Envio solicitado. Confira o receptor.")
local received = tr("Received. Reported ruleset", "Señal recibida. Reglas declaradas", "Signal reçu. Règles déclarées", "Sinal recebido. Regras informadas")
local function show(...) print("RulesetCheck", ...) end
local function hidden(v) return issecretvalue and issecretvalue(v) end
local function rule()
  local rules = Enum and Enum.GameRule
  local active = C_GameRules and C_GameRules.IsGameRuleActive
  local function flag(key)
    if not (active and rules and rules[key]) then return end
    local ok,v = pcall(active,rules[key])
    if ok and not hidden(v) and type(v)=="boolean" then return v end
  end
  local hc = flag("HardcoreRuleset")
  if hc then return "HC" end
  local rp,pvp = flag("RPRuleset"),flag("PvPRuleset")
  if hc==nil or rp==nil or pvp==nil then return "?" end
  if rp then return pvp and "RPPVP" or "RP" end
  return pvp and "PVP" or "PVE"
end

local chat = C_ChatInfo or {}
local register = chat.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
local send = chat.SendAddonMessage or SendAddonMessage
local ready, listener
local function channel(name)
  if not GetChannelName then return end
  local id,actual = GetChannelName(name)
  if not hidden(id) and not hidden(actual) and type(id)=="number" and id>0
    and type(actual)=="string" and actual:lower()==name:lower() then return id end
end
local popup = "RULESETCHECK_CONFIRM"
StaticPopupDialogs[popup] = {
  text=tr("Send one test signal with your ruleset to %s?", "¿Mandás una señal de prueba con tus reglas a %s?",
    "Envoyer un signal de test avec vos règles à %s?", "Enviar um sinal de teste com suas regras para %s?"),
  button1=ACCEPT, button2=CANCEL, timeout=20, hideOnEscape=true,
  OnAccept=function(_,request)
    if not request or request.used or GetTime()>=request.untilTime or channel(request.name)~=request.id
      or rule()~=request.rule then return show(unavailable) end
    request.used=true
    listener=nil
    local ok,result=pcall(send,prefix,"P1:"..request.code..":"..request.rule,"CHANNEL",request.id)
    local results=Enum and Enum.SendAddonMessageResult
    if not ok or result==false or (type(result)=="number" and results and result~=results.Success) then
      return show(unavailable)
    end
    show(sent)
  end,
}
local known={HC=true,RP=true,PVP=true,PVE=true,RPPVP=true}
local frame=CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent",function(_,event,p,msg,dist,sender,target,_,id,name)
  if event=="PLAYER_LOGIN" then
    if register then
      local ok,result=pcall(register,prefix)
      ready=ok and result~=false
    end
    return
  end
  local r=listener
  if not r or GetTime()>=r.untilTime or hidden(p) or hidden(dist) or hidden(msg)
    or p~=prefix or dist~="CHANNEL" or type(msg)~="string" or #msg>16 then return end
  local code,remote=msg:match("^P1:(%d%d%d%d%d%d):([A-Z]+)$")
  if code~=r.code or not known[remote] or hidden(sender) or type(sender)~="string"
    or sender:match("^[^-]+")==UnitName("player") then return end
  if hidden(id) or hidden(name) or channel(r.name)~=r.id then return end
  if id and id~=0 then
    if id~=r.id then return end
  else
    if hidden(target) then return end
    local actual=name and name~="" and name or target
    if type(actual)~="string" or actual:lower()~=r.name:lower() then return end
  end
  listener=nil
  show(received,remote,"->",rule())
end)

SLASH_RULESETCHECK1="/btrules"
SlashCmdList.RULESETCHECK=function(input)
  local action,code=input:match("^%s*(%a+)%s+(%d%d%d%d%d%d)%s*$")
  if action~="listen" and action~="send" then
    local version,build,_,toc=GetBuildInfo()
    show(version,build,toc,rule(),ready and "RX+" or "RX-",send and "TX+" or "TX-")
    show("/join BTProbe123456   /btrules listen 123456   /btrules send 123456")
    return
  end
  local name="BTProbe"..code
  local id=channel(name)
  if not id then return show("/join "..name) end
  local r={id=id,name=name,code=code,rule=rule()}
  if not ready or not known[r.rule] then return show(unavailable) end
  if action=="listen" then
    r.untilTime=GetTime()+120
    listener=r
    show(waiting,name)
    C_Timer.After(120,function() if listener==r then listener=nil; show(expired) end end)
  elseif send then
    r.untilTime=GetTime()+20
    StaticPopup_Show(popup,name,nil,r)
  else show(unavailable) end
end

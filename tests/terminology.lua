-- User-facing naming and retired slash commands. Exercise the actual dispatcher.
local noop = function() end
local messages, calls = {}, {}
local function called(s) calls[#calls+1] = s end
local T = { db = { emblemChat = false }, UI = { OnRefresh = noop }, On = noop, After = noop,
  Print = function(s) messages[#messages+1] = s end,
  Err = function(_, e) error(e) end,
  TrustSetup = { Open = function() called("bst setup") end, Help = function() return "/bt bst setup - guide" end },
  Fleet = { Show = function() called("chat") end, New = function() called("chat new") end },
  Crew = { Open = function() called("members") end },
  Voyages = { Slash = function(sub) called("musters " .. sub) end },
}
T.Company=T.Fleet
T.Company.Reconnect=function() called("reconnect") end
local saved = { Blacktide = _G.Blacktide, CreateFrame = CreateFrame, SlashCmdList = SlashCmdList, DEFAULT_CHAT_FRAME = DEFAULT_CHAT_FRAME }
CreateFrame = function() return { SetScript = noop } end
SlashCmdList = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, s) messages[#messages+1] = s end }
assert(loadfile("Locale.lua"))("Blacktide", T)
assert(loadfile("Locale_frCA.lua"))("Blacktide", T)
assert(loadfile("Locale_ptBR.lua"))("Blacktide", T)
assert(loadfile("Main.lua"))("Blacktide", T)
local slash = SlashCmdList.BLACKTIDE
slash("company reconnect"); check(calls[#calls]=="reconnect","Company reconnect")
for _, pair in ipairs({{"chat","chat"},{"chat new","chat new"},{"members","members"},{"muster","musters "},{"musters gow","musters gow"},{"bst setup","bst setup"}}) do
  slash(pair[1]); check(calls[#calls] == pair[2], "renamed command: " .. pair[1])
end
slash("logo"); check(T.db.emblemChat == true, "logo toggles existing preference")
slash("logo"); check(T.db.emblemChat == false, "logo toggles off")
for _, old in ipairs({"fleet","fleet new","crew","armada","clans","voyage","voyages"}) do
  local n=#calls; messages={}; slash(old)
  check(#calls==n and #messages>1 and messages[1]==T.L.help_title, "retired command falls through: " .. old)
end
local expected = {
  en={"Roster","War Council","Settings","The Campfire","Company","War Horn","Warchief's Tent","The Coffers","Guild Ledger","Grunt's Guide","Musters","Rank & Roster","Company Members"},
  es={"Lista","Consejo de Guerra","Ajustes","La Fogata","Compañía","Cuerno de Guerra","Tienda del Jefe de Guerra","Las Arcas","Libro de la Hermandad","Guía del Bruto","Levas","Rangos y Lista","Miembros de la Compañía"},
  fr={"Liste","Conseil de guerre","Paramètres","Le Feu de camp","Compagnie","Cor de guerre","Tente du chef de guerre","Les Coffres","Registre de la guilde","Guide du grunt","Rassemblements","Grades et liste","Membres de la Compagnie"},
  pt={"Lista","Conselho de Guerra","Configurações","A Fogueira","Companhia","Trombeta de Guerra","Tenda do Chefe Guerreiro","Os Cofres","Registro da Guilda","Guia do Grunhido","Convocações","Patentes e Lista","Membros da Companhia"},
}
local keys={"tab_players","tab_announce","tab_settings","tab_roleplay","fleet_word","qd_announce","qd_guild","qd_bank","qd_stats","hb_title_member","voy_title","qd_crew","crew_title"}
local shared = {
  en={"Company Intelligence","Company Chat","Company","Guild"},
  es={"Inteligencia de la Compañía","Chat de la Compañía","Compañía","Hermandad"},
  fr={"Renseignement de la Compagnie","Clavardage de la Compagnie","Compagnie","Guilde"},
  pt={"Inteligência da Companhia","Chat da Companhia","Companhia","Guilda"},
}
for lang, labels in pairs(expected) do
  T.SetLanguage(lang)
  for i,k in ipairs(keys) do check(T.L[k]==labels[i], lang .. " label: " .. k) end
  for i,k in ipairs({"qd_intel","hb_s_chat","wm_fleet_title","crew_col_guild"}) do
    check(T.L[k]==shared[lang][i], lang .. " company vs individual guild: " .. k)
  end
  check(T.L.fleet_none:find("/bt chat new",1,true) ~= nil, lang .. " correct channel command")
  for _, key in ipairs({"help_chat","help_members","help_musters","help_logo"}) do
    check(type(T.strings[lang][key])=="string", lang .. " help: " .. key)
  end
  local bad = {}
  for k,v in pairs(T.strings[lang]) do
    if type(v)=="string" then
      for _,old in ipairs({"fleet","crew","armada","voyage","voyages"}) do
        if v:find("/bt "..old.."%f[^%w]") then bad[#bad+1]=k end
      end
    end
  end
  check(#bad==0, lang.." retired command in "..table.concat(bad,", "))
end
_G.Blacktide, CreateFrame, SlashCmdList, DEFAULT_CHAT_FRAME = saved.Blacktide, saved.CreateFrame, saved.SlashCmdList, saved.DEFAULT_CHAT_FRAME

-- Binding names are loaded once from the client locale, not the addon setting.
local oldLocale=GetLocale
local binding="BINDING_NAME_CLICK BlacktideRankApplyKey:LeftButton"
local oldBinding=_G[binding]
local oldHeader,oldToggle,oldPlayers,oldProfessions=BINDING_HEADER_BLACKTIDE,BINDING_NAME_BLACKTIDE_TOGGLE,BINDING_NAME_BLACKTIDE_PLAYERS,BINDING_NAME_BLACKTIDE_PROFESSIONS
for locale,label in pairs({
  enUS="Blacktide: Apply the next rank change",
  esMX="Blacktide: Aplicar el próximo cambio de rango",
  frFR="Blacktide : Appliquer le prochain changement de grade",
  ptBR="Blacktide: Aplicar a próxima mudança de patente",
}) do
  GetLocale=function() return locale end
  assert(loadfile("Locale.lua"))("Blacktide",{})
  check(_G[binding]==label,locale.." localized rank-change binding")
end
GetLocale=oldLocale
_G[binding]=oldBinding
BINDING_HEADER_BLACKTIDE,BINDING_NAME_BLACKTIDE_TOGGLE,BINDING_NAME_BLACKTIDE_PLAYERS,BINDING_NAME_BLACKTIDE_PROFESSIONS=oldHeader,oldToggle,oldPlayers,oldProfessions

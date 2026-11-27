local ADDON, BT = ...
_G.Blacktide = BT

local strings = {}

-- ============================================================================
--  ENGLISH
-- ============================================================================
strings.en = {
  title = "Blacktide",
  tab_players = "Players",
  tab_professions = "Professions",
  tab_announce = "Announce",
  tab_settings = "Settings",
  tab_network = "BBG Community",
  tab_roleplay = "Roleplay",
  tab_tip_players = "Guild members by role, class and level",
  tab_tip_professions = "Who can craft what",
  tab_tip_announce = "Officer announcements",
  tab_tip_settings = "Addon options",
  tab_tip_network = "Network of sister guilds",
  tab_tip_roleplay = "Roleplay tools",

  close = "Close", back = "Back", cancel = "Cancel",
  yes = "Yes", no = "No", on = "On", off = "Off", auto = "Auto", all = "All",
  tank = "Tank", healer = "Healer", dps = "DPS", hybrid = "Hybrid",
  tank_s = "T", healer_s = "H", dps_s = "D", hybrid_s = "Hy",

  -- gamepad hints
  hint_players = "[A] Actions   [X] Whisper   [Y] Filters   [LB/RB] Tabs   [B] Close",
  hint_professions = "[A] Open / fold   [X] Favorite   [Y] Favorites only   [LB/RB] Tabs   [B] Close",
  hint_announce = "[A] Send   [LB/RB] Tabs   [B] Close",
  hint_settings = "[A] Change   [Left/Right] Cycle   [LB/RB] Tabs   [B] Close",
  hint_network = "[LB/RB] Tabs   [B] Close",
  hint_list = "[A] Select   [X] Link   [B] Close",
  hint_menu = "[A] Select   [B] Close",

  -- players
  col_player = "Player", col_level = "Lvl", col_role = "Role", col_zone = "Zone", col_skill = "Skill",
  col_makes = "What they can craft",
  my_role_label = "My role:",
  my_role_note = "You can pick several. The guild will see your role in this list.",
  search_label = "Search:",
  search_players_ph = "name, zone or rank",
  online_only = "Online only",
  level_label = "Level:",
  role_label = "Role:",
  class_label = "Class:",
  clear = "Clear",
  count_line = "%d listed  |  %d online  |  %d with role  |  %d members",
  players_help = "Click a player to whisper, invite or view their gear.",
  menu_filters = "Filters",
  act_whisper = "Whisper", act_invite = "Invite to group", act_gear = "View gear",
  gear_title = "Gear: %s",
  gear_waiting = "Waiting for %s's addon to answer...",
  gear_offline = "%s may be offline or does not have the addon.",
  gear_empty = "(empty)",

  -- professions
  prof_crafters = "Crafters",
  prof_materials = "Materials",
  prof_crafters_count = "%d crafters",
  prof_count_line = "%d crafters  |  %d online",
  prof_requesting = "Asking a crafter for the materials...",
  prof_no_materials = "Materials unknown (no crafter online to ask).",
  prof_link = "Link to chat",
  prof_search_ph = "player, profession, note or recipe...",
  favorites_btn = "Favorites",
  refresh_btn = "Refresh",
  my_note = "My note",
  my_note_help = "(write what you can craft and press Enter)",
  prof_help = "Click a profession to fold it. Click a player to see their recipes. The search box also finds recipes.",
  recipes_of = "Recipes: %s",
  prof_171 = "Alchemy", prof_164 = "Blacksmithing", prof_333 = "Enchanting", prof_202 = "Engineering",
  prof_165 = "Leatherworking", prof_197 = "Tailoring", prof_185 = "Cooking", prof_129 = "First Aid",
  prof_186 = "Mining", prof_755 = "Jewelcrafting", prof_773 = "Inscription",

  -- network / roleplay placeholders
  coming_soon = "Coming soon",
  network_blurb = "Links with our sister guilds, including Artissanus Gherræ.",
  roleplay_blurb = "Roleplay tools for the Blacktide.",

  -- announce
  announce_officers_only = "Only the Guild Master and officers can send announcements.",
  announce_confirm = "Send to the whole guild?",
  announce_sent = "Announcement sent.",
  announce_custom = "> Send the text box above",
  presets = {
    "Guild event starting soon. Check Discord!",
    "Guild meeting tonight. Everyone welcome!",
    "The Tide is Rising! Gather at the guild meeting point.",
    "Reminder: group content tonight. Sign up on Guilds of WoW.",
  },

  -- settings
  opt_emblem_chat = "Logo in chat",
  opt_emblem_bubbles = "Logo in speech bubbles",
  opt_emblem_size = "Logo size in chat",
  opt_alerts = "On-screen alerts",
  opt_alert_chat = "Alert line in chat",
  opt_alert_sound = "Alert sounds",
  opt_alert_silent = "Silent mode (don't announce my achievements)",
  opt_alert_combat = "Hold alerts during combat",
  opt_alert_size = "Alert size",
  opt_alert_pos = "Alert position",
  opt_alert_duration = "Alert duration",
  opt_lang = "Language",
  opt_gamepad = "Gamepad mode",
  opt_minimap = "Minimap icon",
  opt_test = "> Show a test alert",
  opt_move = "> Move alerts with the mouse (toggle)",
  opt_bindings = "> How to open Blacktide with a gamepad button",
  size_1 = "Small", size_2 = "Medium", size_3 = "Large",
  esize_1 = "Normal", esize_2 = "Large", esize_3 = "Huge",
  pos_1 = "Top", pos_2 = "Center", pos_3 = "Low",
  lang_auto = "Automatic", lang_en = "English", lang_es = "Español",
  gamepad_hint_bindings = "Open the game menu > Options > Key Bindings > AddOns > Blacktide and assign a gamepad button (for example Select/Back + a face button). Slash: /bt",
  alert_unlocked = "Drag the alert box where you want it, then use this option again to lock it.",

  -- alerts
  alert_t_welcome = "THE TIDE IS RISING",
  alert_welcome_back = "Welcome back, %s",
  alert_t_level = "LEVEL REACHED",
  alert_t_epic = "EPIC ITEM",
  alert_t_legendary = "LEGENDARY ITEM",
  alert_t_mount = "RIDING",
  alert_t_milestone = "GUILD MILESTONE",
  alert_t_officer = "OFFICER ANNOUNCEMENT",
  alert_level = "%s reached level %d!",
  alert_level_self = "You reached level %d!",
  alert_epic = "%s equipped their first epic item!",
  alert_epic_self = "You equipped your first epic item!",
  alert_legendary = "%s equipped their first legendary item!",
  alert_legendary_self = "You equipped your first legendary item!",
  alert_mount = "%s learned to ride!",
  alert_mount_self = "You learned to ride!",
  alert_epicmount = "%s got their epic mount!",
  alert_epicmount_self = "You got your epic mount!",
  alert_members = "The Blacktide has reached %d members!",
  alert_test_text = "This is how alerts look. The Tide is Rising!",
  sample_motd = "Sample guild message of the day goes here.",

  -- messages
  loaded = "v%s loaded. Type /bt to open the window.",
  not_in_guild = "You are not in a Blacktide guild: alerts and shared windows are disabled. (/bt test still shows how alerts look.)",
  update_available = "A newer version (%s) is available.",
  help_title = "Commands:",
  help_toggle = "/bt - open or close the window",
  help_minimap = "/bt minimap - show or hide the minimap icon",
  help_alert = "/bt alert - enable or disable on-screen alerts",
  help_chat = "/bt chat - enable or disable the logo in chat",
  help_sound = "/bt sound - enable or disable alert sounds",
  help_lang = "/bt lang auto|en|es - change language",
  help_gamepad = "/bt gamepad auto|on|off - gamepad navigation",
  help_test = "/bt test - show a test alert",
  help_emblem = "/bt emblem <text> - preview where the logo would appear",
  help_debug = "/bt debug - check which game APIs are available",
}

-- ============================================================================
--  ESPAÑOL
-- ============================================================================
strings.es = {
  title = "Blacktide",
  tab_players = "Jugadores",
  tab_professions = "Profesiones",
  tab_announce = "Avisos",
  tab_settings = "Opciones",
  tab_network = "BBG Community",
  tab_roleplay = "Roleplay",
  tab_tip_players = "Miembros de la hermandad por rol, clase y nivel",
  tab_tip_professions = "Quién puede fabricar qué",
  tab_tip_announce = "Avisos de oficiales",
  tab_tip_settings = "Opciones del addon",
  tab_tip_network = "Red de hermandades hermanas",
  tab_tip_roleplay = "Herramientas de roleplay",

  close = "Cerrar", back = "Atrás", cancel = "Cancelar",
  yes = "Sí", no = "No", on = "Sí", off = "No", auto = "Auto", all = "Todos",
  tank = "Tanque", healer = "Sanador", dps = "DPS", hybrid = "Híbrido",
  tank_s = "T", healer_s = "S", dps_s = "D", hybrid_s = "Híb",

  hint_players = "[A] Acciones   [X] Susurrar   [Y] Filtros   [LB/RB] Pestañas   [B] Cerrar",
  hint_professions = "[A] Abrir / plegar   [X] Favorito   [Y] Solo favoritos   [LB/RB] Pestañas   [B] Cerrar",
  hint_announce = "[A] Enviar   [LB/RB] Pestañas   [B] Cerrar",
  hint_settings = "[A] Cambiar   [Izq/Der] Alternar   [LB/RB] Pestañas   [B] Cerrar",
  hint_network = "[LB/RB] Pestañas   [B] Cerrar",
  hint_list = "[A] Elegir   [X] Enlazar   [B] Cerrar",
  hint_menu = "[A] Elegir   [B] Cerrar",

  col_player = "Jugador", col_level = "Nivel", col_role = "Rol", col_zone = "Zona", col_skill = "Habilidad",
  col_makes = "Qué puede fabricar",
  my_role_label = "Mi rol:",
  my_role_note = "Puedes marcar varios. La hermandad verá tu rol en esta lista.",
  search_label = "Buscar:",
  search_players_ph = "nombre, zona o rango",
  online_only = "Solo conectados",
  level_label = "Nivel:",
  role_label = "Rol:",
  class_label = "Clase:",
  clear = "Limpiar",
  count_line = "%d en la lista  |  %d conectados  |  %d con rol  |  %d miembros",
  players_help = "Haz clic en un jugador para susurrarle, invitarlo o ver su equipo.",
  menu_filters = "Filtros",
  act_whisper = "Susurrar", act_invite = "Invitar al grupo", act_gear = "Ver equipo",
  gear_title = "Equipo: %s",
  gear_waiting = "Esperando respuesta del addon de %s...",
  gear_offline = "%s puede estar desconectado o no tener el addon.",
  gear_empty = "(vacío)",

  prof_crafters = "Artesanos",
  prof_materials = "Materiales",
  prof_crafters_count = "%d artesanos",
  prof_count_line = "%d artesanos  |  %d conectados",
  prof_requesting = "Pidiendo los materiales a un artesano...",
  prof_no_materials = "Materiales desconocidos (no hay artesanos conectados a quien preguntar).",
  prof_link = "Enlazar en el chat",
  prof_search_ph = "jugador, profesión, nota o receta...",
  favorites_btn = "Favoritos",
  refresh_btn = "Actualizar",
  my_note = "Mi nota",
  my_note_help = "(escribe qué puedes fabricar y pulsa Enter)",
  prof_help = "Clic en una profesión para plegarla. Clic en un jugador para ver sus recetas. El buscador también busca recetas.",
  recipes_of = "Recetas: %s",
  prof_171 = "Alquimia", prof_164 = "Herrería", prof_333 = "Encantamiento", prof_202 = "Ingeniería",
  prof_165 = "Peletería", prof_197 = "Sastrería", prof_185 = "Cocina", prof_129 = "Primeros auxilios",
  prof_186 = "Minería", prof_755 = "Joyería", prof_773 = "Inscripción",

  coming_soon = "Próximamente",
  network_blurb = "Enlaces con nuestras hermandades hermanas, incluida Artissanus Gherræ.",
  roleplay_blurb = "Herramientas de roleplay para la Blacktide.",

  announce_officers_only = "Solo el Maestro de hermandad y los oficiales pueden enviar avisos.",
  announce_confirm = "¿Enviar a toda la hermandad?",
  announce_sent = "Aviso enviado.",
  announce_custom = "> Enviar el texto de arriba",
  presets = {
    "¡Evento de hermandad en breve. Mira Discord!",
    "Reunión de hermandad esta noche. ¡Todos son bienvenidos!",
    "¡La marea sube! Reuníos en el punto de encuentro de la hermandad.",
    "Recordatorio: contenido en grupo esta noche. Apúntate en Guilds of WoW.",
  },

  opt_emblem_chat = "Logo en el chat",
  opt_emblem_bubbles = "Logo en los globos de diálogo",
  opt_emblem_size = "Tamaño del logo en el chat",
  opt_alerts = "Alertas en pantalla",
  opt_alert_chat = "Línea de alerta en el chat",
  opt_alert_sound = "Sonido de alertas",
  opt_alert_silent = "Modo silencioso (no anunciar mis logros)",
  opt_alert_combat = "Retener alertas en combate",
  opt_alert_size = "Tamaño de alertas",
  opt_alert_pos = "Posición de alertas",
  opt_alert_duration = "Duración de alertas",
  opt_lang = "Idioma",
  opt_gamepad = "Modo mando",
  opt_minimap = "Icono del minimapa",
  opt_test = "> Mostrar una alerta de prueba",
  opt_move = "> Mover alertas con el ratón (alternar)",
  opt_bindings = "> Cómo abrir Blacktide con un botón del mando",
  size_1 = "Pequeño", size_2 = "Mediano", size_3 = "Grande",
  esize_1 = "Normal", esize_2 = "Grande", esize_3 = "Enorme",
  pos_1 = "Arriba", pos_2 = "Centro", pos_3 = "Abajo",
  lang_auto = "Automático", lang_en = "English", lang_es = "Español",
  gamepad_hint_bindings = "Abre el menú del juego > Opciones > Asignación de teclas > AddOns > Blacktide y asigna un botón del mando (por ejemplo Select/Back + un botón frontal). Comando: /bt",
  alert_unlocked = "Arrastra el cuadro de alerta donde quieras y vuelve a usar esta opción para fijarlo.",

  alert_t_welcome = "LA MAREA SUBE",
  alert_welcome_back = "Bienvenido de nuevo, %s",
  alert_t_level = "NIVEL ALCANZADO",
  alert_t_epic = "OBJETO ÉPICO",
  alert_t_legendary = "OBJETO LEGENDARIO",
  alert_t_mount = "MONTURA",
  alert_t_milestone = "HITO DE HERMANDAD",
  alert_t_officer = "AVISO DE OFICIALES",
  alert_level = "¡%s ha alcanzado el nivel %d!",
  alert_level_self = "¡Has alcanzado el nivel %d!",
  alert_epic = "¡%s se ha equipado su primer objeto épico!",
  alert_epic_self = "¡Te has equipado tu primer objeto épico!",
  alert_legendary = "¡%s se ha equipado su primer objeto legendario!",
  alert_legendary_self = "¡Te has equipado tu primer objeto legendario!",
  alert_mount = "¡%s ha aprendido a montar!",
  alert_mount_self = "¡Has aprendido a montar!",
  alert_epicmount = "¡%s ha conseguido su montura épica!",
  alert_epicmount_self = "¡Has conseguido tu montura épica!",
  alert_members = "¡La Blacktide ya tiene %d miembros!",
  alert_test_text = "Así se ven las alertas. ¡La marea sube!",
  sample_motd = "Aquí va el mensaje del día de la hermandad (ejemplo).",

  loaded = "v%s cargado. Escribe /bt para abrir la ventana.",
  not_in_guild = "No estás en una hermandad Blacktide: las alertas y ventanas compartidas están desactivadas. (/bt test sigue mostrando cómo se ven las alertas.)",
  update_available = "Hay una versión más nueva (%s).",
  help_title = "Comandos:",
  help_toggle = "/bt - abre o cierra la ventana",
  help_minimap = "/bt minimap - muestra u oculta el icono del minimapa",
  help_alert = "/bt alert - activa o desactiva las alertas en pantalla",
  help_chat = "/bt chat - activa o desactiva el logo en el chat",
  help_sound = "/bt sound - activa o desactiva el sonido de alertas",
  help_lang = "/bt lang auto|en|es - cambia el idioma",
  help_gamepad = "/bt gamepad auto|on|off - navegación con mando",
  help_test = "/bt test - muestra una alerta de prueba",
  help_emblem = "/bt emblem <texto> - previsualiza dónde saldría el logo",
  help_debug = "/bt debug - comprueba qué APIs del juego están disponibles",
}

-- ============================================================================
--  Language selection
-- ============================================================================
local current = strings.en

function BT.ResolveLang(setting)
  if setting == "en" or setting == "es" then return setting end
  local loc = GetLocale and GetLocale() or "enUS"
  if loc == "esES" or loc == "esMX" then return "es" end
  return "en"
end

function BT.SetLanguage(setting)
  current = strings[BT.ResolveLang(setting)] or strings.en
  if BT.UI and BT.UI.RefreshLabels then BT.UI.RefreshLabels() end
end

BT.L = setmetatable({}, {
  __index = function(_, key)
    local v = current[key]
    if v == nil then v = strings.en[key] end
    if v == nil then v = tostring(key) end
    return v
  end,
})

function BT.Lf(key, ...)
  local ok, s = pcall(string.format, BT.L[key], ...)
  if ok then return s end
  return tostring(BT.L[key])
end

-- Key binding labels are read once by the game, so they follow the client locale.
local isEs = (GetLocale and (GetLocale() == "esES" or GetLocale() == "esMX"))
_G.BINDING_HEADER_BLACKTIDE = "Blacktide"
_G.BINDING_NAME_BLACKTIDE_TOGGLE = isEs and "Abrir / cerrar Blacktide" or "Toggle Blacktide"
_G.BINDING_NAME_BLACKTIDE_PLAYERS = isEs and "Blacktide: Jugadores" or "Blacktide: Players"
_G.BINDING_NAME_BLACKTIDE_PROFESSIONS = isEs and "Blacktide: Profesiones" or "Blacktide: Professions"

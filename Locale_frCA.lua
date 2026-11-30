local ADDON, BT = ...

-- FRENCH (QUÉBEC)
-- Only the strings listed here are translated so far; every other key falls back to English
-- (see BT.L in Locale.lua). To translate more, copy keys from strings.en in Locale.lua.
-- Placeholders (%s, %d) and |cff...|r colour codes must be kept exactly as in English.
-- First pass of the tab names and basics: please review before release.

BT.strings.fr = {
  title = "Blacktide",
  tab_players = "Équipage",
  tab_professions = "Atelier",
  tab_announce = "Dunette",
  tab_settings = "Gréement",
  tab_network = "Armada BBG",
  tab_roleplay = "Taverne",
  bounty_board = "Avis de recherche",
  wanted = "RECHERCHÉ",

  close = "Fermer", back = "Retour", cancel = "Annuler",
  yes = "Oui", no = "Non", auto = "Auto", all = "Tous",
  tank = "Tank", healer = "Soigneur", dps = "DPS", hybrid = "Hybride",
  coming_soon = "Bientôt",
  lang_auto = "Automatique", lang_en = "English", lang_es = "Español", lang_fr = "Français (Québec)", lang_pt = "Português (Brasil)",
}

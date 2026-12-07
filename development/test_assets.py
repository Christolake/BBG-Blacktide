"""Embed only public test fixtures and isolated module factories in BlacktideDev."""
from pathlib import Path

MODULES = ("Config", "Skins", "Security", "Trust", "Officers", "TrustSync", "Network", "Alerts", "Bank", "Ledger", "Crew", "Links", "Voyages", "Professions", "Bounty", "GrudgeLink")
FIXTURES = ("bst_governance_fixture", "bst_roster_fixture")


def factories(root: Path) -> str:
    lines = ["local _, real = ...", "real.DevTestFactories = {}"]
    for name in MODULES:
        source = (root / (name + ".lua")).read_text(encoding="utf-8")
        first, body = source.split("\n", 1)
        if first.strip() != "local ADDON, BT = ...":
            raise RuntimeError("Module factory layout changed: " + name)
        lines += [
            "real.DevTestFactories." + name + " = function(ADDON, BT, env)",
            "local GetTime = env.GetTime",
            "local GetNormalizedRealmName, GetRealmName = env.Realm, env.Realm",
            "local C_AddOns, GetAddOnMetadata = nil, function() return 'synthetic' end",
            "local CreateFrame, C_Timer = nil, {NewTicker=function() end, After=function() end}",
            # These modules run only selected application handlers. Block game
            # APIs, UI reads, chat writes and bank queries at the lexical boundary.
            *(["local _G = {}", "local hooksecurefunc, issecretvalue = nil, nil",
               "local SendChatMessage, DEFAULT_CHAT_FRAME, NUM_CHAT_WINDOWS = env.SendChatMessage, env.ChatFrame, 0",
               "local UnitClass = function() return 'Mage','MAGE' end",
               "local ChatFrame_AddMessageEventFilter, ChatFrame_ContainsMessageGroup, ChatFrame_OpenChat, ChatFrame_SendTell = nil,nil,nil,nil",
               "local GetChannelName, GetChannelList, JoinTemporaryChannel, LeaveChannelByName, C_PartyInfo, InviteUnit = nil,nil,nil,nil,nil,nil",
               "local UnitName, UnitExists, UnitIsPlayer, UnitIsUnit, GetGuildInfo, IsInGuild, GuildControlGetNumRanks, GuildControlGetRankName = nil,nil,nil,nil,nil,nil,nil,nil",
               "local GetInventoryItemID, GetInventoryItemQuality, GetGuildRosterMOTD, GetNumGuildMembers, UnitLevel, GetNumSkillLines, GetSkillLineInfo = nil,nil,nil,nil,nil,nil,nil",
               "local IsPlayerSpell, IsSpellKnown, C_Item, C_SpellBook, PlaySound, SOUNDKIT, UIParent, InCombatLockdown = nil,nil,nil,nil,nil,nil,nil,nil",
               "local GetItemInfo, GetNumGuildBankMoneyTransactions, GetGuildBankMoneyTransaction, GetNumGuildBankTabs, GetNumGuildBankTransactions, GetGuildBankTransaction, GetGuildBankMoney, QueryGuildBankLog = nil,nil,nil,nil,nil,nil,nil,nil",
               "local GetCurrentKeyBoardFocus, CreateColor, MAX_GUILDBANK_TABS, STANDARD_TEXT_FONT = nil,nil,nil,nil",
               "local C_Calendar, CalendarFrame, C_TradeSkillUI, C_Spell, Enum, UnitGUID, C_DateAndTime, GetGameTime, GetServerTime = nil,nil,nil,nil,nil,nil,nil,nil,nil",
               "local time = env.Time or function() return 1800000000 end"] if name in ("Network","Alerts","Bank","Ledger","Crew","Links","Voyages","Professions") else []),
            *([ "local C_ChatInfo = {RegisterAddonMessagePrefix=function() end, SendAddonMessage=env.SendAddonMessage}",
                "local SendAddonMessage, RegisterAddonMessagePrefix = nil, nil",
                "local C_AddOns = {IsAddOnLoaded=env.IsGrudgeLoaded}",
                "local IsAddOnLoaded, issecretvalue = nil, nil" ] if name == "GrudgeLink" else []),
            *([ "local CombatLogGetCurrentEventInfo, issecretvalue = nil, nil" ] if name == "Bounty" else []),
            body,
        ]
        if name == "Config":
            lines += ["BT.Config.authority.keys = {}", "BT.Config.trust.rootKeys = {}",
                      "BT.Config.trust.recoveryKey = nil", "BT.Config.trust.recoveryMinEpoch = {}",
                      "BT.Config.trust.policyMinVersion = {}"]
        lines.append("end")
    return "\n".join(lines) + "\n"


def fixtures(root: Path) -> str:
    lines = ["local _, BT = ...", "BT.DevTestFixtures = {}"]
    for name in FIXTURES:
        lines += ["BT.DevTestFixtures." + name + " = (function()",
                  (root / "tests" / (name + ".lua")).read_text(encoding="utf-8"), "end)()"]
    import re
    old = (root / "tests" / "fixtures.lua").read_text(encoding="utf-8")
    modulus = re.search(r'\bn\s*=\s*"([0-9a-f]+)"', old)
    plain = re.search(r'\bplain\s*=\s*(\{[^}]+\})', old)
    assert modulus and plain, "Legacy public roster fixture changed"
    lines += ['BT.DevTestFixtures.mvp_officers = {n="' + modulus[1] + '", doc=' + plain[1] + '}']
    # Reuse the actual synchronization regression suite, not a parallel mock
    # implementation. The engine supplies private loadfile/dofile/check/time.
    lines += ["BT.DevSyncSuite = function(loadfile, dofile, check, initialTime)",
              "local GetTime = initialTime",
              "local function clock() return GetTime() end",
              "local moduleLoader = loadfile",
              "local function loadfile(path) return moduleLoader(path, clock) end",
              (root / "tests/bst_sync.lua").read_text(encoding="utf-8"),
              "end"]
    return "\n".join(lines) + "\n"

if __name__ == "__main__":
    import argparse
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("destination", type=Path)
    dest = p.parse_args().destination
    dest.mkdir(parents=True, exist_ok=True)
    root = Path(__file__).resolve().parents[1]
    (dest / "TestFactories.lua").write_text(factories(root), encoding="utf-8")
    (dest / "TestFixtures.lua").write_text(fixtures(root), encoding="utf-8")

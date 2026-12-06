"""Embed only public test fixtures and isolated module factories in BlacktideDev."""
from pathlib import Path

MODULES = ("Config", "Security", "Trust", "Officers", "TrustSync")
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
            "local CreateFrame, C_Timer = nil, nil",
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

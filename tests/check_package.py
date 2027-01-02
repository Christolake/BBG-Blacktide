#!/usr/bin/env python3
"""Check the production package manifest without creating or publishing a release."""
import argparse
from pathlib import Path
import re
import subprocess

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--working-tree", action="store_true", help="Include untracked work for local QA")
args = parser.parse_args()
toc = (root / "Blacktide.toc").read_text(encoding="utf-8")
meta = (root / ".pkgmeta").read_text(encoding="utf-8")
ignored = set(re.findall(r"^\s+-\s+([^\s#]+)\s*$", meta, re.MULTILINE))
assert {"development", "tests", "tools", "docs", ".github"} <= ignored
files_command = ["git", "ls-files", "-z"]
if args.working_tree:
    files_command.extend(("--cached", "--others", "--exclude-standard"))
tracked = subprocess.check_output(files_command, cwd=root).decode().split("\0")
packaged = {
    p for p in tracked
    if p and p != ".pkgmeta"
    and (not args.working_tree or (root / p).is_file())
    and not any(p == entry or p.startswith(entry + "/") for entry in ignored)
}
loaded = {p.strip() for p in toc.splitlines() if p.strip() and not p.startswith("#")}
# Media: textures, our sounds, plus the bundled fonts and their licences (SIL OFL 1.1 asks
# that the licence travels with the fonts)
goodmountain = {"Media/fonts/Goodmountain/Goodmountain-Regular.otf", "Media/fonts/Goodmountain/LICENSE.md"}
# the note and diary hand (SIL OFL 1.1, licence beside it)
pfeffer = {"Media/fonts/PfefferMediaeval.otf", "Media/fonts/OFL-PfefferMediaeval.txt"}
def media_ok(p):
    if not p.startswith("Media/"):
        return False
    low = p.lower()
    if low.endswith(".tga") or p in {"Media/deeds/archaeologyparts.blp", "Media/deeds/trade_archaeology.blp"}:
        return True
    if p.startswith("Media/sounds/") and low.endswith(".ogg"):   # our own sounds (development/gamepit_sounds.py)
        return True
    if p in goodmountain or p in pfeffer or p=="Media/fonts/LICENSE-HomemadeApple.txt":
        return True
    return p.startswith("Media/fonts/") and (low.endswith(".ttf") or re.fullmatch(r"media/fonts/ofl-[a-z]+\.txt", low) is not None)
fonts = {p for p in packaged if p.startswith("Media/fonts/")}
assert {p for p in fonts if p.lower().endswith(".ttf")}, "Bundled fonts missing"
assert {p for p in fonts if p.lower().endswith(".txt")}, "Font licence missing"
assert {"Media/fonts/Caveat-Medium.ttf", "Media/fonts/OFL-caveat.txt",
        "Media/fonts/HomemadeApple-Regular.ttf", "Media/fonts/LICENSE-HomemadeApple.txt"} <= fonts
assert goodmountain <= fonts, "Goodmountain must ship with its original license"
assert pfeffer <= fonts, "Pfeffer Mediaeval must ship with its licence"
expected = {"Blacktide.toc", "Bindings.xml"} | loaded | {p for p in packaged if media_ok(p)}
assert packaged == expected, "Unexpected package contents or missing TOC entry"
assert re.search(r"^## SavedVariables:\s+BlacktideDB\s*$", toc, re.MULTILINE)
for p in loaded | {"Bindings.xml"}:
    path = root / p
    assert path.is_file(), "Missing TOC file"
    data = path.read_text(encoding="utf-8")
    # Public verification keys are permitted; local development assets and
    # common serialized private-key formats do not belong in the package.
    assert not re.search(r"-----BEGIN [A-Z ]*PRIVATE KEY-----|__LOCAL_TOKEN_HASH__|BlacktideDevDB|BTDEVQA1|BTDEVPILOT1|DevTestFactories|DevPilot|DebugViewer|DevDeedsPreview|DEMO ONLY", data), "Unexpected development or key artifact"
    assert not re.search(r'\bd\s*=\s*["\'][0-9a-fA-F]{256,}["\']', data), "Unexpected embedded key material"
assert not any("Heraldry" in p and (p.startswith("Media/Heraldry/") or p.endswith(".lua")) for p in packaged), "Forge is development-only"
# All currently supported tabs, the active hub art, and the notification
# replacements must be present; do not silently repackage obsolete art.
retired = {
    "Media/bgQuarterdeck.tga", "Media/bgTavern.tga",
    "Media/bountyNew.tga", "Media/bountyDead.tga",
    *("Media/tabs/" + name + ".tga" for name in (
        "bbgArmada", "bountyBoard", "explore", "voyages", "quarterdeck",
        "crewManifest", "tavern", "rigging")),
    *("Media/quarterdeck/" + name + ".tga" for name in (
        "captainsCabin", "crewLedger", "fleetDispatch", "officersMuster",
        "rankRegulations", "shipsTreasury")),
}
assert not retired & packaged, "Retired nautical / legacy artwork"
required_art = {
    "Media/vaultSlotMask.tga", "Media/games/tidecoin.tga",
    "Media/campfire/gamePit.tga", "Media/campfire/gamePitFill.tga",
    "Media/Discord.tga",
    *("Media/tabs/" + name + ".tga" for name in (
        "warCouncil", "roster", "companyVault", "campfire", "workshop", "settings")),
    "Media/campfire/musters.tga", "Media/campfire/mustersFill.tga",
    "Media/alerts/bountyPosted.tga", "Media/alerts/bountyClaimed.tga",
    "Media/alerts/krakenArm.tga", "Media/alerts/shieldGlow.tga", "Media/tabs/spoilsOfWar.tga",
    "Media/spoils/spoilsOfWar.tga", "Media/spoils/spoilsOfWarFill.tga",
}
assert required_art <= packaged, "Missing active UI artwork"
for p in loaded:
    if not p.endswith(".lua"):
        continue
    data = (root / p).read_text(encoding="utf-8")
    for old in retired:
        # Lua source uses escaped separators; filenames often omit extension.
        path = old.removesuffix(".tga").replace("/", r"\\")
        assert not any(path + suffix in data for suffix in ('"', "'", ".tga")), "Retired artwork reference: " + p
main = (root / "Main.lua").read_text(encoding="utf-8")
assert "DevHeraldry.Open" not in main and "HeraldryPreview.Open" not in main
print(f"Production manifest validated: {len(loaded)} loaded files, {len(packaged)} packaged files")

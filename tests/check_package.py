#!/usr/bin/env python3
"""Check the production package manifest without creating or publishing a release."""
from pathlib import Path
import re
import subprocess

root = Path(__file__).resolve().parents[1]
toc = (root / "Blacktide.toc").read_text(encoding="utf-8")
meta = (root / ".pkgmeta").read_text(encoding="utf-8")
ignored = set(re.findall(r"^\s+-\s+([^\s#]+)\s*$", meta, re.MULTILINE))
assert {"development", "tests", "tools", "docs", ".github"} <= ignored
tracked = subprocess.check_output(["git", "ls-files", "-z"], cwd=root).decode().split("\0")
packaged = {p for p in tracked if p and p.split("/")[0] not in ignored and p != ".pkgmeta"}
loaded = {p.strip() for p in toc.splitlines() if p.strip() and not p.startswith("#")}
# Media: textures, plus the bundled fonts and their licences (SIL OFL 1.1 asks
# that the licence travels with the fonts)
def media_ok(p):
    if not p.startswith("Media/"):
        return False
    low = p.lower()
    if low.endswith(".tga"):
        return True
    return p.startswith("Media/fonts/") and (low.endswith(".ttf") or re.fullmatch(r"media/fonts/ofl-[a-z]+\.txt", low) is not None)
fonts = {p for p in packaged if p.startswith("Media/fonts/")}
assert {p for p in fonts if p.lower().endswith(".ttf")}, "Bundled fonts missing"
assert {p for p in fonts if p.lower().endswith(".txt")}, "Font licence missing"
expected = {"Blacktide.toc", "Bindings.xml"} | loaded | {p for p in packaged if media_ok(p)}
assert packaged == expected, "Unexpected package contents or missing TOC entry"
assert re.search(r"^## SavedVariables:\s+BlacktideDB\s*$", toc, re.MULTILINE)
for p in loaded | {"Bindings.xml"}:
    path = root / p
    assert path.is_file(), "Missing TOC file"
    data = path.read_text(encoding="utf-8")
    # Public verification keys are permitted; local development assets and
    # common serialized private-key formats do not belong in the package.
    assert not re.search(r"-----BEGIN [A-Z ]*PRIVATE KEY-----|__LOCAL_TOKEN_HASH__|BlacktideDevDB|BTDEVQA1|BTDEVPILOT1|DevTestFactories|DevPilot|DebugViewer", data), "Unexpected development or key artifact"
    assert not re.search(r'\bd\s*=\s*["\'][0-9a-fA-F]{256,}["\']', data), "Unexpected embedded key material"
assert not any("Heraldry" in p and (p.startswith("Media/Heraldry/") or p.endswith(".lua")) for p in packaged), "Forge is development-only"
main = (root / "Main.lua").read_text(encoding="utf-8")
assert "DevHeraldry.Open" not in main and "HeraldryPreview.Open" not in main
print(f"Production manifest validated: {len(loaded)} loaded files, {len(packaged)} packaged files")

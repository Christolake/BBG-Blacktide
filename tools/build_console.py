#!/usr/bin/env python3
"""Build ON THE TARGET OS. Artifacts are independent of the CurseForge addon."""
import argparse
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
p = argparse.ArgumentParser(description=__doc__)
p.add_argument("output", type=Path, help="New output directory outside the addon checkout")
a = p.parse_args()
out = a.output.resolve()
if out == root or root in out.parents or out.exists():
    p.error("choose a new output directory outside the addon checkout")
out.mkdir(parents=True)
subprocess.run([sys.executable, "-m", "PyInstaller", "--noconfirm", "--clean",
                "--windowed", "--onedir", "--name", "BlacktideSecurityConsole",
                "--distpath", str(out / "dist"), "--workpath", str(out / "build"),
                "--specpath", str(out), "--add-data", f"{root / 'Config.lua'}:.",
                str(root / "tools" / "bst_console.py")], check=True)
print("Local build prepared in", out / "dist")

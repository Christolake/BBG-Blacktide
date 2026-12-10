#!/usr/bin/env python3
"""Build ON THE TARGET OS. Artifacts are independent of the CurseForge addon."""
import argparse
from pathlib import Path
import subprocess
import sys
from console_icon import make_icon

root = Path(__file__).resolve().parents[1]
p = argparse.ArgumentParser(description=__doc__)
p.add_argument("output", type=Path, help="New output directory outside the addon checkout")
p.add_argument("--windows-real-key-candidate", action="store_true", help="Build a separate Windows real-key candidate for independent review")
a = p.parse_args()
if a.windows_real_key_candidate and sys.platform != "win32":
    p.error("real-key candidate must be built on Windows")
entry = "bst_console_windows.py" if a.windows_real_key_candidate else "bst_console.py"
out = a.output.resolve()
if out == root or root in out.parents or out.exists():
    p.error("choose a new output directory outside the addon checkout")
out.mkdir(parents=True)
icon_dir = out / "icon"
make_icon(icon_dir)
native_icon = []
if sys.platform == "win32":
    native_icon = ["--icon", str(icon_dir / "blacktide-console.ico")]
elif sys.platform == "darwin":
    native_icon = ["--icon", str(icon_dir / "blacktide-console.icns")]
subprocess.run([sys.executable, "-m", "PyInstaller", "--noconfirm", "--clean",
                "--windowed", "--onefile" if a.windows_real_key_candidate else "--onedir", "--name", "BST",
                "--distpath", str(out / "dist"), "--workpath", str(out / "build"),
                "--specpath", str(out), "--add-data", f"{root / 'Config.lua'}:.",
                "--add-data", f"{icon_dir / 'blacktide-console.png'}:.",
                "--add-data", f"{root / 'Media' / 'fonts'}:fonts", *native_icon,
                str(root / "tools" / entry)], check=True)
print("Local build prepared in", out / "dist")

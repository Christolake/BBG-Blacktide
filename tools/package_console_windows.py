"""Package only a tested Windows real-key candidate; never sign or approve it."""
from pathlib import Path
import hashlib
import shutil
import subprocess
import sys

def main():
    if sys.platform != "win32":
        raise SystemExit("Windows only")
    build, out = map(lambda p: Path(p).resolve(), sys.argv[1:])
    bundle = build / "dist" / "BlacktideSecurityConsole"
    exe = bundle / "BlacktideSecurityConsole.exe"
    subprocess.run([str(exe), "--check-build"], check=True, timeout=120)
    out.mkdir(parents=True, exist_ok=False)
    (bundle / "Start-Practice.cmd").write_text('@echo off\nstart "" "%~dp0BlacktideSecurityConsole.exe" --practice\n', encoding="ascii")
    (bundle / "READ-ME.txt").write_text(
        "BLACKTIDE SECURITY CONSOLE - WINDOWS REAL-KEY CANDIDATE\n"
        "Unsigned build: do not use real keys until leadership independently verifies and approves this exact package.\n"
        "Extract the whole directory. Use Start-Practice.cmd with disposable QA anchors first.\n"
        "After approval, disconnect from the internet, stop streaming/screen sharing, and launch BlacktideSecurityConsole.exe.\n"
        "Never share private keys or passwords; only share signed public documents.\n", encoding="utf-8")
    archive = Path(shutil.make_archive(str(out / "BlacktideSecurityConsole-Windows-x64-Candidate"), "zip", root_dir=bundle.parent, base_dir=bundle.name))
    with archive.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    (out / "SHA256SUMS.txt").write_text(f"{digest}  {archive.name}\n", encoding="ascii")
    print(f"Unsigned candidate SHA256: {digest}")

if __name__ == "__main__":
    main()

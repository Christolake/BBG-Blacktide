"""Package only a tested Windows real-key candidate; never sign or approve it."""
from pathlib import Path
import hashlib
import shutil
import subprocess
import sys
import tempfile
import zipfile

def main():
    if sys.platform != "win32":
        raise SystemExit("Windows only")
    build, out = map(lambda p: Path(p).resolve(), sys.argv[1:])
    exe = build / "dist" / "BST.exe"
    if not exe.is_file():
        raise FileNotFoundError("Standalone BST.exe missing")
    out.mkdir(parents=True, exist_ok=False)
    bundle = out / "BST"
    bundle.mkdir()
    shutil.copy2(exe, bundle / "BST.exe")
    (bundle / "Start-Practice.cmd").write_text('@echo off\nstart "" "%~dp0BST.exe" --practice\n', encoding="ascii")
    (bundle / "READ-ME.txt").write_text(
        "BLACKTIDE SECURITY CONSOLE - WINDOWS REAL-KEY CANDIDATE\n"
        "Unsigned build: do not use real keys until leadership independently verifies and approves this exact package.\n"
        "Extract the ZIP. BST.exe is self-contained; no adjacent _internal folder is needed. Use Start-Practice.cmd with disposable QA anchors first.\n"
        "After approval, disconnect from the internet, stop streaming/screen sharing, and launch BST.exe.\n"
        "Never share private keys or passwords; only share signed public documents.\n", encoding="utf-8")
    archive = Path(shutil.make_archive(str(out / "BST-Windows-x64-Candidate"), "zip", root_dir=bundle.parent, base_dir=bundle.name))
    # Verify the exact distributed executable after extracting the final ZIP.
    with tempfile.TemporaryDirectory(prefix="BST extracted test ") as tmp:
        with zipfile.ZipFile(archive) as package:
            if package.testzip() is not None:
                raise RuntimeError("Corrupt candidate archive")
            package.extractall(tmp)
        extracted = Path(tmp) / "BST" / "BST.exe"
        subprocess.run([str(extracted), "--check-build"], cwd=tmp, check=True, timeout=180)
    shutil.rmtree(bundle)
    with archive.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    (out / "SHA256SUMS.txt").write_text(f"{digest}  {archive.name}\n", encoding="ascii")
    print(f"Unsigned candidate SHA256: {digest}")

if __name__ == "__main__":
    main()

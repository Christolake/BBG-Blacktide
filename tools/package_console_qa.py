"""Archive a tested native QA build, preserving macOS symlinks and Unix modes."""
import argparse
import hashlib
import platform
from pathlib import Path
import shutil
import subprocess
import sys

NAME = "BlacktideSecurityConsole"


def package(build, out):
    os_name = platform.system()
    dist = build / "dist"
    bundle = dist / (NAME + ".app" if os_name == "Darwin" else NAME)
    binary = (bundle / "Contents" / "MacOS" / NAME if os_name == "Darwin"
              else bundle / (NAME + ".exe" if os_name == "Windows" else NAME))
    if not binary.is_file():
        raise FileNotFoundError("Native executable missing")
    subprocess.run([str(binary.resolve()), "--check-build"], check=True, timeout=120)
    out.mkdir(parents=True, exist_ok=False)
    if os_name == "Windows":
        (bundle / "Start-Practice.cmd").write_text(
            '@echo off\nstart "" "%~dp0BlacktideSecurityConsole.exe" --practice\n', encoding="ascii")
    stem = out / f"BlacktideConsole-QA-{os_name}-{platform.machine()}"
    archive = Path(shutil.make_archive(str(stem), "zip" if os_name == "Windows" else "gztar",
                                      root_dir=dist, base_dir=bundle.name))
    with archive.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    (out / "SHA256SUMS.txt").write_text(f"{digest}  {archive.name}\n", encoding="ascii")
    print(f"QA archive: {archive.name}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    package(args.build.resolve(), args.output.resolve())

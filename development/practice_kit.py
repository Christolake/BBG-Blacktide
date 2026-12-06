"""Disposable QA kit, generated outside the repository. Never a live authority."""
import hashlib
import json
from pathlib import Path
import sys


def create(root, out, addon):
    sys.path.insert(0, str(root / "tools"))
    from bst_console_core import create_authority
    folder = out / "Practice-ONLY"
    folder.mkdir()
    keys = {}
    for name, filename in (("Guild Master", "QA-GM-private.txt"),
                           ("Backup (offline)", "QA-Backup-private.txt")):
        k = create_authority().private_numbers()
        keys[name] = f"{k.public_numbers.n:0512x}"
        (folder / filename).write_text(f"{k.d:x}", encoding="ascii")
    (folder / "QA-public-anchors.json").write_text(
        json.dumps({"purpose": "Blacktide fictional practice only", "keys": keys}), encoding="ascii")
    ident = hashlib.sha256("".join(keys.values()).encode()).hexdigest()[:24]
    (addon / "PracticeKeys.lua").write_text(
        'local _, BT = ...\nBT.DevPracticeKeys={id="' + ident +
        '",gm="' + keys["Guild Master"] + '",backup="' + keys["Backup (offline)"] + '"}\n',
        encoding="ascii")
    (folder / "README.txt").write_text(
        "FICTIONAL QA KEYS ONLY. Never use a real GM, Officer or Backup key with this kit.\n"
        "Use the same generated BlacktideDev folder on both clients.\n"
        "Launch Console with --practice and choose QA-public-anchors.json.\n"
        "The two private text files are disposable QA inputs, NOT production credentials.\n",
        encoding="utf-8")

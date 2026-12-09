"""Experimental offline GM signer for a reviewed RaidPoints journal.

Use only in a controlled pilot. Does not capture raids, distribute loot,
synchronize state, or prove the accuracy of a journal's attendance.
"""
import argparse
import getpass
from pathlib import Path
import re
import subprocess
import time

from bst_admin import sign
from bst_console_core import DOMAIN, recovery_state, verify, read_text

ROOT = Path(__file__).resolve().parents[1]
LIMIT = 131072


def split_document(raw, domain, epoch):
    header, sep, body = raw.partition("\n")
    m = re.fullmatch(r"RAIDPOINTS1\|([^|]+)\|([0-9]+)\|([1-9][0-9]{0,5})", header)
    if not m or m[1] != domain or m[2] != str(epoch):
        raise ValueError("Wrong journal type, Company or recovery generation.")
    return int(m[3]), body


def validate_policy(envelope, public, epoch, now):
    rows = envelope.split("\n", 3)
    if len(rows) != 4 or rows[:2] != ["P", "gm"] or not verify(rows[3], rows[2], public):
        raise ValueError("Policy is not authenticated by the current GM.")
    header = rows[3].split("\n", 1)[0]
    m = re.fullmatch(r"BST2\|([^|]+)\|([1-9][0-9]{0,11})\|([0-9]+)\|([0-9]+)\|([a-z,]+)", header)
    if not m or m[1] != DOMAIN or m[5] != "blacktide,tiderises":
        raise ValueError("Unsupported Company membership policy.")
    rev, issued, expires = map(int, m.group(2, 3, 4))
    if not epoch * 10**9 < rev < (epoch + 1) * 10**9 or not issued <= now < expires:
        raise ValueError("Policy not current.")


def validate_append(raw, previous, public, epoch):
    seq, body = split_document(raw, DOMAIN, epoch)
    if previous is None:
        if seq != 1:
            raise ValueError("Initial journal revision must be 1.")
        return
    sig, sep, old = previous.partition("\n")
    if not sep or not verify(old, sig, public):
        raise ValueError("Previous journal is not authenticated.")
    old_seq, old_body = split_document(old, DOMAIN, epoch)
    if seq != old_seq + 1 or body == old_body or (old_body and not body.startswith(old_body+"\n")):
        raise ValueError("New revision must append to the previous journal exactly.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--draft", type=Path, required=True)
    parser.add_argument("--policy", type=Path, required=True)
    parser.add_argument("--previous", type=Path)
    parser.add_argument("--recovery", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--clipboard-out", type=Path, help="Optional single-line WoW paste envelope")
    args = parser.parse_args()
    try:
        draft = read_text(args.draft, LIMIT * 2 + 16)
        if draft.startswith("RP-DRAFT:"):
            encoded = draft[9:]
            if not re.fullmatch(r"[0-9a-f]+", encoded) or len(encoded) % 2:
                raise ValueError("Invalid clipboard draft.")
            draft = bytes.fromhex(encoded).decode("utf-8")
        if len(draft.encode("utf-8")) > LIMIT:
            raise ValueError("Draft exceeds journal limit.")
        recovery = read_text(args.recovery, 4096) if args.recovery else None
        epoch, public = recovery_state(recovery)
        validate_policy(read_text(args.policy, 50000), public, epoch, int(time.time()))
        previous = read_text(args.previous, LIMIT + 514) if args.previous else None
        validate_append(draft, previous, public, epoch)
        if args.out.exists() or (args.clipboard_out is not None and (args.clipboard_out.exists() or args.clipboard_out.resolve() == args.out.resolve())):
            raise ValueError("Output must be a new file; previous signed journals are retained.")
        subprocess.run(["lua5.1", str(ROOT/"tools/raid_points_validate.lua"), str(ROOT),
                        DOMAIN, str(epoch)], input=draft.encode("utf-8"), check=True)
        print("Review the entire draft and previous signed journal before continuing.")
        if input("Sign this reviewed accounting journal? Type SIGN to confirm: ") != "SIGN":
            return
        secret = getpass.getpass("GM private exponent (not saved): ")
        try:
            signature = sign(draft, public, secret)
        finally:
            del secret
        with args.out.open("x", encoding="utf-8", newline="\n") as stream:
            stream.write(signature+"\n"+draft)
        if args.clipboard_out is not None:
            with args.clipboard_out.open("x", encoding="ascii") as stream:
                stream.write("RP-SIGNED:" + (signature+"\n"+draft).encode("utf-8").hex())
        print("Signed public journal written. Keep the previous revision for audit.")
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        parser.exit(1, f"Signing refused: {exc}\n")


if __name__ == "__main__":
    main()

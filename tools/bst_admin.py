#!/usr/bin/env python3
"""Offline BST document creation. Output is public; never save private input."""
import argparse
import getpass
import hashlib
import re
import sys
import time
from pathlib import Path

ROOT = Path(getattr(sys, "_MEIPASS", Path(__file__).resolve().parents[1]))
STEP = 1_000_000_000
EXP = 65537
PREFIX = bytes.fromhex("3031300d060960864801650304020105000420")


def anchors():
    src = (ROOT / "Config.lua").read_text(encoding="utf-8")
    result = {}
    for name, body in re.findall(r'\{ name = "([^"]+)",\s*(?:role = "[a-z]+",\s*)?n = (.*?)\s*\}', src, re.S):
        result[name] = "".join(re.findall(r'"([a-f0-9]+)"', body))
    return result


def modulus(text):
    text = text.strip().lower()
    if not re.fullmatch(r"[89a-f][0-9a-f]{510}[13579bdf]", text):
        raise ValueError("Expected a canonical 2048-bit public modulus")
    return text


def sign(text, public, private):
    # Legacy private exponent format. Run locally/offline; never pass it
    # via command-line arguments, store it in the repo, or print it.
    n = int(modulus(public), 16)
    d = int(private, 16)
    if not 1 < d < n:
        raise ValueError("Private exponent does not match key format")
    digest = PREFIX + hashlib.sha256(text.encode("utf-8")).digest()
    em = b"\x00\x01" + b"\xff" * (256 - len(digest) - 3) + b"\x00" + digest
    m = int.from_bytes(em, "big")
    sig = pow(m, d, n)
    if pow(sig, EXP, n) != m:
        raise ValueError("Private exponent does not match the selected public key")
    return f"{sig:0512x}"


def checked_name(name):
    return bool(name and len(name.encode("utf-8")) <= 60 and name == name.strip()
                and "  " not in name and not re.search(r"[\x00-\x1f\x7f|;,=^]", name))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--domain", default="US:RPPVP:Horde:blacktide")
    p.add_argument("--out", type=Path, required=True, help="Public output document, new file")
    p.add_argument("--root-public", type=Path, help="Replacement root modulus file, if recovered")
    sub = p.add_subparsers(dest="kind", required=True)
    q = sub.add_parser("policy")
    q.add_argument("--version", type=int, required=True)
    q.add_argument("--members", required=True, help="Comma-separated configured guild keys")
    q.add_argument("--days", type=int, default=7)
    r = sub.add_parser("roster")
    r.add_argument("--policy", type=int, required=True)
    r.add_argument("--guild", required=True)
    r.add_argument("--sequence", type=int, required=True)
    r.add_argument("--input", type=Path, required=True, help="Exported public rank/name list")
    r.add_argument("--days", type=int, default=3)
    k = sub.add_parser("recover")
    k.add_argument("--epoch", type=int, required=True)
    k.add_argument("--new-root-public", type=Path, required=True)
    a = p.parse_args()
    if not re.fullmatch(r"[A-Z]{2}:RPPVP:Horde:blacktide", a.domain):
        p.error("invalid domain")
    if a.out.exists():
        p.error("output already exists")
    keys = anchors()
    now = int(time.time())
    root = modulus(a.root_public.read_text() if a.root_public else keys["Guild Master"])
    if a.kind == "policy":
        members = sorted(set(a.members.split(",")))
        if "blacktide" not in members or "artissanus" in members or not all(re.fullmatch(r"[a-z0-9][a-z0-9_-]{0,39}", v) for v in members):
            p.error("invalid guild keys; Blacktide is mandatory")
        if not 0 < a.version < STEP*1000 or a.version % STEP == 0 or not 1 <= a.days <= 30:
            p.error("invalid policy version or lifetime")
        raw = f"BST2|{a.domain}|{a.version}|{now}|{now+a.days*86400}|{','.join(members)}"
        signed = raw; public = root
    elif a.kind == "roster":
        if not re.fullmatch(r"[a-z0-9][a-z0-9_-]{0,39}", a.guild) or a.guild=="artissanus":
            p.error("invalid guild")
        if not 0 < a.policy < STEP*1000 or not 0 < a.sequence < STEP*1000 or not 1 <= a.days <= 7:
            p.error("invalid roster revision or lifetime")
        rows = []
        for line in a.input.read_text(encoding="utf-8").strip().removeprefix("ROSTER1\n").splitlines():
            rank, sep, name = line.partition("|")
            if not sep or rank not in ("0","1","2","3") or int(rank)>(3 if a.guild=="blacktide" else 2) or not checked_name(name):
                p.error("invalid roster entry")
            rows.append((name, rank))
        if not 1 <= len(rows) <= 40 or sum(rank=="0" for _,rank in rows)!=1 or len({n.lower() for n,_ in rows})!=len(rows):
            p.error("roster needs unique names and exactly one rank zero")
        payload = "ROSTER1\n" + "\n".join(f"{r}|{n}" for n,r in sorted(rows,key=lambda x:x[0].lower()))
        if len(payload.encode("utf-8"))>4096: p.error("roster too large")
        head = f"{a.domain}|{a.policy}|root-roster|officer-roster|{a.guild}|guild-master|{now}|{now+a.days*86400}|{a.sequence}"
        signed = f"BST-RECORD-1|{head}|{hashlib.sha256(payload.encode('utf-8')).hexdigest()}"
        public=root
    else:
        if not 1 <= a.epoch <= 999: p.error("invalid recovery epoch")
        new = modulus(a.new_root_public.read_text())
        if new in keys.values(): p.error("replacement root must be an independent key")
        raw=f"BST-RECOVERY-1|{a.domain}|{a.epoch}|{new}"
        signed=raw;public=keys["Backup (offline)"]
    if not sys.stdin.isatty(): p.error("run interactively on a trusted offline computer")
    private="".join(getpass.getpass("Private exponent (hidden; not saved): ").split()).lower()
    if not re.fullmatch(r"[0-9a-f]{1,512}",private): p.error("invalid private exponent")
    try: sig=sign(signed,public,private)
    except ValueError as exc: p.error(str(exc))
    del private
    if a.kind=="policy": envelope=f"P\ngm\n{sig}\n{raw}"
    elif a.kind=="roster": envelope=f"R\n{head}|{sig}\n{payload}"
    else: envelope=f"K\n{sig}\n{raw}"
    with a.out.open("x",encoding="utf-8",newline="\n") as f: f.write(envelope)
    print("Signed public document written. No private key saved.")


if __name__=="__main__":
    main()

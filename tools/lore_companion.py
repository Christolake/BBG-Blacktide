#!/usr/bin/env python3
"""Blacktide Companion: offline-first lore publisher, versioned data only.

The Lorekeeper obtains a signed GM grant once, exports structured JSON from
the website, reviews the content and signs a public envelope. No private
exponents are stored; no Lua downloaded from the website is executed.
"""
import argparse
import getpass
import json
import re
import time
from pathlib import Path

from bst_admin import sign, modulus
from bst_console_core import recovery_state, verify, read_text, DOMAIN

MAX = 25024
MAX_FEED = 120000
G = re.compile(r"LOREGRANT1\|([^|]+)\|([0-9]+)\|([0-9]+)\|([0-9]+)\|([0-9]+)\|([^|]+)")


def split_grant(envelope, epoch, root):
    sig, sep, raw = envelope.partition("\n")
    m = G.fullmatch(raw)
    if not sep or not m or m[1] != DOMAIN or m[2] != str(epoch) or not verify(raw, sig, root):
        raise ValueError("Invalid GM grant.")
    serial, issued, expires = map(int, m.group(3, 4, 5))
    if not 1 <= serial <= 999999 or not issued < expires <= issued + 90*86400:
        raise ValueError("Invalid grant limits.")
    if m[6] != "-":
        modulus(m[6])
        if m[6] == root:
            raise ValueError("The GM key must not be reused.")
    return raw, serial, issued, expires, m[6]


def exact_int(value, low, high):
    if type(value) is not int or not low <= value <= high:
        raise ValueError("Invalid in-world date or revision.")
    return value


def clean(value, limit):
    if not isinstance(value, str):
        raise ValueError("Expected plain text.")
    # Flatten HTML-exported whitespace only; never render HTML or code.
    value = " ".join(value.split())
    if not value or "|" in value or any(ord(c) < 32 or ord(c) == 127 for c in value) or len(value.encode("utf-8")) > limit:
        raise ValueError("Unexpected delimiter, empty or oversized text.")
    return value


def canonical(feed, epoch, serial, revision):
    if not isinstance(feed, dict) or not isinstance(feed.get("deeds"), list) or len(feed["deeds"]) > 100:
        raise ValueError("Expected a bounded JSON deeds array.")
    exact_int(revision, 1, 999999)
    seen, rows = set(), []
    illustrated = False
    for e in feed["deeds"]:
        if not isinstance(e, dict):
            raise ValueError("Invalid deed.")
        i = e.get("id")
        if not isinstance(i, str) or not re.fullmatch(r"[a-z0-9][a-z0-9_-]{0,95}", i) or i in seen:
            raise ValueError("Duplicate or invalid deed ID.")
        seen.add(i)
        y = exact_int(e.get("year"), 0, 9999)
        m = exact_int(e.get("month", 0), 0, 12)
        day = exact_int(e.get("day", 0), 0, 31)
        days = [0,31,29,31,30,31,30,31,31,30,31,30,31]
        if day > days[m]:
            raise ValueError("Invalid day within fictional month.")
        map_id = exact_int(e.get("mapID", 0), 0, 1000000)
        objectives = e.get("objectives", [])
        if not isinstance(objectives, list) or len(objectives) > 4:
            raise ValueError("Expected at most four illustrated objectives.")
        art = []
        for objective in objectives:
            if not isinstance(objective, dict):
                raise ValueError("Invalid illustrated objective.")
            display = exact_int(objective.get("displayID"), 1, 10000000)
            label = clean(objective.get("label"), 96)
            if ":" in label or ";" in label:
                raise ValueError("Objective label contains a reserved delimiter.")
            art.append(f"{display}:{label}")
        illustrated = illustrated or bool(map_id or art)
        rows.append((i, y, m, day, clean(e.get("title"), 180), clean(e.get("story"), 6000),
                     map_id, ";".join(art) or "-"))
    head = f"{'DEEDS2' if illustrated else 'DEEDS1'}|{DOMAIN}|{epoch}|{serial}|{revision}"
    return "\n".join([head] + ["|".join(map(str, row if illustrated else row[:6])) for row in sorted(rows)])


def write_new(path, text):
    with path.open("x", encoding="utf-8", newline="\n") as stream:
        stream.write(text)


def envelope_out(path, raw, clipboard):
    if path.exists() or (clipboard and (clipboard.exists() or clipboard.resolve() == path.resolve())):
        raise ValueError("Output already exists.")
    if len(raw.encode("utf-8")) > MAX:
        raise ValueError("Edition exceeds bounded in-game transport. Review the export before publishing.")
    write_new(path, raw)
    if clipboard:
        write_new(clipboard, "LORE1:"+raw.encode("utf-8").hex())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--recovery", type=Path)
    sub = parser.add_subparsers(dest="action", required=True)
    g = sub.add_parser("grant", help="GM only: dedicated Lorekeeper grant or revocation")
    g.add_argument("--serial", type=int, required=True)
    g.add_argument("--days", type=int, default=30)
    group = g.add_mutually_exclusive_group(required=True)
    group.add_argument("--editor-public", type=Path)
    group.add_argument("--revoke", action="store_true")
    p = sub.add_parser("publish", help="Lorekeeper: sign a complete reviewed JSON edition")
    p.add_argument("--grant", type=Path, required=True)
    p.add_argument("--feed", type=Path, required=True, help="Local JSON export from the official web")
    p.add_argument("--revision", type=int, required=True)
    p.add_argument("--previous", type=Path, help="Previous signed edition for this grant")
    for command in (g, p):
        command.add_argument("--out", type=Path, required=True)
        command.add_argument("--clipboard-out", type=Path)
    a = parser.parse_args()
    try:
        epoch, root = recovery_state(read_text(a.recovery, 4096) if a.recovery else None)
        now = int(time.time())
        if a.action == "grant":
            exact_int(a.serial, 1, 999999)
            exact_int(a.days, 1, 90)
            pub = "-" if a.revoke else modulus(read_text(a.editor_public, 1024))
            if pub == root:
                raise ValueError("Use a dedicated editorial key, never the GM key.")
            raw = f"LOREGRANT1|{DOMAIN}|{epoch}|{a.serial}|{now}|{now+a.days*86400}|{pub}"
            if input("Confirm GM grant/revocation and strictly increasing serial. Type SIGN: ") != "SIGN":
                return
            sig = sign(raw, root, getpass.getpass("GM private exponent (not saved): "))
            envelope = sig+"\n"+raw
        else:
            grant = read_text(a.grant, 2048)
            _, serial, issued, expires, pub = split_grant(grant, epoch, root)
            if pub == "-" or not issued <= now < expires:
                raise ValueError("Grant revoked, not yet valid or expired.")
            doc = canonical(json.loads(read_text(a.feed, MAX_FEED)), epoch, serial, a.revision)
            if a.previous:
                old = read_text(a.previous, MAX)
                if not old.startswith(grant+"\n"):
                    raise ValueError("Previous edition must use the same grant.")
                esig, _, edoc = old[len(grant)+1:].partition("\n")
                h = edoc.split("\n",1)[0].split("|")
                if len(h)!=5 or h[0] not in ("DEEDS1","DEEDS2") or h[1:4]!=[DOMAIN,str(epoch),str(serial)] or not h[4].isdigit() or int(h[4])+1!=a.revision or not verify(edoc,esig,pub):
                    raise ValueError("Previous edition not verified or revision not consecutive.")
            elif a.revision != 1:
                raise ValueError("Previous edition required after revision one.")
            if len((grant+"\n"+"0"*512+"\n"+doc).encode("utf-8"))>MAX:
                raise ValueError("Edition too large.")
            print(doc)  # Reviewed public content only.
            if input("Publish this exact reviewed chronicle? Type SIGN: ") != "SIGN":
                return
            sig = sign(doc, pub, getpass.getpass("Lorekeeper private exponent (not saved): "))
            envelope = grant+"\n"+sig+"\n"+doc
        envelope_out(a.out, envelope, a.clipboard_out)
        print("Signed public envelope written. Import it in The Campfire > Deeds.")
    except (OSError, ValueError, KeyError, TypeError) as exc:
        parser.exit(1, f"Publication refused: {exc}\n")


if __name__ == "__main__":
    main()

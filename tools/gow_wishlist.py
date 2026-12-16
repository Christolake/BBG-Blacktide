#!/usr/bin/env python3
"""Guilds of WoW wishlists -> the one line an officer pastes in Spoils of War > Administration.

Save the wishlist JSON of the guild from the Guilds of WoW website (its API answers
{"success": true, "data": [{"characterName", "itemId", "isObtained", "addedOn", ...}]}),
then:

    python tools/gow_wishlist.py wishlist.json --out wishlist-paste.txt

The line holds, for each character, the item IDs still wanted; nothing else leaves the
file. It is good for eight days. No key or password is read or stored: fetch the JSON
yourself and keep the API key out of the game and out of this repository.
"""
import argparse
import json
import sys
import time
from pathlib import Path

MAX_FILE = 8_000_000
MAX_CHARS, MAX_ITEMS, MAX_TEXT = 300, 72, 60000


def name_ok(name):
    return (isinstance(name, str) and 0 < len(name.encode("utf-8")) <= 60 and name == name.strip()
            and not any(ord(c) < 32 or ord(c) == 127 or c in ";:|,^-" for c in name))


def convert(feed, at):
    rows = feed.get("data") if isinstance(feed, dict) else feed
    if not isinstance(rows, list):
        raise ValueError("Expected the wishlist JSON: a list of items, or {\"data\": [...]}.")
    wanted, order, notes = {}, [], []
    for row in rows:
        if not isinstance(row, dict):
            raise ValueError("Unexpected entry in the wishlist.")
        name, item = row.get("characterName"), row.get("itemId")
        if not name_ok(name):
            raise ValueError(f"Unexpected character name: {name!r}")
        if type(item) is not int or not 1 <= item <= 99999999:
            raise ValueError(f"Unexpected item ID for {name}: {item!r}")
        if name.lower() not in wanted:
            wanted[name.lower()] = (name, {})
            order.append(name.lower())
        if row.get("isObtained"):
            continue
        added = row.get("addedOn")
        items = wanted[name.lower()][1]
        # the same item on two of a character's lists (Main and a spec) is one wish
        if item not in items or (isinstance(added, int) and added < items[item]):
            items[item] = added if isinstance(added, int) else 0
    if not order:
        raise ValueError("The wishlist is empty.")
    if len(order) > MAX_CHARS:
        raise ValueError(f"{len(order)} characters; the addon takes {MAX_CHARS}.")
    parts, total = [], 0
    for key in sorted(order):
        name, items = wanted[key]
        ids = sorted(items, key=lambda i: (items[i], i))
        if len(ids) > MAX_ITEMS:
            notes.append(f"{name}: {len(ids)} items wanted; only the {MAX_ITEMS} added first are kept.")
            ids = ids[:MAX_ITEMS]
        if not ids:
            notes.append(f"{name}: nothing left to want; listed with an empty wishlist.")
        ids.sort()
        total += len(ids)
        parts.append(name + ":" + ".".join(map(str, ids)))
    text = f"BTWISH1;{at};{len(parts)};{total};" + ";".join(parts)
    if len(text.encode("utf-8")) > MAX_TEXT:              # the addon counts bytes
        raise ValueError("The line is too long to paste in game.")
    return text, len(parts), total, notes


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("feed", type=Path, help="the wishlist JSON saved from Guilds of WoW")
    p.add_argument("--out", type=Path, help="write the line here instead of printing it")
    a = p.parse_args()
    try:
        if a.feed.stat().st_size > MAX_FILE:
            raise ValueError("The file is too large to be a wishlist.")
        # stamped with when the file was saved, not when it is converted: an old
        # export must not outrank the lists members shared since
        at = min(int(time.time()), int(a.feed.stat().st_mtime))
        text, chars, total, notes = convert(json.loads(a.feed.read_text(encoding="utf-8-sig")), at)
        if a.out:
            a.out.write_text(text, encoding="utf-8", newline="")
        else:
            print(text)
        for note in notes:
            print(note, file=sys.stderr)
        print(f"{chars} characters, {total} items. Paste the line in Spoils of War > Administration within eight days of saving the file.",
              file=sys.stderr)
    except RecursionError:
        p.exit(1, "Not converted: the file is not a wishlist.\n")
    except (OSError, ValueError) as exc:
        p.exit(1, f"Not converted: {exc}\n")


if __name__ == "__main__":
    main()

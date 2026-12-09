#!/usr/bin/env python3
"""Offline editorial suggestions; never signs, publishes or changes a draft.

Small curated catalogue for the development pilot, not a full WoW database.
Match whole names, prioritize the heading; never infer a kill from a mention.
"""
import argparse
import json
import re
import unicodedata
from pathlib import Path

# Classic UI map IDs are candidate values; verify on the target Forever client.
ZONES = (
    (1440, "Ashenvale", ("Ashenvale", "Astranaar", "Splintertree Post")),
    (1424, "Hillsbrad Foothills", ("Hillsbrad Foothills", "Hillsbrad", "Southshore", "Tarren Mill")),
    (1429, "Elwynn Forest", ("Elwynn Forest", "Elwynn", "Goldshire")),
    (1456, "Thunder Bluff", ("Thunder Bluff",)),
    (1413, "The Barrens", ("The Barrens", "Barrens", "Crossroads", "Gold Road", "Camp Taurajo")),
    (1420, "Tirisfal Glades", ("Tirisfal Glades", "Tirisfal")),
    (1421, "Silverpine Forest", ("Silverpine Forest", "Silverpine")),
    (1434, "Stranglethorn Vale", ("Stranglethorn Vale", "Stranglethorn", "Grom'gol", "Gurubashi Arena")),
    (1436, "Westfall", ("Westfall", "Alexston Farmstead")),
    (1442, "Stonetalon Mountains", ("Stonetalon Mountains", "Stonetalon", "Sun Rock Retreat")),
    (1432, "Loch Modan", ("Loch Modan", "Stonewrought Dam")),
    (1454, "Orgrimmar", ("Orgrimmar",)),
    (1458, "Undercity", ("Undercity",)),
    (1453, "Stormwind", ("Stormwind",)),
    (1437, "Wetlands", ("Wetlands",)),
    (1417, "Arathi Highlands", ("Arathi Highlands", "Arathi")),
)
# Explicit individual model only; never portray another player's exact face.
# Hogger 384 is the classic display candidate; target client test required.
CREATURES = ((384, "Hogger", ("Hogger",)),)


def normalize(s):
    return unicodedata.normalize("NFKC", s).casefold().replace("’", "'")


def matches(text, aliases):
    # Longest alias first avoids counting both "Hillsbrad" and its full name.
    pattern = r"(?<!\w)(?:" + "|".join(re.escape(normalize(s)) for s in
        sorted(aliases, key=len, reverse=True)) + r")(?!\w)"
    return list(re.finditer(pattern, text))


def suggest(title, story):
    if not isinstance(title, str) or not isinstance(story, str) or len(title) > 180 or len(story) > 6000:
        raise ValueError("Expected bounded title and story.")
    title, story = normalize(title), normalize(story)
    locations, objectives = [], []
    for id_, name, aliases in ZONES:
        t, b = matches(title, aliases), matches(story, aliases)
        if t or b:
            locations.append({"mapID":id_, "name":name, "score":10*bool(t)+min(5,len(b)),
                              "position":(t or b)[0].start(), "titleMatch":bool(t)})
    locations.sort(key=lambda x:(-x["score"], x["position"], x["mapID"]))
    for id_, name, aliases in CREATURES:
        if matches(title, aliases) or matches(story, aliases):
            objectives.append({"displayID":id_, "label":name})
    return {"locations":locations, "objectives":objectives[:4],
            "ambiguous":len(locations)>1 and locations[0]["score"]==locations[1]["score"]}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("feed", type=Path)
    a=p.parse_args()
    if a.feed.stat().st_size>120000:
        p.error("Export too large")
    feed=json.loads(a.feed.read_text(encoding="utf-8"))
    deeds=feed.get("deeds",[])
    if not isinstance(deeds,list) or len(deeds)>100:
        p.error("Expected bounded deeds list")
    print(json.dumps([{"id":e["id"],**suggest(e["title"],e["story"])} for e in deeds],
                     ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()

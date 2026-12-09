"""Generate an isolated, explicitly unverified Lua presentation fixture."""
import json
import sys


def quote(value):
    # JSON and Lua have compatible quoting for these bounded, printable
    # strings. Reject controls rather than emit JSON-only Unicode escapes.
    if any(ord(c) < 32 or ord(c) == 127 for c in value):
        raise ValueError("Unexpected control character in preview fixture")
    return json.dumps(value, ensure_ascii=False)


def generate(root):
    sys.path.insert(0, str(root / "tools"))
    from lore_suggest import suggest
    records = json.loads((root / "development/deeds_preview.json").read_text(encoding="utf-8"))["deeds"]
    lines = ["-- Generated from development/deeds_preview.json. Editorial samples only.",
             "local _,BT=...", "BT.DeedsSamples={entries={"]
    for e in sorted(records, key=lambda e:(e["year"],e["month"],e["day"],e["id"]), reverse=True):
        hints = suggest(e["title"], e["story"])
        locations = hints["locations"]
        primary = locations[0] if locations else None
        details = "Suggested region: " + (primary["name"] if primary else "none")
        if hints["ambiguous"]:
            details += " (ambiguous; illustrative only)"
        if len(locations)>1:
            details += ". Other mentions: " + ", ".join(loc["name"] for loc in locations[1:])
        story = quote(e["story"]) + r'.."\n\n"..' + quote(details)
        art = ",".join("{displayID=%d,label=%s}" % (o["displayID"],quote(o["label"])) for o in hints["objectives"])
        lines.append("{id=%s,year=%d,month=%d,day=%d,title=%s,story=%s,mapID=%d,objectives={%s}}," %
            (quote(e["id"]),e["year"],e["month"],e["day"],quote(e["title"]),story,primary["mapID"] if primary else 0,art))
    lines.append("}}")
    return "\n".join(lines) + "\n"
